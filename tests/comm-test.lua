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
    Click = function(self)
        if self.enabled == false then return end
        if self.kind == "CheckButton" then self.checked = not self.checked end
        RunScript(self, "OnClick")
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
    GetRegions = function() return end,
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
        UIParent = NewFrame(client, "Frame"),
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
        PlaySound = function(id)
            client.sounds = (client.sounds or 0) + 1
            client.played = client.played or {}
            table.insert(client.played, id)
        end,
        SOUNDKIT = { READY_CHECK = 8960, IG_MAINMENU_OPTION_CHECKBOX_ON = 856, IG_MAINMENU_OPTION_CHECKBOX_OFF = 857,
            MAP_PING = 3175, UI_EPICLOOT_TOAST = 31578, IG_QUEST_FAILED = 847 },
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
        C_AddOns = { GetAddOnMetadata = function() return "0.1-test8" end },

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
