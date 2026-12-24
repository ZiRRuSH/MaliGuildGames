local _, ns = ...
local comm = ns.comm

-- Who a message is for, and how to reach them. The lobby and tables name an
-- audience (one player, the guild, a table); this file picks the channels.
-- The guild channel can fail one way between two players while whispers still
-- work, so each guildmate we hear from gets a probe on the guild channel, and
-- anyone who doesn't answer it gets whispered copies of guild messages.
local net = {}
ns.net = net

local PROBE_DELAY = 3
local PROBE_WAIT = 10
local PROBE_LIMIT = 6
local RECHECK = 300
local SEEN_LIMIT = 200
local RECENT = 600

-- paths[lower name] = { name, guild = true / false / nil (not yet known), checkedAt, heardGuild, heardWhisper }
local paths = {}
net.paths = paths
local waiting = {}
local probes = {}
local probeQueued = false
local nextToken = 0

local function Path(name)
    local key = name:lower()
    local path = paths[key]
    if not path then
        path = { name = name }
        paths[key] = path
    end
    return path
end

function net.Path(name)
    return name and paths[name:lower()]
end

-- Our guild messages don't reach this player, so they're whispered copies instead.
function net.WhisperOnly(name)
    local path = name and paths[name:lower()]
    return path ~= nil and path.guild == false
end

local function Changed()
    ns.Notify("PATHS")
end

-- Online by the roster, or heard from lately (the roster can lag behind).
local function Around(name)
    return ns.IsOnline(name) or comm.HeardRecently(name, RECENT)
end
net.Around = Around

