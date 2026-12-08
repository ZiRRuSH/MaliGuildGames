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
    guild = {},
}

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
        for _, other in pairs(clients) do
            if other.online then
                recipients[#recipients + 1] = other
            end
        end
    elseif chatType == "WHISPER" then
        local other = clients[target]
        if not other or not other.online then
            client.badWhispers[#client.badWhispers + 1] = target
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
    SetText = function(self, text) self.text = text end,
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
    CreateTexture = function(self) return NewFrame(self.client, "Texture", self) end,
    GetChildren = function(self) return table.unpack(self.children) end,
    GetRegions = function(self) return table.unpack(self.regions or {}) end,
    CreateMaskTexture = function(self) return NewFrame(self.client, "MaskTexture", self) end,
    SetSnapToPixelGrid = function(self, on) self.snap = on end,
    AddMaskTexture = function(self, mask) self.masks = self.masks or {} table.insert(self.masks, mask) end,
    GetParent = function(self) return self.parent end,
    GetName = function(self) return self.name end,
    GetPoint = function() return "CENTER", nil, "CENTER", 0, 0 end,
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
    SetHeight = function(self, h) self:SetSize(self.w or 100, h) end,
    SetScale = function(self, scale) self.scale = scale end,
    GetScale = function(self) return self.scale or 1 end,
    GetLeft = function() return 0 end,
    GetTop = function(self) return self.top or 800 end,
    IsMouseOver = function(self) return self.mouseOver == true end,
    GetCenter = function() return 0, 0 end,
    GetStringWidth = function() return 80 end,
    GetStringHeight = function() return 14 end,
    GetEffectiveScale = function() return 1 end,
    GetFrameLevel = function(self) return self.level or (self.parent and self.parent.GetFrameLevel and self.parent:GetFrameLevel() + 1) or 1 end,
    SetFrameLevel = function(self, level) self.level = level end,
    SetFrameStrata = function(self, strata) self.strata = strata end,
    GetFrameStrata = function(self) return self.strata or (self.parent and self.parent.GetFrameStrata and self.parent:GetFrameStrata()) or "MEDIUM" end,
    GetChecked = function(self) return self.checked end,
    AddMessage = function(self, line) self.lines = self.lines or {} table.insert(self.lines, line) end,
    Clear = function(self) self.lines = {} end,
    SetChecked = function(self, on) self.checked = on end,
    SetTexture = function(self, texture, wrap, _, filter)
        if filter and world.noFilter then error("this client takes no filter") end
        if wrap == "REPEAT" and world.noWrap then error("this client won't wrap") end
        self.texture, self.wrap, self.filter = texture, wrap, filter
    end,
    SetTexCoord = function(self, ...) self.coords = { ... } end,
    SetAlpha = function(self, alpha) self.alpha = alpha end,
    GetAlpha = function(self) return self.alpha or 1 end,
    SetColorTexture = function(self, r, g, b, a) self.color = { r, g, b, a } end,
    SetVertexColor = function(self, r, g, b, a) self.vertex = { r, g, b, a } end,
    SetTextColor = function(self, r, g, b) self.textColor = { r, g, b } end,
    GetMinMaxValues = function(self) return self.min or 0, self.max or 100 end,
    SetMinMaxValues = function(self, low, high) self.min, self.max = low, high end,
    GetValue = function(self) return self.value or 0 end,
    SetValue = function(self, value) self.value = value end,
    GetThumbTexture = function(self)
        self.thumb = self.thumb or NewFrame(self.client, "Texture", self)
        return self.thumb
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
        time = function() return math.floor(now) end,
        date = function() return "00:00:00 " end,
        wipe = function(t) for k in pairs(t) do t[k] = nil end return t end,
        unpack = table.unpack,
        CreateFrame = function(kind, name, parent, template)
            local frame = NewFrame(client, kind, parent)
            frame.name = name
            if name then rawset(env, name, frame) end
            if template then frame.font = "Fonts\\FRIZQT__.TTF" end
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
        IsMouseButtonDown = function() return false end,
        InCombatLockdown = function() return client.combat end,
        UnitRace = function(unit)
            if unit ~= "player" or client.race == false then return nil end
            return "Race", "Race", client.race or 1
        end,
        UnitSex = function(unit) return unit == "player" and (client.sex or 3) or 1 end,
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
        C_FriendList = { IsIgnored = function(other) return client.ignored and client.ignored[other] or false end },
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

        IsInGuild = function() return options.guild ~= false end,
        GetGuildInfo = function() if options.guild ~= false then return options.guildName or "Hearth & Halberd" end end,
        IsInInstance = function() return client.instance, client.instance and "party" or "none" end,
        IsTrialAccount = function() return client.trial and true or false end,
        IsVeteranTrialAccount = function() return false end,
        UnitName = function() return (name:match("^(%S+)")) end,
        UnitGUID = function() return "Player-" .. name end,
        UnitIsAFK = function() return client.afk end,
        UnitClass = function() return "Mage", "MAGE" end,
        RAID_CLASS_COLORS = { MAGE = { r = 0.25, g = 0.78, b = 0.92 } },
        GetCursorPosition = function() return client.cursorX or 0, client.cursorY or 0 end,
        GetNumGuildMembers = function() return #world.guild, 0, 0 end,
        GetGuildRosterInfo = function(i)
            local member = world.guild[i]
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
    world.guild[#world.guild + 1] = name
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
            if frame.kind == "Button" and frame.text == text and self:Visible(frame) then return frame end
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
        for i = #deliveries, 1, -1 do
            local delivery = deliveries[i]
            if delivery.at <= now then
                table.remove(deliveries, i)
                if delivery.to.prefixes[delivery.args[1]] then
                    Fire(delivery.to, delivery.event, table.unpack(delivery.args))
                end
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
    world.guild = {}
    world.drop = nil
end

local results = { passed = 0, failed = 0 }
local function Test(name, fn)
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
    Fire(a, "CHAT_MSG_ADDON", "MaliGG", "2:PING:5", "WHISPER", "Mali Gnosis")
    Fire(a, "CHAT_MSG_ADDON", "MaliGG", "3:PING:5", "WHISPER", "Bob")
    Run(1)
    Check(a:Count("PONG") == 0, "answered its own or a future-protocol ping")
end)

Test("a newer protocol in hello gets an update notice", function()
    local a = Client("Mali Gnosis")
    Client("Bob"):Login()
    a:Login()
    Run(10)
    Fire(a, "CHAT_MSG_ADDON", "MaliGG", "2:HELLO:0.2", "GUILD", "Bob")
    Check(a:Said("Bob has a newer Mali Guild Games"), "no update notice")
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
    Check(a.ns.tables.Create("four", true, true), "create failed")
    Run(3)
    local t = a.ns.tables.Mine()
    local seen = b.ns.tables.Get(t.id)
    Check(seen and seen.host == "Mali Gnosis", "Ithras doesn't see it")
    Check(b.ns.tables.Name(seen) == "Mali's table", "name was " .. b.ns.tables.Name(seen))
    Check(Seats(b, t.id) == "Mali Gnosis,-", "seats " .. Seats(b, t.id))
end)

Test("sitting fills the seat and the host starts the game", function()
    local a, b = Pair()
    a.ns.tables.Create("four", true, true)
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
    a.ns.tables.Create("four", true, true)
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
    a.ns.tables.Create("four", false, true)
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
    Check(b:Said("Mali Gnosis invites you to a game of Four in a Row"), "no invite notice")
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
    a.ns.tables.Create("four", false, true)
    Run(3)
    a.ns.tables.Invite("Ithras Grimvalor")
    Run(1)
    b.ns.tables.DeclineInvite()
    Run(1)
    Check(a:Said("Ithras Grimvalor declined your invite"), "no decline notice")
    b.ns.tables.Create("four", true, true)
    Run(3)
    a.ns.tables.Invite("Ithras Grimvalor")
    Run(1)
    Check(a:Said("Ithras Grimvalor is busy right now"), "no busy notice")
end)

Test("an invite in combat waits, and invites expire", function()
    local a, b = Pair()
    a.ns.tables.Create("four", false, true)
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
    a.ns.tables.Create("four", true, true)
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
    a.ns.tables.Create("four", true, false)
    Run(3)
    Check(not b.ns.tables.Watch(a.ns.tables.Mine().id), "watched a no-watchers table")
end)

Test("leaving a seat, and the host closing the table", function()
    local a, b = Pair()
    a.ns.tables.Create("four", true, true)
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
    a.ns.tables.Create("four", true, true)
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
    a.ns.tables.Create("four", true, true)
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
    a.ns.tables.Create("four", true, true)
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
    a.ns.tables.Create("four", true, true)
    Run(3)
    local c = Client("Cara Wynd")
    c:Login()
    Run(10)
    Check(c.ns.tables.Get(a.ns.tables.Mine().id), "late arrival missed the table")
end)

Test("table announcements stay under the guild limit", function()
    local a, b = Pair()
    a.ns.tables.Create("four", true, true)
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
    a.ns.tables.Create("four", true, true)
    b.ns.tables.Create("four", true, true)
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
    Run(3)
    Check(b:Text("Mali resigned. You win!"), "guest didn't see the resign: " .. tostring(b:Text("resigned")))
    Check(a:Button("Rematch"), "no rematch button")
    Check(not b:Button("Leave seat"), "table window stayed up behind the game")
    b.env.MaliGuildGamesGamefour:Hide()
    b:Button("Leave seat"):Click()
    Run(3)
    Check(a:Text("Waiting for players"), "host not back to waiting")
    Check(not b:Text("You're in the lobby") and not b:Button("Flavor"), "the old footer is back")
end)

Test("invite from the player list and accept from the panel", function()
    local a, b = Pair()
    a:Slash("")
    a.ns.tables.Create("four", false, true)
    Run(3)
    local plus
    for _, frame in ipairs(a.frames) do
        if frame.kind == "Button" and frame.icon and a:Visible(frame) and frame.parent and frame.parent.player == "Ithras Grimvalor" then
            plus = frame
        end
    end
    Check(plus, "no invite button on Ithras's row")
    plus:Click()
    Run(1)
    Check(b:Text("invites you to a game of Four in a Row"), "no invite panel")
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
    a.ns.tables.Create("four", true, true)
    Run(1)
    local lobby = a.ns.lobbyWindow
    local tableWindow
    for _, f in ipairs(a.frames) do
        if f.parent == a.base.UIParent and f ~= lobby and f.kind == "Frame" and a:Visible(f) and #f.children > 8 then
            tableWindow = f
        end
    end
    Check(tableWindow, "no table window")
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
    a.ns.tables.Create("four", true, true)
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

Test("ignored players stay quiet", function()
    local a, b = Pair()
    b.ignored = { ["Mali Gnosis"] = true }
    a.ns.chat.Send("lobby", "hi all")
    Run(1)
    Check(not Lines(b, "lobby"):find("hi all"), "ignored player shown")
end)

Test("chat can't inject UI codes, and long lines are trimmed", function()
    local a, b = Pair()
    Fire(b, "CHAT_MSG_ADDON", "MaliGG", "2:CHAT:x1:|cffff0000red|r and |Hitem:1|h[x]|h || done", "GUILD", "Mali Gnosis")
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
    a.ns.tables.Create("four", true, true)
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
    a.ns.tables.Create("four", true, true)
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
    return match and client.ns.games.four.Save(match.state)
end

local function Moves(a, b, columns)
    for i, column in ipairs(columns) do
        local mover = (i % 2 == 1) and a or b
        Check(mover.ns.match.Play(tostring(column)), "move " .. i .. " (column " .. column .. ") refused")
        Run(1)
    end
end

Test("a full game: both boards agree and the winner is shown", function()
    local a, b = Game()
    Check(b.ns.match.Current() and b.ns.match.Current().first == 1, "guest has no game")
    Check(not b.ns.match.Play("1"), "guest moved out of turn")
    Moves(a, b, { 1, 2, 1, 2, 1, 2, 1 })
    Check(Board(a) == Board(b), "boards differ")
    Check(a.ns.match.Current().result.winner == 1 and b.ns.match.Current().result.winner == 1, "no winner")
    Check(a.ns.tables.Mine().state == "full", "table still playing")
    Run(3)
    Check(b.ns.tables.Get(a.ns.tables.Mine().id).state == "full", "guest table still playing")
end)

Test("rematch alternates who goes first", function()
    local a, b = Game()
    Moves(a, b, { 1, 2, 1, 2, 1, 2, 1 })
    Check(a.ns.tables.Start(), "rematch refused")
    Run(2)
    Check(a.ns.match.Current().first == 2 and b.ns.match.Current().first == 2, "seat 2 should start game 2")
    Check(not a.ns.match.Play("4") and b.ns.match.Play("4"), "wrong player moved first")
end)

Test("watchers see every move", function()
    local a, b, id = Game()
    local d = Client("Dorn Ash")
    d:Login()
    Run(10)
    d.ns.tables.Watch(id)
    Run(8)
    Moves(a, b, { 3, 3, 4 })
    Check(Board(d) == Board(a), "watcher board differs: " .. tostring(Board(d)))
end)

Test("a lost move is sent again", function()
    local a, b = Game()
    local dropped = 0
    world.drop = function(text, to)
        if to == b and text:find(":MOVE:") and dropped < 2 then dropped = dropped + 1 return true end
    end
    a.ns.match.Play("4")
    Run(1)
    Check(b.ns.match.Current().seq == 0, "the drop didn't happen")
    Run(4)
    Check(Board(a) == Board(b), "resend didn't arrive")
    Check(not a.ns.match.Current().pending, "still waiting for an ack")
end)

Test("a duplicated move is applied once", function()
    local a, b = Game()
    a.ns.match.Play("4")
    Run(1)
    for _, message in ipairs(a.sent) do
        if message.text:find(":MOVE:") then
            Fire(b, "CHAT_MSG_ADDON", "MaliGG", message.text, "GUILD", "Mali Gnosis")
        end
    end
    Check(b.ns.match.Current().state.moves == 1, "applied twice")
end)

Test("forged and out-of-turn moves are ignored", function()
    local a, b, id = Game()
    Fire(a, "CHAT_MSG_ADDON", "MaliGG", "2:MOVE:" .. id .. ":1:1:2:4:0000", "GUILD", "Ithras Grimvalor")
    Fire(a, "CHAT_MSG_ADDON", "MaliGG", "2:MOVE:" .. id .. ":1:1:1:4:0000", "GUILD", "Ithras Grimvalor")
    Check(a.ns.match.Current().state.moves == 0, "host applied a bad move")
end)

Test("boards that disagree resync from the host", function()
    local a, b = Game()
    Moves(a, b, { 4, 4 })
    b.ns.match.Current().state.cells[1] = 2
    a.ns.match.Play("5")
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
    Moves(a, b, { 4, 4, 5 })
    local b2 = Client("Ithras Grimvalor")
    b2:Login()
    Run(10)
    Check(a.ns.tables.SeatOf(a.ns.tables.Mine(), "Ithras Grimvalor"), "seat freed on reload")
    Check(Board(b2) == Board(a), "game not restored: " .. tostring(Board(b2)))
    Check(b2.ns.match.Play("5"), "can't continue after reload")
    Run(1)
    Check(Board(a) == Board(b2), "boards differ after continuing")
end)

Test("a host who reloads mid-game brings the table and game back", function()
    local a, b, id = Game()
    Moves(a, b, { 4, 4 })
    local saved = a.env.MaliGuildGamesCharDB
    local a2 = Client("Mali Gnosis")
    a2.env.MaliGuildGamesCharDB = saved
    a2:Login()
    Run(12)
    Check(a2.ns.tables.Mine() and a2.ns.tables.Mine().id == id, "table not restored")
    Check(b.ns.tables.Get(id), "guest lost the table during the reload")
    Check(Board(a2) == Board(b), "game not restored: " .. tostring(Board(a2)) .. " vs " .. tostring(Board(b)))
    Check(a2.ns.match.Play("3"), "host can't continue")
    Run(1)
    Check(Board(a2) == Board(b), "boards differ after continuing")
end)

Test("playing by clicking the board", function()
    local a, b = Game()
    a:Slash("")
    Run(1)
    local column
    for _, f in ipairs(a.frames) do
        if f.column == 4 and a:Visible(f) then column = f end
    end
    Check(column, "no column button")
    column:Click()
    Run(1)
    Check(b.ns.match.Current().state.moves == 1, "click didn't play")
    Check(b:Text("Your turn"), "guest status wrong")
    Check(a:Text("Ithras is thinking"), "host status wrong")
    column:Click()
    Check(a.ns.match.Current().state.moves == 1, "played out of turn by clicking")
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

Test("the game opens in its own window and the board scales with it", function()
    local a, b, id = Game()
    a:Slash("")
    Run(1)
    local game = a.ns.match.Current().game
    local window = Find(a, function(f) return f.board and a:Visible(f) end)
    Check(window, "no game window")
    Check(window ~= a.ns.lobbyWindow, "board inside the lobby")
    Check(b:Text("^Four in a Row: Mali vs Ithras$"), "game window title wrong")
    local scale = window.board:GetScale()
    window:SetSize(window:GetWidth() * 2, window:GetHeight() * 2)
    Check(window.board:GetScale() > scale * 1.5, "board didn't scale: " .. scale .. " -> " .. window.board:GetScale())
    window:Hide()
    local show = a:Button("Show game")
    Check(show, "no Show game button after closing the game window")
    show:Click()
    Check(a:Visible(window), "Show game didn't reopen it")
    Check(not a:Button("Show game"), "Show game still visible")
end)

Test("a closed game window stays closed until the next game", function()
    local a, b = Game()
    local window = Find(b, function(f) return f.board end)
    window:Hide()
    a.ns.match.Play("4")
    Run(1)
    Check(not b:Visible(window), "reopened on a move")
    Moves(b, a, { 1, 4, 1, 4, 1, 4 })
    a.ns.tables.Start()
    Run(2)
    Check(b:Visible(window), "didn't open for the rematch")
end)

Test("players with a different game version can't sit or watch", function()
    local a, b = Pair()
    b.ns.games.four.version = 2
    a.ns.tables.Create("four", true, true)
    Run(3)
    local id = a.ns.tables.Mine().id
    Check(not b.ns.tables.Supported(b.ns.tables.Get(id)), "mismatch not noticed")
    Check(not b.ns.tables.Sit(id, 0), "sat anyway")
    Check(b:Said("needs to update Mali Guild Games"), "no notice for the newer player: " .. table.concat(b.out, " | "))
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
    Fire(b, "CHAT_MSG_ADDON", "MaliGG", "2:TABLE:xyzt1:spades:ow:open:0:Mali Gnosis,:0:1", "GUILD", "Mali Gnosis")
    local t = b.ns.tables.Get("xyzt1")
    Check(t and #t.seats == 2, "unknown game table not kept")
    Check(not b.ns.tables.Sit("xyzt1", 0), "sat at an unknown game")
    Check(b:Said("You need a newer Mali Guild Games"), "no notice")
    b:Slash("")
    Check(b:Text("Needs a newer Mali Guild Games"), "lobby row doesn't say so")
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
    a.ns.tables.Create("four", false, true)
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
    a.ns.tables.Create("four", true, true)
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
    a.ns.tables.Create("four", true, true)
    Run(3)
    local id = a.ns.tables.Mine().id
    Check(not b.ns.tables.Get(id), "the drop didn't happen")
    world.drop = nil
    Run(32)
    Check(b.ns.tables.Get(id), "heartbeat didn't bring the table back")
end)

Test("a table whose host goes quiet expires", function()
    local a, b = Pair()
    a.ns.tables.Create("four", true, true)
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
    a.ns.tables.Create("four", true, true)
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
    a.ns.tables.Create("four", true, true)
    Run(3)
    b:Slash("debug tables")
    Check(b:Said("Mali's table %[.-%] four v1, open, game 0, 0 watching, updated %d+ s ago%. Seats: Mali Gnosis, %-"),
        table.concat(b.out, " | "))
    Check(b:Said("You: in the lobby"), "no own status")
end)

Test("game sounds play for drops, moves and the end, and can be turned off", function()
    local a, b = Game()
    a.played, b.played = {}, {}
    a.ns.match.Play("4")
    Run(1)
    Check(a.played[#a.played] == 856, "no drop sound")
    Check(b.played[#b.played] == 857, "no move sound for the opponent")
    Moves(b, a, { 1, 4, 1, 4, 1, 4 })
    Check(a.played[#a.played] == 31578, "no win sound")
    Check(b.played[#b.played] == 847, "no loss sound")
    a.env.MaliGuildGamesDB.gameSounds = false
    a.played = {}
    a.ns.tables.Start()
    Run(2)
    b.ns.match.Play("2")
    Run(1)
    Check(#a.played == 0, "sound played while turned off")
end)

Test("a closed game window gets a your-turn nudge", function()
    local a, b = Game()
    local window = Find(b, function(f) return f.board end)
    window:Hide()
    b.played = {}
    a.ns.match.Play("4")
    Run(1)
    Check(b.played[#b.played] == 3175, "no nudge")
end)

Test("debug sounds plays each candidate and skips missing ones", function()
    local a = Pair()
    a:Slash("debug sounds")
    Run(30)
    Check(a:Said("1%. drop: IG_MAINMENU_OPTION_CHECKBOX_ON"), "first sound not named")
    Check(a:Said("not on this client"), "missing sounds not marked")
    Check(a:Said("That's all of them"), "didn't finish")
end)

local function LobbyInput(client)
    return Find(client, function(f) return f.kind == "EditBox" and f.parent == client.ns.lobbyWindow end)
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
    a.ns.tables.Create("four", true, true)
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
    a.ns.tables.Create("four", false, true)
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
    Check(tip:find("Mali Guild Games 0.1%-test7") and tip:find("Older than yours"), "tooltip: " .. tip)
    b.ns.games.four.version = 2
    a.ns.tables.Create("four", true, true)
    Run(3)
    b.ns.comm.Send("SIT", "WHISPER", "Mali Gnosis", { a.ns.tables.Mine().id, 0, 2 })
    Run(1)
    Check(a:Said("Ithras Grimvalor couldn't join: their Mali Guild Games is a different version %(0.1%-test7%)"),
        "no host notice: " .. table.concat(a.out, " | "))
end)

Test("the host always sees Rematch after a game; guests can ask for one", function()
    local a, b = Game()
    Moves(a, b, { 1, 2, 1, 2, 1, 2, 1 })
    local hostWindow = Find(a, function(f) return f.board end)
    local guestWindow = Find(b, function(f) return f.board end)
    Check(a:Visible(hostWindow.rematch) and hostWindow.rematch:IsEnabled(), "host has no Rematch")
    Check(b:Visible(guestWindow.ask) and not b:Visible(guestWindow.rematch), "guest has no Ask for rematch")
    guestWindow.ask:Click()
    Run(1)
    Check(guestWindow.ask.text == "Asked" and not guestWindow.ask:IsEnabled(), "ask button not updated")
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

Test("the newest disc is outlined in the secondary color", function()
    local a, b = Game()
    a.ns.match.Play("4")
    Run(1)
    local window = Find(b, function(f) return f.board end)
    local last = b.ns.match.Current().state.last
    local shown = 0
    for index, cell in ipairs(window.board.cells) do
        if cell.mark.shown then
            shown = shown + 1
            Check(index == last, "outline on the wrong disc")
        end
    end
    Check(shown == 1, shown .. " outlines shown")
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

Test("four in a row: options turn off the ghost and the outline", function()
    local a, b = Game()
    a.ns.SetGameOption("four", "lastMove", false)
    a.ns.match.Play("4")
    Run(1)
    local window = Find(a, function(f) return f.board and f.board.ghost end)
    for _, cell in ipairs(window.board.cells) do
        Check(not cell.mark.shown, "outline shown with the option off")
    end
end)

-- Practice tables against the computer

local NETWORK_KINDS = { "TABLE", "START", "MOVE", "CLOSE", "RESIGN", "DRAWOFFER", "DRAW", "SIT", "STAND" }

local function NetworkCount(client)
    local total = 0
    for _, kind in ipairs(NETWORK_KINDS) do total = total + client:Count(kind) end
    return total
end

-- Plays the first legal Four in a Row column whenever it's our turn, until the game ends.
local function PlayFourOut(client, limit)
    local four = client.ns.games.four
    for _ = 1, limit or 150 do
        local match = client.ns.match.Current()
        if not match or match.result then return match end
        if four.Turn(match.state) == client.ns.match.MySeat() then
            for column = 1, 7 do
                if client.ns.match.Play(tostring(column)) then break end
            end
        end
        Run(1)
    end
    return client.ns.match.Current()
end

Test("practice: a table against the computer starts at once and stays off the network", function()
    local a, b = Pair()
    local before = NetworkCount(a)
    Check(a.ns.tables.CreatePractice("four", "normal"), "practice table refused")
    local t = a.ns.tables.Mine()
    Check(t and t.practice and t.state == "playing", "game didn't start")
    Check(a.ns.tables.Name(t) == "Mali's practice table", "named " .. a.ns.tables.Name(t))
    Run(3)
    Check(not b.ns.tables.Get(t.id), "Ithras can see the practice table")
    local match = PlayFourOut(a)
    Check(match and match.result, "the game never finished")
    Check(match.result.winner == 2, "Normal lost to first-column play")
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
    a.ns.tables.CreatePractice("four", "easy")
    a.ns.match.Play("4")
    Run(1.4)
    Check(a.ns.match.Current().seq == 1, "the computer moved in under 1.5 s")
    Run(1.2)
    Check(a.ns.match.Current().seq == 2, "the computer took over 2.5 s")
    a.ns.match.Play("4")
    a.ns.tables.Leave()
    Run(3)
    Check(not a.ns.match.Current(), "match survived the closed table")
    a.ns.tables.CreatePractice("four", "easy")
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
    a.ns.tables.CreatePractice("four", "normal")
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
    a.ns.tables.CreatePractice("four", "easy")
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
    a.ns.tables.CreatePractice("four", "normal")
    a.ns.match.Play("4")
    local saved = a.env.MaliGuildGamesCharDB
    local a2 = Client("Mali Gnosis")
    a2.env.MaliGuildGamesCharDB = saved
    a2:Login()
    Run(10)
    local t = a2.ns.tables.Mine()
    Check(t and t.practice and t.level == "normal", "practice table not restored")
    local match = a2.ns.match.Current()
    Check(match and match.seq == 2, "the computer didn't move after the reload")
    Check(a2.ns.match.Play("4"), "can't continue after the reload")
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
    a.env.MaliGuildGamesGamefour:Hide()
    Check(a:Text("Against the computer, Normal"), "table window doesn't say so")
end)

-- test12: the game window as the room

local STRATA = { BACKGROUND = 1, LOW = 2, MEDIUM = 3, HIGH = 4, DIALOG = 5, FULLSCREEN = 6, FULLSCREEN_DIALOG = 7, TOOLTIP = 8 }

local function GameWindowOf(client, game)
    return client.env["MaliGuildGamesGame" .. (game or "four")]
end

Test("after a game, Rematch and Show game sit side by side", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    a.ns.tables.CreatePractice("four", "easy")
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
    Check(14 + tableWindow.start.w + 6 + tableWindow.show.w + 6 <= 340 - 22 - tableWindow.leave.w,
        "buttons don't fit at the narrowest window")
end)

Test("red buttons stay red on hover; others use the Flavor's highlight", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    a.ns.tables.CreatePractice("four", "easy")
    Run(1)
    GameWindowOf(a):Hide()
    local leave, show = a.ns.tableWindow.leave, a.ns.tableWindow.show
    for _, hook in ipairs(leave.hooks.OnEnter or {}) do hook(leave) end
    for _, hook in ipairs(show.hooks.OnEnter or {}) do hook(show) end
    local red, plain = leave.maliFill.color, show.maliFill.color
    local highlight = a.ns.style.Color("highlight")
    Check(red[1] > red[2] * 2 and red[1] > red[3] * 2, "danger hover isn't red")
    Check(math.abs(plain[2] - highlight[2] * 0.18) < 1e-6, "normal hover lost the Flavor highlight")
    for _, hook in ipairs(leave.hooks.OnMouseDown) do hook(leave) end
    Check(leave.maliDown and leave.maliEdges[1].color[1] > leave.maliEdges[1].color[2] * 2, "pressed danger edge isn't red")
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

Test("table chat in the game window, but not at practice tables", function()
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
    a.ns.tables.CreatePractice("four", "easy")
    Run(1)
    Check(not a:Visible(hostWindow.chatInput), "chat shown at a practice table")
    Check(hostWindow:GetHeight() == height - 124, "window didn't give the chat's height back: " .. hostWindow:GetHeight())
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
    Check(c:Text("^Mali to move %(solid discs%)%.$"), "status: " .. tostring(c:Text("move")))
    a.ns.match.Play("4")
    Run(1)
    Check(c:Text("^Ithras to move %(rings%)%.$"), "status after a move: " .. tostring(c:Text("move")))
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
    Moves(a, b, { 1, 2, 1, 2, 1, 2, 1 })
    Check(c:Text("Mali wins%. Waiting for Mali to start a rematch"), "watcher's result: " .. tostring(c:Text("wins")))
    a.ns.tables.Start()
    Run(8)
    local match = c.ns.match.Current()
    Check(match and match.gameNumber == 2 and not match.result, "watcher didn't get game 2")
    Check(GameWindowOf(c).shown, "watcher's board didn't come up for game 2")
    b.ns.match.Play("3")
    Run(1)
    Check(c.ns.games.four.Save(match.state) == a.ns.games.four.Save(a.ns.match.Current().state), "watcher's board out of step")
end)

-- test12b: defaults, sets, boards, the move list and the lobby

Test("defaults: Mali Flavor, Midnight board, Staunton pieces, icon notation", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Check(a.ns.style.presets[1].name == "Mali", "default Flavor is " .. a.ns.style.presets[1].name)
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
                local file = io.open(ROOT .. "media/chess/" .. set[1] .. "-" .. piece .. "-" .. layer .. ".tga", "rb")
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
    c.ns.tables.Create("four", true, true)
    Run(3)
    a.ns.tables.Create("chess", true, true)
    Run(3)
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
    a.ns.tables.Create("four", true, true)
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
    Check(a.ns.match.Play("4"), "move refused")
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
    a.ns.match.Play("4")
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
    Moves(a, b, { 1, 2, 1, 2, 1, 2 })
    world.drop = function(text, to) return to == b and Kind(text) == "MOVE" end
    a.ns.match.Play("1")
    Run(3)
    world.drop = nil
    Check(a.ns.match.Current().result.winner == 1, "host's finished game changed")
    Check(b.ns.match.Current().result and b.ns.match.Current().result.winner == 1, "guest never caught up with the result")
    Check(Board(a) == Board(b), "boards differ")
end)

Test("a move that never gets through ends in a resync, not a stall", function()
    local a, b = Game()
    world.drop = function(text, to) return to == a and (Kind(text) == "MOVE") end
    a.ns.match.Play("4")
    Run(1.5)
    b.ns.match.Play("3")
    Run(25)
    world.drop = nil
    Run(8)
    Check(b:Said("being resynced"), "guest wasn't told")
    Check(Board(a) == Board(b), "boards still differ: " .. tostring(Board(a)) .. " vs " .. tostring(Board(b)))
    local turn = a.ns.games.four.Turn(a.ns.match.Current().state)
    Check(turn == 2, "should be the guest's turn again, to replay the lost move")
    Check(b.ns.match.Play("3"), "guest can't replay the move")
    Run(2)
    Check(Board(a) == Board(b), "boards differ after the replay")
end)

Test("a lossy network: a whole game still ends with both boards agreeing", function()
    for seed = 1, 3 do
        Reset()
        math.randomseed(seed * 7)
        local a, b = Game()
        local four = a.ns.games.four
        world.drop = function() return math.random() < 0.15 end
        for _ = 1, 400 do
            local match = a.ns.match.Current()
            if match.result and b.ns.match.Current().result then break end
            for _, client in ipairs({ a, b }) do
                local current = client.ns.match.Current()
                if current and not current.result and four.Turn(current.state) == client.ns.match.MySeat() then
                    for column = math.random(7), math.random(7) + 7 do
                        if client.ns.match.Play(tostring((column - 1) % 7 + 1)) then break end
                    end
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

-- Checkers

local function CheckersGame()
    local a, b = Pair()
    a.ns.tables.Create("checkers", true, true)
    Run(3)
    local id = a.ns.tables.Mine().id
    b.ns.tables.Sit(id, 0)
    Run(3)
    a.ns.tables.Start()
    Run(2)
    return a, b, id
end

local function CheckersBoard(client)
    return client.env.MaliGuildGamesGamecheckers.board
end

local function CheckersCell(client, sq)
    local checkers = client.ns.games.checkers
    local board = CheckersBoard(client)
    local row, column = checkers.Pos(sq)
    for _, cell in ipairs(board.cells) do
        local r, c = cell.row, cell.column
        if board.flipped then r, c = 7 - r, 7 - c end
        if r == row and c == column then return cell end
    end
end

Test("checkers: a game over the network, played by clicking", function()
    local a, b = CheckersGame()
    local checkers = a.ns.games.checkers
    Check(checkers.SideOf(a.ns.match.Current().state, a.ns.match.MySeat()) == "b", "host should be dark in game 1")
    Check(CheckersBoard(a).flipped and not CheckersBoard(b).flipped, "each player should see their own pieces at the bottom")
    CheckersCell(a, 11):Click()
    CheckersCell(a, 15):Click()
    Run(1)
    Check(b.ns.match.Current().seq == 1 and b.ns.match.Current().state.board[15] == "b", "the click move didn't reach the guest")
    Check(b:Text("^Your turn%."), "guest not told it's their turn")
    Check(not CheckersBoard(b).moves, "checkers shouldn't have a move list")
    Check(CheckersCell(b, 11).tint.shown and CheckersCell(b, 15).tint.shown, "the last move isn't highlighted")
    math.randomseed(17)
    for i = 1, 8 do
        local mover = (i % 2 == 1) and b or a
        local moves = checkers.LegalMoves(mover.ns.match.Current().state)
        Check(mover.ns.match.Play(checkers.Text(moves[math.random(#moves)])), "move " .. i)
        Run(1)
    end
    Check(checkers.Save(a.ns.match.Current().state) == checkers.Save(b.ns.match.Current().state), "boards differ")
end)

Test("checkers: a multi-jump by clicking each landing, or just the last one", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    local checkers = a.ns.games.checkers
    a.ns.tables.CreatePractice("checkers", "easy")
    Run(1)
    local match = a.ns.match.Current()
    local function Setup()
        local squares = {}
        for n = 1, 32 do squares[n] = "." end
        squares[14], squares[18], squares[27], squares[3] = "b", "w", "w", "w"
        match.state = checkers.Load(table.concat(squares) .. ",b,0," .. a.ns.match.MySeat())
        a.ns.ShowGame()
    end
    Setup()
    local board = CheckersBoard(a)
    Check(CheckersCell(a, 14).pick.shown, "the piece that must jump isn't outlined")
    CheckersCell(a, 14):Click()
    Check(CheckersCell(a, 23).dot.shown, "no hint on the first landing")
    CheckersCell(a, 23):Click()
    Check(match.seq == 0, "played before the jump was finished")
    CheckersCell(a, 32):Click()
    Check(match.seq == 1 and match.state.board[32] == "B", "the double jump wasn't played and crowned")
    a.ns.tables.Leave()
    a.ns.tables.CreatePractice("checkers", "easy")
    Run(1)
    match = a.ns.match.Current()
    Setup()
    CheckersCell(a, 14):Click()
    CheckersCell(a, 32):Click()
    Check(match.seq == 1 and match.state.board[32] == "B", "clicking the last landing didn't play the whole jump")
end)

Test("checkers: practice against the computer to the end", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    math.randomseed(13)
    local checkers = a.ns.games.checkers
    a.ns.tables.CreatePractice("checkers", "normal")
    for _ = 1, 600 do
        local match = a.ns.match.Current()
        if match.result then break end
        if checkers.Turn(match.state) == a.ns.match.MySeat() then
            local moves = checkers.LegalMoves(match.state)
            Check(a.ns.match.Play(checkers.Text(moves[math.random(#moves)])), "my move refused")
        end
        Run(1)
    end
    local result = a.ns.match.Current().result
    Check(result and result.winner == 2, "Jester should beat random moves")
    Check(a:Count("MOVE") == 0, "practice moves went out on the network")
    Check(a:Text("Jester wins"), "no result in the status line: " .. tostring(a:Text("wins")))
end)

Test("checkers: watchers see dark and light", function()
    local a, b, id = CheckersGame()
    local c = Client("Cara Wynd")
    c:Login()
    Run(6)
    c.ns.tables.Watch(id)
    Run(4)
    Check(c:Text("^Mali to move %(dark%)%.$"), "watcher status: " .. tostring(c:Text("move")))
end)

-- 0.1: a whole evening at a table, three players

Test("a full session: invite, watch, chat, draw offer, resign, rematch, leave", function()
    local a, b = Pair()
    local c = Client("Cara Wynd")
    c:Login()
    Run(6)
    local chess = a.ns.games.chess
    -- Ithras is practicing alone when the invite comes, and can still take it.
    b.ns.tables.CreatePractice("four", "easy")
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
    Check(a.ns.match.Current().result and a.ns.match.Current().result.left == 2, "leaving mid-game wasn't a forfeit")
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
    Check(cell.piece.fill.filter == "TRILINEAR", "chess pieces not filtered")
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
    a.ns.tables.Create("chess", true, true)
    Run(3)
    a:Slash("")
    Run(1)
    local player = Find(a, function(f) return f.player and f.avatar and a:Visible(f) end)
    Check(player.avatar:GetWidth() == 24, "lobby badge " .. player.avatar:GetWidth())
    local row = Find(a, function(f) return f.tag and f.table and a:Visible(f) end)
    Check(row.picture:GetWidth() == 64 and row.picture.seats[1]:GetWidth() == 22, "table seats " .. row.picture.seats[1]:GetWidth())
    Check(a.ns.tableWindow.seats[1].avatar:GetWidth() == 24, "table window badge")
end)

-- Greedle: dice, and tables of more than two

local function GreedleMove(client)
    local greedle = client.ns.games.greedle
    local match = client.ns.match.Current()
    local state = match.state
    if not state.rolled then return "r" end
    local options = {}
    for mask = 1, 2 ^ #state.dice - 1 do
        local picks, values = "", {}
        for i = 1, #state.dice do
            if math.floor(mask / 2 ^ (i - 1)) % 2 == 1 then
                picks, values[#values + 1] = picks .. i, state.dice[i]
            end
        end
        if greedle.Score(values) then options[#options + 1] = picks end
    end
    return "k" .. options[math.random(#options)] .. (math.random() < 0.45 and "b" or "r")
end

local function GreedleTable(names)
    local clients = { Client(names[1]) }
    for i = 2, #names do clients[i] = Client(names[i]) end
    for _, client in ipairs(clients) do client:Login() end
    Run(10)
    local host = clients[1]
    host.ns.tables.Create("greedle", true, true)
    Run(3)
    local id = host.ns.tables.Mine().id
    for i = 2, #clients do
        Check(clients[i].ns.tables.Sit(id, 0), clients[i].name .. " couldn't sit")
        Run(3)
    end
    return clients, id
end

local function Saves(clients)
    local list = {}
    for _, client in ipairs(clients) do
        local match = client.ns.match.Current()
        list[#list + 1] = match and client.ns.games.greedle.Save(match.state) or "none"
    end
    return list
end

Test("greedle: three players over the network, to the end, all in step", function()
    local clients, id = GreedleTable({ "Mali Gnosis", "Ithras Grimvalor", "Cara Wynd" })
    local host = clients[1]
    Check(Seats(host, id) == "Mali Gnosis,Ithras Grimvalor,Cara Wynd,-,-,-", "seats " .. Seats(host, id))
    Check(host.ns.tables.Start(), "host couldn't start with three of six seats")
    -- Before the host's state arrives, every client must already agree on its own.
    Run(0.8)
    local saves = Saves(clients)
    Check(saves[1] == saves[2] and saves[2] == saves[3], "clients started differently")
    Run(3)
    math.randomseed(5)
    for _ = 1, 3000 do
        local match = host.ns.match.Current()
        if match.result then break end
        local seat = host.ns.games.greedle.Turn(match.state)
        local mover
        for _, client in ipairs(clients) do
            if client.ns.match.MySeat() == seat then mover = client end
        end
        local move = GreedleMove(mover)
        Check(mover.ns.match.Play(move), mover.name .. " couldn't play " .. move)
        Run(0.7)
    end
    Run(3)
    saves = Saves(clients)
    Check(host.ns.match.Current().result, "the game never ended")
    Check(saves[1] == saves[2] and saves[2] == saves[3], "clients ended differently")
    for _, client in ipairs(clients) do
        Check(client.throttled == 0, client.name .. " hit the server's message limit")
    end
end)

Test("greedle: someone leaving mid-game doesn't end it for the rest", function()
    local clients, id = GreedleTable({ "Mali Gnosis", "Ithras Grimvalor", "Cara Wynd" })
    clients[1].ns.tables.Start()
    Run(4)
    clients[3].ns.tables.Leave()
    Run(4)
    for i = 1, 2 do
        local match = clients[i].ns.match.Current()
        Check(match and not match.result, clients[i].name .. "'s game ended when one player left")
        Check(#match.state.active == 2, clients[i].name .. " still counts the leaver")
    end
    local saves = Saves({ clients[1], clients[2] })
    Check(saves[1] == saves[2], "the two left disagree")
    local mover = clients[1].ns.games.greedle.Turn(clients[1].ns.match.Current().state) == 1 and clients[1] or clients[2]
    Check(mover.ns.match.Play("r"), "play didn't continue")
    Run(2)
    clients[2].ns.tables.Leave()
    Run(4)
    local result = clients[1].ns.match.Current() and clients[1].ns.match.Current().result
    Check(result and result.winner == 1, "the last player standing should win")
end)

Test("greedle: the host can't start alone, and the table stays open while seats are free", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    a.ns.tables.Create("greedle", true, true)
    Run(1)
    Check(not a.ns.tables.Start(), "started a dice game alone")
    Check(a.ns.tables.Mine().state == "open", "table not open")
end)

Test("greedle: practice against Jester, who takes whole turns on his own", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    math.randomseed(9)
    a.ns.tables.CreatePractice("greedle", "normal")
    local jesterMoves = 0
    for _ = 1, 4000 do
        local match = a.ns.match.Current()
        if match.result then break end
        if a.ns.games.greedle.Turn(match.state) == a.ns.match.MySeat() then
            Check(a.ns.match.Play(GreedleMove(a)), "my move refused")
        else
            jesterMoves = jesterMoves + 1
        end
        Run(0.5)
    end
    Check(a.ns.match.Current().result, "practice game never finished")
    Check(jesterMoves > 10, "Jester barely played")
    Check(a:Count("MOVE") == 0, "practice moves went out")
end)

local function MyGreedleTurn(a)
    local match = a.ns.match.Current()
    for _ = 1, 400 do
        if a.ns.games.greedle.Turn(match.state) == a.ns.match.MySeat() and not match.state.rolled then break end
        Run(0.5)
        match = a.ns.match.Current()
    end
    Check(a.ns.games.greedle.Turn(match.state) == a.ns.match.MySeat(), "never got a turn")
    return match
end

Test("greedle: picking dice on the board, then rolling or banking", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    a.ns.tables.CreatePractice("greedle", "easy")
    Run(1)
    local board = a.env.MaliGuildGamesGamegreedle.board
    local match = MyGreedleTurn(a)
    local me = a.ns.match.MySeat()
    a.ns.ShowGame()
    Check(board.roll:IsEnabled() and not board.bank:IsEnabled(), "turn start buttons")
    local seq = match.seq
    board.roll:Click()
    Check(match.seq == seq + 1, "Roll didn't play")
    match.state.dice, match.state.rolled, match.state.kept, match.state.turnScore = { 1, 5, 2, 3, 3, 6 }, true, {}, 0
    match.state.turn = me
    board.tumbleUntil = nil
    board:Update(match.state, me, true, nil)
    board.dice[3]:Click()
    Check(not board.bank:IsEnabled() and a:Text("A single 2 doesn't score"), "a non-scoring pick was allowed: "
        .. tostring(board.selected.text))
    board.dice[3]:Click()
    Check(board.dice[1].hint.shown and board.dice[2].hint.shown and not board.dice[3].hint.shown, "scoring dice not marked")
    board.dice[3]:Click()
    board.dice[3]:Click()
    board.dice[1]:Click()
    board.dice[2]:Click()
    Check(board.bank:IsEnabled() and board.bank.text == "Bank 150", "bank button: " .. tostring(board.bank.text))
    Check(board.roll.text == "Roll 4", "roll button: " .. tostring(board.roll.text))
    Check(board.rows[me].name.text:find("^Mali |c") and board.rows[me].name.text:find("%(you%)"), "scoreboard name: "
        .. tostring(board.rows[me].name.text))
    Check(board.rows[3 - me].name.text == "Jester", "Jester's name: " .. tostring(board.rows[3 - me].name.text))
    local before = match.state.scores[me]
    board.bank:Click()
    Check(match.state.scores[me] == before + 150, "bank didn't count")
end)

Test("greedle: dice styles and the rules panel", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    a.ns.tables.CreatePractice("greedle", "easy")
    Run(4)
    local window = a.env.MaliGuildGamesGamegreedle
    local match = MyGreedleTurn(a)
    match.state.dice, match.state.rolled, match.state.kept = { 1, 2, 3, 4, 5, 6 }, true, { 5 }
    a.ns.SetGameOption("greedle", "dice", "arcane")
    window.board.tumbleUntil = nil
    window.board:Update(match.state, a.ns.match.MySeat(), true, nil)
    Check(window.board.dice[4].face.texture:find("dice\\arcane%-4$"), "dice style not applied: " .. tostring(window.board.dice[4].face.texture))
    Check(window.board.shelf[1].shown and window.board.shelf[1].texture:find("arcane%-5$"), "set-aside dice not shown")
    Check(window.help and window.help.pulse, "the ? should pulse the first time")
    window.help:Click()
    Check(window.rules.shown and not window.help.pulse, "rules panel didn't open")
    Check(a:Text("Hot dice") and a:Text("Three pairs"), "rules text missing")
    window.help:Click()
    Check(not window.rules.shown, "rules panel didn't close")
    a.ns.tables.Leave()
    a.ns.tables.CreatePractice("greedle", "easy")
    Run(1)
    Check(not window.help.pulse, "the ? kept pulsing after the rules were read")
    for _, game in ipairs({ "chess", "checkers", "four" }) do
        Check(a.ns.games[game].rules and #a.ns.games[game].rules >= 2, game .. " has no rules")
    end
end)

Test("greedle: table surfaces under the dice", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    a.ns.tables.CreatePractice("greedle", "easy")
    Run(4)
    local board = a.env.MaliGuildGamesGamegreedle.board
    local tray = board.tray
    local match = MyGreedleTurn(a)
    Check(board.dice[1].parent == tray and board.shelf[1].parent == tray, "dice aren't on the tray")
    Check(tray.surface.shown and tray.surface.texture:find("surfaces\\felt%-green$"), "default isn't tavern felt")
    Check(tray.surface.wrap == "REPEAT" and math.abs(tray.surface.coords[2] - 292 / 256) < 1e-6
        and math.abs(tray.surface.coords[4] - 212 / 256) < 1e-6, "surface not tiled")
    Check(not tray.gears[1].shown and tray.edges[1].shown, "plain felt wears decorations")
    a.ns.SetGameOption("greedle", "surface", "oak")
    Run(1)
    Check(tray.surface.texture:find("oak$") and tray.surface.wrap ~= "REPEAT"
        and math.abs(tray.surface.coords[2] - 292 / 512) < 1e-6 and math.abs(tray.surface.coords[4] - 212 / 256) < 1e-6,
        "the oak slab should be drawn once and cropped, not tiled")
    a.ns.SetGameOption("greedle", "surface", "goblin")
    Run(1)
    Check(tray.gears[4].shown, "goblin casino missing its gears")
    Check(math.abs(tray.edges[2].color[1] - 0.83) < 1e-6, "goblin trim isn't gold")
    a.ns.SetGameOption("greedle", "surface", "theme")
    Run(1)
    Check(not tray.surface.shown and not tray.shade.shown and not tray.edges[3].shown and not tray.gears[1].shown,
        "your theme should be the plain panel")
    a.ns.SetGameOption("greedle", "surface", "runes")
    Run(1)
    Check(tray.surface.shown and tray.surface.texture:find("felt%-green$"), "a removed surface should fall back to felt")
    world.noWrap = true
    a.ns.SetGameOption("greedle", "surface", "sand")
    Run(1)
    world.noWrap = nil
    Check(tray.surface.texture:find("sand$") and tray.surface.coords[2] == 1 and tray.surface.coords[4] == 1,
        "no fallback when the client won't wrap")
    match.state.dice, match.state.rolled, match.state.kept = { 1, 2, 3 }, true, { 5, 5, 5 }
    board.tumbleUntil = nil
    board:Update(match.state, a.ns.match.MySeat(), true, nil)
    Check(board.dice[3].shadow.shown and board.dice[3].shadow.texture:find("die%-shadow$"), "dice cast no shadow")
    Check(board.shelf[3].shadow.shown and not board.shelf[4].shadow.shown, "shelf shadows don't follow the dice")
    for _, choice in ipairs(a.ns.SurfaceChoices()) do
        if choice[1] ~= "theme" then
            local file = io.open("media/surfaces/" .. choice[1] .. ".tga", "rb")
            Check(file, "no art for " .. choice[1])
            if file then file:close() end
        end
    end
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
    Check(guest.env.MaliGuildGamesGamedarts.board.modeLine.text == "Cricket", "the board doesn't say which game")
    Check(not guest.ns.tables.Supported({ game = "darts", mode = "bowling", version = 1 }), "an unknown mode looks joinable")
    Check(not guest.ns.tables.Supported({ game = "four", mode = "cricket", version = 1 }), "a mode on a game without modes")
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
    Check(not window.mode.shown, "Four in a Row shouldn't offer modes")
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
    local height = window:GetHeight()
    Check(not window.rulePanels.darts.shown, "darts rules shown for Four in a Row")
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
    Check(board.rules.text:find("Hard") and board.rules.text:find("No round limit"), "the board doesn't show the rules")
    Check(board.round.text == "Round 1", "an unlimited game still counts to 20")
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

Test("darts: calls pop up where the dart lands, sized by the hit", function()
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
    local call = board.call
    Check(call.shown and call.text.text == "Triple 20!  |cffd8d4cc60|r", "triple call: " .. tostring(call.text.text))
    local point = call.points[1]
    Check(point[2] == board.wall and math.abs(point[4] - 150) < 1 and math.abs(point[5] - (-150 + 605 * 140 / 1300 + 30)) < 1,
        "the call isn't over the dart")
    local _, tripleSize = call.text:GetFont()
    local accent = a.ns.parts.Legible(a.ns.style.Color("accent"))
    Check(math.abs(call.text.textColor[1] - accent[1]) < 1e-6, "a triple isn't in the accent color")
    Run(0.5)
    Check(call.points[1][5] > point[5] + 5 and call.shown, "the call doesn't rise")
    Run(1.2)
    Check(not call.shown, "the call never fades")
    Land({ code = "S5", x = 0, y = -800, points = 5 })
    local _, singleSize = call.text:GetFont()
    Check(call.text.text == "5" and tripleSize >= singleSize + 5, "a single should be plain and smaller")
    local thrown = state.darts
    thrown[3] = { code = "M", x = 0, y = 1190 }
    state.darts, state.last, state.lastTurn[1] = {}, { seat = 1, darts = thrown }, 5
    state.rng = state.rng + 1
    board:Update(state, 1, false, nil)
    Check(call.text.text == "Miss" and call.points[1][5] <= -call:GetHeight() / 2 - 4, "a miss at the top runs off the board")
    Check(board.summary.start and not board.summary.shown, "the turn summary should wait a moment")
    Run(0.6)
    Check(board.summary.shown and board.summary.text.text == "Turn: 5", "no turn summary: " .. tostring(board.summary.text.text))
    state.darts = { { code = "DB", x = 0, y = 0, points = 50 } }
    state.rng = state.rng + 1
    board:Update(state, 1, true, nil)
    Check(call.text.text == "Bullseye!  |cffd8d4cc50|r" and call.scale > 1.2, "the bull doesn't pop")
    state.darts, state.last, state.lastTurn[2] = {}, { seat = 2, bust = true, darts = { { code = "T20", x = 0, y = 605, bust = true } } }, "x"
    state.rng = state.rng + 1
    board:Update(state, 1, false, nil)
    Run(0.6)
    Check(board.summary.text.text == "Jester: Bust!", "bust summary: " .. tostring(board.summary.text.text))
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
    Check(board.call.text.text == "Triple 20!  |cffd8d4ccClosed 20|r", "close: " .. board.call.text.text)
    state.darts[2] = { code = "D19", x = 0, y = 0, gave = 38, to = 2 }
    state.rng = state.rng + 1
    board:Update(state, 1, true, nil)
    Check(board.call.text.text == "Double 19  |cffd8d4cc+38 to Jester|r", "cutthroat: " .. board.call.text.text)
    state.mode = "cricket"
    state.darts[3] = { code = "S18", x = 0, y = 0, points = 18 }
    state.rng = state.rng + 1
    board:Update(state, 1, true, nil)
    Check(board.call.text.text == "18  |cffd8d4cc+18|r", "cricket points: " .. board.call.text.text)
    state.mode = "301"
    state.darts = { { code = "T20", x = 0, y = 605, shut = true } }
    state.rng = state.rng + 1
    board:Update(state, 1, true, nil)
    Check(board.call.text.text == "Triple 20!  |cffd8d4ccNo double yet|r", "301 before the double")
end)

Test("darts: X marks instead of darts", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    a.ns.tables.CreatePractice("darts", "easy", "501")
    Run(1)
    local board = a.env.MaliGuildGamesGamedarts.board
    local match = a.ns.match.Current()
    match.state.darts = { { code = "T20", x = 0, y = 605 }, { code = "S1", x = 200, y = 700 } }
    board:Update(match.state, 1, true, nil)
    local dart = board.darts[1]
    Check(dart.shown and dart.body.shown and not dart.mark.shown, "darts by default")
    a.ns.SetGameOption("darts", "dartStyle", "marks")
    Run(0.1)
    Check(dart.shown and dart.mark.shown and not dart.body.shown and not dart.flight.shown, "no X mark")
    Check(dart.mark.texture:find("hit%-x$") and math.abs(dart.mark.vertex[1] - 0.92) < 1e-6, "mark not in the seat's color")
    Check(board.darts[2].mark.shown and not board.darts[3].shown, "wrong number of marks")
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
    a.ns.tables.CreatePractice("darts", "easy", "501")
    Run(1)
    local window = a.env.MaliGuildGamesGamedarts
    local board = window.board
    Check(a.ns.match.Current().state.turn == 1 and board.canPlay, "not my turn")
    Run(0.4)
    Check(board.aim and board.aim.phase == "x" and board.lineX.shown and board.markerX.shown and not board.lineY.shown,
        "the across line isn't sweeping")
    Check(a:Text("click to stop the line"), "no hint to click")
    local x1 = board.markerX.points[1][4]
    Run(0.3)
    Check(board.markerX.points[1][4] ~= x1, "the line isn't moving")
    board.wall.scripts.OnMouseDown(board.wall)
    local stopX = board.aim.x
    Check(board.aim.phase == "y" and board.lineY.shown and board.markerY.shown, "the up-and-down line didn't start")
    Run(0.3)
    local y = board:Sweep("y")
    board.wall.scripts.OnMouseDown(board.wall)
    local state = a.ns.match.Current().state
    Check(#state.darts == 1 and not board.aim, "no dart thrown")
    local dart = state.darts[1]
    Check(math.abs(dart.x - (stopX - 500) * 12 / 5) <= 63, "the dart strayed from the across stop")
    Check(math.abs(dart.y - (500 - y) * 12 / 5) <= 63 + 12, "the dart strayed from the up-and-down stop")
    Check(board.call.shown and board.call.text.text ~= "", "no call for the dart")
    if dart.code ~= "M" then
        Check(board.flying and board.darts[1].shown, "the dart didn't fly in")
    end
    Run(0.5)
    Check(not board.flying and board.aim and board.aim.phase == "x", "the next dart isn't ready")
    for _ = 1, 2 do
        board.wall.scripts.OnMouseDown(board.wall)
        board.wall.scripts.OnMouseDown(board.wall)
        Run(0.5)
    end
    state = a.ns.match.Current().state
    Check(state.turn == 2 and #state.last.darts >= 1, "three darts didn't end the turn")
    Check(not board.aim and not board.lineX.shown, "the sliders sweep on Jester's turn")
    Check(a:Text("Jester is throwing"), "status doesn't say whose turn")
    board.wall.scripts.OnMouseDown(board.wall)
    Check(a.ns.match.Current().state.turn == 2, "threw on Jester's turn")
end)

Test("darts: scoreboards, finishes, boards and walls", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    a.ns.tables.CreatePractice("darts", "easy", "501")
    Run(1)
    local board = a.env.MaliGuildGamesGamedarts.board
    local match = a.ns.match.Current()
    match.state.scores[1], match.state.turnStart = 100, 100
    board:Update(match.state, 1, true, nil)
    Check(a:Text("Finish: T20  D20"), "no finish suggested at 100")
    Check(board.rows[1].score.text == "100" and board.rows[2].score.text == "501", "remaining scores")
    Check(board.face.texture:find("board%-classic$") and board.wall.surface.texture:find("oak$"), "default board and wall")
    a.ns.SetGameOption("darts", "board", "fel")
    a.ns.SetGameOption("darts", "wall", "felt-green")
    Run(0.1)
    Check(board.face.texture:find("board%-fel$") and board.wall.surface.texture:find("felt%-green$"), "options not applied")
    Check(not board.grid.shown and board.rows[1].shown, "501 shows the cricket grid")

    a.ns.tables.Leave()
    Run(1)
    a.ns.tables.CreatePractice("darts", "easy", "cricket")
    Run(1)
    match = a.ns.match.Current()
    match.state.marks[1][20], match.state.marks[1][19], match.state.marks[1][18] = 1, 2, 3
    match.state.scores[1] = 57
    board:Update(match.state, 1, true, nil)
    local cells = board.grid.cells[1]
    Check(board.grid.shown and not board.rows[1].shown, "cricket shows the 501 rows")
    Check(cells[1].shown and cells[1].texture:find("mark%-1$") and cells[2].texture:find("mark%-2$")
        and cells[3].texture:find("mark%-3$") and not cells[4].shown, "marks wrong")
    Check(board.grid.points[1].text == "57", "points wrong")
    Check(board.finish.text == "", "a finish shown in cricket")
end)

-- One player's guild messages never arrive; whispers still work both ways.

local function Muffle(client)
    world.drop = function(_, to, chatType, from)
        return chatType == "GUILD" and from == client and to ~= client
    end
end

local function PlayFour(a, b, limit)
    for _ = 1, limit do
        local match = a.ns.match.Current()
        if not match or match.result then break end
        local turn = a.ns.games.four.Turn(match.state)
        local mover = a.ns.match.MySeat() == turn and a or b
        local state = mover.ns.match.Current().state
        for column = 1, 7 do
            if mover.ns.games.four.Legal(state, turn, tostring(column)) then
                mover.ns.match.Play(tostring(column))
                break
            end
        end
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

    mali.ns.tables.Create("four", true, true)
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
    PlayFour(mali, story, 60)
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
    Check(story:Text("Hearth & Halberd Lobby"), "lobby chat isn't named for the guild")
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

Test("an error handling one message is logged and reported once, and the next still gets through", function()
    local a, b = Pair()
    local caught = {}
    a.env.geterrorhandler = function() return function(err) caught[#caught + 1] = err end end
    a.ns.comm.On("BOOM", function() error("kaboom") end)
    Fire(a, "CHAT_MSG_ADDON", "MaliGG", "2:BOOM", "WHISPER", "Ithras Grimvalor")
    Fire(a, "CHAT_MSG_ADDON", "MaliGG", "2:BOOM", "WHISPER", "Ithras Grimvalor")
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
    a.ns.match.Play("4")
    Run(7)
    local pending = a.ns.match.Current().pending
    Check(pending and pending.tries == 0, "resent a move that was still waiting to go out")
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

-- Kablammo!: hidden fleets, answered shots, and the reveal

local function KBoard(client)
    return client.env.MaliGuildGamesGamekablammo.board
end

-- Plays one client's side through its board: shots by clicking, answers happen on their own.
local function KTurn(client)
    local board = KBoard(client)
    local match = client.ns.match.Current()
    if not match or match.result or not board:Aiming() then
        return false
    end
    local K = client.ns.games.kablammo
    local move = K.Bot(match.state, client.ns.match.MySeat(), "hard")
    if move:sub(1, 1) == "b" then
        board.mega:Click()
        board.away.cells[tonumber(move:sub(2))]:Click()
    else
        local cells = {}
        for cell in move:sub(2):gmatch("%d+") do cells[#cells + 1] = tonumber(cell) end
        for _, cell in ipairs(cells) do board.away.cells[cell]:Click() end
        if #cells > 1 then board.fire:Click() end
    end
    return true
end

Test("kablammo: a practice game against Jester, played through the board", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    math.randomseed(12)
    a.ns.tables.CreatePractice("kablammo", "normal", "siege", { salvo = true, mega = true })
    Run(1)
    local board = KBoard(a)
    local K = a.ns.games.kablammo
    Check(board.shuffle.shown and board.ready.shown and board.home.pieces[1].shown, "no placement tools")
    Check(board.home.ground.texture:find("ground%-siege$") and board.home.pieces[1].texture:find("demolisher$"),
        "not the siege theme")
    Check(a:Text("Place your fleet, then click Ready."), "status doesn't explain setup")
    board.ready:Click()
    Run(4)
    local state = a.ns.match.Current().state
    Check(state.phase == "play" and not board.shuffle.shown, "the game didn't start after both were ready")
    Check(board.pips[5].shown and board.mega.shown, "no salvo pips or mega bomb")
    for _ = 1, 400 do
        if a.ns.match.Current().result then break end
        KTurn(a)
        Run(1)
    end
    local match = a.ns.match.Current()
    Check(match.result and match.result.reason == "sunk" and not match.result.flagged, "the game didn't end cleanly")
    Check(match.state.reveals[1] and match.state.reveals[2], "fleets weren't revealed")
    Check(board.away.pieces[1].shown, "Jester's fleet isn't shown after the reveal")
    Check(a:Count("MOVE") == 0, "practice moves went out")
end)

Test("kablammo: two players over the network, with a watcher who never sees the fleets", function()
    local a, b = Pair()
    local w = Client("Cara Wynd")
    w:Login()
    Run(10)
    a.ns.tables.Create("kablammo", true, true, "harbor", { salvo = false, mega = false })
    Run(3)
    local id = a.ns.tables.Mine().id
    b.ns.tables.Sit(id, 0)
    Run(3)
    w.ns.tables.Watch(id)
    Run(3)
    a.ns.tables.Start()
    Run(3)
    KBoard(a).ready:Click()
    Run(2)
    Check(b:Text("Place your fleet, then click Ready."), "guest isn't told to place")
    Check(KBoard(a).status.text:find("Waiting for Ithras"), "host isn't told who it's waiting for")
    KBoard(b).ready:Click()
    Run(3)
    math.randomseed(14)
    for _ = 1, 400 do
        if a.ns.match.Current().result then break end
        if not KTurn(a) then KTurn(b) end
        Run(1.5)
    end
    Run(3)
    local K = a.ns.games.kablammo
    local saves = {}
    for i, client in ipairs({ a, b, w }) do
        saves[i] = K.Save(client.ns.match.Current().state)
    end
    Check(a.ns.match.Current().result and not a.ns.match.Current().result.flagged, "no clean finish")
    Check(saves[1] == saves[2] and saves[2] == saves[3], "clients disagree")
    Check(not w.ns.games.kablammo.Secret(w.ns.match.Current().state, 1), "the watcher holds a secret layout")
    for _, client in ipairs({ a, b, w }) do
        Check(client.throttled == 0, client.name .. " hit the message limit")
    end
end)

Test("kablammo: a sunk piece shows as a wreck where it lay, on every board, and the trackers follow", function()
    local a, b = Pair()
    local w = Client("Cara Wynd")
    w:Login()
    Run(10)
    a.ns.tables.Create("kablammo", true, true, "siege")
    Run(3)
    local id = a.ns.tables.Mine().id
    b.ns.tables.Sit(id, 0)
    Run(3)
    w.ns.tables.Watch(id)
    Run(3)
    a.ns.tables.Start()
    Run(3)
    KBoard(a).ready:Click()
    Run(2)
    KBoard(b).ready:Click()
    Run(3)
    local K = a.ns.games.kablammo
    local function Sunk(client)
        local state = client.ns.match.Current().state
        for _, shot in ipairs(state.shots[1]) do
            local index = K.SunkPiece(shot.result)
            if index then return index end
        end
    end
    math.randomseed(21)
    for _ = 1, 300 do
        if Sunk(a) then break end
        if KBoard(a):Aiming() then KTurn(a) else KTurn(b) end
        Run(1.5)
    end
    Run(2)
    local index = Sunk(a)
    Check(index, "Mali never sank anything")
    local real = K.ParseLayout(b.ns.games.kablammo.Secret(b.ns.match.Current().state, 2).layout)[index]
    local function Shows(grid, piece)
        local texture = grid.pieces[piece]
        if not texture.shown then return nil end
        return texture.texture, texture.points[1][2], texture.points[1][3]
    end
    local row, column = K.RowColumn(real.cell)
    for _, view in ipairs({ { KBoard(a).away, "Mali's target grid" }, { KBoard(b).home, "Ithras's own grid" },
        { KBoard(w).away, "the watcher's grid" } }) do
        local art, x, y = Shows(view[1], index)
        Check(art and art:find("%-wreck") and x == column * 26 and y == -row * 26,
            "no wreck in the right place on " .. view[2] .. ": " .. tostring(art) .. " " .. tostring(x) .. "," .. tostring(y))
        Check(view[1].tracker[index].art.texture:find("%-wreck$") and view[1].tracker[index].sunk,
            "tracker not marked on " .. view[2])
        local other = index == 1 and 2 or 1
        Check(not view[1].tracker[other].art.texture:find("wreck") and not view[1].tracker[other].sunk,
            "a piece still afloat shows as sunk on " .. view[2])
        for _, c in ipairs(real.cells) do
            Check(view[1].cells[c].mark.texture:find("flames$"), "the wreck isn't burning on " .. view[2])
        end
    end
    local burning = KBoard(a).away.cells[real.cells[1]]
    local before = burning.frame
    Run(0.15)
    Check(burning.frame ~= before, "the flames aren't moving")
    Check(burning.mark.coords and burning.mark.coords[2] - burning.mark.coords[1] == 0.25, "flames show the whole sheet")
    if #real.cells > 1 then
        local frames = {}
        for _, c in ipairs(real.cells) do frames[KBoard(a).away.cells[c].frame] = true end
        local count = 0
        for _ in pairs(frames) do count = count + 1 end
        Check(count > 1, "every square burns in step")
    end
    KBoard(a):PaintMarks(KBoard(a).away, { { cell = real.cells[1], result = "m" } }, "siege")
    local c = burning.mark.coords
    Check(burning.mark.texture:find("crater$") and c and c[1] == 0 and c[2] == 1 and c[4] == 1
        and burning.mark.w == 26, "a square that burned before keeps the flame's size or frame on its next mark")
    local afloat = 0
    for i = 1, 5 do
        if i ~= index and KBoard(a).away.pieces[i].shown then afloat = afloat + 1 end
    end
    Check(afloat == 0, "Mali can see pieces that haven't sunk")
    Check(KBoard(a).away.tracker[1].name == "Demolisher" and KBoard(a).away.tracker[2].name == "Siege Wagon",
        "tracker uses the table's theme")
end)

Test("kablammo: turning keeps the clicked square, slides to fit, and turns a piece in hand", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    a.ns.tables.CreatePractice("kablammo", "easy", "harbor")
    Run(1)
    local board = KBoard(a)
    local K = a.ns.games.kablammo
    local function Use(layout)
        board.draft, board.held, board.heldWay = K.ParseLayout(layout), nil, nil
        board:Paint()
    end
    -- The Juggernaut lies across the bottom row, with the Frigate's column under its left end.
    Use("90h" .. "51v" .. "07v" .. "37v" .. "28h")
    board.home.cells[92]:Click("RightButton")
    local j = board.draft[1]
    Check(j.way == "v" and j.cell == 52, "the bottom-row piece should stand up through square 92, at " .. j.cell .. j.way)
    Use("00h" .. "51v" .. "07v" .. "37v" .. "28h")
    board.home.cells[2]:Click("RightButton")
    j = board.draft[1]
    Check(j.way == "v" and j.cell == 2, "the top-row piece should hang down from square 2, at " .. j.cell .. j.way)
    Use("00h" .. "11h" .. "21h" .. "31h" .. "41h")
    board.home.cells[3]:Click("RightButton")
    Check(board.draft[1].way == "h" and board.status.text == "There's no room to turn it there.", "turned into its neighbours")

    Use("00h" .. "51v" .. "07v" .. "37v" .. "28h")
    board.home.cells[0]:Click()
    Check(board.held == 1, "didn't pick it up")
    board.home.cells[0]:Click("RightButton")
    Check(board.held == 1 and board.draft[1].way == "h", "turning in hand changed the piece before it was put down")
    board.home.cells[44]:GetScript("OnEnter")(board.home.cells[44])
    local ghost = board:Ghost()
    Check(ghost and ghost[2] == 54, "the outline didn't turn with it")
    board.ready:Click()
    Run(1)
    Check(K.LayoutText(board.draft):sub(1, 3) == "00h", "Ready with a turned piece in hand changed the layout")
end)

Test("kablammo: a right-click turn fits whenever there's room around the square", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    a.ns.tables.CreatePractice("kablammo", "easy", "harbor")
    Run(1)
    local board = KBoard(a)
    local K = a.ns.games.kablammo
    math.randomseed(7)
    local turned, refused = 0, 0
    for _ = 1, 100 do
        local _, pieces = K.RandomLayout()
        board.draft, board.held = pieces, nil
        for index = 1, 5 do
            local piece = board.draft[index]
            local cell = piece.cells[math.random(#piece.cells)]
            local way, length = piece.way == "h" and "v" or "h", K.FLEET[index]
            local room = false
            local row, column = K.RowColumn(cell)
            for shift = 0, length - 1 do
                local r, c = row - (way == "v" and shift or 0), column - (way == "h" and shift or 0)
                local cells = r >= 0 and c >= 0 and K.PieceCells(r * 10 + c, way, length)
                local free = cells and true
                for _, x in ipairs(cells or {}) do
                    local at = board:PieceAt(x)
                    if at and at ~= index then free = false end
                end
                if free then room = true end
            end
            board.home.cells[cell]:Click("RightButton")
            local now = board.draft[index]
            if room then
                turned = turned + 1
                local covers = false
                for _, x in ipairs(now.cells) do
                    if x == cell then covers = true end
                end
                Check(now.way == way and covers, "had room but didn't turn over the clicked square")
            else
                refused = refused + 1
                Check(now.way ~= way, "turned with no room")
            end
        end
    end
    Check(turned > 0 and refused > 0, "the layouts should test both cases")
end)

Test("kablammo: placing pieces, and nothing moves once you're ready", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    a.ns.tables.CreatePractice("kablammo", "easy", "harbor")
    Run(1)
    local board = KBoard(a)
    local K = a.ns.games.kablammo
    local _, pieces = K.RandomLayout()
    board.draft = pieces
    board:Paint()
    local gyro = board.draft[5]
    local from = gyro.cells[1]
    board.home.cells[from]:Click()
    Check(board.held == 5, "didn't pick up the piece")
    local target
    for cell = 0, 99 do
        local cells = K.PieceCells(cell, gyro.way, 2)
        local free = cells ~= nil
        for _, c in ipairs(cells or {}) do
            local at = board:PieceAt(c)
            if at and at ~= 5 then free = false end
        end
        if free and cell ~= from then target = cell break end
    end
    board.home.cells[target]:Click()
    Check(board.held == nil and board.draft[5].cell == target, "didn't move it")
    local blocked = board.draft[1].cells[1]
    board.home.cells[target]:Click()
    board.home.cells[blocked]:Click()
    Check(board.held == 5 and board.draft[5].cell == target, "dropped on top of another piece")
    Check(board.status.text == "It doesn't fit there.", "no word on why it didn't drop")
    board.held = nil
    local way = board.draft[5].way
    board.home.cells[target]:Click("RightButton")
    Check(board.draft[5].way ~= way, "right-click didn't turn it")
    local layout = K.LayoutText(board.draft)
    board.ready:Click()
    Run(1)
    local state = a.ns.match.Current().state
    Check(K.Secret(state, 1).layout == layout, "the layout kept isn't the one placed")
    local before = K.LayoutText(K.ParseLayout(K.Secret(state, 1).layout))
    board.home.cells[target]:Click()
    board.home.cells[0]:Click()
    board.shuffle:Click()
    Check(K.Secret(state, 1).layout == before and not board.shuffle.shown, "pieces moved after Ready")
end)

Test("kablammo: a reload mid-game keeps your hidden fleet and its answers", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    math.randomseed(21)
    a.ns.tables.CreatePractice("kablammo", "normal", "harbor")
    Run(1)
    KBoard(a).ready:Click()
    Run(4)
    for _ = 1, 6 do
        KTurn(a)
        Run(2.5)
    end
    local K = a.ns.games.kablammo
    local before = K.Save(a.ns.match.Current().state)
    local a2 = Client("Mali Gnosis")
    a2.env.MaliGuildGamesCharDB = a.env.MaliGuildGamesCharDB
    a2:Login()
    Run(3)
    Check(K.Save(a2.ns.match.Current().state) == before, "the game didn't come back")
    for _ = 1, 400 do
        if a2.ns.match.Current().result then break end
        KTurn(a2)
        Run(1)
    end
    local result = a2.ns.match.Current().result
    Check(result and not result.flagged, "the game after the reload didn't finish cleanly")
end)

Test("kablammo: readying out of turn waits its turn, and a long game syncs in parts", function()
    local a, b = Pair()
    a.ns.tables.Create("kablammo", true, true, "harbor")
    Run(3)
    b.ns.tables.Sit(a.ns.tables.Mine().id, 0)
    Run(3)
    a.ns.tables.Start()
    Run(3)
    local K = b.ns.games.kablammo
    KBoard(b).ready:Click()
    Run(2)
    Check(not KBoard(b).shuffle.shown and KBoard(b).status.text:find("^Ready%. Waiting for Mali"), "guest not locked in")
    Check(b:Count("MOVE") == 0, "guest's Ready went out before the host's")
    KBoard(a).ready:Click()
    Run(4)
    Check(a.ns.match.Current().state.phase == "play" and b.ns.match.Current().state.phase == "play", "never started")
    math.randomseed(8)
    for _ = 1, 30 do
        if not KTurn(a) then KTurn(b) end
        Run(1.5)
    end
    local before = K.Save(a.ns.match.Current().state)
    Check(#before > 200, "the game should be too long for one message by now")
    local b2 = Client("Ithras Grimvalor")
    b2.env.MaliGuildGamesCharDB = b.env.MaliGuildGamesCharDB
    b2:Login()
    Run(8)
    local back = b2.ns.match.Current()
    Check(back and K.Save(back.state) == K.Save(a.ns.match.Current().state), "the guest didn't get the game back")
    Check(b2:Count("STATEP") == 0 and a:Count("STATEP") >= 2, "the state didn't go in parts")
end)

Test("kablammo: a fleet moved after Ready is flagged to the whole table", function()
    local a, b = Pair()
    a.ns.tables.Create("kablammo", true, true, "siege")
    Run(3)
    b.ns.tables.Sit(a.ns.tables.Mine().id, 0)
    Run(3)
    a.ns.tables.Start()
    Run(3)
    KBoard(a).ready:Click()
    KBoard(b).ready:Click()
    Run(3)
    local K = b.ns.games.kablammo
    local state = b.ns.match.Current().state
    local secret = K.Secret(state, 2)
    local layout = K.RandomLayout()
    while layout == secret.layout do layout = K.RandomLayout() end
    secret.layout = layout
    math.randomseed(3)
    for _ = 1, 400 do
        if a.ns.match.Current().result then break end
        if not KTurn(a) then KTurn(b) end
        Run(1.5)
    end
    Run(3)
    local result = a.ns.match.Current().result
    Check(result and (result.flagged == 2 or result.reason == "mismatch"), "the moved fleet wasn't caught: "
        .. tostring(result and result.reason) .. " " .. a.ns.games.kablammo.Save(a.ns.match.Current().state))
    Check(a:Text("didn't match"), "the host isn't told")
end)

local function Icon(client)
    local button = MinimapButton(client)
    return button and button.icon.texture or ""
end

local function Notices(client)
    local lines = {}
    for _, line in ipairs(client.out) do
        if line:find("MGG") then lines[#lines + 1] = line end
    end
    return lines
end

Test("lobby notices: chat in the main window, a gold minimap button, and a sound you opt into", function()
    local a, b = Pair()
    a.ns.chat.Send("lobby", "anyone up for darts?")
    Run(2)
    local line = Notices(b)[1]
    Check(line and line:find("MGG Lobby >|r ", 1, true) and line:find("Mali Gnosis|r: anyone up for darts%?"),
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
    a.ns.tables.Create("four", true, true)
    Run(10)
    Check(#Notices(b) == 0, "a table that was there at login got announced")
    a.ns.tables.Leave()
    Run(35)
    a.ns.tables.Create("darts", true, true, "cricket")
    Run(5)
    local lines = Notices(b)
    Check(#lines == 1 and lines[1]:find("MGG >|r Mali opened a Darts table (Cricket).", 1, true),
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
    a.ns.tables.Create("four", false, true)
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
    a.ns.tables.Create("checkers", true, true)
    Run(5)
    Check(#Notices(b) == 1, "announced while the lobby was open")
end)

local function LobbyRows(client)
    local rule = client.ns.lobbyWindow.chatRule
    local y = rule.points[#rule.points][3]
    return (-86 - 8 - y) / 66
end

Test("lobby divider: drags a table row at a time, keeps its limits, and survives a reload", function()
    local a = Pair()
    a.ns.ToggleLobby()
    local window = a.ns.lobbyWindow
    local grip = window.chatGrip
    Check(LobbyRows(a) == 4, "default should be 4 tables, got " .. LobbyRows(a))
    grip.mouseOver = true
    RunScript(grip, "OnEnter")
    local accent = a.ns.style.Color("accent")
    Check(window.chatRule.color[1] == accent[1] and window.chatRule.color[3] == accent[3], "the line didn't light up")
    local function DragTo(fromTop)
        a.cursorY = 800 - fromTop
        grip.scripts.OnUpdate(grip, 0.02)
    end
    RunScript(grip, "OnMouseDown")
    DragTo(226)
    Check(LobbyRows(a) == 2, "dragging up should leave 2 tables, got " .. LobbyRows(a))
    DragTo(250)
    Check(LobbyRows(a) == 2, "should snap to whole rows")
    DragTo(0)
    Check(LobbyRows(a) == 2, "went below 2 tables")
    DragTo(292)
    Check(LobbyRows(a) == 3, "didn't follow back down")
    DragTo(2000)
    Check(LobbyRows(a) == 4 and a.ns.charDB.lobbyChat >= 150, "chat squeezed below its minimum")
    DragTo(226)
    RunScript(grip, "OnMouseUp")
    Check(grip.scripts.OnUpdate == nil, "still dragging after letting go")
    Check(a.ns.charDB.lobbyChat == 308, "chat height not saved: " .. tostring(a.ns.charDB.lobbyChat))
    window:SetSize(700, 740)
    a.ns.charDB.sizes = { lobby = { 700, 740 } }
    Check(LobbyRows(a) == 5, "a taller window should give tables the room, got " .. LobbyRows(a))

    local a2 = Client("Mali Gnosis")
    a2.env.MaliGuildGamesCharDB = a.env.MaliGuildGamesCharDB
    a2.env.MaliGuildGamesDB = a.env.MaliGuildGamesDB
    a2:Login()
    Run(5)
    a2.ns.ToggleLobby()
    Check(LobbyRows(a2) == 5, "divider lost on reload, got " .. LobbyRows(a2))
    RunScript(a2.ns.lobbyWindow.chatGrip, "OnDoubleClick")
    Check(a2.ns.charDB.lobbyChat == nil, "double-click didn't reset")
end)

Test("a build can report 0.1.2 and still send games in a form 0.1.2 reads", function()
    local a = Client("Mali Gnosis", { meta = { Version = "0.1.2", ["X-Build"] = "0.1.3-test2" } })
    local b = Client("Ithras Grimvalor", { meta = { Version = "0.1.2" } })
    a:Login()
    b:Login()
    Run(10)
    Check(b.ns.peers["Mali Gnosis"] and b.ns.peers["Mali Gnosis"].version == "0.1.2", "the test build didn't say 0.1.2")
    Check(not b:Said("newer Mali Guild Games"), "the 0.1.2 player was told to update")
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
                Check(not perSeat[entry.pos], "two moves floating over one seat at once")
                perSeat[entry.pos] = true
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

Test("the New table list: favorites first, then each group, with stars that stick", function()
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
            if f.kind == "Button" and f.text and f.text.kind == "FontString" and a:Visible(f) and f.star then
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
    Check(Labels() == "Favorites,Chess,Darts,Hold'em,Board games,Checkers,Four in a Row,Kablammo!,Dice and darts,Greedle",
        "the list isn't grouped with favorites first: " .. Labels())
    for _, row in ipairs(Rows()) do
        if row.text.text == "Chess" then row.star:Click() break end
    end
    Check(Labels() == "Favorites,Darts,Hold'em,Board games,Checkers,Chess,Four in a Row,Kablammo!,Dice and darts,Greedle",
        "unstarring didn't move Chess back: " .. Labels())
    Check(a.env.MaliGuildGamesDB.favoriteGames.chess == nil and a.env.MaliGuildGamesDB.favoriteGames.holdem,
        "the favorites weren't saved")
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

Test("holdem: deck and surface options repaint the table", function()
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
    Check(Uses("chips%-frost$") and Uses("ice$"), "the frost deck isn't the default")
    a.ns.SetGameOption("holdem", "deck", "classic")
    Run(0.3)
    Check(Uses("chips%-classic$") and Uses("felt%-green$"), "the classic deck didn't paint")
    a.ns.SetGameOption("holdem", "deck", "mali")
    Run(0.5)
    Check(Uses("chips%-mali$") and not Uses("chips%-classic$") and Uses("felt%-violet$"), "Mali deck didn't repaint")
    a.ns.SetGameOption("holdem", "felt", "oak")
    Run(0.5)
    Check(Uses("surfaces\\oak$") and not Uses("felt%-violet$"), "the surface didn't change")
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
            local handle = io.open(file .. ".tga", "rb") or io.open(file, "rb")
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
        local chips = board.seats[pos].plate.chips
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
            Check(plate.chips.text == plate.chips.text:match("^[%d,]+$"), "a folded plate shows " .. tostring(plate.chips.text))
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
        Spy(board.seats[pos].plate.chips, "chips" .. pos)
        Spy(board.seats[pos].plate.name, "name" .. pos)
    end
    Run(1.5)
    for pos = 0, 5 do
        local plate = board.seats[pos].plate
        if plate.shown then
            Check((cleared["chips" .. pos] or 0) >= 2, "the chips at position " .. pos .. " weren't redrawn twice")
            Check((cleared["name" .. pos] or 0) >= 2, "the name at position " .. pos .. " wasn't redrawn twice")
            Check(plate.chips.text:match("^[%d,]+$"), "position " .. pos .. " shows " .. tostring(plate.chips.text))
        end
    end
    Check(board.seats[0].plate.chips.text == "1,000" or board.seats[0].plate.chips.text:match("^%d"), "my own count")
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

Test("holdem: each deck has its room, the felt is masked, and Plain brings back the old look", function()
    local a = Client("Mali Gnosis")
    a:Login()
    Run(3)
    a.ns.tables.CreatePractice("holdem", "normal", "cash", nil, 2)
    Run(1)
    local board = HBoard(a)
    local rooms = { classic = "room%-damask$", mali = "room%-tufted$", tavern = "room%-planks$", fel = "room%-stone$",
        frost = "room%-sky$" }
    for deck, pattern in pairs(rooms) do
        a.ns.SetGameOption("holdem", "deck", deck)
        Run(0.3)
        Check(board.room.shown and RoomUses(a, pattern), deck .. " didn't get its room")
        Check(not board.felt.surround[1].shown and not board.maliFill.shown, deck .. ": the old corners still show")
        Check(board.felt.felt.masks and board.felt.felt.masks[1] == board.felt.mask, "the felt isn't masked")
        Check(board.felt.print.shown and board.felt.print.vertex[4] == 0.2, deck .. ": the print isn't there")
        if deck == "frost" then Check(RoomUses(a, "room%-stars$"), "the night terrace has no stars") end
    end
    a.ns.SetGameOption("holdem", "deck", "mali")
    a.ns.SetGameOption("holdem", "room", "tavern")
    Run(0.3)
    Check(RoomUses(a, "room%-planks$") and not RoomUses(a, "room%-tufted$"), "the room choice didn't win over the deck")
    a.ns.SetGameOption("holdem", "room", "plain")
    Run(0.3)
    Check(not board.room.shown and board.felt.surround[1].shown and board.maliFill.shown, "Plain didn't bring back the old look")
    a.ns.SetGameOption("holdem", "room", "lounge")
    Run(0.3)
    local lamp = board.room.lamps[1].halo
    local seen = {}
    for _ = 1, 20 do
        Run(0.05)
        seen[string.format("%.3f", lamp.vertex[4])] = true
    end
    local count = 0
    for _ in pairs(seen) do count = count + 1 end
    Check(count > 3, "the candles don't flicker")
    Check(RoomUses(a, "room%-wash$") and not board.room.lamps[1].core, "the lamps still have a bright point")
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
                Check(l >= 0 and t >= 0 and r <= w + 0.01 and b <= h + 0.01 and l < r and t < b,
                    key .. ": a light reaches outside the room")
                local c = light.coords or { 0, 1, 0, 1 }
                for i = 1, 4 do Check(c[i] >= 0 and c[i] <= 1, key .. ": a light's picture is cut wrong") end
            end
        end
        Check(lit >= 2, key .. " has no light")
    end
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
    for _, emote in ipairs({ "thank", "charge", "sigh", "cheer", "laugh", "rasp" }) do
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
    a.ns.SetGameOption("holdem", "voices", false)
    local function Voices()
        local list = {}
        for _, entry in ipairs(a.voiceLog or {}) do
            if kits[entry.id] then list[#list + 1] = { kit = kits[entry.id], at = entry.at } end
        end
        return list
    end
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
    Run(1)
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

Test("log is capped and saved", function()
    local a = Client("Mali Gnosis")
    a:Login()
    for _ = 1, 400 do a.ns.comm.Log("x") end
    Check(#a.env.MaliGuildGamesDB.log == 300, "log not capped")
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

print(string.format("\n%d passed, %d failed", results.passed, results.failed))
os.exit(results.failed == 0 and 0 or 1)
