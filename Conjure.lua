local _, ns = ...
local T = ns.tables

-- /mgg debug conjure: made-up tables, players and chat for checking how the
-- lobby looks with company. Everything stays on your screen: nothing is sent,
-- seats and invites only say they're for looking, and a /reload clears it all.
local FIRST = { "Thalia", "Borin", "Kesh", "Lyra", "Bo", "Cy", "Vera", "Dain", "Jory", "Mira", "Tamsin", "Orrin",
    "Sable", "Wren", "Pell", "Ysolde" }
local LAST = { "Brightwater", "Ashforge", "Duskwind", "Moonvale", "Stonefist", "Lightfoot", "Quill", "Ironvow",
    "Fenwick", "Coldbrook", "Reed", "Hale" }
local GAMES = { holdem = "holdem", spades = "spades", hearts = "hearts", ["31"] = "thirtyone", thirtyone = "thirtyone",
    billiards = "billiards", pool = "billiards", chess = "chess", darts = "darts", shuffleboard = "shuffleboard",
    shuffle = "shuffleboard" }
local STATES = { open = true, full = true, playing = true, private = true }
local CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }
local LINES = { "anyone up for a game?", "gl all", "one more hand then bed", "who's got the darts board", "rematch?" }

local made, tableCount = 0, 0

local function Print(text)
    ns.Print(text)
end

