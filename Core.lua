local addonName, ns = ...
local comm = ns.comm

local GetMetadata = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
local VERSION = GetMetadata(addonName, "Version") or "?"
local BUILD = GetMetadata(addonName, "X-Build")
local SHOWN = (BUILD and BUILD ~= VERSION) and (VERSION .. " (build " .. BUILD .. ")") or VERSION

local LOG_LIMIT = 300
local HELLO_DELAY = 5
local HERE_JITTER = 3
local REFRESH = 300
local REFRESH_JITTER = 60
local ASK_AGAIN = 60
local LONELY_WAIT = 10
local LONELY_LIMIT = 40
local PING_TIMEOUT = 10
local BURST_LIMIT = 15
local BURST_REPORT_DELAY = 20

local db
local peers = {}
ns.peers = peers
ns.VERSION = VERSION
local roster = {}
local pings = {}
local bursts = {}
local nextPing = 0
local warnedNewer = false

local function Print(message)
    print("|cffb898eeMaliGuildGames:|r " .. message)
end

local listeners = {}

function ns.Listen(event, callback)
    listeners[event] = listeners[event] or {}
    table.insert(listeners[event], callback)
end

function ns.Notify(event, ...)
    for _, callback in ipairs(listeners[event] or {}) do
        callback(...)
    end
end

