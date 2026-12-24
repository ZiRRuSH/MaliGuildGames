local _, ns = ...
local comm, T = ns.comm, ns.tables

-- Character voices at any table: each player tells the others at their table
-- which race and sex they speak in, and a game asks a speaker to say a line.
local voices = {}
ns.voices = voices

local GAP, LINE = 3, 1.3
-- The Jesters each have a voice of their own: { race, sex }.
local JESTERS = { Jester = { 7, 0 }, Jinx = { 7, 1 }, Jangles = { 8, 0 }, Juggles = { 3, 0 }, Jollo = { 2, 0 } }

local heard = {}
local sentKey

function voices.Learn(t, seat, race, sex)
    local name = t and t.seats[seat]
    if not name then return end
    race = tonumber(race)
    heard[t.id] = heard[t.id] or {}
    heard[t.id][seat] = { name = name, race = race and race > 0 and race or nil, sex = tonumber(sex) == 1 and 1 or 0 }
end

local function Heard(t, seat)
    local name = t and t.seats[seat]
    local entry = name and heard[t.id] and heard[t.id][seat]
    return entry ~= nil and entry.name == name and entry or nil
end

-- Whose voice a seat speaks in: yours, a Jester's, or what another player sent.
-- jester: Jester plays this seat at a guild table, where it has no name.
function voices.Of(t, seat, jester)
    local name = t and t.seats[seat]
    if t and jester then name = T.BOT end
    if not name then return end
    if T.IsBot(name) then
        local voice = JESTERS[T.BotName(t, seat)] or JESTERS.Jester
        return voice[1], voice[2]
    end
    if ns.IsMe(name) then return ns.MyVoice() end
    local entry = Heard(t, seat)
    if entry and entry.race then return entry.race, entry.sex end
end

local function Fields()
    local race, sex = ns.MyVoice()
    return race and tostring(race) or "0", sex and tostring(sex) or "0"
end