-- A fresh name each time, as guildmate or friend; without a guild, everyone's a friend.
local function NewPlayer(kind)
    while true do
        made = made + 1
        local first = FIRST[(made - 1) % #FIRST + 1]
        local last = LAST[(math.floor((made - 1) / #FIRST) + made - 1) % #LAST + 1]
        local name = first .. " " .. last
        if not ns.peers[name] and not ns.IsMe(name) then
            kind = kind or (made % 3 == 0 and "friend" or "guild")
            if kind == "guild" and not ns.MyGuild() then kind = "friend" end
            ns.SetConjured(name, kind)
            ns.peers[name] = { version = ns.VERSION, guild = kind == "guild" and ns.MyGuild() or nil,
                class = CLASSES[(made - 1) % #CLASSES + 1] }
            return name
        end
        if made > 400 then return nil end
    end
end

-- Made-up guildmates, at least `count` of them, for lobby chat to come from.
function ns.ConjureGuildmates(count)
    local names = {}
    for name in pairs(ns.peers) do
        if ns.ConjuredAs(name) == "guild" then names[#names + 1] = name end
    end
    local added = false
    while #names < count and ns.MyGuild() do
        local name = NewPlayer("guild")
        if not name then break end
        names[#names + 1], added = name, true
    end
    if added then ns.Notify("PEERS") end
    table.sort(names)
    return names
end

-- With the pretend guild on, a made-up guildmate answers your lobby line a few
-- seconds later, through the same path a real line arrives by.
local REPLIES = { "ha, nice", "deal me in next hand", "gl!", "brb, grabbing a snack", "who's up for darts?", "gg" }
local replies = 0

function ns.PretendReply()
    local names = ns.ConjureGuildmates(1)
    if #names == 0 then return end
    replies = replies + 1
    local name, text = names[(replies - 1) % #names + 1], REPLIES[(replies - 1) % #REPLIES + 1]
    C_Timer.After(4, function()
        if ns.PretendGuild() then ns.chat.Hear(name, text) end
    end)
end

local function DefaultMode(game)
    return game.modes and game.modes[1] and game.modes[1][1] or nil
end

local function MakeTable(gameId, state, mode, hostKind)
    local game = ns.games[gameId]
    local host = NewPlayer(hostKind)
    if not game or not host then return end
    local count = game.seats or 2
    local seated = 1
    if state == "full" or state == "playing" then
        seated = count
    elseif count > 2 then
        seated = math.max(1, math.floor(count / 2))
    end
    local seats = {}
    for index = 1, count do
        seats[index] = index == 1 and host or (index <= seated and NewPlayer() or false)
    end
    tableCount = tableCount + 1
    local t = {
        id = "conjured" .. tableCount, host = host, game = gameId,
        open = state ~= "private", watch = true,
        state = state == "playing" and "playing" or (seated == count and "full" or "open"),
        watcherCount = state == "playing" and 2 or 0, seats = seats, watchers = {},
        gameNumber = 0, seenAt = GetTime(), version = game.version, gameName = game.name,
        mode = mode or DefaultMode(game), rules = "",
    }
    T.Conjure(t)
    return t
end

local function Players(count)
    for i = 1, count do NewPlayer() end
    ns.Notify("PEERS")
    ns.Notify("FRIENDS")
end

local function Room()
    MakeTable("holdem", "open")
    MakeTable("billiards", "open", "eight")
    MakeTable("darts", "open")
    MakeTable("shuffleboard", "open")
    MakeTable("spades", "playing")
    MakeTable("chess", "open")
    MakeTable("hearts", "private")
    MakeTable("thirtyone", "full")
    Players(3)
    NewPlayer("offline")
    if ns.MyGuild() then
        local names = {}
        for name in pairs(ns.peers) do
            if ns.ConjuredAs(name) == "guild" then names[#names + 1] = name end
        end
        table.sort(names)
        for i, line in ipairs(LINES) do
            if names[i] then ns.chat.Pretend("lobby", names[i], line) end
        end
    end
    ns.Notify("PEERS")
    ns.Notify("FRIENDS")
    Print("Conjured a room of tables and players, on your screen only. /mgg debug conjure clear takes them away.")
end

local function Invite(args)
    local gameId = GAMES[(args or ""):lower()] or "holdem"
    if T.Incoming() then
        Print("You already have an invite waiting.")
        return
    end
    local here, role = T.Where(ns.player)
    if here and role == "seat" and not here.practice then
        Print("Leave your table first; an invite only comes when you're free.")
        return
    end
    local t = MakeTable(gameId, "open", nil, "friend")
    if t then T.ConjureInvite(t.host, t.id) end
end

local function Clear()
    T.ClearConjured()
    ns.ClearConjured()
    ns.Notify("PEERS")
    ns.Notify("FRIENDS")
    Print("Conjured tables and players cleared.")
end

local function Conjure(args)
    local first, rest = (args or ""):match("^%s*(%S*)%s*(.-)%s*$")
    first = (first or ""):lower()
    if first == "" then
        Room()
    elseif first == "clear" then
        Clear()
    elseif first == "players" then
        local count = math.max(1, math.min(tonumber(rest) or 4, 40))
        Players(count)
        Print("Conjured " .. count .. (count == 1 and " player." or " players."))
    elseif first == "invite" then
        Invite(rest)
    elseif GAMES[first] then
        local gameId = GAMES[first]
        local words = {}
        for word in rest:lower():gmatch("%S+") do words[#words + 1] = word end
        local state, mode = "open", nil
        for _, word in ipairs(words) do
            if STATES[word] then state = word end
            if gameId == "billiards" and (word == "9" or word == "nine" or word == "9ball") then mode = "nine" end
        end
        local t = MakeTable(gameId, state, mode)
        if t then Print("Conjured " .. T.Name(t) .. ": " .. ns.GameLabel(gameId, t.mode) .. ", " .. state .. ".") end
    elseif first == "?" or first == "help" then
        Print("Made-up tables and players, on your screen only: /mgg debug conjure ...")
        Print("  (nothing)  a lobby full of tables and players")
        Print("  <game> [open | full | playing | private]  one table: holdem, spades, hearts, 31, billiards (add 9 for"
            .. " 9-ball), chess, darts, shuffleboard")
        Print("  players [n]  made-up guildmates and friends")
        Print("  invite  a made-up invite; clear  tidy them all away")
    else
        Print("Conjure what? /mgg debug conjure ? lists the options.")
    end
end

ns.debugCommands.conjure = Conjure