local function Log(message, show)
    if db then
        local log = db.log
        log[#log + 1] = date("%H:%M:%S ") .. message
        if #log > LOG_LIMIT then
            table.remove(log, 1)
        end
    end
    if show or (db and db.verbose) then
        Print(message)
    end
end
comm.Log = Log
ns.Print = Print
ns.Log = Log

-- Forever has no realms; names are used exactly as the game shows them.
function ns.CleanName(name)
    if type(name) ~= "string" then
        return nil
    end
    name = name:match("^%s*(.-)%s*$")
    if name == "" then
        return nil
    end
    return name
end

-- UnitName("player") gives only the first name on Forever, while chat and the
-- roster use the full one, so every form we learn for ourselves is kept.
local myNames = {}

local function LearnMyName(name)
    name = ns.CleanName(name)
    if name and not myNames[name:lower()] then
        myNames[name:lower()] = true
        ns.player = name
        Log("Recognized myself as " .. name)
    end
end

ns.LearnMyName = LearnMyName

function ns.IsMe(name)
    name = ns.CleanName(name)
    return name ~= nil and myNames[name:lower()] == true
end

local session = string.format("%06x", math.random(0, 0xffffff))
ns.session = session

-- Some answers from the game are "secret" while it's busy (in combat, say):
-- even testing them as true or false is an error, so check before using them.
function ns.IsSecret(value)
    return issecretvalue ~= nil and issecretvalue(value) and true or false
end

local lastStatus = "here"

function ns.MyStatus()
    if not UnitIsAFK then return "here" end
    local away = UnitIsAFK("player")
    if ns.IsSecret(away) then return lastStatus end
    lastStatus = away and "away" or "here"
    return lastStatus
end

local function IsTrial()
    return (IsTrialAccount ~= nil and IsTrialAccount())
        or (IsVeteranTrialAccount ~= nil and IsVeteranTrialAccount())
        or false
end

function ns.IsTrial()
    return IsTrial()
end

local function RequestRoster()
    if not IsInGuild() then
        return
    end
    if C_GuildInfo and C_GuildInfo.GuildRoster then
        C_GuildInfo.GuildRoster()
    elseif GuildRoster then
        GuildRoster()
    end
end

local myGuid

local IsSecret = ns.IsSecret

ns.RequestRoster = RequestRoster

local function ReadRoster()
    wipe(roster)
    local total = GetNumGuildMembers()
    for i = 1, total do
        local name, _, _, _, _, _, _, _, online, _, class, _, _, _, _, _, guid = GetGuildRosterInfo(i)
        if IsSecret(name) then name = nil end
        if IsSecret(online) then online = true end
        if IsSecret(class) then class = nil end
        if not IsSecret(guid) and name and guid and myGuid and guid == myGuid then
            LearnMyName(name)
        end
        if name then
            name = ns.CleanName(name)
            if name then
                roster[name:lower()] = { name = name, online = online and true or false, class = class }
            end
        end
    end
    ns.Notify("ROSTER")
end

local function FindMember(input)
    local name = ns.CleanName(input)
    return name and roster[name:lower()]
end
ns.FindMember = FindMember

-- Before the roster loads, a guildmate who just spoke to us counts as online.
function ns.IsOnline(name)
    local member = name and roster[name:lower()]
    if member then
        return member.online
    end
    return next(roster) == nil
end

function ns.FirstName(name)
    return name and (name:match("^(%S+)")) or name
end

function ns.Initial(name)
    return name and name:match("^[%z\1-\127\194-\244][\128-\191]*") or "?"
end

-- Class colors carry meaning, so they never follow the theme.
function ns.ClassColor(name)
    local class
    if name and ns.IsMe(name) then
        class = select(2, UnitClass("player"))
    else
        local member = name and roster[name:lower()]
        class = member and member.class
    end
    local color = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if color then
        return color.r, color.g, color.b
    end
    return 0.62, 0.62, 0.62
end

-- Orders versions like "0.1-test8" < "0.1-test8c" < "0.1-test9" < "0.1".
-- A word such as "test" sorts before the release it leads to.
function ns.CompareVersions(a, b)
    local function Parts(version)
        local list = {}
        for piece in tostring(version or ""):gmatch("%w+") do
            local word, rest = piece:match("^(%a*)(.*)$")
            if word ~= "" then
                list[#list + 1] = word:lower()
            end
            -- A letter right after a number is a patch: 8b comes after 8.
            for number, patch in rest:gmatch("(%d+)(%a*)") do
                local value = tonumber(number)
                if patch ~= "" then
                    value = value + (patch:lower():byte(1) - 96) / 100
                end
                list[#list + 1] = value
            end
        end
        return list
    end
    local left, right = Parts(a), Parts(b)
    for i = 1, math.max(#left, #right) do
        local x, y = left[i], right[i]
        if x == nil or y == nil then
            local extra = x or y
            local older = type(extra) == "string"
            if x == nil then
                return older and 1 or -1
            end
            return older and -1 or 1
        end
        if type(x) ~= type(y) then
            return type(x) == "string" and -1 or 1
        end
        if x ~= y then
            return x < y and -1 or 1
        end
    end
    return 0
end

local function Seen(sender, protocol, version, status)
    local peer = peers[sender] or {}
    peers[sender] = peer
    peer.protocol, peer.version, peer.seen = protocol, version or "?", time()
    peer.away = status == "away"
    local newer = protocol > comm.PROTOCOL or (version and ns.CompareVersions(version, VERSION) > 0)
    if newer and not warnedNewer then
        warnedNewer = true
        Print(sender .. " has a newer Mali Guild Games (" .. tostring(version) .. "). Update to keep playing together.")
    end
    ns.Notify("PEERS")
end

comm.On("STATUS", function(sender, _, _, status)
    local peer = peers[sender]
    if peer then
        peer.away = status == "away"
        ns.Notify("PEERS")
    end
end)

local lastStatus

local function ShareStatus()
    local status = ns.MyStatus()
    if status == lastStatus then
        return
    end
    lastStatus = status
    for name in pairs(peers) do
        if ns.IsOnline(name) then
            comm.Send("STATUS", "WHISPER", name, { status })
        end
    end
end

-- A refresh hello every few minutes lets guildmates who missed the first one find us.
local function SayHello(refresh)
    if not IsInGuild() or IsTrial() then
        return
    end
    comm.Send("HELLO", "GUILD", nil, { VERSION, session, ns.MyStatus(), refresh and "r" or "" })
end

-- For someone our guild messages don't reach, or someone we've only just noticed.
local function HelloTo(name)
    if IsTrial() then
        return
    end
    comm.Send("HELLO", "WHISPER", name, { VERSION, "w" .. session, ns.MyStatus(), "" })
end
ns.net.OnWhisperOnly = HelloTo

local refreshing = false

-- Nobody answered our hello. Either nobody else has the addon or our guild
-- messages aren't getting out, so online guildmates get a whispered hello.
local function NobodyAnswered()
    if next(peers) or not IsInGuild() then
        return
    end
    local sent = 0
    for _, member in pairs(roster) do
        if member.online and not ns.IsMe(member.name) and sent < LONELY_LIMIT then
            sent = sent + 1
            HelloTo(member.name)
        end
    end
end

local function Refresh()
    SayHello(true)
    C_Timer.After(REFRESH + math.random() * REFRESH_JITTER, Refresh)
end

comm.On("HELLO", function(sender, channel, protocol, version, token, status, refresh)
    if token == session then
        LearnMyName(sender)
        return
    end
    local known = peers[sender] ~= nil
    Seen(sender, protocol, version, status)
    if protocol == comm.PROTOCOL then
        ns.net.Check(sender)
    end
    if refresh == "r" and known then
        return
    end
    Log(sender .. " said hello (" .. tostring(version) .. ") via " .. tostring(channel))
    ns.Notify("HELLO", sender)
    if IsTrial() then
        return
    end
    C_Timer.After(math.random() * HERE_JITTER, function()
        comm.Send("HERE", "WHISPER", sender, { VERSION, ns.MyStatus(), token })
    end)
end)

comm.On("HERE", function(sender, _, protocol, version, status, token)
    Seen(sender, protocol, version, status)
    if token == session then
        ns.net.Confirm(sender)
    elseif protocol == comm.PROTOCOL then
        ns.net.Check(sender)
    end
    Log(sender .. " is here (" .. tostring(version) .. ")")
end)

-- Anyone we hear from that we haven't met gets a hello back, so they show up in the lobby.
local asked = {}
local QUIET = { HELLO = true, HERE = true, PROBE = true, SEEN = true }

function comm.Heard(sender, channel, kind)
    ns.net.Heard(sender, channel)
    if kind ~= "TABLE" then
        Log("Got " .. kind .. " from " .. sender .. " via " .. tostring(channel))
    end
    if not peers[sender] and not QUIET[kind] and IsInGuild() then
        local key = sender:lower()
        if not asked[key] or GetTime() - asked[key] > ASK_AGAIN then
            asked[key] = GetTime()
            HelloTo(sender)
        end
    end
end

comm.On("PING", function(sender, _, _, id)
    Log("Ping from " .. sender)
    comm.Send("PONG", "WHISPER", sender, { id })
end)

comm.On("PONG", function(sender, _, _, id)
    id = tonumber(id)
    local ping = id and pings[id]
    if not ping or ping.target:lower() ~= sender:lower() then
        return
    end
    pings[id] = nil
    local ms = math.floor((GetTime() - ping.sent) * 1000 + 0.5)
    Log(string.format("Pong from %s in %d ms.", sender, ms), true)
end)

comm.On("BURST", function(sender, _, _, index, count)
    local burst = bursts[sender]
    if not burst then
        burst = { got = 0, count = tonumber(count) or 0 }
        bursts[sender] = burst
        C_Timer.After(BURST_REPORT_DELAY, function()
            bursts[sender] = nil
            Log(string.format("Burst from %s: received %d of %d.", sender, burst.got, burst.count), true)
        end)
    end
    burst.got = burst.got + 1
end)

function ns.CanMessage()
    if IsTrial() then
        Print("Trial and veteran accounts can't send addon messages on WoW Forever.")
        return false
    elseif not IsInGuild() then
        Print("You need to be in a guild.")
        return false
    end
    return true
end

local function Ping(input)
    if input == "" then
        Print("Usage: /mgg ping <name>")
        return
    end
    if not ns.CanMessage() then
        return
    end
    local member = FindMember(input)
    if not member then
        RequestRoster()
        Print(input .. " isn't in your guild roster. If they just joined, try again in a moment.")
        return
    elseif ns.IsMe(member.name) then
        Print("You can't ping yourself.")
        return
    elseif not member.online then
        Print(member.name .. " is offline.")
        return
    end
    nextPing = nextPing + 1
    local id = nextPing
    pings[id] = { target = member.name, sent = GetTime() }
    comm.Send("PING", "WHISPER", member.name, { id }, function(code)
        if code ~= 0 then
            pings[id] = nil
            Log("Ping to " .. member.name .. " failed: " .. comm.ResultName(code), true)
        end
    end)
    C_Timer.After(PING_TIMEOUT, function()
        if pings[id] then
            pings[id] = nil
            Log("No answer from " .. member.name .. " after " .. PING_TIMEOUT
                .. " s. They may not have MaliGuildGames running.", true)
        end
    end)
end

local function Summarize(results)
    local runs, first = {}, 1
    for i = 2, #results + 1 do
        if results[i] ~= results[first] then
            local span = (i - 1 == first) and tostring(first) or (first .. "-" .. (i - 1))
            runs[#runs + 1] = span .. " " .. comm.ResultName(results[first])
            first = i
        end
    end
    return table.concat(runs, ", ")
end

local function Burst(args)
    local raw, count = args:match("^(raw)%s+(%d+)$")
    if not raw then
        count = args:match("^(%d+)$")
    end
    count = tonumber(count)
    if not count or count < 1 then
        Print("Usage: /mgg burst <count>, or /mgg burst raw <count> (up to " .. BURST_LIMIT .. ")")
        return
    end
    if not ns.CanMessage() then
        return
    end
    count = math.min(count, BURST_LIMIT)
    if raw then
        local results = {}
        for i = 1, count do
            results[i] = comm.SendRaw("BURST", "GUILD", nil, { i, count })
        end
        Log("Raw burst of " .. count .. ": " .. Summarize(results), true)
        return
    end
    local started = GetTime()
    for i = 1, count do
        comm.Send("BURST", "GUILD", nil, { i, count }, function(code)
            Log(string.format("Burst %d/%d went out at %.1f s: %s", i, count, GetTime() - started,
                comm.ResultName(code)), true)
        end)
    end
end

local function Who()
    local names = {}
    for name in pairs(peers) do
        names[#names + 1] = name
    end
    table.sort(names)
    if #names == 0 then
        Print("No guildmates with MaliGuildGames seen yet.")
        return
    end
    Print("Guildmates with MaliGuildGames:")
    for _, name in ipairs(names) do
        local member = roster[name:lower()]
        local state = (member and member.online) and "online" or "offline"
        Print(string.format("  %s, %s, %s%s", name, peers[name].version, state, peers[name].away and ", away" or ""))
    end
end

local function Status()
    local status = comm.Status()
    local inInstance = IsInInstance()
    Print("Version " .. SHOWN .. ", protocol " .. comm.PROTOCOL .. ". You are " .. tostring(ns.player) .. ".")
    Print("Guild: " .. (IsInGuild() and "yes" or "no") .. ". Trial or veteran account: " .. (IsTrial() and "yes" or "no") .. ".")
    Print("Prefix registered: " .. (status.registered and "yes" or "no") .. ". In an instance: " .. (inInstance and "yes" or "no") .. ".")
    Print(string.format("Guild message allowance: %d/%d. Queued: %d.%s", status.tokens, status.max, status.queued,
        status.paused and " Paused by lockdown." or ""))
end

local function Ago(at)
    if not at then
        return "never"
    end
    local seconds = math.floor(GetTime() - at)
    return seconds < 120 and (seconds .. " s ago") or (math.floor(seconds / 60) .. " min ago")
end

-- Everything worth a screenshot when games or chat aren't getting through.
local function Report()
    local status = comm.Status()
    local guild = GetGuildInfo and GetGuildInfo("player")
    Print("Report for " .. tostring(ns.player) .. ": version " .. SHOWN .. ", protocol " .. comm.PROTOCOL
        .. ", guild " .. tostring(guild or (IsInGuild() and "?" or "none")) .. (IsTrial() and ", trial account" or "") .. ".")
    Print(string.format("Queue: %d waiting%s, allowance %d/%d%s. Logged chat: %s.", status.queued,
        status.queued > 0 and (", oldest " .. status.oldest .. " s") or "", status.tokens, status.max,
        status.paused and ", paused" or "", comm.LoggedWorks() and "yes" or "no"))
    local names = {}
    for name in pairs(peers) do
        names[#names + 1] = name
    end
    table.sort(names)
    if #names == 0 then
        Print("No guildmates with the addon heard from yet.")
    end
    for _, name in ipairs(names) do
        local peer, path = peers[name], ns.net.Path(name)
        local route = "guild channel not checked yet"
        if path and path.guild == true then
            route = "guild channel works"
        elseif path and path.guild == false then
            route = "guild channel fails, whispering"
        end
        Print(string.format("  %s %s%s: %s; heard on guild %s, by whisper %s.", name, tostring(peer.version),
            ns.net.Around(name) and "" or " (offline)", route, Ago(path and path.heardGuild), Ago(path and path.heardWhisper)))
    end
    if #comm.errors > 0 then
        Print("Recent errors:")
        for _, line in ipairs(comm.errors) do
            Print("  " .. line)
        end
    end
end

local function ShowLog(args)
    if args == "clear" then
        wipe(db.log)
        Print("Log cleared.")
    elseif args == "show" then
        local log = db.log
        for i = math.max(1, #log - 19), #log do
            Print(log[i])
        end
    else
        db.verbose = not db.verbose
        Print("Message log in chat " .. (db.verbose and "on" or "off") .. ". It's always saved for bug reports.")
    end
end

local function ChatCheck()
    if not ns.CanMessage() then
        return
    end
    local send = C_ChatInfo.SendAddonMessageLogged
    if not send then
        Print("SendAddonMessageLogged doesn't exist on this client.")
        return
    end
    local listener = ns.chatCheck or CreateFrame("Frame")
    ns.chatCheck = listener
    listener:RegisterEvent("CHAT_MSG_ADDON_LOGGED")
    listener:SetScript("OnEvent", function(_, _, prefix, text)
        if prefix == comm.PREFIX and text == "1:LOGTEST" then
            listener:UnregisterEvent("CHAT_MSG_ADDON_LOGGED")
            Print("Logged message came back. Chat can use it.")
        end
    end)
    local ok, result = pcall(send, comm.PREFIX, "1:LOGTEST", "WHISPER", ns.player)
    local code = ok and ((result == nil or result == true) and 0 or result) or 9
    Print("Sent a logged test message to yourself: " .. comm.ResultName(code)
        .. (ok and "" or (" (" .. tostring(result) .. ")")) .. ". Waiting for it to arrive...")
    C_Timer.After(5, function()
        if listener:IsEventRegistered("CHAT_MSG_ADDON_LOGGED") then
            listener:UnregisterEvent("CHAT_MSG_ADDON_LOGGED")
            Print("The logged test message never arrived.")
        end
    end)
end

local debugCommands = {
    chat = ChatCheck,
    hello = function()
        if ns.CanMessage() then
            SayHello()
            Print("Said hello to the guild. Replies arrive within a few seconds; see /mgg debug who.")
        end
    end,
    ping = Ping,
    burst = Burst,
    who = Who,
    status = Status,
    report = Report,
    log = ShowLog,
}

ns.debugCommands = debugCommands

local function Help()
    Print("/mgg  open the lobby")
    Print("/mgg flavor  theme, colors, text size and sounds")
    Print("/mgg reset  put every window back to its first size and place")
    Print("/mgg debug  testing tools")
end

local function DebugHelp()
    Print("Testing tools:")
    Print("  /mgg debug hello  announce yourself to guildmates")
    Print("  /mgg debug who  guildmates seen with the addon")
    Print("  /mgg debug ping <name>  round trip to one guildmate")
    Print("  /mgg debug burst <n>  send n guild messages through the rate limiter")
    Print("  /mgg debug burst raw <n>  send them all at once, to see the server's limit")
    Print("  /mgg debug report  everything to share when games or chat aren't getting through")
    Print("  /mgg debug status  connection details")
    Print("  /mgg debug log  toggle the message log in chat (show, clear)")
    Print("  /mgg debug chat  check that logged messages work, for lobby chat")
    Print("  /mgg debug tables  every table your client knows about")
    Print("  /mgg debug sounds  play each game sound in turn")
end

local function Split(message)
    local command, args = message:match("^%s*(%S*)%s*(.-)%s*$")
    return command:lower(), args
end

SLASH_MALIGUILDGAMES1 = "/mgg"
SLASH_MALIGUILDGAMES2 = "/maliguildgames"
SlashCmdList.MALIGUILDGAMES = function(message)
    local command, args = Split(message)
    if command == "" then
        if ns.ToggleLobby then ns.ToggleLobby() end
    elseif command == "flavor" then
        if ns.ToggleFlavor then ns.ToggleFlavor() end
    elseif command == "reset" then
        if ns.charDB then
            ns.charDB.sizes, ns.charDB.gamePoints = nil, nil
            ns.charDB.lobbyPoint, ns.charDB.tablePoint = nil, nil
        end
        Print("Every window will be back to its first size and place after a /reload.")
    elseif command == "debug" then
        local sub, rest = Split(args)
        local handler = debugCommands[sub]
        if handler then
            handler(rest)
        else
            DebugHelp()
        end
    else
        Help()
    end
end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("GUILD_ROSTER_UPDATE")
events:RegisterEvent("PLAYER_GUILD_UPDATE")
events:RegisterEvent("PLAYER_FLAGS_CHANGED")
events:SetScript("OnEvent", function(_, event, arg1, arg2)
    if event == "ADDON_LOADED" and arg1 == addonName then
        MaliGuildGamesDB = MaliGuildGamesDB or {}
        db = MaliGuildGamesDB
        db.log = db.log or {}
        MaliGuildGamesCharDB = MaliGuildGamesCharDB or {}
        ns.db, ns.charDB = db, MaliGuildGamesCharDB
        Log("Loaded " .. VERSION)
        ns.Notify("LOADED")
    elseif event == "PLAYER_LOGIN" then
        myGuid = UnitGUID("player")
        LearnMyName(UnitName("player"))
        RequestRoster()
        ns.Notify("LOGIN")
        if IsTrial() then
            Print("Trial and veteran accounts can't send addon messages on WoW Forever, so games need a full account.")
        end
    elseif event == "PLAYER_ENTERING_WORLD" then
        if arg1 or arg2 then
            C_Timer.After(HELLO_DELAY, SayHello)
            C_Timer.After(HELLO_DELAY + LONELY_WAIT, NobodyAnswered)
            if not refreshing then
                refreshing = true
                C_Timer.After(REFRESH, Refresh)
            end
        end
    elseif event == "GUILD_ROSTER_UPDATE" then
        ReadRoster()
    elseif event == "PLAYER_GUILD_UPDATE" then
        RequestRoster()
    elseif event == "PLAYER_FLAGS_CHANGED" and arg1 == "player" then
        ShareStatus()
    end
end)