-- Someone we haven't heard from yet (after a /reload, say) is asked to answer.
local function Introduce()
    local t = T.Where(ns.player)
    if not t or t.practice then
        sentKey = nil
        return
    end
    local others = {}
    for _, name in ipairs(t.seats) do
        if name and not ns.IsMe(name) and not T.IsBot(name) then others[#others + 1] = name end
    end
    local key = t.id .. ":" .. table.concat(others, ",")
    if key == sentKey then return end
    sentKey = key
    local race, sex = Fields()
    for _, name in ipairs(others) do
        ns.net.ToPlayer(name, "VOICE", { t.id, Heard(t, T.SeatOf(t, name)) and "0" or "1", race, sex })
    end
end

comm.On("VOICE", function(sender, _, _, id, ask, race, sex)
    local t = T.Where(ns.player)
    local seat = t and t.id == id and T.SeatOf(t, sender)
    if not seat then return end
    voices.Learn(t, seat, race, sex)
    voices.HelloWhenHeard(sender)
    if ask == "1" then
        local myRace, mySex = Fields()
        ns.net.ToPlayer(sender, "VOICE", { id, "0", myRace, mySex })
    end
end)

ns.Listen("TABLES", Introduce)
ns.Listen("MATCH", Introduce)

-- One line at a time per game: an ordinary line is skipped if another spoke
-- recently; an important one waits its turn instead. A game's board, its
-- greetings and its yawns share one speaker, so they never talk over each other.
local speakers = {}

function voices.Speaker(gameId)
    if speakers[gameId] then return speakers[gameId] end
    local speaker = {}
    speakers[gameId] = speaker

    function speaker:SayIn(race, sex, emote, important)
        if not ns.GameOption(gameId, "voices") then return end
        if not race or not ns.VoiceKit(emote, race, sex) then return end
        local now = GetTime()
        local wait = self.at and (self.at + (important and LINE or GAP) - now) or 0
        if wait > 0 and not important then return end
        self.at, self.last = now + math.max(0, wait), emote
        if wait > 0 then
            C_Timer.After(wait, function() ns.PlayVoice(emote, race, sex) end)
        else
            ns.PlayVoice(emote, race, sex)
        end
        return true
    end

    function speaker:Say(t, seat, emote, important, jester)
        local race, sex = voices.Of(t, seat, jester)
        return self:SayIn(race, sex, emote, important)
    end

    return speaker
end

-- Hello and bye: a seat filled or left while you're at the table. The first
-- look at a table (on sitting down, after a /reload or a reconnect) only learns
-- who is there, so only changes after it are greeted. A newcomer's voice comes
-- a moment after their seat does, so their hello waits for it.
local seen, waitingHello = nil, {}
local HELLO_WAIT = 10

local function Remember(t)
    local names, known = {}, {}
    for seat = 1, #t.seats do
        local name = t.seats[seat]
        if name then
            names[seat] = name
            local race, sex = voices.Of(t, seat)
            if race then known[seat] = { race, sex } end
        end
    end
    seen = { id = t.id, names = names, known = known }
end

local function Greetings()
    local t = T.Where(ns.player)
    if not t then
        seen = nil
        return
    end
    if not seen or seen.id ~= t.id then
        Remember(t)
        return
    end
    local speaker = voices.Speaker(t.game)
    for seat = 1, #t.seats do
        local before, now = seen.names[seat], t.seats[seat] or nil
        if before ~= now then
            local voice = seen.known[seat]
            if before and not ns.IsMe(before) and voice then speaker:SayIn(voice[1], voice[2], "bye", true) end
            if now and not ns.IsMe(now) then
                if voices.Of(t, seat) then
                    speaker:Say(t, seat, "hello", true)
                else
                    waitingHello[now] = { id = t.id, seat = seat, at = GetTime() }
                end
            end
        end
    end
    Remember(t)
end

-- You chose to sit: at a practice table Jester greets you; at someone else's
-- table you greet them.
ns.Listen("SEATED", function(t, chose)
    if not chose or not t then return end
    Remember(t)
    local speaker = voices.Speaker(t.game)
    if t.practice then
        for seat = 1, #t.seats do
            if T.IsBot(t.seats[seat]) then speaker:Say(t, seat, "hello", true) end
        end
    elseif not ns.IsMe(t.host) then
        speaker:Say(t, T.SeatOf(t, ns.player), "hello", true)
    end
end)

ns.Listen("TABLES", Greetings)

local function HelloWhenHeard(sender)
    local wait = waitingHello[sender]
    if not wait then return end
    waitingHello[sender] = nil
    local t = T.Where(ns.player)
    if t and t.id == wait.id and t.seats[wait.seat] == sender and GetTime() - wait.at < HELLO_WAIT then
        voices.Speaker(t.game):Say(t, wait.seat, "hello", true)
    end
    if seen and seen.id == wait.id then
        local race, sex = voices.Of(t, wait.seat)
        if race then seen.known[wait.seat] = { race, sex } end
    end
end
voices.HelloWhenHeard = HelloWhenHeard

-- A slow turn on a guild table: when the turn clock passes ten seconds left,
-- the next player along yawns. Once a turn, and once a minute at a table. The
-- clocks never run for Jester or at practice tables, so neither gets a yawn.
local YAWN_AT, YAWN_EVERY = 10, 60
local yawned, lastYawn = nil, {}

ns.cardnet.Every(function()
    local match = ns.match.Current()
    local game = match and match.game
    local state = match and match.state
    if not game or not game.TurnClock or not state or state.result or not state.turn then return end
    local start, limit = game.TurnClock()
    if not start or limit - (GetTime() - start) > YAWN_AT then return end
    local key = match.tableId .. ":" .. start
    if yawned == key then return end
    yawned = key
    local t = T.Get(match.tableId)
    if not t or (lastYawn[t.id] and GetTime() - lastYawn[t.id] < YAWN_EVERY) then return end
    for step = 1, #t.seats - 1 do
        local seat = (state.turn - 1 + step) % #t.seats + 1
        if t.seats[seat] then
            if voices.Speaker(t.game):Say(t, seat, "yawn", false) then lastYawn[t.id] = GetTime() end
            return
        end
    end
end)