local function SendProbes()
    probeQueued = false
    local names = {}
    for key in pairs(waiting) do
        if #names < PROBE_LIMIT then
            names[#names + 1] = paths[key].name
            waiting[key] = nil
        end
    end
    if #names == 0 then
        return
    end
    nextToken = nextToken + 1
    local token = ns.session .. nextToken
    local probe = { names = names }
    probes[token] = probe
    for _, name in ipairs(names) do
        Path(name).checkedAt = GetTime()
    end
    comm.Send("PROBE", "GUILD", nil, { token, table.concat(names, ",") })
    C_Timer.After(PROBE_WAIT, function()
        probes[token] = nil
        for _, name in ipairs(names) do
            local path = Path(name)
            if not probe[name:lower()] and path.guild ~= false then
                path.guild = false
                ns.Log("Guild messages aren't reaching " .. name .. "; whispering them instead")
                if net.OnWhisperOnly then net.OnWhisperOnly(name) end
                Changed()
            end
        end
    end)
    if next(waiting) then
        probeQueued = true
        C_Timer.After(PROBE_DELAY, SendProbes)
    end
end

-- Checks, once, that our guild messages reach someone we've just heard from.
function net.Check(name)
    if not name or ns.IsMe(name) or not ns.IsGuildmate(name) then
        return
    end
    local path = Path(name)
    if path.guild == true or (path.checkedAt and GetTime() - path.checkedAt < RECHECK) then
        return
    end
    path.checkedAt = GetTime()
    waiting[name:lower()] = true
    if not probeQueued then
        probeQueued = true
        C_Timer.After(PROBE_DELAY, SendProbes)
    end
end

-- They heard us on the guild channel.
function net.Confirm(name)
    local path = Path(name)
    if path.guild ~= true then
        if path.guild == false then
            ns.Log("Guild messages reach " .. name .. " again")
        end
        path.guild = true
        Changed()
    end
end

function net.Heard(name, channel)
    local path = Path(name)
    if channel == "GUILD" then
        path.heardGuild = GetTime()
    else
        path.heardWhisper = GetTime()
    end
end

-- Whispered players who've been waiting a while get probed again, so a channel that recovers is noticed.
function net.Recheck()
    for _, path in pairs(paths) do
        if path.guild == false and Around(path.name) then
            path.checkedAt = nil
            net.Check(path.name)
        end
    end
end

comm.On("PROBE", function(sender, channel, _, token, names)
    if channel ~= "GUILD" then
        return
    end
    for name in tostring(names or ""):gmatch("[^,]+") do
        if ns.IsMe(name) then
            comm.Send("SEEN", "WHISPER", sender, { token })
            return
        end
    end
end)

comm.On("SEEN", function(sender, _, _, token)
    local probe = probes[token]
    if probe then
        probe[sender:lower()] = true
    end
    net.Confirm(sender)
end)

function net.ToPlayer(name, kind, fields, done, options)
    return comm.Send(kind, "WHISPER", name, fields, done, options)
end

local function FillIn(kind, fields, options, skip)
    for _, path in pairs(paths) do
        if path.guild == false and ns.peers[path.name] and Around(path.name) and ns.IsGuildmate(path.name)
            and not (skip and skip[path.name:lower()]) then
            comm.Send(kind, "WHISPER", path.name, fields, nil, options)
        end
    end
end

-- Our guild channel reaches this player: they're in our guild and hear it.
function net.GuildReaches(name)
    return ns.IsGuildmate(name) and not net.WhisperOnly(name)
end

-- Everyone in the guild who has the addon.
function net.ToGuild(kind, fields, done, options)
    if not IsInGuild() then
        if done then done(0) end
        return true
    end
    local sent = comm.Send(kind, "GUILD", nil, fields, done, options)
    FillIn(kind, fields, options)
    return sent
end

-- Friends with the addon who are online, outside the guild's reach.
function net.ToFriends(kind, fields, options, skip)
    for _, name in ipairs(ns.friends.Online()) do
        if ns.peers[name] and not net.GuildReaches(name) and not (skip and skip[name:lower()]) then
            comm.Send(kind, "WHISPER", name, fields, nil, options)
        end
    end
end

-- Everyone at a table: our guild channel for whoever it reaches, and a whisper
-- to each player and to every watcher it doesn't, so a game never depends on
-- the guild channel alone and a table can mix guilds and friends.
function net.ToTable(t, kind, fields, done, options)
    local sent = net.ToGuild(kind, fields, done, options)
    local whispered = {}
    local function Whisper(name)
        if name and not ns.IsMe(name) and not ns.tables.IsBot(name) and not whispered[name:lower()] then
            whispered[name:lower()] = true
            comm.Send(kind, "WHISPER", name, fields, nil, options)
        end
    end
    for _, seated in ipairs(t.seats) do
        if seated then Whisper(seated) end
    end
    for _, watcher in pairs(t.watchers or {}) do
        if not net.GuildReaches(watcher) then Whisper(watcher) end
    end
    if not ns.IsMe(t.host) then Whisper(t.host) end
    return sent
end

-- To the people at a table and no one else: everyone seated, watching or
-- hosting, by whisper. For table chat, which the guild has no need to hear.
function net.ToSeated(t, kind, fields, done, options)
    local whispered = {}
    local function Whisper(name)
        if name and not ns.IsMe(name) and not ns.tables.IsBot(name) and not whispered[name:lower()] then
            whispered[name:lower()] = true
            comm.Send(kind, "WHISPER", name, fields, done, options)
        end
    end
    for _, seated in ipairs(t.seats) do
        if seated then Whisper(seated) end
    end
    for _, watcher in pairs(t.watchers or {}) do Whisper(watcher) end
    Whisper(t.host)
    return next(whispered) ~= nil
end

-- Whispering someone offline makes the game print "No player named ..."; for
-- a name the addon itself just whispered, that line stays out of chat and
-- counts as them going offline.
local GONE_WINDOW = 5
local gone = {}
net.gone = gone

function comm.Gone(name)
    gone[name:lower()] = GetTime()
    comm.heard[name:lower()] = nil
    ns.Notify("GONE", name)
end

-- Heard from since they last went offline, and not too long ago.
function net.Reachable(name, within)
    local key = name and name:lower()
    local heard = key and comm.heard[key]
    return heard ~= nil and (not gone[key] or heard > gone[key]) and (not within or GetTime() - heard < within)
end

local NOT_FOUND = ERR_CHAT_PLAYER_NOT_FOUND_S and ("^" .. ERR_CHAT_PLAYER_NOT_FOUND_S
    :gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1"):gsub("%%%%s", "(.+)") .. "$")

if NOT_FOUND and ChatFrame_AddMessageEventFilter then
    ChatFrame_AddMessageEventFilter("CHAT_MSG_SYSTEM", function(_, _, message)
        if type(message) ~= "string" or ns.IsSecret(message) then
            return false
        end
        local name = message:match(NOT_FOUND)
        local at = name and comm.whispered[name:lower()]
        if at and GetTime() - at < GONE_WINDOW then
            if not gone[name:lower()] or GetTime() - gone[name:lower()] > GONE_WINDOW then
                comm.Gone(name)
            end
            return true
        end
        return false
    end)
end

-- Copies of a message can arrive by both routes; each id is used once.
local seen, seenOrder = {}, {}

function net.FirstTime(sender, id)
    local key = sender:lower() .. "#" .. tostring(id)
    if seen[key] then
        return false
    end
    seen[key] = true
    seenOrder[#seenOrder + 1] = key
    if #seenOrder > SEEN_LIMIT then
        seen[table.remove(seenOrder, 1)] = nil
    end
    return true
end

local nextId = 0

-- Unique across reloads, so a fresh session's first message isn't mistaken for an old one.
function net.NewId()
    nextId = nextId + 1
    return ns.session .. "x" .. nextId
end

local function Tick()
    net.Recheck()
    C_Timer.After(RECHECK, Tick)
end
C_Timer.After(RECHECK, Tick)
