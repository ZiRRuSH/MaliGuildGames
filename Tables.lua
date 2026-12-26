local _, ns = ...
local comm = ns.comm

-- Each table is owned by its host, who alone decides who sits where.
-- Everyone else keeps the snapshots hosts announce.
local tables = {}
local T = {}
ns.tables = T

local ANNOUNCE_GAP = 2
local REPLY_WAIT = 6
local INVITE_TIME = 60
local RELOAD_GRACE = 20
local RESTORE_WITHIN = 600
local HEARTBEAT = 30
local EXPIRE_AFTER = 95
local HEARD_GRACE = 30
T.BOT = "Jester (computer)"

local mine
local nextTable = 0
local pending, incoming, watching, joining
local invited, invitedNames = {}, {}
local suggestions = {}
local left = {}
local announceQueued, announceAt = false, 0

local DENIED = {
    taken = "That seat was just taken.",
    private = "That table is private. Ask the host for an invite.",
    playing = "That game has already started.",
    nowatch = "That table doesn't allow watchers.",
    closed = "That table is gone.",
    version = "That table needs the same version of the game as the host. One of you needs to update " .. ns.TITLE .. ".",
}

local function Same(a, b)
    return a ~= nil and b ~= nil and a ~= false and b ~= false and a:lower() == b:lower()
end

local function Changed()
    ns.Notify("TABLES")
end

function T.All()
    return tables
end

function T.Get(id)
    return tables[id]
end

function T.Mine()
    return mine and tables[mine]
end

function T.Incoming()
    if incoming and not incoming.deferred then
        return incoming
    end
end

function T.Pending()
    return pending
end

function T.SeatOf(t, name)
    for index, seated in ipairs(t.seats) do
        if Same(seated, name) then
            return index
        end
    end
end

local function EmptySeat(t)
    for index, seated in ipairs(t.seats) do
        if not seated then
            return index
        end
    end
end

-- Both sides must run the same version of a game, or moves wouldn't mean the same thing.
function T.Supported(t)
    local info = ns.games[t.game]
    if not info then
        return false, "missing"
    elseif (t.version or info.version) ~= info.version then
        return false, (t.version or 0) > info.version and "older" or "newer"
    elseif not ns.KnowsMode(t.game, t.mode) then
        return false, "missing"
    end
    return true
end

local function Unsupported(t)
    local ok, reason = T.Supported(t)
    if ok then
        return false
    end
    if reason == "newer" then
        ns.Print(T.Name(t) .. " uses an older version of that game. " .. ns.FirstName(t.host) .. " needs to update " .. ns.TITLE .. ".")
    else
        ns.Print("You need a newer version of " .. ns.TITLE .. " to join " .. T.Name(t) .. ".")
    end
    return true
end

function T.IsFull(t)
    return EmptySeat(t) == nil
end

function T.Seated(t)
    local count = 0
    for _, seated in ipairs(t.seats) do
        if seated then count = count + 1 end
    end
    return count
end

