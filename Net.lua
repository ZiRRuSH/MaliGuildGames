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
    if not name or ns.IsMe(name) or not IsInGuild() then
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
        if path.guild == false and ns.peers[path.name] and Around(path.name)
            and not (skip and skip[path.name:lower()]) then
            comm.Send(kind, "WHISPER", path.name, fields, nil, options)
        end
    end
end

-- Everyone in the guild who has the addon.
function net.ToGuild(kind, fields, done, options)
    local sent = comm.Send(kind, "GUILD", nil, fields, done, options)
    FillIn(kind, fields, options)
    return sent
end

-- Everyone at a table: the guild channel for watchers, and a whisper to each player
-- so a game never depends on the guild channel alone.
function net.ToTable(t, kind, fields, done, options)
    local sent = comm.Send(kind, "GUILD", nil, fields, done, options)
    local whispered = {}
    for _, seated in ipairs(t.seats) do
        if seated and not ns.IsMe(seated) and not ns.tables.IsBot(seated) then
            whispered[seated:lower()] = true
            comm.Send(kind, "WHISPER", seated, fields, nil, options)
        end
    end
    FillIn(kind, fields, options, whispered)
    return sent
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
