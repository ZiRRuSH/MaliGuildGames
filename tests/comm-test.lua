-- Mock-WoW test for texlua: several clients joined by a fake network.
-- Run from the addon folder: texlua tests/comm-test.lua

local ROOT = (arg and arg[0] and arg[0]:match("^(.-)tests[/\\]")) or ""
local FILES = {}
for line in io.lines(ROOT .. "MaliGuildGames.toc") do
    if line:match("%.lua$") then FILES[#FILES + 1] = (line:gsub("\\", "/")) end
end
local ALLOWED_GLOBALS = {
    MaliGuildGamesDB = true,
    MaliGuildGamesCharDB = true,
    MaliGuildGames_OnCompartmentClick = true,
    SLASH_MALIGUILDGAMES1 = true,
    SLASH_MALIGUILDGAMES2 = true,
}

local now = 0
local clients = {}
local deliveries = {}
local LATENCY = 0.05
local STEP = 0.05

local world = {
    guilds = {},
}

-- Every picture the addon asks for, from any client, for the PNG checks at the end.
local pictures = {}
local function Picture(path, how)
    if type(path) == "string" then
        pictures[path] = pictures[path] or {}
        pictures[path][how or "plain"] = true
    end
end

-- A PNG read straight from disk: its size and an RGBA lookup, top row first.
local function ReadPNG(path)
    local file = io.open(path, "rb")
    if not file then return nil end
    local data = file:read("a")
    file:close()
    local function U32(at)
        local a, b, c, d = data:byte(at, at + 3)
        return ((a * 256 + b) * 256 + c) * 256 + d
    end
    local width, height = U32(17), U32(21)
    local channels = data:byte(26) == 6 and 4 or 3
    local chunks, at = {}, 9
    while at < #data do
        local length = U32(at)
        if data:sub(at + 4, at + 7) == "IDAT" then chunks[#chunks + 1] = data:sub(at + 8, at + 7 + length) end
        at = at + 12 + length
    end
    local raw = zlib.decompress(table.concat(chunks))
    local stride = width * channels
    local rows, prev, pos = {}, {}, 1
    for i = 1, stride do prev[i] = 0 end
    for y = 1, height do
        local filter = raw:byte(pos)
        local row = { raw:byte(pos + 1, pos + stride) }
        pos = pos + stride + 1
        for i = 1, stride do
            local left = i > channels and row[i - channels] or 0
            local up = prev[i]
            local value = row[i]
            if filter == 1 then
                value = value + left
            elseif filter == 2 then
                value = value + up
            elseif filter == 3 then
                value = value + math.floor((left + up) / 2)
            elseif filter == 4 then
                local corner = i > channels and prev[i - channels] or 0
                local guess = left + up - corner
                local pa, pb, pc = math.abs(guess - left), math.abs(guess - up), math.abs(guess - corner)
                value = value + ((pa <= pb and pa <= pc) and left or (pb <= pc and up or corner))
            end
            row[i] = value % 256
        end
        rows[y], prev = row, row
    end
    return width, height, function(col, line)
        local row, i = rows[line + 1], col * channels
        return row[i + 1], row[i + 2], row[i + 3], channels == 4 and row[i + 4] or 255
    end
end

local function After(delay, fn, owner)
    owner.timers[#owner.timers + 1] = { at = now + delay, fn = fn }
end

local function Fire(client, event, ...)
    for _, frame in ipairs(client.frames) do
        if frame.events[event] and frame.scripts.OnEvent then
            frame.scripts.OnEvent(frame, event, ...)
        end
    end
end

local function ServerBucket(client)
    local bucket = client.server
    bucket.tokens = math.min(10, bucket.tokens + (now - bucket.at))
    bucket.at = now
    return bucket
end

local function Send(client, logged, prefix, text, chatType, target)
    assert(#prefix <= 16, "prefix too long")
    assert(#text <= 255, "message too long")
    if client.trial then
        return 9
    end
    if now < client.lockdownUntil then
        return 11
    end
    local exempt = chatType == "WHISPER" and not client.instance
    if not exempt then
        local bucket = ServerBucket(client)
        if bucket.tokens < 1 then
            client.throttled = client.throttled + 1
            return 3
        end
        bucket.tokens = bucket.tokens - 1
    end
    client.sent[#client.sent + 1] = { text = text, chatType = chatType, target = target, at = now, logged = logged }
    local recipients = {}
    if chatType == "GUILD" then
        if not client.guildName then
            return 10
        end
        for _, other in pairs(clients) do
            if other.online and other.guildName == client.guildName then
                recipients[#recipients + 1] = other
            end
        end
    elseif chatType == "WHISPER" then
        local other = clients[target]
        if not other or not other.online then
            client.badWhispers[#client.badWhispers + 1] = target
            -- Like the game, a whisper to someone offline also prints a line in chat.
            local line = string.format(client.base.ERR_CHAT_PLAYER_NOT_FOUND_S, tostring(target))
            After(LATENCY, function() client:System(line) end, client)
            return 12
        end
        recipients[1] = other
    end
    for _, other in ipairs(recipients) do
        if world.drop and world.drop(text, other, chatType, client) then goto skip end
        deliveries[#deliveries + 1] = {
            at = now + LATENCY, to = other, args = { prefix, text, chatType, client.senderForm },
            event = logged and "CHAT_MSG_ADDON_LOGGED" or "CHAT_MSG_ADDON",
        }
        ::skip::
    end
    return 0
end

local NewFrame

local function RunScript(frame, script, ...)
    if frame.scripts[script] then frame.scripts[script](frame, ...) end
    for _, hook in ipairs(frame.hooks[script] or {}) do hook(frame, ...) end
end

local frameMethods = {
    RegisterEvent = function(self, event) self.events[event] = true end,
    SetScript = function(self, script, fn) self.scripts[script] = fn self.hooks[script] = nil end,
    GetScript = function(self, script) return self.scripts[script] end,
    HookScript = function(self, script, fn)
        self.hooks[script] = self.hooks[script] or {}
        table.insert(self.hooks[script], fn)
    end,
    HasScript = function() return true end,
    Show = function(self)
        if not self.shown then self.shown = true RunScript(self, "OnShow") end
    end,
    Hide = function(self)
        if self.shown then self.shown = false RunScript(self, "OnHide") end
    end,
    SetShown = function(self, shown) if shown then self:Show() else self:Hide() end end,
    IsShown = function(self) return self.shown end,
    IsVisible = function(self) return self.shown end,
    Click = function(self, button)
        if self.enabled == false then return end
        if self.kind == "CheckButton" then self.checked = not self.checked end
        RunScript(self, "OnClick", button or "LeftButton")
    end,
    IsEnabled = function(self) return self.enabled ~= false end,
    SetEnabled = function(self, on) self.enabled = on and true or false end,
    Enable = function(self) self.enabled = true end,
    Disable = function(self) self.enabled = false end,
    GetObjectType = function(self) return self.kind end,
    GetFont = function(self) return self.font, self.font and (self.fontHeight or 12) or 0, "" end,
    -- Like the client, a widget made without a font has none, and SetFont needs a file.
    SetFont = function(self, file, height)
        if type(file) ~= "string" then
            error("Usage: local success = self:SetFont(fontFile, height, flags)", 2)
        end
        self.font, self.fontHeight = file, height
        return true
    end,
    SetFontObject = function(self, object) if object then self.font = "Fonts\\FRIZQT__.TTF" end end,
    GetText = function(self) return self.text end,
    SetText = function(self, text)
        self.text = text
        if type(text) == "string" and text:find("|T", 1, true) then
            for path in text:gmatch("|T([^:|]+)") do Picture(path, "inline") end
        end
    end,
    GetFontString = function(self)
        if not self.fontString then
            self.fontString = NewFrame(self.client, "FontString", self)
            self.fontString.font = "Fonts\\FRIZQT__.TTF"
        end
        return self.fontString
    end,
    CreateFontString = function(self, _, _, template)
        local text = NewFrame(self.client, "FontString", self)
        if template then text.font = "Fonts\\FRIZQT__.TTF" end
        return text
    end,
    CreateTexture = function(self, _, layer, _, sub)
        local texture = NewFrame(self.client, "Texture", self)
        texture.drawLayer, texture.subLevel = layer, sub
        return texture
    end,
    GetChildren = function(self) return table.unpack(self.children) end,
    GetRegions = function(self) return table.unpack(self.regions or {}) end,
    CreateMaskTexture = function(self) return NewFrame(self.client, "MaskTexture", self) end,
    SetSnapToPixelGrid = function(self, on) self.snap = on end,
    AddMaskTexture = function(self, mask) self.masks = self.masks or {} table.insert(self.masks, mask) end,
    GetParent = function(self) return self.parent end,
    SetParent = function(self, parent)
        local old = self.parent
        local list = old and ((self.kind == "FontString" or self.kind == "Texture") and old.regions or old.children)
        for i = #(list or {}), 1, -1 do if list[i] == self then table.remove(list, i) end end
        self.parent = parent
        if parent and parent.children then
            if self.kind == "FontString" or self.kind == "Texture" then
                parent.regions = parent.regions or {}
                table.insert(parent.regions, self)
            else
                table.insert(parent.children, self)
            end
        end
    end,
    GetName = function(self) return self.name end,
    GetPoint = function(self)
        local p = self.points and self.points[1]
        if p and p[1] ~= "ALL" then return p[1], p[2], p[3] or p[1], p[4] or 0, p[5] or 0 end
        return "CENTER", nil, "CENTER", 0, 0
    end,
    SetPoint = function(self, ...) self.points = self.points or {} table.insert(self.points, { ... }) end,
    ClearAllPoints = function(self) self.points = {} end,
    SetAllPoints = function(self, ...) self.points = { { "ALL", ... } } end,
    SetJustifyH = function(self, value) self.justifyH = value end,
    SetJustifyV = function(self, value) self.justifyV = value end,
    GetWidth = function(self) return self.w or 100 end,
    GetHeight = function(self) return self.h or 22 end,
    SetSize = function(self, w, h)
        local changed = self.w ~= w or self.h ~= h
        self.w, self.h = w, h
        if changed then RunScript(self, "OnSizeChanged", w, h) end
    end,
    SetWidth = function(self, w) self:SetSize(w, self.h or 22) end,
    SetWordWrap = function(self, on) self.wordWrap = on end,
    SetHeight = function(self, h) self:SetSize(self.w or 100, h) end,
    SetScale = function(self, scale) self.scale = scale end,
    GetScale = function(self) return self.scale or 1 end,
    GetLeft = function() return 0 end,
    GetTop = function(self) return self.top or 800 end,
    GetBottom = function(self) return (self.top or 800) - self:GetHeight() end,
    IsMouseOver = function(self) return self.mouseOver == true end,
    GetCenter = function() return 0, 0 end,
    GetStringWidth = function() return 80 end,
    GetStringHeight = function() return 14 end,
    GetEffectiveScale = function() return 1 end,
    GetFrameLevel = function(self) return self.level or (self.parent and self.parent.GetFrameLevel and self.parent:GetFrameLevel() + 1) or 1 end,
    -- As in the game, a frame's children move with it and keep their distance.
    SetFrameLevel = function(self, level)
        local delta = level - self:GetFrameLevel()
        self.level = level
        local function Shift(frame)
            for _, child in ipairs(frame.children or {}) do
                if child.level then child.level = child.level + delta end
                Shift(child)
            end
        end
        if delta ~= 0 then Shift(self) end
    end,
    SetFrameStrata = function(self, strata) self.strata = strata end,
    GetFrameStrata = function(self) return self.strata or (self.parent and self.parent.GetFrameStrata and self.parent:GetFrameStrata()) or "MEDIUM" end,
    GetChecked = function(self) return self.checked end,
    AddMessage = function(self, line) self.lines = self.lines or {} table.insert(self.lines, line) end,
    Clear = function(self) self.lines = {} end,
    SetChecked = function(self, on) self.checked = on end,
    SetTexture = function(self, texture, wrap, _, filter)
        Picture(texture, self.kind == "MaskTexture" and "mask" or wrap == "REPEAT" and "repeat" or nil)
        if filter and world.noFilter then error("this client takes no filter") end
        if wrap == "REPEAT" and world.noWrap then error("this client won't wrap") end
        -- Tests name the picture; the PNG checks at the end look at the full path.
        self.picture = texture
        self.texture = type(texture) == "string" and (texture:gsub("%.png$", "")) or texture
        self.wrap, self.filter = wrap, filter
    end,
    SetTexCoord = function(self, ...) self.coords = { ... } end,
    SetAlpha = function(self, alpha) self.alpha = alpha end,
    GetAlpha = function(self) return self.alpha or 1 end,
    SetColorTexture = function(self, r, g, b, a) self.color = { r, g, b, a } end,
    SetVertexColor = function(self, r, g, b, a) self.vertex = { r, g, b, a } end,
    GetVertexColor = function(self)
        local v = self.vertex or { 1, 1, 1, 1 }
        return v[1], v[2], v[3], v[4] or 1
    end,
    SetBlendMode = function(self, mode) self.blend = mode end,
    SetTextColor = function(self, r, g, b) self.textColor = { r, g, b } end,
    GetMinMaxValues = function(self) return self.min or 0, self.max or 100 end,
    SetMinMaxValues = function(self, low, high) self.min, self.max = low, high end,
    GetValue = function(self) return self.value or 0 end,
    SetValue = function(self, value) self.value = value end,
    GetThumbTexture = function(self)
        self.thumb = self.thumb or NewFrame(self.client, "Texture", self)
        return self.thumb
    end,
    SetThumbTexture = function(self, texture)
        Picture(texture, "thumb")
        self:GetThumbTexture().texture = type(texture) == "string" and (texture:gsub("%.png$", "")) or texture
    end,
    HasFocus = function(self) return self.focused == true end,
    SetFocus = function(self)
        if not self.focused then self.focused = true RunScript(self, "OnEditFocusGained") end
    end,
    ClearFocus = function(self)
        if self.focused then self.focused = false RunScript(self, "OnEditFocusLost") end
    end,
    AddLine = function(self, line) self.tipLines = self.tipLines or {} table.insert(self.tipLines, line) end,
    SetOwner = function(self) self.tipLines = {} end,
}

NewFrame = function(client, kind, parent)
    local frame = {
        client = client, kind = kind or "Frame", parent = parent, children = {},
        events = {}, scripts = {}, hooks = {}, shown = true, text = "",
    }
    if parent and parent.children and kind ~= "FontString" and kind ~= "Texture" then
        table.insert(parent.children, frame)
    elseif parent and parent.children then
        parent.regions = parent.regions or {}
        table.insert(parent.regions, frame)
    end
    setmetatable(frame, { __index = function(_, key)
        if frameMethods[key] then return frameMethods[key] end
        if type(key) == "string" and key:match("^[A-Z]") and key ~= "Low" and key ~= "High" and key ~= "Text"
            and key ~= "ScrollBar" then
            return function(self) return self end
        end
    end })
    client.frames[#client.frames + 1] = frame
    return frame
end

local function Client(name, options)
    options = options or {}
    local client = {
        name = name,
        full = name,
        guildName = options.guild ~= false and (options.guildName or "Hearth & Halberd") or nil,
        friendList = options.friends or {},
        chatFilters = {},
        systemShown = {},
        senderForm = options.senderForm or name,
        online = options.online ~= false,
        trial = options.trial,
        instance = false,
        lockdownUntil = 0,
        frames = {},
        timers = {},
        sent = {},
        out = {},
        prefixes = {},
        throttled = 0,
        badWhispers = {},
        server = { tokens = 10, at = 0 },
    }
    local env = {}
    client.env = env
    local base = {
        print = function(...)
            local parts = {}
            for i = 1, select("#", ...) do
                parts[i] = tostring(select(i, ...))
            end
            client.out[#client.out + 1] = table.concat(parts, " ")
        end,
        GetTime = function() return now end,
        geterrorhandler = function() return function(err) error(err, 0) end end,
        time = function(at) return at and os.time(at) or math.floor(now) end,
        date = function(format) return format == "*t" and os.date("*t", math.floor(now)) or "00:00:00 " end,
        wipe = function(t) for k in pairs(t) do t[k] = nil end return t end,
        unpack = table.unpack,
        CreateFrame = function(kind, name, parent, template)
            local frame = NewFrame(client, kind, parent)
            frame.name = name
            if name then rawset(env, name, frame) end
            if template then frame.font = "Fonts\\FRIZQT__.TTF" end
            if template == "UICheckButtonTemplate" then frame.w, frame.h = 32, 32 end
            return frame
        end,
        UIParent = (function()
            local screen = NewFrame(client, "Frame")
            screen.w, screen.h = client.screenW or 1920, client.screenH or 1080
            return screen
        end)(),
        Minimap = (function()
            local minimap = NewFrame(client, "Frame")
            minimap.w, minimap.h = 140, 140
            return minimap
        end)(),
        C_GuildInfo = {
            GuildRoster = function()
                client.rosterRequests = (client.rosterRequests or 0) + 1
                After(0.1, function() Fire(client, "GUILD_ROSTER_UPDATE") end, client)
            end,
        },
        GameTooltip = NewFrame(client, "Frame"),
        UISpecialFrames = {},
        StaticPopupDialogs = {},
        StaticPopup_Show = function() end,
        tinsert = table.insert,
        hooksecurefunc = function() end,
        GetLocale = function() return "enUS" end,
        GetPhysicalScreenSize = function() return 1920, 1080 end,
        IsMouseButtonDown = function() return client.mouseDown == true end,
        InCombatLockdown = function() return client.combat end,
        UnitRace = function(unit)
            if unit ~= "player" or client.race == false then return nil end
            return "Race", "Race", client.race or 1
        end,
        UnitSex = function(unit) return unit == "player" and (client.sex or 3) or 1 end,
        PlaySoundFile = function(path, channel)
            client.soundFiles = client.soundFiles or {}
            table.insert(client.soundFiles, { path = path, channel = channel,
                at = client.env and client.env.GetTime and client.env.GetTime() or 0 })
            return true
        end,
        PlaySound = function(id)
            client.sounds = (client.sounds or 0) + 1
            client.voiceLog = client.voiceLog or {}
            table.insert(client.voiceLog, { id = id, at = client.env and client.env.GetTime and client.env.GetTime() or 0 })
            client.played = client.played or {}
            table.insert(client.played, id)
        end,
        SOUNDKIT = { READY_CHECK = 8960, IG_MAINMENU_OPTION_CHECKBOX_ON = 856, IG_MAINMENU_OPTION_CHECKBOX_OFF = 857,
            MAP_PING = 3175, UI_EPICLOOT_TOAST = 31578, IG_QUEST_FAILED = 847, TELL_MESSAGE = 3081 },
        ChatFontNormal = {},
        GameFontHighlightSmall = {},
        ChatFrame_OpenChat = function(text) client.openedChat = text end,
        C_FriendList = {
            IsIgnored = function(other) return client.ignored and client.ignored[other] or false end,
            GetNumFriends = function() return #client.friendList end,
            GetFriendInfoByIndex = function(i)
                local friend = client.friendList[i]
                if not friend then return nil end
                local other = clients[friend]
                if not other then
                    for name, candidate in pairs(clients) do
                        if name:find(friend .. " ", 1, true) == 1 then other = candidate end
                    end
                end
                return { name = friend, connected = other ~= nil and other.online or false, className = "Mage" }
            end,
            ShowFriends = function()
                After(0.1, function() Fire(client, "FRIENDLIST_UPDATE") end, client)
            end,
        },
        ERR_CHAT_PLAYER_NOT_FOUND_S = "No player named '%s' is currently playing.",
        ChatFrame_AddMessageEventFilter = function(event, filter)
            client.chatFilters[event] = client.chatFilters[event] or {}
            table.insert(client.chatFilters[event], filter)
        end,
        C_Timer = { After = function(delay, fn) After(delay, fn, client) end },
        C_ChatInfo = {
            RegisterAddonMessagePrefix = function(prefix) client.prefixes[prefix] = true return 0 end,
            SendAddonMessage = function(...) return Send(client, false, ...) end,
            SendAddonMessageLogged = function(...)
                if client.noLogged then error("logged messages unavailable") end
                return Send(client, true, ...)
            end,
        },
        C_AddOns = { GetAddOnMetadata = function(_, field)
            if options.meta then return options.meta[field] end
            return "0.1-test8"
        end },

        IsInGuild = function() return client.guildName ~= nil end,
        GetGuildInfo = function() return client.guildName end,
        IsInInstance = function() return client.instance, client.instance and "party" or "none" end,
        IsTrialAccount = function() return client.trial and true or false end,
        IsVeteranTrialAccount = function() return false end,
        UnitName = function() return (name:match("^(%S+)")) end,
        UnitGUID = function() return "Player-" .. name end,
        UnitIsAFK = function() return client.afk end,
        UnitClass = function() return "Mage", "MAGE" end,
        RAID_CLASS_COLORS = { MAGE = { r = 0.25, g = 0.78, b = 0.92 } },
        GetCursorPosition = function() return client.cursorX or 0, client.cursorY or 0 end,
        IsShiftKeyDown = function() return client.shift == true end,
        GetNumGuildMembers = function() return client.guildName and #world.guilds[client.guildName] or 0, 0, 0 end,
        GetGuildRosterInfo = function(i)
            local member = world.guilds[client.guildName][i]
            local other = clients[member]
            return member, "", 0, 60, "", "", "", "", other ~= nil and other.online,
                "", "MAGE", 0, false, false, 0, false, "Player-" .. member
        end,
        SlashCmdList = {},
    }
    base._G = env
    setmetatable(env, { __index = function(_, key)
        if base[key] ~= nil then return base[key] end
        return _G[key]
    end })
    client.base = base
    local ns = {}
    for _, file in ipairs(FILES) do
        local chunk = assert(loadfile(ROOT .. file, "t", env))
        chunk("MaliGuildGames", ns)
    end
    client.ns = ns
    clients[client.full] = client
    if client.guildName then
        world.guilds[client.guildName] = world.guilds[client.guildName] or {}
        local members = world.guilds[client.guildName]
        local known = false
        for _, member in ipairs(members) do if member == name then known = true end end
        if not known then members[#members + 1] = name end
    end
    -- A system line reaches the chat window unless an addon's filter hides it.
    function client:System(line)
        for _, filter in ipairs(self.chatFilters.CHAT_MSG_SYSTEM or {}) do
            if filter(nil, "CHAT_MSG_SYSTEM", line) then return end
        end
        self.systemShown[#self.systemShown + 1] = line
    end
    function client:Login()
        Fire(self, "ADDON_LOADED", "MaliGuildGames")
        Fire(self, "PLAYER_LOGIN")
        Fire(self, "PLAYER_ENTERING_WORLD", true, false)
    end
    function client:Slash(message)
        env.SlashCmdList.MALIGUILDGAMES(message)
    end
    function client:Said(pattern)
        for _, line in ipairs(self.out) do
            if line:find(pattern) then return line end
        end
    end
    function client:Visible(frame)
        local node = frame
        while node do
            if not node.shown then return false end
            node = node.parent
        end
        return true
    end
    function client:Button(text)
        for _, frame in ipairs(self.frames) do
            local named = frame.text == text or (frame.label and frame.label.text == text)
            if frame.kind == "Button" and named and self:Visible(frame) then return frame end
        end
    end
    function client:Text(pattern)
        for _, frame in ipairs(self.frames) do
            if frame.kind == "FontString" and type(frame.text) == "string" and frame.text:find(pattern)
                and self:Visible(frame) then
                return frame.text
            end
        end
    end
    function client:ChatLog(index)
        local logs = {}
        for _, frame in ipairs(self.frames) do
            if frame.kind == "ScrollingMessageFrame" then logs[#logs + 1] = frame end
        end
        return logs[index or 1]
    end
    function client:Heard(pattern, index)
        local log = self:ChatLog(index)
        for _, line in ipairs(log and log.lines or {}) do
            if line:find(pattern) then return line end
        end
    end
    function client:Count(kind)
        local count = 0
        for _, message in ipairs(self.sent) do
            if message.text:match("^%d+:([A-Z]+)") == kind then count = count + 1 end
        end
        return count
    end
    return client
end

local function Run(seconds)
    local stop = now + seconds
    while now < stop do
        now = now + STEP
        -- Due messages arrive in the order they were sent, as one sender's do in the game.
        local due, waiting = {}, {}
        for _, delivery in ipairs(deliveries) do
            if delivery.at <= now then due[#due + 1] = delivery else waiting[#waiting + 1] = delivery end
        end
        deliveries = waiting
        for _, delivery in ipairs(due) do
            if delivery.to.prefixes[delivery.args[1]] then
                Fire(delivery.to, delivery.event, table.unpack(delivery.args))
            end
        end
        for _, client in pairs(clients) do
            local due = {}
            for i = #client.timers, 1, -1 do
                if client.timers[i].at <= now then
                    table.insert(due, 1, table.remove(client.timers, i))
                end
            end
            for _, timer in ipairs(due) do timer.fn() end
            for _, frame in ipairs(client.frames) do
                if frame.shown and frame.scripts.OnUpdate then frame.scripts.OnUpdate(frame, STEP) end
            end
        end
    end
end

local function Reset()
    now = 0
    clients = {}
    deliveries = {}
    world.guilds = {}
    world.drop = nil
end

local results = { passed = 0, failed = 0 }
local ONLY = os.getenv("ONLY")

local function Test(name, fn)
    if ONLY and not name:find(ONLY, 1, true) then return end
    Reset()
    local ok, err = pcall(fn)
    if ok then
        results.passed = results.passed + 1
        print("ok    " .. name)
    else
        results.failed = results.failed + 1
        print("FAIL  " .. name .. "\n      " .. tostring(err))
    end
end

local function Check(condition, message)
    if not condition then error(message, 2) end
end

Test("registers a prefix of 16 characters or fewer", function()
    local a = Client("Mali Gnosis")
    Check(a.prefixes.MaliGG, "prefix not registered")
    Check(a.ns.comm.Status().registered, "status says unregistered")
end)

Test("hello on login brings whispered replies", function()
    local a, b, c = Client("Mali Gnosis"), Client("Bob"), Client("Cara")
    b:Login()
    c:Login()
    Run(10)
    a:Login()
    Run(10)
    a:Slash("debug who")
    Check(a:Said("Bob, 0.1%-test8, online"), "Bob missing from who")
    Check(a:Said("Cara, 0.1%-test8, online"), "Cara missing from who")
    Check(b:Count("HERE") >= 1 and c:Count("HERE") >= 1, "replies not sent")
    for _, message in ipairs(b.sent) do
        if message.text:find(":HERE:") then
            Check(message.chatType == "WHISPER", "HERE should be a whisper")
        end
    end
end)

Test("ping measures a round trip", function()
    local a, b = Client("Mali Gnosis"), Client("Bob")
    a:Login()
    b:Login()
    Run(10)
    a:Slash("debug ping bob")
    Run(1)
    Check(a:Said("Pong from Bob in %d+ ms"), "no pong: " .. table.concat(a.out, " | "))
end)

Test("ping refuses offline, unknown and self", function()
    local a = Client("Mali Gnosis")
    Client("Carl", { online = false })
    a:Login()
    Run(1)
    a:Slash("debug ping carl")
    a:Slash("debug ping nobody")
    a:Slash("debug ping mali gnosis")
    Check(a:Said("Carl is offline"), "offline not caught")
    Check(a:Said("nobody isn't in your guild roster"), "unknown not caught")
    Check(a:Said("can't ping yourself"), "self not caught")
    Check(a:Count("PING") == 0, "sent a ping anyway")
end)

Test("ping times out when nobody answers", function()
    local a, b = Client("Mali Gnosis"), Client("Bob")
    a:Login()
    Run(1)
    b.prefixes = {}
    a:Slash("debug ping bob")
    Run(12)
    Check(a:Said("No answer from Bob"), "no timeout message")
end)

Test("queued guild messages never hit the server throttle", function()
    local a, b = Client("Mali Gnosis"), Client("Bob")
    a:Login()
    b:Login()
    Run(10)
    a.sent = {}
    a:Slash("debug burst 15")
    Run(25)
    Check(a:Count("BURST") == 15, "only " .. a:Count("BURST") .. " sent")
    Check(a.throttled == 0, "server throttled us " .. a.throttled .. " times")
    Check(b:Said("Burst from Mali Gnosis: received 15 of 15"), "receiver tally wrong")
    local last = a.sent[#a.sent].at - a.sent[1].at
    Check(last >= 4, "sent too fast: " .. last .. " s")
end)

Test("raw burst shows the server limit", function()
    local a = Client("Mali Gnosis")
    Client("Bob"):Login()
    a:Login()
    Run(10)
    a:Slash("debug burst raw 12")
    Check(a:Said("1%-9 Success, 10%-12 AddonMessageThrottle") or a:Said("1%-10 Success, 11%-12 AddonMessageThrottle"),
        "summary was: " .. tostring(a:Said("Raw burst")))
end)

Test("server throttle holds the queue and retries", function()
    local a, b = Client("Mali Gnosis"), Client("Bob")
    a:Login()
    b:Login()
    Run(10)
    a.server.tokens, a.server.at = 0, now
    a:Slash("debug burst 3")
    Run(25)
    Check(a:Count("BURST") == 3, "lost messages after throttle")
    Check(b:Said("received 3 of 3"), "receiver missed some")
end)

Test("lockdown pauses and then delivers", function()
    local a, b = Client("Mali Gnosis"), Client("Bob")
    a:Login()
    b:Login()
    Run(10)
    a.lockdownUntil = now + 3
    a:Slash("debug ping bob")
    Run(2)
    Check(not a:Said("Pong"), "sent during lockdown")
    Run(8)
    Check(a:Said("Pong from Bob"), "never sent after lockdown")
end)

Test("whispers inside an instance go through the limiter", function()
    local a, b = Client("Mali Gnosis"), Client("Bob")
    a:Login()
    b:Login()
    Run(10)
    a.instance = true
    a:Slash("debug burst raw 10")
    a:Slash("debug ping bob")
    Run(0.2)
    Check(a:Count("PING") == 0, "whisper skipped the limiter in an instance")
    Run(3)
    Check(a:Count("PING") == 1, "whisper never sent")
    Check(a.throttled == 0, "server throttled us")
end)

Test("trial accounts are told why and send nothing", function()
    local a = Client("Mali Gnosis", { trial = true })
    Client("Bob"):Login()
    a:Login()
    Run(10)
    a:Slash("debug ping bob")
    Check(a:Said("Trial and veteran accounts"), "no trial notice")
    Check(#a.sent == 0, "trial account sent messages")
end)

Test("ignores its own messages and unknown protocols", function()
    local a, b = Client("Mali Gnosis"), Client("Bob")
    a:Login()
    b:Login()
    Run(10)
    Fire(a, "CHAT_MSG_ADDON", "MaliGG", "3:PING:5", "WHISPER", "Mali Gnosis")
    Fire(a, "CHAT_MSG_ADDON", "MaliGG", "4:PING:5", "WHISPER", "Bob")
    Run(1)
    Check(a:Count("PONG") == 0, "answered its own or a future-protocol ping")
end)

Test("a newer protocol in hello gets an update notice", function()
    local a = Client("Mali Gnosis")
    Client("Bob"):Login()
    a:Login()
    Run(10)
    Fire(a, "CHAT_MSG_ADDON", "MaliGG", "3:HELLO:0.2", "GUILD", "Bob")
    Check(a:Said("Bob has a newer version of Mali's Tavern %("), "no update notice")
end)

Test("own hello is ignored and never whispered back", function()
    local a = Client("Mali Gnosis")
    Client("Bob"):Login()
    a:Login()
    Run(10)
    a:Slash("debug hello")
    Run(5)
    Check(#a.badWhispers == 0, "whispered " .. tostring(a.badWhispers[1]))
    Check(a:Count("HERE") <= 1, "answered its own hello")
end)

Test("names with spaces and odd case match", function()
    local a = Client("Mali Gnosis")
    local b = Client("Bob Stone")
    a:Login()
    b:Login()
    Run(10)
    a:Slash("debug ping  bob STONE ")
    Run(1)
    Check(a:Said("Pong from Bob Stone in %d+ ms"), "no pong: " .. table.concat(a.out, " | "))
    Check(#b.badWhispers == 0, "whispered a wrong name")
    a.out = {}
    a:Slash("debug who")
    Check(a:Said("Bob Stone, 0.1%-test8, online"), "who lists the wrong name")
end)

Test("recognizes itself by roster GUID though UnitName is the first name only", function()
    local a, b = Client("Mali Gnosis"), Client("Ithras Grimvalor")
    a:Login()
    b:Login()
    Run(10)
    Check(a.env.MaliGuildGamesDB and a.ns.IsMe("Mali Gnosis"), "didn't learn its full name")
    a:Slash("debug ping mali gnosis")
    Check(a:Said("can't ping yourself"), "pinged itself")
    a.out = {}
    a:Slash("debug who")
    Check(not a:Said("  Mali Gnosis,"), "listed itself in who")
    Check(a:Said("  Ithras Grimvalor,"), "lost Ithras")
    a.out = {}
    a:Slash("debug burst 3")
    Run(25)
    Check(not a:Said("Burst from Mali Gnosis"), "counted its own burst")
    Check(b:Said("Burst from Mali Gnosis: received 3 of 3"), "Ithras missed the burst")
end)

Test("the hello echo identifies it when the roster has no GUIDs", function()
    local a = Client("Mali Gnosis")
    Client("Bob Stone"):Login()
    a.base.GetGuildRosterInfo = function() return nil end
    a:Login()
    Run(10)
    Check(a.ns.IsMe("Mali Gnosis"), "hello echo didn't identify it")
    a:Slash("debug who")
    Check(not a:Said("  Mali Gnosis,"), "listed itself in who")
end)

Test("hyphenated surnames are kept whole", function()
    local a = Client("Mali Gnosis")
    local b = Client("Rinnah Vale-Dawn")
    a:Login()
    b:Login()
    Run(10)
    a:Slash("debug ping rinnah vale-dawn")
    Run(1)
    Check(a:Said("Pong from Rinnah Vale%-Dawn"), "no pong: " .. table.concat(a.out, " | "))
end)

-- The lobby opens on the room; these tests read the list's rows.
local function ListView(...)
    for _, client in ipairs({ ... }) do client.ns.db.lobbyView = "list" end
end

local function Pair()
    local a, b = Client("Mali Gnosis"), Client("Ithras Grimvalor")
    a:Login()
    b:Login()
    Run(10)
    return a, b
end

local function Seats(client, id)
    local t = client.ns.tables.Get(id)
    local out = {}
    for i, seated in ipairs(t.seats) do out[i] = seated or "-" end
    return table.concat(out, ",")
end

Test("a new table shows up in everyone's lobby", function()
    local a, b = Pair()
    Check(a.ns.tables.Create("chess", true, true), "create failed")
    Run(3)
    local t = a.ns.tables.Mine()
    local seen = b.ns.tables.Get(t.id)
    Check(seen and seen.host == "Mali Gnosis", "Ithras doesn't see it")
    Check(b.ns.tables.Name(seen) == "Mali's table", "name was " .. b.ns.tables.Name(seen))
    Check(Seats(b, t.id) == "Mali Gnosis,-", "seats " .. Seats(b, t.id))
end)

Test("sitting fills the seat and the host starts the game", function()
    local a, b = Pair()
    a.ns.tables.Create("chess", true, true)
    Run(3)
    local id = a.ns.tables.Mine().id
    Check(not a.ns.tables.Start(), "started with an empty seat")
    Check(b.ns.tables.Sit(id, 0), "sit refused")
    Run(3)
    Check(Seats(a, id) == "Mali Gnosis,Ithras Grimvalor", "host seats " .. Seats(a, id))
    Check(Seats(b, id) == "Mali Gnosis,Ithras Grimvalor", "guest seats " .. Seats(b, id))
    Check(a.ns.tables.Mine().state == "full", "not full")
    Check(not b.ns.tables.Start(), "a guest could start")
    Check(a.ns.tables.Start(), "host couldn't start")
    Run(3)
    Check(b.ns.tables.Get(id).state == "playing", "guest didn't see the start")
    Check(a.ns.tables.StatusOf("Ithras Grimvalor") == "playing", "status not playing")
end)

Test("two players racing for the last seat", function()
    local a, b = Pair()
    local c = Client("Cara Wynd")
    c:Login()
    Run(10)
    a.ns.tables.Create("chess", true, true)
    Run(3)
    local id = a.ns.tables.Mine().id
    b.ns.tables.Sit(id, 2)
    c.ns.tables.Sit(id, 2)
    Run(3)
    Check(Seats(a, id) == "Mali Gnosis,Ithras Grimvalor" or Seats(a, id) == "Mali Gnosis,Cara Wynd", "seats " .. Seats(a, id))
    local loser = (Seats(a, id):find("Cara") and b) or c
    Check(loser:Said("That seat was just taken"), "loser not told")
    Check(not loser.ns.tables.Pending(), "loser stuck pending")
end)

Test("private tables need an invite", function()
    local a, b = Pair()
    a.ns.tables.Create("chess", false, true)
    Run(3)
    local id = a.ns.tables.Mine().id
    Check(not b.ns.tables.Sit(id, 0), "sat at a private table")
    Check(b:Said("That table is private"), "no private notice")
    b.ns.comm.Send("SIT", "WHISPER", "Mali Gnosis", { id, 0 })
    Run(2)
    Check(Seats(a, id) == "Mali Gnosis,-", "host seated a forged request")
    Check(a.ns.tables.Invite("Ithras Grimvalor"), "invite refused")
    Run(1)
    Check(b.ns.tables.Incoming(), "no invite")
    Check(b:Said("Mali Gnosis invites you to a game of Chess"), "no invite notice")
    Check((b.sounds or 0) == 1, "no sound")
    b.ns.tables.AcceptInvite()
    Run(3)
    Check(Seats(a, id) == "Mali Gnosis,Ithras Grimvalor", "not seated after accepting")
end)

Test("declined and busy invites", function()
    local a, b = Pair()
    local c = Client("Cara Wynd")
    c:Login()
    Run(10)
    a.ns.tables.Create("chess", false, true)
    Run(3)
    a.ns.tables.Invite("Ithras Grimvalor")
    Run(1)
    b.ns.tables.DeclineInvite()
    Run(1)
    Check(a:Said("Ithras Grimvalor declined your invite"), "no decline notice")
    -- Alone at your own table before a game isn't busy: accepting closes it and moves you over.
    b.ns.tables.Create("chess", true, true)
    Run(3)
    local own = b.ns.tables.Mine().id
    a.ns.tables.Invite("Ithras Grimvalor")
    Run(1)
    Check(b.ns.tables.Incoming() and not a:Said("busy") and not a:Said("sitting at another table"),
        "an invite bounced off someone alone at their own table")
    b.ns.tables.AcceptInvite()
    Run(3)
    Check(Seats(a, a.ns.tables.Mine().id) == "Mali Gnosis,Ithras Grimvalor" and not b.ns.tables.Get(own),
        "accepting didn't close the empty table and move over")
    -- Someone at a table with another player is busy, and the notice says why.
    b.ns.tables.Leave()
    Run(2)
    b.ns.tables.Create("chess", true, true)
    Run(3)
    c.ns.tables.Sit(b.ns.tables.Mine().id, 0)
    Run(3)
    a.ns.tables.Invite("Ithras Grimvalor")
    Run(1)
    Check(a:Said("Ithras Grimvalor is sitting at another table right now"), "no busy notice for a full table")
    -- Someone already answering another invite is told apart, and the same inviter asking twice isn't busy.
    c.ns.tables.Leave()
    b.ns.tables.Leave()
    Run(2)
    c.ns.tables.Create("chess", false, true)
    Run(3)
    c.ns.tables.Invite("Ithras Grimvalor")
    Run(1)
    a.ns.tables.Invite("Ithras Grimvalor")
    Run(1)
    Check(a:Said("Ithras Grimvalor is answering another invite"), "no notice for an open invite")
    c.ns.tables.Invite("Ithras Grimvalor")
    Run(1)
    Check(not c:Said("busy") and not c:Said("answering another invite") and b.ns.tables.Incoming(),
        "a second invite from the same player was turned away")
end)

Test("an invite in combat waits, and invites expire", function()
    local a, b = Pair()
    a.ns.tables.Create("chess", false, true)
    Run(3)
    b.combat = true
    a.ns.tables.Invite("Ithras Grimvalor")
    Run(1)
    Check(not b.ns.tables.Incoming(), "shown during combat")
    b.combat = false
    Fire(b, "PLAYER_REGEN_ENABLED")
    Check(b.ns.tables.Incoming(), "not shown after combat")
    Run(62)
    Check(b:Said("The invite from Mali Gnosis expired"), "never expired")
    Check(not b.ns.tables.Incoming(), "still pending")
end)

Test("watching", function()
    local a, b = Pair()
    a.ns.tables.Create("chess", true, true)
    Run(3)
    local id = a.ns.tables.Mine().id
    Check(b.ns.tables.Watch(id), "watch refused")
    Run(3)
    Check(a.ns.tables.Mine().watcherCount == 1, "host count wrong")
    Check(b.ns.tables.Get(id).watcherCount == 1, "guest count wrong")
    Check(b.ns.tables.StatusOf("Ithras Grimvalor") == "watching", "not watching")
    b.ns.tables.Leave()
    Run(3)
    Check(a.ns.tables.Mine().watcherCount == 0, "watcher not removed")
    a.ns.tables.Leave()
    a.ns.tables.Create("chess", true, false)
    Run(3)
    Check(not b.ns.tables.Watch(a.ns.tables.Mine().id), "watched a no-watchers table")
end)

Test("leaving a seat, and the host closing the table", function()
    local a, b = Pair()
    a.ns.tables.Create("chess", true, true)
    Run(3)
    local id = a.ns.tables.Mine().id
    b.ns.tables.Sit(id, 0)
    Run(3)
    b.ns.tables.Leave()
    Run(3)
    Check(Seats(a, id) == "Mali Gnosis,-", "seat not freed")
    b.ns.tables.Sit(id, 0)
    Run(3)
    a.ns.tables.Leave()
    Run(2)
    Check(not b.ns.tables.Get(id), "table still listed")
    Check(b:Said("Mali's table closed"), "seated guest not told")
end)

Test("the host reloading or going offline closes the table", function()
    local a, b = Pair()
    a.ns.tables.Create("chess", true, true)
    Run(3)
    local id = a.ns.tables.Mine().id
    a:Slash("debug hello")
    Run(1)
    Check(b.ns.tables.Get(id), "dropped the table before the host could come back")
    world.drop = function(text, to) return to == b end
    Run(25)
    Check(not b.ns.tables.Get(id), "kept a table whose host never came back")
    world.drop = nil
    a.ns.tables.Leave()
    a.ns.tables.Create("chess", true, true)
    Run(3)
    id = a.ns.tables.Mine().id
    b.ns.tables.Sit(id, 0)
    Run(3)
    a.online = false
    world.drop = function(text, to) return to == b end
    Fire(b, "GUILD_ROSTER_UPDATE")
    Check(b.ns.tables.Get(id), "dropped a host heard from seconds ago on the roster's word alone")
    Run(35)
    world.drop = nil
    Check(not b.ns.tables.Get(id), "kept an offline host's table")
    Check(b:Said("went offline"), "not told why")
end)

Test("a seated guest going offline frees the seat", function()
    local a, b = Pair()
    a.ns.tables.Create("chess", true, true)
    Run(3)
    local id = a.ns.tables.Mine().id
    b.ns.tables.Sit(id, 0)
    Run(3)
    b.online = false
    Fire(a, "GUILD_ROSTER_UPDATE")
    Run(35)
    Check(Seats(a, id) == "Mali Gnosis,-", "seat kept")
end)

Test("late arrivals see existing tables", function()
    local a, b = Pair()
    a.ns.tables.Create("chess", true, true)
    Run(3)
    local c = Client("Cara Wynd")
    c:Login()
    Run(10)
    Check(c.ns.tables.Get(a.ns.tables.Mine().id), "late arrival missed the table")
end)

Test("table announcements stay under the guild limit", function()
    local a, b = Pair()
    a.ns.tables.Create("chess", true, true)
    Run(3)
    local id = a.ns.tables.Mine().id
    a.sent = {}
    for _ = 1, 15 do
        b.ns.tables.Sit(id, 0)
        Run(0.3)
        b.ns.tables.Leave()
        Run(0.3)
    end
    Run(5)
    local guild = 0
    for _, message in ipairs(a.sent) do
        if message.chatType == "GUILD" then guild = guild + 1 end
    end
    Check(guild <= 7, guild .. " guild announcements in about 14 s")
    Check(a.throttled == 0, "throttled")
    Check(Seats(b, id) == "Mali Gnosis,-", "final state wrong: " .. Seats(b, id))
end)

Test("hosts with the same first name show full names", function()
    local a, b = Client("Mali Gnosis"), Client("Mali Thorn")
    local c = Client("Cara Wynd")
    a:Login() b:Login() c:Login()
    Run(10)
    a.ns.tables.Create("chess", true, true)
    b.ns.tables.Create("chess", true, true)
    Run(3)
    local names = {}
    for _, t in pairs(c.ns.tables.All()) do names[#names + 1] = c.ns.tables.Name(t) end
    table.sort(names)
    Check(names[1] == "Mali Gnosis's table" and names[2] == "Mali Thorn's table", table.concat(names, " / "))
end)

Test("away status and class colors", function()
    local a, b = Pair()
    b.afk = true
    Fire(b, "PLAYER_FLAGS_CHANGED", "player")
    Run(1)
    Check(a.ns.tables.StatusOf("Ithras Grimvalor") == "away", "not away")
    local r, g = a.ns.ClassColor("Ithras Grimvalor")
    Check(r == 0.25 and g == 0.78, "class color wrong")
    Check(a.ns.Initial("Hildäs Brightoath") == "H", "initial wrong")
    Check(a.ns.Initial("Ásta Vel") == "Á", "multibyte initial wrong")
end)

Test("debug chat check sees logged messages come back", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(10)
    a:Slash("debug chat")
    Run(1)
    Check(a:Said("Logged message came back"), table.concat(a.out, " | "))
end)

Test("lobby and table windows work end to end", function()
    local a, b = Pair()
    ListView(a, b)
    a:Slash("")
    b:Slash("")
    Run(1)
    Check(b:Text("No tables yet"), "no empty table message")
    Check(a:Text("^Ithras Grimvalor$"), "Ithras not in players")
    a:Button("New table"):Click()
    a:Button("Create"):Click()
    Run(3)
    Check(a:Text("Waiting for players"), "no table window")
    Check(b:Text("^Mali's table$"), "table not in Ithras's lobby")
    b:Button("Sit"):Click()
    Run(3)
    Check(b:Text("Waiting for Mali to start"), "Ithras's table window: " .. tostring(b:Text("Everyone")))
    Check(a:Text("Everyone's seated. Start"), "host not told")
    local start = a:Button("Start")
    Check(start and start:IsEnabled(), "start not enabled")
    start:Click()
    Run(3)
    Check(b:Text("Mali is thinking"), "guest didn't see the start")
    Check(a:Text("Your turn"), "host not told it's their turn")
    a:Button("Resign"):Click()
    Run(1)
    a:Button("Really resign?"):Click()
    Run(3)
    Check(b:Text("Mali resigned. You win!"), "guest didn't see the resign: " .. tostring(b:Text("resigned")))
    Check(a:Button("Rematch"), "no rematch button")
    Check(not b:Button("Leave seat"), "table window stayed up behind the game")
    b.env.MaliGuildGamesGamechess:Hide()
    b:Button("Leave seat"):Click()
    Run(3)
    Check(a:Text("Waiting for players"), "host not back to waiting")
    Check(not b:Text("You're in the lobby") and not b:Button("Flavor"), "the old footer is back")
end)

Test("invite from the table window's Invite panel and accept from the invite box", function()
    local a, b = Pair()
    a.ns.tables.Create("chess", false, true)
    Run(3)
    a.ns.tableWindow.invite:Click()
    local panel = a.ns.tableWindow.invitePanel
    Check(a:Visible(panel), "the Invite panel didn't open")
    local row
    for _, r in ipairs(panel.rows) do if r.player == "Ithras Grimvalor" and a:Visible(r) then row = r end end
    Check(row, "Ithras isn't offered in the Invite panel")
    row.button:Click()
    Check(row.button.label.text == "Invited" and not row.button:IsEnabled(), "the row didn't say Invited")
    Run(1)
    Check(b:Text("invites you to a game of Chess"), "no invite panel")
    b:Button("Accept"):Click()
    Run(3)
    Check(b:Text("Waiting for Mali to start"), "not seated via the panel")
end)

local function Tree(frame, out)
    out = out or {}
    out[#out + 1] = frame
    for _, child in ipairs(frame.children) do Tree(child, out) end
    return out
end

local function Above(top, bottom)
    local lowest, highest = math.huge, -math.huge
    for _, f in ipairs(Tree(top)) do lowest = math.min(lowest, f:GetFrameLevel()) end
    for _, f in ipairs(Tree(bottom)) do highest = math.max(highest, f:GetFrameLevel()) end
    return top:GetFrameStrata() == bottom:GetFrameStrata() and lowest > highest, lowest, highest
end

Test("the clicked window sits wholly above the other", function()
    local a = Pair()
    a:Slash("")
    a.ns.tables.Create("chess", true, true)
    Run(1)
    local lobby = a.ns.lobbyWindow
    local tableWindow = a.ns.tableWindow
    Check(tableWindow and a:Visible(tableWindow), "no table window")
    local ok, low, high = Above(tableWindow, lobby)
    Check(ok, "table window not above lobby: " .. low .. " vs " .. high)
    for _, hook in ipairs(lobby.hooks.OnMouseDown or {}) do hook(lobby) end
    ok, low, high = Above(lobby, tableWindow)
    Check(ok, "lobby not raised by a click: " .. low .. " vs " .. high)
end)

local function Lines(client, scope)
    return table.concat(client.ns.chat.Lines(scope), "\n")
end

Test("lobby chat reaches everyone, colons and all", function()
    local a, b = Pair()
    Check(a.ns.chat.Send("lobby", "anyone up for a game? 3:00 works"), "send refused")
    Run(1)
    Check(Lines(b, "lobby"):find("Grimvalor") == nil and Lines(b, "lobby"):find("Mali Gnosis|r: anyone up for a game%? 3:00 works"),
        "Ithras saw: " .. Lines(b, "lobby"))
    Check(select(2, Lines(a, "lobby"):gsub("anyone up", "")) == 1, "own line missing or doubled: " .. Lines(a, "lobby"))
    local logged = false
    for _, message in ipairs(a.sent) do
        if message.text:find(":CHAT:") then logged = message.logged end
    end
    Check(logged, "chat wasn't sent logged")
end)

Test("chat falls back to plain messages when logged ones fail", function()
    local a, b = Pair()
    a.noLogged = true
    a.ns.chat.Send("lobby", "hello")
    Run(1)
    Check(Lines(b, "lobby"):find("hello"), "fallback didn't deliver")
end)

Test("table chat stays at the table", function()
    local a, b = Pair()
    local c, d = Client("Cara Wynd"), Client("Dorn Ash")
    c:Login() d:Login()
    Run(10)
    a.ns.tables.Create("chess", true, true)
    Run(3)
    local id = a.ns.tables.Mine().id
    b.ns.tables.Sit(id, 0)
    d.ns.tables.Watch(id)
    Run(3)
    b.ns.chat.Send("table", "gl hf")
    Run(1)
    Check(Lines(a, "table"):find("gl hf"), "host missed it")
    Check(Lines(d, "table"):find("gl hf"), "watcher missed it")
    Check(not Lines(c, "table"):find("gl hf") and not Lines(c, "lobby"):find("gl hf"), "lobby player saw table chat")
    b.ns.tables.Leave()
    Run(3)
    Check(Lines(b, "table") == "", "table chat kept after leaving")
    Check(not b.ns.chat.Send("table", "anyone?"), "sent table chat with no table")
end)

Test("table chat goes only to the people at the table, by whisper", function()
    local a, b = Pair()
    local c, d = Client("Kesh Ironvow"), Client("Lyra Fenwick")
    c:Login()
    d:Login()
    Run(10)
    Check(a.ns.tables.Create("holdem", true, true), "no table")
    Run(2)
    local id = a.ns.tables.Mine().id
    Check(b.ns.tables.Sit(id, 2), "b didn't sit")
    Run(3)
    Check(d.ns.tables.Watch(id), "d didn't watch")
    Run(3)
    local before = #a.sent
    a.ns.chat.Send("table", "between us")
    Run(3)
    Check(Lines(b, "table"):find("between us", 1, true), "the seated player didn't hear it")
    Check(Lines(d, "table"):find("between us", 1, true), "the watching guildmate didn't hear it")
    local whispers = {}
    for i = before + 1, #a.sent do
        local message = a.sent[i]
        if message.text:find("TCHAT", 1, true) then
            Check(message.chatType == "WHISPER", "table chat went out on " .. message.chatType)
            whispers[message.target] = true
        end
    end
    Check(whispers["Ithras Grimvalor"] and whispers["Lyra Fenwick"] and not whispers["Kesh Ironvow"],
        "the whispers didn't go to exactly the table")
    Check(not Lines(c, "table"):find("between us", 1, true), "a guildmate away from the table saw it")
    b.ns.chat.Send("table", "right back")
    Run(3)
    Check(Lines(a, "table"):find("right back", 1, true) and Lines(d, "table"):find("right back", 1, true),
        "a guest's chat didn't reach the host and the watcher")
end)

Test("ignored players stay quiet", function()
    local a, b = Pair()
    b.ignored = { ["Mali Gnosis"] = true }
    a.ns.chat.Send("lobby", "hi all")
    Run(1)
    Check(not Lines(b, "lobby"):find("hi all"), "ignored player shown")
end)

Test("chat can't inject UI codes, and long lines are trimmed", function()
    local a, b = Pair()
    Fire(b, "CHAT_MSG_ADDON", "MaliGG", "3:CHAT:x1:|cffff0000red|r and |Hitem:1|h[x]|h || done", "GUILD", "Mali Gnosis")
    local line = Lines(b, "lobby")
    Check(not line:find("|cffff0000") and not line:find("|H"), "escape codes got through: " .. line)
    Check(line:find("|| done"), "literal pipe lost: " .. line)
    a.ns.chat.Send("lobby", string.rep("é", 150))
    Run(1)
    local long = Lines(b, "lobby"):match("Mali Gnosis|r: ([\195\169]+)$")
    Check(long and #long <= 200 and #long % 2 == 0, "bad trim: " .. tostring(long and #long))
end)

Test("a message that can't go out says so", function()
    local a = Pair()
    a.lockdownUntil = now + 500
    a.ns.chat.Send("lobby", "hello?")
    Run(125)
    Check(Lines(a, "lobby"):find("didn't go out"), Lines(a, "lobby"))
end)

Test("typing in the lobby and table chat boxes", function()
    local a, b = Pair()
    a:Slash("")
    b:Slash("")
    Run(1)
    local input
    for _, f in ipairs(a.frames) do
        if f.kind == "EditBox" and a:Visible(f) then input = f end
    end
    input:SetText("o/ evening")
    input.scripts.OnEnterPressed(input)
    Run(1)
    Check(b:Heard("o/ evening"), "Ithras's lobby log didn't show it")
    Check(input:GetText() == "", "box not cleared")
    a.ns.tables.Create("chess", true, true)
    Run(3)
    b.ns.tables.Sit(a.ns.tables.Mine().id, 0)
    Run(3)
    local boxes = {}
    for _, f in ipairs(b.frames) do
        if f.kind == "EditBox" and b:Visible(f) then boxes[#boxes + 1] = f end
    end
    Check(#boxes == 2, "expected lobby and table chat boxes, found " .. #boxes)
    boxes[2]:SetText("ready")
    boxes[2].scripts.OnEnterPressed(boxes[2])
    Run(1)
    Check(a:Heard("ready", 2), "host's table log didn't show it")
    Check(not a:Heard("ready", 1), "table chat landed in the lobby log")
    Check(a:Text("Waiting for Mali to start") == nil and a:Text("Everyone's seated. Start"), "status line missing")
end)

local function Game()
    local a, b = Pair()
    a.ns.tables.Create("chess", true, true)
    Run(3)
    local id = a.ns.tables.Mine().id
    b.ns.tables.Sit(id, 0)
    Run(3)
    a.ns.tables.Start()
    Run(2)
    return a, b, id
end

local function Board(client)
    local match = client.ns.match.Current()
    return match and client.ns.games.chess.Save(match.state)
end

-- The quickest win for the first player: white mates on the seventh move.
local MATE = { "e2e4", "e7e5", "d1h5", "b8c6", "f1c4", "g8f6", "h5f7" }
local OPENING = { "e2e4", "e7e5", "g1f3", "b8c6" }

local function Line(list, first, last)
    return { (table.unpack or unpack)(list, first, last or #list) }
end

local function Moves(a, b, moves)
    for i, move in ipairs(moves) do
        local mover = (i % 2 == 1) and a or b
        Check(mover.ns.match.Play(move), "move " .. i .. " (" .. move .. ") refused")
        Run(1)
    end
end

Test("a full game: both boards agree and the winner is shown", function()
    local a, b = Game()
    Check(b.ns.match.Current() and b.ns.match.Current().first == 1, "guest has no game")
    Check(not b.ns.match.Play("e7e5"), "guest moved out of turn")
    Moves(a, b, MATE)
    Check(Board(a) == Board(b), "boards differ")
    Check(a.ns.match.Current().result.winner == 1 and b.ns.match.Current().result.winner == 1, "no winner")
    Check(a.ns.tables.Mine().state == "full", "table still playing")
    Run(3)
    Check(b.ns.tables.Get(a.ns.tables.Mine().id).state == "full", "guest table still playing")
end)

Test("rematch alternates who goes first", function()
    local a, b = Game()
    Moves(a, b, MATE)
    Check(a.ns.tables.Start(), "rematch refused")
    Run(2)
    Check(a.ns.match.Current().first == 2 and b.ns.match.Current().first == 2, "seat 2 should start game 2")
    Check(not a.ns.match.Play("e2e4") and b.ns.match.Play("e2e4"), "wrong player moved first")
end)

Test("watchers see every move", function()
    local a, b, id = Game()
    local d = Client("Dorn Ash")
    d:Login()
    Run(10)
    d.ns.tables.Watch(id)
    Run(8)
    Moves(a, b, Line(OPENING, 1, 3))
    Check(Board(d) == Board(a), "watcher board differs: " .. tostring(Board(d)))
end)

Test("a lost move is sent again", function()
    local a, b = Game()
    local dropped = 0
    world.drop = function(text, to)
        if to == b and text:find(":MOVE:") and dropped < 2 then dropped = dropped + 1 return true end
    end
    a.ns.match.Play("e2e4")
    Run(1)
    Check(b.ns.match.Current().seq == 0, "the drop didn't happen")
    Run(4)
    Check(Board(a) == Board(b), "resend didn't arrive")
    Check(#(a.ns.match.Current().pending or {}) == 0, "still waiting for an ack")
end)

Test("a guest's lost winning move is sent again, so the host sees the game end", function()
    local a, b = Game()
    local FOOL = { "f2f3", "e7e5", "g2g4", "d8h4" }
    local dropping = true
    world.drop = function(text, to)
        return dropping and to == a and text:find(":MOVE:") and text:find("d8h4", 1, true) and true or false
    end
    Moves(a, b, Line(FOOL, 1, 3))
    Check(b.ns.match.Play("d8h4"), "the winning move was refused")
    Run(1)
    dropping = false
    Check(not a.ns.match.Current().result, "the drop didn't happen")
    Run(6)
    Check(a.ns.match.Current().result and a.ns.match.Current().result.winner == 2, "the host never saw the end")
end)

Test("a duplicated move is applied once", function()
    local a, b = Game()
    a.ns.match.Play("e2e4")
    Run(1)
    for _, message in ipairs(a.sent) do
        if message.text:find(":MOVE:") then
            Fire(b, "CHAT_MSG_ADDON", "MaliGG", message.text, "GUILD", "Mali Gnosis")
        end
    end
    Check(#b.ns.match.Current().state.moves == 1, "applied twice")
end)

Test("forged and out-of-turn moves are ignored", function()
    local a, b, id = Game()
    Fire(a, "CHAT_MSG_ADDON", "MaliGG", "3:MOVE:" .. id .. ":1:1:2:e2e4:0000", "GUILD", "Ithras Grimvalor")
    Fire(a, "CHAT_MSG_ADDON", "MaliGG", "3:MOVE:" .. id .. ":1:1:1:e2e4:0000", "GUILD", "Ithras Grimvalor")
    Check(#a.ns.match.Current().state.moves == 0, "host applied a bad move")
end)

Test("boards that disagree resync from the host", function()
    local a, b = Game()
    Moves(a, b, Line(OPENING, 1, 2))
    b.ns.games.chess.Apply(b.ns.match.Current().state, nil, "a2a3")
    a.ns.match.Play("g1f3")
    Run(8)
    Check(Board(a) == Board(b), "still out of sync: " .. Board(a) .. " vs " .. Board(b))
end)

Test("resigning and leaving mid-game", function()
    local a, b = Game()
    b.ns.tables.Leave()
    Run(3)
    Check(a.ns.match.Current().result and a.ns.match.Current().result.winner == 1, "leaving didn't count as resigning")
end)

Test("a guest going offline mid-game ends it", function()
    local a, b = Game()
    b.online = false
    Fire(a, "GUILD_ROSTER_UPDATE")
    Check(not a.ns.match.Current().result, "ended on a roster blip while the guest was active")
    Run(35)
    local result = a.ns.match.Current().result
    Check(result and result.left == 2 and result.winner == 1, "game not ended as a forfeit")
end)

Test("a guest who reloads mid-game keeps the seat and the game", function()
    local a, b, id = Game()
    Moves(a, b, Line(OPENING, 1, 3))
    local b2 = Client("Ithras Grimvalor")
    b2:Login()
    Run(10)
    Check(a.ns.tables.SeatOf(a.ns.tables.Mine(), "Ithras Grimvalor"), "seat freed on reload")
    Check(Board(b2) == Board(a), "game not restored: " .. tostring(Board(b2)))
    Check(b2.ns.match.Play("b8c6"), "can't continue after reload")
    Run(1)
    Check(Board(a) == Board(b2), "boards differ after continuing")
end)

Test("a host who reloads mid-game brings the table and game back", function()
    local a, b, id = Game()
    Moves(a, b, Line(OPENING, 1, 2))
    local saved = a.env.MaliGuildGamesCharDB
    local a2 = Client("Mali Gnosis")
    a2.env.MaliGuildGamesCharDB = saved
    a2:Login()
    Run(12)
    Check(a2.ns.tables.Mine() and a2.ns.tables.Mine().id == id, "table not restored")
    Check(b.ns.tables.Get(id), "guest lost the table during the reload")
    Check(Board(a2) == Board(b), "game not restored: " .. tostring(Board(a2)) .. " vs " .. tostring(Board(b)))
    Check(a2.ns.match.Play("g1f3"), "host can't continue")
    Run(1)
    Check(Board(a2) == Board(b), "boards differ after continuing")
end)

local function Find(client, test)
    for _, f in ipairs(client.frames) do
        if test(f) then return f end
    end
end

local function VisibleRows(client)
    local count = 0
    for _, f in ipairs(client.frames) do
        if f.picture and f.parent == client.ns.lobbyWindow then count = count + 1 end
    end
    return count
end

Test("dragging the lobby bigger makes room for more rows, and the size is kept", function()
    local a = Pair()
    ListView(a)
    a:Slash("")
    local lobby = a.ns.lobbyWindow
    local before = VisibleRows(a)
    lobby:SetSize(800, 900)
    Check(VisibleRows(a) > before, "no extra table rows: " .. before .. " -> " .. VisibleRows(a))
    lobby.grip.scripts.OnMouseUp(lobby.grip)
    local saved = a.env.MaliGuildGamesCharDB.sizes.lobby
    Check(saved and saved[1] == 800 and saved[2] == 900, "size not saved")
    lobby:SetSize(100, 100)
    lobby:ApplyBounds()
    Check(lobby:GetWidth() >= 620 and lobby:GetHeight() >= 460, "shrank below the minimum")
end)

Test("the lobby's grip sizes it from where you press, with no jump, however full it is", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    a:Slash("debug conjure")
    for _, game in ipairs({ "chess", "darts", "holdem", "billiards", "hearts" }) do a:Slash("debug conjure " .. game) end
    a:Slash("debug conjure players 20")
    a.ns.ToggleLobby()
    local lobby = a.ns.lobbyWindow
    lobby:SetSize(800, 600)
    Run(0.5)
    lobby.top = 900
    a.cursorX, a.cursorY = 798, 302
    a.mouseDown = true
    lobby.grip.scripts.OnMouseDown(lobby.grip, "LeftButton")
    local p = lobby.points[1]
    Check(p[1] == "TOPLEFT" and p[3] == "BOTTOMLEFT" and p[4] == 0 and p[5] == 900, "the window didn't keep its corner")
    for _ = 1, 5 do Run(0.05) end
    Check(lobby:GetWidth() == 800 and lobby:GetHeight() == 600, "the window jumped on the click: "
        .. lobby:GetWidth() .. "x" .. lobby:GetHeight())
    a.cursorX, a.cursorY = 898, 252
    Run(0.05)
    Check(lobby:GetWidth() == 900 and lobby:GetHeight() == 650, "the size doesn't follow the mouse: "
        .. lobby:GetWidth() .. "x" .. lobby:GetHeight())
    a.cursorX, a.cursorY = 5000, -5000
    Run(0.05)
    Check(lobby:GetWidth() == 1500 and lobby:GetHeight() == 900, "the size went past its limit or the screen: "
        .. lobby:GetWidth() .. "x" .. lobby:GetHeight())
    a.cursorX, a.cursorY = -5000, 5000
    Run(0.05)
    Check(lobby:GetWidth() == 760 and lobby:GetHeight() == 560, "the size went under its minimum")
    a.cursorX, a.cursorY = 898, 252
    a.mouseDown = false
    lobby.grip.scripts.OnMouseUp(lobby.grip)
    Check(lobby.grip.scripts.OnUpdate == nil, "still sizing after letting go")
    local saved, point = a.env.MaliGuildGamesCharDB.sizes.lobby, a.env.MaliGuildGamesCharDB.lobbyPoint
    Check(saved[1] == 900 and saved[2] == 650, "the new size wasn't kept")
    Check(point and point[1] == "TOPLEFT" and point[2] == "BOTTOMLEFT" and point[4] == 900, "the window's place wasn't kept")
    a.cursorX, a.cursorY = 0, 0
    Run(0.2)
    Check(lobby:GetWidth() == 900, "the size still follows the mouse after letting go")
    lobby.grip.scripts.OnMouseDown(lobby.grip, "RightButton")
    Check(lobby.grip.scripts.OnUpdate == nil, "a right click sizes the window")
    a.mouseDown = true
    lobby.grip.scripts.OnMouseDown(lobby.grip, "LeftButton")
    lobby:Hide()
    lobby.grip.scripts.OnHide(lobby.grip)
    Check(lobby.grip.drag == nil and lobby.grip.scripts.OnUpdate == nil, "closing the window mid-drag left it sizing")
    lobby:Show()
    lobby.grip.scripts.OnMouseDown(lobby.grip, "LeftButton")
    a.mouseDown = false
    a.cursorX, a.cursorY = 1200, 100
    Run(0.1)
    Check(lobby.grip.drag == nil and lobby:GetWidth() == 900, "the window followed the mouse after the button came up")
end)

Test("lobby: pointers in the room's colour show how many tables are out of view, and scroll to them", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    a.ns.db.lobbyRoom = "felden"
    a:Slash("debug conjure")
    for _, game in ipairs({ "chess", "darts", "holdem", "billiards", "hearts" }) do a:Slash("debug conjure " .. game) end
    a:Slash("debug conjure players 20")
    a.ns.ToggleLobby()
    local lobby = a.ns.lobbyWindow
    lobby:SetSize(900, 640)
    Run(0.5)
    local total = 0
    for _ in pairs(a.ns.tables.All()) do total = total + 1 end
    local room = lobby.room
    local shown = room.columns * room.rows
    Check(total > shown, "the test lobby doesn't overflow")
    local up, down = lobby.moreUp, lobby.moreDown
    Check(not a:Visible(up) and a:Visible(down) and down.text.text == (total - shown) .. " more",
        "the pointers at the top: " .. tostring(down.text.text))
    local accent = a.ns.cards.RoomAccent("felden")
    Check(math.abs(down.edge.pieces[1].vertex[2] - accent[2]) < 0.01, "the pill isn't in the room's colour")
    local first = down.chevron.points[1][3]
    Run(0.3)
    Check(down.chevron.points[1][3] ~= first, "the chevron doesn't bob")
    down:Click()
    Run(0.1)
    Check(room.offset == 1 and a:Visible(up) and up.text.text == room.columns .. " more", "the pill didn't scroll a row")
    Check(not a:Visible(down) or down.text.text == (total - shown - room.columns) .. " more", "the count below didn't drop")
    up:Click()
    Run(0.1)
    Check(room.offset == 0 and not a:Visible(up), "the top pill didn't scroll back")
    local top = up.points[1]
    local bottom = down.points[1]
    Check(-top[5] < 102 and -top[5] > 52, "the top pill isn't between the bar and the tables")
    local bar = lobby.bar.points[1]
    Check(top[4] + up:GetWidth() / 2 <= bar[4] - lobby.bar:GetWidth(), "the top pill runs under the bar")
    lobby:SetSize(760, 640)
    Run(0.2)
    down:Click()
    Run(0.1)
    top, bar = up.points[1], lobby.bar.points[1]
    Check(a:Visible(up) and top[4] + up:GetWidth() / 2 <= bar[4] - lobby.bar:GetWidth(),
        "at its narrowest the top pill runs under the bar")
    up:Click()
    lobby:SetSize(900, 640)
    Run(0.2)
    Check(-bottom[5] > 102 + room.rows * 190, "the bottom pill covers the last row of tables")

    a.ns.db.lobbyView = "list"
    lobby:Layout()
    Run(0.1)
    Check(a:Visible(down) and not a:Visible(up), "no pointer in the list view")
    down:Click()
    Run(0.1)
    Check(a:Visible(up) and up.text.text == "1 more", "the list didn't scroll a row: " .. tostring(up.text.text))

    local players = lobby.morePlayers
    Check(a:Visible(players), "no pointer for the players out of view")
    local function FirstPlayer()
        for _, f in ipairs(a.frames) do
            if f.heading and f.status and a:Visible(f) then
                return tostring(f.player) .. "/" .. tostring(f.heading.shown and f.heading.text)
            end
        end
    end
    local before = FirstPlayer()
    players:Click()
    Run(0.1)
    Check(FirstPlayer() ~= before, "the players' pointer didn't scroll them")
    local clicks = 0
    while a:Visible(players) and clicks < 60 do
        players:Click()
        clicks = clicks + 1
    end
    Check(not a:Visible(players) and clicks < 60, "the players' pointer stays at the end of the list")
    local last = FirstPlayer()
    a.cursorX = 880
    lobby.scripts.OnMouseWheel(lobby, 1)
    Check(FirstPlayer() ~= last, "the wheel isn't scrolling the players")
    lobby.scripts.OnMouseWheel(lobby, -1)
    lobby.scripts.OnMouseWheel(lobby, -1)
    Check(FirstPlayer() == last, "the players scrolled past the end")
end)

Test("a table for a game this version doesn't have shows in the lobby without breaking it", function()
    local a, b = Pair()
    b.ns.comm.Send("TABLE", "GUILD", nil, { "Ithras Grimvalor-9", "bingo", "ow", "open", 0, "Ithras Grimvalor,", 1, 7, "", "" })
    Run(2)
    local t = a.ns.tables.Get("Ithras Grimvalor-9")
    Check(t and t.game == "bingo", "the table didn't arrive")
    a.ns.ToggleLobby()
    Run(0.5)
    a.ns.db.lobbyView = "list"
    a.ns.lobbyWindow:Layout()
    Run(0.5)
    a.ns.db.lobbyView = "room"
    a.ns.lobbyWindow:Layout()
    Run(0.5)
    Check(not a.ns.tables.Watch("Ithras Grimvalor-9"), "watching a game we don't have went ahead")
    Check(not a.ns.tables.Sit("Ithras Grimvalor-9", 2), "sitting at a game we don't have went ahead")
    Run(1)
end)

Test("the game opens in its own window and the board scales with it", function()
    local a, b, id = Game()
    a:Slash("")
    Run(1)
    local game = a.ns.match.Current().game
    local window = Find(a, function(f) return f.board and a:Visible(f) end)
    Check(window, "no game window")
    Check(window ~= a.ns.lobbyWindow, "board inside the lobby")
    Check(b:Text("^Chess: Mali vs Ithras$"), "game window title wrong")
    local scale = window.board:GetScale()
    window:SetSize(window:GetWidth() * 2, window:GetHeight() * 2)
    Check(window.board:GetScale() > scale * 1.5, "board didn't scale: " .. scale .. " -> " .. window.board:GetScale())
    window:Hide()
    local show = a:Button("Show game")
    Check(show, "no Show game button after closing the game window")
    Check(show.fillColor == a.ns.tablekit.MALI, "Show game isn't in the Mali purple")
    show:Click()
    Check(a:Visible(window), "Show game didn't reopen it")
    Check(not a:Button("Show game"), "Show game still visible")
end)

Test("a closed game window stays closed until the next game", function()
    local a, b = Game()
    local window = Find(b, function(f) return f.board end)
    window:Hide()
    a.ns.match.Play("e2e4")
    Run(1)
    Check(not b:Visible(window), "reopened on a move")
    Moves(b, a, Line(MATE, 2))
    a.ns.tables.Start()
    Run(2)
    Check(b:Visible(window), "didn't open for the rematch")
end)

Test("a table for a retired game shows as one you don't have, and nothing breaks", function()
    local a, b = Pair()
    ListView(b)
    local old = {}
    for k, v in pairs(a.ns.games.chess) do old[k] = v end
    old.name = "Four in a Row"
    a.ns.RegisterGame("four", old)
    Check(a.ns.tables.Create("four", true, true), "the older client couldn't open its table")
    Run(3)
    local id = a.ns.tables.Mine().id
    local t = b.ns.tables.Get(id)
    Check(t, "the table didn't reach the newer client")
    local ok, why = b.ns.tables.Supported(t)
    Check(not ok and why == "missing", "not seen as a missing game: " .. tostring(why))
    Check(not b.ns.tables.Sit(id, 0) and not b.ns.tables.Watch(id), "joined a game it doesn't have")
    b:Slash("")
    Run(1)
    local row = Find(b, function(f) return f.table == t and f.picture end)
    Check(row and not row.sit:IsEnabled() and not b:Visible(row.watch), "the row offers Sit or Watch")
    row.picture.scripts.OnEnter(row.picture)
    local tip = b.base.GameTooltip.text
    Check(tostring(tip):find("A game you don't have yet"), "tooltip: " .. tostring(tip))
end)

Test("players with a different game version can't sit or watch", function()
    local a, b = Pair()
    b.ns.games.chess.version = 2
    a.ns.tables.Create("chess", true, true)
    Run(3)
    local id = a.ns.tables.Mine().id
    Check(not b.ns.tables.Supported(b.ns.tables.Get(id)), "mismatch not noticed")
    Check(not b.ns.tables.Sit(id, 0), "sat anyway")
    Check(b:Said("needs to update Mali's Tavern%."), "no notice for the newer player: " .. table.concat(b.out, " | "))
    Check(not b.ns.tables.Watch(id), "watched anyway")
    b.ns.comm.Send("SIT", "WHISPER", "Mali Gnosis", { id, 0, 2 })
    b.ns.comm.Send("SIT", "WHISPER", "Mali Gnosis", { id, 0 })
    Run(2)
    Check(Seats(a, id) == "Mali Gnosis,-", "host seated a mismatched player")
    a.ns.tables.Invite("Ithras Grimvalor")
    Run(1)
    Check(a:Said("needs the same version"), "invite mismatch not reported")
end)

Test("tables for games you don't have are listed but can't be joined", function()
    local a, b = Pair()
    Fire(b, "CHAT_MSG_ADDON", "MaliGG", "3:TABLE:xyzt1:bridge:ow:open:0:Mali Gnosis,:0:1", "GUILD", "Mali Gnosis")
    local t = b.ns.tables.Get("xyzt1")
    Check(t and #t.seats == 2, "unknown game table not kept")
    Check(not b.ns.tables.Sit("xyzt1", 0), "sat at an unknown game")
    Check(b:Said("You need a newer version of Mali's Tavern to join"), "no notice")
    b:Slash("")
    Check(b:Text("Needs a newer version"), "lobby row doesn't say so")
end)

Test("the new table game picker is sized to its content", function()
    local a = Pair()
    a:Slash("")
    a:Button("New table"):Click()
    local picker = Find(a, function(f) return f.label and f.measure and a:Visible(f) end)
    Check(picker and picker:GetWidth() == 150, "picker width " .. tostring(picker and picker:GetWidth()))
end)

local function MinimapButton(client)
    return Find(client, function(f) return f.parent == client.base.Minimap and f.kind == "Button" end)
end

Test("minimap button: clicks, drag, hide, and the invite glow", function()
    local a, b = Pair()
    local button = MinimapButton(a)
    Check(button, "no minimap button")
    Check(button:GetName() == "MaliGuildGamesMinimapButton", "button collectors need a name, got " .. tostring(button:GetName()))
    local stockRing = Find(a, function(f) return f.parent == button and f.texture == "Interface\\Minimap\\MiniMap-TrackingBorder" end)
    Check(stockRing, "no stock tracking-border ring")
    button.scripts.OnClick(button, "LeftButton")
    Check(a:Visible(a.ns.lobbyWindow), "left-click didn't open the lobby")
    button.scripts.OnClick(button, "LeftButton")
    Check(not a:Visible(a.ns.lobbyWindow), "left-click didn't close the lobby")
    a.cursorX, a.cursorY = 0, -100
    button.scripts.OnDragStart(button)
    button.scripts.OnUpdate(button, 0.1)
    button.scripts.OnDragStop(button)
    Check(math.abs(a.env.MaliGuildGamesCharDB.minimapAngle - 270) < 1, "drag angle " .. tostring(a.env.MaliGuildGamesCharDB.minimapAngle))
    button.scripts.OnClick(button, "RightButton")
    Check(a:Visible(a.ns.lobbyWindow), "right-click away from a table should open the lobby")
    button.scripts.OnClick(button, "LeftButton")
    local guest = MinimapButton(b)
    a.ns.tables.Create("chess", false, true)
    Run(3)
    a.ns.tables.Invite("Ithras Grimvalor")
    Run(1)
    Check(guest.pulse, "no glow for a waiting invite")
    b.ns.tables.DeclineInvite()
    Check(not guest.pulse, "glow stayed after answering")
    a.env.MaliGuildGames_OnCompartmentClick("MaliGuildGames", "LeftButton")
    Check(a:Visible(a.ns.lobbyWindow), "compartment click didn't open the lobby")
end)

Test("your own table's row has Close for the host and Leave for a guest", function()
    local a, b = Pair()
    ListView(a, b)
    a.ns.tables.Create("chess", true, true)
    Run(3)
    local id = a.ns.tables.Mine().id
    b.ns.tables.Sit(id, 0)
    Run(3)
    a:Slash("")
    b:Slash("")
    Run(1)
    local leave = b:Button("Leave")
    Check(leave, "guest has no Leave on the row")
    leave:Click()
    Run(3)
    Check(Seats(a, id) == "Mali Gnosis,-", "Leave didn't stand up")
    local close = a:Button("Close")
    Check(close, "host has no Close on the row")
    close:Click()
    Run(3)
    Check(not b.ns.tables.Get(id), "Close didn't close the table")
end)

Test("a lost table update fixes itself at the next heartbeat", function()
    local a, b = Pair()
    world.drop = function(text, to) return to == b and text:find(":TABLE:") end
    a.ns.tables.Create("chess", true, true)
    Run(3)
    local id = a.ns.tables.Mine().id
    Check(not b.ns.tables.Get(id), "the drop didn't happen")
    world.drop = nil
    Run(32)
    Check(b.ns.tables.Get(id), "heartbeat didn't bring the table back")
end)

Test("a table whose host goes quiet expires", function()
    local a, b = Pair()
    a.ns.tables.Create("chess", true, true)
    Run(3)
    local id = a.ns.tables.Mine().id
    b.ns.tables.Sit(id, 0)
    Run(3)
    world.drop = function(text, to) return to == b end
    Run(130)
    Check(not b.ns.tables.Get(id), "quiet table kept")
    Check(b:Said("lost contact with Mali Gnosis"), "seated guest not told")
end)

Test("a lost stand-up is sent again", function()
    local a, b = Pair()
    a.ns.tables.Create("chess", true, true)
    Run(3)
    local id = a.ns.tables.Mine().id
    b.ns.tables.Sit(id, 0)
    Run(3)
    world.drop = function(text, to) return to == a and text:find(":STAND:") end
    b.ns.tables.Leave()
    Run(2)
    Check(Seats(a, id) == "Mali Gnosis,Ithras Grimvalor", "the drop didn't happen")
    world.drop = nil
    local opened = 0
    b.ns.Listen("SEATED", function() opened = opened + 1 end)
    Run(35)
    Check(Seats(a, id) == "Mali Gnosis,-", "host still seats the guest")
    Check(opened == 0, "the table window reopened for a seat we left")
end)

Test("the lobby keeps the roster fresh while open", function()
    local a = Pair()
    a:Slash("")
    local before = a.rosterRequests or 0
    Run(65)
    Check((a.rosterRequests or 0) - before >= 2, "only " .. ((a.rosterRequests or 0) - before) .. " roster requests")
    a:Slash("")
    before = a.rosterRequests
    Run(65)
    Check(a.rosterRequests == before, "kept asking with the lobby closed")
end)

Test("debug tables lists what this client knows", function()
    local a, b = Pair()
    a.ns.tables.Create("chess", true, true)
    Run(3)
    b:Slash("debug tables")
    Check(b:Said("Mali's table %[.-%] chess v1, open, game 0, 0 watching, updated %d+ s ago%. Seats: Mali Gnosis, %-"),
        table.concat(b.out, " | "))
    Check(b:Said("You: in the lobby"), "no own status")
end)

Test("game sounds play for drops, moves and the end, and can be turned off", function()
    local a, b = Game()
    a.played, b.played = {}, {}
    a.ns.match.Play("e2e4")
    Run(1)
    Check(a.played[#a.played] == 856, "no drop sound")
    Check(b.played[#b.played] == 857, "no move sound for the opponent")
    Moves(b, a, Line(MATE, 2))
    -- The winner's voice line may follow the end sound.
    local function Played(client, id)
        for i = #client.played, math.max(1, #client.played - 2), -1 do
            if client.played[i] == id then return true end
        end
    end
    Check(Played(a, 31578), "no win sound")
    Check(Played(b, 847), "no loss sound")
    a.env.MaliGuildGamesDB.gameSounds = false
    a.played = {}
    a.ns.tables.Start()
    Run(2)
    b.ns.match.Play("e2e4")
    Run(1)
    Check(#a.played == 0, "sound played while turned off")
end)

Test("a closed game window gets a your-turn nudge", function()
    local a, b = Game()
    local window = Find(b, function(f) return f.board end)
    window:Hide()
    b.played = {}
    a.ns.match.Play("e2e4")
    Run(1)
    Check(b.played[#b.played] == 3175, "no nudge")
end)

Test("debug sounds plays each candidate and skips missing ones", function()
    local a = Pair()
    a:Slash("debug sounds")
    Run(40)
    Check(a:Said("1%. drop: IG_MAINMENU_OPTION_CHECKBOX_ON"), "first sound not named")
    Check(a:Said("not on this client"), "missing sounds not marked")
    Check(a:Said("That's all of them"), "didn't finish")
end)

local function LobbyInput(client)
    return Find(client, function(f) return f.kind == "EditBox" and f.parent == client.ns.lobbyWindow.chatPanel end)
end

local function Enter(box, text)
    box:SetText(text)
    box.scripts.OnEnterPressed(box)
end

Test("chat boxes are sticky until Enter on empty, Esc, or leaving the window", function()
    local a, b = Pair()
    a:Slash("")
    local box = LobbyInput(a)
    box:SetFocus()
    Enter(box, "hello")
    Check(box:HasFocus() and box:GetText() == "", "box lost the keyboard after sending")
    Enter(box, "again")
    Run(1)
    Check(table.concat(b.ns.chat.Lines("lobby"), "\n"):find("again"), "second line not sent")
    Enter(box, "")
    Check(not box:HasFocus(), "empty Enter kept the keyboard")
    box:SetFocus()
    box.scripts.OnEscapePressed(box)
    Check(not box:HasFocus(), "Esc kept the keyboard")
    box:SetFocus()
    a.ns.lobbyWindow:Hide()
    Check(not box:HasFocus(), "hiding the window kept the keyboard")
    a:Slash("")
    a.ns.tables.Create("chess", true, true)
    Run(2)
    box:SetFocus()
    for _, hook in ipairs(a.ns.tableWindow.hooks.OnMouseDown or {}) do hook(a.ns.tableWindow) end
    Check(not box:HasFocus(), "clicking another window kept the keyboard")
end)

Test("slash commands go to the game's chat box", function()
    local a, b = Pair()
    a:Slash("")
    local box = LobbyInput(a)
    box:SetFocus()
    Enter(box, "  /g brb  ")
    Run(1)
    Check(a.openedChat == "/g brb", "not handed to game chat: " .. tostring(a.openedChat))
    Check(#b.ns.chat.Lines("lobby") == 0, "slash command sent as lobby chat")
    Check(not box:HasFocus(), "our box kept the keyboard")
end)

Test("accepting an invite works before the table's announcement arrives", function()
    local a, b = Pair()
    world.drop = function(text, to) return to == b and text:find(":TABLE:") end
    a.ns.tables.Create("chess", false, true)
    Run(3)
    local id = a.ns.tables.Mine().id
    Check(not b.ns.tables.Get(id), "the drop didn't happen")
    a.ns.tables.Invite("Ithras Grimvalor")
    Run(1)
    world.drop = nil
    b.ns.tables.AcceptInvite()
    Run(3)
    Check(Seats(a, id) == "Mali Gnosis,Ithras Grimvalor", "accept did nothing")
end)

Test("versions: comparison, the Update tag, the tooltip and the host's notice", function()
    local a, b = Pair()
    local cmp = a.ns.CompareVersions
    Check(cmp("0.1-test8", "0.1-test8c") < 0 and cmp("0.1-test8c", "0.1-test9") < 0 and cmp("0.1-test9", "0.1") < 0
        and cmp("0.1-test10", "0.1-test9") > 0 and cmp("0.1", "0.1") == 0, "bad ordering")
    a.ns.peers["Ithras Grimvalor"].version = "0.1-test7"
    a:Slash("")
    Run(1)
    Check(a:Text("|cff9d9d9dOlder|r") and not a:Text("Update"), "no Older tag")
    local row = Find(a, function(f) return f.player == "Ithras Grimvalor" and f.avatar end)
    row.scripts.OnEnter(row)
    local tip = table.concat(a.base.GameTooltip.tipLines or {}, " | ")
    Check(tip:find("Mali's Tavern 0.1%-test7") and tip:find("Older than yours"), "tooltip: " .. tip)
    b.ns.games.chess.version = 2
    a.ns.tables.Create("chess", true, true)
    Run(3)
    b.ns.comm.Send("SIT", "WHISPER", "Mali Gnosis", { a.ns.tables.Mine().id, 0, 2 })
    Run(1)
    Check(a:Said("Ithras Grimvalor couldn't join: they have a different version of Mali's Tavern %(0.1%-test7%)"),
        "no host notice: " .. table.concat(a.out, " | "))
end)

Test("the host always sees Rematch after a game; guests can ask for one", function()
    local a, b = Game()
    Moves(a, b, MATE)
    local hostWindow = Find(a, function(f) return f.board end)
    local guestWindow = Find(b, function(f) return f.board end)
    Check(a:Visible(hostWindow.rematch) and hostWindow.rematch:IsEnabled(), "host has no Rematch")
    Check(b:Visible(guestWindow.ask) and not b:Visible(guestWindow.rematch), "guest has no Ask for rematch")
    guestWindow.ask:Click()
    Run(1)
    Check(guestWindow.ask:GetText() == "Asked" and not guestWindow.ask:IsEnabled(), "ask button not updated")
    Check(a.ns.chat.Lines("table")[#a.ns.chat.Lines("table")]:find("Ithras Grimvalor would like a rematch"), "host not told")
    Check(hostWindow.wanted, "host's Rematch isn't pulsing")
    b.ns.tables.Leave()
    Run(3)
    Check(not a:Visible(hostWindow), "board stayed up after the guest left")
    Check(a:Text("Waiting for players"), "host not back at the table")
end)

Test("Flavor comes to the front like the other windows", function()
    local a = Pair()
    a:Slash("")
    a:Slash("flavor")
    local flavor = a.env.MaliGuildGamesFlavor
    Check(flavor and a:Visible(flavor), "no Flavor window")
    Check(Above(flavor, a.ns.lobbyWindow), "Flavor opened behind the lobby")
    for _, hook in ipairs(a.ns.lobbyWindow.hooks.OnMouseDown or {}) do hook(a.ns.lobbyWindow) end
    Check(Above(a.ns.lobbyWindow, flavor), "lobby didn't come forward")
    for _, hook in ipairs(flavor.hooks.OnMouseDown or {}) do hook(flavor) end
    Check(Above(flavor, a.ns.lobbyWindow), "clicking Flavor didn't bring it forward")
end)

local function ChessGame()
    local a, b = Pair()
    a.ns.tables.Create("chess", true, true)
    Run(3)
    local id = a.ns.tables.Mine().id
    b.ns.tables.Sit(id, 0)
    Run(3)
    a.ns.tables.Start()
    Run(2)
    return a, b, id
end

local function Fen(client)
    local match = client.ns.match.Current()
    return match and client.ns.games.chess.Fen(match.state)
end

local function ChessBoard(client)
    return Find(client, function(f) return f.board and f.board.moves end).board
end

local function Cell(client, name)
    local chess = client.ns.games.chess
    local board = ChessBoard(client)
    local target = chess.Parse(name)
    for _, cell in ipairs(board.cells) do
        local sq = board.flipped and chess.Square(7 - cell.column, cell.row) or chess.Square(cell.column, 7 - cell.row)
        if sq == target then return cell end
    end
end

local function ClickSquares(client, ...)
    for _, name in ipairs({ ... }) do
        Cell(client, name):Click()
    end
    Run(1)
end

Test("chess: a full game over the network ends in checkmate on both sides", function()
    local a, b = ChessGame()
    Check(a.ns.match.Current().game.id == "chess", "not a chess game")
    for i, uci in ipairs({ "f2f3", "e7e5", "g2g4", "d8h4" }) do
        local mover = (i % 2 == 1) and a or b
        Check(mover.ns.match.Play(uci), "move refused: " .. uci)
        Run(1)
    end
    Check(Fen(a) == Fen(b), "boards differ")
    local result = a.ns.match.Current().result
    Check(result and result.winner == 2 and result.reason == "checkmate", "no checkmate")
    Check(b:Text("Checkmate%. You win!"), "guest status: " .. tostring(b:Text("Checkmate")))
end)

Test("chess: click a piece, see its moves, click to move", function()
    local a, b = ChessGame()
    Cell(a, "e2"):Click()
    Check(Cell(a, "e3").dot.shown and Cell(a, "e4").dot.shown, "no hint dots")
    Check(not Cell(a, "e5").dot.shown, "dot on an unreachable square")
    Cell(a, "e4"):Click()
    Run(1)
    Check(Fen(b) and Fen(b):find("^rnbqkbnr/pppppppp/8/8/4P3/8/PPPP1PPP/RNBQKBNR b"), "move didn't arrive: " .. tostring(Fen(b)))
    Check(ChessBoard(b).flipped, "black's board isn't flipped")
    Cell(b, "e7"):Click()
    Check(Cell(b, "e5").dot.shown, "black's hints wrong when flipped")
end)

Test("chess: castling by king-then-rook and rook-then-king", function()
    local a, b = ChessGame()
    for i, uci in ipairs({ "e2e4", "e7e5", "g1f3", "b8c6", "f1c4", "g8f6" }) do
        local mover = (i % 2 == 1) and a or b
        mover.ns.match.Play(uci)
        Run(1)
    end
    ClickSquares(a, "e1", "h1")
    Check(Fen(b):find("RNBQ1RK1 b") or Fen(b):find("/RNBQ1RK1 b"), "king-then-rook didn't castle: " .. Fen(b))
    b.ns.match.Play("f8e7")
    Run(1)
    a.ns.match.Play("d2d3")
    Run(1)
    ClickSquares(b, "h8", "e8")
    Check(Fen(a):find("^r1bq1rk1/"), "rook-then-king didn't castle: " .. Fen(a))
    Check(a.ns.match.Current().state.sans[#a.ns.match.Current().state.sans] == "O-O", "not recorded as O-O")
end)

Test("chess: promotion asks which piece", function()
    local a, b = ChessGame()
    for _, client in ipairs({ a, b }) do
        local match = client.ns.match.Current()
        match.state = client.ns.games.chess.Load("k7/1P6/8/8/8/8/8/4K3 w - - 0 1 1")
    end
    a.ns.Notify("MATCH")
    ClickSquares(a, "b7", "b8")
    local picker = ChessBoard(a).picker
    Check(a:Visible(picker), "no promotion picker")
    picker.buttons[4]:Click()
    Run(1)
    Check(Fen(b):find("^kN6/"), "knight promotion didn't arrive: " .. Fen(b))
end)

Test("chess: draw offers", function()
    local a, b = ChessGame()
    local window = Find(b, function(f) return f.board and f.accept end)
    Check(a.ns.match.OfferDraw(), "offer refused")
    Run(1)
    Check(b:Visible(window.accept), "no Accept draw button")
    Check(b.ns.chat.Lines("table")[#b.ns.chat.Lines("table")]:find("offers a draw"), "no chat notice")
    window.decline:Click()
    Run(1)
    Check(a.ns.match.Current().drawNote == "Ithras declines the draw.", "decline not received")
    Check(a:Text("^Ithras declines the draw%. Your turn"), "decline not shown in the game window: " .. tostring(a:Text("draw")))
    Check(a:Button("Declined") and not a:Button("Declined"):IsEnabled(), "offer button not showing the decline")
    Check(not a.ns.match.OfferDraw(), "offered again before a move")
    a.ns.match.Play("e2e4")
    Run(1)
    Check(not a:Text("declines the draw"), "the decline outlived the move")
    Run(1)
    b.ns.match.OfferDraw()
    Run(1)
    a.ns.match.AnswerDraw(true)
    Run(1)
    for _, client in ipairs({ a, b }) do
        local result = client.ns.match.Current().result
        Check(result and result.draw and result.reason == "agreement", "no agreed draw")
    end
    Check(a:Text("Draw agreed%. It's a draw!"), "status: " .. tostring(a:Text("draw")))
end)

Test("chess: a forged draw without an offer is ignored", function()
    local a, b, id = ChessGame()
    b.ns.comm.Send("DRAW", "GUILD", nil, { id, 1, 0 })
    Run(1)
    Check(not a.ns.match.Current().result, "host ended the game on a draw it never offered")
end)

Test("chess: a draw offer lapses when a move is made", function()
    local a, b = ChessGame()
    a.ns.match.OfferDraw()
    Run(1)
    b.ns.match.Play("e7e5")
    Run(1)
    a.ns.match.Play("e2e4")
    Run(1)
    Check(not b.ns.match.Current().drawOffer and not a.ns.match.Current().offered, "offer outlived the move")
end)

Test("chess: options in the gear menu", function()
    local a, b = ChessGame()
    local window = Find(a, function(f) return f.board and f.gear end)
    window.gear:Click()
    Check(a:Visible(window.menu), "gear menu didn't open")
    a.ns.SetGameOption("chess", "look", "classic")
    a.ns.SetGameOption("chess", "hints", false)
    Cell(a, "e2"):Click()
    Check(not Cell(a, "e4").dot.shown, "hints still shown")
    Check(Cell(a, "e2").pick.shown, "selection outline gone with hints")
    a.ns.SetGameOption("chess", "pieces", "shard")
    Check(Cell(a, "e2").piece.fill.texture:find("shard%-pawn%-fill"), "piece style not applied: " .. tostring(Cell(a, "e2").piece.fill.texture))
    a.ns.SetGameOption("chess", "board", "wood")
    local r = Cell(a, "a1").back
    Check(r.color and math.abs(r.color[1] - 0.59) < 0.01, "wood board not applied")
    a.ns.SetGameOption("chess", "flip", true)
    Check(ChessBoard(a).flipped, "flip didn't flip")
end)

Test("chess: the gear menu shows the settings for the chosen look, in groups", function()
    local a, b = ChessGame()
    local window = a.env.MaliGuildGamesGamechess
    window.gear:Click()
    local menu = window.menu
    local function Shown(label) return a:Text("^" .. label .. "$") ~= nil end
    Check(Shown("Room") and Shown("Pieces") and Shown("Board") and not Shown("Piece style") and not Shown("Board colors"),
        "the Modern menu")
    local tall = menu.h
    a.ns.SetGameOption("chess", "look", "classic")
    menu:Refresh()
    Check(Shown("Piece style") and Shown("Board colors") and Shown("Move notation") and not Shown("Room") and not Shown("Pieces"),
        "the Classic menu")
    Check(Shown("Show where pieces can move") and Shown("Character voices") and Shown("Game sounds"), "the shared rows")
    Check(menu.h == tall, "the menu changed height for the same number of rows")
    local rows = {}
    for _, row in ipairs(menu.items) do
        local text = row.regions[2] and row.regions[2].text or row.regions[1].text
        if text then rows[#rows + 1] = text end
    end
    local order = table.concat(rows, "|")
    Check(order:find("Flip the board||Character voices|Jester chatter at practice|Game sounds", 1, true),
        "voices and chatter aren't grouped with the sounds: " .. order)
end)

Test("chess: a host reload keeps the move list", function()
    local a, b, id = ChessGame()
    for i, uci in ipairs({ "e2e4", "c7c5", "g1f3" }) do
        local mover = (i % 2 == 1) and a or b
        mover.ns.match.Play(uci)
        Run(1)
    end
    local a2 = Client("Mali Gnosis")
    a2.env.MaliGuildGamesCharDB = a.env.MaliGuildGamesCharDB
    a2.env.MaliGuildGamesDB = a.env.MaliGuildGamesDB
    a2:Login()
    Run(12)
    local state = a2.ns.match.Current() and a2.ns.match.Current().state
    Check(state and table.concat(state.sans, " ") == "e4 c5 Nf3", "move list lost: " .. tostring(state and table.concat(state.sans, " ")))
    Check(Fen(a2) == Fen(b), "boards differ after reload")
end)

-- Practice tables against the computer

local NETWORK_KINDS = { "TABLE", "START", "MOVE", "CLOSE", "RESIGN", "DRAWOFFER", "DRAW", "SIT", "STAND" }

local function NetworkCount(client)
    local total = 0
    for _, kind in ipairs(NETWORK_KINDS) do total = total + client:Count(kind) end
    return total
end


Test("practice: a table against the computer starts at once and stays off the network", function()
    local a, b = Pair()
    local before = NetworkCount(a)
    Check(a.ns.tables.CreatePractice("chess", "normal"), "practice table refused")
    local t = a.ns.tables.Mine()
    Check(t and t.practice and t.state == "playing", "game didn't start")
    Check(a.ns.tables.Name(t) == "Mali's practice table", "named " .. a.ns.tables.Name(t))
    Run(3)
    Check(not b.ns.tables.Get(t.id), "Ithras can see the practice table")
    Check(a.ns.match.Play("e2e4"), "my move refused")
    Run(3)
    local match = a.ns.match.Current()
    Check(match.seq == 2, "the computer didn't reply")
    a.ns.match.Resign()
    Check(a.ns.match.Current().result, "resigning didn't end it")
    Check(a.ns.tables.Start(), "rematch refused")
    Run(3)
    match = a.ns.match.Current()
    Check(match.first == 2 and match.seq == 1, "the computer didn't open game 2")
    a.ns.tables.Leave()
    Run(2)
    Check(not a.ns.tables.Mine() and not a.ns.match.Current(), "table not closed")
    Check(NetworkCount(a) == before, "sent " .. (NetworkCount(a) - before) .. " table or game messages")
end)

Test("practice: the computer waits a moment, and a closed table stops it", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    a.ns.tables.CreatePractice("chess", "easy")
    a.ns.match.Play("e2e4")
    Run(1.4)
    Check(a.ns.match.Current().seq == 1, "the computer moved in under 1.5 s")
    Run(1.2)
    Check(a.ns.match.Current().seq == 2, "the computer took over 2.5 s")
    a.ns.match.Play("e2e4")
    a.ns.tables.Leave()
    Run(3)
    Check(not a.ns.match.Current(), "match survived the closed table")
    a.ns.tables.CreatePractice("chess", "easy")
    Run(3)
    Check(a.ns.match.Current().seq == 0, "a stale reply landed on the new table")
end)

Test("practice: chess against the computer plays legal games to the end", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    math.randomseed(11)
    local chess = a.ns.games.chess
    a.ns.tables.CreatePractice("chess", "easy")
    local plies = 0
    for _ = 1, 800 do
        local match = a.ns.match.Current()
        if match.result or plies >= 60 then break end
        if chess.Turn(match.state) == a.ns.match.MySeat() then
            local moves = chess.LegalMoves(match.state)
            Check(a.ns.match.Play(chess.Uci(moves[math.random(#moves)])), "my move refused")
            plies = plies + 1
        end
        Run(0.5)
    end
    local match = a.ns.match.Current()
    Check(match.seq >= plies * 2 - 1, "the computer fell behind: " .. match.seq .. " plies for my " .. plies)
    Check(not a:Said("couldn't find a move"), "the computer gave up")
    if not match.result then
        Check(a.ns.match.OfferDraw(), "draw offer refused")
        a.ns.match.Resign()
        Check(a.ns.match.Current().result.resigned == 1, "resign didn't end it")
    end
    Check(a:Count("MOVE") == 0 and a:Count("RESIGN") == 0, "moves went out on the network")
end)

Test("practice: resigning ends the game without a word on the network", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    a.ns.tables.CreatePractice("chess", "normal")
    a.ns.match.Resign()
    Check(a.ns.match.Current().result.resigned == 1, "not resigned")
    Check(a:Count("RESIGN") == 0, "resign went out on the network")
    Check(a.ns.tables.Mine().state == "full", "table still playing")
end)

Test("practice: Jester turns down a draw when it isn't losing", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    a.ns.tables.CreatePractice("chess", "normal")
    a.ns.match.Play("e2e4")
    Run(2)
    a:Slash("")
    Run(1)
    Run(3)
    Check(a.ns.match.Current().seq == 2, "Jester didn't reply to e4")
    Check(a.ns.match.OfferDraw(), "offer refused")
    Check(a:Text("Jester is considering your draw offer"), "no sign Jester is thinking it over")
    Check(not a.ns.match.OfferDraw(), "offered twice before a move")
    Run(2)
    Check(not a.ns.match.Current().result, "Jester took an even draw")
    Check(a:Text("^Jester declines the draw%. Your turn"), "decline not shown: " .. tostring(a:Text("draw")))
    Check(a:Count("DRAWOFFER") == 0, "draw offer went out on the network")
end)

Test("practice: Jester answers a draw before moving, and takes one when losing", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    a.ns.tables.CreatePractice("chess", "hard")
    local match = a.ns.match.Current()
    local chess = a.ns.games.chess
    -- Jester (black) down a queen and a rook, on Jester's move.
    match.state = chess.Load("4k3/8/8/8/8/8/PPP5/RQ2K3 b - - 0 1 1")
    a.ns.match.BotCheck()
    Run(1)
    Check(a.ns.match.OfferDraw(), "offer refused")
    Run(5)
    local result = a.ns.match.Current().result
    Check(result and result.draw and result.reason == "agreement", "losing Jester refused the draw")
    Check(a.ns.match.Current().seq == 0, "Jester moved before answering")
end)

Test("gear menu: game sounds match Flavor, and Flavor opens from it", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    a.ns.tables.CreatePractice("chess", "easy")
    Run(1)
    local window = Find(a, function(f) return f.board and f.gear end)
    window.gear:Click()
    Check(window.menu.sounds:GetChecked(), "sounds should start on")
    window.menu.sounds:Click()
    Check(a.ns.SoundsOn() == false, "gear toggle didn't turn sounds off")
    a.ns.SetSoundsOn(true)
    Check(window.menu.sounds:GetChecked(), "gear check didn't follow Flavor")
    a:Button("Flavor..."):Click()
    local flavor = a.env.MaliGuildGamesFlavor
    Check(flavor and flavor.shown, "Flavor didn't open")
    Check(not window.menu.shown, "gear menu stayed open")
    Check(Above(flavor, window), "Flavor opened behind the game window")
end)

Test("dropdown lists are as wide as their button", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    a:Slash("")
    a:Button("New table"):Click()
    local picker = Find(a, function(f) return f.label and f.measure and a:Visible(f) end)
    picker:Click()
    local list = Find(a, function(f) return f.parent == picker and f.rows and f.shown end)
    Check(list and list:GetWidth() == picker:GetWidth(), "list " .. tostring(list and list:GetWidth())
        .. " wide for a " .. picker:GetWidth() .. " button")
end)

Test("practice: a /reload brings the table back and the computer carries on", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    a.ns.tables.CreatePractice("chess", "normal")
    a.ns.match.Play("e2e4")
    local saved = a.env.MaliGuildGamesCharDB
    local a2 = Client("Mali Gnosis")
    a2.env.MaliGuildGamesCharDB = saved
    a2:Login()
    Run(10)
    local t = a2.ns.tables.Mine()
    Check(t and t.practice and t.level == "normal", "practice table not restored")
    local match = a2.ns.match.Current()
    Check(match and match.seq == 2, "the computer didn't move after the reload")
    Check(a2.ns.match.Play("g1f3"), "can't continue after the reload")
    Check(a2:Count("TABLE") == 0 and a2:Count("START") == 0, "the restored practice table was announced")
end)

Test("practice: the New table dialog makes one", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    a:Slash("")
    Run(1)
    a:Button("New table"):Click()
    local dialog = a.env.MaliGuildGamesNewTable
    Check(not dialog.computer.shown, "level shown before choosing practice")
    dialog.practice:Click()
    Check(dialog.computer.shown, "no level choice")
    Check(not dialog.open:IsEnabled(), "open-table check still enabled")
    a:Button("Create"):Click()
    Run(2)
    local t = a.ns.tables.Mine()
    Check(t and t.practice and t.level == "normal", "no practice table")
    Check(a:Text("Your turn") or a:Text("Jester is thinking"), "no game status")
    a.env.MaliGuildGamesGamechess:Hide()
    Check(a:Text("Against the computer, Normal"), "table window doesn't say so")
end)

-- test12: the game window as the room

local STRATA = { BACKGROUND = 1, LOW = 2, MEDIUM = 3, HIGH = 4, DIALOG = 5, FULLSCREEN = 6, FULLSCREEN_DIALOG = 7, TOOLTIP = 8 }

local function GameWindowOf(client, game)
    return client.env["MaliGuildGamesGame" .. (game or "chess")]
end

Test("after a game, Rematch and Show game sit side by side", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    a.ns.tables.CreatePractice("chess", "easy")
    Run(1)
    local tableWindow = a.ns.tableWindow
    GameWindowOf(a):Hide()
    Check(tableWindow.shown and a:Visible(tableWindow.show) and not a:Visible(tableWindow.start), "mid-game buttons wrong")
    Check(tableWindow.show.points[1][1] == "BOTTOMLEFT", "Show game left its corner mid-game")
    a.ns.match.Resign()
    Run(1)
    Check(a:Visible(tableWindow.start) and a:Visible(tableWindow.show), "after the game both should show")
    local point = tableWindow.show.points[1]
    Check(#tableWindow.show.points == 1 and point[1] == "LEFT" and point[2] == tableWindow.start and point[3] == "RIGHT",
        "Show game sits on top of Rematch")
    local inner = 480 - 2 * 10
    Check(8 + tableWindow.start.w + 6 + tableWindow.show.w + 6 + tableWindow.invite.w <= inner - 8 - tableWindow.leave.w - 6,
        "the bar's buttons don't fit at the narrowest window, even with Invite showing")
end)

Test("the table window's buttons: green to start, red to leave, grey while they can't be pressed", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    a.ns.tables.Create("chess", true, true)
    Run(1)
    local w = a.ns.tableWindow
    local function Fill(button) return button.fill.pieces[1].vertex end
    local leave, start = w.leave, w.start
    Check(Fill(leave)[1] > Fill(leave)[2] * 2, "Close table isn't red")
    Check(not start:IsEnabled() and math.abs(Fill(start)[1] - Fill(start)[2]) < 1e-6, "a Start that can't be pressed isn't grey")
    leave.scripts.OnEnter(leave)
    Check(Fill(leave)[1] > Fill(leave)[2] * 2 and Fill(leave)[1] > 0.45, "red didn't stay red, a shade lighter, under the mouse")
    local b = Client("Ithras Grimvalor")
    b:Login()
    Run(6)
    b.ns.tables.Sit(a.ns.tables.Mine().id, 0)
    Run(3)
    Check(start:IsEnabled() and Fill(start)[2] > Fill(start)[1] * 1.5, "Start didn't turn green when it could be pressed")
    a:Slash("")
    Run(1)
    local create = a.ns.lobbyWindow.create
    Check(create:IsEnabled() and create:GetText() == "Your table" and Fill(create)[3] > Fill(create)[2] * 1.5,
        "the button isn't a purple Your table while you're at a table")
    a.ns.tables.Leave()
    Run(2)
    Check(create:IsEnabled() and Fill(create)[2] > Fill(create)[1] * 1.5, "New table didn't turn green again")
end)

Test("the gear menu stays above the board, even after the window is raised", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    a.ns.tables.CreatePractice("chess", "easy")
    Run(1)
    local window = GameWindowOf(a, "chess")
    window.gear:Click()
    a.ns.ui.Front(window)
    RunScript(window, "OnMouseDown")
    local lowestMenu = math.huge
    for _, f in ipairs(Tree(window.menu)) do lowestMenu = math.min(lowestMenu, STRATA[f:GetFrameStrata()]) end
    local highestBoard = 0
    for _, f in ipairs(Tree(window.board)) do highestBoard = math.max(highestBoard, STRATA[f:GetFrameStrata()]) end
    Check(lowestMenu > highestBoard, "menu strata " .. lowestMenu .. " not above the board's " .. highestBoard)
    Check(window.menu.shown, "menu closed")
    window:Hide()
    Check(not window.menu.shown, "menu outlived its window")
end)

Test("chess shows a plain Your turn", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    a.ns.tables.CreatePractice("chess", "easy")
    Run(1)
    Check(a:Text("^Your turn%.$"), "status: " .. tostring(a:Text("turn")))
end)

Test("table chat in the game window, and only for you at practice tables", function()
    local a, b = Game()
    local hostWindow, guestWindow = GameWindowOf(a), GameWindowOf(b)
    Check(a:Visible(hostWindow.chatInput), "no chat box under the board")
    hostWindow.chatInput:SetText("gl hf")
    hostWindow.chatInput.scripts.OnEnterPressed(hostWindow.chatInput)
    Run(1)
    local heard = false
    for _, line in ipairs(guestWindow.chat.lines or {}) do heard = heard or line:find("gl hf") ~= nil end
    Check(heard, "the guest's game window didn't show it")
    Check(b:Heard("gl hf", 2), "the table window's log missed it")
    local height = hostWindow:GetHeight()
    a.ns.tables.Leave()
    Run(2)
    a.ns.tables.CreatePractice("chess", "easy")
    Run(1)
    Check(a:Visible(hostWindow.chatPanel) and a:Visible(hostWindow.chatInput) and a:Visible(hostWindow.chat),
        "the chat isn't there at practice")
    Check(not Lines(a, "table"):find("only you can see", 1, true), "practice still opens with a notice")
    local before = #a.sent
    Check(a.ns.chat.Send("table", "talking to myself"), "the practice chat didn't take the line")
    Run(1)
    Check(Lines(a, "table"):find("talking to myself", 1, true), "the line didn't show at practice")
    for i = before + 1, #a.sent do
        Check(not a.sent[i].text:find("TCHAT", 1, true), "practice chat went out: " .. a.sent[i].chatType)
    end
    Check(not b:Heard("talking to myself", 1), "practice chat reached someone")
    Check(hostWindow:GetHeight() == height, "the window changed size at practice: " .. hostWindow:GetHeight())
end)

Test("the table window steps aside for the board and comes back when it closes", function()
    local a, b = Game()
    local tableWindow = a.ns.tableWindow
    Check(not tableWindow.shown, "table window still up during the game")
    a.ns.ShowTable(a.ns.tables.Mine())
    Check(not tableWindow.shown, "opening the table put it over the game")
    GameWindowOf(a):Hide()
    Check(tableWindow.shown, "table window didn't come back")
    a:Button("Show game"):Click()
    Check(GameWindowOf(a).shown and not tableWindow.shown, "Show game didn't swap them back")
    a.ns.match.Resign()
    Run(1)
    b.ns.tables.Leave()
    Run(3)
    Check(not GameWindowOf(b).shown and not b.ns.tableWindow.shown, "windows came back after leaving")
end)

Test("the lobby steps aside for a game and comes back when you leave the table", function()
    local a, b = Pair()
    a:Slash("")
    Check(a.ns.lobbyWindow.shown, "lobby didn't open")
    a.ns.tables.Create("chess", true, true)
    Run(3)
    local id = a.ns.tables.Mine().id
    b.ns.tables.Sit(id, 0)
    Run(3)
    a.ns.tables.Start()
    Run(2)
    Check(GameWindowOf(a).shown and not a.ns.lobbyWindow.shown, "the lobby stayed up during the game")
    Check(not b.ns.lobbyWindow or not b.ns.lobbyWindow.shown, "a closed lobby opened for the guest")
    GameWindowOf(a):Hide()
    Check(not a.ns.lobbyWindow.shown, "the lobby came back while still at the table")
    a.ns.match.Resign()
    Run(1)
    a.ns.tables.Leave()
    Run(3)
    Check(a.ns.lobbyWindow.shown, "the lobby didn't come back after leaving")
    b.ns.tables.Leave()
    Run(3)
    Check(not b.ns.lobbyWindow or not b.ns.lobbyWindow.shown, "the guest's lobby opened though it was never up")
end)

local function Watched()
    local a, b, id = Game()
    local c = Client("Cara Wynd")
    c:Login()
    Run(6)
    Check(c.ns.tables.Watch(id), "watch refused")
    Run(4)
    return a, b, c, id
end

Test("spectators: their own view, the watcher count, and a way out", function()
    local a, b, c = Watched()
    local window = GameWindowOf(c)
    Check(window and window.shown, "watcher has no board")
    Check(window.title.text:find("watching"), "title doesn't say watching: " .. tostring(window.title.text))
    Check(c:Visible(window.stop) and not c:Visible(window.resign) and not c:Visible(window.offer), "wrong buttons for a watcher")
    Check(c:Text("^Mali to move %(white%)%.$"), "status: " .. tostring(c:Text("move")))
    a.ns.match.Play("e2e4")
    Run(1)
    Check(c:Text("^Ithras to move %(black%)%.$"), "status after a move: " .. tostring(c:Text("move")))
    local host = GameWindowOf(a)
    Check(host.watching.shown and host.watching.count.text == "1", "host count " .. tostring(host.watching.count.text))
    Check(host.watching.names and host.watching.names[1] == "Cara Wynd", "host can't see who's watching")
    Check(GameWindowOf(b).watching.count.text == "1", "guest count wrong")
    Check(not a:Visible(host.stop), "players got Stop watching")
    window.stop:Click()
    Run(3)
    Check(not window.shown and not (c.ns.tableWindow and c.ns.tableWindow.shown), "watcher's windows stayed up")
    Check(not c.ns.tables.Where("Cara Wynd"), "still watching")
    Check(host.watching.count.text == "0", "host count didn't drop: table says " .. a.ns.tables.Mine().watcherCount .. ", watchers " .. tostring(next(a.ns.tables.Mine().watchers)))
end)

Test("spectators stay for the rematch", function()
    local a, b, c = Watched()
    Moves(a, b, MATE)
    Check(c:Text("Mali wins%. Waiting for Mali to start a rematch"), "watcher's result: " .. tostring(c:Text("wins")))
    a.ns.tables.Start()
    Run(8)
    local match = c.ns.match.Current()
    Check(match and match.gameNumber == 2 and not match.result, "watcher didn't get game 2")
    Check(GameWindowOf(c).shown, "watcher's board didn't come up for game 2")
    b.ns.match.Play("e2e4")
    Run(1)
    Check(c.ns.games.chess.Save(match.state) == a.ns.games.chess.Save(a.ns.match.Current().state), "watcher's board out of step")
end)

-- test12b: defaults, sets, boards, the move list and the lobby

Test("defaults: Soulstone Flavor, Midnight board, Staunton pieces, icon notation", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Check(a.ns.style.presets[1].name == "Soulstone", "default Flavor is " .. a.ns.style.presets[1].name)
    Check(a.ns.GameOption("chess", "board") == "midnight", "board " .. tostring(a.ns.GameOption("chess", "board")))
    Check(a.ns.GameOption("chess", "pieces") == "staunton", "pieces " .. tostring(a.ns.GameOption("chess", "pieces")))
    Check(a.ns.GameOption("chess", "notation") == "icons", "notation")
    a.ns.SetGameOption("chess", "pieces", "classic")
    Check(a.ns.GameOption("chess", "pieces") == "classic", "a chosen set didn't stick")
end)

Test("every piece set and board is complete", function()
    local a = Client("Mali Gnosis")
    a:Login()
    local sets, boards
    for _, option in ipairs(a.ns.games.chess.options) do
        if option.key == "pieces" then sets = option.choices end
        if option.key == "board" then boards = option.choices end
    end
    Check(#sets == 4 and sets[1][1] == "staunton" and sets[4][1] == "arcane", "piece sets " .. #sets)
    for _, set in ipairs(sets) do
        for _, piece in ipairs({ "king", "queen", "rook", "bishop", "knight", "pawn" }) do
            for _, layer in ipairs({ "fill", "line", "glow" }) do
                local file = io.open(ROOT .. "media/chess/" .. set[1] .. "-" .. piece .. "-" .. layer .. ".png", "rb")
                Check(file, "missing " .. set[1] .. "-" .. piece .. "-" .. layer)
                file:close()
            end
        end
    end
    Check(#boards == 13 and boards[1][1] == "theme", "boards " .. #boards)
    for index = 2, #boards do
        local light, dark, edge = a.ns.BoardColors(boards[index][1])
        Check(light and dark and edge, "no colors for " .. boards[index][1])
    end
end)

local function MoveCell(board, ply)
    local row = board.moves.rows[math.ceil(ply / 2)]
    return row and row.cells[(ply - 1) % 2 + 1]
end

Test("move list: columns, figurines, the latest move, and the result", function()
    local a, b = ChessGame()
    for i, move in ipairs({ "b1c3", "e7e6", "f2f3", "b8c6", "g2g4", "d8h4" }) do
        Check(((i % 2 == 1) and a or b).ns.match.Play(move), "move " .. move)
        Run(1)
    end
    local board = ChessBoard(a)
    Check(board.moves.rows[1].number.text == "1." and board.moves.rows[3].number.text == "3.", "move numbers")
    Check(MoveCell(board, 2).text.text == "e6", "pawn move not plain: " .. tostring(MoveCell(board, 2).text.text))
    Check(MoveCell(board, 1).text.text:find("^|T.-staunton%-knight%-fill.-|tc3$"), "knight not drawn as a figurine: " .. MoveCell(board, 1).text.text)
    Check(MoveCell(board, 6).text.text:find("queen%-fill.-|th4#$"), "queen mate: " .. MoveCell(board, 6).text.text)
    Check(MoveCell(board, 6).mark.shown and not MoveCell(board, 5).mark.shown, "latest move not the only one marked")
    local result = board.moves.rows[4]
    Check(result.shown and result.result.text == "0-1  Checkmate", "result line: " .. tostring(result.result.text))
    a.ns.SetGameOption("chess", "notation", "letters")
    Check(MoveCell(board, 1).text.text == "Nc3", "letters option: " .. MoveCell(board, 1).text.text)
end)

Test("move list: follows the game, but stays put when scrolled back", function()
    local a, b = ChessGame()
    local chess = a.ns.games.chess
    math.randomseed(21)
    for i = 1, 50 do
        local mover = (i % 2 == 1) and a or b
        local match = mover.ns.match.Current()
        if match.result then break end
        local moves = chess.LegalMoves(match.state)
        Check(mover.ns.match.Play(chess.Uci(moves[math.random(#moves)])), "move " .. i)
        Run(0.7)
    end
    local moves = ChessBoard(a).moves
    Check(moves.range > 0, "list never filled")
    Check(moves.offset == moves.range, "not following: " .. moves.offset .. " of " .. moves.range)
    moves.scripts.OnMouseWheel(moves, 3)
    local held = moves.offset
    Check(held < moves.range, "wheel didn't scroll back")
    a.ns.match.Resign()
    Run(1)
    Check(moves.offset == held, "jumped while the player was looking back")
end)

Test("captured pieces show who's ahead", function()
    local a, b = ChessGame()
    for i, move in ipairs({ "e2e4", "d7d5", "e4d5", "g8f6", "d1f3", "f6d5" }) do
        Check(((i % 2 == 1) and a or b).ns.match.Play(move), "move " .. move)
        Run(1)
    end
    local board = ChessBoard(a)
    Check(board.bottomStrip.lead.text == "" and board.topStrip.lead.text == "", "even trade shows a lead")
    a.ns.match.Play("f3f7")
    Run(1)
    Check(board.bottomStrip.lead.text == "+1", "white's lead: " .. tostring(board.bottomStrip.lead.text))
end)

Test("lobby: your table is marked and first, and so is the one you're at", function()
    local a, b = Pair()
    local c = Client("Cara Wynd")
    c:Login()
    Run(6)
    c.ns.tables.Create("chess", true, true)
    Run(3)
    a.ns.tables.Create("chess", true, true)
    Run(3)
    ListView(a, b, c)
    a:Slash("")
    b:Slash("")
    Run(1)
    local function RowFor(client, id)
        return Find(client, function(f) return f.tag and f.table and f.table.id == id and client:Visible(f) end)
    end
    local mine = RowFor(a, a.ns.tables.Mine().id)
    Check(mine.tag.shown and mine.tag.text == "Your table" and mine.mine.shown and mine.bar.shown, "own table not marked")
    Check(not RowFor(a, c.ns.tables.Mine().id).tag.shown, "someone else's table marked")
    local rows = {}
    for _, f in ipairs(a.frames) do if f.tag and f.table and a:Visible(f) then rows[#rows + 1] = f end end
    Check(rows[1].table == a.ns.tables.Mine(), "own table not first")
    b.ns.tables.Sit(a.ns.tables.Mine().id, 0)
    Run(3)
    Check(RowFor(b, a.ns.tables.Mine().id).tag.text == "You're here", "guest's row not marked")
    c.ns.tables.Leave()
    Run(1)
    c.ns.tables.Watch(a.ns.tables.Mine().id)
    Run(3)
    c:Slash("")
    Run(1)
    Check(RowFor(c, a.ns.tables.Mine().id).tag.text == "Watching", "watcher's row not marked")
end)

Test("avatars: drawn letters, Badge or Knockout from the lobby gear", function()
    local a = Client("Mali Gnosis")
    a:Login()
    local avatar = a.ns.parts.Avatar(a.base.UIParent, 20)
    avatar:SetPlayer("Ithras Grimvalor")
    Check(avatar.letter.texture:find("letters\\letter%-i$"), "letter art " .. tostring(avatar.letter.texture))
    Check(avatar.badgeRing.shown, "Badge should be the default")
    local accented = a.ns.parts.Avatar(a.base.UIParent, 20)
    accented:SetPlayer("Élise Dawn")
    Check(accented.letter.texture:find("letter%-e$"), "É should use E: " .. tostring(accented.letter.texture))
    accented:SetPlayer("Ψ")
    Check(accented.letter.texture:find("letter%-unknown$"), "odd initial: " .. tostring(accented.letter.texture))
    a:Slash("")
    Run(1)
    local lobby = a.ns.lobbyWindow
    lobby.gear:Click()
    Check(lobby.menu.shown, "lobby gear menu didn't open")
    local badges = Find(a, function(f) return f.kind == "CheckButton" and f.parent == lobby.menu end)
    Check(badges:GetChecked(), "badge check should start on")
    badges:Click()
    Check(not avatar.badgeRing.shown, "avatars didn't switch to Knockout")
    Check(a.ns.BadgeRings() == false, "setting not saved")
    a:Button("Flavor..."):Click()
    Check(a.env.MaliGuildGamesFlavor.shown, "Flavor didn't open from the lobby gear")
end)

Test("minimap: always shown, and right-click goes back to your table or game", function()
    local a = Client("Mali Gnosis")
    a.env.MaliGuildGamesCharDB = { minimapHidden = true }
    a:Login()
    Run(3)
    local button = MinimapButton(a)
    Check(button:IsShown() and not a.env.MaliGuildGamesCharDB.minimapHidden, "an old hidden setting kept it hidden")
    a.ns.tables.Create("chess", true, true)
    Run(1)
    a.ns.tableWindow:Hide()
    button.scripts.OnClick(button, "RightButton")
    Check(a.ns.tableWindow.shown, "right-click didn't open your table")
    a.ns.tables.Leave()
    a.ns.tables.CreatePractice("chess", "easy")
    Run(1)
    local game = a.env.MaliGuildGamesGamechess
    game:Hide()
    button.scripts.OnClick(button, "RightButton")
    Check(game.shown, "right-click didn't bring the game back")
    a.env.MaliGuildGames_OnCompartmentClick("MaliGuildGames", "RightButton")
    Check(game.shown, "compartment right-click lost the game")
end)

Test("lobby: the table picture shows the game and open seats", function()
    local a, b = Pair()
    ListView(b)
    a.ns.tables.Create("chess", true, true)
    Run(3)
    b:Slash("")
    Run(1)
    local row = Find(b, function(f) return f.tag and f.table and b:Visible(f) end)
    Check(row.picture.game.texture:find("game%-chess$"), "no chess icon on the table: " .. tostring(row.picture.game.texture))
    Check(row.picture.seats[2].plus.shown and not row.picture.seats[1].plus.shown, "open seat not marked")
end)

-- test12d: the network under stress

local function Kind(text)
    return text:match("^%d+:([A-Z]+)")
end

Test("a burst of lobby chat can't hold up a move", function()
    local a, b = Game()
    a:Slash("")
    Run(1)
    for i = 1, 12 do a.ns.chat.Send("lobby", "spam " .. i) end
    Check(a.ns.match.Play("e2e4"), "move refused")
    Run(1.5)
    Check(b.ns.match.Current().seq == 1, "the move waited behind the chat")
    Run(30)
    local heard = table.concat(b.ns.chat.Lines("lobby"), "\n")
    Check(heard:find("spam 8"), "queued chat never arrived")
    Check(heard:find("spam 12") or table.concat(a.ns.chat.Lines("lobby"), "\n"):find("didn't go out"),
        "an overflowing chat line vanished without a word")
end)

Test("whispers don't wait behind a throttled guild queue", function()
    local a, b = Pair()
    for i = 1, 14 do a.ns.comm.Send("BURST", "GUILD", nil, { i, 14 }) end
    local sentAt
    a.ns.comm.Send("PING", "WHISPER", "Ithras Grimvalor", { 99 }, function() sentAt = now end)
    local queuedAt = now
    Run(1)
    Check(sentAt and sentAt - queuedAt < 0.5, "the whisper waited for the guild bucket")
end)

Test("a resignation still arrives when the guild message is lost", function()
    local a, b = Game()
    a.ns.match.Play("e2e4")
    Run(1)
    world.drop = function(text, to, chatType) return chatType == "GUILD" and Kind(text) == "RESIGN" end
    b.ns.match.Resign()
    Run(2)
    world.drop = nil
    local result = a.ns.match.Current().result
    Check(result and result.resigned == 2, "host never learned of the resignation")
end)

Test("an agreed draw still arrives when the guild message is lost", function()
    local a, b = ChessGame()
    a.ns.match.OfferDraw()
    Run(1)
    world.drop = function(text, to, chatType) return chatType == "GUILD" and Kind(text) == "DRAW" end
    b.ns.match.AnswerDraw(true)
    Run(2)
    world.drop = nil
    local result = a.ns.match.Current().result
    Check(result and result.draw, "the offerer never learned the draw was accepted")
end)

Test("a resync carries how the game ended", function()
    local a, b, id = ChessGame()
    a.ns.match.OfferDraw()
    Run(1)
    b.ns.match.AnswerDraw(true)
    Run(2)
    local b2 = Client("Ithras Grimvalor")
    b2.env.MaliGuildGamesCharDB = b.env.MaliGuildGamesCharDB
    b2:Login()
    Run(12)
    local result = b2.ns.match.Current() and b2.ns.match.Current().result
    Check(result and result.draw and result.reason == "agreement", "reloaded guest lost the agreed draw: match "
        .. tostring(b2.ns.match.Current()) .. ", at table " .. tostring(b2.ns.tables.Where("Ithras Grimvalor")) .. ", " .. table.concat(b2.out, " | "))
end)

Test("a guest who missed the winning move catches up", function()
    local a, b = Game()
    Moves(a, b, Line(MATE, 1, 6))
    world.drop = function(text, to) return to == b and Kind(text) == "MOVE" end
    a.ns.match.Play("h5f7")
    Run(3)
    world.drop = nil
    Check(a.ns.match.Current().result.winner == 1, "host's finished game changed")
    Check(b.ns.match.Current().result and b.ns.match.Current().result.winner == 1, "guest never caught up with the result")
    Check(Board(a) == Board(b), "boards differ")
end)

Test("a move that never gets through ends in a resync, not a stall", function()
    local a, b = Game()
    world.drop = function(text, to) return to == a and (Kind(text) == "MOVE") end
    a.ns.match.Play("e2e4")
    Run(1.5)
    b.ns.match.Play("e7e5")
    Run(25)
    world.drop = nil
    Run(8)
    Check(b:Said("being resynced"), "guest wasn't told")
    Check(Board(a) == Board(b), "boards still differ: " .. tostring(Board(a)) .. " vs " .. tostring(Board(b)))
    local turn = a.ns.games.chess.Turn(a.ns.match.Current().state)
    Check(turn == 2, "should be the guest's turn again, to replay the lost move")
    Check(b.ns.match.Play("e7e5"), "guest can't replay the move")
    Run(2)
    Check(Board(a) == Board(b), "boards differ after the replay")
end)

Test("a lossy network: a whole game still ends with both boards agreeing", function()
    for seed = 1, 3 do
        Reset()
        math.randomseed(seed * 7)
        local a, b = Game()
        local chess = a.ns.games.chess
        world.drop = function() return math.random() < 0.15 end
        for _ = 1, 400 do
            local match = a.ns.match.Current()
            if match.result and b.ns.match.Current().result then break end
            for _, client in ipairs({ a, b }) do
                local current = client.ns.match.Current()
                if current and not current.result and chess.Turn(current.state) == client.ns.match.MySeat() then
                    client.ns.match.Play(MATE[#current.state.moves + 1])
                end
            end
            Run(1)
        end
        world.drop = nil
        Run(40)
        Check(Board(a) == Board(b), "seed " .. seed .. ": boards differ")
        local ra, rb = a.ns.match.Current().result, b.ns.match.Current().result
        Check(ra and rb and ra.winner == rb.winner, "seed " .. seed .. ": results differ")
    end
end)

-- 0.1: a whole evening at a table, three players

Test("a full session: invite, watch, chat, draw offer, resign, rematch, leave", function()
    local a, b = Pair()
    local c = Client("Cara Wynd")
    c:Login()
    Run(6)
    local chess = a.ns.games.chess
    -- Ithras is practicing alone when the invite comes, and can still take it.
    b.ns.tables.CreatePractice("chess", "easy")
    Run(1)
    Check(a.ns.tables.Create("chess", false, true), "create")
    Run(3)
    local id = a.ns.tables.Mine().id
    Check(a.ns.tables.Invite("Ithras Grimvalor"), "invite refused")
    Run(1)
    Check(b.ns.tables.Incoming(), "a practicing player was treated as busy")
    b.ns.tables.AcceptInvite()
    Run(3)
    Check(Seats(a, id) == "Mali Gnosis,Ithras Grimvalor", "seats " .. Seats(a, id))
    Check(not b.ns.tables.Get(b.ns.session .. "t1"), "the practice table survived accepting")
    Check(c.ns.tables.Watch(id), "watch refused")
    Run(3)
    a.ns.chat.Send("table", "gl hf")
    c.ns.chat.Send("lobby", "watching the big game")
    a.ns.tables.Start()
    Run(3)
    Check(c.ns.match.Current() and c.ns.match.Current().gameNumber == 1, "watcher has no game")
    for i, move in ipairs({ "e2e4", "e7e5", "g1f3", "b8c6" }) do
        Check(((i % 2 == 1) and a or b).ns.match.Play(move), "move " .. move)
        Run(1)
    end
    local heard = table.concat(b.ns.chat.Lines("table"), "\n")
    Check(heard:find("gl hf"), "table chat missing")
    Check(table.concat(a.ns.chat.Lines("lobby"), "\n"):find("watching the big game"), "lobby chat missing")
    Check(not table.concat(c.ns.chat.Lines("table"), "\n"):find("watching the big game"), "lobby chat leaked into the table")
    b.ns.match.OfferDraw()
    Run(1)
    a.ns.match.AnswerDraw(false)
    Run(1)
    Check(b.ns.match.Current().drawNote, "decline not shown to Ithras")
    b.ns.match.Resign()
    Run(2)
    for _, client in ipairs({ a, b, c }) do
        local result = client.ns.match.Current().result
        Check(result and result.resigned == 2 and result.winner == 1, client.name .. " missed the resignation")
    end
    Check(a.ns.tables.Start(), "rematch refused")
    Run(8)
    for _, client in ipairs({ a, b, c }) do
        local match = client.ns.match.Current()
        Check(match and match.gameNumber == 2 and not match.result, client.name .. " didn't get game 2")
        Check(chess.SideOf(match.state, 2) == "w", client.name .. ": colors didn't swap for the rematch")
    end
    Check(b.ns.match.Play("d2d4"), "Ithras can't open game 2 as white")
    Run(2)
    Check(chess.Fen(a.ns.match.Current().state) == chess.Fen(c.ns.match.Current().state), "watcher out of step in game 2")
    b.ns.tables.Leave()
    Run(3)
    local forfeit = a.ns.match.Current().result
    Check(forfeit and (forfeit.left == 2 or forfeit.resigned == 2) and forfeit.winner == 1, "leaving mid-game wasn't a forfeit")
    a.ns.tables.Leave()
    Run(3)
    Check(not c.ns.tables.Get(id) and not c.ns.tables.Where("Cara Wynd"), "watcher still at a closed table")
    Check(not b.ns.tables.Get(id), "the closed table lingered")
    for _, client in ipairs({ a, b, c }) do
        Check(#client.badWhispers == 0, client.name .. " whispered someone offline: " .. table.concat(client.badWhispers, ", "))
        Check(client.throttled == 0, client.name .. " hit the server's message limit " .. client.throttled .. " times")
    end
end)

Test("inviting someone the roster hasn't caught up with yet", function()
    local a, b = Pair()
    a.ns.tables.Create("chess", false, true)
    Run(3)
    b.online = false
    Fire(a, "GUILD_ROSTER_UPDATE")
    b.online = true
    Check(a.ns.tables.Invite("Ithras Grimvalor"), "refused someone heard from seconds ago")
end)

-- 0.1.1: crisper small icons

Test("our art shrinks with trilinear filtering, and works without it", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    local avatar = a.ns.parts.Avatar(a.base.UIParent, 24)
    avatar:SetPlayer("Ithras Grimvalor")
    Check(avatar.letter.filter == "TRILINEAR" and avatar.badgeRing.filter == "TRILINEAR", "badge art not filtered")
    a.ns.tables.CreatePractice("chess", "easy")
    Run(1)
    local cell = a.env.MaliGuildGamesGamechess.board.cells[1]
    Check(cell.model.filter == "TRILINEAR", "chess pieces not filtered")
    Reset()
    world.noFilter = true
    local b = Client("Ithras Grimvalor")
    b:Login()
    Run(3)
    local plain = b.ns.parts.Avatar(b.base.UIParent, 24)
    plain:SetPlayer("Mali Gnosis")
    world.noFilter = nil
    Check(plain.letter.texture and plain.letter.texture:find("letter%-m$"), "no art when the client refused the filter")
end)

Test("small icons are bigger: lobby badges, table seats, table window", function()
    local a, b = Pair()
    ListView(a)
    a.ns.tables.Create("chess", true, true)
    Run(3)
    a:Slash("")
    Run(1)
    local player = Find(a, function(f) return f.player and f.avatar and f.parent == a.ns.lobbyWindow.players and a:Visible(f) end)
    Check(player.avatar:GetWidth() == 28, "lobby badge " .. player.avatar:GetWidth())
    local row = Find(a, function(f) return f.tag and f.table and a:Visible(f) end)
    Check(row.picture:GetWidth() == 64 and row.picture.seats[1]:GetWidth() == 22, "table seats " .. row.picture.seats[1]:GetWidth())
    Check(a.ns.tableWindow.seats[1].avatar:GetWidth() == 30, "table window badge")
end)

-- Darts: table modes, slider throws, and up to four players

local function DartsTable(names, mode)
    local clients = {}
    for i, name in ipairs(names) do clients[i] = Client(name) end
    for _, client in ipairs(clients) do client:Login() end
    Run(10)
    local host = clients[1]
    host.ns.tables.Create("darts", true, true, mode)
    Run(3)
    local id = host.ns.tables.Mine().id
    for i = 2, #clients do
        Check(clients[i].ns.tables.Sit(id, 0), clients[i].name .. " couldn't sit")
        Run(3)
    end
    return clients, id
end

local function DartsSaves(clients)
    local list = {}
    for _, client in ipairs(clients) do
        local match = client.ns.match.Current()
        list[#list + 1] = match and client.ns.games.darts.Save(match.state) or "none"
    end
    return list
end

local function PlayDarts(clients, limit)
    local host = clients[1]
    for _ = 1, limit do
        local match = host.ns.match.Current()
        if match.result then break end
        local seat = host.ns.games.darts.Turn(match.state)
        local mover
        for _, client in ipairs(clients) do
            if client.ns.match.MySeat() == seat then mover = client end
        end
        local mine = mover.ns.match.Current()
        local move = mover.ns.games.darts.Bot(mine.state, seat, "hard")
        Check(mover.ns.match.Play(move), mover.name .. " couldn't throw " .. move)
        Run(0.7)
    end
end

local function Floating(board, text)
    for _, entry in ipairs(board.floats) do
        if entry.text.text == text then return entry end
    end
end

local function FloatTexts(board)
    local list = {}
    for _, entry in ipairs(board.floats) do list[#list + 1] = entry.text.text end
    return table.concat(list, " / ")
end

Test("chess Modern: a framed board in a room, with plaques, trays and a scoresheet", function()
    local a, b = ChessGame()
    local window = a.env.MaliGuildGamesGamechess
    local board = window.board
    Check(window.layout and board.look == "modern" and board.width == 900 and board.height == 584, "not Modern by default")
    Check(board.room.shown and board.room.key == "terrace" and board.surfaceKey == "starlight"
        and board.setKey == "staunton-marble", "not Celestial's board with its Staunton marble set")
    local e2 = Cell(a, "e2")
    Check(e2.model.shown and e2.model.texture:find("staunton%-marble%-white%-pawn$") and not e2.piece.fill.shown,
        "no Staunton marble pawn on e2")
    Check(e2.back.texture:find("board%-starlight$") and not e2.file.text:find("%a"), "starlight squares, letters on the rim")
    Check(board.frame.letters[1].text == "a", "rim letters")
    Check(not a:Visible(board.list) and not a:Visible(board.topStrip), "the classic move list is showing")
    Check(board.plaques.bottom.name.text == "Mali" and board.plaques.top.name.text == "Ithras",
        "plaques: " .. tostring(board.plaques.bottom.name.text) .. " / " .. tostring(board.plaques.top.name.text))
    Check(board.plaques.bottom.glow.shown and not board.plaques.top.glow.shown, "no turn marker for white")
    a.ns.match.Play("e2e4")
    Check(board.slide and board.slide.cell == Cell(a, "e4") and board.slide.dy == -2 * 62, "the pawn didn't slide")
    Run(0.4)
    Check(not board.slide and Cell(a, "e4").model.points[1][5] == 1, "the slide didn't finish on the square")
    b.ns.match.Play("d7d5")
    Run(1)
    a.ns.match.Play("e4d5")
    Check(board.ghost.shown and board.ghost.texture:find("black%-pawn$"), "the captured pawn didn't fade")
    Run(1)
    Check(not board.ghost.shown, "the captured pawn stayed")
    local rows = board.sheet.rows
    Check(rows[1].number.text == "1." and rows[1].white.text == "e4" and rows[1].black.text == "d5"
        and rows[2].white.text == "exd5" and not rows[2].black.text, "scoresheet: " .. tostring(rows[2].white.text))
    local tray = board.trays.bottom
    Check(tray.icons[1].shown and tray.icons[1].texture:find("black%-pawn$") and tray.lead.text == "+1", "white's tray")
    Check(board.plaques.top.glow.shown and not board.plaques.bottom.glow.shown, "no turn marker for black")
    local ink = rows[3].black
    ink:Set("exd8=Q+", 0, 0, 20)
    Check(ink.plain.shown and not ink.glide.shown and ink.plain.text == "exd8=Q+", "a long move ran off the scoresheet")
end)

local CHESS_SURFACES = { "inlay", "leather", "marble", "slate", "starlight", "ice" }
local CHESS_SETS = { "staunton-wood", "staunton-marble", "cafe-wood", "slim-marble", "slim-metal", "crystal", "fantasy" }

local function Point(region, which)
    for i = #region.points, 1, -1 do
        local p = region.points[i]
        if p[1] == which then return p[4], p[5] end
    end
end

Test("chess Modern: each board has its own moves panel, in its own ink, written inside its frame", function()
    local a, b = ChessGame()
    local board = a.env.MaliGuildGamesGamechess.board
    a.ns.match.Play("e2e4")
    Run(0.5)
    b.ns.match.Play("e7e5")
    Run(0.5)
    local sheet, row = board.sheet, board.sheet.rows[1]
    local seen, inks = {}, 0
    for _, surface in ipairs(CHESS_SURFACES) do
        a.ns.SetGameOption("chess", "surface", surface)
        Run(0.1)
        Check(sheet.paper.texture:find("sheet%-" .. surface .. "$"), surface .. " has another board's panel")
        local shown = row.white.glide.shown and row.white.glide or row.white.plain
        Check(shown.shown and row.white.text == "e4", surface .. ": the first move isn't written")
        local ink = table.concat(shown.textColor or shown.color, ",")
        if not seen[ink] then seen[ink], inks = true, inks + 1 end
        local left = Point(sheet.paper, "TOPLEFT")
        Check(Point(row.number, "LEFT") - left >= 12 and Point(shown, "LEFT") - left >= 12
            and Point(row.line, "TOPLEFT") - left >= 12, surface .. ": the writing runs onto the panel's frame")
    end
    Check(inks == #CHESS_SURFACES, "boards share an ink: " .. inks .. " inks for " .. #CHESS_SURFACES .. " boards")
end)

Test("chess Modern: every texture each board and set draws is in the addon", function()
    local a = ChessGame()
    local window = a.env.MaliGuildGamesGamechess
    local media = a.ns.style.MEDIA
    local missing, checked, known = {}, 0, {}
    local function Walk(frame)
        for _, region in ipairs(frame.regions or {}) do
            local path = type(region.texture) == "string" and region.texture
            if path and path:sub(1, #media) == media and not known[path] then
                known[path] = true
                checked = checked + 1
                local rel = path:sub(#media + 1):gsub("\\", "/")
                local file = io.open(ROOT .. "media/" .. rel .. (rel:find("^icons/") and ".tga" or ".png"), "rb")
                if file then file:close() else missing[#missing + 1] = path:sub(#media + 1) end
            end
        end
        for _, child in ipairs(frame.children or {}) do Walk(child) end
    end
    for _, surface in ipairs(CHESS_SURFACES) do
        for _, set in ipairs(CHESS_SETS) do
            a.ns.SetGameOption("chess", "surface", surface)
            a.ns.SetGameOption("chess", "set", set)
            Run(0.1)
            Walk(window)
        end
    end
    Check(checked >= 6 * 4 + 7 * 12, "only " .. checked .. " textures were looked at")
    Check(#missing == 0, "missing: " .. table.concat(missing, ", "))
end)

-- A piece's texture, top row first: the first row with any real alpha.
local function TopRow(path)
    local width, height, At = assert(ReadPNG(path))
    for i = 0, height - 1 do
        for x = 0, width - 1 do
            if select(4, At(x, i)) > 38 then return i, height end
        end
    end
    return height, height
end

Test("chess Modern: every piece of every set stands inside its square", function()
    local a = ChessGame()
    local cell = Cell(a, "e1")
    local square, size = cell:GetHeight(), cell.model:GetHeight()
    local _, lift = Point(cell.model, "BOTTOM")
    Check(square > 0 and size > square, "no square to measure against")
    local over = {}
    for _, set in ipairs(CHESS_SETS) do
        for _, side in ipairs({ "white", "black" }) do
            for _, name in ipairs({ "king", "queen", "rook", "bishop", "knight", "pawn" }) do
                local top, height = TopRow(ROOT .. "media/chess/modern/" .. set .. "-" .. side .. "-" .. name .. ".png")
                local reach = lift + (height - top) / height * size
                if reach > square then over[#over + 1] = string.format("%s %s %s %+.1f", set, side, name, reach - square) end
            end
        end
    end
    Check(#over == 0, "past the top of the square: " .. table.concat(over, ", "))
end)

-- A piece's coverage, read from its PNG: covered(x, y) for x, y from 0 to 1, top left first.
local function Coverage(path)
    local width, height, At = assert(ReadPNG(path))
    return function(x, y)
        local col, row = math.floor(x * width), math.floor(y * height)
        if col < 0 or row < 0 or col >= width or row >= height then return false end
        return select(4, At(col, row)) > 38
    end
end

-- The arrow geometry against the pieces, by the board's own sums.
local function ArrowKit(a)
    local chess = a.ns.games.chess
    local L, sizes = chess.layout, chess.arrowSizes
    local MSQ = L.square
    local kit = { chess = chess, sizes = sizes, MSQ = MSQ }
    function kit.Centre(name)
        local file, rank = name:byte(1) - 97, name:byte(2) - 49
        return L.x + (file + 0.5) * MSQ, L.y + (7 - rank + 0.5) * MSQ
    end
    local size = MSQ * 1.1
    -- Whether a shape comes within two pixels of a piece standing on square.
    function kit.Touches(cover, square, inside)
        local cx, cy = kit.Centre(square)
        local left, top = cx - size / 2, cy + MSQ / 2 - 1 - size
        for px = math.floor(cx - MSQ / 2), math.ceil(cx + MSQ / 2) do
            for py = math.floor(cy - MSQ / 2 - 12), math.ceil(cy + MSQ / 2) do
                if inside(px + 0.5, py + 0.5) then
                    for dx = -2, 2 do
                        for dy = -2, 2 do
                            if cover.at((px + dx - left) / size, (py + dy - top) / size) then return true end
                        end
                    end
                end
            end
        end
        return false
    end
    local half, headHalf = 4.5, sizes.head / 2 + 0.5
    -- The head: a triangle back from the tip, and the tube behind it.
    function kit.Head(points)
        local tip, before = points[#points], points[#points - 1]
        local vx, vy = tip[1] - before[1], tip[2] - before[2]
        local length = math.sqrt(vx * vx + vy * vy)
        local ux, uy = vx / length, vy / length
        return function(x, y)
            local along = (tip[1] - x) * ux + (tip[2] - y) * uy
            local across = math.abs(-(x - tip[1]) * uy + (y - tip[2]) * ux)
            if along >= 0 and along <= sizes.tip and across <= headHalf * along / sizes.tip then return true end
            return along >= 0 and along <= length and across <= half
        end
    end
    -- The tail: the round end and the tube leaving it.
    function kit.Tail(points)
        local tail, after = points[1], points[2]
        local vx, vy = after[1] - tail[1], after[2] - tail[2]
        local length = math.sqrt(vx * vx + vy * vy)
        local ux, uy = vx / length, vy / length
        return function(x, y)
            local dx, dy = x - tail[1], y - tail[2]
            if dx * dx + dy * dy <= half * half then return true end
            local along = dx * ux + dy * uy
            return along >= 0 and along <= length and math.abs(-dx * uy + dy * ux) <= half
        end
    end
    return kit
end

local PIECE_NAMES = { k = "king", q = "queen", r = "rook", b = "bishop", n = "knight", p = "pawn" }

Test("chess Modern: teaching arrows start and end clear of every set's pieces, whatever stands at either end", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(1)
    local kit = ArrowKit(a)
    local covers = {}
    for letter, name in pairs(PIECE_NAMES) do
        covers[letter] = {}
        for _, set in ipairs(CHESS_SETS) do
            for _, side in ipairs({ "white", "black" }) do
                table.insert(covers[letter], { label = set .. " " .. side .. " " .. name,
                    at = Coverage(ROOT .. "media/chess/modern/" .. set .. "-" .. side .. "-" .. name .. ".png") })
            end
        end
    end
    -- Every way into e4 and out of it, two squares off, and every knight's L.
    local ways = { { "c2" }, { "g2" }, { "c6" }, { "g6" }, { "e2" }, { "e6" }, { "c4" }, { "g4" },
        { "e6", "d6" }, { "e6", "f6" }, { "e2", "d2" }, { "e2", "f2" }, { "c4", "c5" }, { "c4", "c3" }, { "g4", "g5" }, { "g4", "g3" } }
    local problems = {}
    for letter in pairs(PIECE_NAMES) do
        for _, way in ipairs(ways) do
            local out = { "e4" }
            for _, name in ipairs(way) do out[#out + 1] = name end
            local into = {}
            for i = #out, 1, -1 do into[#into + 1] = out[i] end
            if #out == 3 then into = { out[3], out[3]:sub(1, 1) .. "4", "e4" } end
            if #out == 3 and out[3]:sub(2, 2) == "4" then into = { out[3], "e" .. out[3]:sub(2, 2), "e4" } end
            local leaving = kit.chess.ArrowPoints(out, false, function(name) return name == "e4" and letter or nil end)
            local coming = kit.chess.ArrowPoints(into, false, function(name) return name == "e4" and letter or nil end)
            for _, cover in ipairs(covers[letter]) do
                if kit.Touches(cover, "e4", kit.Tail(leaving)) then
                    problems[#problems + 1] = cover.label .. ": the tail leaving for " .. table.concat(out, "-") .. " touches it"
                end
                if kit.Touches(cover, "e4", kit.Head(coming)) then
                    problems[#problems + 1] = cover.label .. ": the head of " .. table.concat(into, "-") .. " touches it"
                end
            end
        end
    end
    Check(#problems == 0, #problems .. " touches:\n      " .. table.concat(problems, "\n      ", 1, math.min(#problems, 12)))
end)

Test("chess Modern: an arrow into an empty square ends inside it, and even a one-square arrow points the right way", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(1)
    local kit = ArrowKit(a)
    local MSQ, least = kit.MSQ, kit.sizes.least
    local problems = {}
    for _, flipped in ipairs({ false, true }) do
        for _, to in ipairs({ "e5", "e3", "d4", "f4", "d5", "f5", "d3", "f3", "e6", "g6", "b4", "h7" }) do
            for _, mover in ipairs({ "p", "n", "b", "r", "q", "k" }) do
                for _, target in ipairs({ false, "p", "k" }) do
                    local squares = { "e4", to }
                    local points = kit.chess.ArrowPoints(squares, flipped, function(name)
                        if name == "e4" then return mover end
                        if name == to then return target or nil end
                    end)
                    local tail, tip = points[1], points[2]
                    local fx, fy = kit.Centre("e4")
                    local tx, ty = kit.Centre(to)
                    if flipped then
                        fx, fy = 2 * a.ns.games.chess.layout.x + 8 * MSQ - fx, 2 * a.ns.games.chess.layout.y + 8 * MSQ - fy
                        tx, ty = 2 * a.ns.games.chess.layout.x + 8 * MSQ - tx, 2 * a.ns.games.chess.layout.y + 8 * MSQ - ty
                    end
                    local length = math.sqrt((tip[1] - tail[1]) ^ 2 + (tip[2] - tail[2]) ^ 2)
                    local label = string.format("%s e4-%s onto %s%s", mover, to, target or "nothing", flipped and ", flipped" or "")
                    if length < least - 0.01 then problems[#problems + 1] = label .. string.format(": only %.1f long", length) end
                    if (tip[1] - tail[1]) * (tx - fx) + (tip[2] - tail[2]) * (ty - fy) <= 0 then
                        problems[#problems + 1] = label .. ": points the wrong way"
                    end
                    if not target and (math.abs(tip[1] - tx) >= MSQ / 2 or math.abs(tip[2] - ty) >= MSQ / 2) then
                        problems[#problems + 1] = label .. ": the tip stops outside the square"
                    end
                end
            end
        end
    end
    Check(#problems == 0, #problems .. " problems:\n      " .. table.concat(problems, "\n      ", 1, math.min(#problems, 12)))
end)

-- A PNG's width and height, from its header.
local function PngSize(path)
    local file = io.open(path, "rb")
    if not file then return nil end
    local data = file:read(24)
    file:close()
    local function U32(at)
        local a, b, c, d = data:byte(at, at + 3)
        return ((a * 256 + b) * 256 + c) * 256 + d
    end
    return U32(17), U32(21)
end

Test("chess Modern: teaching arrows lie over the pieces, each drawn whole from art the board can find", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(1)
    local art = a.ns.games.chess.arrowArt
    local function Pow2(n)
        local size = 8
        while size < n do size = size * 2 end
        return size
    end
    local want = {}
    for _, length in ipairs(art.lengths) do want["arrow-" .. length] = { Pow2(length + 16), 32 } end
    for _, length in ipairs(art.glows) do want["arrow-glow-" .. length] = { Pow2((length + 48) / 2), 32 } end
    want["arrow-knight-tail"], want["arrow-knight-strip"] = { 16, 32 }, { 8, 32 }
    want["arrow-knight-glow-tail"], want["arrow-knight-glow-strip"] = { 32, 32 }, { 4, 32 }
    for _, turn in ipairs(art.turns) do
        want["arrow-knight-turn-" .. turn], want["arrow-knight-glow-turn-" .. turn] = { 32, 128 }, { 32, 64 }
    end
    local wrong = {}
    for name, size in pairs(want) do
        local w, h = PngSize(ROOT .. "media/chess/modern/" .. name .. ".png")
        if w ~= size[1] or h ~= size[2] then
            wrong[#wrong + 1] = string.format("%s is %s, wants %dx%d", name, w and (w .. "x" .. h) or "missing", size[1], size[2])
        end
    end
    table.sort(wrong)
    Check(#wrong == 0, table.concat(wrong, "; "))
    -- The longest arrow on the board still has a picture near its length.
    Check(art.lengths[#art.lengths] >= 7 * 62 * math.sqrt(2) - 40, "no picture for the longest diagonal")

    a.ns.charDB.chessSchool = { done = {} }
    a.ns.chessSchool:Start(2)
    Run(1)
    local board = a.env.MaliGuildGamesChessSchool.board
    board:Teach({ arrows = { { { "e2", "e4" }, "move" }, { { "c1", "h6" }, "attack" }, { { "g1", "g3", "f3" }, "defend" } } })
    local shown = {}
    for _, bit in ipairs(board.arrowBits) do
        if bit:IsShown() then shown[#shown + 1] = bit end
    end
    Check(#shown == 2 + 2 + 6, #shown .. " arrow pictures shown, wants 10: each line whole with its glow, the knight in three parts and its glow")
    local model = board.cells[1].model
    Check(shown[1] and shown[1].parent:GetFrameLevel() > model.parent:GetFrameLevel(), "the arrows are drawn under the pieces")
    -- Lying along a file or a rank, each picture is drawn exactly, never past its edges.
    for i, bit in ipairs(shown) do
        local path = tostring(bit.texture)
        if i <= 2 or path:find("knight") then
            local inside = #bit.coords == 8
            for _, value in ipairs(bit.coords) do
                if value < -0.0001 or value > 1.0001 then inside = false end
            end
            Check(inside, path .. " reaches past its picture's edge")
        end
    end
end)

Test("chess Modern: check and checkmate are called, with a word from the winner", function()
    local a, b = ChessGame()
    local board = a.env.MaliGuildGamesGamechess.board
    for i, uci in ipairs({ "e2e4", "f7f6", "d1h5" }) do
        Check(((i % 2 == 1) and a or b).ns.match.Play(uci), "move " .. uci)
        Run(0.3)
    end
    Check(Floating(board, "Check!"), "no check called: " .. FloatTexts(board))
    a.ns.tables.Leave()
    Run(1)
    a, b = ChessGame()
    board = a.env.MaliGuildGamesGamechess.board
    for i, uci in ipairs({ "f2f3", "e7e5", "g2g4", "d8h4" }) do
        Check(((i % 2 == 1) and a or b).ns.match.Play(uci), "move " .. uci)
        Run(0.3)
    end
    Check(Floating(board, "Checkmate!"), "no checkmate called: " .. FloatTexts(board))
    local rows = board.sheet.rows
    Check(rows[3].white.text == "0-1" and rows[4].white.text == "Checkmate" and not rows[3].black.text,
        "the result isn't on the scoresheet as score then reason: " .. tostring(rows[3].white.text) .. " / "
        .. tostring(rows[4].white.text))
end)

Test("chess Modern: a resigned game writes its score and reason on two lines, inside the paper", function()
    for _, surface in ipairs(CHESS_SURFACES) do
        local a, b = ChessGame()
        a.ns.SetGameOption("chess", "surface", surface)
        local board = a.env.MaliGuildGamesGamechess.board
        a.ns.match.Play("e2e4")
        Run(0.4)
        a.ns.match.Resign()
        Run(1.5)
        local rows = board.sheet.rows
        Check(rows[2].white.text == "0-1" and rows[3].white.text == "White resigns",
            surface .. ": the result lines are " .. tostring(rows[2].white.text) .. " / " .. tostring(rows[3].white.text))
        local paper = board.sheet.paper
        local right = Point(paper, "TOPLEFT") + 144
        for index, row in ipairs(rows) do
            for _, ink in ipairs({ row.white, row.black }) do
                local shown = ink.glide.shown and ink.glide or (ink.plain.shown and ink.plain)
                if shown then
                    local left = Point(shown, "LEFT")
                    local width = shown == ink.glide and shown:GetWidth() or shown:GetStringWidth()
                    Check(left + width <= right - 12, surface .. ": line " .. index .. " (" .. tostring(ink.text)
                        .. ") runs past the paper: ends at " .. (left + width) .. ", paper ends at " .. right)
                end
            end
        end
        a.ns.tables.Leave()
        b.ns.tables.Leave()
        Run(1)
    end
end)

-- The chess school ------------------------------------------------------------------------------

local function School()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    a.ns.charDB.chessSchool = { done = {} }
    a.ns.charDB.chessPuzzle = {}
    return a, a.ns.chessSchool
end

-- Runs the clock until the school wants your move or your click, however long Kibitz talks.
local function Settle(school, most)
    for _ = 1, (most or 90) * 2 do
        if school.awaiting or school.wantsSquare then return true end
        Run(0.5)
    end
    return false
end

-- Opens a lesson, and if Kibitz plays its line through first, waits for that and clicks the
-- board to start.
local function Begin(a, school, id)
    local index
    for i, lesson in ipairs(a.ns.chessLessons.list) do
        if lesson.id == id then index = i end
    end
    school:Start(index)
    for _ = 1, 400 do
        if school.ready or school.awaiting or school.wantsSquare then break end
        Run(0.5)
    end
    if school.ready then school:Ready() end
    return Settle(school)
end

local function LessonIndex(a, id)
    for index, lesson in ipairs(a.ns.chessLessons.list) do
        if lesson.id == id then return index end
    end
end

local function ChatHas(window, pattern)
    for _, line in ipairs(window.chat.lines or {}) do
        if tostring(line):find(pattern) then return true end
    end
    return false
end

Test("chess school: the lobby's pawn opens the puzzle and the school, with a dot until today's puzzle is solved", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    a.ns.charDB.chessPuzzle = {}
    a.ns.ToggleLobby()
    Run(1)
    local window = a.ns.lobbyWindow
    Check(a:Visible(window.pawn) and a:Visible(window.pawnDot), "no pawn with a dot in the lobby's title bar")
    window.pawn:Click()
    Check(a:Visible(window.chessMenu), "the pawn didn't open its menu")
    Check(a:Text("^Daily chess puzzle$") and a:Text("^Kibitz's Chess School$"), "the menu's rows are missing")
    Check(a:Text("^Today's puzzle is waiting%.$") and a:Text("^0 of 40 lessons done$"), "the rows don't say where you are")
    window.chessMenu.puzzle:Click()
    Run(1)
    local school = a.env.MaliGuildGamesChessSchool
    Check(a:Visible(school) and school.title.text == "Daily Puzzle", "the daily puzzle didn't open: " .. tostring(school.title.text))
    local s = a.ns.chessSchool
    s:Hurry()
    local answer = a.ns.chessTeacher.Answer(s.state, s:Step())
    while s:Step() and not s.finished do
        answer = a.ns.chessTeacher.Answer(s.state, s:Step())
        s:Play(answer)
        Run(4)
    end
    Check(s.finished and a.ns.chessSchool.SolvedToday(), "solving the puzzle didn't count")
    Check(not a:Visible(window.pawnDot), "the dot stayed after the puzzle was solved")
    window.pawn:Click()
    Check(a:Text("^Solved today%.  Streak: 1 day$"), "the menu doesn't say it's solved")
end)

Test("chess school: Kibitz teaches a lesson: his marks, right moves move on, wrong ones get a reason", function()
    local a, school = School()
    Begin(a, school, "fourmove")
    local window = a.env.MaliGuildGamesChessSchool
    Check(window.title.text == "Chess School: The four-move mate", "title: " .. tostring(window.title.text))
    Check(ChatHas(window, "Grandmaster Kibitz") and ChatHas(window, "four moves and it's over"), "Kibitz didn't introduce the lesson")
    Check(school.awaiting and window.status.text == "Play e4", "not waiting for e4: " .. tostring(window.status.text))
    local board = window.board
    Check(board.plaques.top.name.shown == false and a:Visible(window.panel.plaques.top.name)
        and window.panel.plaques.top.name.text == "Kibitz", "Kibitz isn't on the top plaque")
    Check(not a:Visible(board.trays.top.back), "the trays are still showing")
    school:Play("e2e4")
    Run(3)
    Check(school.stepIndex == 2 and board.state.sans[2] == "e5", "Kibitz didn't answer e5")
    Run(10)
    Check(Cell(a, "f7").frame.shown and Cell(a, "f7").frame.vertex[1] == 1, "f7 isn't outlined in red")
    local bits = 0
    for _, bit in ipairs(board.arrowBits) do if bit.shown then bits = bits + 1 end end
    Check(bits >= 2, "no arrow on the board")
    school:Play("f1c4")
    Run(10)
    school:Play("d1g4")
    Run(3)
    Check(school.stepIndex == 3 and board.state.board[a.ns.games.chess.Parse("d1")] == "Q", "the wrong move stayed on the board")
    school:Play("d1e2")
    Run(3)
    Check(ChatHas(window, "Here's the move: queen to h5"), "two misses didn't show the answer")
    school:Play("d1f3")
    Run(12)
    Check(school.stepIndex == 4 and board.state.sans[6] == "Nd4" and ChatHas(window, "Knight to d4, to attack your queen"),
        "Qf3 isn't taken as the other way in")
    Check(board.selected == a.ns.games.chess.Parse("f3"), "the queen on f3 isn't picked up")
    school:Play("f3f7")
    Run(0.2)
    Check(board.result and board.result.reason == "checkmate" and board.sheet.rows[5].white.text == "1-0"
        and board.sheet.rows[6].white.text == "Checkmate", "the mate isn't on the board: " .. tostring(board.sheet.rows[5].white.text))
end)

Test("chess school: lesson steps end with exactly what to do, a miss repeats it, nobody is hurried, and puzzles stay quiet", function()
    local a, school = School()
    school:Start(1)
    local window = a.env.MaliGuildGamesChessSchool
    local function Count(text)
        local n = 0
        for _, line in ipairs(window.chat.lines or {}) do
            if tostring(line):find(text, 1, true) then n = n + 1 end
        end
        return n
    end
    local ink = school.inkCode
    local turn = ink .. "Click the highlighted square, e4."
    Run(35)
    Check(Count(turn) == 1, "the step didn't end with its turn line")
    local lines = window.chat.lines
    Check(tostring(lines[#lines]):find(turn, 1, true), "the turn line isn't the last thing said: " .. tostring(lines[#lines]))
    window.board:Click(a.ns.games.chess.Parse("d4"))
    Run(4)
    Check(Count("That's d4.") == 1 and Count(turn) == 2, "a miss didn't name the square and say the turn again")
    Run(120)
    Check(Count("Still there?") == 0 and Count(turn) == 2, "a quiet student was hurried along")
    window.board:Click(a.ns.games.chess.Parse("e4"))
    Run(12)
    Check(school.stepIndex == 2 and Count(ink .. "Click a1, the bottom left corner.") == 1, "the next step has no turn line")

    school:OpenPuzzle(false)
    Run(40)
    Check(Count("to move, and there's a mate in") == 1, "the daily puzzle doesn't say what to do")
    Check(Count(ink) == 0, "the daily puzzle gives an instruction")
    local chess, wrong = a.ns.games.chess, nil
    for sq = 21, 98 do
        for _, m in ipairs(chess.MovesFrom(school.state, sq)) do
            local uci = chess.Name(m.from) .. chess.Name(m.to)
            if not wrong and uci ~= school.puzzle.moves[1]:sub(1, 4) then wrong = uci .. (m.promo or "") end
        end
    end
    school:Play(wrong)
    Run(6)
    Check(Count(ink) == 0 and school.misses == 1, "a miss in the daily puzzle gives an instruction")
    for _ = 1, 2 do
        school:Play(wrong)
        Run(6)
    end
    Check(school.misses == 3 and Count("Here's the move") == 0, "the daily puzzle gave the answer away after misses")
    school:Hint()
    Run(6)
    Check(Count("Here's the move") == 0, "the first Hint gave the answer away")
    school:Hint()
    Run(6)
    Check(Count("Here's the move") == 1, "the second Hint didn't show the move")

    school:Start(LessonIndex(a, "backrank"))
    Run(20)
    school:Play(school:Step().want == "mate" and "d1d8" or school:Step().want)
    Run(14)
    Check(school.stepIndex == 2 and Count(ink .. "Checkmate me in one move.") >= 1, "a lesson's puzzle step has no instruction")
end)

Test("chess school: the step's piece is picked up for you, with its target ringed, and a hunt keeps it picked up", function()
    local a, school = School()
    school:Start(LessonIndex(a, "rook"))
    local window = a.env.MaliGuildGamesChessSchool
    local board = window.board
    local chess = a.ns.games.chess
    Run(20)
    Check(board.selected == chess.Parse("d4"), "the rook isn't picked up")
    Check(Cell(a, "d8").dot.shown and Cell(a, "d1").dot.shown, "the rook's moves don't show")
    Check(Cell(a, "d8").frame.shown, "d8 isn't ringed")
    board:Click(chess.Parse("d5"))
    Run(4)
    Check(board.selected == chess.Parse("d4") and school.stepIndex == 1, "after a miss the rook isn't picked up again")
    board:Click(chess.Parse("d8"))
    Run(10)
    Check(school.stepIndex == 2 and not board.selected, "the next step, where you pick it up yourself, starts picked up")
    Check(Cell(a, "h8").frame.shown, "h8 isn't ringed")
    board:Click(chess.Parse("d8"))
    board:Click(chess.Parse("h8"))
    Run(2)
    Settle(school)
    Check(school.stepIndex == 3 and board.selected == chess.Parse("a1"), "the hunt doesn't pick up your rook")
    board:Click(chess.Parse("a7"))
    Run(2)
    Check(board.selected == chess.Parse("a7"), "after a move the hunt doesn't pick the rook up again")

    school:Start(LessonIndex(a, "values"))
    Run(20)
    Check(board.selected == chess.Parse("c3") and Cell(a, "d5").frame.shown and Cell(a, "e4").frame.shown,
        "a find-it step gives the answer away: both captures should be outlined alike")
end)

Test("chess school: a new position mid-lesson gets a lead-in line and a moment on the old board first", function()
    local a, school = School()
    school:Start(LessonIndex(a, "castleearly"))
    local window = a.env.MaliGuildGamesChessSchool
    local chess = a.ns.games.chess
    Run(30)
    school:Play("e1g1")
    local lead = "Here's another game, a few moves further along."
    for _ = 1, 40 do
        Run(0.25)
        if ChatHas(window, lead) then break end
    end
    Check(ChatHas(window, lead), "no lead-in line")
    Check(school.state.board[chess.Parse("g1")] == "K" and not window.board.teach, "the board changed before the lead-in line")
    Run(8)
    Check(school.stepIndex == 2 and school.state.board[chess.Parse("e1")] == "K", "the new position never came")
end)

Test("chess school: an opening is played through before you learn it, waits for your click, and is played again at the end", function()
    local a, school = School()
    local teacher = a.ns.chessTeacher
    local index = LessonIndex(a, "italian")
    local line = teacher.Line(a.ns.chessLessons.list[index])[1].moves
    school:Start(index)
    local window = a.env.MaliGuildGamesChessSchool
    for _ = 1, 400 do
        if school.ready then break end
        Run(0.5)
    end
    Check(school.ready and #school.state.sans == #line and #line == 15, "the line wasn't played through first: "
        .. tostring(school.state and #school.state.sans))
    Check(ChatHas(window, "Here's the whole line first. Just watch.") and ChatHas(window, "Click the board when you're ready to learn it."),
        "no word on watching, or on clicking to start")
    Check(window.status.text == "Click the board to start" and not school.awaiting, "status: " .. tostring(window.status.text))
    Run(30)
    Check(school.ready and #school.state.sans == #line, "the line didn't stay on the board")
    window.board:Click(a.ns.games.chess.Parse("a1"))
    Settle(school)
    Check(school.stepIndex == 1 and #school.state.sans == 0 and school.awaiting, "clicking the board didn't start the lesson")
    for _ = 1, 20 do
        if school.finished then break end
        local step = school:Step()
        school:Play(teacher.Answer(school.state, step))
        for _ = 1, 120 do
            Run(0.5)
            if school.awaiting or school.finished then break end
        end
    end
    Check(school.finished, "the lesson didn't finish")
    for _ = 1, 400 do
        if ChatHas(window, "From here, castle and get a rook to e1") then break end
        Run(0.5)
    end
    Check(ChatHas(window, "Once more, start to finish") and #school.state.sans == #line, "no replay at the end")
    Check(ChatHas(window, "From here, castle and get a rook to e1") and window.status.text == "Lesson done!", "no outro after the replay")
end)

Test("chess Modern: the promotion picker is a plate of the board's own tray, with names, and lights the piece under the mouse", function()
    local a, school = School()
    Begin(a, school, "pawn")
    local chess = a.ns.games.chess
    local window = a.env.MaliGuildGamesChessSchool
    local board = window.board
    for _ = 1, 3 do
        school:Play(a.ns.chessTeacher.Answer(school.state, school:Step()))
        Settle(school)
    end
    Check(school.stepIndex == 4 and board.selected == chess.Parse("e7"), "not at the promotion step with the pawn picked up")
    board:Click(chess.Parse("e8"))
    local picker = board.picker
    Check(a:Visible(picker) and picker.title.text == "Promote your pawn", "no picker, or no title")
    local plate = 0
    for _, piece in ipairs(picker.plate) do
        if a:Visible(piece) and tostring(piece.texture):find("parts%-" .. board.surfaceKey) then plate = plate + 1 end
    end
    Check(plate == 9 and not a:Visible(picker.maliFill), "the plate isn't the board's tray art: " .. plate)
    local names = {}
    for _, button in ipairs(picker.buttons) do names[#names + 1] = button.label.text end
    Check(table.concat(names, " ") == "Queen Rook Bishop Knight", "names: " .. table.concat(names, " "))
    local queen = picker.buttons[1]
    queen.scripts.OnEnter(queen)
    local move = a.ns.games.chess.teachColors[board.surfaceKey].move
    Check(queen.lit.shown and queen.lit.vertex[1] == move[1] and queen.lit.vertex[3] == move[3], "the piece under the mouse isn't lit")
    queen.scripts.OnLeave(queen)
    Check(not queen.lit.shown, "the light stayed")
    queen:Click()
    Run(2)
    Check(not a:Visible(picker) and school.state.board[chess.Parse("e8")] == "Q", "choosing the queen didn't promote")
end)

Test("chess school: /mgg debug school reset starts the school over, and unlock opens every lesson", function()
    local a, school = School()
    a:Slash("debug school unlock")
    Check(school.Done(1) and school.Done(#a.ns.chessLessons.list) and school.Current() == #a.ns.chessLessons.list + 1,
        "unlock didn't open every lesson")
    a:Slash("debug school reset")
    Check(not school.Done(1) and school.Current() == 1 and a:Said("back to the first lesson"), "reset didn't start over")
    a:Slash("debug school")
    Check(a:Said("/mgg debug school reset"), "no help for the school tool")
end)

Test("chess school: the board lesson takes taps, and lone pieces aren't answered, a dash on the sheet", function()
    local a, school = School()
    school:Start(1)
    local window = a.env.MaliGuildGamesChessSchool
    Settle(school)
    Check(school.wantsSquare and window.status.text == "Click e4", "not asking for a click: " .. tostring(window.status.text))
    window.board:Click(a.ns.games.chess.Parse("d4"))
    Run(2)
    Check(ChatHas(window, "That's d4"), "a wrong tap wasn't named")
    window.board:Click(a.ns.games.chess.Parse("e4"))
    Run(6)
    Check(school.stepIndex == 2, "the right tap didn't move on")
    school:Start(LessonIndex(a, "rook"))
    Run(20)
    school:Play("d4d8")
    Run(4)
    local rows = window.board.sheet.rows
    Check(rows[1].white.text == "Rd8" and rows[1].black.text == "-", "the sheet: " .. tostring(rows[1].white.text) .. " "
        .. tostring(rows[1].black.text))
    Check(window.board.state.side == "w", "the lone rook's side lost its turn")
end)

Test("chess school: lessons open in order, done ones replay, and progress is your character's", function()
    local a, school = School()
    Check(school.Current() == 1 and school.Unlocked(1) and not school.Unlocked(2), "the first lesson isn't the only one open")
    school:Start(1)
    Run(5)
    local window = a.env.MaliGuildGamesChessSchool
    local rows = window.panel.rows
    Check(rows[1].current and rows[1].open and not rows[2].open and rows[2].name.textColor[1] < 0.6, "row states")
    rows[2]:Click()
    Check(school.lessonIndex == 1, "a locked lesson opened")
    school:Finish()
    Check(school.Done(1) and school.Unlocked(2) and a.ns.charDB.chessSchool.done.board, "finishing didn't count")
    Check(window.panel.hint.label.text == "Next", "Hint didn't turn into Next")
    window.panel.hint:Click()
    Run(1)
    Check(school.lessonIndex == 2, "Next didn't open the next lesson")
    window.panel.rows[1]:Click()
    Check(school.lessonIndex == 1, "a done lesson didn't replay")
    window.panel.right:Click()
    Check(school.browse == 2 and window.panel.header.text == "Part 2: Playing well", "the arrows don't change part")
    Check(school.Badge() == "pawn", "badge: " .. school.Badge())
    for index = 1, 13 do a.ns.charDB.chessSchool.done[a.ns.chessLessons.list[index].id] = true end
    Check(school.Badge() == "knight", "Part 2 isn't a knight")
    for index = 1, 39 do a.ns.charDB.chessSchool.done[a.ns.chessLessons.list[index].id] = true end
    Check(school.Badge() == "rook" and school.Current() == 40 and school.Unlocked(40), "graduation isn't next")
    a.ns.charDB.chessSchool.done.graduation = true
    Check(school.Badge() == "queen", "graduating didn't make a queen")
    local plaques = window.panel.plaques
    Check(plaques.top.medal:GetWidth() == 40 and plaques.bottom.medal:GetWidth() == 28, "Kibitz's coin isn't drawn bigger for its flare")
end)

Test("chess school: Pawn Wars and the mate drills play against Kibitz, and Restart sets the step up again", function()
    local a, school = School()
    school:Start(LessonIndex(a, "pawnwars"))
    Run(20)
    local chess = a.ns.games.chess
    for _ = 1, 40 do
        if not school.awaiting then break end
        local moves = chess.LegalMoves(school.state)
        school:Play(chess.Uci(moves[1]))
        -- Kibitz may think a while; wait for his move, or the end.
        for _ = 1, 40 do
            Run(0.5)
            if school.awaiting or school.finished or school.state.result then break end
        end
    end
    Run(3)
    Check(not school.awaiting, "the game never ended")
    local window = a.env.MaliGuildGamesChessSchool
    Check(school.finished or window.status.text == "Press Restart to try again", "no way on after Pawn Wars: " .. tostring(window.status.text) .. " / " .. tostring(school.state.result and school.state.result.reason))
    school:Start(LessonIndex(a, "queenking"))
    Settle(school)
    school:Play("d1d3")
    Run(0.3)
    Check(window.status.text == "Kibitz is thinking...", "Kibitz isn't thinking")
    Run(4)
    Check(school.awaiting and #school.state.sans == 2, "Kibitz didn't answer")
    school:Restart()
    Check(#school.state.sans == 0 and school.awaiting, "Restart didn't set the step up again")
end)

Test("chess school: graduation is a whole game against Kibitz, with coaching, and a win makes you a queen", function()
    local a, school = School()
    for index = 1, 39 do a.ns.charDB.chessSchool.done[a.ns.chessLessons.list[index].id] = true end
    school:Start(40)
    Settle(school)
    local chess = a.ns.games.chess
    local window = a.env.MaliGuildGamesChessSchool
    math.randomseed(5)
    for _ = 1, 150 do
        if not school.awaiting then break end
        local moves = chess.LegalMoves(school.state)
        school:Play(chess.Uci(moves[math.random(#moves)]))
        for _ = 1, 40 do
            Run(0.5)
            if school.awaiting or school.finished or school.state.result then break end
        end
    end
    Check(ChatHas(window, "can be taken for free") or ChatHas(window, "attacked and unguarded"), "Kibitz never coached")
    Check(not school.awaiting or #school.state.sans >= 100, "the game stalled")
    -- A win, set up: mate in one on the board.
    school:Start(40)
    Run(20)
    school.state = chess.Lesson("6k1/5ppp/8/8/8/8/8/R5K1 w - - 0 1")
    school:Await()
    school:Play("a1a8")
    Run(10)
    Check(school.Done(40) and school.Badge() == "queen" and ChatHas(window, "it's a queen now"), "winning didn't graduate you")
end)

Test("chess school: Kibitz answers only after your move has landed", function()
    local a, school = School()
    school:OpenPuzzle(false)
    school.puzzle = a.ns.chessTeacher.Puzzle("n3r3/3b4/2pk1pP1/p2p1p1R/P2P1P2/K4N2/2r3P1/R4B2 b - - 3 38|e8e3 f1d3 e3d3|r")
    school.steps = a.ns.chessTeacher.PuzzleSteps(school.puzzle)
    school.state = nil
    school:StartStep(1)
    Run(5)
    local board = a.env.MaliGuildGamesChessSchool.board
    school:Play("e8e3")
    Run(0.25)
    Check(#school.state.moves == 1 and board.state.sans[1] == "Re3+", "Kibitz answered before your rook landed: "
        .. table.concat(school.state.moves, " "))
    Run(1)
    Check(#school.state.moves == 2 and school.state.moves[2] == "f1d3", "Kibitz didn't answer: " .. table.concat(school.state.moves, " "))
end)

Test("chess school: the daily puzzle keeps a streak, and Hit me again doesn't count", function()
    local a, school = School()
    local teacher = a.ns.chessTeacher
    school:OpenPuzzle(false)
    Run(10)
    local function Solve()
        for _ = 1, 6 do
            Settle(school, 30)
            if school.finished then break end
            school:Play(teacher.Answer(school.state, school:Step()))
            for _ = 1, 30 do
                Run(0.5)
                if school.awaiting or school.finished then break end
            end
        end
    end
    Solve()
    Check(school.Streak() == 1 and school.SolvedToday(), "no streak after solving")
    a.ns.charDB.chessPuzzle.last = teacher.Today() - 1
    school:OpenPuzzle(false)
    Run(10)
    Solve()
    Check(school.Streak() == 2, "the streak didn't grow: " .. school.Streak())
    school:OpenPuzzle(true)
    Run(10)
    Solve()
    Check(school.Streak() == 2 and school.finished, "an extra puzzle changed the streak")
    a.ns.charDB.chessPuzzle.last = teacher.Today() - 2
    Check(school.Streak() == 0, "a missed day kept the streak")
end)

Test("chess school: Monday's mate in three gets Kibitz's toughest answer, and any second move that mates in time works", function()
    local a, school = School()
    local teacher = a.ns.chessTeacher
    local P = a.ns.chessPuzzles
    local week
    for m = 1, #P.monday do
        if #teacher.Puzzle(P.monday[m % #P.monday + 1]).seconds > 1 then week = m break end
    end
    Check(week, "no Monday puzzle with more than one second move to test")
    local today = teacher.Today
    teacher.Today = function() return 7 * week - 3 end
    school:OpenPuzzle(false)
    teacher.Today = today
    local window = a.env.MaliGuildGamesChessSchool
    local puzzle = school.puzzle
    Check(puzzle.n == 3 and window.panel.header.text == "Mate in three", "Monday isn't a mate in three: " .. tostring(window.panel.header.text))
    Check(Settle(school), "the puzzle never asked for a move")
    school:Play(puzzle.moves[1])
    Check(Settle(school), "no second move asked for")
    Check(school.state.moves[2] == puzzle.moves[2], "Kibitz didn't give his toughest answer: " .. tostring(school.state.moves[2]))
    local dual
    for _, second in ipairs(puzzle.seconds) do
        if second ~= puzzle.moves[3] then dual = second end
    end
    school:Play(dual)
    Check(Settle(school), "Kibitz didn't answer the other second move")
    Check(#school.state.moves == 4 and school.misses == 0, "the other second move wasn't taken: " .. table.concat(school.state.moves, " "))
    school:Play(teacher.Answer(school.state, school:Step()))
    for _ = 1, 30 do
        if school.finished then break end
        Run(0.5)
    end
    Check(school.finished and school.state.result and school.state.result.reason == "checkmate", "the puzzle didn't end in mate")
end)

Test("chess school: changing lessons clears the chat and puts the new board up at once, openings included", function()
    local a, school = School()
    local chess = a.ns.games.chess
    school:Start(LessonIndex(a, "values"))
    Check(Settle(school), "the first lesson never asked for a move")
    local window = a.env.MaliGuildGamesChessSchool
    local old = window.board.state
    school:Start(LessonIndex(a, "italian"))
    Check(window.board.state ~= old and window.board.state == school.state, "the last lesson's board stayed up")
    Check(chess.Fen(school.state):find("rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR", 1, true) == 1, "the opening doesn't start from the first position")
    Check(window.board.teach == nil and #window.chat.lines == 1, "marks or the old chat stayed: " .. #window.chat.lines .. " lines")
    Run(6)
    Check(#window.chat.lines > 1, "Kibitz didn't start the introduction")
    old = window.board.state
    school:Start(LessonIndex(a, "fork"))
    Check(window.board.state ~= old and #window.chat.lines == 1, "switching mid-introduction kept the board or the chat")
    Run(6)
    school:Start(school.lessonIndex)
    Check(#window.chat.lines == 1, "Restart kept the chat")
end)

Test("chess help: the school is a click away, but waits while you play a person", function()
    local a, b = ChessGame()
    local window = GameWindowOf(a, "chess")
    window.help:Click()
    local button = window.rules.buttons[1]
    Check(button and button.label.text == "Open the Chess School", "the chess help has no school button")
    Check(not button:IsEnabled() and button.note.text == "It'll be here after your game.", "the school is offered mid-game against a person")
    a.ns.chessSchool.Open()
    Run(2)
    local school = a.env.MaliGuildGamesChessSchool
    Check(school:IsShown(), "the school didn't open from the lobby menu's call")
    Check(a.ns.match.Play("e2e4"), "the live game stopped taking moves with the school open")
    Run(1)
    Check(Fen(a) == Fen(b) and Fen(b):find("4P3", 1, true), "the live game didn't carry on")
    Check(school.board.state ~= a.ns.match.Current().state, "the school's board is the live game's")
    school:Hide()
    a.ns.match.Resign()
    Run(2)
    Check(button:IsEnabled() and button.note.text == "Picks up where you left off.", "the button didn't light up after the game")
    button:Click()
    Run(1)
    Check(school:IsShown() and a.ns.chessSchool.mode == "lesson", "the button didn't open the school")

    local c = Client("Ithras Grimvalor")
    c:Login()
    Run(3)
    c.ns.tables.CreatePractice("chess", "easy")
    Run(2)
    local practice = GameWindowOf(c, "chess")
    practice.help:Click()
    Check(practice.rules.buttons[1]:IsEnabled(), "the school waits during a game against the computer")
end)

-- Text measured the way the game draws it, from the font files.
local FONT_WIDTHS = dofile(ROOT .. "tests/fontwidths.lua")
local function Measure(region)
    local text = tostring(region.text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    local name = tostring(region.font or ""):match("([%w%-]+%.ttf)$")
    local widths = name and FONT_WIDTHS[name]
    local size = region.fontHeight or 12
    local width = 0
    for i = 1, #text do
        width = width + (widths and (widths[text:byte(i)] or 60) or 55) * size / 100
    end
    -- Text under 10 draws wider in the game than the font's own widths say (each letter lands
    -- on whole pixels): "Part 4: Checkmates" at 9 measured 85 here but needed about 93 there,
    -- while at 10, "Look before moving" fits as measured.
    if size < 10 then width = width * 1.1 end
    if region.w and region.wordWrap == false and region.limitWidth then width = math.min(width, region.w) end
    return width
end

-- Where a region sits on the board, from its anchors: left, top, right, bottom, y downward.
local function BoardRect(region, board)
    if region == board then return 0, 0, 900, 584 end
    local text = region.kind == "FontString"
    local w = text and Measure(region) or (region.w or 0)
    local h = text and (region.fontHeight or 12) or (region.h or 0)
    if text and region.limit then w = math.min(w, region.limit) end
    local L, R, T, B, CX, CY
    for _, p in ipairs(region.points or {}) do
        if p[1] == "ALL" then
            L, T, R, B = BoardRect(p[2] or region.parent, board)
        else
            local point, rel, relPoint, x, y = p[1], region.parent, nil, 0, 0
            if type(p[2]) == "table" then
                rel, relPoint, x, y = p[2], p[3] or point, p[4] or 0, p[5] or 0
            elseif type(p[2]) == "string" then
                relPoint, x, y = p[2], p[3] or 0, p[4] or 0
            else
                relPoint, x, y = point, p[2] or 0, p[3] or 0
            end
            local l, t, r, b = BoardRect(rel, board)
            local ax = relPoint:find("LEFT") and l or (relPoint:find("RIGHT") and r or (l + r) / 2)
            local ay = relPoint:find("TOP") and t or (relPoint:find("BOTTOM") and b or (t + b) / 2)
            ax, ay = ax + x, ay - y
            if point:find("LEFT") then L = ax elseif point:find("RIGHT") then R = ax else CX = ax end
            if point:find("TOP") then T = ay elseif point:find("BOTTOM") then B = ay else CY = ay end
        end
    end
    if not L and not R and not CX then L = 0 end
    if not T and not B and not CY then T = 0 end
    if L and R then w = R - L elseif L then R = L + w elseif R then L = R - w else L, R = CX - w / 2, CX + w / 2 end
    if T and B then h = B - T elseif T then B = T + h elseif B then T = B - h else T, B = CY - h / 2, CY + h / 2 end
    return L, T, R, B
end

Test("chess school: nothing in the panel or on the plaques overlaps or leaves its frame, in any part or step", function()
    local a, school = School()
    school:Start(1)
    Run(1)
    local window = a.env.MaliGuildGamesChessSchool
    local board, panel = window.board, window.panel
    local L = a.ns.games.chess.layout
    local inner = school.inner
    local frame = { inner.left, inner.top, inner.right, inner.bottom }
    local problems = {}
    -- The inside the panel keeps to really is inside the frame, on every board: map its edges
    -- back into the tray art and check they land on the dark field, not the bright frame.
    for _, surface in ipairs(CHESS_SURFACES) do
        local width, height, At = assert(ReadPNG(ROOT .. "media/chess/modern/parts-" .. surface .. ".png"))
        local function Lum(u, v)
            local r, g, b = At(math.floor(u * width), math.floor(v * height))
            return 0.2126 * r + 0.7152 * g + 0.0722 * b
        end
        local l, t, r, b = L.sideX - 6, 86, L.sideX + L.sideW + 6, 498
        -- The panel's nine pieces: corners of 32 texels at the trays' scale.
        local c = 32 / 256
        local cx, cy = 32 * 154 / 256, 32 * 108 / 128
        local function U(x)
            if x < l + cx then return (x - l) / cx * c end
            if x > r - cx then return 1 - (r - x) / cx * c end
            return c + (x - l - cx) / (r - l - 2 * cx) * (1 - 2 * c)
        end
        local function V(y)
            if y < t + cy then return 0.25 + (y - t) / cy * c end
            if y > b - cy then return 0.75 - (b - y) / cy * c end
            return 0.25 + c + (y - t - cy) / (b - t - 2 * cy) * (0.5 - 2 * c)
        end
        local field, band = Lum(0.5, 0.5), Lum(0.5, 0.25 + 12 / 256)
        for _, point in ipairs({ { (inner.left + inner.right) / 2, inner.top }, { (inner.left + inner.right) / 2, inner.bottom },
            { inner.left, 300 }, { inner.right, 300 } }) do
            local lum = Lum(U(point[1]), V(point[2]))
            if math.abs(lum - field) > math.abs(lum - band) then
                problems[#problems + 1] = string.format("%s: the panel's inside at (%d, %d) is on the frame", surface, point[1], point[2])
            end
        end
    end
    local function Inspect(where)
        local boxes = {}
        local function Add(name, region)
            if not a:Visible(region) or (region.kind == "FontString" and (region.text or "") == "") then return end
            local l, t, r, b = BoardRect(region, board)
            boxes[#boxes + 1] = { name = name, l = l, t = t, r = r, b = b }
            if l < frame[1] or r > frame[3] or t < frame[2] or b > frame[4] then
                problems[#problems + 1] = string.format("%s: %s leaves the panel (%.0f,%.0f,%.0f,%.0f)", where, name, l, t, r, b)
            end
        end
        Add("title", panel.title)
        Add("header", panel.header)
        Add("left arrow", panel.left)
        Add("right arrow", panel.right)
        for index, row in ipairs(panel.rows) do
            Add("row " .. index .. " number", row.number)
            Add("row " .. index .. " check", row.check)
            Add("row " .. index .. " name", row.name)
        end
        Add("task", panel.task)
        Add("step", panel.step)
        for index, dot in ipairs(panel.dots) do Add("dot " .. index, dot) end
        for _, key in ipairs({ "hint", "restart", "again" }) do
            local button = panel[key]
            Add(key, button)
            if a:Visible(button) and Measure(button.label) > button.w - 8 then
                problems[#problems + 1] = where .. ": " .. key .. "'s label doesn't fit"
            end
        end
        for i = 1, #boxes do
            for j = i + 1, #boxes do
                local p, q = boxes[i], boxes[j]
                if p.l < q.r + 2 and q.l < p.r + 2 and p.t < q.b and q.t < p.b then
                    problems[#problems + 1] = where .. ": " .. p.name .. " touches " .. q.name
                end
            end
        end
    end
    local list = a.ns.chessLessons.list
    for index = 1, #list + 1 do
        a.ns.charDB.chessSchool.done = {}
        for before = 1, index - 1 do a.ns.charDB.chessSchool.done[(list[before] or {}).id or "graduation"] = true end
        school.mode, school.lessonIndex, school.browse, school.finished = "lesson", index, nil, false
        school.steps = a.ns.chessTeacher.Steps(index > #list and a.ns.chessLessons.graduation or list[index])
        for step = 1, #school.steps do
            school.stepIndex = step
            school:PaintPanel()
            Inspect("lesson " .. index .. " step " .. step)
        end
        school.finished = true
        school:PaintPanel()
        Inspect("lesson " .. index .. " done")
    end
    for part = 1, 4 do
        school.browse = part
        school:PaintPanel()
        Inspect("part " .. part)
    end
    for _, extra in ipairs({ false, true }) do
        school:OpenPuzzle(extra)
        school:PaintPanel()
        Inspect("puzzle")
        school.finished = true
        school:PaintPanel()
        Inspect("puzzle solved")
    end
    -- The plaques: names centred beside the medals, inside the plaque.
    for place, plaque in pairs(panel.plaques) do
        local y = place == "top" and 30 or 510
        local ml, mt, mr, mb = BoardRect(plaque.medal, board)
        for _, key in ipairs({ "title", "name" }) do
            local text = plaque[key]
            if a:Visible(text) and (text.text or "") ~= "" then
                local l, t, r, b = BoardRect(text, board)
                if l < mr + 4 or r > L.sideX + L.sideW + 2 or t < y - 2 or b > y + 46 then
                    problems[#problems + 1] = string.format("%s plaque: %s sits outside its room (%.0f,%.0f,%.0f,%.0f)", place, key, l, t, r, b)
                end
            end
        end
    end
    local top = panel.plaques.top
    local _, tt = BoardRect(top.title, board)
    local _, _, _, nb = BoardRect(top.name, board)
    Check(math.abs((tt + nb) / 2 - 52) <= 2, "Kibitz's name and title aren't centred on his plaque: " .. (tt + nb) / 2)
    Check(#problems == 0, #problems .. " problems:\n      " .. table.concat(problems, "\n      ", 1, math.min(#problems, 12)))
end)

Test("chess: Modern and Classic switch in place, and the board's choices follow the room", function()
    local a, b = ChessGame()
    local board = a.env.MaliGuildGamesGamechess.board
    local scale = board.scale
    a.ns.SetGameOption("chess", "look", "classic")
    Run(0.1)
    Check(board.look == "classic" and board.width == board.classicSize[1] and a:Visible(board.list) and not board.room.shown,
        "Classic isn't the old board")
    Check(Cell(a, "e2").piece.fill.shown and not Cell(a, "e2").model.shown and not a:Visible(board.plaques.bottom.back),
        "Modern pieces on the Classic board")
    Check(board.scale ~= scale, "the window didn't fit the board again")
    a.ns.SetGameOption("chess", "look", "modern")
    Run(0.1)
    Check(board.look == "modern" and board.room.shown and board.width == 900 and math.abs(board.scale - scale) < 1e-6,
        "back to Modern")
    a.ns.SetGameOption("chess", "room", "felden")
    Run(0.1)
    Check(board.surfaceKey == "slate" and board.setKey == "crystal" and board.frame.grid[1].shown,
        "the fel den's board and set, matched to the room")
    a.ns.SetGameOption("chess", "set", "fantasy")
    Run(0.1)
    Check(Cell(a, "e1").model.texture:find("fantasy%-white%-king$") and Cell(a, "e8").model.texture:find("fantasy%-black%-king$"),
        "the Fantasy set")
    a.ns.SetGameOption("chess", "room", "lounge")
    Run(0.1)
    Check(board.setKey == "fantasy", "a chosen set didn't stay when the room changed")
    a.ns.SetGameOption("chess", "room", "felden")
    a.ns.SetGameOption("chess", "surface", "marble")
    Run(0.1)
    Check(Cell(a, "e2").back.texture:find("board%-marble$") and not board.frame.grid[1].shown, "a chosen board")
    a.ns.SetGameOption("chess", "surface", "room")
    a.ns.SetGameOption("chess", "room", "gone")
    Run(0.1)
    Check(board.room.key == "terrace" and board.surfaceKey == "starlight"
        and a.ns.games.chess.ChosenBoard().squares:find("board%-starlight$"),
        "an unknown saved room didn't fall back to Celestial, here and in the lobby's copy")
end)

Test("debug chatfill: the table chats in your own log only", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    local function ChatSent(from)
        for i = from + 1, #a.sent do
            if tostring(a.sent[i].text):find(":T?CHAT:") then return true end
        end
    end
    local sent = #a.sent
    a:Slash("debug chatfill")
    Run(0.5)
    local lobby = a.ns.chat.Lines("lobby")
    Check(not ChatSent(sent) and #lobby >= 25, "away from a table, the lobby chat didn't fill on this screen alone")
    Check(a.ns.ConjuredAs(lobby[1]:match("|c%x%x%x%x%x%x%x%x(.-)|r")), "the lobby fill isn't from made-up guildmates")
    a.ns.tables.CreatePractice("darts", "easy", "501")
    Run(1)
    local window = a.env.MaliGuildGamesGamedarts
    sent = #a.sent
    a:Slash("debug chatfill")
    Run(0.5)
    Check(not ChatSent(sent), "the fill went out over the network")
    Check(a:Visible(window.chat) and #window.chat.lines >= 26, "the chat didn't fill: " .. #(window.chat.lines or {}))
    Check(a:Heard("Jester") and a:Heard("joined the table"), "not the table's own players")
    local long = 0
    for _, line in ipairs(window.chat.lines) do long = math.max(long, #line) end
    Check(long >= 200, "no line at the length limit")
    a.ns.tables.Leave()
    Run(1)
    a.ns.tables.CreatePractice("darts", "easy", "501")
    Run(1)
    Check(#(window.chat.lines or {}) == 0, "the next practice table kept the old chat")
end)

Test("darts: the host picks a mode, and everyone sees and plays it", function()
    local clients, id = DartsTable({ "Mali Gnosis", "Ithras Grimvalor" }, "cricket")
    local host, guest = clients[1], clients[2]
    Check(guest.ns.tables.Get(id).mode == "cricket", "the mode didn't travel with the table")
    guest:Slash("")
    Run(1)
    Check(guest:Text("Darts \194\183 Cricket"), "lobby doesn't name the mode")
    host.ns.tables.Start()
    Run(3)
    Check(guest.ns.match.Current().state.mode == "cricket" and host.ns.match.Current().state.mode == "cricket",
        "the game isn't cricket")
    Check(guest.env.MaliGuildGamesGamedarts.board.left.title.text == "CRICKET", "the board doesn't say which game")
    Check(not guest.ns.tables.Supported({ game = "darts", mode = "bowling", version = 1 }), "an unknown mode looks joinable")
    Check(not guest.ns.tables.Supported({ game = "chess", mode = "cricket", version = 1 }), "a mode on a game without modes")
    local saved = host.env.MaliGuildGamesCharDB
    Check(saved.hosted.mode == "cricket", "the mode isn't saved for a reload")
end)

Test("darts: the new table window offers modes only for games that have them", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    a:Slash("")
    a:Button("New table"):Click()
    local window = a.env.MaliGuildGamesNewTable
    local function Pick(dropdown, label)
        dropdown:Click()
        for _, f in ipairs(a.frames) do
            if f.kind == "Button" and type(f.text) == "table" and f.text.text == label and a:Visible(f) then
                f:Click()
                return
            end
        end
        error("no menu row " .. label)
    end
    Pick(window.game, "Chess")
    Check(not window.mode.shown, "Chess shouldn't offer modes")
    local height = window:GetHeight()
    Check(not window.rulePanels.darts.shown, "darts rules shown for Chess")
    Pick(window.game, "Darts")
    Check(window.mode.shown and window.modeLabel.shown, "no mode picker for darts")
    Check(window.rulePanels.darts.shown and window:GetHeight() == height + 64, "no room made for the darts rules")
    Pick(window.mode, "501")
    local aim, rounds = window.rulePanels.darts.rows[1], window.rulePanels.darts.rows[2]
    Check(rounds:GetChecked(), "the round limit should start on")
    Pick(aim, "Easy")
    rounds:Click()
    a:Button("Create"):Click()
    Run(1)
    Check(a.ns.tables.Mine().mode == "501", "picked 501, got " .. tostring(a.ns.tables.Mine().mode))
    Check(a.ns.tables.Mine().rules == "aim=easy,rounds=0", "rules " .. tostring(a.ns.tables.Mine().rules))
    Check(a:Text("Darts \194\183 501"), "table window doesn't name the mode")
end)

Test("darts: the host's table rules reach every player and the game", function()
    local clients, id = DartsTable({ "Mali Gnosis", "Ithras Grimvalor" }, "501")
    local host, guest = clients[1], clients[2]
    host.ns.tables.Leave()
    Run(3)
    host.ns.tables.Create("darts", true, true, "501", { aim = "hard", rounds = false })
    Run(3)
    id = host.ns.tables.Mine().id
    Check(guest.ns.tables.Get(id).rules == "aim=hard,rounds=0", "rules didn't travel: " .. tostring(guest.ns.tables.Get(id).rules))
    guest.ns.tables.Sit(id, 0)
    Run(3)
    host.ns.tables.Start()
    Run(3)
    for _, client in ipairs(clients) do
        local state = client.ns.match.Current().state
        Check(state.aim == "hard" and state.limit == false, client.name .. " plays different rules")
    end
    Check(host.env.MaliGuildGamesCharDB.hosted.rules == "aim=hard,rounds=0", "rules not saved for a reload")
    local board = host.env.MaliGuildGamesGamedarts.board
    Check(board.right.aim.text == "Hard, no limit", "the board doesn't show the rules")
    Check(board.right.round.text == "1", "an unlimited game still counts to 20")
end)

Test("darts: aim speed sets how fast the lines sweep", function()
    local function SweepAfter(aim, seconds)
        local a = Client("Mali Gnosis")
        a:Login()
        Run(3)
        a.ns.tables.CreatePractice("darts", "easy", "501", { aim = aim })
        Run(1)
        local board = a.env.MaliGuildGamesGamedarts.board
        board.aim = { phase = "x", start = a.env.GetTime() - seconds }
        return board:Sweep("x")
    end
    Check(SweepAfter("normal", 1.0) == 1000, "normal takes a second edge to edge")
    Check(SweepAfter("easy", 1.6) == 1000 and SweepAfter("easy", 1.0) < 750, "easy isn't slower")
    Check(SweepAfter("hard", 0.77) == 1000 and SweepAfter("hard", 1.0) < 900, "hard isn't faster")
end)

Test("darts: calls float up from where the dart lands, sized by the hit", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    a.ns.tables.CreatePractice("darts", "easy", "501")
    Run(1)
    local board = a.env.MaliGuildGamesGamedarts.board
    local match = a.ns.match.Current()
    local state = match.state
    Run(0.2)
    local function Land(dart)
        state.darts[#state.darts + 1] = dart
        state.rng = state.rng + 1
        board:Update(state, 1, true, nil)
    end
    Land({ code = "T20", x = 0, y = 605, points = 60 })
    local call, worth = Floating(board, "Triple 20!"), Floating(board, "60")
    Check(call and call.big and worth and not worth.big, "triple call: " .. FloatTexts(board))
    local x, y = 450, 292 - 605 * 249 / 1300
    Check(math.abs(call.x - x) < 1 and math.abs(call.y - (y - 34)) < 1, "the call isn't over the dart")
    Check(call.text == call.glide, "the call isn't made of gliding letters")
    local accent = a.ns.parts.Legible(a.ns.style.Color("accent"))
    Check(math.abs(call.glide.color[1] - accent[1]) < 1e-6, "a triple isn't in the accent color")
    local top = -call.text.points[1][5]
    Run(0.5)
    Check(-call.text.points[1][5] < top - 2 and call.busy, "the call doesn't rise")
    Run(1.7)
    Check(not call.busy and not call.text.shown, "the call never fades")
    Land({ code = "S5", x = 0, y = -800, points = 5 })
    local single = Floating(board, "5")
    Check(single and not single.big and not Floating(board, "Triple 20!"), "a single should be plain and smaller")
    local thrown = state.darts
    thrown[3] = { code = "M", x = 0, y = 1290 }
    state.darts, state.last, state.lastTurn[1] = {}, { seat = 1, darts = thrown }, 5
    state.rng = state.rng + 1
    board:Update(state, 1, false, nil)
    local miss = Floating(board, "Miss")
    Check(miss and miss.y >= 30, "a miss at the top runs off the board")
    local summary = Floating(board, "Turn: 5")
    Check(summary and summary.start > a.env.GetTime() and summary.text.alpha == 0, "the turn summary should wait a moment")
    Run(0.6)
    Check(summary.text.alpha > 0.9, "no turn summary")
    state.darts = { { code = "DB", x = 0, y = 0, points = 50 } }
    state.rng = state.rng + 1
    board:Update(state, 1, true, nil)
    Check(Floating(board, "Bullseye!") and Floating(board, "Bullseye!").big, "the bull isn't big")
    state.darts, state.last, state.lastTurn[2] = {}, { seat = 2, bust = true, darts = { { code = "T20", x = 0, y = 605, bust = true } } }, "x"
    state.rng = state.rng + 1
    board:Update(state, 1, false, nil)
    Check(Floating(board, "Jester: Bust!"), "bust summary: " .. FloatTexts(board))
end)

Test("darts: what each dart did, in every mode", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    a.ns.tables.CreatePractice("darts", "easy", "cutthroat")
    Run(1)
    local board = a.env.MaliGuildGamesGamedarts.board
    local state = a.ns.match.Current().state
    state.darts = { { code = "T20", x = 0, y = 605, closed = 20 } }
    state.rng = state.rng + 1
    board:Update(state, 1, true, nil)
    Check(Floating(board, "Triple 20!") and Floating(board, "Closed 20"), "close: " .. FloatTexts(board))
    state.darts[2] = { code = "D19", x = 0, y = 0, gave = 38, to = 2 }
    state.rng = state.rng + 1
    board:Update(state, 1, true, nil)
    Check(Floating(board, "Double 19") and Floating(board, "+38 to Jester"), "cutthroat: " .. FloatTexts(board))
    state.mode = "cricket"
    state.darts[3] = { code = "S18", x = 0, y = 0, points = 18 }
    state.rng = state.rng + 1
    board:Update(state, 1, true, nil)
    Check(Floating(board, "18") and Floating(board, "+18"), "cricket points: " .. FloatTexts(board))
    state.mode = "301"
    state.darts = { { code = "T20", x = 0, y = 605, shut = true } }
    state.rng = state.rng + 1
    board:Update(state, 1, true, nil)
    Check(Floating(board, "No double yet"), "301 before the double: " .. FloatTexts(board))
end)

Test("darts: X marks or dots instead of darts, in the board's colors or the basic ones", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    a.ns.SetGameOption("darts", "room", "tavern")
    a.ns.tables.CreatePractice("darts", "easy", "501")
    Run(1)
    local board = a.env.MaliGuildGamesGamedarts.board
    local match = a.ns.match.Current()
    match.state.darts = { { code = "T20", x = 0, y = 605 }, { code = "S1", x = 200, y = 700 } }
    board:Update(match.state, 1, true, nil)
    local dart = board.darts[1]
    Check(dart.shown and dart.body.shown and not dart.mark.shown and not dart.dot[2].shown, "darts by default")
    a.ns.SetGameOption("darts", "dartStyle", "marks")
    Run(0.1)
    Check(dart.shown and dart.mark.shown and not dart.body.shown and not dart.flight.shown, "no X mark")
    Check(dart.mark.texture:find("hit%-x$") and math.abs(dart.mark.vertex[1] - 0.86) < 1e-6
        and math.abs(dart.mark.vertex[2] - 0.5) < 1e-6, "mark not in the tavern board's first color")
    Check(board.darts[2].mark.shown and not board.darts[3].shown, "wrong number of marks")
    a.ns.SetGameOption("darts", "dartColors", "basic")
    Run(0.1)
    Check(math.abs(dart.mark.vertex[1] - 0.92) < 1e-6 and math.abs(dart.mark.vertex[2] - 0.3) < 1e-6,
        "basic colors not used")
    local swatch = board.left.swatches[1]
    Check(swatch.shown and math.abs(swatch.color[1] - 0.92) < 1e-6 and not board.left.swatches[3].shown,
        "no color under the chalk name")
    a.ns.SetGameOption("darts", "dartStyle", "dots")
    Run(0.1)
    Check(dart.shown and dart.dot[1].shown and dart.dot[2].shown and dart.dot[3].shown and not dart.mark.shown
        and not dart.body.shown, "no dot")
    Check(dart.dot[2].texture:find("dot%-fill$") and math.abs(dart.dot[2].vertex[1] - 0.92) < 1e-6, "dot not tinted")
    Check(dart.dot[1].w == 14 and dart.dot[1].points[1][1] == "CENTER", "dot not centered on the hit")
end)

Test("darts: real-size darts, and player colors that follow the board", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    a.ns.tables.CreatePractice("darts", "easy", "cricket")
    Run(1)
    local board = a.env.MaliGuildGamesGamedarts.board
    local match = a.ns.match.Current()
    match.state.darts = { { code = "T20", x = 0, y = 605 } }
    board:Update(match.state, 1, true, nil)
    Run(1)
    local dart = board.darts[1]
    Check(math.abs(dart.w - 498 * 64 / 404) < 1e-6 and dart.w == dart.h, "the dart isn't real size: " .. tostring(dart.w))
    Check(dart.body.texture:find("dart$") and dart.flight.texture:find("dart%-flight$"), "wrong dart art")
    match.state.darts[2] = { code = "S1", x = 200, y = 700 }
    match.state.rng = match.state.rng % 1000 + 7
    board.ring = { x = 450 + 200 * 249 / 1300, y = 292 - 700 * 249 / 1300, start = a.env.GetTime() }
    board:Update(match.state, 1, true, nil)
    Check(board.halo.shown and board.darts[1].shown and not board.darts[2].shown, "the dart didn't wait for its ring")
    Run(0.3)
    Check(board.darts[2].shown, "the dart never came")
    Run(1)
    local swatch = board.left.swatches
    local function Seat(n) return swatch[n].color end
    local expect = {
        { "classic", { 0.86, 0.2, 0.18 }, { 0.22, 0.4, 0.88 } },
        { "fel", { 0.5, 0.95, 0.25 }, { 0.68, 0.42, 0.96 } },
        { "frost", { 0.86, 0.2, 0.26 }, { 0.98, 0.8, 0.3 } },
    }
    local function Same(a1, b1)
        return math.abs(a1[1] - b1[1]) < 1e-6 and math.abs(a1[2] - b1[2]) < 1e-6 and math.abs(a1[3] - b1[3]) < 1e-6
    end
    for _, case in ipairs(expect) do
        a.ns.SetGameOption("darts", "board", case[1])
        Run(0.1)
        Check(Same(dart.flight.vertex, case[2]), case[1] .. ": flights not in the board's colors")
        Check(swatch[1].shown and Same(Seat(1), case[2]) and Same(Seat(2), case[3]) and not swatch[3].shown,
            case[1] .. ": no dart color under the chalk names")
        local names = board.left.names
        Check(Same(names[1].shown.color, { 0.4375, 0.835, 0.94 })
            and Same(names[2].shown.color, { 0.7525, 0.8725, 0.5875 }), case[1] .. ": names aren't in class colors")
    end
    a.ns.SetGameOption("darts", "board", "room")
    a.ns.SetGameOption("darts", "room", "felden")
    Run(0.1)
    Check(Same(Seat(1), expect[2][2]), "matching the room's board doesn't bring its colors")
    a.ns.SetGameOption("darts", "dartColors", "basic")
    Run(0.1)
    Check(Same(Seat(1), { 0.92, 0.3, 0.26 }) and Same(Seat(2), { 0.3, 0.56, 0.95 })
        and Same(dart.flight.vertex, { 0.92, 0.3, 0.26 }), "basic colors don't reach the dashes and flights")
    Check(Same(board.left.names[1].shown.color, { 0.4375, 0.835, 0.94 }), "the name color followed the darts")
end)

Test("darts: quick throwing doesn't swamp the channel or hold up chat", function()
    local clients = DartsTable({ "Mali Gnosis", "Ithras Grimvalor" }, "cricket")
    local host, guest = clients[1], clients[2]
    host.ns.tables.Start()
    Run(3)
    math.randomseed(31)
    local chats = 0
    for step = 1, 90 do
        local match = host.ns.match.Current()
        if match.result then break end
        local seat = host.ns.games.darts.Turn(match.state)
        local mover = host.ns.match.MySeat() == seat and host or guest
        local state = mover.ns.match.Current().state
        if mover.ns.games.darts.Turn(state) == mover.ns.match.MySeat() then
            mover.ns.match.Play(mover.ns.games.darts.Bot(state, seat, "hard"))
        end
        if step % 10 == 0 then
            chats = chats + 1
            host.ns.chat.Send("table", "line " .. chats)
        end
        Run(0.6)
    end
    Run(6)
    for _, client in ipairs(clients) do
        Check(not client:Said("trouble getting through"), client.name .. " had moves time out")
        Check(client.throttled == 0, client.name .. " hit the server's message limit")
    end
    local heard
    for index = 1, 6 do
        if guest:Heard("line " .. chats, index) then heard = true end
    end
    Check(heard, "table chat didn't get through")
    local saves = DartsSaves(clients)
    Check(saves[1] == saves[2], "clients drifted apart")
end)

Test("darts: three players over the network, cricket to the end, all in step", function()
    local clients = DartsTable({ "Mali Gnosis", "Ithras Grimvalor", "Cara Wynd" }, "cricket")
    local host = clients[1]
    Check(host.ns.tables.Start(), "couldn't start")
    Run(3)
    math.randomseed(21)
    PlayDarts(clients, 400)
    Run(3)
    local saves = DartsSaves(clients)
    Check(host.ns.match.Current().result, "the game never ended")
    Check(saves[1] == saves[2] and saves[2] == saves[3], "clients ended differently")
    for _, client in ipairs(clients) do
        Check(client.throttled == 0, client.name .. " hit the server's message limit")
    end
end)

Test("darts: the room fills the window, with the chat on glass under the cabinet", function()
    local clients = DartsTable({ "Mali Gnosis", "Ithras Grimvalor" }, "501")
    clients[1].ns.SetGameOption("darts", "room", "tavern")
    clients[1].ns.tables.Start()
    Run(3)
    local a = clients[1]
    local window = a.env.MaliGuildGamesGamedarts
    local board, layout = window.board, window.layout
    Check(layout and layout.glass, "darts didn't take the full-window layout")
    local glass = layout.glass
    for _, key in ipairs({ "status", "chatPanel", "chatInput" }) do
        Check(window[key].parent == glass, key .. " isn't on the glass")
    end
    for _, key in ipairs({ "resign", "rematch", "offer", "accept", "decline", "stop", "ask" }) do
        Check(window[key].parent == window, key .. " isn't up in the title bar")
    end
    local highest = 0
    for _, f in ipairs(Tree(board)) do highest = math.max(highest, f:GetFrameLevel()) end
    Check(glass:GetFrameLevel() > highest, "the board draws over the chat")
    local corner = glass.points[2]
    Check(corner[1] == "BOTTOMRIGHT" and corner[2] <= -16 and corner[3] >= 16, "the glass covers the resize grip")
    for _, frame in ipairs({ window.chatInput, window.chatPanel, window.chat }) do
        Check(frame:GetFrameLevel() > glass:GetFrameLevel(), "something on the glass draws under it")
    end
    a.ns.ui.Front(window)
    highest = 0
    for _, f in ipairs(Tree(board)) do highest = math.max(highest, f:GetFrameLevel()) end
    Check(glass:GetFrameLevel() > highest and window.chat:GetFrameLevel() > glass:GetFrameLevel(),
        "bringing the window forward put the board over the chat")
    Check(not board.room.mouse and not glass.mouse, "the room or the glass would block dragging the window")
    Check(not window.chatPanel.maliFill, "a second dark box behind the chat")

    local today = { math.floor((900 + 28) * 0.6), math.floor(584 * 0.6 + 48 + 78 + 124) }
    Check(window.bounds[1] <= today[1] and window.bounds[2] <= today[2], "the window can't shrink as far as before")
    local function Reach()
        local p = board.room.wall.points
        return -p[1][4], p[1][5], p[2][4], -p[2][5]
    end
    window:SetSize(1600, 900)
    local width, height = 1600 - 12, 900 - 40 - 6
    local space = 900 - (board.height * 0.6 + 40 + 6) - (window.bounds[2] - (board.height * 0.6 + 40 + 6)) + 0
    local scale = board.scale
    Check(math.abs(scale - math.min(width / 900, (height - (window.bounds[2] - math.floor(584 * 0.6) - 46)) / 584)) < 0.02,
        "the board isn't as big as the window allows: " .. scale)
    local left, top, right, bottom = Reach()
    Check(math.abs(left - ((width - 900 * scale) / 2 / scale + 1)) < 1e-6 and left == right and left > 100,
        "the wall doesn't reach the window's sides: " .. left)
    Check(math.abs((top + 584 + bottom - 2) * scale - height) < 1e-6, "the wall doesn't reach the top and bottom")
    local coords = board.room.wall.coords
    Check(math.abs(coords[1] + left / 192) < 1e-6 and math.abs(coords[3] + top / 192) < 1e-6,
        "the wall's boards don't line up with the room's own")
    local lamp = board.room.lamps[2].halo.points
    local lampLeft = lamp[1][4]
    local function EdgeWidth()
        local p = board.room.vignette[1].points
        return p[2][4] - p[1][4], p[1][5] - p[2][5]
    end
    local wideAcross, wideDown = EdgeWidth()
    window:SetSize(1000, 900)
    Check(board.room.lamps[2].halo.points[1][4] == lampLeft, "the lamps move with the window")
    local across, down = EdgeWidth()
    Check(across == wideAcross and down == wideDown and math.abs(across - 0.32 * board.room:GetWidth()) < 1e-6,
        "the dark edges change width with the window")
    local _, _, _, narrowBottom = Reach()
    Check(narrowBottom > 0, "the wall stops above the chat")

    window:SetSize(9000, 9000)
    window:ApplyBounds()
    Check(window:GetWidth() <= 1920 - 20 and window:GetHeight() <= 1080 - 20, "the window can grow past the screen")
end)

Test("Hold'em takes the full window too, with its chat over the table's room", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    a.ns.tables.CreatePractice("holdem", "normal", "cash", { chips = "1000", blinds = "10" }, 3)
    Run(2)
    local window = a.env.MaliGuildGamesGameholdem
    Check(window and window.layout and window.status.parent == window.layout.glass, "Hold'em isn't full-window")
    a.ns.ui.Front(window)
    local highest = 0
    for _, f in ipairs(Tree(window.board)) do highest = math.max(highest, f:GetFrameLevel()) end
    Check(window.layout.glass:GetFrameLevel() > highest, "Hold'em's table draws over the chat")
    window:SetSize(1600, 900)
    Check(window.board.room.reach[1] > 50, "the room doesn't fill the window")
end)

Test("darts: four on one chalkboard: letters that tell players apart, marks and points in their columns", function()
    local clients = DartsTable({ "Mali Gnosis", "Ithras Grimvalor", "Mina Vale", "Ilsa Thorn" }, "cricket")
    clients[1].ns.tables.Start()
    Run(3)
    local a = clients[1]
    local board = a.env.MaliGuildGamesGamedarts.board
    local match = a.ns.match.Current()
    local state = match.state
    state.scores = { 120, 135, 7, 250 }
    for seat = 1, 4 do state.marks[seat][20], state.marks[seat][25] = 3, 2 end
    board:Update(state, 1, true, nil)
    local left = board.left
    local letters = {}
    for column = 1, 4 do letters[column] = left.names[column].text end
    Check(table.concat(letters, ",") == "Ma,It,Mi,Il", "initials that clash: " .. table.concat(letters, ","))
    local xs = {}
    for column = 1, 4 do xs[column] = left.names[column].shown.points[1][4] end
    for column = 1, 4 do
        local mark = left.marks[column][1]
        local gap = column % 2 == 1 and xs[column + 1] - xs[column] or xs[column] - xs[column - 1]
        Check(mark.shown and mark.w <= gap - 2, "a Cricket mark wider than its column: " .. mark.w .. " in " .. gap)
    end
    for _, pair in ipairs({ { 1, 2 }, { 3, 4 } }) do
        local p, q = left.points[pair[1]], left.points[pair[2]]
        local px, qx = p.shown.points[1][4], q.shown.points[1][4]
        local py, qy = p.shown.points[1][5], q.shown.points[1][5]
        Check(py ~= qy or (p:Width() + q:Width()) / 2 < qx - px, "two scores run into each other")
    end
    state.scores = { 5, 6, 7, 8 }
    board:Update(state, 1, true, nil)
    Check(left.points[2].shown.points[1][5] == left.points[1].shown.points[1][5], "short scores dropped a line anyway")
    state.result = { winner = 2, reason = "out" }
    board:Update(state, 1, false, state.result)
    Check(board.right.dart.label.text == "WINNER" and board.right.dart.text == "Ithras" and not left.arrow.shown,
        "the chalkboard doesn't name the winner")
end)

Test("darts: 301 for four, with someone leaving partway", function()
    local clients = DartsTable({ "Mali Gnosis", "Ithras Grimvalor", "Cara Wynd", "Doran Ashfeld" }, "301")
    clients[1].ns.tables.Start()
    Run(3)
    math.randomseed(4)
    PlayDarts(clients, 14)
    clients[4].ns.tables.Leave()
    Run(4)
    for i = 1, 3 do
        local match = clients[i].ns.match.Current()
        Check(match and not match.result and #match.state.active == 3, clients[i].name .. " didn't carry on with three")
    end
    PlayDarts({ clients[1], clients[2], clients[3] }, 600)
    Run(3)
    local saves = DartsSaves({ clients[1], clients[2], clients[3] })
    Check(clients[1].ns.match.Current().result, "the game never ended")
    Check(saves[1] == saves[2] and saves[2] == saves[3], "the three left disagree\n" .. table.concat(saves, "\n"))
end)

Test("darts: practice against Jester, and a reload mid-turn", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    math.randomseed(8)
    a.ns.tables.CreatePractice("darts", "normal", "501")
    local darts = a.ns.games.darts
    local jester = 0
    for _ = 1, 200 do
        local match = a.ns.match.Current()
        if darts.Turn(match.state) == a.ns.match.MySeat() then
            if #match.state.darts == 1 and jester > 0 then break end
            Check(a.ns.match.Play(darts.Bot(match.state, 1, "hard")), "my throw refused")
        else
            jester = jester + 1
        end
        Run(0.5)
    end
    local match = a.ns.match.Current()
    Check(#match.state.darts == 1 and jester > 0, "never got to a dart mid-turn after Jester threw")
    local before = darts.Save(match.state)
    local a2 = Client("Mali Gnosis")
    a2.env.MaliGuildGamesCharDB = a.env.MaliGuildGamesCharDB
    a2:Login()
    Run(3)
    local back = a2.ns.match.Current()
    Check(back and darts.Save(back.state) == before, "the game didn't come back as it was")
    Check(a2.ns.tables.Mine().mode == "501", "the mode didn't come back")
    for _ = 1, 4000 do
        match = a2.ns.match.Current()
        if match.result then break end
        if darts.Turn(match.state) == a2.ns.match.MySeat() then
            Check(a2.ns.match.Play(darts.Bot(match.state, 1, "hard")), "my throw refused")
        end
        Run(0.5)
    end
    Check(a2.ns.match.Current().result, "practice game never finished")
    Check(a:Count("MOVE") == 0 and a2:Count("MOVE") == 0, "practice throws went out")
end)

Test("darts: the sliders throw where they stop", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    a.ns.SetGameOption("darts", "room", "tavern")
    a.ns.tables.CreatePractice("darts", "easy", "501")
    Run(1)
    local window = a.env.MaliGuildGamesGamedarts
    local board = window.board
    Check(a.ns.match.Current().state.turn == 1 and board.canPlay, "not my turn")
    Run(0.4)
    Check(board.aim and board.aim.phase == "x" and board.lineX.shown and board.markerX.shown and not board.lineY.shown,
        "the across line isn't sweeping")
    Check(board.right.dart.label.text == "DART" and board.right.dart.text == "1 of 3", "no dart count on the chalkboard")
    Check(board.left.arrow.shown and board.left.arrow.points[1][4] == board.left.names[1].shown.points[1][4],
        "the arrow isn't over my name")
    local x1 = board.markerX.points[1][4]
    Run(0.3)
    Check(board.markerX.points[1][4] ~= x1, "the line isn't moving")
    board.target.scripts.OnMouseDown(board.target)
    local stopX = board.aim.x
    Check(board.aim.phase == "y" and board.lineY.shown and board.markerY.shown, "the up-and-down line didn't start")
    Run(0.3)
    local y = board:Sweep("y")
    board.target.scripts.OnMouseDown(board.target)
    local thrownAt = a.env.GetTime()
    local state = a.ns.match.Current().state
    Check(#state.darts == 1 and not board.aim, "no dart thrown")
    local dart = state.darts[1]
    Check(math.abs(dart.x - (stopX - 500) * 12 / 5) <= 63, "the dart strayed from the across stop")
    Check(math.abs(dart.y - (500 - y) * 12 / 5) <= 63 + 12, "the dart strayed from the up-and-down stop")
    local reach = 1200 * 249 / 1300 / 500
    local ringX, ringY = 450 + (stopX - 500) * reach, 292 + (y - 500) * reach
    local halo = board.halo
    Check(halo.shown and halo.texture:find("aim%-ring$") and halo.blend == "ADD", "no ring where the lines crossed")
    Check(math.abs(halo.points[1][4] - ringX) < 1e-6 and math.abs(halo.points[1][5] + ringY) < 1e-6,
        "the ring isn't at the crossing")
    Check(not board.darts[1].shown, "the dart landed before the ring had a moment")
    local glow = halo.vertex
    Check(math.abs(glow[1] - 1) < 1e-6 and math.abs(glow[2] - 0.67) < 1e-6, "the ring isn't the tavern board's glow")
    Check(#board.floats > 0 and board.floats[1].start > a.env.GetTime(), "the call doesn't wait for the dart")
    local px, py = 450 + dart.x * 249 / 1300, 292 - dart.y * 249 / 1300
    Check(math.sqrt((px - ringX) ^ 2 + (py - ringY) ^ 2) <= 85 * 249 / 1300 + 0.5, "the dart landed outside its ring")
    Run(0.3)
    if dart.code ~= "M" then
        Check(board.flying and board.darts[1].shown, "the dart didn't fly in")
    end
    Check(halo.shown, "the ring went before the dart landed")
    while a.env.GetTime() < thrownAt + 0.5 - 1e-9 do Run(0.05) end
    Check(halo.shown and halo.vertex[4] < 1 and not board.aim, "the ring doesn't fade out before the next aim")
    Run(0.25)
    Check(not halo.shown and not board.ring, "the ring stayed")
    Check(not board.flying and board.aim and board.aim.phase == "x", "the next dart isn't ready")
    for _ = 1, 2 do
        board.target.scripts.OnMouseDown(board.target)
        board.target.scripts.OnMouseDown(board.target)
        Run(0.8)
    end
    state = a.ns.match.Current().state
    Check(state.turn == 2 and #state.last.darts >= 1, "three darts didn't end the turn")
    Check(not board.aim and not board.lineX.shown, "the sliders sweep on Jester's turn")
    local arrow = board.left.arrow
    Check(arrow.shown and arrow.points[1][4] == board.left.names[2].shown.points[1][4]
        and board.left.names[1].shown.alpha < 1 and board.left.names[2].shown.alpha == 1, "the chalk doesn't show whose turn")
    local before = #a.ns.match.Current().state.darts
    board.target.scripts.OnMouseDown(board.target)
    board.target.scripts.OnMouseDown(board.target)
    Check(a.ns.match.Current().state.turn == 2 and #a.ns.match.Current().state.darts == before, "threw on Jester's turn")
    for _ = 1, 30 do
        Run(0.1)
        Check(not board.halo.shown, "a ring for Jester's throw")
    end
end)

Test("darts: chalkboard scores, finishes, rooms and boards", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    a.ns.tables.CreatePractice("darts", "easy", "501")
    Run(1)
    local board = a.env.MaliGuildGamesGamedarts.board
    local match = a.ns.match.Current()
    match.state.scores[1], match.state.turnStart = 100, 100
    board:Update(match.state, 1, true, nil)
    Check(board.right.finish.text == "T20  D20", "no finish suggested at 100: " .. tostring(board.right.finish.text))
    Check(board.left.title.text == "501", "the board isn't headed 501")
    local totals = board.left.totals
    Check(totals[1][1].text == "501" and totals[1][2].text == "100" and board.left.strikes[1][1].shown
        and not board.left.strikes[1][2].shown, "the old total isn't crossed out under the new one")
    Check(totals[2][1].text == "501" and not totals[2][2].text, "Jester's column")
    Check(board.left.names[2].text == "Jester" and board.left.names[1].text == "Mali", "names on the chalkboard")
    Check(board.face.texture:find("board%-fel$") and board.cabinet.texture:find("cabinet%-felden$")
        and board.room.wall.texture:find("room%-stone$"), "the fel den isn't the default")
    a.ns.SetGameOption("darts", "room", "gone")
    Run(0.1)
    Check(board.cabinet.texture:find("cabinet%-felden$"), "an unknown saved room didn't fall back to Eldritch")
    a.ns.SetGameOption("darts", "room", "lounge")
    Run(0.1)
    Check(board.face.texture:find("board%-mali$") and board.cabinet.texture:find("cabinet%-lounge$")
        and board.doors[1].texture:find("door%-lounge$"), "the board and cabinet don't follow the room")
    Check(board.doors[2].coords[1] == 1 and board.doors[2].coords[2] == 0, "the right door isn't mirrored")
    a.ns.SetGameOption("darts", "board", "fel")
    Run(0.1)
    Check(board.face.texture:find("board%-fel$") and board.cabinet.texture:find("cabinet%-lounge$"), "a chosen board")

    a.ns.tables.Leave()
    Run(1)
    a.ns.tables.CreatePractice("darts", "easy", "cricket")
    Run(1)
    match = a.ns.match.Current()
    match.state.marks[1][20], match.state.marks[1][19], match.state.marks[1][18] = 1, 2, 3
    match.state.scores[1] = 57
    board:Update(match.state, 1, true, nil)
    local marks = board.left.marks[1]
    local function Row(mark) return math.floor(mark.coords[3] * 4 + 0.5) + 1 end
    Check(marks[1].shown and Row(marks[1]) == 1 and Row(marks[2]) == 2 and Row(marks[3]) == 3 and not marks[4].shown,
        "marks wrong")
    Check(marks[1].texture:find("chalk%-marks$"), "the marks aren't chalk")
    Check(board.left.points[1].text == "57", "points wrong")
    for _, divider in ipairs(board.left.dividers) do Check(not divider.shown, "a line down the Cricket board") end
    Check(board.left.title.text == "CRICKET" and board.left.labels[7].text == "BULL", "the printed board")
    Check(board.right.finish.label.text == "STILL OPEN" and board.right.finish.text == "20 19 17 16 15 B",
        "what's still open: " .. tostring(board.right.finish.text))
end)

Test("darts: the board hangs centered in its cabinet, and the moving parts slide", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    a.ns.tables.CreatePractice("darts", "easy", "501")
    Run(1)
    local board = a.env.MaliGuildGamesGamedarts.board
    Check(board.width == 900 and board.height == 584, "not the cabinet's size")
    Check(not board.plates and board.target.points[1][1] == "ALL" and board.target.points[1][2] == board,
        "clicks don't cover the whole picture")
    local face, cab = board.face.points[1], board.cabinet.points[1]
    Check(face[4] == cab[4] and face[5] == cab[5] and board.face.w == board.face.h, "the board is off center or oval")
    local x, y = board.trackX.points[1], board.trackY.points[1]
    Check(-x[5] > -face[5] + board.face.h / 2 and -x[5] < -cab[5] + board.cabinet.h / 2 - 14,
        "the across track isn't between the board and the cabinet's edge")
    Check(y[4] > face[4] + board.face.w / 2 and y[4] < cab[4] + board.cabinet.w / 2 - 14,
        "the up-and-down track isn't between the board and the cabinet's edge")
    for _, part in ipairs({ board.lineX, board.lineY, board.markerX, board.markerY, board.darts[1].body,
        board.darts[1].flight, board.darts[1].mark }) do
        Check(part.snap == false, "a moving part still snaps to whole pixels")
    end
end)

Test("darts: chalk names, with plain text for a letter the chalk lacks", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    a.ns.tables.CreatePractice("darts", "easy", "501")
    Run(1)
    local board = a.env.MaliGuildGamesGamedarts.board
    local name = board.left.names[1]
    Check(name.shown == name.glide and name.glide.letters[1].texture:find("chalk%-14$"), "names aren't in chalk")
    local total = board.left.totals[1][1]
    Check(total.shown == total.glide and total.glide.letters[1].texture:find("chalk%-18$"), "the total isn't big chalk")
    local glide = a.ns.cards.Glide(board, a.ns.chalkGlyphs)
    Check(glide:SetText("Ellie", 14), "a plain name")
    local l1, l2 = glide.letters[2].coords, glide.letters[3].coords
    Check(l1[1] ~= l2[1] or l1[3] ~= l2[3], "the second l is the same picture as the first")
    Check(not glide:SetText("Ŝam", 14) and not glide:SetText("Mali", 18), "letters the chalk sheets lack")
    name:Set("Ŝam", 14, 100, 100)
    Check(name.shown == name.plain and name.plain.text == "Ŝam", "no fallback for a letter the chalk lacks")
end)

Test("darts: voices for the bull, a 180, a bust and the win, over the shared voice message", function()
    local a, b = Client("Mali Gnosis"), Client("Ithras Grimvalor")
    a.race, a.sex = 7, 3
    b.race, b.sex = 8, 2
    a:Login()
    b:Login()
    Run(10)
    a.ns.tables.Create("darts", true, true, "501")
    Run(3)
    b.ns.tables.Sit(a.ns.tables.Mine().id, 0)
    Run(3)
    a.ns.tables.Start()
    Run(4)
    local t = a.ns.tables.Mine()
    local race, sex = a.ns.voices.Of(t, 2)
    Check(race == 8 and sex == 0, "Ithras's voice didn't reach Mali: " .. tostring(race))
    local tb = b.ns.tables.Where(b.ns.player)
    race, sex = b.ns.voices.Of(tb, 1)
    Check(race == 7 and sex == 1, "Mali's voice didn't reach Ithras")
    local sent = 0
    for _, message in ipairs(a.sent) do
        if message.text:match("^%d+:VOICE") then
            sent = sent + 1
            Check(message.chatType == "WHISPER", "a voice went out on " .. message.chatType)
        end
    end
    Check(sent >= 1, "no voice message")
    local board = a.env.MaliGuildGamesGamedarts.board
    local state = a.ns.match.Current().state
    local kits = {}
    for emote, races in pairs(a.ns.voiceKits) do kits[races[7][2]] = emote end
    local function Heard()
        local list = {}
        for _, v in ipairs(a.voiceLog or {}) do list[#list + 1] = kits[v.id] or "?" end
        return table.concat(list, ",")
    end
    a.voiceLog = {}
    state.darts = { { code = "DB", x = 0, y = 0, points = 50 } }
    state.rng = state.rng + 1
    board:Update(state, 1, true, nil)
    Check(Heard() == "cheer", "no cheer for the bull: " .. Heard())
    Run(4)
    a.voiceLog = {}
    local thrown = { { code = "T20", x = 0, y = 605 }, { code = "T20", x = 0, y = 605 }, { code = "T20", x = 0, y = 605 } }
    state.darts, state.last, state.lastTurn[1] = {}, { seat = 1, darts = thrown }, 180
    state.rng = state.rng + 1
    board:Update(state, 1, false, nil)
    Check(Heard() == "cheer", "no cheer for 180: " .. Heard())
    Run(4)
    a.voiceLog = {}
    state.last, state.lastTurn[1] = { seat = 1, bust = true, darts = { { code = "T20", x = 0, y = 605, bust = true } } }, "x"
    state.rng = state.rng + 1
    board:Update(state, 1, false, nil)
    Check(Heard() == "sigh", "no sigh for the bust: " .. Heard())
    Run(4)
    a.voiceLog = {}
    state.last = { seat = 1, darts = { { code = "D20", x = 0, y = 0 } } }
    state.result = { winner = 1, reason = "out" }
    state.rng = state.rng + 1
    board:Update(state, 1, false, state.result)
    Run(2)
    Check(Heard():find("thank"), "no thanks from the winner: " .. Heard())
    a.voiceLog = {}
    board:Update(state, 1, false, state.result)
    Run(2)
    Check(Heard() == "", "the win spoke twice")
    a.ns.SetGameOption("darts", "voices", false)
    state.result = nil
    state.darts = { { code = "DB", x = 0, y = 0, points = 50 } }
    state.rng = state.rng + 1
    board:Update(state, 1, true, nil)
    Check(Heard() == "", "voices with the option off")
end)

-- One player's guild messages never arrive; whispers still work both ways.

local function Muffle(client)
    world.drop = function(_, to, chatType, from)
        return chatType == "GUILD" and from == client and to ~= client
    end
end

local function PlayMate(a, b, limit)
    for _ = 1, limit do
        local match = a.ns.match.Current()
        if not match or match.result then break end
        local turn = a.ns.games.chess.Turn(match.state)
        local mover = a.ns.match.MySeat() == turn and a or b
        mover.ns.match.Play(MATE[#mover.ns.match.Current().state.moves + 1])
        Run(1)
    end
end

Test("guild messages that never arrive: found, and whispered instead", function()
    local mali = Client("Mali Gnosis")
    mali:Login()
    Run(10)
    local story = Client("Storyhunter Xp")
    Muffle(story)
    story:Login()
    Run(40)
    Check(story.ns.net.WhisperOnly("Mali Gnosis"), "Story didn't notice its guild messages go nowhere")
    Check(not mali.ns.net.WhisperOnly("Storyhunter Xp"), "Mali's guild messages work, but were marked broken")
    Check(mali.ns.peers["Storyhunter Xp"] and story.ns.peers["Mali Gnosis"], "they didn't find each other")
    story.ns.chat.Send("lobby", "can you hear me?")
    mali.ns.chat.Send("lobby", "loud and clear")
    Run(2)
    Check(Lines(mali, "lobby"):find("can you hear me"), "Story's lobby chat lost")
    Check(Lines(story, "lobby"):find("loud and clear"), "Mali's lobby chat lost")
    Check(select(2, Lines(mali, "lobby"):gsub("can you hear me", "")) == 1, "Story's line shown twice")

    mali.ns.tables.Create("chess", true, true)
    Run(3)
    local id = mali.ns.tables.Mine().id
    Check(story.ns.tables.Get(id), "Story can't see Mali's table")
    story.ns.tables.Sit(id, 0)
    Run(3)
    mali.ns.tables.Start()
    Run(3)
    story.ns.chat.Send("table", "good luck")
    Run(2)
    Check(Lines(mali, "table"):find("good luck"), "Story's table chat lost")
    PlayMate(mali, story, 60)
    Run(3)
    Check(mali.ns.match.Current().result, "the game never finished")
    Check(Board(mali) == Board(story), "boards differ")
    Check(not story:Said("trouble getting through") and not mali:Said("trouble getting through"), "moves timed out")
end)

Test("guild messages that never arrive: found when the muffled player logged in first", function()
    local story = Client("Storyhunter Xp")
    Muffle(story)
    story:Login()
    Run(10)
    local mali = Client("Mali Gnosis")
    mali:Login()
    Run(25)
    Check(story.ns.net.WhisperOnly("Mali Gnosis") and mali.ns.peers["Storyhunter Xp"], "not sorted out")
    story.ns.chat.Send("lobby", "over here")
    Run(2)
    Check(Lines(mali, "lobby"):find("over here"), "Story's lobby chat lost")
end)

Test("a refresh hello finds someone whose login hello was lost, and a recovered channel is noticed", function()
    local mali = Client("Mali Gnosis")
    mali:Login()
    Run(10)
    local story = Client("Storyhunter Xp")
    world.drop = function(_, to, _, from)
        return from == story and to ~= story
    end
    story:Login()
    Run(30)
    world.drop = nil
    Run(400)
    Check(mali.ns.peers["Storyhunter Xp"] and story.ns.peers["Mali Gnosis"], "never found each other")
    Check(not story.ns.net.WhisperOnly("Mali Gnosis"), "a working channel still marked broken")
    Muffle(story)
    Run(30)
    Check(not story.ns.net.WhisperOnly("Mali Gnosis"), "re-checked a channel that was already confirmed")
end)

Test("the report and player list explain a guildmate who's whispered", function()
    local mali = Client("Mali Gnosis")
    mali:Login()
    Run(10)
    local story = Client("Storyhunter Xp")
    Muffle(story)
    story:Login()
    Run(40)
    story:Slash("debug report")
    Check(story:Said("Report for Storyhunter Xp: version"), "no report header")
    Check(story:Said("Mali Gnosis 0.1%-test8: guild channel fails, whispering"), "report doesn't explain Mali's route")
    mali:Slash("debug report")
    Check(mali:Said("Storyhunter Xp 0.1%-test8: guild channel works; heard on guild never, by whisper"), "Mali's view: " .. table.concat(mali.out, " | "):sub(-600))
    story:Slash("")
    Run(1)
    Check(story:Text("^Guild Lobby: Hearth & Halberd$"), "lobby chat isn't named for the guild")
    local row = Find(story, function(f) return f.player == "Mali Gnosis" and f.avatar end)
    row.scripts.OnEnter(row)
    local tip = table.concat(story.base.GameTooltip.tipLines or {}, " | ")
    Check(tip:find("whispered instead"), "tooltip doesn't explain: " .. tip)
    story.ns.peers["Mali Gnosis"].version = "9.9"
    story:Slash("")
    story:Slash("")
    Run(1)
    Check(story:Text("|cffff9f40Newer|r"), "no Newer tag")
end)

Test("a lobby line that arrives twice shows once", function()
    local a, b = Pair()
    a.ns.net.paths["ithras grimvalor"].guild = false
    a.ns.chat.Send("lobby", "just once")
    Run(2)
    Check(select(2, Lines(b, "lobby"):gsub("just once", "")) == 1, "shown twice")
end)

Test("friends without a guild: they find each other, learn their full names, see the open table, sit and play", function()
    local a = Client("Mali Gnosis", { guild = false, friends = { "Bo Stonefist" } })
    local b = Client("Bo Stonefist", { guild = false, friends = { "Mali Gnosis" } })
    a:Login()
    b:Login()
    Run(12)
    Check(a.ns.player == "Mali Gnosis" and b.ns.player == "Bo Stonefist", "full names not learned: "
        .. tostring(a.ns.player) .. ", " .. tostring(b.ns.player))
    Check(a.ns.peers["Bo Stonefist"] and b.ns.peers["Mali Gnosis"], "friends didn't find each other")
    Check(a.ns.tables.Create("chess", true, true), "a player without a guild couldn't host")
    Run(3)
    local id = a.ns.tables.Mine().id
    Check(b.ns.tables.Get(id), "the friend didn't see the open table")
    Check(a:Count("TABLE") > 0 and #a.sent > 0, "nothing was sent")
    for _, message in ipairs(a.sent) do
        Check(message.chatType ~= "GUILD", "a player without a guild used the guild channel")
    end
    Check(b.ns.tables.Sit(id, 0), "the friend couldn't sit")
    Run(3)
    Check(Seats(a, id) == "Mali Gnosis,Bo Stonefist", "not seated: " .. Seats(a, id))
    Check(a.ns.tables.Start(), "the game didn't start")
    Run(2)
    Moves(a, b, Line(OPENING, 1, 4))
    Check(Board(a) == Board(b) and Board(a) ~= nil, "the boards disagree")
    a.ns.tables.Create("chess", false, true)
end)

Test("friends are the WoW friends list: online ones found, ones seen with the addon remembered while away", function()
    local a = Client("Mali Gnosis", { guild = false, friends = { "Cy Lightfoot", "Dain Ironvow", "Sela Moss" } })
    local c = Client("Cy Lightfoot", { guild = false, friends = { "Mali Gnosis" } })
    a:Login()
    c:Login()
    Run(10)
    Check(a.ns.friends.IsOnline("Cy Lightfoot") and a.ns.peers["Cy Lightfoot"], "Cy isn't online with the addon")
    Check(not a.ns.friends.Add and not a.ns.friends.Remove, "the addon still keeps its own friends list")
    Check(#a.ns.friends.Offline() == 0, "friends never seen with the addon listed as offline: "
        .. table.concat(a.ns.friends.Offline(), ","))
    c.online = false
    Fire(a, "FRIENDLIST_UPDATE")
    Run(2)
    Check(not a.ns.friends.IsOnline("Cy Lightfoot"), "Cy still online")
    Check(table.concat(a.ns.friends.Offline(), ",") == "Cy Lightfoot", "Cy isn't remembered while away")
    local a2 = Client("Mali Gnosis", { guild = false, friends = { "Cy Lightfoot", "Dain Ironvow", "Sela Moss" } })
    a2.env.MaliGuildGamesDB = a.env.MaliGuildGamesDB
    a2:Login()
    Run(10)
    Check(table.concat(a2.ns.friends.Offline(), ",") == "Cy Lightfoot", "Cy forgotten after a reload")
    Check(#a.systemShown == 0, "the game's offline line reached chat: " .. table.concat(a.systemShown, " | "))
end)

Test("friends: a friends list with only first names still knows them by their full names", function()
    local a = Client("Mali Gnosis", { guild = false, friends = { "Bo" } })
    local b = Client("Bo Stonefist", { guild = false, friends = { "Mali Gnosis" } })
    a:Login()
    b:Login()
    Run(12)
    Check(a.ns.friends.Is("Bo Stonefist") and a.ns.friends.IsOnline("Bo Stonefist"), "Bo isn't a friend by his full name")
    Check(table.concat(a.ns.friends.Online(), ",") == "Bo Stonefist", "the friend didn't take his full name: "
        .. table.concat(a.ns.friends.Online(), ","))
    Check(b.ns.tables.Create("chess", true, true), "no table")
    Run(3)
    Check(a.ns.tables.Get(b.ns.tables.Mine().id), "the friend's open table didn't reach a first-name friends list")
    local c = Client("Cy Lightfoot", { guild = false, friends = { "Bo Stonefist" } })
    c:Login()
    Run(10)
    Check(not c.ns.friends.Is("Bo"), "a first name alone matches a full-name friend")
end)

Test("a friend's friend: invited by a seated player, sits at a host who doesn't know them, and chats", function()
    local mali = Client("Mali Gnosis", { friends = { "Bo Stonefist" } })
    local bo = Client("Bo Stonefist", { guild = false, friends = { "Mali Gnosis", "Cy Lightfoot" } })
    local cy = Client("Cy Lightfoot", { guild = false, friends = { "Bo Stonefist" } })
    mali:Login()
    bo:Login()
    cy:Login()
    Run(12)
    Check(mali.ns.tables.Create("holdem", false, true, "cash", { chips = "1000", blinds = "10" }), "no table")
    Run(3)
    local id = mali.ns.tables.Mine().id
    Check(not cy.ns.tables.Get(id), "a stranger saw a private table")
    Check(mali.ns.tables.Invite("Bo Stonefist"), "the host couldn't invite a friend")
    Run(2)
    bo.ns.tables.AcceptInvite()
    Run(3)
    Check(Seats(mali, id):find("Bo Stonefist"), "Bo didn't sit: " .. Seats(mali, id))
    Check(not cy.ns.tables.Invite("Mali Gnosis"), "someone not at the table invited")
    Check(bo.ns.tables.Invite("Cy Lightfoot"), "a seated guest couldn't invite")
    Run(3)
    Check(cy.ns.tables.Incoming() and cy.ns.tables.Incoming().host == "Mali Gnosis", "Cy's invite doesn't name the host")
    Check(cy.ns.tables.Get(id), "Cy never got the table")
    cy.ns.tables.AcceptInvite()
    Run(3)
    Check(Seats(mali, id):find("Cy Lightfoot"), "Cy didn't sit: " .. Seats(mali, id))
    Check(Seats(cy, id) == Seats(mali, id), "Cy sees different seats")
    cy.ns.chat.Send("table", "thanks for having me")
    mali.ns.chat.Send("table", "welcome")
    Run(2)
    Check(Lines(mali, "table"):find("thanks for having me") and Lines(bo, "table"):find("thanks for having me"),
        "Cy's table chat didn't reach everyone")
    Check(Lines(cy, "table"):find("welcome"), "the host's table chat didn't reach Cy")
    mali.ns.chat.Send("lobby", "guild only")
    bo.ns.comm.Send("CHAT", "WHISPER", "Mali Gnosis", { "x9", "sneaky" })
    Run(2)
    Check(not Lines(bo, "lobby"):find("guild only"), "a friend got the guild lobby chat")
    Check(not Lines(mali, "lobby"):find("sneaky"), "a friend's line got into the guild lobby")
end)

Test("a table that mixes guilds: a watcher in the host's guild sees every move a friend makes", function()
    local mali = Client("Mali Gnosis", { friends = { "Bo Stonefist" } })
    local bo = Client("Bo Stonefist", { guildName = "Other Guild", friends = { "Mali Gnosis" } })
    local ithras = Client("Ithras Grimvalor")
    mali:Login()
    bo:Login()
    ithras:Login()
    Run(12)
    mali.ns.tables.Create("chess", true, true)
    Run(3)
    local id = mali.ns.tables.Mine().id
    bo.ns.tables.Sit(id, 0)
    ithras.ns.tables.Watch(id)
    Run(3)
    Check(bo.ns.tables.Get(id).watchers["ithras grimvalor"], "Bo doesn't know who's watching")
    mali.ns.tables.Start()
    Run(2)
    Moves(mali, bo, Line(OPENING, 1, 4))
    Check(Board(ithras) == Board(mali) and Board(bo) == Board(mali), "the watcher missed a move")
    local whispered = false
    for _, message in ipairs(bo.sent) do
        if message.chatType == "WHISPER" and message.target == "Ithras Grimvalor" and message.text:find(":MOVE:") then
            whispered = true
        end
    end
    Check(whispered, "Bo's moves didn't go to the watcher by whisper")
end)

Test("strangers: their invites can be turned off, and their table messages are ignored", function()
    local mali = Client("Mali Gnosis", { guild = false })
    local zed = Client("Zed Unknown", { guild = false })
    mali:Login()
    zed:Login()
    Run(10)
    zed.ns.tables.Create("chess", true, true)
    Run(2)
    local zid = zed.ns.tables.Mine().id
    zed.ns.comm.Send("TABLE", "WHISPER", "Mali Gnosis", { zid, "chess", "ow", "open", 0, "Zed Unknown,", 0, 1, "", "" })
    Run(1)
    Check(not mali.ns.tables.Get(zid), "a stranger's table showed up uninvited")
    mali.ns.SetStrangerInvites(false)
    zed.ns.tables.Invite("Mali Gnosis")
    Run(2)
    Check(not mali.ns.tables.Incoming(), "a stranger's invite got through with them turned off")
    mali.ns.SetStrangerInvites(true)
    zed.ns.tables.Invite("Mali Gnosis")
    Run(2)
    Check(mali.ns.tables.Incoming() and mali.ns.tables.Get(zid), "a stranger's invite didn't arrive")
    mali.ns.tables.AcceptInvite()
    Run(3)
    Check(Seats(zed, zid) == "Zed Unknown,Mali Gnosis", "couldn't sit after a stranger's invite: " .. Seats(zed, zid))
    Check(Seats(mali, zid) == Seats(zed, zid), "the two see different seats: " .. Seats(mali, zid))
    Check(zed.ns.tables.Start(), "the game didn't start")
    Run(2)
    Moves(zed, mali, Line(OPENING, 1, 4))
    Check(Board(zed) == Board(mali) and Board(zed) ~= nil, "the boards disagree")
end)

Test("a friend who logs off leaves your table", function()
    local mali = Client("Mali Gnosis", { guild = false, friends = { "Bo Stonefist" } })
    local bo = Client("Bo Stonefist", { guild = false, friends = { "Mali Gnosis" } })
    mali:Login()
    bo:Login()
    Run(12)
    mali.ns.tables.Create("chess", true, true)
    Run(3)
    local id = mali.ns.tables.Mine().id
    bo.ns.tables.Sit(id, 0)
    Run(3)
    Check(Seats(mali, id) == "Mali Gnosis,Bo Stonefist", "Bo didn't sit")
    bo.online = false
    Fire(mali, "FRIENDLIST_UPDATE")
    Run(1)
    Check(Seats(mali, id) == "Mali Gnosis,Bo Stonefist", "Bo lost the seat with no grace")
    Run(35)
    Check(Seats(mali, id) == "Mali Gnosis,-", "Bo's seat stayed taken: " .. Seats(mali, id))
end)

Test("an error handling one message is logged and reported once, and the next still gets through", function()
    local a, b = Pair()
    local caught = {}
    a.env.geterrorhandler = function() return function(err) caught[#caught + 1] = err end end
    a.ns.comm.On("BOOM", function() error("kaboom") end)
    Fire(a, "CHAT_MSG_ADDON", "MaliGG", "3:BOOM", "WHISPER", "Ithras Grimvalor")
    Fire(a, "CHAT_MSG_ADDON", "MaliGG", "3:BOOM", "WHISPER", "Ithras Grimvalor")
    b.ns.chat.Send("lobby", "still here")
    Run(2)
    Check(#caught == 2 and #a.ns.comm.errors == 2 and a.ns.comm.errors[1]:find("kaboom"), "error not recorded")
    local notices = 0
    for _, line in ipairs(a.out) do
        if line:find("Something went wrong handling a message") then notices = notices + 1 end
    end
    Check(notices == 1, "reported " .. notices .. " times")
    Check(Lines(a, "lobby"):find("still here"), "the next message was lost")
end)

Test("a queued move doesn't start its retry clock until it goes out", function()
    local a, b = Game()
    world.drop = function(text, to) return to == b and text:find(":MOVE:") end
    for i = 1, 14 do a.ns.comm.Send("BURST", "GUILD", nil, { i, 14 }) end
    a.ns.match.Play("e2e4")
    Run(7)
    local pending = a.ns.match.Current().pending
    Check(pending and pending[1] and pending[1].tries == 0, "resent a move that was still waiting to go out")
    world.drop = nil
end)

Test("starting with empty seats whispers only the players", function()
    local clients = DartsTable({ "Mali Gnosis", "Ithras Grimvalor" }, "501")
    local host = clients[1]
    host.ns.tables.Start()
    Run(2)
    local starts = 0
    for _, message in ipairs(host.sent) do
        if message.text:find(":START:") then
            starts = starts + 1
            Check(message.target == "Ithras Grimvalor", "START sent to " .. tostring(message.target))
        end
    end
    Check(starts == 1 and #host.badWhispers == 0, "START went to empty seats")
end)

local function Icon(client)
    local button = MinimapButton(client)
    return button and button.icon.texture or ""
end

local function Notices(client)
    local lines = {}
    for _, line in ipairs(client.out) do
        if line:find("Tavern >", 1, true) or line:find("Tavern Lobby >", 1, true) then lines[#lines + 1] = line end
    end
    return lines
end

Test("lobby notices: chat in the main window, a gold minimap button, and a sound you opt into", function()
    local a, b = Pair()
    a.ns.chat.Send("lobby", "anyone up for darts?")
    Run(2)
    local line = Notices(b)[1]
    Check(line and line:find("Tavern Lobby >|r ", 1, true) and line:find("Mali Gnosis|r: anyone up for darts%?"),
        "no chat line: " .. tostring(line))
    Check(#Notices(a) == 0, "your own lines shouldn't come back as notices")
    Check(Icon(b):find("minimap%-alert$"), "minimap didn't turn gold: " .. Icon(b))
    Check(not Icon(a):find("alert"), "the sender's button turned gold")
    for _, id in ipairs(b.played or {}) do
        Check(id ~= 3081, "the sound is off by default")
    end
    b.ns.ToggleLobby()
    Check(not Icon(b):find("alert"), "opening the lobby didn't clear the gold")
    a.ns.chat.Send("lobby", "still there?")
    Run(2)
    Check(#Notices(b) == 1 and not Icon(b):find("alert"), "notices while the lobby is open")
    b.ns.ToggleLobby()

    b.ns.notices.Set("sound", true)
    local function Chimes()
        local count = 0
        for _, id in ipairs(b.played or {}) do
            if id == 3081 then count = count + 1 end
        end
        return count
    end
    a.ns.chat.Send("lobby", "one")
    Run(2)
    a.ns.chat.Send("lobby", "two")
    Run(2)
    Check(Chimes() == 1, "the sound should play once per 30 seconds, played " .. Chimes())
    Run(30)
    a.ns.chat.Send("lobby", "three")
    Run(2)
    Check(Chimes() == 2, "the sound didn't come back after the gap")

    b.ns.notices.Set("chat", false)
    b.ns.notices.Set("glow", false)
    local count = #Notices(b)
    a.ns.chat.Send("lobby", "quiet now")
    Run(2)
    Check(#Notices(b) == count, "chat lines still shown with the switch off")
    Check(not Icon(b):find("alert"), "the button turned gold with the switch off")
    Check(b.ns.charDB.notices.chat == false and b.ns.charDB.notices.glow == false, "switches not saved per character")

    b.ns.ToggleLobby()
    b.ns.lobbyWindow.gear:Click()
    Check(b:Text("^While the lobby is closed$") and b:Text("^Gold minimap button for new chat$")
        and b:Text("^Notice sound$"), "the switches aren't in the lobby options")
end)

Test("lobby notices: an ignored player's chat stays quiet", function()
    local a, b = Pair()
    b.ignored = { ["Mali Gnosis"] = true }
    a.ns.chat.Send("lobby", "hello?")
    Run(2)
    Check(#Notices(b) == 0 and not Icon(b):find("alert"), "an ignored player made a notice")
end)

Test("table notices: a new open table is announced once, and not the ones already there at login", function()
    local a, b = Pair()
    a.ns.tables.Create("chess", true, true)
    Run(10)
    Check(#Notices(b) == 0, "a table that was there at login got announced")
    a.ns.tables.Leave()
    Run(35)
    a.ns.tables.Create("darts", true, true, "cricket")
    Run(5)
    local lines = Notices(b)
    Check(#lines == 1 and lines[1]:find("Tavern >|r Mali opened a Darts table (Cricket).", 1, true),
        "announcement: " .. tostring(lines[1]))
    Check(#Notices(a) == 0, "the host was told about their own table")
    Run(200)
    Check(#Notices(b) == 1, "announced again on a refresh")
    world.drop = function(text, to) return to == b and text:find(":TABLE:") end
    Run(120)
    Check(b.ns.tables.Get(a.ns.tables.Mine().id) == nil, "the table should have expired for Ithras")
    world.drop = nil
    Run(400)
    Check(b.ns.tables.Get(a.ns.tables.Mine().id) and #Notices(b) == 1, "a table that came back got announced again")
    Check(not Icon(b):find("alert"), "a new table shouldn't turn the button gold")

    a.ns.tables.Leave()
    Run(3)
    a.ns.tables.Create("chess", false, true)
    Run(5)
    Check(#Notices(b) == 1, "an invite-only table got announced")
    a.ns.tables.Leave()
    Run(3)
    b.ns.notices.Set("tables", false)
    a.ns.tables.Create("chess", true, true)
    Run(5)
    Check(#Notices(b) == 1, "announced with the switch off")
    a.ns.tables.Leave()
    Run(3)
    b.ns.notices.Set("tables", true)
    b.ns.ToggleLobby()
    a.ns.tables.Create("darts", true, true)
    Run(5)
    Check(#Notices(b) == 1, "announced while the lobby was open")
end)

local function ChatTall(client)
    local window = client.ns.lobbyWindow
    return window:GetHeight() + window.chatPanel.points[1][3] - 14
end

Test("lobby chat: keeps the height you give it through window resizes, drags freely within its limits, and survives a reload", function()
    local a = Pair()
    a.ns.ToggleLobby()
    local window = a.ns.lobbyWindow
    local grip = window.chatGrip
    Check(ChatTall(a) == 150, "the chat should start 150 tall, got " .. ChatTall(a))
    grip.mouseOver = true
    RunScript(grip, "OnEnter")
    local accent = a.ns.style.Color("accent")
    Check(window.chatRule.color[1] == accent[1] and window.chatRule.color[3] == accent[3], "the line didn't light up")
    local function DragTo(tall)
        a.cursorY = window:GetBottom() + 14 + tall
        grip.scripts.OnUpdate(grip, 0.02)
    end
    RunScript(grip, "OnMouseDown")
    DragTo(203)
    Check(ChatTall(a) == 203, "the chat didn't follow the cursor freely, got " .. ChatTall(a))
    DragTo(40)
    Check(ChatTall(a) == 120, "chat squeezed below its minimum: " .. ChatTall(a))
    DragTo(2000)
    local most = 660 - 102 - 14 - 8 - 32 - 190
    Check(ChatTall(a) == most and window.room.rows == 1, "the chat should stop where one row of tables still fits, got "
        .. ChatTall(a))
    DragTo(203)
    RunScript(grip, "OnMouseUp")
    Check(grip.scripts.OnUpdate == nil, "still dragging after letting go")
    Check(a.ns.charDB.lobbyChat == 203, "chat height not saved: " .. tostring(a.ns.charDB.lobbyChat))
    window:SetSize(900, 1060)
    a.ns.charDB.sizes = { lobby = { 900, 1060 } }
    Run(0.5)
    Check(ChatTall(a) == 203 and window.room.rows == 3, "a taller window should give the tables the room and leave the chat be, "
        .. "got chat " .. ChatTall(a) .. ", rows " .. window.room.rows)
    window:SetSize(900, 760)
    Run(0.5)
    Check(ChatTall(a) == 203, "a shorter window moved the chat: " .. ChatTall(a))

    local a2 = Client("Mali Gnosis")
    a2.env.MaliGuildGamesCharDB = a.env.MaliGuildGamesCharDB
    a2.env.MaliGuildGamesDB = a.env.MaliGuildGamesDB
    a2:Login()
    Run(5)
    a2.ns.ToggleLobby()
    Check(ChatTall(a2) == 203, "the chat height was lost on reload, got " .. ChatTall(a2))
    RunScript(a2.ns.lobbyWindow.chatGrip, "OnDoubleClick")
    Check(a2.ns.charDB.lobbyChat == nil and ChatTall(a2) == 150, "double-click didn't reset")
    a2:Button("List"):Click()
    Check(ChatTall(a2) == 150, "the list view moved the chat")
end)

local function Cell(client, id)
    return Find(client, function(f) return f.minis and f.table and f.table.id == id and client:Visible(f) end)
end

Test("lobby room: each table drawn as its game, seats sit you down, your own table glows", function()
    local a, b = Pair()
    local c = Client("Cara Wynd")
    local d = Client("Dain Ironvow")
    local e = Client("Esk Holloway")
    for _, client in ipairs({ c, d, e }) do client:Login() end
    Run(8)
    a.ns.tables.Create("chess", true, true)
    c.ns.tables.Create("billiards", true, true, "nine")
    d.ns.tables.Create("darts", true, true)
    e.ns.tables.Create("spades", true, true)
    Run(3)
    a:Slash("")
    b:Slash("")
    b.ns.lobbyWindow:SetSize(900, 900)
    Run(1)
    local chess = Cell(b, a.ns.tables.Mine().id)
    local pool = Cell(b, c.ns.tables.Mine().id)
    local darts = Cell(b, d.ns.tables.Mine().id)
    local spades = Cell(b, e.ns.tables.Mine().id)
    Check(chess and pool and darts and spades, "a table isn't in the room")
    Check(chess.mini == chess.minis.chess and #chess.mini.squares == 64, "chess isn't drawn as a board")
    local balls = 0
    for _, ball in pairs(pool.mini.balls) do if ball.shown then balls = balls + 1 end end
    Check(balls == 10, "a 9-ball rack and the cue ball should show 10 balls, got " .. balls)
    Check(spades.mini.icon.texture:find("game%-spades$") and spades.mini.name.text == "SPADES", "no game on the felt")
    Check(darts.seats[2].prints.shown and not darts.seats[2].avatar.shown, "an open darts spot has no footprints")
    Check(not darts.join, "there's still a Join game button under the darts board")
    Check(chess.caption.name.text == "Mali's table" and chess.caption.detail.text == "Chess, open",
        "caption: " .. tostring(chess.caption.name.text) .. " / " .. tostring(chess.caption.detail.text))
    Check(pool.caption.detail.text == "Billiards, 9-Ball, open", "pool caption: " .. tostring(pool.caption.detail.text))
    Check(chess.caption.name.wordWrap == false and chess.caption.detail.wordWrap == false,
        "a long table name could wrap onto the line below it")
    Check(not chess.glow.shown, "someone else's table glows")
    Check(b:Visible(chess.seats[2].plus) and not chess.seats[1].plus.shown, "open seat not marked")
    chess.seats[2].scripts.OnClick(chess.seats[2])
    Run(3)
    Check(Seats(a, a.ns.tables.Mine().id) == "Mali Gnosis,Ithras Grimvalor", "clicking the open seat didn't sit")
    b.ns.tables.Leave()
    Run(2)
    darts = Cell(b, d.ns.tables.Mine().id)
    local spot = darts.seats[darts.free]
    Check(spot.prints.shown and darts.canSit, "the free spot can't be clicked after leaving the other table")
    spot.scripts.OnClick(spot)
    Run(3)
    Check(Seats(d, d.ns.tables.Mine().id) == "Dain Ironvow,Ithras Grimvalor,-,-", "clicking the footprints didn't step up to the board")
    local mine = Cell(a, a.ns.tables.Mine().id)
    Check(mine.glow.shown and mine.caption.name.text:find("Your table"), "your own table isn't marked")
    local list = {}
    for _, f in ipairs(a.frames) do if f.minis and f.table and a:Visible(f) then list[#list + 1] = f end end
    Check(list[1] == mine, "your own table isn't first")
    a.ns.tableWindow:Hide()
    mine.hit.scripts.OnClick(mine.hit)
    Check(a:Visible(a.ns.tableWindow), "clicking your table didn't open it")
    a.ns.tableWindow:Hide()
    local watcher = Client("Fen Ashdown")
    watcher:Login()
    Run(6)
    watcher:Slash("")
    Run(1)
    local cell = Cell(watcher, e.ns.tables.Mine().id)
    cell.hit.scripts.OnClick(cell.hit)
    Run(3)
    local t, role = watcher.ns.tables.Where(watcher.ns.player)
    Check(t and role == "watch", "clicking a table didn't watch it")
end)

Test("lobby room: options set the room and pick up each game's own style", function()
    local a = Pair()
    a.ns.tables.Create("billiards", true, true)
    Run(3)
    a:Slash("")
    Run(1)
    local cell = Cell(a, a.ns.tables.Mine().id)
    Check(cell.mini.felt.deck == "classic", "billiards table not in the Card Room style: " .. tostring(cell.mini.felt.deck))
    a.ns.SetGameOption("billiards", "deck", "frost")
    Run(1)
    Check(cell.mini.felt.deck == "frost", "the lobby didn't follow the billiards table style")
    Check(a.ns.lobbyWindow.floor.key == "lounge", "lobby room should start as the lounge")
    local b = Client("Bo Stonefist")
    b:Login()
    Run(5)
    b.ns.db.lobbyRoom = "lounge"
    b:Slash("")
    Check(b.ns.lobbyWindow.floor.key == "lounge", "the lobby room setting wasn't used")
end)

Test("lobby without a guild: no guild chat, friends listed online and off, in class colour, no friend dot", function()
    local a = Client("Mali Gnosis", { guild = false, friends = { "Bo Stonefist", "Dain Ironvow" } })
    local b = Client("Bo Stonefist", { guild = false, friends = { "Mali Gnosis" } })
    local d = Client("Dain Ironvow", { guild = false, friends = { "Mali Gnosis" } })
    a:Login()
    b:Login()
    d:Login()
    Run(12)
    d.online = false
    Fire(a, "FRIENDLIST_UPDATE")
    Run(2)
    a:Slash("")
    Run(1)
    Check(not a:Visible(a.ns.lobbyWindow.chatPanel), "guild chat shows without a guild")
    Check(a:Text("^FRIENDS$") and a:Text("^Bo Stonefist$"), "online friend not listed")
    Check(a:Text("^OFFLINE FRIENDS$") and a:Text("^Dain Ironvow$"), "offline friend not listed")
    Check(not a:Text("^GUILD$"), "a guild heading without a guild")
    local bo = Find(a, function(f) return f.player == "Bo Stonefist" and f.avatar and a:Visible(f) end)
    Check(bo and not bo.dot, "friends shouldn't have a dot")
    local mage = a.base.RAID_CLASS_COLORS.MAGE
    Check(a.ns.peers["Bo Stonefist"].class == "MAGE", "Bo's class didn't come with his hello")
    Check(bo.avatar.letter.vertex[1] == mage.r and bo.avatar.letter.vertex[3] == mage.b,
        "a friend outside the guild isn't in class colour")
    Check(not a:Button("Add friend or invite by name"), "the Add friend button is still in the lobby")
end)

local function Conjured(client)
    local list = {}
    for _, t in pairs(client.ns.tables.All()) do
        if t.conjured then list[#list + 1] = t end
    end
    return list
end

local function SentSince(client, from)
    local list = {}
    for i = from + 1, #client.sent do list[#list + 1] = client.sent[i] end
    return list
end

Test("conjure: a room of made-up tables and players, on your screen only", function()
    local a, b = Pair()
    local before = #a.sent
    a:Slash("debug conjure")
    Run(1)
    Check(#Conjured(a) == 8, "conjured tables: " .. #Conjured(a))
    for name in pairs(a.ns.peers) do
        if a.ns.ConjuredAs(name) then Check(a.ns.peers[name].class, name .. " has no class") end
    end
    Check(#Conjured(b) == 0, "a conjured table reached a guildmate")
    a:Slash("")
    a.ns.lobbyWindow:SetSize(900, 1100)
    Run(1)
    for _, t in ipairs(Conjured(a)) do
        Check(Cell(a, t.id), "conjured table not in the room: " .. t.game)
    end
    Check(a:Text("^GUILD$") and a:Text("^FRIENDS$") and a:Text("^OFFLINE FRIENDS$"), "players not grouped")
    Check(#a.ns.chat.Lines("lobby") > 0, "no conjured lobby chat")
    Check(#b.ns.chat.Lines("lobby") == 0, "conjured chat reached a guildmate")
    local holdem
    for _, t in ipairs(Conjured(a)) do if t.game == "holdem" then holdem = t end end
    local cell = Cell(a, holdem.id)
    local seat
    for _, s in ipairs(cell.seats) do if not s.player then seat = s end end
    seat.scripts.OnClick(seat)
    Check(a:Said("conjured table, for looking only"), "an open seat didn't say it's for looking")
    Check(not a.ns.tables.Where(a.ns.player), "sat at a conjured table")
    Check(not a.ns.tables.Watch(holdem.id), "watched a conjured table")
    Check(not a.ns.tables.Invite(holdem.host), "invited a conjured player")
    Run(200)
    Check(#Conjured(a) == 8, "conjured tables expired")
    Check(#Conjured(a) == 8 and a.ns.IsOnline(holdem.host), "a conjured host went offline")
    for _, message in ipairs(SentSince(a, before)) do
        Check(not message.text:find("conjured"), "a conjured table was sent: " .. message.text)
        Check(not (message.target and a.ns.ConjuredAs(message.target)), "whispered a conjured player: " .. message.target)
    end
    a:Slash("debug conjure clear")
    Run(1)
    Check(#Conjured(a) == 0, "clear left tables")
    Check(not a:Text("^OFFLINE FRIENDS$"), "clear left players")
    local left = 0
    for name in pairs(a.ns.peers) do if a.ns.ConjuredAs(name) then left = left + 1 end end
    Check(left == 0, "clear left conjured peers")
    Check(a.ns.peers["Ithras Grimvalor"], "clear removed a real player")
end)

Test("conjure: one table at a time, in the state asked for", function()
    local a = Pair()
    a:Slash("debug conjure billiards 9")
    a:Slash("debug conjure spades playing")
    a:Slash("debug conjure hearts private")
    a:Slash("debug conjure darts full")
    a:Slash("debug conjure 31")
    local by = {}
    for _, t in ipairs(Conjured(a)) do by[t.game] = t end
    Check(by.billiards and by.billiards.mode == "nine", "billiards 9 isn't 9-ball")
    Check(by.spades and by.spades.state == "playing" and by.spades.watcherCount > 0, "spades isn't playing")
    Check(by.hearts and not by.hearts.open, "hearts isn't private")
    Check(by.darts and a.ns.tables.IsFull(by.darts) and by.darts.state == "full", "darts isn't full")
    Check(by.thirtyone and not a.ns.tables.IsFull(by.thirtyone), "31 should have a seat open")
    for _, t in ipairs(Conjured(a)) do
        for _, seated in ipairs(t.seats) do
            if seated then
                local at = a.ns.tables.Where(seated)
                Check(at == t, seated .. " is at two tables")
            end
        end
    end
    a:Slash("debug conjure players 5")
    Check(a:Said("Conjured 5 players"), "players not conjured")
    a:Slash("debug conjure bridge")
    Check(a:Said("Conjure what%?"), "no help for an unknown game")
end)

Test("lobby room: the wheel scrolls a row of tables at a time", function()
    local a = Pair()
    a:Slash("debug conjure")
    a:Slash("")
    a.ns.lobbyWindow:SetSize(900, 760)
    Run(1)
    local function Shown()
        local count, ids = 0, {}
        for _, t in ipairs(Conjured(a)) do
            if Cell(a, t.id) then count = count + 1 ids[t.id] = true end
        end
        return count, ids
    end
    local count, before = Shown()
    Check(count == 6, "two rows of three should show 6, got " .. count)
    a.cursorX = 100
    a.ns.lobbyWindow.scripts.OnMouseWheel(a.ns.lobbyWindow, -1)
    local after
    count, after = Shown()
    Check(count == 5, "one row down should show rows two and three, got " .. count)
    local fresh = 0
    for id in pairs(after) do if not before[id] then fresh = fresh + 1 end end
    Check(fresh == 2, "scrolling should bring in the seventh and eighth tables")
    a.ns.lobbyWindow.scripts.OnMouseWheel(a.ns.lobbyWindow, -1)
    Check(Shown() == 5, "scrolled past the end")
    a.ns.lobbyWindow.scripts.OnMouseWheel(a.ns.lobbyWindow, 1)
    Check(Shown() == 6, "didn't scroll back")
end)

Test("lobby look: an even light that fits the window, bright open seats, game colours in the list, darts as a board", function()
    local a, b = Pair()
    a.ns.tables.Create("holdem", true, true)
    b.ns.tables.Create("darts", true, true)
    Run(3)
    b:Slash("")
    Run(1)
    local window = b.ns.lobbyWindow
    local floor = window.floor
    Check(floor.flat and not floor.haze.shown and not floor.lamps[1].halo.shown, "the lobby floor has lamps or haze")
    window:SetSize(1200, 900)
    Run(1)
    Check(floor:GetWidth() == 1198 and floor:GetHeight() == 900 - 42, "the floor didn't follow the window: "
        .. floor:GetWidth() .. "x" .. floor:GetHeight())
    local cell = Cell(b, a.ns.tables.Mine().id)
    local seat
    for _, s in ipairs(cell.seats) do if not s.player then seat = s break end end
    local avatar = seat.avatar
    Check(avatar.disc.shown and avatar.halo.shown and avatar.edge.shown and seat.plus.shown, "an open seat isn't the mint token")
    Check(avatar.disc.vertex[2] > 0.9 and avatar.disc.vertex[1] < 0.4 and seat.plus.vertex[2] < 0.2,
        "an open seat isn't mint with a dark plus")
    local before = avatar.halo.vertex[4]
    seat.scripts.OnEnter(seat)
    Check(avatar.halo.vertex[4] > before, "an open seat doesn't brighten under the mouse")
    seat.scripts.OnLeave(seat)
    Check(avatar.halo.vertex[4] == before, "the glow stayed up")
    local taken = cell.seats[1].avatar
    Check(not taken.halo.shown and not taken.edge.shown and not taken.plus.shown, "a taken seat looks open")
    local darts = Cell(b, b.ns.tables.Mine().id)
    Check(darts.mini.face.shown and not darts.mini.cabinet and not darts.mini.wall and darts.mini:GetWidth() == 64,
        "darts should be just the board")
    local spot = darts.seats[2]
    Check(spot.prints.shown and not spot.printsHalo and spot.prints.vertex[2] > 0.9 and spot.prints.vertex[1] < 0.4,
        "a free darts spot isn't mint footprints, without a ring")
    local glow = spot.prints.vertex[4]
    spot.scripts.OnEnter(spot)
    Check(spot.prints.vertex[4] > glow, "a free darts spot doesn't brighten under the mouse")
    Check(tostring(b.base.GameTooltip.text):find("Open spot"), "the footprints' tooltip: " .. tostring(b.base.GameTooltip.text))
    spot.scripts.OnLeave(spot)
    -- Seats keep clear of the table they're round: at least 6 pixels from its edge.
    local mini = cell.mini
    local w, h = mini:GetWidth(), mini:GetHeight()
    for index = 1, 4 do
        local x, y = mini:SeatAt(index, 4)
        local gap = math.abs(x) > 0.5 and (math.abs(x) - 11 - w / 2) or (math.abs(y) - 11 - h / 2)
        Check(gap >= 6, "seat " .. index .. " is " .. gap .. "px from the table's edge")
    end
    b.ns.db.lobbyView = "list"
    window:Layout()
    local row = Find(b, function(f) return f.picture and f.table and f.table.game == "holdem" and b:Visible(f) end)
    local other = Find(b, function(f) return f.picture and f.table and f.table.game == "darts" and b:Visible(f) end)
    local green, orange = row.picture.top.vertex, other.picture.top.vertex
    Check(green[2] > green[1] and orange[1] > orange[3], "the games' discs aren't in their colours")
end)

Test("table window: your table drawn large in the lobby's room, seats with names, and an open seat invites", function()
    local a, b = Pair()
    a.ns.tables.Create("holdem", true, true)
    Run(3)
    local id = a.ns.tables.Mine().id
    b.ns.tables.Sit(id, 0)
    Run(3)
    local w = a.ns.tableWindow
    Check(a:Visible(w) and w.floor.flat and w.floor.key == "lounge", "the table window isn't in the lobby's room")
    local mini = w.minis.cards
    Check(mini and a:Visible(mini) and mini:GetScale() > 1, "the table isn't drawn large")
    Check(mini.name.text == a.ns.games.holdem.name:upper(), "the felt doesn't name the game")
    Check(w.seats[1].name.text == "You" and w.seats[1].crown.shown, "your seat isn't marked as the host's")
    Check(w.seats[2].name.text == "Ithras" and not w.seats[2].crown.shown, "a guest's seat is wrong")
    Check(w.seats[3].plus.shown and w.seats[3].avatar.halo.shown and w.seats[3].name.text == "", "an open seat isn't mint")
    Check(not a:Visible(w.seats[7]), "a seat past the table's six shows")
    w.seats[3].scripts.OnClick(w.seats[3])
    Check(a:Visible(w.invitePanel), "clicking an open seat didn't open the Invite panel")
    Check(w.invitePanel.note.text == "Anyone seated can invite.", "note: " .. tostring(w.invitePanel.note.text))
    a.ns.db.lobbyRoom = "lounge"
    a.ns.Notify("LOBBYROOM")
    Check(w.floor.key == "lounge", "the table window didn't follow the lobby room")
    local c = Client("Cara Wynd")
    c:Login()
    Run(6)
    c.ns.tables.Watch(id)
    Run(3)
    local cw = c.ns.tableWindow
    Check(c:Visible(cw) and not c:Visible(cw.invite), "a watcher was offered Invite")
    cw.seats[4].scripts.OnClick(cw.seats[4])
    Run(3)
    Check(Seats(a, id):find("Cara Wynd"), "a watcher clicking an open seat didn't sit: " .. Seats(a, id))
end)

Test("host-only invites: a guest's invite becomes a suggestion the host can take up or dismiss", function()
    local a, b = Pair()
    local c = Client("Cara Wynd")
    local d = Client("Dain Ironvow")
    c:Login()
    d:Login()
    Run(8)
    a:Slash("")
    a:Button("New table"):Click()
    local check = Find(a, function(f) return f.kind == "CheckButton" and a:Visible(f) and f.points and f.points[1]
        and f.points[1][3] == -70 end)
    Check(check, "no Only I invite box on New table")
    check:SetChecked(true)
    check.scripts.OnClick(check)
    a:Button("Create"):Click()
    Run(3)
    Check(a.ns.tables.Mine() and a.ns.tables.Mine().hostInvites, "the New table box didn't make it host-only")
    a.ns.tables.Leave()
    Run(2)
    Check(a.ns.tables.Create("holdem", true, true, nil, nil, true), "no host-only Hold'em table")
    Run(3)
    local t = a.ns.tables.Mine()
    local id = t.id
    Check(b.ns.tables.Get(id).hostInvites, "a guest doesn't know the table is host-only")
    b.ns.tables.Sit(id, 0)
    Run(3)
    local bw = b.ns.tableWindow
    Check(bw.invite.label.text == "Suggest invite", "a guest's button should be Suggest invite: " .. tostring(bw.invite.label.text))
    bw.invite:Click()
    Check(bw.invitePanel.note.text:find("Only Mali invites here"), "note: " .. tostring(bw.invitePanel.note.text))
    local before = c:Count("TINV")
    Check(b.ns.tables.Invite("Cara Wynd"), "the suggestion wasn't sent")
    Run(2)
    Check(c:Count("TINV") == before and not c.ns.tables.Incoming(), "a suggestion reached the suggested player")
    local list = a.ns.tables.Suggestions()
    Check(#list == 1 and list[1].name == "Cara Wynd" and list[1].from == "Ithras Grimvalor", "the host has no suggestion")
    local strip = a.ns.tableWindow.strip
    Check(a:Visible(strip) and strip.text.text:find("Ithras suggests inviting Cara Wynd"), "no suggestion strip")
    Check(table.concat(a.ns.chat.Lines("table"), "\n"):find("Ithras suggests inviting Cara Wynd"), "no chat line for the host")
    Check(table.concat(b.ns.chat.Lines("table"), "\n"):find("You suggested inviting Cara Wynd"), "no chat line for the guest")
    strip.invite:Click()
    Run(2)
    Check(c.ns.tables.Incoming() and c.ns.tables.Incoming().id == id, "the host's Invite didn't invite")
    Check(#a.ns.tables.Suggestions() == 0 and not a:Visible(strip), "the suggestion stayed after inviting")
    b.ns.tables.Suggest("Dain Ironvow")
    Run(2)
    a.ns.tableWindow.strip.dismiss:Click()
    Run(1)
    Check(#a.ns.tables.Suggestions() == 0 and not d.ns.tables.Incoming(), "Dismiss didn't drop it, or it invited")
    -- An older build that sends TALLOW anyway only makes a suggestion.
    b.ns.net.ToPlayer(a.ns.player, "TALLOW", { id, "Dain Ironvow" })
    Run(2)
    Check(#a.ns.tables.Suggestions() == 1, "a guest's TALLOW got past host-only")
    Check(not d.ns.tables.Sit(id, 0) or not Seats(a, id):find("Dain"), "Dain got in")
end)

Test("conjure: a made-up invite shows, and accepting or declining sends nothing", function()
    local a = Pair()
    local before = #a.sent
    a:Slash("debug conjure invite chess")
    Run(1)
    local invite = a.ns.tables.Incoming()
    Check(invite and invite.conjured and invite.game == "chess", "no conjured invite")
    Check(a.ns.ConjuredAs(invite.from) == "friend", "the invite should come from a friend")
    a.ns.tables.AcceptInvite()
    Run(1)
    Check(a:Said("conjured table, for looking only") and not a.ns.tables.Where(a.ns.player), "accepting sat down")
    Check(a.ns.tables.CreatePractice("chess"), "no practice table")
    local practice = a.ns.tables.Mine()
    a:Slash("debug conjure invite")
    a.ns.tables.AcceptInvite()
    Run(1)
    Check(a.ns.tables.Mine() == practice, "accepting a conjured invite closed the practice table")
    a:Slash("debug conjure invite")
    a.ns.tables.DeclineInvite()
    Run(1)
    Check(not a.ns.tables.Incoming(), "decline didn't clear the invite")
    a.ns.net.ToPlayer(invite.from, "PING", { "1" })
    Run(1)
    for _, message in ipairs(SentSince(a, before)) do
        Check(not (message.target and a.ns.ConjuredAs(message.target)), "whispered a conjured player: " .. message.text)
    end
end)

Test("conjure without a guild: everyone is a friend and there's no lobby chat", function()
    local a = Client("Mali Gnosis", { guild = false })
    a:Login()
    Run(5)
    a:Slash("debug conjure")
    for name in pairs(a.ns.peers) do
        local kind = a.ns.ConjuredAs(name)
        Check(kind ~= "guild", name .. " conjured as a guildmate without a guild")
    end
    Check(#a.ns.chat.Lines("lobby") == 0, "lobby chat without a guild")
    a:Slash("")
    Run(1)
    Check(not a:Text("^GUILD$") and a:Text("^FRIENDS$"), "players not shown as friends")
end)

Test("a build can report 0.1.2 and still send games in a form 0.1.2 reads", function()
    local a = Client("Mali Gnosis", { meta = { Version = "0.1.2", ["X-Build"] = "0.1.3-test2" } })
    local b = Client("Ithras Grimvalor", { meta = { Version = "0.1.2" } })
    a:Login()
    b:Login()
    Run(10)
    Check(b.ns.peers["Mali Gnosis"] and b.ns.peers["Mali Gnosis"].version == "0.1.2", "the test build didn't say 0.1.2")
    Check(not b:Said("newer version of Mali's Tavern"), "the 0.1.2 player was told to update")
    a:Slash("debug status")
    Check(a:Said("Version 0%.1%.2 %(build 0%.1%.3%-test2%)"), "the build isn't shown in debug status")
    b:Slash("debug status")
    Check(b:Said("Version 0%.1%.2, protocol"), "a plain release shouldn't show a build")

    a.ns.tables.Create("chess", true, true)
    Run(3)
    b.ns.tables.Sit(a.ns.tables.Mine().id, 0)
    Run(3)
    a.ns.tables.Start()
    Run(2)
    -- Padding stands in for a game whose save runs past 180 characters.
    local function Pad(client)
        local chess = client.ns.games.chess
        local save, load = chess.Save, chess.Load
        chess.Save = function(state) return save(state) .. " " .. string.rep("p", 130) end
        chess.Load = function(text) return load((text or ""):gsub(" p+$", "")) end
    end
    Pad(a)
    Pad(b)
    a.ns.match.Play("e2e4")
    Run(1)
    b.ns.match.Play("e7e5")
    Run(1)
    local size = #a.ns.games.chess.Save(a.ns.match.Current().state)
    Check(size > 180, "the padded game should be past 180, at " .. size)
    local b2 = Client("Ithras Grimvalor", { meta = { Version = "0.1.2" } })
    Pad(b2)
    b2.env.MaliGuildGamesCharDB = b.env.MaliGuildGamesCharDB
    b2.env.MaliGuildGamesDB = b.env.MaliGuildGamesDB
    b2:Login()
    Run(10)
    Check(a:Count("STATEP") == 0 and a:Count("STATE") >= 1, "a state 0.1.2 can read went out in parts")
    Check(Fen(b2) == Fen(a), "the guest didn't get the game back")
end)

-- Hold'em: a table of Jesters, played through the board

local function HBoard(client)
    return client.env.MaliGuildGamesGameholdem.board
end

local function Chips(state)
    local total = 0
    for s = 1, state.seats do total = total + (state.stacks[s] or 0) + (state.put[s] or 0) end
    if state.phase == "deal" then
        total = 0
        for s = 1, state.seats do total = total + (state.stacks[s] or 0) end
    end
    return total
end

-- Plays my turns through the buttons: calls mostly, raises with the presets now and then.
local function HTurn(client, roll)
    local board = HBoard(client)
    if not client:Visible(board.fold) then return false end
    if roll < 0.12 then
        board.fold:Click()
    elseif roll < 0.3 and board.raise:IsEnabled() then
        board.presets[(math.floor(roll * 100) % 3) + 1]:Click()
        board.raise:Click()
    else
        board.call:Click()
    end
    return true
end

Test("holdem: practice with three Jesters, played through the board", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    math.randomseed(21)
    a.ns.tables.CreatePractice("holdem", "normal", "cash", { chips = "1000", blinds = "10" }, 3)
    Run(2)
    local H = a.ns.games.holdem
    local board = HBoard(a)
    local state = a.ns.match.Current().state
    Check(state.seats == 4 and state.hand >= 1, "the first hand wasn't dealt")
    local names = {}
    for pos = 0, 5 do
        local plate = board.seats[pos].plate
        if plate.shown then names[#names + 1] = plate.name.text end
    end
    table.sort(names)
    Check(table.concat(names, ",") == "Jangles,Jester,Jinx,Mali", "nameplates: " .. table.concat(names, ","))
    Check(not board.seats[0].stack.shown, "my own stack is on the table")
    for pos = 0, 5 do
        local plate = board.seats[pos].plate
        Check(plate.blind.parent == plate.top and plate.tag.parent == plate.top and plate.crown.parent == plate.top,
            "the pills and the crown aren't above the turn outline")
    end
    Check(a.ns.GameLabel("holdem", "cash"):find("Casual"), "the mode isn't called Casual")
    local folds, showdowns, hands, flew, floated = 0, 0, 0, 0, 0
    Check(board.log.shown, "the log should start on")
    local lastHand = state.hand
    for i = 1, 900 do
        local match = a.ns.match.Current()
        if match.result then break end
        state = match.state
        Check(Chips(state) == 4000, "chips went missing at hand " .. state.hand)
        local mine = a.ns.match.MySeat()
        if state.hand > 0 and state.inHand[mine] and state.phase ~= "deal" then
            local hole = H.Hole(state, mine)
            Check(board.hand[1].shown and board.hand[1].code .. board.hand[2].code == hole, "my cards aren't shown")
        end
        for pos = 1, 5 do
            local seat = board.seats[pos]
            local s = seat.seatIndex
            if seat.plate.shown and s then
                local folded = state.phase ~= "deal" and state.hand > 0 and not state.inHand[s]
                if folded and seat.plate.tag.shown then
                    Check(seat.plate.alpha == 0.5 and seat.plate.tag.text.text == "Folded", "a fold isn't marked")
                    folds = folds + 1
                end
                local holding = state.phase ~= "deal" and state.hand > 0 and state.inHand[s] and not state.allIn[s]
                    and not state.shown[s]
                Check(seat.plate.held[1].shown == (holding and true or false), "the in-hand cards are wrong")
                local showing = seat.shown[1].shown
                if showing then showdowns = showdowns + 1 end
                Check(not showing or state.phase == "show" or state.phase == "deal", "a Jester's cards showed mid-hand")
            end
        end
        if state.hand ~= lastHand then
            hands = hands + 1
            lastHand = state.hand
        end
        if #board.flights > 0 then flew = flew + 1 end
        local crowns = 0
        for pos = 0, 5 do
            local plate = board.seats[pos].plate
            if plate.shown and plate.crown.shown then
                crowns = crowns + 1
                Check(board.seats[pos].seatIndex == state.button, "the crown isn't on the dealer")
            end
        end
        -- Between hands, a dealer who was just knocked out has no plate to wear
        -- the crown, until the next deal passes it on.
        local dealerIn = false
        for _, s in ipairs(state.active) do if s == state.button then dealerIn = true end end
        local outDealer = state.phase == "deal" and not dealerIn
        Check(crowns == ((state.hand > 0 and not outDealer) and 1 or 0), "there should be one dealer crown, got " .. crowns)
        local perSeat = {}
        for _, entry in ipairs(board.floats) do
            if not entry.big then
                Check(not perSeat[entry.key], "two moves floating over one seat at once")
                perSeat[entry.key] = true
            end
        end
        if #board.floats > 0 then floated = floated + 1 end
        if state.phase ~= "deal" and state.hand > 0 then
            local total = 0
            for s = 1, state.seats do total = total + state.put[s] end
            Check(board.pot.main.text:gsub(",", "") == tostring(total), "the pot doesn't count the bets on the table")
            Check(board.pot.hand.text:find("Hand %d+ · %a+"), "no street by the hand number: " .. board.pot.hand.text)
        end
        Check(board.pot.infoLabel.text == "This session", "no session result in a casual game")
        HTurn(a, math.random())
        Run(0.5)
    end
    Check(hands >= 8, "only " .. hands .. " hands in the time")
    Check(folds > 0 and showdowns > 0, "never saw a fold (" .. folds .. ") and a showdown (" .. showdowns .. ")")
    Check(flew > 0 and #board.flights == 0, "bets never swept to the pot, or chips were left in the air")
    Check(floated > 0, "nothing ever floated over the table")
    Check(board.log.shown and board.log.lines[4].text ~= "", "the log didn't show the last moves")
    local streets = 0
    for _, line in ipairs(board.log.lines) do
        if line.text:find("Preflop · ") or line.text:find("Flop · ") or line.text:find("Turn · ")
            or line.text:find("River · ") then streets = streets + 1 end
    end
    Check(streets > 0, "no street tag in the log")
    -- The log is always on now; an old saved choice to hide it is ignored.
    a.ns.db.gameOptions = a.ns.db.gameOptions or {}
    a.ns.SetGameOption("holdem", "log", false)
    Run(0.5)
    Check(board.log.shown, "an old saved choice hid the log")
    Check(#board.history <= 4, "the log keeps too much")
    Check(a:Count("MOVE") == 0 and a:Count("STATE") == 0, "practice hands went out")
end)

Test("holdem: the buttons, the sizes and the slider stay inside the rules", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    math.randomseed(5)
    a.ns.tables.CreatePractice("holdem", "easy", "cash", { chips = "1000", blinds = "10" }, 1)
    local H = a.ns.games.holdem
    local board = HBoard(a)
    for _ = 1, 60 do
        if a:Visible(board.fold) and a:Visible(board.slider) then break end
        Run(0.5)
    end
    Check(a:Visible(board.fold), "never got a turn")
    local state = a.ns.match.Current().state
    local mine = a.ns.match.MySeat()
    local least, most = H.RaiseRange(state, mine)
    Check(board.raiseTo == least, "the raise doesn't start at the least")
    board.presets[3]:Click()
    Check(board.raiseTo == most and board.raise.small.text == "All in", "All in doesn't go all in: " .. board.raise.small.text)
    board.presets[2]:Click()
    local pot = H.PotTotal(state) + H.ToCall(state, mine)
    Check(board.raiseTo == math.min(most, state.cur + pot), "Pot isn't a pot-sized raise")
    board.amount:SetText("3")
    board.amount.scripts.OnEnterPressed(board.amount)
    Check(board.raiseTo == least, "a typed amount below the least wasn't raised to it")
    board.amount:SetText("999999")
    board.amount.scripts.OnEnterPressed(board.amount)
    Check(board.raiseTo == most, "a typed amount past the stack wasn't capped")
    board.slider.scripts.OnValueChanged(board.slider, 300)
    Check(board.raiseTo % state.sb == 0 or board.raiseTo == most, "the slider doesn't snap to the small blind")
    Check(board.raiseTo < least + (most - least) * 0.15, "the slider isn't gentle at the low end: " .. board.raiseTo)
    board.slider.scripts.OnValueChanged(board.slider, 0)
    board.slider.scripts.OnMouseWheel(board.slider, 1)
    Check(board.raiseTo == least + state.bb, "a wheel notch isn't one big blind")
    board.amount.scripts.OnMouseWheel(board.amount, -1)
    Check(board.raiseTo == least, "the wheel on the amount box doesn't step back")
    local hand = state.hand
    board.raise:Click()
    Run(0.2)
    Check(a.ns.match.Current().state.action and a.ns.match.Current().state.action.seat ~= nil, "the raise didn't go in")
    -- A pre-action answers for me when my turn comes round.
    for _ = 1, 80 do
        state = a.ns.match.Current().state
        if state.hand > hand and a:Visible(board.preChecks[1]) then break end
        if a:Visible(board.fold) then board.call:Click() end
        Run(0.25)
    end
    Check(a:Visible(board.preChecks[1]), "no pre-action boxes while waiting")
    board.preChecks[3]:Click()
    Check(board.preAction == "call", "Call any didn't stick")
    local answered, seq, clicked = false, a.ns.match.Current().seq, false
    for _ = 1, 200 do
        local match = a.ns.match.Current()
        state = match.state
        local action = state.action
        if match.seq ~= seq then
            if action and action.seat == mine and not clicked then
                answered = true
                break
            end
            seq, clicked = match.seq, false
        end
        if not board.preAction and a:Visible(board.preChecks[3]) then
            board.preChecks[3]:Click()
        elseif a:Visible(board.fold) and not board.preAction then
            board.call:Click()
            clicked = true
        end
        Run(0.25)
    end
    Check(answered, "the pre-action never answered for me")
    Check(not board.preAction, "the pre-action stayed checked after it answered")
end)

Test("the New table list: each kind of game under its heading with its icon, drawn over the dialog", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    a:Slash("")
    Run(1)
    a:Button("New table"):Click()
    local dialog = a.env.MaliGuildGamesNewTable
    local function Rows()
        local rows = {}
        for _, f in ipairs(a.frames) do
            if f.kind == "Button" and f.text and f.text.kind == "FontString" and a:Visible(f) and f.arrow and f.icon then
                rows[#rows + 1] = f
            end
        end
        table.sort(rows, function(x, y) return x.points[#x.points][3] > y.points[#y.points][3] end)
        return rows
    end
    local function Labels()
        local out = {}
        for _, row in ipairs(Rows()) do out[#out + 1] = row.text.text end
        return table.concat(out, ",")
    end
    dialog.game:Click()
    Check(Labels() == "Card games,31,Hearts,Hold'em,Spades,Board games,Chess,Pub games,Billiards,Darts,Shuffleboard",
        "the list isn't three headings with their games: " .. Labels())
    local menu
    for _, row in ipairs(Rows()) do
        local game = row.text.text
        local header = game:find("games$")
        if not header then
            Check(a:Visible(row.icon) and row.icon.texture:find("game%-"), game .. " has no icon")
        end
        menu = row.parent.parent.parent
    end
    Check(#Rows() * 27 + 8 <= dialog.game.maxHeight, "the list needs a scrollbar")
    a.ns.ui.Front(a.ns.lobbyWindow)
    a.ns.ui.Front(dialog)
    Check(menu:GetFrameStrata() == "FULLSCREEN_DIALOG", "bringing the dialog forward pulled the menu under it")
    dialog.game:Click()
    menu:SetFrameStrata("DIALOG")
    menu:SetFrameLevel(5)
    dialog.game:Click()
    Check(menu:GetFrameStrata() == "FULLSCREEN_DIALOG" and menu:GetFrameLevel() >= 210, "the menu didn't open on top")
    for _, row in ipairs(Rows()) do
        if row.text.text == "Billiards" then row:Click() break end
    end
    Check(a:Visible(dialog.game.icon) and dialog.game.icon.texture:find("game%-billiards"), "the button doesn't show the game's icon")
    Check(dialog.modeLabel.text == "Type", "the 8-ball/9-ball picker isn't called Type")
    Check(a:Text("Guide lines") and not a:Text("Behind the line"), "Guide lines isn't on the Table tab")
    dialog.houseTab:Click()
    Check(a:Text("Behind the line") and not a:Text("Guide lines"), "Guide lines is still a house rule")
    dialog.tableTab:Click()
    for _, row in ipairs(Rows()) do
        if row.text.text == "Hold'em" then row:Click() break end
    end
    dialog.game:Click()
    for _, row in ipairs(Rows()) do
        if row.text.text == "Hold'em" then row:Click() break end
    end
    Check(not dialog.practice.checked and dialog.practice:IsEnabled(), "Hold'em is still practice only")
    Check(dialog.bots.shown == false or not dialog.practice.checked, "Jesters offered at a guild table")
end)

Test("holdem: a /reload mid-hand brings back the table and your cards", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    math.randomseed(33)
    a.ns.tables.CreatePractice("holdem", "normal", "tourney", { chips = "500", blinds = "25" }, 2)
    local H = a.ns.games.holdem
    for _ = 1, 60 do
        local state = a.ns.match.Current().state
        if state.phase == "flop" and state.deal == 0 and a:Visible(HBoard(a).fold) then break end
        if a:Visible(HBoard(a).fold) then HBoard(a).call:Click() end
        Run(0.5)
    end
    local match = a.ns.match.Current()
    local before = H.Save(match.state)
    local hole = H.Hole(match.state, a.ns.match.MySeat())
    Check(match.state.phase == "flop" and hole, "never reached the flop")
    local a2 = Client("Mali Gnosis")
    a2.env.MaliGuildGamesCharDB = a.env.MaliGuildGamesCharDB
    a2.env.MaliGuildGamesDB = a.env.MaliGuildGamesDB
    a2:Login()
    Run(3)
    local back = a2.ns.match.Current()
    Check(back and H.Save(back.state) == before, "the hand didn't come back as it was")
    local board = HBoard(a2)
    Check(board.hand[1].code .. board.hand[2].code == hole, "my cards changed on reload")
    Check(board.community[3].shown and not board.community[4].shown, "the flop isn't on the table")
    Check(a2:Text("Blinds 25 / 50"), "tournament blinds not shown")
    Check(board.pot.infoLabel.text:find("^Next blinds") and board.pot.info.text == "50 / 100",
        "the next blinds aren't shown: " .. board.pot.info.text)
    for _ = 1, 3000 do
        if a2.ns.match.Current().result then break end
        if a2:Visible(board.fold) then board.call:Click() end
        Run(0.5)
    end
    local result = a2.ns.match.Current().result
    Check(result and result.reason == "chips", "the tournament never finished")
    Check(a2:Text("wins") or a2:Text("You win"), "no winner line")
end)

Test("holdem: the room, table and deck options repaint the table", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    a.ns.tables.CreatePractice("holdem", "normal", "cash", nil, 5)
    Run(2)
    local board = HBoard(a)
    local function Uses(pattern)
        for _, f in ipairs(a.frames) do
            if f.kind == "Texture" and a:Visible(f) and type(f.texture) == "string" and f.texture:find(pattern) then
                return true
            end
        end
    end
    Check(Uses("chips%-classic$") and Uses("felt%-green$") and Uses("room%-damask$"), "the Card Room isn't the default")
    a.ns.SetGameOption("holdem", "room", "tavern")
    Run(0.3)
    Check(Uses("chips%-tavern$") and Uses("ebony$") and Uses("room%-planks$") and not Uses("chips%-classic$"),
        "the Tavern's table and deck didn't follow the room")
    a.ns.SetGameOption("holdem", "deck", "mali")
    Run(0.5)
    Check(Uses("chips%-mali$") and not Uses("chips%-tavern$") and Uses("ebony$") and not Uses("lounge%-velvet$"),
        "a picked deck should change the cards and chips, not the table")
    a.ns.SetGameOption("holdem", "table", "mali")
    Run(0.5)
    Check(Uses("lounge%-velvet$") and Uses("rail%-mali$") and Uses("room%-planks$") and Uses("chips%-mali$"),
        "the Lounge's table didn't go in the Tavern")
    a.ns.SetGameOption("holdem", "table", "felt-violet")
    Run(0.5)
    Check(Uses("felt%-violet$") and not Uses("lounge%-velvet$") and not Uses("rail%-mali$") and Uses("cards\\rail$"),
        "a plain felt should go on the room's own table")
    local shown = 0
    for pos = 0, 5 do
        if board.seats[pos].plate.shown then shown = shown + 1 end
    end
    Check(shown == 6, "six seats not shown, got " .. shown)
    -- A player's newer move replaces their last one floating over the table.
    local match = a.ns.match.Current()
    local state, mine = match.state, a.ns.match.MySeat()
    local seat = mine % state.seats + 1
    state.action = { seat = seat, kind = "check" }
    board:Update(state, mine, false, nil)
    state.action = { seat = seat, kind = "bet", amount = 40 }
    board:Update(state, mine, false, nil)
    local over = {}
    for _, entry in ipairs(board.floats) do
        if entry.text.text:find("^Jester") or entry.text.text:find("^Jinx") then over[#over + 1] = entry.text.text end
    end
    Check(#over == 1 and over[1]:find("bets 40"), "moves stacked up: " .. table.concat(over, " / "))
    -- Every picture and font the table asks for is really in the addon.
    local fonts, missing = {}, {}
    for _, f in ipairs(a.frames) do
        local path = f.kind == "Texture" and type(f.texture) == "string" and f.texture
        if path and path:find("^Interface\\AddOns\\MaliGuildGames\\") then
            local file = ROOT .. path:gsub("^Interface\\AddOns\\MaliGuildGames\\", ""):gsub("\\", "/")
            local handle = io.open(file .. ".png", "rb") or io.open(file .. ".tga", "rb") or io.open(file, "rb")
            if handle then handle:close() else missing[#missing + 1] = path end
        end
        if f.kind == "FontString" and type(f.font) == "string" and f.font:find("MaliGuildGames") then
            fonts[f.font] = true
        end
    end
    for path in pairs(fonts) do
        local handle = io.open(ROOT .. path:gsub("^Interface\\AddOns\\MaliGuildGames\\", ""):gsub("\\", "/"), "rb")
        if handle then handle:close() else missing[#missing + 1] = path end
    end
    Check(#missing == 0, "missing files: " .. table.concat(missing, ", "))
    Check(fonts[a.ns.style.MEDIA .. "fonts\\Poppins-Bold.ttf"], "the table isn't in its own lettering")
end)

-- Hold'em at a guild table: private cards, locked showdowns and the turn clock

local function HoldemTable(names, watcher)
    local clients = {}
    for i, name in ipairs(names) do clients[i] = Client(name) end
    local w = watcher and Client(watcher)
    for _, client in ipairs(clients) do client:Login() end
    if w then w:Login() end
    Run(10)
    local host = clients[1]
    host.ns.tables.Create("holdem", true, true, "cash", { chips = "1000", blinds = "10" })
    Run(3)
    local id = host.ns.tables.Mine().id
    for i = 2, #clients do
        Check(clients[i].ns.tables.Sit(id, 0), clients[i].name .. " couldn't sit")
        Run(3)
    end
    if w then
        w.ns.tables.Watch(id)
        Run(3)
    end
    Check(host.ns.tables.Start(), "the table wouldn't start")
    Run(4)
    return clients, w, id
end

local function HoldemBoardOf(client)
    return client.env.MaliGuildGamesGameholdem and client.env.MaliGuildGamesGameholdem.board
end

-- Everyone at the table calls or checks through their own board.
local function PlayHoldem(clients, rounds, onStep)
    for _ = 1, rounds do
        if clients[1].ns.match.Current().result then break end
        for _, client in ipairs(clients) do
            local board = HoldemBoardOf(client)
            if board and client:Visible(board.fold) then board.call:Click() end
        end
        if onStep then onStep() end
        Run(0.5)
    end
end

Test("holdem guild table: each player's cards go to that player alone", function()
    local clients, w = HoldemTable({ "Mali Gnosis", "Ithras Grimvalor", "Cara Wynd" }, "Pell Quickfoot")
    local a = clients[1]
    local H = a.ns.games.holdem
    local state = a.ns.match.Current().state
    Check(state.hand == 1 and state.phase == "pre", "the first hand wasn't dealt")
    local holes = {}
    for seat = 1, 3 do holes[seat] = H.Deal(state, seat) end
    for seat, client in ipairs(clients) do
        local mine = client.ns.match.Current().state
        Check(client.ns.games.holdem.Hole(mine, seat) == holes[seat], client.name .. " doesn't have their own cards")
        for other = 1, 3 do
            if other ~= seat and seat ~= 1 then
                Check(client.ns.games.holdem.Hole(mine, other) == nil, client.name .. " can see seat " .. other)
            end
        end
        local board = HoldemBoardOf(client)
        Check(board.hand[1].code .. board.hand[2].code == holes[seat], client.name .. "'s board shows the wrong cards")
    end
    Check(next(w.ns.charDB.holdemHole or {}) == nil, "the watcher was sent cards")
    Check(HoldemBoardOf(w).hand[1].code == nil, "the watcher's board shows cards")
    local holeMessages = 0
    for _, message in ipairs(a.sent) do
        if message.text:match("^%d+:HOLE") then
            holeMessages = holeMessages + 1
            Check(message.chatType == "WHISPER", "cards went out on the " .. message.chatType .. " channel")
            local seat = tonumber(message.text:match("HOLE.-\t.-\t.-\t.-\t(%d)") or message.text:match(":(%d):%w%w%w%w") or 0)
            Check(message.target == "Ithras Grimvalor" or message.target == "Cara Wynd", "cards whispered to " .. tostring(message.target))
        else
            for seat = 2, 3 do
                Check(not message.text:find(holes[seat], 1, true), "a hand was in a " .. message.text:match("^%d+:(%u+)") .. " message")
            end
        end
    end
    Check(holeMessages == 2, "expected two private deals, got " .. holeMessages)
    -- Only the dealer can hand out cards.
    local b, c = clients[2], clients[3]
    c.ns.net.ToPlayer("Ithras Grimvalor", "HOLE", { c.ns.tables.Where(c.ns.player).id, state.key, state.hand, 2, "AsAh", "abcdefgh" })
    Run(2)
    Check(b.ns.games.holdem.Hole(b.ns.match.Current().state, 2) == holes[2],
        "Ithras took cards from someone other than the dealer")
end)

Test("holdem guild table: whole hands play out the same everywhere, with locked showdowns", function()
    local clients, w = HoldemTable({ "Mali Gnosis", "Ithras Grimvalor", "Cara Wynd" }, "Pell Quickfoot")
    local a = clients[1]
    local H = a.ns.games.holdem
    local showdowns, hands = 0, 0
    local seen = {}
    PlayHoldem(clients, 400, function()
        local state = a.ns.match.Current().state
        if state.phase == "deal" and state.last and state.last.show and not seen[state.hand] then
            seen[state.hand] = true
            showdowns = showdowns + 1
        end
        hands = state.hand
    end)
    Run(3)
    local save = H.Save(a.ns.match.Current().state)
    for _, client in ipairs({ clients[2], clients[3], w }) do
        Check(H.Save(client.ns.match.Current().state) == save, client.name .. " ended up with a different game")
    end
    Check(hands >= 4 and showdowns >= 2, "only " .. hands .. " hands and " .. showdowns .. " showdowns")
    Check(a:Count("STATE") + a:Count("STATEP") < hands, "the table kept resyncing")
end)

Test("holdem guild table: a lost private deal is asked for again", function()
    Reset()
    local dropped = 0
    world.drop = function(text, other)
        if text:match("^%d+:HOLE") and other.name == "Ithras Grimvalor" and dropped == 0 then
            dropped = 1
            return true
        end
    end
    local clients = HoldemTable({ "Mali Gnosis", "Ithras Grimvalor" })
    Run(5)
    local b = clients[2]
    local state = b.ns.match.Current().state
    Check(dropped == 1, "the whisper wasn't dropped")
    Check(b.ns.games.holdem.Hole(state, 2), "Ithras never got his cards")
    Check(b:Count("HOLEREQ") >= 1, "Ithras never asked again")
end)

Test("holdem guild table: a showdown with cards that weren't dealt is refused", function()
    local clients = HoldemTable({ "Mali Gnosis", "Ithras Grimvalor" })
    local a, b = clients[1], clients[2]
    local H = a.ns.games.holdem
    for _ = 1, 200 do
        local state = a.ns.match.Current().state
        if state.phase == "show" and state.turn == 2 then break end
        for _, client in ipairs(clients) do
            local board = HoldemBoardOf(client)
            if board and client:Visible(board.fold) then board.call:Click() end
        end
        -- Hold Ithras back from showing on his own, to try a fake instead.
        b.ns.match.Current().game = setmetatable({ Automatic = function() return false end }, { __index = H })
        Run(0.2)
    end
    local state = a.ns.match.Current().state
    Check(state.phase == "show" and state.turn == 2, "never got Ithras to a showdown")
    do
        local real, salt = H.Hole(b.ns.match.Current().state, 2)
        local fake = real == "AhAd" and "KhKd" or "AhAd"
        Check(not b.ns.match.Play("s" .. fake .. salt), "Ithras's own addon let a fake hand through")
        local match = b.ns.match.Current()
        b.ns.net.ToTable(b.ns.tables.Where(b.ns.player), "MOVE",
            { match.tableId, match.gameNumber, match.seq + 1, 2, "s" .. fake .. salt, "0000" })
        Run(2)
        Check(a.ns.match.Current().state.shown[2] == nil, "the host took a hand that wasn't dealt")
    end
end)

Test("holdem guild table: the turn clock checks or folds for a player who walks away", function()
    local clients = HoldemTable({ "Mali Gnosis", "Ithras Grimvalor" })
    local a, b = clients[1], clients[2]
    local away
    for _ = 1, 80 do
        local state = a.ns.match.Current().state
        if state.turn == 2 and state.phase ~= "deal" and state.deal == 0 then away = a.ns.match.Current().seq break end
        local board = HoldemBoardOf(a)
        if a:Visible(board.fold) then board.call:Click() end
        Run(0.5)
    end
    Check(away, "Ithras's turn never came")
    local plate
    for pos = 0, 5 do
        local seat = HoldemBoardOf(a).seats[pos]
        if seat.seatIndex == 2 and seat.plate.shown then plate = seat.plate end
    end
    Run(30)
    Check(a.ns.match.Current().seq == away, "Ithras was moved before his time ran out")
    Check(plate and plate.clock.shown, "no clock on Ithras's nameplate")
    Run(32)
    local action = a.ns.match.Current().state.action
    Check(a.ns.match.Current().seq > away, "the clock never ran out for Ithras")
    Check(b.sounds and b.sounds > 0, "no warning tick")
end)

Test("holdem guild table: a /reload mid-hand gives a guest their cards back", function()
    local clients = HoldemTable({ "Mali Gnosis", "Ithras Grimvalor" })
    local a, b = clients[1], clients[2]
    local H = a.ns.games.holdem
    local cards = b.ns.games.holdem.Hole(b.ns.match.Current().state, 2)
    Check(cards, "Ithras has no cards")
    local b2 = Client("Ithras Grimvalor")
    b2.env.MaliGuildGamesCharDB = b.env.MaliGuildGamesCharDB
    b2.env.MaliGuildGamesDB = b.env.MaliGuildGamesDB
    b.online = false
    clients[2] = b2
    b2:Login()
    Run(10)
    local back = b2.ns.match.Current()
    Check(back and b2.ns.games.holdem.Hole(back.state, 2) == cards, "Ithras's cards didn't come back after the reload")
    Check(HoldemBoardOf(b2).hand[1].code .. HoldemBoardOf(b2).hand[2].code == cards, "the board doesn't show them")
end)

Test("holdem guild table: a guest who leaves is folded out, and a host who leaves ends it", function()
    local clients = HoldemTable({ "Mali Gnosis", "Ithras Grimvalor", "Cara Wynd" })
    local a, b, c = clients[1], clients[2], clients[3]
    c.ns.tables.Leave()
    Run(4)
    local state = a.ns.match.Current().state
    Check(not state.inHand[3] and not a.ns.match.Current().result, "Cara's leaving didn't fold her out, or ended the game")
    Check(b.ns.games.holdem.Save(b.ns.match.Current().state) == a.ns.games.holdem.Save(state), "Ithras saw it differently")
    a.ns.tables.Leave()
    Run(6)
    local match = b.ns.match.Current()
    Check(not b.ns.tables.Where(b.ns.player) or (match and match.result), "Ithras was left at a table with no dealer")
end)

Test("holdem guild table: a table with an older Hold'em can't be joined", function()
    local a, b = Pair()
    b.ns.games.holdem.version = 1
    a.ns.tables.Create("holdem", true, true, "cash")
    Run(3)
    Check(not b.ns.tables.Sit(a.ns.tables.Mine().id, 0) or b:Said("update") or b:Said("version"),
        "an older Hold'em sat down")
end)

-- Plays practice hands until it's my turn, then waits for the coach's sums.
local function CoachTurn(client, rounds)
    local board = HBoard(client)
    for _ = 1, rounds or 200 do
        if client:Visible(board.fold) then
            Run(2.5)
            return true
        end
        Run(0.25)
    end
end

Test("holdem: the odds coach shows on your turn, with its sums on hover", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    math.randomseed(57)
    a.ns.tables.CreatePractice("holdem", "normal", "cash", { chips = "1000", blinds = "10" }, 3)
    local H = a.ns.games.holdem
    local board = HBoard(a)
    local turns, offTurn, facing, aheads = 0, 0, 0, 0
    for _ = 1, 4000 do
        local state = a.ns.match.Current().state
        if a:Visible(board.fold) then
            Run(2.5)
            state = a.ns.match.Current().state
            local mine = a.ns.match.MySeat()
            Check(board.coachStrip.shown, "no coach on my turn")
            local text = board.coachStrip.text.text or ""
            Check(text:find("Win|r |cffffffff~%d+%%") or text:find("Win|r |cffffffff%d+%%"), "no chance to win: " .. text)
            local toCall = H.ToCall(state, mine)
            board.coachStrip.scripts.OnEnter(board.coachStrip)
            Check(board.coachTip.shown, "the hover didn't open")
            local first = board.coachTip.lines[1].text
            if toCall > 0 then
                facing = facing + 1
                Check(board.coachRead.verdict, "no word on a call")
                Check(first:find("Call " .. toCall, 1, true), "the hover doesn't say the price: " .. first)
                Check(text:find("Good call") or text:find("Pricey") or text:find("Well ahead"), "the strip has no word on the price: " .. text)
            else
                Check(first:find("Nothing to call", 1, true), "hover: " .. first)
            end
            Check(not text:find("Good raise") and not text:find("Good bet"), "the strip still says: " .. text)
            if board.coachRead.verdict == "raise" or board.coachRead.verdict == "bet" then
                local said = ""
                for _, line in ipairs(board.coachTip.lines) do said = said .. (line.text or "") end
                Check(said:find("Bet size is up to you", 1, true), "no word that the size is up to you")
                aheads = (aheads or 0) + 1
            end
            board.coachStrip.scripts.OnLeave(board.coachStrip)
            Check(not board.coachTip.shown, "the hover stayed open")
            turns = turns + 1
            HTurn(a, math.random())
            Run(0.1)
            Check(not board.coachStrip.shown or a:Visible(board.fold), "the coach stayed up after my move")
        elseif not board.coachStrip.shown then
            offTurn = offTurn + 1
        else
            error("the coach showed when it wasn't my turn")
        end
        if turns >= 8 and facing >= 3 and aheads >= 1 then break end
        Run(0.25)
    end
    Check(turns >= 8 and facing >= 3 and aheads >= 1, "only " .. turns .. " turns, " .. facing .. " facing a bet, " .. aheads .. " well ahead")
    Check(board.coachStrip.w == board.controls.w, "the strip isn't as wide as the buttons")
    local text = board.coachStrip.text
    if CoachTurn(a) then
        text.GetStringWidth = function() return 400 end
        board:PaintCoach()
        Check(text.cardSize == 11, "a long line didn't drop a size")
        text.GetStringWidth = function() return 100 end
        board:PaintCoach()
        Check(text.cardSize == 12, "a short line didn't go back to full size")
    end
    Check(offTurn > 0, "never off turn")
    local job = H.coach.New({ "As", "Ah" }, {}, { 0 }, 10, 30, true)
    while not H.coach.Done(job) do H.coach.Step(job, 1000) end
    board.coachJob, board.coachOn = job, true
    board:PaintCoach()
    Check(board.coachRead.verdict == "raise" and board.coachStrip.text.text:find("Well ahead", 1, true),
        "aces facing a bet: " .. tostring(board.coachStrip.text.text))
    -- The bulb is mine alone: the Jesters don't use the coach.
    for pos = 0, 5 do
        local plate = board.seats[pos].plate
        if plate.shown then
            Check(plate.bulb[3].shown == (pos == 0), "bulb at position " .. pos)
        end
    end
end)

Test("holdem: the coach follows my option and the table's rule", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    math.randomseed(11)
    a.ns.tables.CreatePractice("holdem", "normal", "cash", { chips = "1000", blinds = "10" }, 2)
    local board = HBoard(a)
    Check(CoachTurn(a), "my turn never came")
    Check(board.coachStrip.shown and board.seats[0].plate.bulb[3].shown, "on by default in a casual game")
    a.ns.SetGameOption("holdem", "coach", false)
    Run(0.2)
    Check(not board.coachStrip.shown and not board.seats[0].plate.bulb[3].shown, "my option didn't turn it off")
    a.ns.SetGameOption("holdem", "coach", true)
    Run(2.5)
    Check(board.coachStrip.shown, "it didn't come back")
    a.ns.tables.Leave()
    Run(2)
    a.ns.tables.CreatePractice("holdem", "normal", "tourney", { chips = "1000", blinds = "10" }, 2)
    Check(CoachTurn(a), "my turn never came in the tournament")
    Check(not board.coachStrip.shown and not board.seats[0].plate.bulb[3].shown, "on in a tournament by default")
    a.ns.tables.Leave()
    Run(2)
    a.ns.tables.CreatePractice("holdem", "normal", "tourney", { chips = "1000", blinds = "10", coach = "on" }, 2)
    Check(CoachTurn(a), "my turn never came in the second tournament")
    Check(board.coachStrip.shown, "the host's Always didn't turn it on")
end)

Test("holdem: the coach reads bets and raises from the betting", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    math.randomseed(23)
    a.ns.tables.CreatePractice("holdem", "normal", "cash", { chips = "1000", blinds = "10" }, 5)
    local board = HBoard(a)
    local checked = 0
    for _ = 1, 8000 do
        local state = a.ns.match.Current().state
        local action = state.action
        if action and action ~= board.checkedAction and state.hand > 0 then
            board.checkedAction = action
            local level = board.aggro[action.seat] or 0
            if action.kind == "bet" then
                Check(level == 1 or level == 3, "a bet read as " .. level)
                checked = checked + 1
            elseif action.kind == "raise" then
                Check(level >= 2, "a raise read as " .. level)
                checked = checked + 1
            elseif action.kind == "call" or action.kind == "check" then
                Check(level ~= nil, "a call changed the read")
            end
        end
        if a:Visible(board.fold) then board.call:Click() end
        Run(0.1)
        if checked >= 12 then break end
    end
    Check(checked >= 12, "only " .. checked .. " bets and raises seen")
end)

Test("holdem: a nameplate that fades has its words drawn afresh", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    math.randomseed(31)
    a.ns.tables.CreatePractice("holdem", "normal", "cash", { chips = "1000", blinds = "10" }, 4)
    local board = HBoard(a)
    local cleared = {}
    for pos = 0, 5 do
        local chips = board.seats[pos].plate.detail
        local set = chips.SetText
        chips.SetText = function(self, text)
            if text == "" then cleared[pos] = (cleared[pos] or 0) + 1 end
            return set(self, text)
        end
    end
    local folds = 0
    for _ = 1, 1500 do
        local state = a.ns.match.Current().state
        local action = state.action
        if action and action.kind == "fold" and action ~= board.seenFold then
            board.seenFold = action
            Run(0)
            local pos
            for p, seat in pairs(board.seats) do
                if seat.seatIndex == action.seat then pos = p end
            end
            local plate = board.seats[pos].plate
            Check((cleared[pos] or 0) > 0, "a folded plate wasn't redrawn")
            Check(plate.detail.text == plate.detail.text:match("^[%d,]+$"), "a folded plate shows " .. tostring(plate.detail.text))
            folds = folds + 1
            cleared[pos] = 0
        end
        if a:Visible(board.fold) then board.call:Click() end
        Run(0.1)
        if folds >= 6 then break end
    end
    Check(folds >= 6, "only " .. folds .. " folds")
end)

Test("holdem guild table: a bulb shows who has the coach on", function()
    local clients = HoldemTable({ "Mali Gnosis", "Ithras Grimvalor", "Cara Wynd" })
    local a, b, c = clients[1], clients[2], clients[3]
    Run(3)
    local function Bulb(viewer, seat)
        local board = HoldemBoardOf(viewer)
        for _, s in pairs(board.seats) do
            if s.seatIndex == seat then return s.plate.bulb[3].shown end
        end
    end
    for _, viewer in ipairs(clients) do
        for seat = 1, 3 do Check(Bulb(viewer, seat), viewer.name .. " doesn't see seat " .. seat .. "'s bulb") end
    end
    c.ns.SetGameOption("holdem", "coach", false)
    Run(3)
    Check(not Bulb(a, 3) and not Bulb(b, 3) and not Bulb(c, 3), "Cara turned the coach off but her bulb stayed")
    Check(Bulb(a, 2), "Ithras lost his bulb")
    for _, message in ipairs(c.sent) do
        if message.text:match("^%d+:COACH") then
            Check(message.chatType == "WHISPER", "the coach flag went out on " .. message.chatType)
        end
    end
    -- After a /reload, the others' bulbs come back by asking.
    local b2 = Client("Ithras Grimvalor")
    b2.env.MaliGuildGamesCharDB = b.env.MaliGuildGamesCharDB
    b2.env.MaliGuildGamesDB = b.env.MaliGuildGamesDB
    b.online = false
    b2:Login()
    Run(10)
    Check(Bulb(b2, 1) and Bulb(b2, 2) and not Bulb(b2, 3), "after a reload Ithras sees the wrong bulbs")
    -- A message from someone not at the table changes nothing.
    local d = Client("Pell Quickfoot")
    d:Login()
    Run(5)
    d.ns.net.ToPlayer("Mali Gnosis", "COACH", { a.ns.tables.Mine().id, "1", "0" })
    Run(2)
    Check(not Bulb(a, 3), "a stranger's message turned Cara's bulb on")
end)

Test("holdem: every line on the table is drawn again just after it opens", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    math.randomseed(4)
    a.ns.tables.CreatePractice("holdem", "normal", "cash", { chips = "1000", blinds = "10" }, 3)
    local board = HBoard(a)
    local cleared = {}
    local function Spy(text, key)
        local set = text.SetText
        text.SetText = function(self, value)
            if value == "" then cleared[key] = (cleared[key] or 0) + 1 end
            return set(self, value)
        end
    end
    for pos = 0, 5 do
        Spy(board.seats[pos].plate.detail, "chips" .. pos)
        Spy(board.seats[pos].plate.name, "name" .. pos)
    end
    Run(1.5)
    for pos = 0, 5 do
        local plate = board.seats[pos].plate
        if plate.shown then
            Check((cleared["chips" .. pos] or 0) >= 2, "the chips at position " .. pos .. " weren't redrawn twice")
            Check((cleared["name" .. pos] or 0) >= 2, "the name at position " .. pos .. " wasn't redrawn twice")
            Check(plate.detail.text:match("^[%d,]+$"), "position " .. pos .. " shows " .. tostring(plate.detail.text))
        end
    end
    Check(board.seats[0].plate.detail.text == "1,000" or board.seats[0].plate.detail.text:match("^%d"), "my own count")
    cleared = {}
    board:Hide()
    board:Show()
    Run(1.5)
    Check((cleared.chips0 or 0) >= 2, "reopening the table didn't redraw it")
    a.ns.tables.Leave()
    Run(2)
    cleared = {}
    a.ns.tables.CreatePractice("holdem", "normal", "cash", { chips = "1000", blinds = "10" }, 2)
    Run(1.5)
    Check((cleared.chips0 or 0) >= 2, "a second table wasn't redrawn")
end)

Test("holdem: the gear menu has only the options that still do something", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    local labels = {}
    for _, option in ipairs(a.ns.games.holdem.options) do labels[option.key] = option.label end
    Check(not labels.log and not labels.fan, "the log or fan options are back")
    Check(labels.actions == "Show Floating Combat Text", "float label: " .. tostring(labels.actions))
    Check(labels.coach == "Use odds coach", "coach label: " .. tostring(labels.coach))
    local titles = {}
    for _, entry in ipairs(a.ns.games.holdem.rules) do titles[#titles + 1] = entry[1] end
    Check(table.concat(titles, "|") == "Hands, best first|Casual or tournament|Odds coach", "help: " .. table.concat(titles, "|"))
end)

Test("holdem: a player who takes several pots is named once, with the total", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    math.randomseed(12)
    a.ns.tables.CreatePractice("holdem", "normal", "cash", { chips = "1000", blinds = "10" }, 4)
    local board = HBoard(a)
    local captured = {}
    setmetatable(board.history, { __newindex = function(list, key, value)
        captured[#captured + 1] = value
        rawset(list, key, value)
    end })
    local sameWinner, splitWays, seenHand, outcomes = 0, 0, nil, 0
    for _ = 1, 6000 do
        local state = a.ns.match.Current().state
        if state.result then break end
        local last = state.last
        if last and last.pots[2] and seenHand ~= state.hand then
            seenHand = state.hand
            local first = table.concat(last.pots[1].winners, ",")
            local alike = true
            for _, p in ipairs(last.pots) do
                if table.concat(p.winners, ",") ~= first then alike = false end
            end
            if alike then sameWinner = sameWinner + 1 else splitWays = splitWays + 1 end
            if alike and last.show then
                Run(0)
                local text = board.outcome.text or ""
                local _, count = text:gsub(" wins? ", "")
                local _, splits = text:gsub(" split ", "")
                Check(count + splits == 1 and not text:find("pot", 1, true), "centre line: " .. text)
                outcomes = outcomes + 1
            end
        end
        if a:Visible(board.fold) then
            board.presets[3]:Click()
            if board.raise.enabled ~= false and a:Visible(board.raise) then board.raise:Click() else board.call:Click() end
        end
        Run(0.1)
    end
    Check(sameWinner > 0, "never saw one player take several pots")
    local hand, labelled = {}, 0
    local function Close()
        local seen = {}
        for _, line in ipairs(hand) do
            local plain = line:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
            local who = plain:match("^(%S+) wins? [%d,]+")
            if who then
                Check(not seen[who], who .. " was named twice in one hand: " .. table.concat(hand, " / "))
                seen[who] = true
                if plain:find("pot)", 1, true) then labelled = labelled + 1 end
            end
        end
        hand = {}
    end
    for _, line in ipairs(captured) do
        if line:find("— Hand", 1, true) then Close() else hand[#hand + 1] = line end
    end
    Close()
    if splitWays > 0 then Check(labelled > 0, "pots that went different ways weren't named") end
    Check(outcomes > 0, "never read the centre line after a several-pot win")
end)

local function RoomUses(client, pattern)
    for _, f in ipairs(client.frames) do
        if f.kind == "Texture" and client:Visible(f) and type(f.texture) == "string" and f.texture:find(pattern) then
            return true
        end
    end
end

Test("Celestial is one name for one theme, each game starts in its own room, and darts starts on Cricket", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    local cards = a.ns.cards
    local named = {}
    for _, entry in ipairs(cards.DeckChoices()) do named[entry[1]] = entry[2] end
    Check(named.frost == "Celestial", "the deck isn't called Celestial: " .. tostring(named.frost))
    for _, entry in ipairs(cards.RoomList()) do
        if entry[1] == "terrace" then Check(entry[2] == "Celestial", "the room isn't called Celestial: " .. entry[2]) end
        Check(not entry[2]:find("terrace"), "a room still says terrace")
    end
    local rooms = { chess = "terrace", darts = "felden", billiards = "cardroom", shuffleboard = "lounge" }
    for id, room in pairs(rooms) do
        Check(a.ns.GameOption(id, "room") == room, id .. " doesn't start in its room: " .. tostring(a.ns.GameOption(id, "room")))
    end
    local cardRooms = { holdem = "cardroom", spades = "tavern", hearts = "terrace", thirtyone = "cardroom" }
    for id, room in pairs(cardRooms) do
        local options = a.ns.games[id].options
        Check(options[1].key == "room" and options[2].key == "table" and options[3].key == "deck",
            id .. " doesn't ask for the room first, then the table and the deck")
        Check(a.ns.GameOption(id, "room") == room and a.ns.GameOption(id, "table") == "room"
            and a.ns.GameOption(id, "deck") == "room", id .. " doesn't start in its room, with the table and deck to match")
    end
    Check(a.ns.GameOption("chess", "set") == "room" and a.ns.GameOption("chess", "surface") == "room",
        "chess doesn't start with the room's set on the room's board")
    Check(a.ns.GameOption("billiards", "balls") == "table" and a.ns.GameOption("billiards", "deck") == "room",
        "billiards doesn't start with the table's balls on the room's table")
    Check(a.ns.LobbyRoomKey() == "lounge", "the lobby doesn't start in the Lounge")
    Check(a.ns.GameMode("darts") == "cricket" and a.ns.GameMode("darts", "501") == "501", "darts doesn't default to Cricket")
    Check(a.ns.GameMode("holdem") == "cash", "a game without a default mode lost its first one")

    a.ns.SetGameOption("darts", "room", "terrace")
    a.ns.tables.CreatePractice("darts", "easy")
    Run(1)
    Check(a.ns.tables.Mine().mode == "cricket", "a new darts table isn't Cricket")
    Check(RoomUses(a, "board%-arcane$"), "the Celestial room doesn't hang the Celestial dartboard")
    a.ns.tables.Leave()
    Run(1)
    a.ns.SetGameOption("chess", "room", "terrace")
    a.ns.tables.CreatePractice("chess", "easy")
    Run(1)
    Check(RoomUses(a, "board%-starlight$"), "the Celestial room doesn't lay the starlight board")
end)

Test("holdem: each room brings its own table and deck, the felt is masked, and Plain brings back the old look", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    a.ns.tables.CreatePractice("holdem", "normal", "cash", nil, 2)
    Run(1)
    local board = HBoard(a)
    local rooms = { cardroom = { "classic", "room%-damask$" }, lounge = { "mali", "room%-tufted$" },
        tavern = { "tavern", "room%-planks$" }, felden = { "fel", "room%-stone$" }, terrace = { "frost", "room%-sky$" } }
    for room, own in pairs(rooms) do
        local deck, pattern = own[1], own[2]
        a.ns.SetGameOption("holdem", "room", room)
        Run(0.3)
        Check(board.room.shown and RoomUses(a, pattern), room .. " didn't show")
        Check(RoomUses(a, "chips%-" .. deck .. "$"), room .. " didn't bring its own deck")
        Check(not board.felt.surround[1].shown and not board.maliFill.shown, room .. ": the old corners still show")
        Check(board.felt.felt.masks and board.felt.felt.masks[1] == board.felt.mask, "the felt isn't masked")
        Check(board.felt.print.shown and board.felt.print.vertex[4] == (a.ns.cards.Deck(deck).printAlpha or 0.2),
            room .. ": its table's print isn't there")
        if room == "terrace" then Check(RoomUses(a, "room%-stars$"), "the Celestial room has no stars") end
    end
    a.ns.SetGameOption("holdem", "room", "tavern")
    a.ns.SetGameOption("holdem", "deck", "mali")
    a.ns.SetGameOption("holdem", "table", "fel")
    Run(0.3)
    Check(RoomUses(a, "room%-planks$") and not RoomUses(a, "room%-tufted$") and RoomUses(a, "felstone$")
        and RoomUses(a, "chips%-mali$"), "a picked table and deck didn't go in the room")
    a.ns.SetGameOption("holdem", "table", "room")
    a.ns.SetGameOption("holdem", "deck", "room")
    a.ns.SetGameOption("holdem", "room", "plain")
    Run(0.3)
    Check(not board.room.shown and board.felt.surround[1].shown and board.maliFill.shown, "Plain didn't bring back the old look")
    Check(RoomUses(a, "felt%-green$") and RoomUses(a, "chips%-classic$"), "with no room, the table and deck aren't the Card Room's")
    a.ns.SetGameOption("holdem", "room", "lounge")
    Run(0.3)
    local glow = board.room.oval
    local seen = {}
    for _ = 1, 20 do
        Run(0.05)
        seen[string.format("%.3f", glow.vertex[4])] = true
    end
    local count = 0
    for _ in pairs(seen) do count = count + 1 end
    Check(count > 3, "the lounge's glow under the table doesn't breathe")
    Check(not board.room.lamps[1].halo.shown and not board.room.lamps[2].halo.shown, "the wall lamps still light the card room")
end)

-- How many different strengths a light shows over a second.
local function Strengths(texture)
    local seen, count = {}, 0
    for _ = 1, 20 do
        Run(0.05)
        local key = string.format("%.3f", texture.vertex[4])
        if not seen[key] then seen[key], count = true, count + 1 end
    end
    return count
end

Test("logs: a long entry wraps onto the next line instead of being cut, colours and all", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    local function Plain(text)
        return (text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
    end
    local function Measure(log)
        log.measure.GetStringWidth = function(self) return #Plain(self.text or "") * 6 end
    end
    local long = "|cff66ccffIthrasgrimva|r is on two fouls: one more loses the rack, and that's that"
    local boards = {}
    a.ns.tables.CreatePractice("billiards", "normal", "eight", nil, 1)
    Run(1)
    boards.billiards = { a.env.MaliGuildGamesGamebilliards.board, 290 }
    a.ns.tables.Leave()
    Run(1)
    a.ns.tables.CreatePractice("spades", "normal", "solo", nil, 1)
    Run(1)
    boards.spades = { a.env.MaliGuildGamesGamespades.board, 188 }
    a.ns.tables.Leave()
    Run(1)
    a.ns.tables.CreatePractice("holdem", "normal", "cash", nil, 5)
    Run(1)
    boards.holdem = { HBoard(a), 250 }
    for name, entry in pairs(boards) do
        local board, width = entry[1], entry[2]
        Measure(board.log)
        local history = board.history or board.log.history
        for i = #history, 1, -1 do history[i] = nil end
        history[1] = "Jester missed"
        history[2] = long
        board:PaintLog()
        local lines = board.log.lines
        local texts = {}
        for i, line in ipairs(lines) do
            texts[i] = line.text or ""
            Check(#Plain(texts[i]) * 6 <= width, name .. ": a log line is wider than the log: " .. texts[i])
        end
        local first
        for i, text in ipairs(texts) do
            if text == "Jester missed" then first = i + 1 end
        end
        Check(first and first < #lines, name .. ": the older entry isn't above the long one")
        local words = {}
        for i = first or #lines, #lines do words[#words + 1] = (Plain(texts[i]):gsub("^%s+", "")) end
        local joined = table.concat(words, " ")
        Check(joined == Plain(long), name .. ": the long entry lost words: " .. joined)
        Check(texts[first or 1]:find("^|cff66ccffIthrasgrimva|r"), name .. ": the name lost its colour")
        for i = (first or #lines) + 1, #lines do
            Check(texts[i]:find("^   %S"), name .. ": a carried-on line isn't indented: " .. texts[i])
        end
    end
    local measure = boards.holdem[1].log.measure
    local parts = a.ns.tablekit.Wrap(measure, "|cff66ccffJester sank their|r ball: turn over", 70)
    Check(parts[1]:find("|r$") and parts[2]:find("^   |cff66ccff"), "a colour across the break isn't carried on: "
        .. table.concat(parts, " / "))
end)

Test("chess: the last move glows in its board's own colour, stronger where the piece landed", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    a.ns.tables.CreatePractice("chess", "normal")
    Run(1)
    local board = a.env.MaliGuildGamesGamechess.board
    a.ns.SetGameOption("chess", "look", "modern")
    a.ns.SetGameOption("chess", "room", "felden")
    a.ns.SetGameOption("chess", "surface", "room")
    a.ns.match.Play("e2e4")
    Run(1)
    local function Lit()
        local list = {}
        for _, cell in ipairs(board.cells) do
            if cell.tint.shown then list[#list + 1] = cell end
        end
        return list
    end
    local lit = Lit()
    Check(#lit == 2, "the last move isn't lit on exactly two squares")
    local to = (lit[1].model.shown or lit[1].piece.shown) and lit[1] or lit[2]
    local from = to == lit[1] and lit[2] or lit[1]
    Check(to ~= from and not (from.model.shown or from.piece.shown), "the squares aren't the move's: one empty, one landed on")
    Check(tostring(to.tint.texture):find("last%-move$"), "the highlight isn't the glow")
    Check(to.tint.vertex[2] > 0.8 and to.tint.vertex[1] < 0.5, "the fel slate's highlight isn't green")
    Check(to.tint.vertex[4] == 1 and from.tint.vertex[4] < 0.7, "the landing square isn't the stronger one")
    a.ns.SetGameOption("chess", "surface", "inlay")
    Run(0.2)
    Check(to.tint.vertex[1] == 1 and to.tint.vertex[3] < 0.3, "the wood inlay's highlight isn't orange")
    a.ns.SetGameOption("chess", "look", "classic")
    Run(0.2)
    Check(to.tint.shown and to.tint.vertex[1] == 1 and to.tint.vertex[2] == 1 and to.tint.vertex[4] == 1,
        "the Classic highlight keeps the Modern tint")
    a.ns.SetGameOption("chess", "lastMove", false)
    Run(0.2)
    Check(#Lit() == 0, "the highlight shows with it turned off")
end)

Test("themes: the five rooms go by the same names in every game's lists", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    local NAMES = { "Card Room", "Lounge", "Tavern", "Eldritch", "Celestial" }
    local cards = a.ns.cards
    local function Names(list, from)
        local out = {}
        for i = from or 1, #list do out[#out + 1] = list[i][2] end
        return out
    end
    Check(table.concat(Names(cards.RoomList()), ",") == table.concat(NAMES, ","), "rooms: "
        .. table.concat(Names(cards.RoomList()), ","))
    Check(table.concat(Names(cards.DeckChoices()), ",") == table.concat(NAMES, ","), "decks: "
        .. table.concat(Names(cards.DeckChoices()), ","))
    local function Option(game, key)
        for _, option in ipairs(a.ns.games[game].options) do
            if option.key == key then return option.choices end
        end
    end
    -- Each room's own table, deck, chess board and dartboard come first, in room order, named for the room.
    for _, list in ipairs({ { "holdem", "table" }, { "holdem", "deck" }, { "spades", "table" }, { "spades", "deck" },
        { "chess", "surface" }, { "darts", "board" } }) do
        local choices = Option(list[1], list[2])
        Check(choices, list[1] .. " has no " .. list[2] .. " option")
        for i, name in ipairs(NAMES) do
            local entry = choices and choices[i + 1]
            Check(entry and entry[2]:find(name, 1, true) == 1, list[1] .. " " .. list[2] .. " " .. i .. ": "
                .. tostring(entry and entry[2]))
        end
    end
    for _, game in ipairs({ "billiards" }) do
        local tables = Option(game, "deck")
        for i, name in ipairs(NAMES) do
            Check(tables[i + 1] and tables[i + 1][2] == name, game .. " table " .. i .. ": " .. tostring(tables[i + 1] and tables[i + 1][2]))
        end
    end
end)

Test("fonts: the cards' and buttons' own font is pushed through again when a window first opens", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    a.ns.ToggleLobby()
    Run(0.5)
    local lobby = a.ns.lobbyWindow
    local label = lobby.listButton.label
    Check(tostring(label.font):find("Poppins"), "the List button isn't in Poppins: " .. tostring(label.font))
    local fonts = {}
    local set = label.SetFont
    label.SetFont = function(self, file, height, flags)
        fonts[#fonts + 1] = file
        return set(self, file, height, flags)
    end
    a.ns.style.RefreshFonts(true)
    Check(#fonts == 2 and not fonts[1]:find("Poppins") and fonts[2]:find("Poppins"),
        "the label wasn't pushed through the game font and back: " .. table.concat(fonts, ", "))
    local fellBack, setObject = false, label.SetFontObject
    label.SetFont = function() return false end
    label.SetFontObject = function() fellBack = true end
    a.ns.style.RefreshFonts(true)
    Check(fellBack, "a font that won't load leaves the text with none")
    label.SetFont, label.SetFontObject = set, setObject
    a.ns.style.RefreshFonts(true)
    Check(tostring(label.font):find("Poppins"), "the font didn't come back once it loads")
    fonts = {}
    label.SetFont = function(self, file, height, flags)
        fonts[#fonts + 1] = file
        return set(self, file, height, flags)
    end
    a.ns.style.RefreshFonts()
    Check(#fonts == 0, "an ordinary refresh pushes every font again")
    label.SetFont = set
    a:Slash("debug fonts")
    Check(a:Said("Checked %d+ texts, %d+ not drawing"), "debug fonts didn't report")
end)

Test("lighting: each room's lights move its own way", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    a.ns.tables.CreatePractice("chess", "normal")
    Run(1)
    local room = a.env.MaliGuildGamesGamechess.board.room
    for key, moving in pairs({ cardroom = false, lounge = true, tavern = true, felden = true }) do
        a.ns.SetGameOption("chess", "room", key)
        Run(0.3)
        Check((Strengths(room.lamps[1].halo) > 3) == moving, key .. (moving and "'s lamps hold still" or "'s lamps move"))
    end
    a.ns.tables.Leave()
    Run(1)
    -- Card tables: light from under the oval table instead of wall lamps, hollow
    -- over the felt, breathing where the room breathes and steady in the Tavern.
    for _, game in ipairs({ "holdem", "spades" }) do
        if game == "holdem" then
            a.ns.tables.CreatePractice("holdem", "normal", "cash", nil, 5)
        else
            a.ns.tables.CreatePractice("spades", "normal", "solo", nil, 1)
        end
        Run(1)
        local board = game == "holdem" and HBoard(a) or a.env.MaliGuildGamesGamespades.board
        local cardRoom = board.room
        for key, moving in pairs({ cardroom = false, lounge = true, tavern = false, felden = true, terrace = false }) do
            a.ns.SetGameOption(game, "room", key)
            Run(0.3)
            Check(cardRoom.oval.shown and cardRoom.oval.blend == "ADD" and cardRoom.underAlpha <= 0.35 + 1e-6,
                game .. " " .. key .. ": no glow under the table, or it's the old bright one")
            Check(tostring(cardRoom.oval.texture):find("room%-oval%-" .. (game == "holdem" and "holdem" or "cards")),
                game .. ": the glow isn't drawn for this table")
            Check(not cardRoom.lamps[1].halo.shown and not cardRoom.under[1].shown, game .. " " .. key .. ": wall lamps or a square glow")
            Check((Strengths(cardRoom.oval) > 3) == moving, game .. " " .. key .. (moving and ": the glow holds still" or ": the glow moves"))
        end
        a.ns.tables.Leave()
        Run(1)
    end
end)

Test("lighting: billiards and chess light their play from above and below, inside the room", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    a.ns.tables.CreatePractice("billiards", "normal", "eight", nil, 1)
    Run(1)
    local board = a.env.MaliGuildGamesGamebilliards.board
    local room = board.room
    local function Inside(piece)
        local p1, p2 = piece.points[1], piece.points[2]
        return p1[4] >= -room.reach[1] - 0.01 and -p1[5] >= -room.reach[2] - 0.01
            and p2[4] <= room.w + room.reach[3] + 0.01 and -p2[5] <= room.h + room.reach[4] + 0.01
    end
    for _, key in ipairs({ "lounge", "tavern", "felden", "cardroom", "terrace" }) do
        a.ns.SetGameOption("billiards", "room", key)
        Run(0.3)
        Check(not room.lamps[1].halo.shown and not room.lamps[2].halo.shown and not room.haze.shown,
            key .. ": the room's lamps or haze light the floor under the table")
        Check(#board.shines == 3 and board.shines[2].shown and board.shines[2].blend == "ADD", key .. ": no lamp over the table")
        for _, piece in ipairs(room.under) do
            Check(not piece.shown or Inside(piece), key .. ": the glow under the table reaches out of the room")
        end
        local p1, p2 = room.under[8].points[1], room.under[8].points[2]
        Check(room.under[8].shown and tostring(room.under[8].texture):find("room%-under$") and room.underAlpha < 0.5
            and -p2[5] + p1[5] <= 100.01 and -p2[5] + p1[5] > 40, key .. ": the glow under the table isn't the soft, close one")
    end
    a.ns.SetGameOption("billiards", "room", "tavern")
    Run(0.3)
    Check(Strengths(room.under[8]) == 1 and Strengths(board.shines[2]) == 1, "the tavern's candles flicker on the table")
    a.ns.SetGameOption("billiards", "room", "felden")
    Run(0.3)
    Check(Strengths(room.under[8]) > 3 and Strengths(board.shines[2]) > 3, "the fel den's table light doesn't breathe")
    a.ns.tables.Leave()
    Run(1)

    a.ns.tables.CreatePractice("chess", "normal")
    Run(1)
    local chessBoard = a.env.MaliGuildGamesGamechess.board
    a.ns.SetGameOption("chess", "look", "modern")
    Run(0.3)
    Check(chessBoard.shine.shown and chessBoard.room.under[8].shown
        and tostring(chessBoard.room.under[8].texture):find("room%-under$") and chessBoard.room.underAlpha < 0.45,
        "the chess board has no lamp, or its glow isn't the soft, close one")
    -- A window that fits the board tightly leaves no room past its edges.
    local chessRoom = chessBoard.room
    chessRoom:Extend(0, 0, 0, 0)
    for _, piece in ipairs(chessRoom.under) do
        if piece.shown then
            local p1, p2 = piece.points[1], piece.points[2]
            Check(p1[4] >= -0.01 and -p1[5] >= -0.01 and p2[4] <= chessRoom.w + 0.01 and -p2[5] <= chessRoom.h + 0.01,
                "the glow under the chess board reaches out of the room")
        end
    end
    Check(chessRoom.under[2].shown and chessRoom.under[8].shown, "the glow above or below the board was cut away")
    for _, key in ipairs({ "cardroom", "lounge", "tavern", "felden", "terrace" }) do
        a.ns.SetGameOption("chess", "room", key)
        Run(0.2)
        Check(chessBoard.room.key == key and chessBoard.shine.shown, key .. ": the chess board isn't lit")
        Check(chessBoard.room.lamps[1].halo.shown == (key ~= "terrace"), key .. ": the lamps are wrong for the room")
    end
    a.ns.SetGameOption("chess", "look", "classic")
    Run(0.3)
    Check(not chessBoard.shine.shown, "the chess lamp still shines on the Classic board")
    a.ns.SetGameOption("chess", "look", "modern")
    Run(0.3)
    Check(chessBoard.shine.shown, "the chess lamp didn't come back with Modern")
end)

Test("holdem: shown cards clear every nameplate, stack and each other", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    a.ns.tables.CreatePractice("holdem", "normal", "cash", nil, 5)
    Run(1)
    local board = HBoard(a)
    local function Box(frame, w, h)
        local p = frame.points[1]
        Check(p[1] == "CENTER" and p[2] == board and p[3] == "TOPLEFT", "not placed from the board's corner")
        local x, y = p[4], -p[5]
        w, h = w or frame.w, h or frame.h
        return { x - w / 2, y - h / 2, x + w / 2, y + h / 2 }
    end
    local function Hit(r, q)
        return r[1] < q[3] and q[1] < r[3] and r[2] < q[4] and q[2] < r[4]
    end
    local shown, solid = {}, {}
    for pos = 0, 5 do
        local seat = board.seats[pos]
        solid[#solid + 1] = { Box(seat.plate), "plate " .. pos }
        if pos ~= 0 then solid[#solid + 1] = { Box(seat.stack, 52, 32), "stack " .. pos } end
        if pos ~= 0 then
            for k = 1, 2 do
                local card = seat.shown[k]
                Check(card.w == 54, "shown cards aren't the bigger size")
                shown[#shown + 1] = { Box(card), "card " .. pos .. "." .. k }
                local plate = Box(seat.plate)
                if pos >= 2 and pos <= 4 then
                    Check(shown[#shown][1][2] >= plate[4], "card " .. pos .. " isn't under its nameplate")
                else
                    Check(shown[#shown][1][4] <= plate[2], "card " .. pos .. " isn't over its nameplate")
                end
            end
        end
    end
    for i, c in ipairs(shown) do
        local r = c[1]
        Check(r[1] >= 0 and r[2] >= 0 and r[3] <= board.w and r[4] <= board.h, c[2] .. " is off the board")
        for j = i + 1, #shown do Check(not Hit(r, shown[j][1]), c[2] .. " overlaps " .. shown[j][2]) end
        for _, s2 in ipairs(solid) do Check(not Hit(r, s2[1]), c[2] .. " overlaps " .. s2[2]) end
    end
    local top = board.seats[3]
    local cardBottom = Box(top.shown[1])[4]
    local betTop = -top.bet.points[1][5]
    Check(betTop - cardBottom >= 12, "the top seat's floats would start on its shown cards")
end)

Test("holdem: every room's lights stay inside the room", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    a.ns.tables.CreatePractice("holdem", "normal", "cash", nil, 2)
    Run(1)
    local room = HBoard(a).room
    local w, h = room.w, room.h
    for _, key in ipairs({ "cardroom", "lounge", "tavern", "felden", "terrace" }) do
        a.ns.SetGameOption("holdem", "room", key)
        Run(0.3)
        local lit = 0
        for _, light in ipairs(room.lights) do
            if light.shown then
                lit = lit + 1
                local tl, br = light.points[1], light.points[2]
                Check(tl and br and tl[1] == "TOPLEFT" and br[1] == "BOTTOMRIGHT", key .. ": a light isn't fitted")
                local l, t, r, b = tl[4], -tl[5], br[4], -br[5]
                local reach = room.reach
                Check(l >= -reach[1] and t >= -reach[2] and r <= w + reach[3] + 0.01 and b <= h + reach[4] + 0.01
                    and l < r and t < b,
                    key .. ": a light reaches outside the room")
                local c = light.coords or { 0, 1, 0, 1 }
                for i = 1, 4 do Check(c[i] >= -1e-9 and c[i] <= 1 + 1e-9, key .. ": a light's picture is cut wrong") end
            end
        end
        Check(lit >= 2 and room.oval.shown, key .. " has no light")
    end
    room:Extend(0, 0, 0, 0)
    room:Apply("lounge")
    local p1, p2 = room.oval.points[1], room.oval.points[2]
    Check(p1[4] >= 0 and -p1[5] >= 0 and p2[4] <= w + 0.01 and -p2[5] <= h + 0.01, "the oval's glow spills out of a tight room")
end)

Test("cards: the room comes first, the table and deck follow it, old picks fall back, and the lobby's table follows", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    local cards = a.ns.cards
    local function Chosen(id)
        local room, look, felt, deck = cards.Chosen(id)
        return table.concat({ tostring(room), tostring(look), tostring(felt), tostring(deck) }, " ")
    end
    Check(Chosen("hearts") == "terrace frost starfield frost", "Hearts doesn't start in Celestial: " .. Chosen("hearts"))
    -- An old "Match the deck" room, or a room that's gone, falls back to the game's own.
    a.ns.SetGameOption("spades", "room", "deck")
    Check(Chosen("spades") == "tavern tavern ebony tavern", "an old room didn't fall back: " .. Chosen("spades"))
    a.ns.SetGameOption("spades", "room", "gone")
    Check(Chosen("spades") == "tavern tavern ebony tavern", "a missing room didn't fall back: " .. Chosen("spades"))
    a.ns.SetGameOption("spades", "room", "plain")
    Check(Chosen("spades") == "plain classic felt-green classic", "Plain doesn't match the Card Room: " .. Chosen("spades"))
    -- A plain felt keeps the room's own table; anything else that isn't a table matches the room.
    a.ns.SetGameOption("spades", "room", "lounge")
    a.ns.SetGameOption("spades", "table", "felt-crimson")
    Check(Chosen("spades") == "lounge mali felt-crimson mali", "a plain felt lost the Lounge's table: " .. Chosen("spades"))
    for _, stale in ipairs({ "ebony", "deck", "gone" }) do
        a.ns.SetGameOption("spades", "table", stale)
        a.ns.SetGameOption("spades", "deck", stale)
        Check(Chosen("spades") == "lounge mali lounge-velvet mali", stale .. " should match the room: " .. Chosen("spades"))
    end
    local tables = {}
    for _, choice in ipairs(cards.TableChoices()) do tables[#tables + 1] = choice[1] end
    Check(table.concat(tables, ",") == "room,classic,mali,tavern,fel,frost,felt-violet,felt-crimson,felt-blue",
        "the tables aren't Match the room, the five rooms' and the plain felts: " .. table.concat(tables, ","))
    local rooms = {}
    for _, choice in ipairs(cards.RoomChoices()) do rooms[#rooms + 1] = choice[1] end
    Check(table.concat(rooms, ",") == "cardroom,lounge,tavern,felden,terrace,plain", "rooms: " .. table.concat(rooms, ","))

    -- At the table: the Lounge's table and a Celestial deck on it.
    a.ns.SetGameOption("spades", "table", "room")
    a.ns.SetGameOption("spades", "deck", "frost")
    a.ns.tables.CreatePractice("spades", "normal", "solo", nil, 1)
    Run(2)
    local board = a.env.MaliGuildGamesGamespades.board
    Check(RoomUses(a, "room%-tufted$") and RoomUses(a, "rail%-mali$") and RoomUses(a, "lounge%-velvet$"),
        "Spades isn't at the Lounge's table")
    local dealt = 0
    for _, card in ipairs(board.hand) do
        if card:IsShown() then
            dealt = dealt + 1
            Check(card.deckKey == "frost", "a card in your hand isn't from the Celestial deck: " .. tostring(card.deckKey))
        end
    end
    Check(dealt > 0, "no cards in your hand")
    a.ns.SetGameOption("spades", "table", "tavern")
    Run(0.3)
    Check(RoomUses(a, "room%-tufted$") and RoomUses(a, "ebony$") and not RoomUses(a, "rail%-mali$"),
        "the Tavern's table didn't go in the Lounge")

    -- The lobby draws the same table.
    local mini = a.ns.lobbyRoom.Build("cards", a.env.UIParent)
    mini:Paint({ game = "spades" })
    Check(mini.felt.rail[1].art == "rail" and tostring(mini.felt.felt.texture):find("ebony$"),
        "the lobby's little table isn't the Tavern's")
    a.ns.SetGameOption("spades", "table", "room")
    mini:Paint({ game = "spades" })
    Check(mini.felt.rail[1].art == "rail-mali" and tostring(mini.felt.felt.texture):find("lounge%-velvet$"),
        "the lobby's little table didn't go back to the Lounge's")
end)

Test("holdem: without masks the table keeps the old look and no room", function()
    local create = frameMethods.CreateMaskTexture
    frameMethods.CreateMaskTexture = function() return nil end
    local ok, err = pcall(function()
        local a = Client("Mali Gnosis")
        a:Login()
        Run(3)
        a.ns.tables.CreatePractice("holdem", "normal", "cash", nil, 2)
        Run(1)
        local board = HBoard(a)
        Check(board.felt.mask == nil, "a mask was made anyway")
        Check(not board.room.shown and board.felt.surround[1].shown, "a room showed without a mask")
        Check(board.felt.print.shown, "the print should still show")
    end)
    frameMethods.CreateMaskTexture = create
    if not ok then error(err, 0) end
end)

Test("holdem: the letter in each ring sits dead centre", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    a.ns.tables.CreatePractice("holdem", "normal", "cash", nil, 2)
    Run(1)
    local board = HBoard(a)
    local checked = 0
    for pos = 0, 5 do
        local plate = board.seats[pos].plate
        if plate.shown then
            local point = plate.letter.points and plate.letter.points[1]
            Check(point and point[1] == "CENTER" and point[2] == plate.ring, "the letter isn't anchored on the ring")
            local letter = plate.letter.text
            local nudge = letter == "J" and 0.025 * 14 or (letter == "M" and 0 or nil)
            if nudge then
                Check(math.abs(point[4] - nudge) < 0.001 and math.abs(point[5] + 0.7) < 0.001,
                    string.format("%s sits at %.2f, %.2f", letter, point[4], point[5]))
                checked = checked + 1
            end
        end
    end
    Check(checked >= 2, "checked only " .. checked .. " letters")
end)

local function VoiceKits(client)
    local kits = {}
    for emote, races in pairs(client.ns.voiceKits) do
        for race, pair in pairs(races) do
            kits[pair[1]] = { emote, race, 0 }
            kits[pair[2]] = { emote, race, 1 }
        end
    end
    return kits
end

Test("voices: each race and sex has its line, and your own comes from the game", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(2)
    local ns = a.ns
    Check(ns.VoiceKit("thank", 7, 1) == 6120 and ns.VoiceKit("thank", 7, 0) == 6129, "gnome thanks")
    Check(ns.VoiceKit("sigh", 1, 0) == 7914 and ns.VoiceKit("charge", 8, 1) == 2864, "human sigh, troll charge")
    Check(ns.VoiceKit("cheer", 95, 1) == 356821, "the newer races")
    Check(ns.VoiceKit("thank", 42, 0) == nil and ns.VoiceKit("dance", 1, 0) == nil, "made-up voices")
    for _, emote in ipairs({ "thank", "charge", "sigh", "cheer", "laugh", "rasp", "hello", "bye", "yawn", "congratulate",
        "nod", "no", "cry", "train" }) do
        for race = 1, 8 do
            Check(ns.VoiceKit(emote, race, 0) and ns.VoiceKit(emote, race, 1), emote .. " is missing for race " .. race)
        end
    end
    a.race, a.sex = 7, 3
    local race, sex = ns.MyVoice()
    Check(race == 7 and sex == 1, "a female gnome reads as " .. tostring(race) .. ", " .. tostring(sex))
    a.sex = 2
    race, sex = ns.MyVoice()
    Check(sex == 0, "a male reads as " .. tostring(sex))
end)

Test("holdem: character voices speak at the big moments, one at a time, and only when asked", function()
    local a = Client("Mali Gnosis")
    a.race, a.sex = 7, 3
    a:Login()
    Run(3)
    math.randomseed(8)
    a.ns.tables.CreatePractice("holdem", "normal", "cash", { chips = "1000", blinds = "10" }, 3)
    local board = HBoard(a)
    local kits = VoiceKits(a)
    Check(a.ns.GameOption("holdem", "voices") == true, "voices should be on by default")
    local function Voices()
        local list = {}
        for _, entry in ipairs(a.voiceLog or {}) do
            if kits[entry.id] then list[#list + 1] = { kit = kits[entry.id], at = entry.at } end
        end
        return list
    end
    Run(4)
    local hellos = 0
    for _, v in ipairs(Voices()) do if v.kit[1] == "hello" then hellos = hellos + 1 end end
    Check(hellos == 3, "the three Jesters didn't each say hello as the table opened: " .. hellos)
    a.ns.SetGameOption("holdem", "voices", false)
    a.voiceLog = {}
    for _ = 1, 400 do
        if a:Visible(board.fold) then board.presets[3]:Click() board.raise:Click() end
        Run(0.1)
    end
    Check(#Voices() == 0, "voices played while the option was off")
    a.ns.SetGameOption("holdem", "voices", true)
    a.ns.tables.Leave()
    Run(2)
    a.ns.tables.CreatePractice("holdem", "normal", "cash", { chips = "1000", blinds = "50" }, 2)
    a.voiceLog = {}
    local done
    local heard, quiet, settled = 0, 0, board.settled
    for _ = 1, 8000 do
        local state = a.ns.match.Current().state
        if state.result then done = state.result break end
        if a:Visible(board.fold) then
            board.presets[3]:Click()
            if a:Visible(board.raise) and board.raise.enabled ~= false then board.raise:Click() else board.call:Click() end
        end
        Run(0.1)
        local list = Voices()
        for i = heard + 1, #list do
            local emote = list[i].kit[1]
            if emote == "laugh" or emote == "rasp" then
                Check(next(board.aggro) ~= nil, "a pot of only the blinds got a " .. emote)
            end
        end
        heard = #list
        if board.settled ~= settled then
            settled = board.settled
            local last = a.ns.match.Current().state.last
            if last and not last.show and next(board.aggro) == nil then quiet = quiet + 1 end
        end
    end
    Run(4)
    local seen, last = {}, nil
    for _, v in ipairs(Voices()) do
        seen[v.kit[1]] = (seen[v.kit[1]] or 0) + 1
        if last then
            Check(v.at - last >= 1.29, string.format("two voices %.2f s apart", v.at - last))
        end
        last = v.at
    end
    Check((seen.charge or 0) > 0 and (seen.sigh or 0) > 0, "no all-in or knockout voices")
    Check((seen.thank or 0) + (seen.sigh or 0) > 0, "nobody spoke at the end of a hand")
    Check(done and (seen.cheer or 0) == 1, "the champion didn't cheer once")
    Check((seen.laugh or 0) + (seen.rasp or 0) > 0, "nobody laughed or blew a raspberry after a steal")
    Check(quiet > 0, "never saw a pot of only the blinds, so the quiet rule wasn't tried")
    local mine = false
    for _, v in ipairs(Voices()) do
        if v.kit[2] == 7 and v.kit[3] == 1 then mine = true end
    end
    Check(mine, "never heard my own gnome voice")
    -- Two all-ins in a row: the second waits its turn, so it's skipped.
    a.ns.tables.Leave()
    Run(2)
    a.ns.tables.CreatePractice("holdem", "normal", "cash", { chips = "1000", blinds = "10" }, 3)
    Run(7)
    local match = a.ns.match.Current()
    local state, me = match.state, a.ns.match.MySeat()
    a.voiceLog = {}
    for _, s in ipairs({ me % state.seats + 1, (me + 1) % state.seats + 1 }) do
        state.action = { seat = s, kind = "allin", amount = 500 }
        board:Update(state, me, false, nil)
    end
    Check(#Voices() == 1, "two all-ins straight after each other both spoke: " .. #Voices())
    Run(3.1)
    state.action = { seat = me, kind = "allin", amount = 900 }
    board:Update(state, me, false, nil)
    Check(#Voices() == 2, "an all-in after the gap stayed quiet")
    a.ns.SetSoundsOn(false)
    a.ns.tables.Leave()
    Run(2)
    a.ns.tables.CreatePractice("holdem", "normal", "cash", { chips = "1000", blinds = "10" }, 3)
    a.voiceLog = {}
    for _ = 1, 600 do
        if a:Visible(board.fold) then board.presets[3]:Click() board.raise:Click() end
        Run(0.1)
    end
    Check(#Voices() == 0, "voices played with game sounds off")
end)

Test("holdem guild table: each player's race and sex reach the others", function()
    local clients = HoldemTable({ "Mali Gnosis", "Ithras Grimvalor", "Cara Wynd" })
    local a, b, c = clients[1], clients[2], clients[3]
    a.race, a.sex = 7, 3
    b.race, b.sex = 8, 2
    c.race = false
    -- Each player sends again when something they share changes.
    for _, client in ipairs(clients) do client.ns.SetGameOption("holdem", "coach", false) end
    Run(3)
    for _, client in ipairs(clients) do client.ns.SetGameOption("holdem", "coach", true) end
    Run(3)
    local H = a.ns.games.holdem
    local t = a.ns.tables.Mine()
    local function SeatOf(name)
        for s, seated in ipairs(t.seats) do if seated == name then return s end end
    end
    local race, sex = H.SeatVoice(t, SeatOf("Ithras Grimvalor"))
    Check(race == 8 and sex == 0, "Ithras should be a troll man, got " .. tostring(race) .. ", " .. tostring(sex))
    race, sex = H.SeatVoice(t, SeatOf("Mali Gnosis"))
    Check(race == 7 and sex == 1, "my own voice")
    Check(H.SeatVoice(t, SeatOf("Cara Wynd")) == nil, "a player who sent no race still got a voice")
    local tb = b.ns.tables.Where(b.ns.player)
    race, sex = b.ns.games.holdem.SeatVoice(tb, SeatOf("Mali Gnosis"))
    Check(race == 7 and sex == 1, "Ithras hears Mali as " .. tostring(race) .. ", " .. tostring(sex))
end)

Test("holdem: floating words are letter pictures that can sit between pixels", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    a.ns.tables.CreatePractice("holdem", "normal", "cash", nil, 2)
    Run(1)
    local board = HBoard(a)
    local glyphs = a.ns.glyphs[18]
    local glide = a.ns.cards.Glide(board)
    Check(glide:SetText("Jinx raises to 1,240", 18), "plain words weren't drawn as letters")
    local width = 0
    for ch in ("Jinx raises to 1,240"):gmatch(".") do width = width + glyphs.letters[ch][4] * 18 / glyphs.drawn end
    Check(math.abs(glide.w - width) < 0.01 and glide.h == 18, string.format("the words are %.2f wide, should be %.2f", glide.w, width))
    Check(glide.count == 20, "letter count " .. tostring(glide.count))
    for i = 1, glide.count do
        local letter = glide.letters[i]
        Check(letter.snap == false, "letter " .. i .. " still snaps to whole pixels")
        Check(letter.texture:find("glyphs%-18$"), "letter " .. i .. " uses " .. tostring(letter.texture))
    end
    local x1 = glide.letters[2].points[1][4]
    Check(math.abs(x1 - (glyphs.letters["J"][4] - glyphs.pad) * 18 / glyphs.drawn) < 0.001, "the second letter is out of place")
    Check(glide:SetText("Zoë wins", 24) and glide.letters[3].texture:find("glyphs%-24$"), "accented names or the big size")
    Check(glide:SetText("Ok", 18) and glide.letters[3] and not glide.letters[3].shown, "leftover letters still show")
    Check(not glide:SetText("Ŝam calls", 18), "a letter the sheets lack was accepted")
    Check(not glide:SetText("Hi", 30), "a size without a sheet was accepted")
    -- A float uses the letters, and falls back to ordinary text for a name it can't spell.
    local match = a.ns.match.Current()
    local state, mine = match.state, a.ns.match.MySeat()
    local seat = mine % state.seats + 1
    state.action = { seat = seat, kind = "bet", amount = 40 }
    board:Update(state, mine, false, nil)
    local float = board.floats[#board.floats]
    Check(float and float.text == float.glide and float.glide.shown and not float.plain.shown, "the float isn't made of letters")
    local before = float.glide.points[1][5]
    Run(0.3)
    local after = float.glide.points[1][5]
    Check(after > before and math.floor(after) ~= after, string.format("the float didn't glide: %.3f to %.3f", before, after))
end)

Test("windows never grow past the screen, and /mgg reset puts them back", function()
    local a = Client("Mali Gnosis")
    a.env.UIParent.w, a.env.UIParent.h = 1000, 700
    a.env.MaliGuildGamesCharDB = { sizes = { ["game-holdem"] = { 3000, 2400 } }, gamePoints = { holdem = { "TOPLEFT", "TOPLEFT", 0, 0 } },
        lobbyPoint = { "CENTER", "CENTER", 10, 10 } }
    a:Login()
    Run(3)
    a.ns.tables.CreatePractice("holdem", "normal", "cash", nil, 2)
    Run(2)
    local window = a.env.MaliGuildGamesGameholdem
    Check(window.shown, "the game window didn't open")
    Check(window:GetWidth() <= 980 and window:GetHeight() <= 680,
        string.format("the window is %d by %d on a 1000 by 700 screen", window:GetWidth(), window:GetHeight()))
    a.env.SlashCmdList.MALIGUILDGAMES("reset")
    local db = a.ns.charDB
    Check(db.sizes == nil and db.gamePoints == nil and db.lobbyPoint == nil and db.tablePoint == nil, "reset left a saved size or place")
end)

Test("secret answers from the game are never tested as true or false", function()
    local a = Client("Mali Gnosis")
    local secret = setmetatable({}, { __tostring = function() return "<secret>" end })
    a.env.issecretvalue = function(value) return value == secret end
    a:Login()
    Run(3)
    Check(a.ns.MyStatus() == "here", "not away to start")
    a.afk = true
    Check(a.ns.MyStatus() == "away", "away didn't show")
    a.afk = secret
    Check(a.ns.MyStatus() == "away", "a secret answer was used instead of the last known one")
    a.afk = false
    Check(a.ns.MyStatus() == "here", "back from away didn't show")
    a.afk = secret
    Check(a.ns.MyStatus() == "here", "a secret answer was used instead of the last known one")
end)

-- The crown sits on the dealer's plate alone while a game is on.
local function CrownOnDealer(client, board, state)
    local crowned = {}
    for _, seat in pairs(board.seats) do
        if client:Visible(seat.seatIndex and seat.plate.crown) then crowned[#crowned + 1] = seat.seatIndex end
    end
    if state.result or state.hand == 0 then return #crowned == 0 end
    return #crowned == 1 and crowned[1] == state.dealer and board.seats[0].plate.dealer == nil
end

-- Spades -------------------------------------------------------------------------

local function SBoard(client)
    local window = client.env.MaliGuildGamesGamespades
    return window and window.board
end

-- Takes this client's turn through its own board, the way Jester would play it.
local function SpadesTurn(client)
    local board, match = SBoard(client), client.ns.match.Current()
    if not board or not match or match.result then return false end
    local S = client.ns.games.spades
    local state, mine = match.state, client.ns.match.MySeat()
    if not mine or S.Turn(state) ~= mine or state.jester[state.turn] then return false end
    if board.canLook then
        board.hand[1].scripts.OnMouseUp(board.hand[1])
        return true
    end
    local move = S.Choose(state, mine, "normal")
    if client:Visible(board.bids) then
        for _, button in pairs(board.bids.buttons) do
            if button.move == move then
                button:Click()
                return true
            end
        end
    elseif state.phase == "play" and move then
        for _, card in ipairs(board.hand) do
            if card.code == move:sub(2) and client:Visible(card) then
                card.scripts.OnMouseUp(card)
                return true
            end
        end
    end
    return false
end

local function PlaySpades(clients, steps, onStep)
    for _ = 1, steps do
        if clients[1].ns.match.Current().result then break end
        if onStep and onStep() then break end
        for _, client in ipairs(clients) do SpadesTurn(client) end
        Run(0.4)
    end
end

local function SpadesTable(names, watcher, mode, rules)
    local clients = {}
    for i, name in ipairs(names) do clients[i] = Client(name) end
    local w = watcher and Client(watcher)
    for _, client in ipairs(clients) do client:Login() end
    if w then w:Login() end
    Run(10)
    local host = clients[1]
    host.ns.tables.Create("spades", true, true, mode or "solo", rules)
    Run(3)
    local id = host.ns.tables.Mine().id
    for i = 2, #clients do
        Check(clients[i].ns.tables.Sit(id, 0), clients[i].name .. " couldn't sit")
        Run(3)
    end
    if w then
        w.ns.tables.Watch(id)
        Run(3)
    end
    Check(host.ns.tables.Start(), "the table wouldn't start")
    Run(4)
    return clients, w, id
end

local function SpadesSave(client)
    return client.ns.games.spades.Save(client.ns.match.Current().state)
end

Test("spades practice: three Jesters fill the table, and a hand plays out through the board", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    math.randomseed(41)
    a.ns.tables.CreatePractice("spades", "normal", "solo", nil, 1)
    Run(1)
    local t = a.ns.tables.Mine()
    Check(#t.seats == 4 and a.ns.tables.IsBot(t.seats[4]), "the practice table isn't full of Jesters")
    local S = a.ns.games.spades
    local board = SBoard(a)
    local dimmed, refused, bid = false, false, false
    PlaySpades({ a }, 400, function()
        local state = a.ns.match.Current().state
        if a:Visible(board.bids) then
            bid = true
            Check(not a:Visible(board.bids.blind), "Blind 0 offered at a table without blind nil")
        end
        if state.turn == 1 and state.phase == "play" and #S.Trick(state) > 0 then
            for _, card in ipairs(board.hand) do
                if a:Visible(card) and not card.live then
                    dimmed = dimmed or card.shade.vertex[4] > 0
                    local seq = a.ns.match.Current().seq
                    card.scripts.OnMouseUp(card)
                    refused = refused or a.ns.match.Current().seq == seq
                end
            end
        end
        return state.hand >= 2
    end)
    local state = a.ns.match.Current().state
    Check(bid, "never offered a bid")
    Check(state.hand >= 2, "the first hand never finished")
    Check(dimmed and refused, "cards that can't be played weren't dimmed, or played anyway")
    local total = 0
    for seat = 1, 4 do total = total + math.abs(state.scores[seat]) end
    Check(total > 0, "nobody scored")
    Check(board.score.rows[1].cells[2].text == tostring(state.scores[1]), "the score panel is behind")
end)

Test("spades: the new table window has a House rules tab, only for games with house rules", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    a:Slash("")
    a:Button("New table"):Click()
    local window = a.env.MaliGuildGamesNewTable
    local function Pick(dropdown, label)
        dropdown:Click()
        for _, f in ipairs(a.frames) do
            if f.kind == "Button" and type(f.text) == "table" and f.text.text == label and a:Visible(f) then
                f:Click()
                return
            end
        end
        error("no menu row " .. label)
    end
    Pick(window.game, "Darts")
    Check(not a:Visible(window.tabs), "darts has no house rules but shows tabs")
    Pick(window.game, "Spades")
    Check(a:Visible(window.tabs) and a:Visible(window.open), "no tabs, or the Table tab isn't showing")
    Check(window.mode.shown and window.mode:GetText() ~= nil, "no mode picker")
    window.houseTab:Click()
    local panel = window.housePanels.spades
    Check(a:Visible(panel) and not a:Visible(window.open), "the House rules tab didn't take over")
    Check(#panel.rows == 5 and a:Text("^Two jokers join"), "the house rules or their explanations are missing")
    for _, row in ipairs(panel.rows) do
        if row.rule.key == "jokers" or row.rule.key == "blind" then row:Click() end
    end
    Pick(panel.rows[5], "300")
    window.tableTab:Click()
    Check(a:Visible(window.open), "couldn't go back to the Table tab")
    Check(window.modeLabel.text == "Play as", "the mode isn't labelled for Spades: " .. tostring(window.modeLabel.text))
    Pick(window.mode, "Teams")
    a:Button("Create"):Click()
    Run(1)
    local t = a.ns.tables.Mine()
    Check(t.mode == "partners" and t.rules == "jokers=1,blind=1,target=300", "rules " .. tostring(t.rules))
    Check(a.ns.TableRulesLabel("spades", t.rules):find("Jokers high"), "the table doesn't list its house rules")
end)

Test("spades guild table: cards go privately, Jester's seat moves through the dealer, and hands agree everywhere", function()
    local clients, w = SpadesTable({ "Mali Gnosis", "Ithras Grimvalor", "Cara Wynd" }, "Pell Quickfoot")
    local a, b, c = clients[1], clients[2], clients[3]
    local S = a.ns.games.spades
    local state = a.ns.match.Current().state
    Check(state.hand == 1 and state.jester[4] and not state.jester[2], "seat 4 isn't Jester's")
    Check(a.env.MaliGuildGamesGamespades.title.text:find("Jangles"), "the title leaves out Jester's seat")
    local t = a.ns.tables.Mine()
    Check(a.ns.voices.Of(t, 4) == nil and a.ns.voices.Of(t, 4, true) ~= nil, "Jester's guild seat has no voice")
    for seat, client in ipairs(clients) do
        local mine = client.ns.match.Current().state
        Check(client.ns.games.spades.Hole(mine, seat) == S.Deal(state, seat), client.name .. " doesn't have their own cards")
        for other = 1, 4 do
            if other ~= seat and seat ~= 1 then
                Check(client.ns.games.spades.Hole(mine, other) == nil, client.name .. " can see seat " .. other)
            end
        end
    end
    Check(next(w.ns.charDB.spadesHole or {}) == nil, "the watcher was sent cards")
    Check(not w:Visible(SBoard(w).hand[1]), "the watcher's board shows a hand")
    for _, message in ipairs(a.sent) do
        if message.text:match("^%d+:HOLE") then
            Check(message.chatType == "WHISPER" and message.target ~= "Pell Quickfoot", "cards went somewhere public")
        else
            for seat = 2, 4 do
                Check(not message.text:find(S.Deal(state, seat), 1, true), "a hand went out in public")
            end
        end
    end
    local jesterMoves = 0
    PlaySpades(clients, 600, function()
        local now = a.ns.match.Current().state
        jesterMoves = 0
        for _, m in ipairs(a.sent) do
            if m.text:match(":MOVE:") and m.text:match("\tj4") or m.text:match(":j4[blpr]") then jesterMoves = jesterMoves + 1 end
        end
        return now.hand >= 2
    end)
    Run(5)
    state = a.ns.match.Current().state
    Check(state.hand >= 2 or state.last, "the hand never finished")
    Check(jesterMoves > 0, "the host never moved for Jester's seat")
    for _, client in ipairs({ b, c, w }) do
        Check(SpadesSave(client) == SpadesSave(a), client.name .. " sees a different game")
    end
    for seat = 1, 4 do Check(not state.cheat[seat], "an honest hand looked like a cheat") end
end)

Test("spades guild table: playing off-suit is caught when the hands are shown", function()
    math.randomseed(8)
    local clients = SpadesTable({ "Mali Gnosis", "Ithras Grimvalor", "Cara Wynd" })
    local a, b = clients[1], clients[2]
    local S = b.ns.games.spades
    local cheated = false
    PlaySpades(clients, 900, function()
        local match = b.ns.match.Current()
        local state = match.state
        if not cheated and state.phase == "play" and state.turn == 2 then
            local hand = S.Hand(state, 2) or {}
            local trick = S.Trick(state)
            local rules = S.Rules(state)
            if #trick > 0 then
                for _, card in ipairs(hand) do
                    if not rules:CanPlay(hand, card, trick, state.broken) then
                        cheated = b.ns.match.Play("p" .. card)
                        break
                    end
                end
            end
        end
        local now = a.ns.match.Current().state
        return cheated and now.phase == "deal" and now.last ~= nil
    end)
    Run(3)
    Check(cheated, "Ithras never got the chance to cheat")
    local state = a.ns.match.Current().state
    Check(state.cheat[2], "the host didn't catch the renege")
    Check(clients[3].ns.match.Current().state.cheat[2], "Cara didn't catch it")
    Check(state.last[2].delta < 0, "the renege still scored")
end)

Test("spades guild table: a made-up hand at the end is refused", function()
    local clients = SpadesTable({ "Mali Gnosis", "Ithras Grimvalor" })
    local a, b = clients[1], clients[2]
    local S = a.ns.games.spades
    b.ns.match.Current().game = setmetatable({ Automatic = function() return false end }, { __index = S })
    PlaySpades(clients, 900, function()
        local state = a.ns.match.Current().state
        b.ns.match.Current().game = setmetatable({ Automatic = function() return false end }, { __index = S })
        return state.phase == "show" and state.turn == 2
    end)
    local state = a.ns.match.Current().state
    Check(state.phase == "show" and state.turn == 2, "never got Ithras to the end of the hand")
    local real, salt = S.Hole(b.ns.match.Current().state, 2)
    local mine = S.Hole(state, 1)
    Check(not b.ns.match.Play("r" .. mine .. salt), "Ithras's own addon let a made-up hand through")
    local match = b.ns.match.Current()
    b.ns.net.ToTable(b.ns.tables.Where(b.ns.player), "MOVE",
        { match.tableId, match.gameNumber, match.seq + 1, 2, "r" .. mine .. salt, "0000" })
    Run(2)
    Check(a.ns.match.Current().state.revealed[2] == nil, "the host took a hand that wasn't dealt")
    Check(real ~= mine, "the test hands are the same")
end)

Test("spades guild table: blind nil keeps your cards back until you look", function()
    local clients = SpadesTable({ "Mali Gnosis", "Ithras Grimvalor" }, nil, "solo", { blind = true })
    local a, b = clients[1], clients[2]
    local S = b.ns.games.spades
    for _ = 1, 40 do
        if b.ns.match.Current().state.turn == 2 then break end
        SpadesTurn(a)
        Run(0.5)
    end
    local state = b.ns.match.Current().state
    Check(state.phase == "bid" and state.turn == 2, "never Ithras's bid")
    Check(S.Hole(state, 2) == nil, "the dealer sent Ithras's cards before he looked")
    local board = SBoard(b)
    Check(b:Visible(board.bids) and b:Visible(board.bids.blind), "no Blind 0 choice")
    Check(not board.bids.buttons[3]:IsEnabled(), "could bid a number without looking")
    board.hand[1].scripts.OnMouseUp(board.hand[1])
    Run(3)
    state = b.ns.match.Current().state
    Check(state.looked[2] and S.Hole(state, 2), "looking didn't bring the cards")
    Check(b:Visible(board.bids) and not b:Visible(board.bids.blind) and board.bids.buttons[3]:IsEnabled()
        and board.hand[1].code ~= nil, "the cards or the bids didn't show")
end)

Test("spades table: plates show took / bid and cards left, the score sits lower left, and spades break with a flash", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    math.randomseed(12)
    a.ns.tables.CreatePractice("spades", "normal", "solo")
    local S = a.ns.games.spades
    local board = SBoard(a)
    local flashed, called, checked = false, false, false
    PlaySpades({ a }, 400, function()
        local state = a.ns.match.Current().state
        Check(CrownOnDealer(a, board, state), "the crown isn't on the Spades dealer")
        if board.flash.shown then flashed = true end
        for _, entry in ipairs(board.floatKit.list) do
            if entry.key == "moment" then called = true end
        end
        if state.phase == "play" and #S.Plays(state) > 8 and not checked then
            checked = true
            for _, seat in pairs(board.seats) do
                local s = seat.seatIndex
                local plate = seat.plate
                if state.bids[s] ~= "n" then
                    Check(plate.detail.text == state.taken[s] .. " / " .. state.bids[s], "plate reads " .. tostring(plate.detail.text))
                end
                if seat.pos ~= 0 then
                    local held = 13
                    for _, play in ipairs(S.Plays(state)) do if play.seat == s then held = held - 1 end end
                    Check(plate.back.shown and plate.count.text == tostring(held), "cards left reads " .. tostring(plate.count.text))
                end
                Check(plate.name:GetWidth() + 45 <= 150 - 34 and plate.detail:GetWidth() + 45 <= 150 - 34, "the words run under the card")
            end
            Check(board.score.title.text == "Single to 500", "score title " .. tostring(board.score.title.text))
            Check(board.score.rows[1].cells[1].text == state.taken[1] .. " / " .. tostring(state.bids[1]), "score hand column")
        end
        return state.hand >= 2
    end)
    Check(checked, "never got far enough into a hand")
    Check(flashed, "breaking spades didn't flash")
    Check(called, "breaking spades wasn't called out")
end)

Test("spades: the bid pops up over your plate with Jester's pick, and the score takes the corner of a wide window", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    math.randomseed(4)
    a.ns.tables.CreatePractice("spades", "normal", "solo")
    local S = a.ns.games.spades
    local window = a.env.MaliGuildGamesGamespades
    local board = window.board
    for _ = 1, 40 do
        if a:Visible(board.bids) then break end
        Run(0.5)
    end
    Check(a:Visible(board.bids), "never my bid")
    local state = a.ns.match.Current().state
    local pick = S.Choose(state, 1, "normal")
    local green = 0
    for _, button in pairs(board.bids.buttons) do
        if button.fillColor[2] == 0.4 then
            green = green + 1
            Check(button.move == pick, "the green bid isn't Jester's pick")
        end
    end
    Check(green == 1, "expected one green bid, got " .. green)
    local point = board.bids.points[1]
    Check(point[1] == "BOTTOM" and -point[5] < 472 - 22, "the bid box isn't over my plate")
    for _, button in pairs(board.bids.buttons) do
        if button.move == pick then button:Click() end
    end
    Run(0.2)
    Check(not a:Visible(board.bids), "the bid box stayed after I bid")
    window:SetSize(1800, 840)
    window.grip.scripts.OnMouseUp(window.grip)
    local spot = board.score.points[1]
    Check(spot[1] == "BOTTOMLEFT" and spot[4] < 0, "the score didn't take the window's corner")
    window:SetSize(930, 840)
    window.grip.scripts.OnMouseUp(window.grip)
    spot = board.score.points[1]
    Check(spot[1] == "TOPLEFT" and spot[4] == 12, "the score didn't come back beside the hand")
end)

Test("spades: Resign ends a practice game, and at a guild table it's Leave and Jester plays on", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    a.ns.tables.CreatePractice("spades", "normal", "solo")
    Run(3)
    local window = a.env.MaliGuildGamesGamespades
    Check(window.resign.text == "Resign" or window.resign:GetText() == "Resign", "practice should say Resign")
    window.resign:Click()
    Run(1)
    Check(not a.ns.match.Current().result, "one click resigned without asking")
    Check(window.resign:GetText() == "Really resign?", "the first click didn't ask: " .. tostring(window.resign:GetText()))
    Run(3)
    Check(window.resign:GetText() == "Resign" and not a.ns.match.Current().result,
        "the question didn't go back to Resign after a few seconds")
    window.resign:Click()
    Run(1)
    window.resign:Click()
    Run(5)
    local match = a.ns.match.Current()
    Check(match.result and match.result.resigned == 1 and match.result.winner ~= 1, "resigning didn't end the practice game")
    Check(a:Said("You resigned") or a:Text("^You resigned"), "no word that I resigned")

    Reset()
    local clients = SpadesTable({ "Mali Gnosis", "Ithras Grimvalor", "Cara Wynd" })
    local host, b, c = clients[1], clients[2], clients[3]
    local guest = b.env.MaliGuildGamesGamespades
    Check(guest.resign:GetText() == "Leave", "a guild table should say Leave: " .. tostring(guest.resign:GetText()))
    guest.resign:Click()
    Run(1)
    Check(guest.resign:GetText() == "Really leave?" and b.ns.tables.Where(b.ns.player),
        "Leave should ask first: " .. tostring(guest.resign:GetText()))
    guest.resign:Click()
    Run(4)
    Check(not b.ns.tables.Where(b.ns.player), "Leave didn't take Ithras from the table")
    local state = host.ns.match.Current().state
    Check(state.jester[2] and not host.ns.match.Current().result, "Ithras's seat didn't pass to Jester")
    local hand = state.hand
    PlaySpades({ host, c }, 900, function() return host.ns.match.Current().state.hand > hand end)
    Check(host.ns.match.Current().state.hand > hand, "the game stalled after Ithras left")
end)

Test("spades guild table: the your-turn ping is only for your own moves, and the card clock sleeps away from guild tables", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    Check(not a.ns.cardnet.Awake(), "the card clock runs with no table")
    a.ns.tables.CreatePractice("spades", "normal", "solo")
    Run(1)
    Check(not a.ns.cardnet.Awake(), "the card clock runs at practice")
    a.ns.tables.Leave()
    Run(1)
    Reset()
    local clients = SpadesTable({ "Mali Gnosis", "Ithras Grimvalor" })
    local host = clients[1]
    Check(host.ns.cardnet.Awake(), "the card clock sleeps at a guild table")
    local S = host.ns.games.spades
    local sawJester, sawMine = false, false
    for _ = 1, 200 do
        local state = host.ns.match.Current().state
        if state.phase == "bid" or state.phase == "play" then
            if state.jester[state.turn] then
                sawJester = true
                Check(not host.ns.match.MyMove(), "a Jester seat's move counted as mine")
            elseif state.turn == 1 then
                sawMine = true
                Check(host.ns.match.MyMove(), "my own turn didn't count as mine")
            end
        end
        if sawJester and sawMine then break end
        for _, client in ipairs(clients) do SpadesTurn(client) end
        Run(0.4)
    end
    Check(sawJester and sawMine, "never saw both a Jester turn and mine")
end)

Test("spades guild table: at a Blind 0 table the clock looks and bids together for a player who walked away", function()
    local clients = SpadesTable({ "Mali Gnosis", "Ithras Grimvalor" }, nil, "solo", { blind = true })
    local a = clients[1]
    for _ = 1, 40 do
        if a.ns.match.Current().state.turn == 2 then break end
        SpadesTurn(a)
        Run(0.5)
    end
    Check(a.ns.match.Current().state.turn == 2, "never Ithras's bid")
    Run(63)
    local state = a.ns.match.Current().state
    Check(state.looked[2] and state.bids[2] ~= nil, "the clock didn't look and bid in one go")
end)

Test("spades guild table: whole hands with 15% of messages lost still agree everywhere", function()
    math.randomseed(99)
    for _, mode in ipairs({ "solo", "partners" }) do
        Reset()
        local clients = SpadesTable({ "Mali Gnosis", "Ithras Grimvalor", "Cara Wynd" }, nil, mode)
        local a = clients[1]
        world.drop = function() return math.random() < 0.15 end
        PlaySpades(clients, 2500, function()
            local state = a.ns.match.Current().state
            return state.hand >= 3
        end)
        world.drop = nil
        Run(20)
        local state = a.ns.match.Current().state
        Check(state.hand >= 3, mode .. ": stalled at hand " .. state.hand .. ", phase " .. state.phase)
        for i = 2, 3 do
            Check(SpadesSave(clients[i]) == SpadesSave(a), mode .. ": " .. clients[i].name .. " ended with a different game")
        end
    end
end)

Test("spades: the log in the top left keeps the last four moments, with who took each trick and with what", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    math.randomseed(21)
    a.ns.tables.CreatePractice("spades", "normal", "solo")
    local S = a.ns.games.spades
    local board = SBoard(a)
    Check(not a:Visible(board.log), "the log shows before anything happened")
    local sawTrick, sawBid, sawBroken, sawHand = false, false, false, false
    PlaySpades({ a }, 500, function()
        for _, entry in ipairs(board.log.history) do
            sawBid = sawBid or entry:find(" bid ") ~= nil
            sawBroken = sawBroken or entry:find("broke spades") ~= nil
            sawHand = sawHand or entry:find("^Hand %d+ over, you [+-]%d+") ~= nil
            if entry:find("took it with") then
                sawTrick = true
                Check(entry:find("suit%-[shdc]") and entry:find("%(%d+/%d+%)"), "a trick line lacks its card or tally: " .. entry)
            end
        end
        Check(#board.log.history <= 4, "the log kept more than four lines")
        return a.ns.match.Current().state.hand >= 2 and sawHand
    end)
    Check(sawBid and sawTrick and sawBroken and sawHand, "the log missed a kind of moment")
    Check(a:Visible(board.log) and board.log.points[1][1] == "TOPLEFT", "the log isn't up in the top left")
    local plate = board.seats[1].plate
    Check(-board.log.points[1][5] + board.log:GetHeight() < -plate.points[1][5] - plate:GetHeight() / 2,
        "the log runs into the left nameplate")
    local last = board.log.lines[4]
    Check(last.text == board.log.history[#board.log.history] and last:GetAlpha() == 1, "the newest line isn't at the bottom, brightest")
end)

Test("spades: a Partners win names both partners", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    a.ns.tables.CreatePractice("spades", "normal", "partners")
    local t = a.ns.tables.Mine()
    Check(a.ns.ResultText(t, { winner = 3, with = 1 }, "") == "You and Jinx win!", a.ns.ResultText(t, { winner = 3, with = 1 }, ""))
    Check(a.ns.ResultText(t, { winner = 2, with = 4 }, "") == "Jester and Jangles win.", "the other side's win reads wrong")
    Run(2)
    local score = SBoard(a).score
    Check(score.title.text == "Teams to 500" and score.rows[1].name.text == "Us" and score.rows[2].name.text == "Them"
        and not score.rows[3].name.shown, "the Teams score panel")
end)

Test("spades practice: on a blind nil table your own cards stay face down until you look", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    a.ns.tables.CreatePractice("spades", "normal", "solo", { blind = true })
    local board = SBoard(a)
    for _ = 1, 40 do
        if board.canLook then break end
        Run(0.5)
    end
    Check(board.canLook and a:Visible(board.bids.blind), "never my bid")
    local shown = 0
    for _, card in ipairs(board.hand) do
        if a:Visible(card) then
            shown = shown + 1
            Check(card.down and card.code == nil, "a card showed its face before I looked")
        end
    end
    Check(shown == 13, "the hand isn't on the table face down")
    board.hand[5].scripts.OnMouseUp(board.hand[5])
    Run(0.5)
    Check(board.hand[1].code ~= nil and not board.hand[1].down, "looking didn't turn the cards over")
end)

Test("spades guild table: a lost deal is asked for again, and a /reload keeps your cards", function()
    Reset()
    local dropped = 0
    world.drop = function(text, other)
        if text:match("^%d+:HOLE") and other.name == "Ithras Grimvalor" and dropped == 0 then
            dropped = 1
            return true
        end
    end
    local clients = SpadesTable({ "Mali Gnosis", "Ithras Grimvalor" })
    Run(5)
    world.drop = nil
    local b = clients[2]
    local S = b.ns.games.spades
    local cards = S.Hole(b.ns.match.Current().state, 2)
    Check(dropped == 1 and cards and b:Count("HOLEREQ") >= 1, "the lost deal wasn't asked for again")
    local b2 = Client("Ithras Grimvalor")
    b2.env.MaliGuildGamesCharDB = b.env.MaliGuildGamesCharDB
    b2.env.MaliGuildGamesDB = b.env.MaliGuildGamesDB
    b.online = false
    b2:Login()
    Run(10)
    local back = b2.ns.match.Current()
    Check(back and b2.ns.games.spades.Hole(back.state, 2) == cards, "the cards didn't come back after the reload")
end)

Test("spades guild table: a player who leaves hands the seat to Jester, and the game plays on", function()
    local clients = SpadesTable({ "Mali Gnosis", "Ithras Grimvalor", "Cara Wynd" })
    local a, b, c = clients[1], clients[2], clients[3]
    PlaySpades(clients, 20)
    c.ns.tables.Leave()
    Run(4)
    local state = a.ns.match.Current().state
    Check(state.jester[3] and not a.ns.match.Current().result, "Cara's seat didn't pass to Jester")
    local hand = state.hand
    PlaySpades({ a, b }, 900, function() return a.ns.match.Current().state.hand > hand end)
    Run(2)
    Check(a.ns.match.Current().state.hand > hand, "the game stalled after Cara left")
    Check(SpadesSave(b) == SpadesSave(a), "Ithras sees a different game")
end)

Test("spades guild table: the turn clock plays Jester's move for a player who walks away", function()
    local clients = SpadesTable({ "Mali Gnosis", "Ithras Grimvalor" })
    local a, b = clients[1], clients[2]
    local away
    for _ = 1, 80 do
        local match = a.ns.match.Current()
        if match.state.turn == 2 and match.state.phase == "bid" then away = match.seq break end
        SpadesTurn(a)
        Run(0.5)
    end
    Check(away, "Ithras's turn never came")
    Run(30)
    Check(a.ns.match.Current().seq == away, "Ithras was moved before his time ran out")
    Run(32)
    Check(a.ns.match.Current().seq > away and a.ns.match.Current().state.bids[2] ~= nil, "the clock never bid for Ithras")
end)

-- Hearts and 31 -------------------------------------------------------------------

local function GameBoard(client, id)
    local window = client.env["MaliGuildGamesGame" .. id]
    return window and window.board
end

local function CardTable(id, names, watcher, rules)
    local clients = {}
    for i, name in ipairs(names) do clients[i] = Client(name) end
    local w = watcher and Client(watcher)
    for _, client in ipairs(clients) do client:Login() end
    if w then w:Login() end
    Run(10)
    local host = clients[1]
    host.ns.tables.Create(id, true, true, nil, rules)
    Run(3)
    local tid = host.ns.tables.Mine().id
    for i = 2, #clients do
        Check(clients[i].ns.tables.Sit(tid, 0), clients[i].name .. " couldn't sit")
        Run(3)
    end
    if w then
        w.ns.tables.Watch(tid)
        Run(3)
    end
    Check(host.ns.tables.Start(), "the table wouldn't start")
    Run(4)
    return clients, w, tid
end

-- Takes this client's Hearts turn through its own board.
local function HeartsTurn(client)
    local board, match = GameBoard(client, "hearts"), client.ns.match.Current()
    if not board or not match or match.result then return false end
    local H = client.ns.games.hearts
    local state, mine = match.state, client.ns.match.MySeat()
    if not mine or H.Turn(state) ~= mine or state.jester[state.turn] then return false end
    if state.phase == "pass" and board.passing then
        local want = {}
        local hand = H.Hand(state, mine)
        if not hand then return false end
        local pick = H.PassCards(hand)
        for i = 1, 6, 2 do want[pick:sub(i, i + 1)] = true end
        for _, card in ipairs(board.hand) do
            if client:Visible(card) and want[card.code] and not card.picked then card.scripts.OnMouseUp(card) end
        end
        if board.pass.go:IsEnabled() then
            board.pass.go:Click()
            return true
        end
        return false
    elseif state.phase == "play" then
        local move = H.Choose(state, mine, "normal")
        for _, card in ipairs(board.hand) do
            if move and card.code == move:sub(2) and client:Visible(card) then
                card.scripts.OnMouseUp(card)
                return true
            end
        end
    end
    return false
end

-- Takes this client's 31 turn through its own board.
local function ThirtyOneTurn(client)
    local board, match = GameBoard(client, "thirtyone"), client.ns.match.Current()
    if not board or not match or match.result then return false end
    local O = client.ns.games.thirtyone
    local state, mine = match.state, client.ns.match.MySeat()
    if not mine or O.Turn(state) ~= mine or state.jester[state.turn] then return false end
    local move = O.Choose(state, mine, "normal")
    if not move then return false end
    if move == "k" then
        local top = board.deck[#board.deck]
        top.scripts.OnMouseUp(top)
    elseif move == "u" then
        board.pile.scripts.OnMouseUp(board.pile)
    elseif move == "n" then
        if not client:Visible(board.knock) then return false end
        board.knock:Click()
    elseif move:sub(1, 1) == "x" then
        for _, card in ipairs(board.mine) do
            if card.code == move:sub(2, 3) and client:Visible(card) then
                card.scripts.OnMouseUp(card)
                return true
            end
        end
        return false
    else
        return false
    end
    return true
end

local function PlayRound(clients, steps, turn, onStep)
    for _ = 1, steps do
        if clients[1].ns.match.Current().result then break end
        if onStep and onStep() then break end
        for _, client in ipairs(clients) do turn(client) end
        Run(0.4)
    end
end

local function Saved(client)
    local match = client.ns.match.Current()
    return match.game.Save(match.state)
end

Test("hearts practice: three Jesters fill the table, and hands play out through the board, passes and all", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    math.randomseed(43)
    a.ns.tables.CreatePractice("hearts", "normal", nil, nil, 1)
    Run(1)
    local t = a.ns.tables.Mine()
    Check(#t.seats == 4 and a.ns.tables.IsBot(t.seats[2]) and a.ns.tables.IsBot(t.seats[4]), "Jesters didn't fill the table")
    local H = a.ns.games.hearts
    local board = GameBoard(a, "hearts")
    local passed, refused, capped, banner = false, false, false, false
    PlayRound({ a }, 600, HeartsTurn, function()
        local state = a.ns.match.Current().state
        if state.phase == "pass" and state.passes[1] then passed = true end
        Check(CrownOnDealer(a, board, state), "the crown isn't on the Hearts dealer")
        if board.passing and not capped then
            for _, card in ipairs(board.hand) do
                if a:Visible(card) then card.scripts.OnMouseUp(card) end
            end
            local count = 0
            for _ in pairs(board.picked) do count = count + 1 end
            Check(count == 3, count .. " cards picked to pass")
            capped = true
            board.picked = {}
            board:Paint()
        end
        local hearted = false
        for _, play in ipairs(H.Plays(state)) do hearted = hearted or play.card:sub(2, 2) == "h" end
        if state.phase == "play" and hearted then
            Check(a:Visible(board.broken) and board.broken.title == "Hearts are broken",
                "a heart went and the broken heart didn't show in your plate")
            banner = true
        end
        if state.phase == "play" and state.turn == 1 and #H.Trick(state) > 0 then
            for _, card in ipairs(board.hand) do
                if a:Visible(card) and not card.live then
                    local seq = a.ns.match.Current().seq
                    card.scripts.OnMouseUp(card)
                    refused = refused or a.ns.match.Current().seq == seq
                end
            end
        end
        return state.hand >= 3
    end)
    local state = a.ns.match.Current().state
    Check(state.hand >= 3, "the game stalled in hand " .. state.hand .. ", phase " .. state.phase)
    Check(passed, "you never passed")
    Check(capped and banner, "never checked the pass picks or the hearts broken line")
    Check(refused, "a card you couldn't play went anyway")
    Check(board.score.rows[1].cells[2].text == tostring(state.scores[1]), "the score panel is behind")
    Check(board.score.title.text == "Hearts to 100", "score title " .. tostring(board.score.title.text))
    local over = H.Load(H.Save(state))
    over.result = { winner = 2 }
    board:Update(over, 1, false, over.result)
    Check(CrownOnDealer(a, board, over), "the dealer's crown stayed after the game ended")
end)

Test("hearts guild table: passes go masked, the cards passed come by whisper, and hands agree everywhere", function()
    math.randomseed(7)
    local clients, w = CardTable("hearts", { "Mali Gnosis", "Ithras Grimvalor", "Cara Wynd" }, "Pell Quickfoot")
    local a, b, c = clients[1], clients[2], clients[3]
    local H = a.ns.games.hearts
    local state = a.ns.match.Current().state
    Check(state.jester[4] and not state.jester[2], "seat 4 isn't Jester's")
    local passes
    PlayRound(clients, 400, HeartsTurn, function()
        local now = a.ns.match.Current().state
        if now.phase == "start" or now.phase == "play" then
            passes = passes or {}
            for seat = 1, 4 do passes[seat] = passes[seat] or H.Passed(now, seat) end
        end
        return now.phase == "play" and now.history ~= ""
    end)
    state = a.ns.match.Current().state
    Check(passes and passes[2] and passes[3], "the passes never went through")
    for seat, client in ipairs(clients) do
        local mine = client.ns.match.Current().state
        Check(client.ns.games.hearts.Held(mine, seat), client.name .. " doesn't hold their cards after the pass")
        local hand = client.ns.games.hearts.Hand(mine, seat)
        local from = H.PassFrom(mine, seat)
        local got = {}
        for _, card in ipairs(hand) do got[card] = true end
        for i = 1, 6, 2 do
            local card = passes[from]:sub(i, i + 1)
            Check(got[card] or H.Plays(mine)[1].card == card, client.name .. " didn't get " .. card .. " from seat " .. from)
        end
        if seat ~= 1 then
            for other = 1, 4 do
                if other ~= seat then Check(client.ns.games.hearts.Hole(mine, other) == nil, client.name .. " can see seat " .. other) end
            end
        end
    end
    Check(next(w.ns.charDB.heartsHole or {}) == nil, "the watcher was sent cards")
    for _, message in ipairs(a.sent) do
        if not message.text:match("^%d+:HOLE") then
            for seat = 2, 4 do
                Check(not message.text:find(passes[seat], 1, true), "a pass went out in public")
                Check(not message.text:find(H.Deal(state, seat):sub(1, 26), 1, true), "a hand went out in public")
            end
        else
            Check(message.chatType == "WHISPER" and message.target ~= "Pell Quickfoot", "cards went somewhere public")
        end
    end
    for _, client in ipairs({ b, c }) do
        for _, message in ipairs(client.sent) do
            for i = 1, 6, 2 do
                local card = passes[client == b and 2 or 3]:sub(i, i + 1)
                Check(not message.text:find(":x" .. card) and not message.text:find("\tx" .. card), client.name .. " sent a pass in the clear")
            end
        end
    end
    PlayRound(clients, 900, HeartsTurn, function() return a.ns.match.Current().state.hand >= 2 end)
    Run(5)
    state = a.ns.match.Current().state
    Check(state.hand >= 2, "the hand never finished")
    for seat = 1, 4 do Check(not state.cheat[seat], "an honest hand looked like a cheat") end
    for _, client in ipairs({ b, c, w }) do
        Check(Saved(client) == Saved(a), client.name .. " sees a different game")
    end
end)

Test("hearts guild table: whole hands with 15% of messages lost still agree everywhere", function()
    math.randomseed(98)
    Reset()
    local clients = CardTable("hearts", { "Mali Gnosis", "Ithras Grimvalor", "Cara Wynd" })
    local a = clients[1]
    world.drop = function() return math.random() < 0.15 end
    PlayRound(clients, 2500, HeartsTurn, function() return a.ns.match.Current().state.hand >= 3 end)
    world.drop = nil
    Run(20)
    local state = a.ns.match.Current().state
    Check(state.hand >= 3, "stalled at hand " .. state.hand .. ", phase " .. state.phase)
    for i = 2, 3 do
        Check(Saved(clients[i]) == Saved(a), clients[i].name .. " ended with a different game")
    end
end)

Test("31 practice: rounds play through the board, chips go into the pot, and Knock waits for a full round", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    math.randomseed(17)
    a.ns.tables.CreatePractice("thirtyone", "normal", nil, nil, 1)
    Run(1)
    local O = a.ns.games.thirtyone
    local board = GameBoard(a, "thirtyone")
    local early, late, took, showdown = false, false, false, false
    local left, right = board.seats[1].plate.points[1], board.seats[3].plate.points[1]
    Check(left[5] == right[5], "the side plates aren't level")
    local function Clearance()
        local plate = board.seats[0].plate
        local bottom = -plate.points[1][5] + plate:GetHeight() / 2
        local gap = math.huge
        for _, card in ipairs(board.mine) do
            if a:Visible(card) then gap = math.min(gap, -card.points[1][5] - card:GetHeight() / 2 - bottom) end
        end
        return gap
    end
    PlayRound({ a }, 1500, ThirtyOneTurn, function()
        local state = a.ns.match.Current().state
        Check(CrownOnDealer(a, board, state), "the crown isn't on the 31 dealer")
        if state.phase == "deal" and state.last and not showdown then
            for pos = 1, 3 do
                local shown = board.seats[pos].plate.cards
                for k = 2, 3 do
                    if a:Visible(shown[k]) then
                        showdown = true
                        local gap = shown[k].points[1][4] - shown[k - 1].points[1][4]
                        Check(gap >= shown[k]:GetWidth(), "shown cards overlap: " .. gap)
                    end
                end
            end
        end
        if state.phase == "turn" and state.turn == 1 and a:Visible(board.knock) then
            if state.turns < 4 then early = early or board.knock:IsEnabled() else late = true end
        end
        if state.phase == "discard" and state.turn == 1 then
            Check(not a:Visible(board.knock), "Knock showed while throwing a card")
            for _, card in ipairs(board.mine) do
                if a:Visible(card) and card.live then card.scripts.OnEnter(card) end
            end
            Check(Clearance() >= 8, "a raised card comes within " .. Clearance() .. " of your nameplate")
            for _, card in ipairs(board.mine) do
                if a:Visible(card) then card.scripts.OnLeave(card) end
            end
            local steps = O.Steps(state)
            local last = steps[#steps]
            if last.kind == "u" then
                for _, card in ipairs(board.mine) do
                    if card.code == last.card then
                        Check(not card.live, "the card just taken from the pile can be thrown back")
                        took = true
                    end
                end
            end
        end
        return state.hand >= 4 and state.phase == "turn"
    end)
    local state = a.ns.match.Current().state
    Check(state.hand >= 4 or state.result, "the game stalled in round " .. state.hand .. ", phase " .. state.phase)
    Check(not early, "Knock was live before everyone had a turn")
    Check(late, "Knock never came up")
    Check(took, "never took from the pile")
    Check(showdown, "never saw a hand shown")
    local chips = state.pot
    for seat = 1, 4 do chips = chips + state.chips[seat] end
    Check(chips == 12, "chips went missing: " .. chips)
    local shown = 0
    for _, chip in ipairs(board.pot) do
        if a:Visible(chip) then shown = shown + 1 end
    end
    Check(shown == state.pot, "the pot shows " .. shown .. " chips, not " .. state.pot)
end)

Test("31 guild table: a card drawn from the deck goes only to whoever drew it, and rounds agree everywhere", function()
    math.randomseed(31)
    local clients, w = CardTable("thirtyone", { "Mali Gnosis", "Ithras Grimvalor", "Cara Wynd" }, "Pell Quickfoot")
    local a, b, c = clients[1], clients[2], clients[3]
    local O = a.ns.games.thirtyone
    local state = a.ns.match.Current().state
    Check(not state.jester[4] and state.out[4], "an empty seat was played without Fill empty seats")
    local drew
    PlayRound(clients, 300, ThirtyOneTurn, function()
        local now = a.ns.match.Current().state
        if now.phase == "discard" and now.turn == 2 and not drew then
            local steps = O.Steps(now)
            if steps[#steps].kind == "k" then drew = O.Deal(now, 2):sub(-2) end
        end
        return drew ~= nil and b.ns.games.thirtyone.Held(b.ns.match.Current().state, 2)
    end)
    Check(drew, "Ithras never drew from the deck")
    local mine = b.ns.match.Current().state
    local hand = b.ns.games.thirtyone.Hand(mine, 2)
    local found = false
    for _, card in ipairs(hand) do found = found or card == drew end
    Check(found, "the card Ithras drew never reached him")
    Check(c.ns.games.thirtyone.Hole(c.ns.match.Current().state, 2) == nil, "Cara can see Ithras's cards")
    Check(next(w.ns.charDB.thirtyoneHole or {}) == nil, "the watcher was sent cards")
    for _, message in ipairs(a.sent) do
        if message.text:match("^%d+:HOLE") then
            Check(message.chatType == "WHISPER" and message.target ~= "Pell Quickfoot", "cards went somewhere public")
        end
    end
    PlayRound(clients, 1500, ThirtyOneTurn, function() return a.ns.match.Current().state.hand >= 3 end)
    Run(8)
    state = a.ns.match.Current().state
    Check(state.hand >= 3 or state.result, "the game stalled in round " .. state.hand)
    for seat = 1, 4 do Check(not state.cheat[seat], "an honest hand looked like a cheat") end
    for _, client in ipairs({ b, c, w }) do
        Check(Saved(client) == Saved(a), client.name .. " sees a different game")
    end
end)

Test("31 guild table: whole rounds with 15% of messages lost still agree everywhere", function()
    math.randomseed(97)
    Reset()
    local clients = CardTable("thirtyone", { "Mali Gnosis", "Ithras Grimvalor", "Cara Wynd" })
    local a = clients[1]
    world.drop = function() return math.random() < 0.15 end
    PlayRound(clients, 2500, ThirtyOneTurn, function()
        local match = a.ns.match.Current()
        return match.result or match.state.hand >= 4
    end)
    world.drop = nil
    Run(20)
    local match = a.ns.match.Current()
    Check(match.result or match.state.hand >= 4, "stalled at round " .. match.state.hand .. ", phase " .. match.state.phase)
    for i = 2, 3 do
        Check(Saved(clients[i]) == Saved(a), clients[i].name .. " ended with a different game")
    end
end)

-- Takes this client's billiards shot through its own board: ball in hand goes
-- straight behind the best shot it can see, else anywhere it may.
local function PoolTurn(client)
    local board, match = GameBoard(client, "billiards"), client.ns.match.Current()
    if not board or not match or match.result or board.play then return false end
    local P, physics = client.ns.games.billiards, client.ns.poolphysics
    local state, mine = match.state, client.ns.match.MySeat()
    if not mine or P.Turn(state) ~= mine then return false end
    if state.phase == "choose" then
        if board.take:IsShown() then board.take:Click() return true end
        return false
    end
    if state.inHand then
        if state.phase == "break" then
            board:Place(physics.HEAD[1] - 10, physics.HEAD[2] + math.random(-30, 30))
        else
            local placed = false
            for x = 60, state.inKitchen and physics.HEAD[1] or 640, 23 do
                for y = 40, 310, 27 do
                    if not placed and board:Place(x, y) then placed = true end
                end
            end
        end
        if not board.placed then return false end
    end
    local cue = board:CuePosition()
    if state.phase == "break" then
        board:AimAt(physics.FOOT[1], physics.FOOT[2])
        board:Fire(0.95)
        return true
    end
    local balls = P.Copy(state.balls)
    balls[0] = nil
    local options = P.Options(state, mine, balls, cue[1], cue[2])
    if options[1] then
        board:AimAt(options[1].gx, options[1].gy)
    else
        local n = P.Targets(state, mine)[1]
        board:AimAt(state.balls[n].x, state.balls[n].y)
    end
    if board:NeedsCall() then board:CallPocket(options[1] and options[1].pocket or math.random(6)) end
    board:Fire(0.4 + math.random() * 0.4)
    return true
end

-- What the plates and the 9-ball row show: whose turn, what they're on, which balls are left.
local function PlatesShown(board)
    local out = {}
    for seat, plate in ipairs(board.plates) do
        out[#out + 1] = seat .. (plate.turn:IsShown() and "*" or "") .. tostring(plate.detail.text)
    end
    for n, mini in ipairs(board.row) do out[#out + 1] = n .. ":" .. tostring(mini.empty:IsShown()) end
    for _, plate in ipairs(board.plates) do
        for _, mini in ipairs(plate.minis) do
            out[#out + 1] = tostring(mini:IsShown() and mini.n) .. ":" .. tostring(mini.empty:IsShown())
        end
    end
    return table.concat(out, "|")
end

local function PoolTable(names, watcher, mode, rules)
    local clients = {}
    for i, name in ipairs(names) do clients[i] = Client(name) end
    local w = watcher and Client(watcher)
    for _, client in ipairs(clients) do client:Login() end
    if w then w:Login() end
    Run(10)
    local host = clients[1]
    host.ns.tables.Create("billiards", true, true, mode, rules)
    Run(3)
    local tid = host.ns.tables.Mine().id
    Check(clients[2].ns.tables.Sit(tid, 0), clients[2].name .. " couldn't sit")
    Run(3)
    if w then
        w.ns.tables.Watch(tid)
        Run(3)
    end
    Check(host.ns.tables.Start(), "the table wouldn't start")
    Run(4)
    return clients, w, tid
end

Test("voices at a guild table: hello on sitting down, none after a /reload, one yawn on a slow turn, bye on leaving", function()
    local a, b = Client("Mali Gnosis"), Client("Ithras Grimvalor")
    a.race, a.sex, b.race, b.sex = 1, 2, 8, 3
    a:Login()
    b:Login()
    Run(10)
    local kits = VoiceKits(a)
    local function Heard(client)
        local list = {}
        for _, entry in ipairs(client.voiceLog or {}) do
            local kit = kits[entry.id]
            if kit then list[#list + 1] = kit[1] .. kit[2] .. "/" .. kit[3] end
        end
        return table.concat(list, ",")
    end
    a.voiceLog, b.voiceLog = {}, {}
    a.ns.tables.Create("billiards", true, true)
    Run(3)
    Check(Heard(a) == "", "creating a table said something: " .. Heard(a))
    local tid = a.ns.tables.Mine().id
    Check(b.ns.tables.Sit(tid, 0), "Ithras couldn't sit")
    Run(5)
    Check(Heard(a) == "hello8/1", "the host didn't hear the newcomer's hello in her voice: " .. Heard(a))
    Check(Heard(b) == "hello8/1", "the newcomer didn't hear her own hello: " .. Heard(b))
    local b2 = Client("Ithras Grimvalor")
    b2.race, b2.sex = 8, 3
    a.voiceLog = {}
    b2:Login()
    Run(12)
    Check(a.ns.tables.SeatOf(a.ns.tables.Mine(), "Ithras Grimvalor"), "the seat went on the reload")
    Check(Heard(a) == "" and Heard(b2) == "", "a /reload was greeted: " .. Heard(a) .. " / " .. Heard(b2))
    Check(a.ns.tables.Start(), "the table wouldn't start")
    Run(4)
    a.voiceLog, b2.voiceLog = {}, {}
    local P = a.ns.games.billiards
    local turn = P.Turn(a.ns.match.Current().state)
    local waiting = turn == 1 and "8/1" or "1/0"
    Run(75)
    Check(Heard(a) == "", "a yawn before the clock got to ten seconds: " .. Heard(a))
    Run(8)
    Check(Heard(a) == "yawn" .. waiting and Heard(b2) == "yawn" .. waiting,
        "the slow turn didn't get one yawn from the waiting player: " .. Heard(a) .. " / " .. Heard(b2))
    local slow = turn == 1 and a or b2
    Check(PoolTurn(slow), "the slow player couldn't shoot")
    Run(56)
    local _, yawns = Heard(a):gsub("yawn", "")
    Check(yawns == 1, "a second yawn came within a minute of the first: " .. Heard(a))
    a.voiceLog = {}
    b2.ns.tables.Leave()
    Run(5)
    Check(Heard(a):find("bye8/1"), "the host didn't hear her bye: " .. Heard(a))
end)

local function PlayPool(clients, limit, done, lines)
    for _ = 1, limit do
        if done() then return end
        for _, client in ipairs(clients) do
            PoolTurn(client)
            local board = lines and GameBoard(client, "billiards")
            if board then
                for _, line in ipairs(board.history) do lines[line] = true end
            end
        end
        Run(0.5)
    end
end

Test("billiards practice: a race plays out through the board, Jester waits for each shot to stop rolling, and shots are heard", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    math.randomseed(23)
    a.ns.tables.CreatePractice("billiards", "easy", "nine", { race = "1" }, 1)
    Run(1)
    local P = a.ns.games.billiards
    local board = GameBoard(a, "billiards")
    Check(board and a:Visible(board), "no billiards board")
    Check(board.title.text:find("9%-Ball") and board.title.text:find("Race to 1"), "the title doesn't say the game: "
        .. tostring(board.title.text))
    local early, shots, seen, lines = false, 0, nil, {}
    for _ = 1, 1200 do
        local match = a.ns.match.Current()
        if match.result then break end
        local action = match.state.action
        if action and action ~= seen then
            seen = action
            if action.kind == "shot" and action.seat == 1 then
                local rolls = #action.frames * 4 / 240
                local shotAt = a.env.GetTime()
                for _ = 1, 400 do
                    Run(0.05)
                    local now = a.ns.match.Current()
                    if now.result or (now.state.action ~= action and now.state.action and now.state.action.seat == 2) then
                        if not now.result and a.env.GetTime() - shotAt < rolls then early = true end
                        break
                    end
                    if now.state.action ~= action then break end
                end
            end
        end
        local before = PlatesShown(board)
        if PoolTurn(a) then
            shots = shots + 1
            Run(0.05)
            if board.play then
                Check(PlatesShown(board) == before, "the plates told the shot's result before the balls stopped")
            end
        end
        for _, line in ipairs(board.history) do lines[line] = true end
        Run(0.25)
    end
    for line in pairs(lines) do
        Check(not line:find("You|r has") and not line:find("Jester|r have"), "the log says: " .. line)
    end
    local match = a.ns.match.Current()
    Check(match.result, "the race never finished")
    Check(shots >= 2, "Mali barely played")
    Check(not early, "Jester shot while the last shot was still rolling")
    local heard = {}
    for _, sound in ipairs(a.soundFiles or {}) do
        local name = sound.path:match("sounds\\pool\\(.-)%.ogg$")
        if name then heard[name:match("^%a+")] = true end
        Check(sound.channel == "SFX", "a table sound played outside the effects channel")
    end
    Check(heard.cue and heard.click and heard.pocket, "missing table sounds")
end)

Test("billiards practice: ball in hand behind the line, spin from the dial, and the next-ball glow", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    math.randomseed(4)
    a.ns.tables.CreatePractice("billiards", "normal", "eight", nil, 1)
    Run(1)
    local P, physics = a.ns.games.billiards, a.ns.poolphysics
    local board = GameBoard(a, "billiards")
    local state = a.ns.match.Current().state
    Check(state.turn == 1 and state.phase == "break", "Mali doesn't break first")
    Check(a:Visible(board.plates[1].crown) and not a:Visible(board.plates[2].crown), "the crown doesn't mark the breaker")
    Check(not board:Place(physics.HEAD[1] + 30, physics.HEAD[2]), "the cue ball went past the head string on the break")
    Check(board:Place(physics.HEAD[1] - 30, physics.HEAD[2]), "the cue ball couldn't go behind the line")
    Check(a:Visible(board.balls[0]), "the placed cue ball isn't drawn")
    board.spin = { 0.5, -0.4 }
    board:AimAt(physics.FOOT[1], physics.FOOT[2])
    board:PaintAim()
    Check(board.power.label.text == "Hold and pull back to shoot", "no hint how to shoot before the first shot")
    local shot = P.ParseShot(board:ShotFor(0.9))
    Check(shot.side == 50 and shot.follow == -40, "the dial's spin didn't reach the shot")
    Check(shot.cx == (physics.HEAD[1] - 30) * physics.GRID and shot.power == 900, "the shot lost its placement or power")
    board.spin = { 0.45, -0.675 }
    board:PaintSpin()
    Check(board.dial.kind.text == "Draw 1½ tips" and board.dial.across.text == "Right 1 tip",
        "the spin isn't told in tips: " .. tostring(board.dial.kind.text) .. " / " .. tostring(board.dial.across.text))
    board.spin = { -0.3, 0.9 }
    board:PaintSpin()
    Check(board.dial.kind.text == "Top 2 tips" and board.dial.across.text == "Left ¾ tip", "the edge isn't 2 tips, or a quarter got lost")
    board.dial.scripts.OnMouseUp(board.dial, "RightButton")
    Check(board.spin[1] == 0 and board.spin[2] == 0 and board.dial.kind.text == "Center" and board.dial.across.text == "",
        "right-click didn't reset the spin")
    board.spin = { 0.5, -0.4 }
    board:PaintSpin()
    board:Release(0.01)
    Check(a.ns.match.Current().state.phase == "break", "a feather of a pull still shot")
    board:Fire(0.95)
    Run(0.1)
    Check(board.play, "the break doesn't play out")
    Check(board.spin[1] == 0 and board.spin[2] == 0 and board.dial.kind.text == "Center", "the spin stayed on after the shot")
    board:PaintAim()
    Check(board.power.label.text == "Power", "the shooting hint stayed after the first shot")
    Check(not board:Mine(), "you could aim while the balls were rolling")
    Check(#board.history == 0, "the log told the break's result before the balls stopped")
    for _ = 1, 80 do
        if not board.play then break end
        Run(0.1)
    end
    Check(board.history[1] and board.history[1]:find("broke"), "the log missed the break: " .. table.concat(board.history, " / "))
    for _ = 1, 200 do
        Run(0.25)
        local now = a.ns.match.Current().state
        if not board.play and now.turn == 1 and now.phase == "play" then break end
        if now.turn ~= 1 then
            for _ = 1, 100 do
                Run(0.25)
                if a.ns.match.Current().state.turn == 1 and not board.play then break end
            end
            break
        end
    end
    state = a.ns.match.Current().state
    Check(state.turn == 1 and not state.result, "never got a turn after the break")
    Check(a:Visible(board.next), "no next-ball button on your turn")
    board.next:Click()
    Run(0.5)
    local targets = {}
    for _, n in ipairs(P.Targets(state, 1)) do targets[n] = true end
    for n, ball in pairs(board.balls) do
        if ball:IsShown() then
            Check((ball.glow:IsShown() and true or false) == (targets[n] or false),
                "ball " .. n .. (targets[n] and " should glow" or " shouldn't glow"))
        end
    end
    Run(2)
    for _, ball in pairs(board.balls) do Check(not ball.glow:IsShown(), "the glow didn't fade") end
end)

Test("billiards: the power bar uncovers the flavor's color sweep, with a light tip and a glow", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    math.randomseed(4)
    a.ns.tables.CreatePractice("billiards", "normal", "eight", nil, 1)
    Run(1)
    local physics = a.ns.poolphysics
    local board = GameBoard(a, "billiards")
    local sweep = board.power.sweep
    local function Near(c, hex)
        local want = { tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255 }
        return math.abs(c[1] - want[1]) < 0.03 and math.abs(c[2] - want[2]) < 0.03 and math.abs(c[3] - want[3]) < 0.03
    end
    local first, last = sweep.slices[1], sweep.slices[#sweep.slices]
    Check(#sweep.slices == 103, "the bar isn't drawn as a sweep")
    Check(Near(first.color, "5A3AA8") and Near(last.color, "FFF3CF"), "the default bar isn't Soulstone's sunset")
    Check(a:Visible(sweep.cover) and not a:Visible(sweep.tip) and not a:Visible(sweep.glow), "an empty bar shows a tip or glow")
    board:Place(physics.HEAD[1] - 30, physics.HEAD[2])
    board:AimAt(physics.FOOT[1], physics.FOOT[2])
    board.pull = 55
    board:PaintAim()
    Check(math.abs(sweep.cover.w - 103) < 0.6, "half power doesn't uncover half the bar: " .. tostring(sweep.cover.w))
    Check(a:Visible(sweep.tip) and a:Visible(sweep.glow) and board.power.value.text == "50%", "half power has no tip or glow")
    Check(Near(first.color, "5A3AA8"), "the colors moved as the bar filled")
    local g = sweep.glow.vertex
    Check(math.abs(g[4] - 0.6) < 0.01 and g[1] > g[3], "the glow isn't the sweep's color at the tip")
    local mali
    for _, preset in ipairs(a.ns.style.presets) do if preset.name == "Mali" then mali = preset end end
    a.ns.style.UseColors(mali.colors)
    Check(Near(first.color, "4D3373") and Near(last.color, "FFE6B8"), "picking Mali didn't repaint the bar")
    Check(math.abs(sweep.cover.w - 103) < 0.6, "repainting lost the fill")
    a.ns.style.SetColor("accent", { 0.2, 0.6, 1 })
    Check(math.abs(first.color[1] - 0.08) < 0.01 and math.abs(first.color[3] - 0.4) < 0.01, "your own colors don't make a sweep")
    board.pull = 0
    board:PaintAim()
    Check(not a:Visible(sweep.tip) and not a:Visible(sweep.glow) and math.abs(sweep.cover.w - 206) < 0.6, "an empty bar isn't covered")
end)

Test("billiards guild table: shots, fouls and racks agree everywhere, a watcher included", function()
    math.randomseed(71)
    local clients, w = PoolTable({ "Mali Gnosis", "Ithras Grimvalor" }, "Pell Quickfoot", "nine", { race = "3", push = true })
    local a, b = clients[1], clients[2]
    local state = a.ns.match.Current().state
    Check(state.mode == "nine" and state.race == 3 and state.push, "the table rules didn't reach the game")
    local lines = {}
    PlayPool(clients, 2400, function()
        local match = a.ns.match.Current()
        return match.result or match.state.rack >= 3
    end, lines)
    Run(10)
    local have = false
    for line in pairs(lines) do
        Check(not line:find("You|r has") and not line:find("Ithras|r have") and not line:find("Mali|r have"),
            "the log says: " .. line)
        have = have or line:find("You|r have ball in hand") ~= nil
    end
    Check(have, "nobody's log ever said you have ball in hand")
    local match = a.ns.match.Current()
    Check(match.result or match.state.rack >= 3, "stalled in rack " .. match.state.rack)
    Check(Saved(b) == Saved(a), "Ithras sees a different game")
    Check(Saved(w) == Saved(a), "the watcher sees a different game")
    Check(GameBoard(w, "billiards") and not GameBoard(w, "billiards"):Mine(), "the watcher could shoot")
end)

Test("billiards guild table: whole racks with 15% of messages lost still agree everywhere", function()
    math.randomseed(29)
    Reset()
    local clients = PoolTable({ "Mali Gnosis", "Ithras Grimvalor" }, nil, "eight", { race = "3" })
    local a = clients[1]
    world.drop = function() return math.random() < 0.15 end
    PlayPool(clients, 3000, function()
        local match = a.ns.match.Current()
        return match.result or match.state.rack >= 3
    end)
    world.drop = nil
    Run(20)
    local match = a.ns.match.Current()
    Check(match.result or match.state.rack >= 3, "stalled in rack " .. match.state.rack)
    Check(Saved(clients[2]) == Saved(a), "the table split")
end)

Test("billiards: sounds, voices, floats, the result and Rematch all wait for each shot to play out", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    math.randomseed(23)
    a.ns.tables.CreatePractice("billiards", "easy", "nine", { race = "1" }, 1)
    Run(1)
    local P = a.ns.games.billiards
    local board = GameBoard(a, "billiards")
    local window = a.env.MaliGuildGamesGamebilliards
    local heard = {}
    local gameSound = a.ns.GameSound
    a.ns.GameSound = function(moment, ...)
        heard[#heard + 1] = { kind = "sound", what = moment, busy = board:Busy() }
        return gameSound(moment, ...)
    end
    local say = board.speaker.Say
    board.speaker.Say = function(speaker, t, seat, emote, ...)
        heard[#heard + 1] = { kind = "voice", what = emote, busy = board:Busy(), cueGone = not board.balls[0]:IsShown() }
        return say(speaker, t, seat, emote, ...)
    end
    local add = board.floatKit.Add
    board.floatKit.Add = function(kit, ...)
        heard[#heard + 1] = { kind = "float", busy = board:Busy() }
        return add(kit, ...)
    end
    local early, flashed, ringOff = false, false, nil
    for _ = 1, 6000 do
        local match = a.ns.match.Current()
        if match.result and not board:Busy() then break end
        if match.result and (window.rematch:IsShown() or board:Busy() and window.status.text:find("wins")) then early = true end
        if not board:Busy() and not match.result then
            local lowest = P.Lowest(match.state)
            for n, mini in ipairs(board.row) do
                if mini.ring:IsShown() ~= (n == lowest) then ringOff = n end
            end
        end
        for _, mini in ipairs(board.minis) do
            if mini.flashAt and mini.flash:IsShown() then flashed = true end
        end
        PoolTurn(a)
        Run(0.05)
    end
    Run(1)
    local match = a.ns.match.Current()
    Check(match.result, "the race never finished")
    Check(not early, "the result or Rematch showed while the last shot was still rolling")
    Check(window.rematch:IsShown(), "no Rematch once the balls stopped")
    Check(not ringOff, "the gold ring wasn't on the lowest ball (" .. tostring(ringOff) .. ")")
    Check(flashed, "no ball flashed in the row as it dropped")
    local ended, cheered = false, false
    for _, entry in ipairs(heard) do
        Check(not (entry.kind == "sound" and (entry.what == "move" or entry.what == "drop")), "a move click played over the cue")
        if entry.kind == "sound" and (entry.what == "win" or entry.what == "lose") then
            ended = true
            Check(not entry.busy, "the " .. entry.what .. " sound played while the balls rolled")
        end
        if entry.kind == "voice" then
            if entry.what == "thank" then cheered = true end
            Check(not entry.busy or ((entry.what == "sigh" or entry.what == "laugh" or entry.what == "rasp") and entry.cueGone),
                "the " .. entry.what .. " voice played before its moment")
        end
        if entry.kind == "float" then Check(not entry.busy, "floating text showed while the balls rolled") end
    end
    Check(ended and cheered, "the race ended without its sound or the winner's thanks")
end)

Test("billiards: the 8 is called by clicking a pocket, before the shot or after letting go; nothing lights up by itself; Aim only hides the after-contact lines", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    a.ns.tables.CreatePractice("billiards", "normal", "eight", { race = "1" }, 1)
    Run(1)
    local P, physics, kit = a.ns.games.billiards, a.ns.poolphysics, a.ns.tablekit
    local board = GameBoard(a, "billiards")
    local state = a.ns.match.Current().state
    state.phase, state.turn, state.open, state.inHand, state.inKitchen = "play", 1, false, false, false
    state.groups = { "solid", "stripe" }
    for n = 1, 7 do state.balls[n] = { x = 0, y = 0, down = 1 } end
    state.balls[0] = { x = 600, y = 100 }
    state.balls[8] = { x = 650, y = 50 }
    for n = 9, 15 do state.balls[n] = { x = 60 + n * 24, y = 320 } end
    state.action = nil
    a.ns.RefreshGame()
    Check(board:NeedsCall(), "the 8 doesn't need a call")
    Check(P.Status(state, 1):find("click a pocket"), "the status doesn't say to call the 8")
    board:AimAt(650, 50)
    board:PaintAim()
    local function Gold()
        local count = 0
        for _, dot in ipairs(board.dots) do
            if dot:IsShown() and dot.vertex and dot.vertex[1] == kit.GOLD[1] and dot.vertex[2] == kit.GOLD[2] then count = count + 1 end
        end
        return count
    end
    Check(Gold() > 0, "full guide lines don't show where the 8 goes")
    state.guides = "aim"
    board:PaintAim()
    Check(Gold() == 0 and board.ghost:IsShown(), "Aim only still shows where the 8 goes, or lost the ghost ball")
    state.guides = "full"
    Check(not board.pocketGlow:IsShown(), "a pocket lit up before any was called")
    -- Calling first: point at a pocket on the rail, click it; the aim stays put.
    local aim = { board.aim[1], board.aim[2] }
    local pocket = physics.POCKETS[3]
    local function Point(x, y) a.cursorX, a.cursorY = board.fieldX + x, 800 - (board.fieldY + y) end
    Point(pocket[1], pocket[2])
    board.mouseOver = true
    Run(0.1)
    Check(board.aim[1] == aim[1] and board.aim[2] == aim[2], "pointing at a pocket moved the aim")
    Check(board.hoverPocket == 3 and board.pocketGlow:IsShown() and board.pocketGlow:GetAlpha() < 1, "the pocket under the mouse isn't marked")
    board.input.scripts.OnMouseDown(board.input, "LeftButton")
    board.input.scripts.OnMouseUp(board.input, "LeftButton")
    Check(board.callPocket == 3 and board.pocketGlow:GetAlpha() == 1, "clicking the pocket didn't call it")
    Check(not a.ns.match.Current().state.action, "calling a pocket took the shot")
    Point(450, 200)
    Run(0.1)
    Check(board.callPocket == 3, "the call didn't stay while aiming")
    board.mouseOver = false
    board:AimAt(650, 50)
    local shot = P.ParseShot(board:ShotFor(0.6))
    Check(shot.call and shot.call[1] == 8 and shot.call[2] == 3, "the shot didn't carry the call")
    board.input.scripts.OnMouseUp(board.input, "RightButton")
    Check(not board.callPocket, "right-click didn't take the call back")
    -- Calling after: let go without a call and the shot waits, locked, for a pocket.
    board:Release(0.6)
    Check(board.waiting and not a.ns.match.Current().state.action, "the 8 went without a call")
    Check(board.power.label.text:find("Call your pocket"), "no prompt to call a pocket")
    local marks = 0
    for _, mark in ipairs(board.pocketMarks) do if mark:IsShown() then marks = marks + 1 end end
    Check(marks == 6 and board.cue:IsShown(), "the pockets don't glow, or the cue went away, while the shot waits")
    Check(board.power.value.text == "60%", "the cue didn't stay drawn back while the shot waits: " .. tostring(board.power.value.text))
    aim = { board.aim[1], board.aim[2] }
    board.mouseOver = true
    Point(300, 250)
    Run(0.1)
    Check(board.aim[1] == aim[1] and board.aim[2] == aim[2], "the aim moved while the shot waited")
    board.input.scripts.OnKeyDown(board.input, "ESCAPE")
    Check(not board.waiting and not a.ns.match.Current().state.action, "Esc didn't back out of the waiting shot")
    board.mouseOver = false
    board:AimAt(650, 50)
    board:Release(0.6)
    Check(board.waiting, "the second try didn't wait for a call")
    board.mouseOver = true
    Point(pocket[1] - 12, pocket[2] + 12)
    Run(0.1)
    Check(board.hoverPocket == 3 and board.pocketGlow:GetAlpha() > 0.5, "the pocket isn't lit under the mouse while waiting")
    local heard = {}
    local gameSound = a.ns.GameSound
    a.ns.GameSound = function(moment, ...)
        heard[#heard + 1] = { what = moment, busy = board:Busy() }
        return gameSound(moment, ...)
    end
    local window = a.env.MaliGuildGamesGamebilliards
    board.input.scripts.OnMouseDown(board.input, "LeftButton")
    board.input.scripts.OnMouseUp(board.input, "LeftButton")
    board.mouseOver = false
    Check(not board.waiting and a.ns.match.Current().state.action, "clicking the pocket didn't send the waiting shot")
    local match = a.ns.match.Current()
    Check(match.state.action.shot.call[2] == 3, "the move lost its call")
    Check(match.result and match.result.winner == 1, "the called 8 didn't win the race")
    Check(board:Busy() and not window.rematch:IsShown(), "Rematch showed before the 8 dropped")
    for _ = 1, 100 do
        if not board:Busy() then break end
        Run(0.05)
    end
    Run(1)
    Check(window.rematch:IsShown(), "no Rematch once the 8 dropped")
    local won = false
    for _, entry in ipairs(heard) do
        if entry.what == "win" then
            won = true
            Check(not entry.busy, "the win sound played before the 8 dropped")
        end
    end
    Check(won, "no win sound")
end)

local function PoolPractice(mode, rules, level)
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    a.ns.tables.CreatePractice("billiards", level or "normal", mode, rules, 1)
    Run(1)
    return a, GameBoard(a, "billiards")
end

Test("billiards: holding Shift turns the aim a tenth as far, and letting go keeps it where it is", function()
    local a, board = PoolPractice("nine")
    local physics = a.ns.poolphysics
    local cx, cy = physics.HEAD[1] - 30, physics.HEAD[2]
    Check(board:Place(cx, cy), "couldn't place the cue ball")
    local function Toward(degrees)
        local r = math.rad(degrees)
        a.cursorX, a.cursorY = board.fieldX + cx + 200 * math.cos(r), 800 - (board.fieldY + cy + 200 * math.sin(r))
        Run(0.05)
    end
    local function Aim()
        return math.deg((math.atan2 or math.atan)(board.aim[2], board.aim[1]))
    end
    board.mouseOver = true
    Toward(0)
    Check(math.abs(Aim()) < 0.01, "the aim doesn't follow the mouse")
    a.shift = true
    Toward(10)
    Check(math.abs(Aim() - 1) < 0.05, "Shift didn't slow the aim to a tenth: " .. Aim())
    a.shift = false
    Run(0.1)
    Check(math.abs(Aim() - 1) < 0.05, "letting go of Shift snapped the aim back: " .. Aim())
    Toward(20)
    Check(math.abs(Aim() - 11) < 0.05, "normal aiming didn't carry on from the fine aim: " .. Aim())
    board.input.scripts.OnMouseDown(board.input, "LeftButton")
    a.shift = true
    Toward(40)
    Check(math.abs(Aim() - 11) < 0.05, "the aim moved during the pull-back")
    a.shift = false
    board.input.scripts.OnMouseUp(board.input, "RightButton")
    board.mouseOver = false
    board:AimAt(physics.FOOT[1], physics.FOOT[2])
    board:Fire(0.95)
    Check(not board.aimOffset, "the fine-aim offset outlived the shot")
end)

Test("billiards: Replay plays the last shot again from where it started, then puts the table back", function()
    local a, board = PoolPractice("nine")
    local physics = a.ns.poolphysics
    Check(not a:Visible(board.replay), "Replay showed before any shot")
    board:Place(physics.HEAD[1] - 30, physics.HEAD[2])
    board:AimAt(physics.FOOT[1], physics.FOOT[2])
    board:Fire(0.95)
    Check(board.play and board.play.start == nil, "the shot's clock started before its first frame was drawn")
    Run(0.01)
    Check(board.play and board.play.start, "the shot's clock never started")
    for _ = 1, 200 do
        if not board:Busy() then break end
        Run(0.05)
    end
    local state = a.ns.match.Current().state
    if state.turn ~= 1 then
        for _ = 1, 300 do
            Run(0.1)
            if a.ns.match.Current().state.turn == 1 and not board:Busy() then break end
        end
    end
    state = a.ns.match.Current().state
    Check(a:Visible(board.replay), "no Replay after a shot")
    local shot = board.lastShot
    local log, floats = #board.history, 0
    local add = board.floatKit.Add
    board.floatKit.Add = function(kit, ...) floats = floats + 1 return add(kit, ...) end
    board.replay:Click()
    Check(board:Busy() and board.play.replay and not board:Mine() and not a:Visible(board.replay), "Replay didn't take over the table")
    Run(0.02)
    local cue = shot.before[0]
    if cue and not cue.down then
        Check(math.abs(board.balls[0].x - cue.x) < 30, "the replay didn't start from where the shot did")
    end
    for _ = 1, 200 do
        if not board:Busy() then break end
        Run(0.05)
    end
    Check(not board:Busy() and #board.history == log and floats == 0, "the replay added to the log or the floats")
    for n, ball in pairs(board.balls) do
        local b = state.balls[n]
        if b and not b.down then
            Check(ball:IsShown() and math.abs(ball.x - b.x) < 0.01 and math.abs(ball.y - b.y) < 0.01, "ball " .. n .. " didn't go back")
        end
    end
    Check(a:Visible(board.replay), "Replay went away after replaying")
    board.floatKit.Add = add
end)

Test("billiards: bank, combo and kick shots get a shout, fouls don't, and a break and run gets its own", function()
    local a, board = PoolPractice("nine")
    local state = a.ns.match.Current().state
    local shouts, headlines = {}, {}
    local add = board.floatKit.Add
    board.floatKit.Add = function(kit, key, text, color, big, x, y, ...)
        if key == "headline-name" then
            headlines[#headlines + 1] = { name = text, x = x, y = y }
        elseif key == "headline" then
            local last = headlines[#headlines]
            last.text, last.big, last.textY = text, big, y
            shouts[#shouts + 1] = text
        else
            shouts[#shouts + 1] = text
        end
        return add(kit, key, text, color, big, x, y, ...)
    end
    local function Shot(seat, events, verdict, extra)
        local action = { kind = "shot", seat = seat, before = {}, frames = { { t = 0 }, { t = 4 } },
            shot = { power = 500 }, events = events, verdict = verdict or { keep = true } }
        for k, v in pairs(extra or {}) do action[k] = v end
        events.pockets, events.hits, events.cushions = events.pockets or {}, events.hits or {}, events.cushions or {}
        shouts, headlines = {}, {}
        state.action = action
        board:Update(state, 1, true, nil)
        for _ = 1, 20 do
            if not board:Busy() then break end
            Run(0.05)
        end
        return table.concat(shouts, ",")
    end
    local bank = { first = 3, hits = { { 10, 0, 3, 500 } }, cushions = { { 40, 3, 300, 3 } }, pockets = { { 80, 3, 2 } } }
    Check(Shot(1, bank) == "Bank shot!", "no shout for a bank: " .. table.concat(shouts, ","))
    local h = headlines[1]
    Check(#headlines == 1 and h.text == "Bank shot!" and h.big == "huge" and h.x == 450 and h.y < h.textY
        and h.y > 100 and h.textY < 100 + 422, "the shout wasn't a headline over the middle of the table under the name")
    Check(h.name:find("Mali Gnosis") or h.name:find("You"), "the headline's name isn't the shooter: " .. tostring(h.name))
    local straight = { first = 3, hits = { { 10, 0, 3, 500 } }, cushions = { { 90, 3, 300, 3 } }, pockets = { { 80, 3, 2 } } }
    local kit = board.floatKit
    Check(Shot(1, bank, { foul = "scratch" }) == "Scratch", "a foul wasn't the headline")
    local showing = {}
    for _, entry in ipairs(kit.list) do showing[#showing + 1] = entry.key end
    Check(#kit.list == 2, "the last headline stayed under the new one: " .. table.concat(showing, ","))
    Check(Shot(1, straight) == "", "a straight-in shot got a shout")
    local combo = { first = 3, hits = { { 10, 0, 3, 500 }, { 30, 3, 5, 400 } }, pockets = { { 70, 5, 4 } } }
    Check(Shot(1, combo) == "Combo!", "no shout for a combo")
    local kick = { first = 3, cushions = { { 5, 0, 600, 5 } }, hits = { { 20, 0, 3, 400 } }, pockets = { { 60, 3, 1 } } }
    Check(Shot(1, kick) == "Kick shot!", "no shout for a kick")
    Check(not Shot(1, bank, { foul = "scratch" }):find("Bank"), "a foul got a shout")
    Shot(1, { first = 1, hits = { { 10, 0, 1, 900 } } }, { keep = true }, { breakShot = true })
    Shot(1, { first = 3, hits = { { 10, 0, 3, 500 } }, pockets = { { 60, 3, 2 } } })
    local won = Shot(1, { first = 9, hits = { { 10, 0, 9, 500 } }, pockets = { { 60, 9, 2 } } }, { keep = true }, { rackWinner = 1 })
    Check(won == "Break and run!", "a break and run wasn't the one headline: " .. won)
    Shot(1, { first = 1, hits = { { 10, 0, 1, 900 } } }, { keep = true }, { breakShot = true })
    Shot(2, { first = 3, hits = { { 10, 0, 3, 500 } } }, { keep = false })
    won = Shot(1, { first = 9, hits = { { 10, 0, 9, 500 } }, pockets = { { 60, 9, 2 } } }, { keep = true }, { rackWinner = 1 })
    Check(won == "Wins the rack!" and headlines[1].text == "Wins the rack!",
        "a break and run counted after the other player shot: " .. won)
    local both = Shot(1, { first = 3, hits = { { 10, 0, 3, 500 }, { 30, 3, 9, 400 } }, pockets = { { 70, 9, 4 } } },
        { keep = true }, { rackWinner = 1 })
    Check(#headlines == 1 and headlines[1].text == "Wins the rack!" and both:find("Combo!"),
        "a combo that won the rack didn't keep the win over the table and the shout by the plate: " .. both)
    state.result = { winner = 1, reason = "race" }
    local final = Shot(1, { first = 9, hits = { { 10, 0, 9, 500 } }, pockets = { { 60, 9, 2 } } }, { keep = true }, { rackWinner = 1 })
    Check(headlines[1] and headlines[1].text == "Wins the match!", "the last rack didn't say it won the match: " .. final)
    state.result = nil
    local row9 = board.row[9]
    Check(row9.flashAt, "the 9 didn't flash as it dropped")
    row9.flashAt = nil
    row9:Flash(0)
    Check(board:Replay() and board.play.replay, "Replay didn't start")
    for _ = 1, 20 do
        if not board:Busy() then break end
        Check(not row9.flashAt, "a replay flashed the balls again")
        Run(0.05)
    end
    Check(not row9.flashAt, "a replay flashed the balls again")
    board.floatKit.Add = add
end)

Test("8-ball: a call is for the pocket, so a combo into it counts; only your own balls get a shout", function()
    local a = Client("Mali Gnosis")
    local P = a.ns.games.billiards
    local function Table(callAll)
        local state = P.New(2, 1, 5, nil, "eight", { callAll = callAll })
        state.phase, state.inHand, state.open, state.groups = "play", false, false, { "solid", "stripe" }
        return state
    end
    -- The cue hits the 3, the 3 drives the 5 into pocket 4.
    local combo = { first = 3, rails = {}, hits = { { 10, 0, 3, 500 }, { 30, 3, 5, 400 } }, cushions = {},
        pockets = { { 70, 5, 4 } } }
    local state = Table(true)
    Check(P.Judge(state, 1, { call = { 3, 4 } }, combo).keep, "a combo into the called pocket didn't count")
    Check(not P.Judge(state, 1, { call = { 3, 2 } }, combo).keep, "a ball in a pocket that wasn't called counted")
    local theirs = { first = 3, rails = {}, hits = { { 10, 0, 3, 500 }, { 30, 3, 12, 400 } }, cushions = {},
        pockets = { { 70, 12, 4 } } }
    Check(not P.Judge(state, 1, { call = { 3, 4 } }, theirs).keep, "the other player's ball in the called pocket counted")
    for n = 1, 7 do state.balls[n].down = 1 end
    local eight = { first = 8, rails = {}, hits = { { 10, 0, 8, 500 } }, cushions = {}, pockets = { { 70, 8, 4 } } }
    Check(P.Judge(state, 1, { call = { 8, 4 } }, eight).wins == 1, "the called 8 didn't win")
    Check(P.Judge(state, 1, { call = { 8, 2 } }, eight).wins == 2, "the 8 in the wrong pocket didn't lose")
    local function Shout(state, events, call, extra)
        local action = { seat = 1, verdict = { keep = true }, shot = { call = call }, events = events }
        for k, v in pairs(extra or {}) do action[k] = v end
        return P.Shout(action, state)
    end
    Check(Shout(Table(false), combo) == "Combo!", "your combo onto your own ball got no shout")
    local both = { first = 3, rails = {}, hits = { { 10, 0, 3, 500 }, { 30, 3, 12, 400 } }, cushions = {},
        pockets = { { 50, 3, 1 }, { 70, 12, 4 } } }
    Check(Shout(Table(false), both) == nil, "knocking in the other player's ball was called a combo")
    Check(Shout(Table(true), combo, { 3, 2 }) == nil, "a combo into a pocket you didn't call got a shout")
    Check(Shout(Table(true), combo, { 3, 4 }) == "Combo!", "a combo into the called pocket got no shout")
    local open = Table(false)
    open.open, open.groups = true, {}
    Check(Shout(open, both) == "Combo!", "a combo on an open table got no shout")
    Check(Shout(Table(false), { first = 3, rails = {}, hits = { { 10, 0, 3, 500 }, { 30, 3, 8, 400 } }, cushions = {},
        pockets = { { 70, 8, 4 } } }, nil, { rackWinner = 1 }) == "Combo!", "a winning combo onto the 8 got no shout")
end)

Test("billiards: each house rule shows and is described only for its own type", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    a:Slash("")
    a:Button("New table"):Click()
    local window = a.env.MaliGuildGamesNewTable
    local function Pick(dropdown, label)
        dropdown:Click()
        for _, f in ipairs(a.frames) do
            if f.kind == "Button" and type(f.text) == "table" and f.text.text == label and a:Visible(f) then
                f:Click()
                return
            end
        end
        error("no menu row " .. label)
    end
    Pick(window.game, "Billiards")
    window.houseTab:Click()
    local kit = a.ns.tablekit
    Check(window.houseTab.fillColor == kit.MALI and window.tableTab.fillColor == kit.PLAIN,
        "the House rules tab isn't the lit one")
    local panel = window.housePanels.billiards
    local function Shown()
        local list = {}
        for _, row in ipairs(panel.rows) do
            if a:Visible(row) then list[#list + 1] = row.rule.key end
        end
        return table.concat(list, ",")
    end
    Pick(window.mode, "8-Ball")
    local eight, eightHeight = Shown(), window:GetHeight()
    Check(eight == "race,kitchen,callAll,theirs,pub", "8-ball house rules: " .. eight)
    local theirs, pub
    for _, row in ipairs(panel.rows) do
        if row.rule.key == "theirs" then theirs = row elseif row.rule.key == "pub" then pub = row end
    end
    Check(theirs:IsEnabled() and not theirs:GetChecked(), "the opponent's-ball rule should start off and open")
    pub:SetChecked(true)
    pub.scripts.OnClick(pub)
    Check(theirs:GetChecked() and not theirs:IsEnabled() and theirs.label.alpha < 1,
        "pub rules didn't tick and grey out the rule they cover")
    pub:SetChecked(false)
    pub.scripts.OnClick(pub)
    Check(theirs:IsEnabled() and not theirs:GetChecked(), "unticking pub rules didn't free the other rule")
    Pick(window.mode, "9-Ball")
    Check(Shown() == "race,kitchen,threeFoul,push", "9-ball house rules: " .. Shown())
    Check(window:GetHeight() < eightHeight, "the window didn't shrink for the shorter 9-ball rules")
    local last, lastHeight
    for _, row in ipairs(panel.rows) do
        if a:Visible(row) then
            local y = row.line.points[1][3]
            Check(y == (last and last - lastHeight or 0), "the 9-ball rules overlap or leave a gap")
            last, lastHeight = y, row.line:GetHeight()
        end
    end
    Check(window.house:GetHeight() >= -last + lastHeight, "the house rules run past their pane")
    Pick(window.mode, "8-Ball")
    Check(pub.line:GetHeight() > theirs.line:GetHeight(), "the pub rule's long description got no more room")
    local paneTop = -window.house.points[1][3]
    Check(paneTop + window.house:GetHeight() <= window:GetHeight() - 16 - 28 - 8,
        "the last house rule's description runs into the Create button")
    window.tableTab:Click()
    Check(window.tableTab.fillColor == kit.MALI and window.houseTab.fillColor == kit.PLAIN,
        "the Table tab isn't the lit one")
    Check(-window.body.points[1][3] + window.body:GetHeight() <= window:GetHeight() - 16 - 28 - 8,
        "the table options run into the Create button")
    Check(a.ns.TableRulesLabel("billiards", "threeFoul=0", "eight") == nil, "an 8-ball table describes the three-foul rule")
    Check(a.ns.TableRulesLabel("billiards", "threeFoul=0", "nine") == "No three-foul rule", "a 9-ball table lost its rule")
    Check(a.ns.TableRulesLabel("billiards", "callAll=1", "nine") == nil, "a 9-ball table describes calling every shot")
    Check(a.ns.TableRulesLabel("billiards", "callAll=1", "eight") == "Call every shot", "an 8-ball table lost its rule")
end)

Test("billiards: the lobby describes a table's rules for its own type only", function()
    local a, b = Pair()
    ListView(b)
    Check(a.ns.tables.Create("billiards", true, true, "nine", { callAll = true, threeFoul = false }), "no table")
    Run(3)
    local t = b.ns.tables.Get(a.ns.tables.Mine().id)
    b:Slash("")
    Run(1)
    local row = Find(b, function(f) return f.table == t and f.picture end)
    row.picture.scripts.OnEnter(row.picture)
    local tip = table.concat(b.base.GameTooltip.tipLines or {}, " | ")
    Check(tip:find("No three%-foul rule") and not tip:find("Call every shot"), "the lobby tooltip says: " .. tip)
end)

Test("billiards: the status says when to call on an open table and where ball in hand goes", function()
    local a, board = PoolPractice("eight", { callAll = true })
    local P = a.ns.games.billiards
    local state = a.ns.match.Current().state
    state.phase, state.turn, state.inHand, state.open = "play", 1, false, true
    Check(P.Status(state, 1):find("open") and P.Status(state, 1):find("Click a pocket"), "no call hint on an open table: "
        .. P.Status(state, 1))
    state.inHand, state.inKitchen = true, true
    Check(P.Status(state, 1):find("behind the line"), "ball in hand doesn't say behind the line")
    state.inKitchen = false
    Check(not P.Status(state, 1):find("behind the line"), "ball in hand anywhere says behind the line")
end)

Test("8-ball: if every solid and stripe goes down on an open table, both players are on the 8", function()
    local a = Client("Mali Gnosis")
    local P = a.ns.games.billiards
    local state = P.New(2, 1, 5, nil, "eight", {})
    state.phase, state.inHand, state.open = "play", false, true
    for n = 1, 15 do if n ~= 8 then state.balls[n].down = 1 end end
    state.balls[0] = { x = 200, y = 175 }
    state.balls[8] = { x = 500, y = 175 }
    local targets = P.Targets(state, 1)
    Check(#targets == 1 and targets[1] == 8 and P.Cleared(state, 1) and P.Cleared(state, 2), "the 8 isn't everyone's ball")
    local eight = { first = 8, rails = {}, hits = { { 10, 0, 8, 500 } }, cushions = {}, pockets = { { 70, 8, 3 } } }
    Check(P.Judge(state, 2, { call = { 8, 3 } }, eight).wins == 2, "the called 8 didn't win")
    Check(P.Judge(state, 2, {}, eight).wins == 1, "an uncalled 8 didn't lose")
    local fresh = P.New(2, 1, 5, nil, "eight", {})
    Check(not P.Cleared(fresh, 1), "a fresh rack reads as cleared")
    for _ = 1, 40 do
        if state.result or state.rack > 1 then break end
        local seat = P.Turn(state)
        P.Apply(state, seat, P.Bot(P.Load(P.Save(state)), seat, "normal"))
    end
    Check(state.rack > 1 or state.result, "the rack never ended")
end)

Test("9-ball: two fouls in a row show on the plate and in the log, and the third says why the rack went", function()
    local a, board = PoolPractice("nine")
    local state = a.ns.match.Current().state
    Check(state.threeFoul, "three fouls isn't on")
    local function Foul(fouls, winner)
        state.fouls[1] = fouls
        state.action = { kind = "shot", seat = 1, before = {}, frames = { { t = 0 }, { t = 4 } }, shot = { power = 500 },
            events = { pockets = {}, hits = {}, cushions = {} }, verdict = { foul = "missed" }, rackWinner = winner }
        board:Update(state, 1, true, nil)
        for _ = 1, 40 do
            if not board:Busy() then break end
            Run(0.05)
        end
    end
    Foul(1)
    Check(not board.plates[1].detail.text:find("2 fouls"), "one foul showed as two")
    Foul(2)
    Check(board.plates[1].detail.text:find("2 fouls"), "two fouls didn't show on the plate: " .. board.plates[1].detail.text)
    Check(board.history[#board.history]:find("on two fouls"), "no warning in the log: " .. board.history[#board.history])
    Foul(0, 2)
    local said = table.concat(board.history, "\n")
    Check(said:find("fouled three times in a row"), "the log didn't say why the rack went")
    Check(not board.plates[1].detail.text:find("2 fouls"), "the warning stayed after the fouls reset")
end)

Test("billiards: only a real bank or kick gets its shout: not the jaws, not the rail at the pocket, not a pinball", function()
    local a = Client("Mali Gnosis")
    local P = a.ns.games.billiards
    local function Shout(cushions, pocket, hits)
        return P.Shout({ seat = 1, verdict = { keep = true }, shot = {},
            events = { first = 3, hits = hits or { { 10, 0, 3, 500 } }, cushions = cushions, pockets = { { 80, 3, pocket } } } },
            { mode = "nine" })
    end
    Check(Shout({ { 40, 3, 300, 3 } }, 2) == "Bank shot!", "a one-rail bank across the table got no shout")
    Check(Shout({ { 30, 3, 300, 5 }, { 50, 3, 250, 3 } }, 6) == "Bank shot!", "a two-rail bank got no shout")
    Check(Shout({ { 70, 3, 300, 9 } }, 3) == nil, "clipping the jaw going in was called a bank")
    Check(Shout({ { 70, 3, 300, 2 } }, 3) == nil, "the rail at the pocket's end was called a bank")
    Check(Shout({ { 40, 3, 300, 1 }, { 60, 3, 100, 1 } }, 1) == nil, "running down the rail into the corner was called a bank")
    Check(Shout({ { 20, 3, 300, 3 }, { 40, 3, 300, 6 }, { 60, 3, 300, 2 } }, 1) == nil, "a ball off three rails was called a bank")
    Check(Shout({ { 40, 3, 300, 4 }, { 70, 3, 200, 13 } }, 6) == nil, "a rail at the pocket's end plus its jaw was called a bank")
    Check(Shout({ { 5, 0, 600, 8 } }, 1, { { 20, 0, 3, 400 } }) == nil, "the cue ball off a jaw was called a kick")
    Check(Shout({ { 5, 0, 600, 5 } }, 1, { { 20, 0, 3, 400 } }) == "Kick shot!", "a kick off a rail got no shout")
    -- Over Jester's own games, a bank is the odd shot, not two in every five.
    math.randomseed(7)
    local scoring, banks = 0, 0
    for game = 1, 30 do
        local state = P.New(2, 1, 300 + game, nil, game % 2 == 0 and "nine" or "eight", { race = "1" })
        for _ = 1, 120 do
            if state.result then break end
            local seat = P.Turn(state)
            P.Apply(state, seat, P.Bot(P.Load(P.Save(state)), seat, game % 3 == 0 and "easy" or "normal"))
            local action = state.action
            if action and action.kind == "shot" and next(action.events.pockets) and not action.breakShot
                and (action.verdict.keep or action.rackWinner == action.seat) then
                scoring = scoring + 1
                if P.Shout(action, state) == "Bank shot!" then banks = banks + 1 end
            end
        end
    end
    Check(scoring > 150, "too few scoring shots to judge: " .. scoring)
    Check(banks > 0 and banks / scoring < 0.08, string.format("%d banks in %d scoring shots", banks, scoring))
end)

Test("billiards: who says what: charge, sighs and laughs, cheers and congratulations, nod and no, thanks, a cry and a train", function()
    local a, board = PoolPractice("nine")
    local state = a.ns.match.Current().state
    Check(not board.speaker:Say(board.table, 1, "cheer", false), "a line spoke over Jester's hello")
    Run(4)
    local said = {}
    local say = board.speaker.Say
    board.speaker.Say = function(speaker, t, seat, emote, ...)
        said[#said + 1] = seat .. emote
        return say(speaker, t, seat, emote, ...)
    end
    local function Shot(seat, extra, events, verdict)
        local action = { kind = "shot", seat = seat, before = {}, frames = { { t = 0 }, { t = 4 } }, shot = { power = 500 },
            events = events or { pockets = {}, hits = { { 10, 0, 3, 500 } }, cushions = {} }, verdict = verdict or { keep = true } }
        for k, v in pairs(extra or {}) do action[k] = v end
        action.events.pockets, action.events.cushions = action.events.pockets or {}, action.events.cushions or {}
        said = {}
        state.action = action
        board:Update(state, 1, true, nil)
        for _ = 1, 40 do
            if not board:Busy() then break end
            Run(0.05)
        end
        Run(4)
        return table.concat(said, ",")
    end
    local function Choice(seat, kind)
        said = {}
        state.action = { kind = kind, seat = seat }
        board:Update(state, 1, true, nil)
        Run(0.5)
        return table.concat(said, ",")
    end
    Check(Shot(1, { breakShot = true, shot = { power = 900 } }) == "1charge", "no charge on a hard break")
    Check(Shot(1, { breakShot = true, shot = { power = 500 } }) == "", "a soft break got a charge")
    local scratch = { pockets = { { 30, 0, 2 } }, hits = { { 10, 0, 3, 500 } } }
    local heard = {}
    for i = 1, 6 do heard[i] = Shot(1, nil, scratch, { foul = "scratch" }) end
    Check(heard[1] == "1sigh" and heard[2] == "1sigh,2laugh" and heard[3] == "1sigh" and heard[4] == "1sigh,2laugh"
        and heard[6] == "1sigh,2rasp", "scratches: " .. table.concat(heard, " | "))
    local bank = { first = 3, hits = { { 10, 0, 3, 500 } }, cushions = { { 40, 3, 300, 3 } }, pockets = { { 80, 3, 2 } } }
    Check(Shot(1, nil, bank) == "1cheer", "the first shout wasn't the shooter's cheer")
    Check(Shot(1, nil, bank) == "2congratulate", "the second shout wasn't the other player's congratulations")
    Check(Shot(1, nil, bank) == "1cheer", "the shouts didn't take turns")
    Check(Choice(2, "accept") == "2nod" and Choice(1, "giveback") == "1no", "no nod or no for the push-out choice")
    local nine = { first = 9, hits = { { 10, 0, 9, 500 } }, pockets = { { 60, 9, 2 } } }
    local runs = {}
    for i = 1, 2 do
        Shot(1, { breakShot = true })
        runs[i] = Shot(1, { rackWinner = 1 }, nine)
    end
    Check(runs[1] == "1cheer" and runs[2] == "1train", "break and runs: " .. table.concat(runs, " | "))
    Shot(2, { breakShot = true })
    Check(Shot(1, { rackWinner = 1 }, nine) == "1cheer", "a rack won after the other player shot wasn't a cheer")
    state.result = { winner = 1, reason = "race" }
    Check(Shot(1, { rackWinner = 1 }, nine) == "1thank", "the match winner didn't give thanks: " .. table.concat(said, ","))
    state.mode = "eight"
    local eight = { first = 8, hits = { { 10, 0, 8, 500 } }, pockets = { { 60, 8, 2 } } }
    Check(Shot(1, { rackWinner = 2 }, eight, { keep = false, foul = "early eight" }) == "1cry,2thank",
        "losing the match on the 8: " .. table.concat(said, ","))
    state.mode, state.result = "nine", nil
    board.speaker.Say = say
end)

Test("billiards: Jester thinks only once the table is still, in small slices, pauses before he shoots and lines up his cue first", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    math.randomseed(31)
    local P, physics = a.ns.games.billiards, a.ns.poolphysics
    local board
    local starts, busyStarts, sliced, unsliced = 0, 0, 0, 0
    local bot = P.Bot
    P.Bot = function(...)
        starts = starts + 1
        if board and board:Busy() then busyStarts = busyStarts + 1 end
        return bot(...)
    end
    local shoot = physics.Shoot
    physics.Shoot = function(balls, shot, every, pause)
        local _, main = coroutine.running()
        if not main then
            if pause then sliced = sliced + 1 else unsliced = unsliced + 1 end
        end
        return shoot(balls, shot, every, pause)
    end
    a.ns.tables.CreatePractice("billiards", "normal", "nine", { race = "2" }, 1)
    Run(1)
    board = GameBoard(a, "billiards")
    local gaps, previewed, unpreviewed, seen = {}, 0, 0, nil
    local shownAt, lastWait
    for _ = 1, 3000 do
        local match = a.ns.match.Current()
        if match.result or #gaps >= 6 then break end
        local action = match.state.action
        if action ~= seen then
            if action and action.kind == "shot" and action.seat == 2 and shownAt and lastWait then
                gaps[#gaps + 1] = { a.env.GetTime() - shownAt, lastWait }
            end
            seen = action
            shownAt, lastWait = a.env.GetTime(), nil
            if P.Turn(match.state) == 2 and not match.result then
                lastWait = (action and action.frames and #action.frames * 4 / 240 or 0) + 1.6
                    + (match.state.inHand and 0.5 or 0)
            end
        end
        if board.preview and not board.play and P.Turn(match.state) == 2 then
            board.sawPreview = true
        end
        if action ~= seen then
        elseif action and action.seat == 2 and action.kind == "shot" and board.play and not board.countedPreview then
            board.countedPreview = true
            if board.sawPreview then previewed = previewed + 1 else unpreviewed = unpreviewed + 1 end
            board.sawPreview = nil
        elseif not board.play then
            board.countedPreview = nil
        end
        if not PoolTurn(a) then Run(0.05) end
    end
    P.Bot, physics.Shoot = bot, shoot
    Check(starts > 0, "Jester never thought")
    Check(busyStarts == 0, "Jester started thinking while a shot was still showing (" .. busyStarts .. " times)")
    Check(sliced > 0 and unsliced == 0, "Jester's shots weren't simulated in slices: " .. sliced .. " sliced, " .. unsliced .. " whole")
    Check(#gaps >= 2, "too few of Jester's shots to time")
    for _, gap in ipairs(gaps) do
        Check(gap[1] >= gap[2] - 0.06, string.format("Jester shot %.2f s after the last shot appeared; it rolls and waits %.2f s", gap[1], gap[2]))
        Check(gap[1] <= gap[2] + 0.8 + 0.3, string.format("Jester took %.2f s, longer than the pause and spread allow", gap[1]))
    end
    Check(previewed > 0 and unpreviewed == 0, "Jester's cue didn't line up before his shots: " .. previewed .. " shown, "
        .. unpreviewed .. " not")
end)

Test("billiards: Jester's paced wait adds half a second with ball in hand, and the preview ends with the shot", function()
    local a = Client("Mali Gnosis")
    local P = a.ns.games.billiards
    local plain = P.BotWait({ action = { frames = { 1, 2, 3, 4, 5, 6 } } })
    local inHand = P.BotWait({ action = { frames = { 1, 2, 3, 4, 5, 6 } }, inHand = true })
    Check(math.abs(plain - (24 / 240 + P.botPace)) < 1e-9 and P.botPace >= 1.6, "the wait isn't the roll and the pace: " .. plain)
    Check(math.abs(inHand - plain - 0.5) < 1e-9, "ball in hand didn't add half a second")
    a:Login()
    Run(3)
    a.ns.tables.CreatePractice("billiards", "normal", "nine", nil, 1)
    Run(1)
    local board = GameBoard(a, "billiards")
    local state = a.ns.match.Current().state
    local physics = a.ns.poolphysics
    board:Preview(2, P.ShotMove({ dx = 1000, dy = 0, power = 600, follow = 0, side = 0,
        cx = math.floor((physics.HEAD[1] - 20) * physics.GRID), cy = math.floor(physics.HEAD[2] * physics.GRID) }))
    Check(board.preview, "no preview from Jester's move")
    Run(0.6)
    Check(board.cue:IsShown() and board.cueShadow:IsShown(), "Jester's cue and its shadow didn't show while he lined up")
    Check(math.abs(board.preview.target) < 1e-6 and math.abs(board.preview.from) > 0.3,
        "the cue doesn't swing onto Jester's line from off it")
    state.action = { kind = "shot", seat = 2, before = {}, frames = { { t = 0 }, { t = 4 } }, shot = { power = 600 },
        events = { pockets = {}, hits = {}, cushions = {} }, verdict = { keep = false } }
    board:Update(state, 1, false, nil)
    Check(not board.preview, "the preview stayed after the shot came in")
end)

Test("billiards: room first, the table matches it, ball sets change only the material, and each table has its own cue", function()
    local a, board = PoolPractice("nine")
    local P = a.ns.games.billiards
    local keys = {}
    for i, option in ipairs(P.options) do keys[i] = option.key end
    Check(keys[1] == "room" and keys[2] == "deck" and keys[3] == "balls" and keys[4] == "cue",
        "options out of order: " .. table.concat(keys, ","))
    Check(P.options[4].default == "table" and P.options[4].choices[1][2] == "Match the table", "the cue doesn't match the table by default")
    Check(board.next.label.text == "Highlight targets", "the highlight button reads " .. tostring(board.next.label.text))
    Check(P.options[1].default == "cardroom" and P.options[2].default == "room" and P.options[3].default == "table",
        "the defaults aren't Card Room, Match the room and Match the table")
    Check(P.options[2].choices[1][1] == "room" and P.options[2].choices[1][2] == "Match the room", "no Match the room")
    local tables = {}
    for _, choice in ipairs(P.options[2].choices) do tables[#tables + 1] = choice[1] end
    Check(table.concat(tables, ",") == "room,classic,mali,tavern,fel,frost,green,violet,crimson,moss,ice",
        "tables: " .. table.concat(tables, ","))
    Check(P.options[3].choices[1][1] == "table" and P.options[3].choices[1][2] == "Match the table", "no Match the table for balls")
    local sets = {}
    for i = 2, #P.options[3].choices do sets[#sets + 1] = P.options[3].choices[i][1] end
    Check(table.concat(sets, ",") == "standard,glass,pearl,vintage,neon", "ball sets: " .. table.concat(sets, ","))
    local function Set(key, value)
        a.ns.SetGameOption("billiards", key, value)
        board:Dress()
    end
    local function Cue() return board.cueTex.texture or "" end
    for room, deck in pairs({ cardroom = "classic", lounge = "mali", tavern = "tavern", felden = "fel", terrace = "frost" }) do
        Set("room", room)
        Check(board.deck == deck and Cue():find("cue%-" .. deck .. "$"), "room " .. room .. " didn't bring its table and cue: "
            .. tostring(board.deck) .. " " .. Cue())
    end
    Set("room", "tavern")
    Set("deck", "frost")
    Check(board.deck == "frost" and board.roomKey == "tavern" and Cue():find("cue%-frost$"),
        "a table chosen apart from the room didn't stick")
    Set("room", "deck")
    Set("deck", "deck")
    Check(board.roomKey == "cardroom" and board.deck == "classic", "an old saved choice didn't fall back to the Card Room")
    Set("deck", "room")
    Set("room", "tavern")
    Set("cue", "fel")
    Check(Cue():find("cue%-fel$") and board.deck == "tavern", "a chosen cue didn't replace the table's own")
    Set("room", "terrace")
    Check(Cue():find("cue%-fel$"), "the chosen cue went back to the table's when the room changed")
    Set("cue", "table")
    Check(Cue():find("cue%-frost$"), "Match the table didn't bring the table's cue back")
    -- Match the table brings each table's own balls.
    for room, set in pairs({ cardroom = "standard", lounge = "neon", tavern = "vintage", felden = "glass", terrace = "neon" }) do
        Set("room", room)
        Check(board.ballSetShown == set, room .. "'s table didn't bring its balls: " .. tostring(board.ballSetShown))
    end
    Set("room", "tavern")
    local rail = board.tinted.rail[1]
    Check(#board.tinted.rail >= 4 + 2 + 8 and #board.tinted.diamond == 18 and #board.tinted.glow > 0, "table pieces missing")
    -- The rooms' own tables have rails of their own, drawn with their corners; the
    -- first tables tint the shared wood and show its caps.
    local function Rails(pattern)
        for _, texture in ipairs(board.tinted.rail) do
            if not tostring(texture.texture):find(pattern) then return false end
        end
        for _, texture in ipairs(board.tinted.diamond) do
            if not tostring(texture.texture):find(pattern) then return false end
        end
        return true
    end
    Check(Rails("table\\oak\\") and not board.tinted.caps[1]:IsShown() and select(2, rail:GetVertexColor()) == 1,
        "the Tavern's table doesn't have its oak rails")
    Set("room", "felden")
    Check(Rails("table\\obsidian\\") and board.tinted.glow[1]:IsShown(), "the Eldritch table lost its rails or its glow")
    local gem = board.tinted.diamond[1]
    local r, g, b = gem:GetVertexColor()
    Check(gem:GetWidth() > 15 and gem.blend == "ADD" and b == 1 and r > g, "the Eldritch sights aren't big purple gems")
    Set("deck", "crimson")
    Check(gem:GetWidth() < 10 and gem.blend == "BLEND", "Crimson's sights kept the gems' size")
    Check(Rails("table\\[a-z%-]+$") and board.tinted.caps[1]:IsShown() and select(2, rail:GetVertexColor()) < 1,
        "Crimson didn't go back to the tinted wood and its caps")
    for _, texture in ipairs(board.tinted.rail) do
        if texture.uv then
            Check(table.concat(texture.coords or {}, ",") == table.concat(texture.uv, ","),
                "a strip lost its place in the grain when its picture changed")
        end
    end
    Check(board.ballSetShown == "vintage", "Crimson didn't bring the Tavern's balls")
    Set("deck", "room")
    Set("room", "tavern")
    Check(not board.tinted.glow[1]:IsShown(), "the glow showed on a table that has none")
    local ball3, ball11 = board.balls[3], board.balls[11]
    Set("balls", "standard")
    local colour3 = { ball3.disc:GetVertexColor() }
    for _, set in ipairs(sets) do
        Set("balls", set)
        Check(board.ballSetShown == set and ball3.disc.texture:find("balls%-" .. set .. "$")
            and ball3.shadowTex.texture:find("balls%-" .. set .. "$"), "the " .. set .. " set didn't change the material")
        Check(ball3.finish:IsShown() == (set ~= "standard"), "the " .. set .. " finish layer is wrong")
    end
    Set("balls", "glass")
    Check(ball3.finish.blend == "ADD", "glass isn't lit additively")
    Set("balls", "neon")
    Check(ball3.shadowTex.blend == "ADD", "neon balls don't glow onto the cloth")
    local r3, g3, b3 = ball3.finish:GetVertexColor()
    local band = { ball11.band:GetVertexColor() }
    Check(r3 > b3 and band[1] > band[3], "neon lost the 3 and 11 reds")
    local maroonGlow = { board.balls[7].finish:GetVertexColor() }
    local maroon = { board.balls[7].disc:GetVertexColor() }
    Check(maroonGlow[1] / maroon[1] < r3 / ball3.disc.vertex[1] - 0.1,
        "neon maroon glows as strongly as red, so it reads as red")
    Set("balls", "standard")
    local again = { ball3.disc:GetVertexColor() }
    Check(math.abs(again[1] - colour3[1]) < 1e-6 and math.abs(again[2] - colour3[2]) < 1e-6, "Standard didn't put the colours back")
    Check(ball3.shadowTex.blend ~= "ADD", "Standard kept the neon glow")
end)

Test("billiards: the table pieces stay inside their pictures and on the table's edge", function()
    local a, board = PoolPractice("nine")
    local seen = 0
    for _, list in pairs(board.tinted) do
        for _, texture in ipairs(list) do
            local coords = texture.coords
            if coords then
                for _, c in ipairs(coords) do
                    Check(c >= -1e-6 and c <= 1 + 1e-6, "a piece reads past the end of its picture")
                end
                seen = seen + 1
            end
            Check(not texture.subLevel or (texture.subLevel >= -8 and texture.subLevel <= 7), "a piece is outside the layer levels")
        end
    end
    Check(seen > 20, "too few strips to check: " .. seen)
    local order = { cushion = 3, rail = 4, caps = 5, glow = 6, diamond = 7 }
    for name, level in pairs(order) do
        for _, texture in ipairs(board.tinted[name]) do
            Check(texture.subLevel == level, name .. " piece drawn at level " .. tostring(texture.subLevel) .. ", not " .. level)
        end
    end
    local corners = 0
    for _, texture in ipairs(board.tinted.glow) do
        if texture.texture:find("corner%-") or texture.texture:find("side%-") then corners = corners + 1 end
    end
    Check(corners == 6, "the glow has no corner and side pieces: " .. corners)
end)

Test("a guest's lost move still reaches the host after the guest has moved again", function()
    math.randomseed(5)
    local clients = SpadesTable({ "Mali Gnosis", "Ithras Grimvalor", "Cara Wynd" })
    local a, b, c = clients[1], clients[2], clients[3]
    -- Cara finishes a trick she takes, so she moves twice in a row; the first of
    -- the two is lost on its way to the host. Its resend should bring it in a
    -- few seconds, without waiting for Cara to give up and resync.
    local armed, lostSeq, lostAt, arrived = false, nil, nil, nil
    world.drop = function(text, to, _, from)
        if armed and not lostSeq and from == c and to == a and text:find(":MOVE:") then
            lostSeq, lostAt = tonumber(text:match(":MOVE:[^:]*:%d+:(%d+):")), a.env.GetTime()
            return true
        end
        return lostSeq and from == c and to == a and text:find(":MOVE:") and tonumber(text:match(":MOVE:[^:]*:%d+:(%d+):")) == lostSeq
            and a.env.GetTime() - lostAt < 1 or false
    end
    PlaySpades(clients, 1200, function()
        local state, S = c.ns.match.Current().state, c.ns.games.spades
        if not armed and state.phase == "play" and state.turn == 3 and #S.Trick(state) == 3 then
            local move = S.Choose(state, 3, "normal")
            local trick = S.Trick(state)
            trick[4] = { seat = 3, card = move:sub(2) }
            if S.Rules(state):Winner(trick) == 3 then armed = true end
        end
        if lostSeq and not arrived and a.ns.match.Current().seq >= lostSeq then arrived = a.env.GetTime() end
        return a.ns.match.Current().state.hand >= 2
    end)
    world.drop = nil
    Run(10)
    Check(lostSeq, "Cara never took a trick")
    Check(arrived and arrived - lostAt < 8, "the lost move took " .. tostring(arrived and (arrived - lostAt)) .. "s to reach the host")
    Check(a.ns.match.Current().state.hand >= 2, "the game stalled after the host missed Cara's move")
    Check(SpadesSave(b) == SpadesSave(a) and SpadesSave(c) == SpadesSave(a), "the table split")
end)

Test("a guest whose moves never reach the host keeps asking for the host's copy, and play goes on", function()
    math.randomseed(6)
    local clients = SpadesTable({ "Mali Gnosis", "Ithras Grimvalor", "Cara Wynd" })
    local a, b, c = clients[1], clients[2], clients[3]
    -- Everything Cara sends the host is lost for a long while: her moves, their
    -- resends, and her asks for the host's copy.
    local from
    world.drop = function(text, to, _, sender)
        return from and sender == c and to == a and a.env.GetTime() - from < 40
            and (text:find(":MOVE:") or text:find(":SYNC")) and true or false
    end
    PlaySpades(clients, 1500, function()
        local state = c.ns.match.Current().state
        if not from and state.phase == "play" and state.turn == 3 then from = a.env.GetTime() end
        return a.ns.match.Current().state.hand >= 2
    end)
    world.drop = nil
    Run(15)
    Check(from, "Cara never had a turn")
    Check(a.ns.match.Current().state.hand >= 2, "the table never got past Cara's lost moves")
    Check(SpadesSave(b) == SpadesSave(a) and SpadesSave(c) == SpadesSave(a), "the table split")
end)

Test("log is capped and saved", function()
    local a = Client("Mali Gnosis")
    a:Login()
    for _ = 1, 400 do a.ns.comm.Log("x") end
    Check(#a.env.MaliGuildGamesDB.log == 300, "log not capped")
end)

Test("game buttons sit in the title bar beside the icons, the title stops short of them, and the chat has more room", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    a.ns.tables.CreatePractice("chess", "easy")
    Run(1)
    local window = a.env.MaliGuildGamesGamechess
    local kit = a.ns.tablekit
    local resign, offer = window.resign, window.offer
    Check(a:Visible(resign) and a:Visible(offer) and resign.parent == window and offer.parent == window,
        "Resign and Offer draw aren't up in the title bar")
    local p, q = resign.points[1], offer.points[1]
    Check(p[1] == "RIGHT" and p[2] == window.help and p[3] == "LEFT", "Resign isn't just left of the help button")
    Check(q[1] == "RIGHT" and q[2] == resign and q[3] == "LEFT", "Offer draw isn't just left of Resign")
    Check(resign.fillColor == kit.STOP and offer.fillColor == kit.PLAIN, "Resign isn't red, or Offer draw isn't plain")
    local stop
    for _, point in ipairs(window.title.points) do
        if point[1] == "RIGHT" then stop = point[2] end
    end
    Check(stop == offer and window.title.wordWrap == false, "the title doesn't stop short of the buttons on one line")
    resign:Click()
    Run(0.1)
    Check(resign:GetText() == "Really resign?" and resign:GetWidth() > 76 and offer.points[1][2] == resign,
        "the question didn't widen Resign with Offer draw kept beside it")
    Run(3)
    Check(resign:GetText() == "Resign" and resign:GetWidth() == 76, "Resign didn't go back to its own size")
    Check(not a:Visible(window.rematch) and not a:Visible(window.ask), "after-game buttons showing mid-game")
    a.ns.match.Resign()
    Run(2)
    Check(a:Visible(window.rematch) and window.rematch.points[1][2] == window.help, "Rematch didn't take Resign's place")
end)

Test("welcome: the first lobby of a session brings the tips, until the box is ticked", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    a:Slash("")
    Run(0.5)
    local welcome = a.env.MaliGuildGamesWelcome
    Check(welcome and a:Visible(welcome) and a:Text("^Welcome to Mali's Tavern!$"), "no welcome with the first lobby")
    for _, tip in ipairs({ "gear on the lobby and every game", "%? explains the rules", "%+ seat to join a game",
        "minimap button or type /mgg", "Lobby chat is its own chat", "logged by Blizzard" }) do
        Check(a:Text(tip), "the welcome doesn't say: " .. tip)
    end
    Check(welcome.floor.key == "lounge" and not welcome.never:GetChecked(), "the welcome isn't on the lobby's floor, unticked")
    a:Button("Let's play!"):Click()
    Check(not a:Visible(welcome) and not a.env.MaliGuildGamesDB.hideWelcome, "Let's play didn't just close it")
    a:Slash("")
    a:Slash("")
    Run(0.5)
    Check(a:Visible(a.ns.lobbyWindow) and not a:Visible(welcome), "the welcome came back in the same session")

    local a2 = Client("Mali Gnosis")
    a2.env.MaliGuildGamesDB = a.env.MaliGuildGamesDB
    a2:Login()
    Run(3)
    a2:Slash("")
    Run(0.5)
    welcome = a2.env.MaliGuildGamesWelcome
    Check(welcome and a2:Visible(welcome), "the welcome didn't come back next session with the box unticked")
    welcome.never:Click()
    welcome:Hide()
    Check(a2.env.MaliGuildGamesDB.hideWelcome == true, "ticking the box and closing didn't remember it")

    local a3 = Client("Mali Gnosis")
    a3.env.MaliGuildGamesDB = a2.env.MaliGuildGamesDB
    a3:Login()
    Run(3)
    a3:Slash("")
    Run(0.5)
    welcome = a3.env.MaliGuildGamesWelcome
    Check(not welcome or not a3:Visible(welcome), "the welcome showed after the box was ticked")
    a3.ns.db.lobbyRoom = "felden"
    a3:Slash("welcome")
    Run(0.5)
    welcome = a3.env.MaliGuildGamesWelcome
    Check(welcome and a3:Visible(welcome) and welcome.never:GetChecked(), "/mgg welcome didn't bring it back, ticked")
    Check(welcome.floor.key == "felden", "the welcome didn't follow the lobby's room")
    welcome.never:Click()
    a3:Button("Let's play!"):Click()
    Check(a3.env.MaliGuildGamesDB.hideWelcome == nil, "unticking the box didn't bring the welcome back for next time")
end)

Test("New table: Your table while seated, Back to table while watching, and an open window comes to the front", function()
    local a, b = Pair()
    a:Slash("")
    Run(1)
    local lobby = a.ns.lobbyWindow
    local button = lobby.create
    local kit = a.ns.tablekit
    local function Raise(window)
        for _, hook in ipairs(window.hooks.OnMouseDown or {}) do hook(window) end
    end
    Check(button:GetText() == "New table" and button:IsEnabled() and button.fillColor == kit.GO, "not a green New table to start")
    button:Click()
    local newTable = a.env.MaliGuildGamesNewTable
    Check(newTable and a:Visible(newTable), "New table didn't open")
    Raise(lobby)
    Check(Above(lobby, newTable), "the lobby didn't come up over New table")
    button:Click()
    Check(Above(newTable, lobby), "an open New table didn't come to the front")
    newTable:Hide()

    Check(a.ns.tables.Create("chess", true, true), "no table")
    Run(2)
    Check(button:GetText() == "Your table" and button:IsEnabled() and button.fillColor == kit.MALI,
        "not a purple Your table while hosting: " .. tostring(button:GetText()))
    local tableWindow = a.ns.tableWindow
    Raise(lobby)
    Check(Above(lobby, tableWindow), "the lobby didn't come up over the table")
    button:Click()
    Check(a:Visible(tableWindow) and Above(tableWindow, lobby), "Your table didn't bring the table to the front")
    Check(not a:Visible(newTable), "Your table opened New table")
    Raise(lobby)
    a.ns.ShowTable(a.ns.tables.Mine())
    Check(Above(tableWindow, lobby), "clicking your own table didn't bring its open window to the front")
    a.ns.tables.Leave()
    Run(3)
    Check(button:GetText() == "New table" and button.fillColor == kit.GO, "not New table after leaving: " .. tostring(button:GetText()))

    Check(b.ns.tables.Create("darts", true, true), "b has no table")
    Run(3)
    Check(a.ns.tables.Watch(b.ns.tables.Mine().id), "a couldn't watch")
    Run(3)
    Check(button:GetText() == "Back to table" and button:IsEnabled(), "not Back to table while watching: " .. tostring(button:GetText()))
    tableWindow:Hide()
    button:Click()
    Check(a:Visible(tableWindow) and Above(tableWindow, lobby), "Back to table didn't bring the watched table forward")
    a.ns.tables.Leave()
    Run(3)

    a.ns.tables.CreatePractice("chess", "easy")
    Run(2)
    local game = a.env.MaliGuildGamesGamechess
    Check(button:GetText() == "Your table", "not Your table at practice: " .. tostring(button:GetText()))
    game:Hide()
    Raise(lobby)
    button:Click()
    Check(a:Visible(game) and Above(game, lobby), "Your table didn't bring the game back to the front")
end)

Test("resigning a game that plays on: practice ends it, and out at a guild table the button is Leave", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    a.ns.tables.CreatePractice("holdem", "normal", "cash", { chips = "1000", blinds = "10" }, 3)
    Run(2)
    local window = a.env.MaliGuildGamesGameholdem
    local seat = a.ns.match.MySeat()
    window.resign:Click()
    window.resign:Click()
    Run(1)
    local result = a.ns.match.Current().result
    Check(result and result.resigned == seat and result.winner and result.winner ~= seat,
        "resigning at practice didn't end the game")
    local stacks, best = a.ns.match.Current().state.stacks, nil
    for s = 1, 4 do
        if s ~= seat and (not best or stacks[s] > stacks[best]) then best = s end
    end
    Check(result.winner == best, "the biggest stack didn't win")
    Check(not window.resign:IsShown(), "Resign came back after the game ended")

    local mali, ithras, kesh = Client("Mali Gnosis"), Client("Ithras Grimvalor"), Client("Kesh Ironvow")
    for _, client in ipairs({ mali, ithras, kesh }) do client:Login() end
    Run(10)
    Check(mali.ns.tables.Create("holdem", true, true, "cash", { chips = "1000", blinds = "10" }), "no table")
    Run(2)
    local id = mali.ns.tables.Mine().id
    Check(ithras.ns.tables.Sit(id, 0), "Ithras didn't sit")
    Run(3)
    Check(kesh.ns.tables.Sit(id, 0), "Kesh didn't sit")
    Run(3)
    Check(mali.ns.tables.Start(), "the game didn't start")
    Run(3)
    local guest = ithras.env.MaliGuildGamesGameholdem
    Check(guest.resign:GetText() == "Resign", "not Resign while still in: " .. tostring(guest.resign:GetText()))
    guest.resign:Click()
    guest.resign:Click()
    Run(3)
    Check(not ithras.ns.match.Current().result and not mali.ns.match.Current().result, "the game ended for the rest")
    Check(guest.resign:IsShown() and guest.resign:GetText() == "Leave", "out of the game, the button isn't Leave: "
        .. tostring(guest.resign:IsShown()) .. " " .. tostring(guest.resign:GetText()))
    guest.resign:Click()
    guest.resign:Click()
    Run(3)
    Check(not ithras.ns.tables.Where("Ithras Grimvalor"), "Leave didn't take Ithras from the table")
    Check(not mali.ns.match.Current().result, "Ithras leaving ended the game")
end)

local function Finale(client, id)
    local window = client.env["MaliGuildGamesGame" .. id]
    return window, window and window.plaque, window and window.fx
end

local function Shown(fx)
    local n = 0
    for i = 1, fx.count or 0 do
        if fx.pieces[i]:IsShown() then n = n + 1 end
    end
    return n
end

local function LastSound(client)
    local list = client.soundFiles or {}
    return list[#list] and list[#list].path or ""
end

Test("finale: a plaque with the result and what's next, confetti and a fanfare for the winner, a quiet loss", function()
    local a, b, id = Game()
    local d = Client("Lyra Fenwick")
    d:Login()
    Run(6)
    Check(d.ns.tables.Watch(id), "d couldn't watch")
    Run(3)
    b.env.UnitFactionGroup = function() return "Horde" end
    a.soundFiles, b.soundFiles, d.soundFiles = {}, {}, {}
    b.ns.match.Resign()
    Run(1)
    local window, plaque = Finale(a, "chess")
    Check(not (plaque and plaque:IsShown()), "the plaque didn't wait for the last move to be seen")
    Run(1)
    window, plaque = Finale(a, "chess")
    local fx = window.fx
    Check(plaque and a:Visible(plaque) and plaque.title.text == "You win!" and plaque.line.text == "Ithras resigned",
        "winner's plaque: " .. tostring(plaque and plaque.title.text) .. " / " .. tostring(plaque and plaque.line.text))
    Check(Above(plaque, window.board), "the plaque isn't over the board")
    Check(plaque.left:IsShown() and plaque.left:GetText() == "Rematch" and plaque.left:IsEnabled()
        and plaque.right:GetText() == "Close table", "the host's buttons: " .. plaque.left:GetText() .. ", " .. plaque.right:GetText())
    Check(fx and a:Visible(fx) and fx.win and fx.count >= 300 and fx.rays:IsShown() and fx.stars > 0, "no celebration for the winner")
    Check(LastSound(a):find("result\\win%-brass%.ogg$"), "the winner's fanfare: " .. LastSound(a))
    Run(0.4)
    local moving = Shown(fx)
    Check(moving > 100, "confetti isn't flying: " .. moving)
    local first = fx.pieces[1]
    local function At(piece) local last = piece.points and piece.points[#piece.points] return last and last[5] end
    local y1 = At(first)
    Run(0.2)
    local y2 = At(first)
    Check(y1 and y2 and y1 ~= y2, "a piece of confetti didn't move")

    local bw, bp = Finale(b, "chess")
    Check(bp and b:Visible(bp) and bp.title.text == "Mali wins" and bp.line.text == "You resigned",
        "loser's plaque: " .. tostring(bp and bp.title.text) .. " / " .. tostring(bp and bp.line.text))
    Check(bp.left:GetText() == "Ask for rematch" and bp.right:GetText() == "Leave table", "the guest's buttons")
    Check(bw.fx and not bw.fx.win and bw.fx.count == 26 and bw.fx.dim:IsShown() and not bw.fx.rays:IsShown(),
        "the loss wasn't the quiet version")
    Check(LastSound(b):find("result\\lose%-drums%.ogg$"), "the other side's loss sound: " .. LastSound(b))

    local dw, dp = Finale(d, "chess")
    Check(dp and d:Visible(dp) and dp.title.text == "Mali wins" and not dp.left:IsShown()
        and dp.right:GetText() == "Stop watching", "the watcher's plaque")
    Check(not (dw.fx and d:Visible(dw.fx)) and #d.soundFiles == 0, "a watcher got the celebration")

    bp.close.scripts.OnClick(bp.close)
    b.ns.RefreshGame()
    Check(not b:Visible(bp), "the x didn't put the plaque away")

    a.ns.finale.Refresh(window, a.ns.tables.Mine(), a.ns.match.Current(), true)
    Check(not a:Visible(plaque), "the plaque didn't step aside for a replay")
    local start = fx.start
    a.ns.finale.Refresh(window, a.ns.tables.Mine(), a.ns.match.Current(), false)
    Check(a:Visible(plaque) and fx.start == start, "after a replay the plaque didn't come back, or celebrated again")

    Run(5)
    Check(not a:Visible(fx) and fx.scripts.OnUpdate == nil and Shown(fx) == 0, "the effects didn't stop")
    Check(a:Visible(plaque), "the plaque went away with the confetti")

    plaque.left.scripts.OnClick(plaque.left)
    Run(4)
    Check(a.ns.match.Current() and not a.ns.match.Current().result and not a:Visible(plaque), "the rematch didn't clear the plaque")
    a.ns.db.gameSounds = false
    a.soundFiles = {}
    b.ns.match.Resign()
    Run(3)
    Check(a:Visible(plaque) and plaque.title.text == "You win!" and #a.soundFiles == 0, "a fanfare played with game sounds off")
end)

Test("finale: the glow's ring sits on the plaque's edge all the way round", function()
    local a, b = Game()
    b.ns.match.Resign()
    Run(3)
    local _, plaque, fx = Finale(a, "chess")
    Check(plaque and fx and a:Visible(fx.glow), "no glow behind the plaque")
    local point = fx.glow.points[#fx.glow.points]
    Check(point[1] == "CENTER" and point[2] == plaque and point[3] == "CENTER" and (point[4] or 0) == 0
        and (point[5] or 0) == 0, "the glow isn't centred on the plaque")
    local width, height, At = assert(ReadPNG(ROOT .. "media/result/glow.png"))
    local function Alpha(x, y) return select(4, At(x, y)) end
    local function Ring(count, at)
        local best, first, last = -1
        for i = 0, count - 1 do
            local alpha = at(i)
            if alpha > best then
                best, first, last = alpha, i, i
            elseif alpha == best then
                last = i
            end
        end
        return first + 0.5, last + 0.5
    end
    local left, right = Ring(width, function(x) return Alpha(x, math.floor(height / 2)) end)
    local top, bottom = Ring(height, function(y) return Alpha(math.floor(width / 2), y) end)
    local sx, sy = fx.glow:GetWidth() / width, fx.glow:GetHeight() / height
    local pw, ph = plaque:GetWidth(), plaque:GetHeight()
    local off = {
        left = (left - width / 2) * sx + pw / 2,
        right = (right - width / 2) * sx - pw / 2,
        top = (top - height / 2) * sy + ph / 2,
        bottom = (bottom - height / 2) * sy - ph / 2,
    }
    for side, by in pairs(off) do
        Check(math.abs(by) <= 1.5, string.format("the ring is %.1f px off the plaque's %s edge", by, side))
    end
end)

Test("finale: a draw has the plaque alone, and no sound with game sounds off", function()
    local a, b = Game()
    a.soundFiles, b.soundFiles = {}, {}
    a.ns.db.gameSounds = false
    Check(a.ns.match.OfferDraw(), "no draw offer")
    Run(2)
    b.ns.match.AnswerDraw(true)
    Run(3)
    local window, plaque = Finale(a, "chess")
    Check(plaque and a:Visible(plaque) and plaque.title.text == "It's a draw" and plaque.line.text == "Draw agreed",
        "draw plaque: " .. tostring(plaque and plaque.title.text) .. " / " .. tostring(plaque and plaque.line.text))
    Check(not (window.fx and a:Visible(window.fx)) and #a.soundFiles == 0 and #b.soundFiles == 0, "a draw celebrated")
    local _, lost = Finale(b, "chess")
    Check(lost and lost.title.text == "It's a draw", "the other side's draw plaque")
end)

Test("finale: each game's line under the result, and a team's headline", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    local g = a.ns.games
    Check(g.billiards.ResultLine({ wins = { 3, 1 } }, { winner = 1 }) == "3 racks to 1"
        and g.billiards.ResultLine({ wins = { 0, 1 } }, { winner = 2 }) == "1 rack to 0", "billiards line")
    Check(g.spades.ResultLine({ mode = "partners", scores = { 410, 520 } }, { winner = 2, with = 4 }) == "520 to 410"
        and g.spades.ResultLine({ mode = "solo", scores = { 300, 510, 450, 120 } }, { winner = 2 }) == "510 to 450", "spades line")
    Check(g.hearts.ResultLine({ scores = { 42, 101, 60, 77 } }, { winner = 1 }) == "42 points to 101", "hearts line")
    Check(g.thirtyone.ResultLine({}, { winner = 1, reason = "last" }) == "Last one with chips", "31 line")
    a.ns.tables.CreatePractice("spades", "normal", "partners")
    Run(2)
    local t = a.ns.tables.Mine()
    local text, outcome = a.ns.ResultHeadline(t, { winner = 1, with = 3 })
    Check(text == "You and Jinx win!" and outcome == "win", "team win: " .. text)
    text, outcome = a.ns.ResultHeadline(t, { winner = 3, with = 1 })
    Check(text == "You and Jinx win!" and outcome == "win", "team win as the partner: " .. text)
    text, outcome = a.ns.ResultHeadline(t, { winner = 2, with = 4 })
    Check(text == "Jester and Jangles win" and outcome == "lose", "team loss: " .. text)
    local match = { result = { winner = 1, reason = "chips" }, game = g.holdem, state = {} }
    Check(a.ns.ResultLine(t, match) == "Won every chip at the table", "a reason loses its full stop")
end)

Test("billiards: the head string shows over the lamp, and glows while you place behind it", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    a.ns.tables.CreatePractice("billiards", "normal", "eight")
    Run(2)
    local board = a.env.MaliGuildGamesGamebilliards.board
    local line = board.headString
    local shine = board.shines[1]
    Check(line:GetParent() == shine:GetParent() and line.drawLayer == "BORDER" and shine.drawLayer == "BACKGROUND",
        "the head string isn't drawn over the lamp's light")
    Check(board.state.phase == "break" and board.state.inKitchen, "not placing behind the line at the break")
    Run(0.2)
    Check(line.vertex[1] > line.vertex[3] * 1.5 and line.vertex[4] >= 0.5 and line:GetWidth() == 3,
        "the line doesn't glow while placing behind it")
    local P = a.ns.poolphysics
    Check(board:Place(P.HEAD[1] - 30, P.HEAD[2]), "couldn't place the cue ball")
    Run(0.1)
    Check(line.vertex[1] == 1 and line.vertex[3] == 1 and line.vertex[4] > 0.25 and line:GetWidth() == 1.5,
        "the line didn't settle once the ball was placed")
end)

Test("minimap tooltip: short, with right-click only when it goes somewhere else", function()
    local a, b = Pair()
    local button = MinimapButton(a)
    local function Tip()
        button.scripts.OnEnter(button)
        return table.concat(a.base.GameTooltip.tipLines or {}, " | ")
    end
    Check(Tip() == "1 online · no open tables | Click: lobby", "tooltip: " .. Tip())
    b.ns.tables.Create("darts", true, true)
    Run(3)
    Check(Tip() == "1 online · 1 open table | Click: lobby", "tooltip with a table: " .. Tip())
    a.ns.tables.Create("chess", true, true)
    Run(3)
    Check(Tip():find("2 open tables | Click: lobby  ·  Right%-click: your table$"), "tooltip at a table: " .. Tip())
    local c = Client("Solo Vale", { guild = false })
    c:Login()
    Run(3)
    local solo = Find(c, function(f) return f.parent == c.base.Minimap and f.kind == "Button" end)
    solo.scripts.OnEnter(solo)
    Check(table.concat(c.base.GameTooltip.tipLines or {}, " | ") == "Nobody else online | Click: lobby", "alone")
end)

Test("the name: Mali's Tavern on the lobby, the minimap and an away friend's tip, with /mgg kept", function()
    local a = Client("Mali Gnosis", { guild = false, friends = { "Cy Lightfoot" } })
    local c = Client("Cy Lightfoot", { guild = false, friends = { "Mali Gnosis" } })
    a:Login()
    c:Login()
    Run(10)
    c.online = false
    Fire(a, "FRIENDLIST_UPDATE")
    Run(2)
    Check(a.env.SLASH_MALIGUILDGAMES1 == "/mgg", "the command changed")
    a:Slash("")
    Run(1)
    Check(a:Visible(a.ns.lobbyWindow) and a:Text("^Mali's Tavern$"), "the lobby isn't called Mali's Tavern")
    local row = Find(a, function(f) return f.player == "Cy Lightfoot" and f.avatar end)
    Check(row, "no row for the away friend")
    row.scripts.OnEnter(row)
    local tip = table.concat(a.base.GameTooltip.tipLines or {}, " | ")
    Check(tip:find("\nNot in Mali's Tavern right now.$"), "away friend's tip: " .. tip)
    local button = MinimapButton(a)
    button.scripts.OnEnter(button)
    Check(a.base.GameTooltip.text == "Mali's Tavern", "minimap tip: " .. tostring(a.base.GameTooltip.text))
    for _, line in ipairs(a.out) do
        Check(not line:find("Guild Games") and not line:find("MGG"), "the old name reached chat: " .. line)
    end
    for _, file in ipairs(FILES) do
        local source = io.open(ROOT .. file):read("a")
        Check(not source:find("Guild Games") and not source:find("\"MGG"), file .. " still shows the old name")
    end
    local toc = io.open(ROOT .. "MaliGuildGames.toc"):read("a")
    Check(toc:find("\n## Title: Mali's Tavern\n", 1, true), "the addon list doesn't say Mali's Tavern")
end)

Test("debug guild: a pretend guild opens lobby chat on your screen alone, and a made-up guildmate answers", function()
    local a = Client("Mali Gnosis", { guild = false })
    a:Login()
    Run(3)
    local function ChatSent(from)
        for i = from + 1, #a.sent do
            if tostring(a.sent[i].text):find(":T?CHAT:") then return true end
        end
    end
    a.env.MaliGuildGamesDB.hideWelcome = true
    a:Slash("")
    Run(0.5)
    local lobby = a.ns.lobbyWindow
    Check(not a:Visible(lobby.chatPanel), "lobby chat showing without a guild")
    a:Slash("debug chatfill")
    Check(a:Said("debug guild makes a pretend one"), "chatfill without a guild or table didn't point to the pretend guild")
    a:Slash("debug guild")
    Run(0.5)
    Check(a.ns.MyGuild() == "Mali Collegium" and a:Visible(lobby.chatPanel) and a:Text("^Guild Lobby: Mali Collegium$"),
        "the pretend guild didn't open lobby chat")
    Check(a:Said("on your screen only") and #a.ns.chat.Lines("lobby") == 0,
        "the screen-only word should be in main chat, not the lobby log")
    local sent = #a.sent
    Check(a.ns.chat.Send("lobby", "anyone around?"), "couldn't post")
    Run(0.5)
    local lines = a.ns.chat.Lines("lobby")
    Check(lines[#lines]:find("anyone around%?$"), "my line isn't in the lobby log")
    a:Slash("")
    Run(5)
    lines = a.ns.chat.Lines("lobby")
    local who = lines[#lines]:match("|c%x%x%x%x%x%x%x%x(.-)|r")
    Check(who and a.ns.ConjuredAs(who) == "guild" and a.ns.IsGuildmate(who), "no made-up guildmate answered")
    Check(a:Said("Tavern Lobby >") and a.ns.notices.Unread(), "the answer didn't reach main chat and the minimap glow")
    Check(not ChatSent(sent), "the pretend guild sent chat out")
    a:Slash("debug conjure")
    Run(0.5)
    local guildmates = 0
    for name in pairs(a.ns.peers) do
        if a.ns.ConjuredAs(name) == "guild" and a.ns.IsGuildmate(name) then guildmates = guildmates + 1 end
    end
    Check(guildmates >= 3, "conjure didn't bring made-up guildmates with the pretend guild")
    a:Slash("debug guild")
    Run(0.5)
    Check(a.ns.MyGuild() == nil and not a.ns.IsGuildmate(who), "the pretend guild didn't go")
    a:Slash("")
    Run(0.5)
    Check(not a:Visible(lobby.chatPanel), "lobby chat stayed after the pretend guild went")
    Check(lobby.moreDown.spot.y == 30 - lobby:GetHeight(), "without a guild the more pill isn't in its strip at the bottom: "
        .. lobby.moreDown.spot.y)

    local b = Client("Ithras Grimvalor")
    b:Login()
    Run(3)
    b:Slash("debug guild")
    Check(b:Said("already the real thing") and b.ns.MyGuild() == "Hearth & Halberd", "a real guild was pretended over")
end)

Test("cards: the dark decks and Celestial get a rim and a fine frame, picture cards have no panel, the table an edge", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(2)
    local parent = a.env.CreateFrame("Frame", nil, a.env.UIParent)
    local card = a.ns.cards.New(parent, 84)
    local rims = { mali = { 186, 130, 255 }, fel = { 124, 186, 94 }, frost = { 206, 172, 96 } }
    for deck, rgb in pairs(rims) do
        card:SetCard("Kh", deck)
        Check(card.rim.shown and card.frame.shown, deck .. " has no rim or frame")
        Check(math.floor(card.rim.vertex[1] * 255 + 0.5) == rgb[1] and math.floor(card.rim.vertex[3] * 255 + 0.5) == rgb[3]
            and math.abs(card.frame.vertex[4] - 0.32) < 0.01, deck .. "'s rim isn't its own colour")
        card:SetCard(nil, deck)
        Check(card.rim.shown and not card.frame.shown, deck .. ": a face-down card shows the face's frame")
    end
    for _, deck in ipairs({ "classic", "tavern" }) do
        card:SetCard("Kh", deck)
        Check(not card.rim.shown and not card.frame.shown, deck .. " got a rim")
    end
    local layers = 0
    for _, layer in ipairs(card.layers) do if layer.shown then layers = layers + 1 end end
    Check(layers == 3, "a picture card should be trim, suit and steel, got " .. layers .. " layers")
    local function Slot(layer)
        local margin = ((layer.coords[2] - layer.coords[1]) * 1024 - 128) / 2
        local x, y = layer.coords[1] * 1024 + margin, layer.coords[3] * 1024 + margin
        local j = math.floor((x - 9) / 146 + 0.5) + math.floor((y - 12) / 204 + 0.5) * 7
        return (layer.texture:find("layers%-b") and 35 or 0) + j
    end
    Check(Slot(card.layers[1]) == 55 and Slot(card.layers[2]) == 50 and Slot(card.layers[3]) == 58,
        "the king of hearts reads the wrong atlas slots: " .. Slot(card.layers[1]) .. ", " .. Slot(card.layers[2]) .. ", "
        .. Slot(card.layers[3]))
    card:SetCard("5h", "fel")
    Check(math.floor(card.layers[1].vertex[2] * 255 + 0.5) == 128, "Eldritch's hearts aren't orange-red")
    card:SetCard("5h", "frost")
    Check(card.glow.shown and math.floor(card.glow.vertex[3] * 255 + 0.5) == 255 and math.abs(card.glow.vertex[4] - 0.3) < 0.01,
        "Celestial's pips don't shimmer violet")
    card:SetCard("5h", "mali")
    Check(card.glow.shown and math.floor(card.glow.vertex[1] * 255 + 0.5) == 226, "Lounge's pips don't glow their own colour")

    a.ns.tables.CreatePractice("hearts", "normal")
    Run(2)
    local board = GameBoard(a, "hearts")
    Check(board.room.edge.shown and board.room.edge.texture:find("room%-edge%-cards"), "the card table has no edge")
    Check(board.trick[0]:GetWidth() == 84, "trick cards are " .. board.trick[0]:GetWidth() .. " wide")
    Check(board.banner == nil, "the old broken-suit banner is still there")
    local own = board.seats[0].plate
    local point = board.broken.points[1]
    Check(board.broken:GetWidth() == 22 and point[2] == own and point[3] == "RIGHT" and point[4] == -22,
        "the broken-suit icon isn't in your plate where the others hold their count")
end)

Test("chat logs show only whole lines: the log takes the full lines that fit, at the bottom of its space", function()
    local a = Client("Mali Gnosis")
    a:Login()
    local parent = a.env.CreateFrame("Frame", nil, a.env.UIParent)
    local log = a.ns.parts.ChatLog(parent)
    log:SetPoint("TOPLEFT", 8, -6)
    Check(log.box.points[1][1] == "TOPLEFT" and log.points[1][1] == "BOTTOMLEFT", "the log isn't placed through its space")
    log.box:SetSize(300, 100)
    local _, size = log:GetFont()
    Check(log:GetHeight() == math.floor(100 / size) * size, "the log is " .. log:GetHeight() .. " tall for lines of " .. size)
    log.box:SetSize(300, 5)
    Check(log:GetHeight() == size, "a tiny space should still hold one line")
end)

Test("debug help: a short list nobody is pointed to, with the connection tools one step in", function()
    local a = Client("Mali Gnosis")
    a:Login()
    a:Slash("help")
    Check(a:Said("/mgg reset") and not a:Said("debug"), "the everyday help points to the testing tools")
    local before = #a.out
    a:Slash("debug")
    local shown = #a.out - before
    Check(shown <= 9 and a:Said("^.-  guild  a pretend guild") and a:Said("  net  connection tools"),
        "the testing tools aren't a short list: " .. shown .. " lines")
    for i = before + 1, #a.out do Check(#a.out[i] <= 110, "a help line long enough to wrap: " .. a.out[i]) end
    before = #a.out
    a:Slash("debug net")
    Check(#a.out - before <= 6 and a:Said("ping <name>") and a:Said("burst %[raw%] <n>"), "the connection tools aren't listed")
    a:Slash("debug conjure ?")
    Check(a:Said("open | full | playing | private") and a:Said("players %[n%]"), "conjure ? doesn't list its options")
end)

Test("debug fresh: options, rooms, windows, the welcome tips and seen rules go back to a new player's", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(2)
    a.ns.SetGameOption("chess", "flip", true)
    a.ns.db.lobbyRoom, a.ns.db.lobbyView, a.ns.db.hideWelcome = "tavern", "list", true
    a.ns.db.seenRules = { chess = true }
    a.ns.charDB.lobbyChat, a.ns.charDB.sizes = 250, { lobby = { 1000, 800 } }
    a:Slash("debug fresh")
    local db, char = a.ns.db, a.ns.charDB
    Check(db.gameOptions == nil and db.lobbyRoom == nil and db.lobbyView == nil and db.hideWelcome == nil
        and db.seenRules == nil, "the account settings weren't cleared")
    Check(char.lobbyChat == nil and char.sizes == nil, "the window sizes weren't cleared")
    Check(a.ns.GameOption("chess", "flip") == false and a:Said("/reload"), "the defaults aren't back, or no word to /reload")
end)

local function ChatterSent(client, from)
    for i = from + 1, #client.sent do
        if tostring(client.sent[i].text):find(":T?CHAT:") then return true end
    end
end

Test("Jester chatter: practice Jesters remark on big moments in the table chat only, and the gear option quiets them", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    a.ns.tables.CreatePractice("hearts", "normal", nil, nil, 1)
    Run(1)
    local t = a.ns.tables.Mine()
    local mine = a.ns.tables.SeatOf(t, a.ns.player)
    local lines = a.ns.chat.Lines("table")
    local sent = #a.sent
    local spoke = 0
    for _ = 1, 6 do
        local before = #lines
        a.ns.chatter.Moment(t, "moon", mine, 3)
        Run(8)
        if #lines > before then spoke = spoke + 1 end
    end
    Check(spoke >= 4, "a moon shot of yours got a word only " .. spoke .. " times in 6")
    local colors = {}
    for seat = 2, 4 do
        local color = a.ns.tablekit.SeatColor(t, seat)
        colors[a.ns.tables.BotName(t, seat)] = string.format("%02x%02x%02x", math.floor(color[1] * 255 + 0.5),
            math.floor(color[2] * 255 + 0.5), math.floor(color[3] * 255 + 0.5))
    end
    local spoken, thoughts = 0, 0
    for _, line in ipairs(lines) do
        local hex, who = line:match("^|cff(%x%x%x%x%x%x)([^|]-)|r: ")
        if who then
            spoken = spoken + 1
            Check(colors[who], "someone other than a Jester talked: " .. line)
            Check(hex == colors[who], who .. " isn't in their nameplate's colour: " .. line)
        else
            local inner, name = line:match("^|cff9d9d9d|cff(%x%x%x%x%x%x)([^|]-)|r|cff9d9d9d ")
            Check(name and colors[name] == inner, "a line that's neither a Jester talking nor a Jester's thought, its name "
                .. "in colour: " .. line)
            thoughts = thoughts + 1
        end
        Check(not line:find("[{}]"), "a line still has a blank in it: " .. line)
    end
    Check(spoken > 0, "no Jester said a word")
    a.ns.chatter.Think(t, "Jinx", 0)
    Run(0.5)
    local inner, name = lines[#lines]:match("^|cff9d9d9d|cff(%x%x%x%x%x%x)([^|]-)|r|cff9d9d9d ")
    Check(name == "Jinx" and inner == colors.Jinx, "a thought's name isn't in the Jester's colour: " .. lines[#lines])
    Check(not ChatterSent(a, sent), "chatter went out over the network")
    a.ns.SetGameOption("hearts", "chatter", false)
    local before = #lines
    for _ = 1, 3 do
        a.ns.chatter.Moment(t, "moon", mine, 3)
        Run(8)
    end
    Check(#lines == before, "the Jesters talked with chatter switched off")
    a.ns.SetGameOption("hearts", "chatter", true)
end)

Test("Jester chatter: nothing at a guild table, and a long think at practice gets a nudge", function()
    local a, b = Pair()
    a.ns.tables.Create("hearts", true, true)
    Run(2)
    local t = a.ns.tables.Mine()
    for seat = 2, 4 do t.seats[seat] = a.ns.tables.BOT end
    local sent = #a.sent
    for _ = 1, 3 do
        a.ns.chatter.Moment(t, "moon", a.ns.tables.SeatOf(t, a.ns.player), 3)
        Run(8)
    end
    for _, line in ipairs(a.ns.chat.Lines("table")) do
        Check(not line:find("Jester") and not line:find("Jinx") and not line:find("Jangles"), "a Jester chattered at a guild table: "
            .. line)
    end
    Check(not ChatterSent(a, sent), "chatter went out from a guild table")
    for seat = 2, 4 do t.seats[seat] = nil end
    a.ns.tables.Leave()
    Run(2)
    a.ns.tables.CreatePractice("chess", "easy")
    for _ = 1, 30 do
        if a.ns.match.MyMove() then break end
        Run(1)
    end
    Check(a.ns.match.MyMove(), "never came to be my move")
    Run(90)
    local nudged = false
    for _, line in ipairs(a.ns.chat.Lines("table")) do
        for _, text in ipairs(a.ns.chatterLines.people.Jester.think) do
            local plain = text:gsub("{you}", a.ns.FirstName(a.ns.player))
            if line:find(plain, 1, true) then nudged = true end
        end
    end
    Check(nudged, "a long think got no nudge")
end)

Test("Jester chatter: each pool's lines all come round before any repeats, and every line reads clean", function()
    local a = Client("Mali Gnosis")
    a:Login()
    local ch = a.ns.chatter
    local pool = { "a", "b", "c", "d", "e" }
    local count, last = {}, nil
    for _ = 1, 15 do
        local line = ch.Draw("test", pool)
        Check(line ~= last, "the same line twice in a row: " .. line)
        count[line] = (count[line] or 0) + 1
        last = line
        local total = 0
        for _, n in pairs(count) do total = total + n end
        if total == 5 then
            for _, word in ipairs(pool) do Check(count[word] == 1, "a line came round twice before the rest: " .. word) end
        end
    end
    for _, word in ipairs(pool) do Check(count[word] == 3, word .. " came round " .. tostring(count[word]) .. " times in 15") end

    local lines = a.ns.chatterLines
    local POOLS = { "start", "win", "youwin", "otherwin", "teamwin", "draw", "idle", "think", "good", "praise", "other",
        "oops", "tease", "jab", "reply", "thought" }
    local BANNED = { "horde", "alliance", "azeroth", "murloc", "peon", "footman", "money", "cash", "casino", "wager",
        "dollar", "gold", "%$" }
    local function Clean(where, text)
        local filled = text:gsub("{me}", "Jinx"):gsub("{name}", "Jangles"):gsub("{you}", "Mali")
        Check(not filled:find("[{}]"), where .. ": a blank that never fills: " .. text)
        Check(#filled <= a.ns.chat.MAX_BYTES, where .. ": longer than a chat line: " .. text)
        for _, word in ipairs(BANNED) do Check(not filled:lower():find(word), where .. ": says '" .. word .. "': " .. text) end
    end
    local total = 0
    for name, person in pairs(lines.people) do
        for _, key in ipairs(POOLS) do
            Check(person[key] and #person[key] >= 3, name .. " has too few " .. key .. " lines")
            for _, text in ipairs(person[key] or {}) do
                Clean(name .. "." .. key, text)
                total = total + 1
            end
        end
        for _, text in ipairs(person.thought) do Check(text:find("{me}", 1, true), name .. "'s thought doesn't say who: " .. text) end
    end
    for kind, moment in pairs(lines.moments) do
        for _, side in ipairs({ "mine", "yours", "theirs" }) do
            Check(moment[side] and #moment[side] >= 1, kind .. " has no " .. side .. " lines")
            for _, text in ipairs(moment[side] or {}) do
                Clean(kind .. "." .. side, text)
                total = total + 1
            end
        end
    end
    Check(total >= 600, "only " .. total .. " lines in all")
    for _, file in ipairs({ "HeartsBoard", "SpadesBoard", "ThirtyOneBoard", "HoldemBoard", "ChessBoard", "DartsBoard",
        "PoolBoard", "ShuffleBoard" }) do
        local source = io.open(ROOT .. "games/" .. file .. ".lua"):read("a")
        local found = 0
        for kind in source:gmatch('ns%.chatter%.Moment%([^,]+, "([%w_]+)"') do
            found = found + 1
            Check(lines.moments[kind], file .. " raises a moment with no lines: " .. kind)
        end
        Check(found > 0, file .. " raises no moments")
    end
    for id, game in pairs(a.ns.games) do
        Check(a.ns.GameOption(id, "chatter") == true, id .. " has no chatter option, or it starts off")
        for _, name in ipairs(game.botNames or {}) do Check(lines.people[name], "no lines for " .. name) end
    end
end)

-- Shuffleboard ------------------------------------------------------------------------

-- A throw for whoever's turn it is on this client: a lane, an aim at the far end, a draw's power.
local function ShuffleTurn(client, power)
    local board, match = GameBoard(client, "shuffleboard"), client.ns.match.Current()
    if not board or not match or match.result or board.play then return false end
    local S = client.ns.games.shuffleboard
    local state, mine = match.state, client.ns.match.MySeat()
    if not mine or S.Turn(state) ~= mine then return false end
    board:SetLane(math.random(30, 170))
    board:AimAt(math.random(890, 985), math.random(40, 160))
    board:SetPower(power or (0.93 + math.random() * 0.1))
    board.throw:Click()
    return true
end

local function ShuffleTable(names, watcher, mode, rules)
    local clients = {}
    for i, name in ipairs(names) do clients[i] = Client(name) end
    local w = watcher and Client(watcher)
    for _, client in ipairs(clients) do client:Login() end
    if w then w:Login() end
    Run(10)
    local host = clients[1]
    host.ns.tables.Create("shuffleboard", true, true, mode, rules)
    Run(3)
    local tid = host.ns.tables.Mine().id
    Check(clients[2].ns.tables.Sit(tid, 0), clients[2].name .. " couldn't sit")
    Run(3)
    if w then
        w.ns.tables.Watch(tid)
        Run(3)
    end
    Check(host.ns.tables.Start(), "the table wouldn't start")
    Run(4)
    return clients, w, tid
end

local function PlayShuffle(clients, limit, done, lines)
    for _ = 1, limit do
        if done() then return end
        for _, client in ipairs(clients) do
            ShuffleTurn(client)
            local board = lines and GameBoard(client, "shuffleboard")
            if board then
                for _, line in ipairs(board.history) do lines[line] = true end
            end
        end
        Run(0.5)
    end
end

Test("shuffleboard practice: a race plays out through the board, Jester waits for each throw to stop, and it's heard", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    math.randomseed(17)
    a.ns.tables.CreatePractice("shuffleboard", "normal", "chill", { race = "11" }, 1)
    Run(1)
    local S = a.ns.games.shuffleboard
    local board = GameBoard(a, "shuffleboard")
    Check(board and a:Visible(board), "no shuffleboard board")
    Check(board.beads.title.text:find("Race to 11") and board.beads.title.text:find("Round 1"),
        "the bead board doesn't say the race: " .. tostring(board.beads.title.text))
    Check(board.plates[1].detail.text:find("Pink") and board.plates[2].detail.text:find("Cyan"),
        "the plates don't name the Lounge's pucks: " .. tostring(board.plates[1].detail.text))
    Check(board.plates[2].detail.text:find("Hammer") and not board.plates[1].detail.text:find("Hammer"),
        "the plate with the hammer doesn't say so: " .. tostring(board.plates[2].detail.text))
    Check(a:Visible(board.plates[1].crown) and not a:Visible(board.plates[2].crown), "the crown doesn't mark who throws first")
    Check(board.beads.rows[1][1].parent == board.plates[1].top and board.beads.rows[2][1].parent == board.plates[2].top,
        "each plate doesn't carry its own beads")
    Check(not board.throw:IsEnabled(), "Throw was live before any aim")
    local early, throws, seen, lines = false, 0, nil, {}
    for _ = 1, 3000 do
        local match = a.ns.match.Current()
        if match.result then break end
        local action = match.state.action
        if action and action ~= seen then
            seen = action
            if action.seat == 1 then
                local slides = #action.frames * 4 / 240
                local at = a.env.GetTime()
                for _ = 1, 400 do
                    Run(0.05)
                    local now = a.ns.match.Current()
                    if now.result or (now.state.action ~= action and now.state.action and now.state.action.seat == 2) then
                        if not now.result and a.env.GetTime() - at < slides then early = true end
                        break
                    end
                    if now.state.action ~= action then break end
                end
            end
        end
        if ShuffleTurn(a) then
            throws = throws + 1
            Run(0.05)
            Check(board.play, "a throw didn't play out on the table")
            Check(not board:Mine(), "you could aim while a puck was sliding")
        end
        for _, line in ipairs(board.history) do lines[line] = true end
        Run(0.25)
    end
    local match = a.ns.match.Current()
    Check(match.result, "the race never finished")
    Check(throws >= 4, "Mali barely played")
    Check(not early, "Jester threw while the last puck was still sliding")
    for line in pairs(lines) do
        Check(not line:find("You|r puts") and not line:find("Jester|r put "), "the log says: " .. line)
    end
    for _ = 1, 40 do
        if not board.play then break end
        Run(0.25)
    end
    local state = match.state
    for seat = 1, 2 do
        local left = 0
        for i = 1, state.race do
            local bead = board.beads.rows[seat][i]
            if bead.at <= 12 + i * bead:GetWidth() + 0.5 then left = left + 1 end
        end
        Check(left == math.min(state.race, state.scores[seat]), "the bead board shows " .. left .. " for seat " .. seat
            .. ", the score is " .. state.scores[seat])
    end
    local heard = {}
    for _, sound in ipairs(a.soundFiles or {}) do
        local name = sound.path:match("sounds\\shuffle\\(.-)%.ogg$")
        if name then heard[name:match("^%a+")] = true end
        Check(sound.channel == "SFX", "a table sound played outside the effects channel")
    end
    Check(heard.release and heard.slide and heard.bead, "missing table sounds")
end)

Test("shuffleboard guild table: throws and rounds agree everywhere, a watcher included", function()
    math.randomseed(43)
    local clients, w = ShuffleTable({ "Mali Gnosis", "Ithras Grimvalor" }, "Pell Quickfoot", "chill", { race = "11" })
    local a, b = clients[1], clients[2]
    local state = a.ns.match.Current().state
    Check(state.race == 11 and state.mode == "chill", "the table rules didn't reach the game")
    local lines = {}
    PlayShuffle(clients, 2400, function()
        local match = a.ns.match.Current()
        return match.result or match.state.round >= 3
    end, lines)
    Run(10)
    local match = a.ns.match.Current()
    Check(match.result or match.state.round >= 3, "stalled in round " .. match.state.round)
    Check(Saved(b) == Saved(a), "Ithras sees a different game")
    Check(Saved(w) == Saved(a), "the watcher sees a different game")
    Check(GameBoard(w, "shuffleboard") and not GameBoard(w, "shuffleboard"):Mine(), "the watcher could throw")
    local said = false
    for line in pairs(lines) do said = said or line:find("in round") ~= nil or line:find("no score") ~= nil end
    Check(said, "nobody's log told a round's score")
end)

Test("shuffleboard guild table: rounds with 15% of messages lost still agree everywhere", function()
    math.randomseed(31)
    Reset()
    local clients = ShuffleTable({ "Mali Gnosis", "Ithras Grimvalor" }, nil, "chill", { race = "11" })
    local a = clients[1]
    world.drop = function() return math.random() < 0.15 end
    PlayShuffle(clients, 3000, function()
        local match = a.ns.match.Current()
        return match.result or match.state.round >= 3
    end)
    world.drop = nil
    Run(20)
    local match = a.ns.match.Current()
    Check(match.result or match.state.round >= 3, "stalled in round " .. match.state.round)
    Check(Saved(clients[2]) == Saved(a), "the table split")
end)

Test("shuffleboard: the power bar uncovers the flavor's sweep, warning orange past 100%, greyer on Clutch's way back", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    math.randomseed(5)
    a.ns.tables.CreatePractice("shuffleboard", "normal", "chill", nil, 1)
    Run(1)
    local board = GameBoard(a, "shuffleboard")
    local p = board.power
    local function Near(c, hex)
        local want = { tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255 }
        return math.abs(c[1] - want[1]) < 0.03 and math.abs(c[2] - want[2]) < 0.03 and math.abs(c[3] - want[3]) < 0.03
    end
    local first, last = p.slices[1], p.slices[#p.slices]
    board:SetLane(100)
    board:AimAt(960, 100)
    board:SetPower(0.5)
    Check(Near(first.color, "5A3AA8"), "Chill's bar doesn't start on Soulstone's sunset")
    Check(Near(last.color, "F27033"), "past 100% isn't warning orange")
    Check(a:Visible(p.tip) and a:Visible(p.glow) and math.abs(p.cover.w - (12 + 516 - p.sweepZero - 0.5 / 1.1 * 516)) < 1,
        "half power doesn't uncover the bar to its edge, with a tip and glow")
    board:SetPower(1.05)
    local g = p.glow.vertex
    Check(math.abs(g[1] - 0.95) < 0.01 and math.abs(g[3] - 0.2) < 0.01, "the glow isn't orange past 100%")
    board:SetPower(0)
    Check(not a:Visible(p.tip) and not a:Visible(p.glow), "an empty bar shows a tip or glow")

    local b = Client("Ithras Grimvalor")
    b:Login()
    Run(3)
    math.randomseed(5)
    b.ns.tables.CreatePractice("shuffleboard", "normal", "clutch", nil, 1)
    Run(1)
    board = GameBoard(b, "shuffleboard")
    p = board.power
    board:SetLane(100)
    board:AimAt(960, 100)
    board.throw:Click()
    Run(0.7)
    Check(a:Visible(p.glow) and not a:Visible(p.tip), "climbing has no glow behind the needle, or an extra tip")
    local climbing = p.slices[#p.slices // 2].color
    local fill = board.throw.fillColor
    Check(board.throw.label.text == "Power!" and fill[1] > fill[3], "Power! lost its colour")
    Run(0.7)
    board.swingCatch.scripts.OnMouseDown(board.swingCatch, "LeftButton")
    Run(0.1)
    local back = p.slices[#p.slices // 2].color
    local grey = function(c) return math.max(c[1], c[2], c[3]) - math.min(c[1], c[2], c[3]) end
    Check(not a:Visible(p.glow) and grey(back) < grey(climbing) and back[1] + back[2] + back[3] < climbing[1] + climbing[2] + climbing[3],
        "the way back isn't a darker, greyer copy of the sweep")
    Check(board.throw.label.text == "Release!" and board.throw.fillColor == p.release, "Release! doesn't take the way back's colour")
    local shown = board.throw.fill.pieces[1].vertex or board.throw.fill.pieces[1].color
    Check(shown and math.abs(shown[1] - p.release[1]) < 0.01 and math.abs(shown[3] - p.release[3]) < 0.01,
        "the Release! button isn't painted in the way back's colour")
end)

Test("shuffleboard: Clutch Mode throws with the swing, power on the way up and the mark on the way back", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    math.randomseed(5)
    a.ns.tables.CreatePractice("shuffleboard", "normal", "clutch", nil, 1)
    Run(1)
    local S, physics = a.ns.games.shuffleboard, a.ns.shufflephysics
    local board = GameBoard(a, "shuffleboard")
    Check(board.power.value.text == "Click the table to aim", "no hint to aim first: " .. tostring(board.power.value.text))
    board:SetLane(100)
    board:AimAt(960, 100)
    Check(board.throw.label.text == "Throw" and board.throw:IsEnabled(), "no Throw button once aimed")
    board.throw:Click()
    Check(board.swing and board.swing.phase == "up" and a:Visible(board.swingCatch), "the swing didn't start")
    Check(board.throw.label.text == "Power!", "the button doesn't call for the power: " .. tostring(board.throw.label.text))
    Check(not a:Visible(board.power.shade), "the colours showed while the needle climbed")
    Run(1.4)
    board.swingCatch.scripts.OnMouseDown(board.swingCatch, "LeftButton")
    local power = board.swing and board.swing.power
    Check(power and power > 0.9 and power < 1.1, "the power click didn't take the needle: " .. tostring(power))
    Check(board.throw.label.text == "Release!", "the button doesn't call for the release")
    Run(power / board:SwingBack(power))
    Check(a:Visible(board.power.shade) and board.power.shadeAlpha == 1, "the colours didn't come up round the mark")
    Check(a:Visible(board.power.notch) and not a:Visible(board.power.tick), "the set power isn't marked on the way back")
    board.swingCatch.scripts.OnMouseDown(board.swingCatch, "LeftButton")
    Run(0.05)
    local action = a.ns.match.Current().state.action
    Check(action and action.seat == 1 and board.play, "the third click didn't throw")
    local want = physics.Speed(power, math.sqrt(910 * 910))
    Check(math.abs(action.throw.speed - want) <= 1, "the throw's power isn't the clicked power against the aim")
    Check(math.abs(board.lastMiss) < 0.6, "clicking at the mark missed it by " .. board.lastMiss)
    Check(not a:Visible(board.swingCatch), "the swing kept catching clicks after the throw")
    Check(not board.locked, "the aim didn't come free after the throw")
    Run(0.3)
    Check(not a:Visible(board.power.shade), "the colours stayed after the throw")
    for _ = 1, 200 do
        Run(0.25)
        local state = a.ns.match.Current().state
        if state.turn == 1 and not board.play then break end
    end
    board:AimAt(960, 100)
    board.throw:Click()
    Run(1.5)
    board.throw:Click()
    power = board.swing and board.swing.power
    Check(power and power > 1.02, "power past 100% was cut back: " .. tostring(power))
    for _ = 1, 30 do Run(0.1) end
    action = a.ns.match.Current().state.action
    Check(action.seat == 1 and board.lastMiss == -1, "a swing left alone didn't throw, as far off as it gets")
    Check(math.abs(action.throw.speed - math.min(physics.Hardest(), physics.Speed(power, 910))) <= 1,
        "the throw didn't take the power past 100%")
    -- A power click that lands just after the needle turns at the top of the bar is
    -- still the power click, not the release.
    for _ = 1, 200 do
        Run(0.25)
        local state = a.ns.match.Current().state
        if state.turn == 1 and not board.play then break end
    end
    local thrown = a.ns.match.Current().state.action
    board:AimAt(960, 100)
    board.throw:Click()
    Run(1.55)
    Check(board.swing and board.swing.turned and board.swing.phase == "down", "the needle didn't turn at the top of the bar")
    Run(0.1)
    local late = board.swing.needle
    board.swingCatch.scripts.OnMouseDown(board.swingCatch, "LeftButton")
    power = board.swing and board.swing.power
    Check(board.swing and board.swing.phase == "down" and power == physics.TOP and a.ns.match.Current().state.action == thrown,
        "a late power click after the needle turned at the top threw instead, at " .. tostring(late))
    Check(late < 1, "the late click didn't come after the needle was back under 100%: " .. tostring(late))
    Run(late / board:SwingBack(power))
    board.swingCatch.scripts.OnMouseDown(board.swingCatch, "LeftButton")
    Run(0.05)
    Check(a.ns.match.Current().state.action ~= thrown and math.abs(board.lastMiss) < 0.6,
        "after a late power click the release at the mark missed by " .. tostring(board.lastMiss))
end)

Test("shuffleboard: aim, lane and power: Throw waits for an aim, the throw goes where it's set, and Shift aims finely", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    math.randomseed(9)
    a.ns.tables.CreatePractice("shuffleboard", "normal", "chill", nil, 1)
    Run(1)
    local S, physics = a.ns.games.shuffleboard, a.ns.shufflephysics
    local board = GameBoard(a, "shuffleboard")
    Check(board:Mine(), "Mali doesn't throw first")
    Check(board.power01 == 1, "power doesn't start at 100%")
    Check(board.power.value.text == "Click the table to aim", "no hint to aim first: " .. tostring(board.power.value.text))
    board:Nudge(0.03)
    Check(math.abs(board.power01 - 1.03) < 1e-6, "the wheel didn't move the power a step at a time: " .. board.power01)
    board:AimAt(950, 140)
    Check(board.power.value.text == "103%", "the power doesn't read 103% on the bar: " .. tostring(board.power.value.text))
    board:Nudge(0.2)
    Check(math.abs(board.power01 - 1.1) < 1e-6, "power went past 110%")
    board:SetLane(60)
    board:AimAt(950, 140)
    board:Unlock()
    Check(not board.throw:IsEnabled(), "Throw stayed live after the aim was let go")
    board:AimAt(950, 140)
    local throw = S.ParseThrow(board:MoveFor(1))
    Check(throw.y == 60 * physics.GRID, "the puck didn't leave from its lane")
    local angle = math.deg(math.atan(throw.dy / throw.dx))
    local want = math.deg(math.atan(80 / 900))
    Check(math.abs(angle - want) < 0.8, ("the throw went off its aim: %.2f vs %.2f"):format(angle, want))
    local reach = physics.Reach(throw.speed)
    Check(math.abs(reach - math.sqrt(900 * 900 + 80 * 80)) < 30, "100% didn't reach the aim: " .. reach)
    local sx, sy = S.Project(950, 140)
    local x, y = S.Unproject(sx, sy)
    Check(math.abs(x - 950) < 0.01 and math.abs(y - 140) < 0.01, "the camera doesn't come back to the same spot")
    local function Point(px, py)
        local bx, by = S.Project(px, py)
        a.cursorX, a.cursorY = bx, 800 - by
        Run(0.05)
    end
    local input = board.inputs[1]
    board.mouseOver = true
    Point(40, 44)
    input.scripts.OnMouseDown(input, "LeftButton")
    Check(math.abs(board.lane - 44) < 0.1, "a click at the near end didn't move the puck across: " .. board.lane)
    Check(math.abs(board.aim.y - 140) < 0.01, "moving the puck moved the aim")
    Point(940, 100)
    input.scripts.OnMouseDown(input, "LeftButton")
    Check(board.locked and math.abs(board.aim.x - 940) < 0.5 and math.abs(board.aim.y - 100) < 0.5, "a click didn't set the aim")
    Point(960, 130)
    Check(math.abs(board.aim.y - 100) < 0.01, "a set aim followed the mouse")
    a.shift = true
    Point(960, 190)
    Check(math.abs(board.aim.y - 106) < 0.3 and math.abs(board.aim.x - 940) < 0.3,
        "Shift didn't move the aim a tenth as far: " .. board.aim.x .. ", " .. board.aim.y)
    a.shift = false
    Point(700, 20)
    Check(math.abs(board.aim.y - 106) < 0.3, "letting go of Shift moved the aim")
    input.scripts.OnMouseUp(input, "RightButton")
    Check(not board.locked, "right-click didn't let the aim go")
    Point(930, 120)
    Check(math.abs(board.aim.x - 930) < 0.5 and math.abs(board.aim.y - 120) < 0.5, "a free aim didn't follow the mouse")
    input.scripts.OnMouseDown(input, "LeftButton")
    board.mouseOver = false
    board.throw:Click()
    Run(0.1)
    Check(board.play and a.ns.match.Current().state.action.seat == 1, "Throw didn't throw")
end)

Test("shuffleboard: rooms, tables and puck sets: each choice has its art, and the table follows the room", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    a.ns.tables.CreatePractice("shuffleboard", "normal", "chill", nil, 1)
    Run(1)
    local S = a.ns.games.shuffleboard
    local board = GameBoard(a, "shuffleboard")
    local function Exists(path)
        local f = io.open(ROOT .. path:gsub("^Interface\\AddOns\\MaliGuildGames\\", ""):gsub("\\", "/") .. ".png")
        if f then f:close() end
        return f ~= nil
    end
    for room, deck in pairs(S.ROOM_TABLES) do
        a.ns.SetGameOption("shuffleboard", "room", room)
        board:Paint()
        Check(board.deck == deck, room .. " didn't bring its own table")
        Check(Exists(board.surface.texture), "no table picture for " .. deck)
        Check(Exists(board.map.art.texture), "no map for " .. deck)
    end
    a.ns.SetGameOption("shuffleboard", "deck", "fel")
    a.ns.SetGameOption("shuffleboard", "room", "tavern")
    board:Paint()
    Check(board.deck == "fel" and board.set == "brimstone", "the table or its pucks didn't follow the choice")
    for key in pairs(S.SETS) do
        a.ns.SetGameOption("shuffleboard", "pucks", key)
        board:Paint()
        Check(board.set == key and Exists("media\\shuffle\\pucks-" .. key), "no pucks for " .. key)
    end
    Check(Exists(board.power.shade.texture), "no colours for Clutch's mark")
end)

-- The game runs Lua 5.1, where a function can reach at most 60 locals from outside
-- it; these tests run a newer Lua that allows far more, so count them here. The
-- listing counts _ENV as one, which 5.1 doesn't have, so 60 here is 59 there.
Test("every function stays under the game's limit of 60 outside locals", function()
    local listing = io.popen("texluac -v 2>/dev/null")
    local have = listing and listing:read("a") or ""
    if listing then listing:close() end
    if not have:find("Lua") then
        print("      (no texluac here, skipped)")
        return
    end
    local checked = 0
    for line in io.lines(ROOT .. "MaliGuildGames.toc") do
        local file = line:match("^([%w\\_/]+%.lua)%s*$")
        if file then
            file = file:gsub("\\", "/")
            local pipe = io.popen("texluac -l -l -p " .. ROOT .. file)
            local current
            for out in pipe:lines() do
                current = out:match("^function <([^>]+)>") or out:match("^main <([^>]+)>") or current
                local count = tonumber(out:match("^upvalues %((%d+)%)"))
                if count then
                    Check(count <= 60, file .. ": " .. count .. " outside locals in the function at " .. tostring(current))
                end
            end
            pipe:close()
            checked = checked + 1
        end
    end
    Check(checked > 40, "the TOC listed only " .. checked .. " files")
end)

Test("only the allowed globals are created", function()
    local a = Client("Mali Gnosis")
    a:Login()
    for key, value in pairs(a.env) do
        local namedFrame = type(value) == "table" and value.kind and key:find("^MaliGuildGames")
        Check(ALLOWED_GLOBALS[key] or namedFrame, "unexpected global " .. tostring(key))
    end
    for key, value in pairs(a.env.SlashCmdList) do
        Check(key == "MALIGUILDGAMES", "unexpected slash command " .. key)
    end
end)

Test("turn clock at the skill games: 90 seconds, starting once the table settles, with a warning at 15", function()
    local clients = ShuffleTable({ "Mali Gnosis", "Ithras Grimvalor" })
    local S = clients[1].ns.games.shuffleboard
    local function Turn() return clients[1].ns.match.Current().state.turn end
    local p = clients[Turn()]
    local q = clients[3 - Turn()]
    local pb, qb = GameBoard(p, "shuffleboard"), GameBoard(q, "shuffleboard")
    local _, limit = p.ns.games.shuffleboard.TurnClock()
    Check(limit == 90, "the shuffleboard clock isn't 90 seconds: " .. tostring(limit))
    pb:SetLane(100)
    pb:AimAt(960, 100)
    pb.throw:Click()
    local busy = false
    for _ = 1, 20 do
        Run(0.1)
        if qb:Busy() then busy = true break end
    end
    Check(busy, "the throw never played on the other screen")
    Check(q.ns.games.shuffleboard.TurnClock() == nil, "the clock ran while the throw was still sliding")
    for _ = 1, 200 do
        if not qb:Busy() then break end
        Run(0.1)
    end
    local settled = q.env.GetTime()
    Run(0.2)
    local start = q.ns.games.shuffleboard.TurnClock()
    Check(start and start >= settled - 0.11, "the clock didn't start once the table settled")
    local warned, said = 0, nil
    q.ns.Listen("TURNCLOCK", function() warned = warned + 1 end)
    local headline = qb.Headline
    qb.Headline = function(self, seat, text, ...)
        said = text
        return headline(self, seat, text, ...)
    end
    local seq = q.ns.match.Current().seq
    Run(70)
    Check(warned == 0 and q.ns.match.Current().seq == seq, "the warning or Jester came before 75 seconds")
    Run(6)
    Check(warned == 1 and said == "15 seconds!", "no warning at 15 seconds: " .. tostring(said))
    Check(q.ns.match.Current().seq == seq, "Jester threw with time left")
    Run(16)
    Check(q.ns.match.Current().seq > seq, "the clock never threw at 90 seconds")
    local hearts = q.ns.games.hearts
    Check(not hearts.TurnClock or select(2, hearts.TurnClock()) == nil or select(2, hearts.TurnClock()) == 60,
        "the card games' clock changed")
end)

Test("shuffleboard: a freeze mid-swing doesn't carry the Clutch needle past the mark", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    a.ns.tables.CreatePractice("shuffleboard", "normal", "clutch", nil, 1)
    Run(1)
    local board = GameBoard(a, "shuffleboard")
    for _ = 1, 100 do
        if board:Mine() and not board:Busy() then break end
        Run(0.25)
    end
    board:SetLane(100)
    board:AimAt(960, 100)
    board.throw:Click()
    Run(0.5)
    local before = board.swing and board.swing.needle
    local seq = a.ns.match.Current().seq
    board:StepSwing(a.env.GetTime() + 2)
    Check(board.swing and board.swing.phase == "up" and board.swing.needle - before < 0.1,
        "a two-second freeze moved the needle: " .. tostring(board.swing and board.swing.needle))
    board:StepSwing(a.env.GetTime() + 2.05)
    Check(board.swing and a.ns.match.Current().seq == seq, "the freeze threw the puck")
end)

Test("friends outside a guild: after one game together, they find each other at every login", function()
    local a = Client("Mali Gnosis", { guild = false, friends = {} })
    local b = Client("Bo Stonefist", { guild = false, friends = {} })
    a:Login()
    b:Login()
    Run(12)
    Check(not a.ns.peers["Bo Stonefist"], "they found each other with nothing to go on")
    a.ns.tables.Create("chess", false, true)
    Run(2)
    a.ns.tables.Invite("Bo Stonefist")
    Run(2)
    b.ns.tables.AcceptInvite()
    Run(3)
    a.ns.tables.Start()
    Run(3)
    Check(a.ns.match.Current(), "the game didn't start")
    a.online, b.online = false, false
    local a2 = Client("Mali Gnosis", { guild = false, friends = {} })
    local b2 = Client("Bo Stonefist", { guild = false, friends = {} })
    a2.env.MaliGuildGamesDB = a.env.MaliGuildGamesDB
    b2.env.MaliGuildGamesDB = b.env.MaliGuildGamesDB
    a2:Login()
    b2:Login()
    Run(12)
    Check(a2.ns.peers["Bo Stonefist"] and b2.ns.peers["Mali Gnosis"], "they didn't find each other at the next login")
    a2.ns.tables.Create("darts", true, true)
    Run(4)
    Check(b2.ns.tables.Get(a2.ns.tables.Mine().id), "the open table didn't reach the other player")
    a2:Slash("debug friends")
    Check(a2:Said("Friends list: 0") and a2:Said("Played with: Bo Stonefist %(answered"), "debug friends doesn't say so")
end)

Test("friends: after a game, each makes a table and an invite still goes through", function()
    local a = Client("Mali Gnosis", { guild = false, friends = { "Bo Stonefist" } })
    local b = Client("Bo Stonefist", { guild = false, friends = { "Mali Gnosis" } })
    a:Login()
    b:Login()
    Run(12)
    a.ns.tables.Create("chess", true, true)
    Run(3)
    local id = a.ns.tables.Mine().id
    b.ns.tables.Sit(id, 0)
    Run(3)
    a.ns.tables.Start()
    Run(2)
    b.ns.match.Resign()
    Run(4)
    a.ns.tables.Leave()
    Run(4)
    b.ns.tables.Create("darts", true, true)
    a.ns.tables.Create("billiards", false, true, "eight")
    Run(4)
    a.ns.tables.Invite("Bo Stonefist")
    Run(2)
    Check(b.ns.tables.Incoming() and not a:Said("Bo Stonefist is"), "the invite bounced: " .. (a:Said("Bo Stonefist is") or "no reply"))
    b.ns.tables.AcceptInvite()
    Run(3)
    Check(Seats(a, a.ns.tables.Mine().id) == "Mali Gnosis,Bo Stonefist", "Bo didn't move to the new table")
end)

Test("moving tables: alone at your own table, sitting or watching elsewhere takes you there", function()
    local a, b, c = Client("Mali Gnosis"), Client("Bo Stonefist"), Client("Cara Wynd")
    a:Login()
    b:Login()
    c:Login()
    Run(10)
    Check(a.ns.tables.Create("chess", true, true), "Mali couldn't make a table")
    Check(b.ns.tables.Create("chess", true, true), "Bo couldn't make a table")
    Run(3)
    local aid, bid = a.ns.tables.Mine().id, b.ns.tables.Mine().id
    Check(b.ns.tables.Sit(aid, 0), "Bo couldn't leave his empty table for Mali's")
    Run(3)
    Check(not b.ns.tables.Mine() and a.ns.tables.SeatOf(a.ns.tables.Mine(), "Bo Stonefist"), "Bo didn't move to Mali's table")
    Check(not a.ns.tables.Get(bid) and not c.ns.tables.Get(bid), "Bo's empty table didn't close")
    Check(c.ns.tables.Create("chess", true, true), "Cara couldn't make a table")
    Run(3)
    local cid = c.ns.tables.Mine().id
    Check(not b.ns.tables.Sit(cid, 0) and b:Said("Leave your current table first"), "a guest walked out on a table with someone at it")
    Check(not a.ns.tables.Watch(cid) and a.ns.tables.Mine(), "a host walked out on her guest")
    Check(c.ns.tables.Watch(aid), "Cara couldn't leave her empty table to watch")
    Run(3)
    local here, role = c.ns.tables.Where(c.ns.player)
    Check(not c.ns.tables.Mine() and here and here.id == aid and role == "watch", "Cara isn't watching Mali's table")
    Check(not a.ns.tables.Get(cid), "Cara's empty table didn't close")
end)

Test("card clocks: Spades and Hold'em warn at 15 seconds left, then tick at 10", function()
    local tables = {
        spades = function() return SpadesTable({ "Mali Gnosis", "Ithras Grimvalor" }) end,
        holdem = function() return HoldemTable({ "Cara Wynd", "Pell Quickfoot" }) end,
    }
    for _, game in ipairs({ "spades", "holdem" }) do
        local clients = tables[game]()
        local heard = {}
        for _, client in ipairs(clients) do
            local gameSound = client.ns.GameSound
            client.ns.GameSound = function(moment, ...)
                local start, limit = client.ns.games[game].TurnClock()
                if moment == "turn" and start then
                    heard[#heard + 1] = math.floor(limit - (client.env.GetTime() - start) + 0.5)
                end
                return gameSound(moment, ...)
            end
        end
        Run(64)
        local found = {}
        for _, left in ipairs(heard) do found[left] = true end
        Check(found[15] and found[10], game .. ": the clock sounded at " .. table.concat(heard, ", "))
    end
end)

Test("pictures: every place that loads a picture builds its path with parts.File", function()
    local kit = { ["Style.lua"] = true, ["Widgets.lua"] = true, ["Flavor.lua"] = true }
    local inside = { ["Parts.lua"] = true, ["games/Cards.lua"] = true, ["games/Boards.lua"] = true, ["games/ChessBoard.lua"] = true }
    local loose = {}
    for _, name in ipairs(FILES) do
        if not kit[name] then
            local number = 0
            for line in io.lines(ROOT .. name) do
                number = number + 1
                local loads = (line:find(":SetTexture(", 1, true) or line:find("SetTexture, ", 1, true)
                    or line:find("SetThumbTexture(", 1, true) or line:find("SetMask(", 1, true))
                    and not line:find("SetColorTexture", 1, true)
                local fine = line:find("parts.File(", 1, true) or line:find("style.Icon(", 1, true)
                    or line:find("Interface\\\\Minimap", 1, true)
                    or (inside[name] and (line:find("texture, path", 1, true) or line:find("SetTexture(path)", 1, true)))
                if loads and not fine then loose[#loose + 1] = name .. ":" .. number end
            end
        end
    end
    Check(#loose == 0, "pictures loaded without parts.File: " .. table.concat(loose, ", "))
end)

Test("pictures: every picture the Tavern asks for is a PNG that's really there", function()
    local media = "Interface\\AddOns\\MaliGuildGames\\media\\"
    local checked, wrong, ways = 0, {}, {}
    for path, how in pairs(pictures) do
        if path:sub(1, #media) == media then
            checked = checked + 1
            local rel = path:sub(#media + 1):gsub("\\", "/")
            local file
            if rel:find("^icons/") then
                file = not rel:find("%.%w+$") and io.open(ROOT .. "media/" .. rel .. ".tga", "rb")
            else
                file = rel:find("%.png$") and io.open(ROOT .. "media/" .. rel, "rb")
                for way in pairs(how) do ways[way] = (ways[way] or 0) + 1 end
            end
            if file then file:close() else wrong[#wrong + 1] = rel end
        end
    end
    table.sort(wrong)
    Check(#wrong == 0, #wrong .. " asked for without .png, or not there: " .. table.concat(wrong, ", ", 1, math.min(#wrong, 12)))
    if not ONLY then
        Check(checked > 200, "only " .. checked .. " pictures seen")
        for _, way in ipairs({ "plain", "repeat", "mask", "thumb", "inline" }) do
            Check(ways[way], "no " .. way .. " picture was ever loaded, so that way went unchecked")
        end
    end
end)

print(string.format("\n%d passed, %d failed", results.passed, results.failed))
os.exit(results.failed == 0 and 0 or 1)