-- Most games need every seat filled; some can start with a few and leave the rest empty.
function T.Ready(t)
    local info = ns.games[t.game]
    return T.Seated(t) >= (info and info.minSeats or #t.seats)
end

-- Returns the table someone is at, and whether they sit or watch.
function T.Where(name)
    for _, t in pairs(tables) do
        if T.SeatOf(t, name) then
            return t, "seat"
        end
    end
    if ns.IsMe(name) and watching and tables[watching] then
        return tables[watching], "watch"
    end
end

function T.IsBot(name)
    return name == T.BOT
end

-- A game with several Jesters at the table can give each one a name.
function T.BotName(t, seat)
    local game = t and ns.games[t.game]
    return game and game.botNames and game.botNames[seat - 1] or "Jester"
end

function T.Name(t)
    if t.practice then
        return ns.FirstName(t.host) .. "'s practice table"
    end
    local first = ns.FirstName(t.host)
    for _, other in pairs(tables) do
        if other ~= t and not Same(other.host, t.host) and Same(ns.FirstName(other.host), first) then
            return t.host .. "'s table"
        end
    end
    return first .. "'s table"
end

function T.StatusOf(name)
    local t, role = T.Where(name)
    if t and role == "seat" then
        return t.state == "playing" and "playing" or "seated", t
    elseif t then
        return "watching", t
    end
    local peer = ns.peers[name]
    if peer and peer.away then
        return "away"
    end
    return "lobby"
end

local function Fields(t)
    local seats = {}
    for index, seated in ipairs(t.seats) do
        seats[index] = seated or ""
    end
    local flags = (t.open and "o" or "p") .. (t.watch and "w" or "") .. (t.hostInvites and "h" or "")
    return { t.id, t.game, flags, t.state, t.watcherCount, table.concat(seats, ","), t.gameNumber or 0,
        ns.games[t.game].version, t.mode or "", t.rules or "" }
end

local function Watchers(t)
    local names = {}
    for _, watcher in pairs(t.watchers) do names[#names + 1] = watcher end
    table.sort(names)
    return table.concat(names, ",")
end

local function SendSnapshot(name)
    local t = T.Mine()
    if t and not t.practice then
        ns.net.ToPlayer(name, "TABLE", Fields(t))
        ns.net.ToPlayer(name, "TWATCH", { t.id, Watchers(t) })
    end
end

-- A table's news reaches the guild, your friends when it's open, and everyone
-- at it or invited to it whom the guild channel doesn't reach.
local function ToAudience(t, kind, fields)
    ns.net.ToGuild(kind, fields)
    local reached = {}
    if t.open then
        ns.net.ToFriends(kind, fields, nil, reached)
        for _, name in ipairs(ns.friends.Online()) do reached[name:lower()] = true end
    end
    local function Whisper(name)
        if name and not ns.IsMe(name) and not T.IsBot(name) and not reached[name:lower()]
            and not ns.net.GuildReaches(name) then
            reached[name:lower()] = true
            ns.net.ToPlayer(name, kind, fields)
        end
    end
    for _, seated in ipairs(t.seats) do Whisper(seated) end
    for _, watcher in pairs(t.watchers) do Whisper(watcher) end
    for key, until_ in pairs(invited) do
        if until_ > GetTime() then Whisper(invitedNames[key]) end
    end
end

local function Announce()
    if announceQueued then
        return
    end
    announceQueued = true
    C_Timer.After(math.max(0, announceAt - GetTime()), function()
        announceQueued = false
        announceAt = GetTime() + ANNOUNCE_GAP
        local t = T.Mine()
        if t and not t.practice then
            ToAudience(t, "TABLE", Fields(t))
        end
    end)
end

-- The host keeps its table in the character save, so a /reload mid-game
-- brings the same table and game back.
local function Persist()
    if not ns.charDB then
        return
    end
    local t = T.Mine()
    if not t then
        ns.charDB.hosted = nil
        return
    end
    local seats = {}
    for index, seated in ipairs(t.seats) do
        seats[index] = seated or ""
    end
    ns.charDB.hosted = {
        id = t.id, host = t.host, game = t.game, open = t.open, watch = t.watch, state = t.state,
        seats = seats, gameNumber = t.gameNumber, savedAt = time(), practice = t.practice, level = t.level,
        mode = t.mode, rules = t.rules, hostInvites = t.hostInvites,
        match = ns.match and ns.match.Saved(),
    }
end

local function Refresh(t)
    if t.state ~= "playing" then
        t.state = T.IsFull(t) and "full" or "open"
    end
    local count = 0
    for _ in pairs(t.watchers) do
        count = count + 1
    end
    t.watcherCount = count
    local list = Watchers(t)
    if not t.practice and list ~= (t.sharedWatchers or "") then
        t.sharedWatchers = list
        ns.net.ToTable(t, "TWATCH", { t.id, list })
    end
    Announce()
    Persist()
    Changed()
end

local function AtTable()
    local t = T.Where(ns.player)
    return t ~= nil
end

-- Free to go elsewhere: watching, solo practice, or alone at your own table before
-- a game. Sitting, watching or accepting an invite somewhere else leaves it.
function T.Free()
    local here, role = T.Where(ns.player)
    if not here or role == "watch" or here.practice then
        return true
    end
    return T.Mine() == here and T.Seated(here) == 1 and here.state ~= "playing"
end

function T.Create(game, open, allowWatchers, mode, rules, hostInvites)
    local info = ns.games[game]
    if not info or not ns.CanMessage() then
        return false
    end
    if AtTable() then
        ns.Print("Leave your current table first.")
        return false
    end
    nextTable = nextTable + 1
    local id = ns.session .. "t" .. nextTable
    local seats = { ns.player }
    for index = 2, info.seats do
        seats[index] = false
    end
    tables[id] = {
        id = id, host = ns.player, game = game, open = open and true or false,
        watch = allowWatchers and true or false, state = "open", seats = seats,
        watchers = {}, watcherCount = 0, mode = ns.GameMode(game, mode),
        rules = ns.EncodeTableRules(game, rules), hostInvites = hostInvites and true or false,
    }
    mine = id
    wipe(suggestions)
    Refresh(tables[id])
    ns.Notify("SEATED", tables[id], true)
    return true
end

-- A practice table never leaves your client: Jester takes the other seat,
-- or as many as the game allows.
function T.CreatePractice(game, level, mode, rules, bots)
    local info = ns.games[game]
    if not info or not info.Bot or (info.seats ~= 2 and (info.minSeats or 99) > 2) or not ns.player then
        return false
    end
    bots = info.fillSeats and info.botSeats or math.max(1, math.min(tonumber(bots) or 1, info.botSeats or 1))
    if AtTable() then
        ns.Print("Leave your current table first.")
        return false
    end
    nextTable = nextTable + 1
    local id = ns.session .. "t" .. nextTable
    tables[id] = {
        id = id, host = ns.player, game = game, open = false, watch = false, state = "full",
        seats = { ns.player }, watchers = {}, watcherCount = 0, practice = true, level = level,
        mode = ns.GameMode(game, mode), rules = ns.EncodeTableRules(game, rules),
    }
    for i = 1, bots do
        tables[id].seats[i + 1] = T.BOT
    end
    mine = id
    Refresh(tables[id])
    ns.Notify("SEATED", tables[id], true)
    T.Start()
    return true
end

local function Close()
    local t = T.Mine()
    if not t then
        return
    end
    if not t.practice then
        ToAudience(t, "CLOSE", { t.id })
    end
    tables[t.id] = nil
    mine = nil
    wipe(invited)
    wipe(invitedNames)
    wipe(suggestions)
    Persist()
    Changed()
end

local function Expect(id, kind)
    pending = { id = id, kind = kind }
    local current = pending
    C_Timer.After(REPLY_WAIT, function()
        if pending == current then
            pending = nil
            local t = tables[id]
            ns.Print("No answer from " .. (t and T.Name(t) or "that table") .. ".")
            Changed()
        end
    end)
    Changed()
end

local LOOKING = "That's a conjured table, for looking only."

function T.Sit(id, seat, viaInvite)
    local t = tables[id]
    if (t and t.conjured) or (viaInvite and viaInvite.conjured) then
        ns.Print(LOOKING)
        return false
    end
    if not ns.CanMessage() or pending then
        return false
    end
    local here, role = T.Where(ns.player)
    if here and here ~= t and T.Free() then
        T.Leave()
        here, role = T.Where(ns.player)
    end
    if here and (here ~= t or role == "seat") then
        ns.Print("Leave your current table first.")
        return false
    end
    if t and Unsupported(t) then
        return false
    end
    if t and not t.open and not viaInvite then
        ns.Print(DENIED.private)
        return false
    end
    local host = t and t.host or (viaInvite and (viaInvite.host or viaInvite.from))
    if not host then
        return false
    end
    if role == "watch" then
        watching = nil
    end
    local game = ns.games[(t and t.game) or (viaInvite and viaInvite.game)]
    left[id] = nil
    -- A host outside the guild answers a hello with the name we reach them by,
    -- which is how a player without a guild learns their own full name.
    if not ns.net.GuildReaches(host) then
        ns.HelloTo(host)
    end
    ns.net.ToPlayer(host, "SIT", { id, seat or 0, game and game.version or 0 })
    Expect(id, "sit")
    return true
end

function T.Watch(id)
    local t = tables[id]
    if t and t.conjured then
        ns.Print(LOOKING)
        return false
    end
    if not t or not ns.CanMessage() or pending then
        return false
    end
    if not t.watch then
        ns.Print(DENIED.nowatch)
        return false
    end
    if Unsupported(t) then
        return false
    end
    if AtTable() and T.Where(ns.player) ~= t and T.Free() then
        T.Leave()
    end
    if AtTable() then
        ns.Print("Leave your current table first.")
        return false
    end
    ns.net.ToPlayer(t.host, "WATCH", { id, ns.games[t.game].version })
    Expect(id, "watch")
    return true
end

function T.Leave()
    if T.Mine() then
        Close()
        return
    end
    local t, role = T.Where(ns.player)
    if not t then
        return
    end
    if role == "seat" and t.state == "playing" then
        ns.match.Resign()
    end
    if role == "seat" then
        ns.net.ToPlayer(t.host, "STAND", { t.id })
        t.seats[T.SeatOf(t, ns.player)] = false
        left[t.id] = true
    else
        ns.net.ToPlayer(t.host, "UNWATCH", { t.id })
        watching = nil
    end
    Changed()
end

local function Allow(t, name)
    invited[name:lower()] = GetTime() + INVITE_TIME + 10
    invitedNames[name:lower()] = name
    SendSnapshot(name)
end

-- Whether you can bring someone to your table: "invite", "suggest" (a guest
-- at a table where only the host invites), or nil.
function T.CanInvite()
    local t, role = T.Where(ns.player)
    if not t or role ~= "seat" or t.practice or t.state == "playing" or T.IsFull(t) then
        return nil
    end
    return (t.hostInvites and T.Mine() ~= t) and "suggest" or "invite"
end

-- Anyone seated may invite, unless the host keeps that to themselves: then a
-- guest's invite is a suggestion for the host. The host lets the name in, and
-- the invite tells them whose table it is. A name typed by hand may be
-- offline; if so, the game's answer to the whisper says so.
function T.Invite(name)
    name = ns.CleanName(name)
    if ns.ConjuredAs(name) then
        ns.Print(name .. " is conjured, for looking only.")
        return false
    end
    local t, role = T.Where(ns.player)
    if not t or role ~= "seat" or t.practice or not name or ns.IsMe(name) or T.SeatOf(t, name) then
        return false
    elseif t.state == "playing" or T.IsFull(t) then
        ns.Print("Your table has no empty seat.")
        return false
    elseif t.hostInvites and T.Mine() ~= t then
        return T.Suggest(name)
    end
    ns.net.ToPlayer(name, "TINV", { t.id, t.game, ns.games[t.game].version, t.host })
    if T.Mine() == t then
        Allow(t, name)
        if suggestions[name:lower()] then
            suggestions[name:lower()] = nil
            Changed()
        end
    else
        ns.net.ToPlayer(t.host, "TALLOW", { t.id, name })
    end
    ns.Print("Invited " .. name .. ".")
    return true
end

function T.Suggest(name)
    local t, role = T.Where(ns.player)
    if not t or role ~= "seat" or T.Mine() == t or not name then
        return false
    end
    ns.net.ToPlayer(t.host, "TSUGG", { t.id, name })
    ns.chat.Notice("table", "You suggested inviting " .. name .. ". " .. ns.FirstName(t.host) .. " decides.")
    return true
end

-- What guests have suggested, oldest first, for the host to invite or dismiss.
function T.Suggestions()
    local list = {}
    local t = T.Mine()
    for _, entry in pairs(suggestions) do
        if t and not T.SeatOf(t, entry.name) then list[#list + 1] = entry end
    end
    table.sort(list, function(a, b) return a.at < b.at end)
    return list
end

function T.DismissSuggestion(name)
    if name and suggestions[name:lower()] then
        suggestions[name:lower()] = nil
        Changed()
    end
end

local function Suggested(t, from, name)
    name = ns.CleanName(name)
    if not name or T.SeatOf(t, name) or ns.IsMe(name) or suggestions[name:lower()] then
        return
    end
    suggestions[name:lower()] = { name = name, from = from, at = GetTime() }
    ns.chat.Notice("table", ns.FirstName(from) .. " suggests inviting " .. name .. ".")
    Changed()
end

-- Whether someone outside your guild and friends is at a table with you (or
-- you're on your way to theirs), so their table messages get through.
function T.Knows(name)
    if pending and tables[pending.id] and Same(tables[pending.id].host, name) then
        return true
    end
    if incoming and (Same(incoming.from, name) or Same(incoming.host, name)) then
        return true
    end
    if joining and Same(joining.host, name) and joining.until_ > GetTime() then
        return true
    end
    local t = T.Mine()
    if t and (T.SeatOf(t, name) or t.watchers[name:lower()] or (invited[name:lower()] or 0) > GetTime()) then
        return true
    end
    local here = T.Where(ns.player)
    return here ~= nil and (Same(here.host, name) or T.SeatOf(here, name) ~= nil or here.watchers[name:lower()] ~= nil)
end

function ns.StrangerInvites()
    return not ns.db or ns.db.strangerInvites ~= false
end

function ns.SetStrangerInvites(on)
    if ns.db then ns.db.strangerInvites = on and true or false end
    ns.Notify("OPTIONS")
end

local OPEN_KINDS = { HELLO = true, HERE = true, STATUS = true, PING = true, PONG = true, TDEC = true, TBUSY = true,
    PROBE = true, SEEN = true }
-- Asking to join a table you host: the host's own checks decide these.
local REQUESTS = { SIT = true, WATCH = true, STAND = true, UNWATCH = true, TPEEK = true }

-- Your guild and your friends reach you freely. Anyone else gets through only
-- for a table you share, and with an invite if you allow those.
function comm.Allow(sender, kind, channel)
    if channel == "GUILD" or ns.IsGuildmate(sender) or ns.friends.Is(sender) or OPEN_KINDS[kind] then
        return true
    elseif kind == "TINV" then
        return ns.StrangerInvites()
    elseif REQUESTS[kind] then
        return mine ~= nil
    end
    return T.Knows(sender)
end

local function Announced()
    local t = T.Get(incoming.id)
    ns.Print(incoming.from .. " invites you to a game of " .. ns.GameLabel(incoming.game, t and t.mode) .. ".")
    ns.Notify("INVITE")
end

function T.AcceptInvite()
    if not incoming or incoming.deferred then
        return
    end
    local invite = incoming
    incoming = nil
    if invite.conjured then
        ns.Print(LOOKING)
        Changed()
        return
    end
    joining = { host = invite.host or invite.from, until_ = GetTime() + REPLY_WAIT * 2 }
    if T.Where(ns.player) then
        T.Leave()
    end
    if not T.Sit(invite.id, 0, invite) then
        Changed()
    end
end

function T.DeclineInvite()
    if not incoming then
        return
    end
    if not incoming.conjured then
        ns.net.ToPlayer(incoming.from, "TDEC", { incoming.id })
    end
    incoming = nil
    Changed()
end

-- Made-up tables for /mgg debug conjure: on your screen only, never sent,
-- never expired, and nobody can sit at them.
function T.Conjure(t)
    t.conjured = true
    tables[t.id] = t
    Changed()
end

function T.ConjureInvite(from, id)
    if incoming then
        return false
    end
    local t = tables[id]
    incoming = { id = id, from = from, host = from, game = t.game, expires = GetTime() + INVITE_TIME, conjured = true }
    local current = incoming
    C_Timer.After(INVITE_TIME, function()
        if incoming == current then
            incoming = nil
            Changed()
        end
    end)
    Announced()
    Changed()
    return true
end

function T.ClearConjured()
    for id, t in pairs(tables) do
        if t.conjured then tables[id] = nil end
    end
    if incoming and incoming.conjured then incoming = nil end
    Changed()
end

-- Seats take turns going first, one game to the next.
function T.Start()
    local t = T.Mine()
    if not t or t.state == "playing" or not T.Ready(t) then
        return false
    end
    t.gameNumber = (t.gameNumber or 0) + 1
    local first = (t.gameNumber - 1) % #t.seats + 1
    t.state = "playing"
    -- The others hear the game has started before anything it deals them.
    for _, seated in ipairs(t.seats) do
        if seated and not ns.IsMe(seated) and not T.IsBot(seated) then
            ns.net.ToPlayer(seated, "START", { t.id, t.gameNumber, first })
        end
    end
    ns.match.Begin(t, t.gameNumber, first)
    -- With seats left empty, guests could disagree on who's playing; the host's copy settles it.
    if not T.IsFull(t) then
        C_Timer.After(1, function()
            for _, seated in ipairs(t.seats) do
                if seated and not ns.IsMe(seated) and not T.IsBot(seated) and T.Mine() == t then
                    ns.match.SendState(seated)
                end
            end
        end)
    end
    Refresh(t)
    ns.Notify("START", t)
    return true
end

function T.GameOver()
    local t = T.Mine()
    if t and t.state == "playing" then
        t.state = "full"
        Refresh(t)
    else
        Persist()
    end
end

ns.Listen("MATCH", function()
    if T.Mine() then
        Persist()
    end
end)

-- Host side

local function Deny(name, id, reason)
    ns.net.ToPlayer(name, "DENY", { id, reason })
    if reason == "version" then
        local peer = ns.peers[name]
        ns.Print(name .. " couldn't join: they have a different version of " .. ns.TITLE
            .. (peer and peer.version and (" (" .. peer.version .. ")") or "") .. ". One of you needs to update.")
    end
end

local function Unseat(t, name)
    local index = T.SeatOf(t, name)
    if index then
        t.seats[index] = false
        -- In some games the others play on without them.
        if t.state == "playing" and ns.match.PlayerLeft(index) then
            t.state = "open"
        end
        return true
    end
end

comm.On("SIT", function(sender, _, _, id, seat, version)
    local t = T.Mine()
    if not t or t.id ~= id then
        Deny(sender, id, "closed")
        return
    elseif tonumber(version) ~= ns.games[t.game].version then
        Deny(sender, id, "version")
        return
    end
    if T.SeatOf(t, sender) then
        SendSnapshot(sender)
        return
    end
    local invite = invited[sender:lower()]
    if t.state == "playing" then
        Deny(sender, id, "playing")
        return
    elseif not t.open and not (invite and invite > GetTime()) then
        Deny(sender, id, "private")
        return
    end
    seat = tonumber(seat) or 0
    if seat < 1 or seat > #t.seats or t.seats[seat] then
        seat = (seat == 0) and EmptySeat(t) or nil
    end
    if not seat then
        Deny(sender, id, "taken")
        return
    end
    t.seats[seat] = sender
    t.watchers[sender:lower()] = nil
    invited[sender:lower()] = nil
    Refresh(t)
    SendSnapshot(sender)
end)

comm.On("STAND", function(sender, _, _, id)
    local t = T.Mine()
    if t and t.id == id and Unseat(t, sender) then
        Refresh(t)
    end
end)

comm.On("WATCH", function(sender, _, _, id, version)
    local t = T.Mine()
    if not t or t.id ~= id then
        Deny(sender, id, "closed")
        return
    elseif tonumber(version) ~= ns.games[t.game].version then
        Deny(sender, id, "version")
        return
    elseif not t.watch then
        Deny(sender, id, "nowatch")
        return
    end
    t.watchers[sender:lower()] = sender
    Refresh(t)
    ns.net.ToPlayer(sender, "WATCHOK", { id })
    SendSnapshot(sender)
end)

comm.On("UNWATCH", function(sender, _, _, id)
    local t = T.Mine()
    if t and t.id == id and t.watchers[sender:lower()] then
        t.watchers[sender:lower()] = nil
        Refresh(t)
    end
end)

comm.On("TDEC", function(sender, _, _, id, reason)
    if mine == id then
        invited[sender:lower()] = nil
        if reason == "version" then
            ns.Print(sender .. " needs the same version of " .. ns.TITLE .. " as you to play that game.")
        else
            ns.Print(sender .. " declined your invite.")
        end
    end
end)

local BUSY = {
    invite = " is answering another invite. Try again in a minute.",
    game = " is in a game right now.",
    table = " is sitting at another table right now.",
}

comm.On("TBUSY", function(sender, _, _, id, reason)
    if mine == id then
        invited[sender:lower()] = nil
        ns.Print(sender .. (BUSY[reason] or " is busy right now."))
    end
end)

-- A seated player invited someone to your table.
comm.On("TALLOW", function(sender, _, _, id, name)
    local t = T.Mine()
    name = ns.CleanName(name)
    if t and t.id == id and name and T.SeatOf(t, sender) and not T.SeatOf(t, name) then
        if t.hostInvites then
            Suggested(t, sender, name)
        else
            Allow(t, name)
        end
    end
end)

comm.On("TSUGG", function(sender, _, _, id, name)
    local t = T.Mine()
    if t and t.id == id and T.SeatOf(t, sender) then
        Suggested(t, sender, name)
    end
end)

-- Someone invited to your table asks what it is.
comm.On("TPEEK", function(sender, _, _, id)
    local t = T.Mine()
    if t and t.id == id and (t.open or (invited[sender:lower()] or 0) > GetTime()) then
        SendSnapshot(sender)
    end
end)

-- The host's list of watchers, so every player can whisper the ones their guild channel misses.
comm.On("TWATCH", function(sender, _, _, id, list)
    local t = tables[id]
    if not t or id == mine or not Same(t.host, sender) then
        return
    end
    wipe(t.watchers)
    for name in tostring(list or ""):gmatch("[^,]+") do
        t.watchers[name:lower()] = name
    end
end)

-- Everyone

local function Seats(text, count)
    local seats = {}
    for name in ((text or "") .. ","):gmatch("([^,]*),") do
        seats[#seats + 1] = name ~= "" and name or false
    end
    for index = #seats + 1, count do
        seats[index] = false
    end
    return seats
end

comm.On("TABLE", function(sender, _, _, id, game, flags, state, count, seats, gameNumber, version, mode, rules)
    if not id or not game or game == "" or id == mine then
        return
    end
    local info = ns.games[game]
    local seatCount = info and info.seats or select(2, (seats or ""):gsub(",", "")) + 1
    for otherId, other in pairs(tables) do
        if otherId ~= id and Same(other.host, sender) then
            tables[otherId] = nil
        end
    end
    local known = tables[id] ~= nil
    local wasSeated = known and T.SeatOf(tables[id], ns.player)
    local watchers = known and tables[id].watchers or {}
    flags = flags or ""
    tables[id] = {
        id = id, host = sender, game = game,
        open = flags:find("o", 1, true) ~= nil, watch = flags:find("w", 1, true) ~= nil,
        hostInvites = flags:find("h", 1, true) ~= nil,
        state = state, watcherCount = tonumber(count) or 0,
        seats = Seats(seats, seatCount), watchers = watchers,
        gameNumber = tonumber(gameNumber) or 0, seenAt = GetTime(),
        version = tonumber(version) or 1, gameName = info and info.name or game,
        mode = mode ~= "" and mode or nil, rules = rules or "",
    }
    local seated = T.SeatOf(tables[id], ns.player)
    -- If the host still seats us after we left, the stand-up was lost; send it again.
    if seated and left[id] and not (pending and pending.id == id) then
        ns.net.ToPlayer(sender, "STAND", { id })
        tables[id].seats[seated] = false
        Changed()
        return
    elseif not seated then
        left[id] = nil
    end
    if (pending and pending.id == id and pending.kind == "sit" and seated) or (seated and not wasSeated and not pending) then
        local chose = pending ~= nil
        pending = nil
        ns.Notify("SEATED", tables[id], chose)
    elseif wasSeated and not seated then
        ns.Print("You're no longer seated at " .. T.Name(tables[id]) .. ".")
    end
    Changed()
    if not known then
        ns.Notify("TABLEOPENED", tables[id])
    end
end)

comm.On("CLOSE", function(sender, _, _, id)
    local t = tables[id]
    if not t or not Same(t.host, sender) then
        return
    end
    local here = T.Where(ns.player)
    tables[id] = nil
    if watching == id then
        watching = nil
    end
    if here == t then
        ns.Print(T.Name(t) .. " closed.")
    end
    Changed()
end)

comm.On("WATCHOK", function(_, _, _, id)
    if pending and pending.id == id and pending.kind == "watch" then
        pending = nil
        watching = id
        ns.Notify("SEATED", tables[id])
        Changed()
    end
end)

comm.On("DENY", function(_, _, _, id, reason)
    if pending and pending.id == id then
        pending = nil
        ns.Print(DENIED[reason] or "You can't join that table.")
        Changed()
    end
end)

comm.On("START", function(sender, _, _, id, gameNumber, first)
    local t = tables[id]
    gameNumber, first = tonumber(gameNumber), tonumber(first)
    if not t or not Same(t.host, sender) or not gameNumber or not first then
        return
    end
    t.state = "playing"
    t.gameNumber = math.max(t.gameNumber or 0, gameNumber)
    local current = ns.match.Current()
    if not (current and current.tableId == id and current.gameNumber == gameNumber) then
        ns.match.Begin(t, gameNumber, first)
    end
    ns.Notify("START", t)
    Changed()
end)

comm.On("TINV", function(sender, _, _, id, game, version, host)
    if not id then
        return
    end
    host = ns.CleanName(host) or sender
    local info = ns.games[game]
    if not info or (tonumber(version) or 1) ~= info.version then
        ns.net.ToPlayer(sender, "TDEC", { id, "version" })
        return
    end
    -- A second invite from the same player takes the place of the first.
    local here = T.Where(ns.player)
    local other = incoming and not Same(incoming.from, sender)
    local seated = not T.Free()
    if other or seated then
        local reason = other and "invite" or (here.state == "playing" and "game" or "table")
        ns.net.ToPlayer(sender, "TBUSY", { id, reason })
        return
    end
    incoming = {
        id = id, from = sender, host = host, game = game,
        expires = GetTime() + INVITE_TIME,
        deferred = InCombatLockdown() and true or false,
    }
    local current = incoming
    C_Timer.After(INVITE_TIME, function()
        if incoming == current then
            incoming = nil
            ns.Print("The invite from " .. sender .. " expired.")
            Changed()
        end
    end)
    if not incoming.deferred then
        Announced()
    end
    if not tables[id] then
        ns.net.ToPlayer(host, "TPEEK", { id })
    end
    Changed()
end)

-- Cleanup when players reload or go offline

local CheckOffline

local function Forget(name, reason, reloaded)
    local changed = false
    for id, t in pairs(tables) do
        if Same(t.host, name) and id ~= mine and reloaded then
            -- A host that reloads brings its table back; give it a moment.
            if GetTime() - (t.seenAt or 0) > 2 then
                t.reloadingAt = GetTime()
                C_Timer.After(RELOAD_GRACE, function()
                    if tables[id] == t and t.reloadingAt then
                        Forget(name, "reloaded and didn't come back")
                    end
                end)
            end
        elseif Same(t.host, name) and id ~= mine then
            if T.Where(ns.player) == t then
                ns.Print(T.Name(t) .. " closed: " .. name .. " " .. reason .. ".")
            end
            tables[id] = nil
            if watching == id then
                watching = nil
            end
            changed = true
        end
    end
    if incoming and Same(incoming.from, name) then
        incoming = nil
        changed = true
    end
    local t = T.Mine()
    if t and reloaded and T.SeatOf(t, name) then
        if t.watchers[name:lower()] then
            t.watchers[name:lower()] = nil
            Refresh(t)
        end
    elseif t and (Unseat(t, name) or t.watchers[name:lower()]) then
        t.watchers[name:lower()] = nil
        Refresh(t)
    end
    if changed then
        Changed()
    end
end

-- A seated player who reloads keeps the seat and gets the game back.
ns.Listen("HELLO", function(sender)
    Forget(sender, "reloaded", true)
    SendSnapshot(sender)
    local t = T.Mine()
    local match = ns.match.Current()
    if t and T.SeatOf(t, sender) and match and match.tableId == t.id then
        ns.match.SendState(sender)
    end
end)

ns.Listen("LOGIN", function()
    local saved = ns.charDB and ns.charDB.hosted
    if not saved or not saved.host or time() - (saved.savedAt or 0) > RESTORE_WITHIN or not ns.games[saved.game] then
        if ns.charDB then ns.charDB.hosted = nil end
        return
    end
    local seats = {}
    for index, seated in ipairs(saved.seats) do
        seats[index] = seated ~= "" and seated or false
    end
    ns.LearnMyName(saved.host)
    local t = {
        id = saved.id, host = saved.host, game = saved.game, open = saved.open, watch = saved.watch,
        state = saved.state, seats = seats, watchers = {}, watcherCount = 0, gameNumber = saved.gameNumber,
        practice = saved.practice, level = saved.level, mode = saved.mode, rules = saved.rules,
        hostInvites = saved.hostInvites,
    }
    tables[t.id] = t
    mine = t.id
    if saved.match and t.state == "playing" then
        local result = saved.match.resigned and { winner = 3 - saved.match.resigned, resigned = saved.match.resigned }
            or saved.match.agreed and { draw = true, reason = "agreement" } or nil
        ns.match.Load(t, saved.match.gameNumber, saved.match.seq, saved.match.first, saved.match.save,
            result, saved.match.archived)
    elseif t.state == "playing" then
        t.state = "full"
    end
    announceAt = GetTime() + 6
    Refresh(t)
    ns.Notify("SEATED", t)
    C_Timer.After(7, function()
        for _, seated in ipairs(t.seats) do
            if seated and not ns.IsMe(seated) and not T.IsBot(seated) and T.Mine() == t then
                SendSnapshot(seated)
                if t.state == "playing" then ns.match.SendState(seated) end
            end
        end
    end)
end)

-- The roster can lag behind someone who's clearly still playing, so anyone
-- heard from in the last half minute gets a second look before being dropped.
local rechecking = {}

function CheckOffline(name)
    if ns.IsMe(name) or T.IsBot(name) or ns.IsOnline(name) then
        return
    end
    local heard = comm.heard[name:lower()]
    if heard and GetTime() - heard < HEARD_GRACE then
        if not rechecking[name:lower()] then
            rechecking[name:lower()] = true
            C_Timer.After(HEARD_GRACE - (GetTime() - heard) + 1, function()
                rechecking[name:lower()] = nil
                CheckOffline(name)
            end)
        end
        return
    end
    Forget(name, "went offline")
end

-- We learned our full name after sitting down as just the first part.
ns.Listen("MYNAME", function(before, name)
    for _, t in pairs(tables) do
        if Same(t.host, before) then t.host = name end
        for index, seated in ipairs(t.seats) do
            if Same(seated, before) then t.seats[index] = name end
        end
    end
    local t = T.Mine()
    if t then Refresh(t) else Changed() end
end)

ns.Listen("GONE", function(name)
    CheckOffline(name)
end)

ns.Listen("ROSTER", function()
    local names = {}
    for _, t in pairs(tables) do
        names[#names + 1] = t.host
        for _, seated in ipairs(t.seats) do
            if seated then names[#names + 1] = seated end
        end
        for _, watcher in pairs(t.watchers) do
            names[#names + 1] = watcher
        end
    end
    for _, name in ipairs(names) do
        CheckOffline(name)
    end
end)

-- Hosts re-announce now and then, so a lost update fixes itself, and tables
-- that go quiet (a crashed or disconnected host) drop out of everyone's lobby.
local function Heartbeat()
    if T.Mine() then
        Announce()
    end
    local now = GetTime()
    for id, t in pairs(tables) do
        if id ~= mine and not t.conjured and t.seenAt and now - t.seenAt > EXPIRE_AFTER then
            if T.Where(ns.player) == t then
                ns.Print(T.Name(t) .. " closed: lost contact with " .. t.host .. ".")
            end
            tables[id] = nil
            if watching == id then
                watching = nil
            end
            Changed()
        end
    end
    C_Timer.After(HEARTBEAT, Heartbeat)
end
C_Timer.After(HEARTBEAT, Heartbeat)

ns.debugCommands.tables = function()
    local count = 0
    for _, t in pairs(tables) do
        count = count + 1
        local seats = {}
        for index, seated in ipairs(t.seats) do
            seats[index] = seated or "-"
        end
        local age = t.id == mine and "you host it"
            or (t.seenAt and string.format("updated %d s ago", math.floor(GetTime() - t.seenAt)) or "never updated")
        ns.Print(string.format("%s [%s] %s v%s, %s, game %d, %d watching, %s. Seats: %s",
            T.Name(t), t.id, t.game, tostring(t.version or (ns.games[t.game] and ns.games[t.game].version)),
            t.state, t.gameNumber or 0, t.watcherCount or 0, age, table.concat(seats, ", ")))
    end
    if count == 0 then
        ns.Print("No tables known.")
    end
    local here, role = T.Where(ns.player)
    ns.Print("You: " .. (here and ((role == "seat" and "seated at " or "watching ") .. T.Name(here)) or "in the lobby")
        .. (pending and (", waiting on " .. pending.kind .. " at " .. pending.id) or "")
        .. (incoming and (", invite from " .. incoming.from) or "") .. ".")
end

local combat = CreateFrame("Frame")
combat:RegisterEvent("PLAYER_REGEN_ENABLED")
combat:SetScript("OnEvent", function()
    if incoming and incoming.deferred then
        incoming.deferred = false
        Announced()
        Changed()
    end
end)
