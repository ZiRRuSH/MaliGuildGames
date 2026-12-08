local _, ns = ...
local comm, T = ns.comm, ns.tables
local holdem = ns.games.holdem

-- Hold'em at a guild table: each player's two cards go from the dealer (the
-- host) straight to that player in a whisper, and a turn left too long plays
-- itself. Watchers and the guild channel never see a card before it's shown.
local ASK_EVERY = 3
local TURN_LIMIT = 60
local TICK_AT = 10
local BETTING = { pre = true, flop = true, turn = true, river = true }

local sent = {}
local lastAsk = 0
local clock = {}

local function Playing()
    local match = ns.match.Current()
    local t = T.Where(ns.player)
    if not match or match.game ~= holdem or not t or t.id ~= match.tableId or t.practice then return nil end
    return match, t
end

local function Dealing(state)
    return state.hand > 0 and state.phase ~= "deal" and not state.result
end

local function SendHole(t, state, seat)
    local name = t.seats[seat]
    local cards, salt = holdem.Deal(state, seat)
    if not name or not cards or not salt or ns.IsMe(name) or T.IsBot(name) then return false end
    ns.net.ToPlayer(name, "HOLE", { t.id, state.key, state.hand, seat, cards, salt })
    return true
end

-- The dealer hands out each new hand's cards as soon as it's dealt.
local function Deal()
    local match, t = Playing()
    if not match or T.Mine() ~= t or not Dealing(match.state) then return end
    local state = match.state
    for _, seat in ipairs(state.dealt) do
        local key = state.key .. "-" .. state.hand .. "-" .. seat
        if not sent[key] and SendHole(t, state, seat) then sent[key] = true end
    end
end

-- A player whose cards haven't come asks the dealer again, now and then.
local function Ask()
    local match, t = Playing()
    if not match or T.Mine() == t then return end
    local state, mine = match.state, ns.match.MySeat()
    if not mine or not Dealing(state) or holdem.Hole(state, mine) then return end
    local dealt = false
    for _, seat in ipairs(state.dealt) do
        if seat == mine then dealt = true end
    end
    local now = GetTime()
    if dealt and state.inHand[mine] and now - lastAsk >= ASK_EVERY then
        lastAsk = now
        ns.net.ToPlayer(t.host, "HOLEREQ", { t.id, state.key, state.hand })
    end
end

comm.On("HOLE", function(sender, _, _, id, key, hand, seat, cards, salt)
    local t = T.Where(ns.player)
    if not t or t.id ~= id or not ns.IsMe(t.seats[tonumber(seat) or 0] or "") then return end
    if sender:lower() ~= t.host:lower() then
        ns.Log("HOLE from " .. sender .. " ignored: not the dealer")
        return
    end
    if holdem.Receive(key, tonumber(hand), tonumber(seat), cards, salt) then
        ns.Notify("MATCH", ns.match.Current())
        ns.match.Nudge()
    end
end)

comm.On("HOLEREQ", function(sender, _, _, id, key, hand)
    local match, t = Playing()
    if not match or T.Mine() ~= t or t.id ~= id then return end
    local state = match.state
    local seat = T.SeatOf(t, sender)
    if seat and state.key == key and state.hand == tonumber(hand) and Dealing(state) then
        SendHole(t, state, seat)
    end
end)

-- The turn clock: everyone at the table times the player to act from when they
-- saw the turn arrive. Your own addon checks or folds for you when it runs out.
function holdem.TurnClock()
    local match = Playing()
    if not match or not clock.start then return nil end
    return clock.start, TURN_LIMIT
end

local function Clock()
    local match = Playing()
    if not match then
        clock = {}
        return
    end
    local state = match.state
    local betting = BETTING[state.phase] and state.deal == 0 and not state.result and state.turn
    local key = betting and (match.gameNumber .. ":" .. match.seq .. ":" .. state.turn) or nil
    if key ~= clock.key then
        clock = { key = key, start = key and GetTime() or nil }
    end
end

local ticker = CreateFrame("Frame")
local elapsed = 0
ticker:SetScript("OnUpdate", function(_, delta)
    elapsed = elapsed + (delta or 0)
    if elapsed < 0.2 then return end
    elapsed = 0
    local match = Playing()
    if not match then return end
    Ask()
    local state, mine = match.state, ns.match.MySeat()
    if not clock.start or not mine or state.turn ~= mine or not BETTING[state.phase] or state.deal > 0 then return end
    local left = TURN_LIMIT - (GetTime() - clock.start)
    if left <= TICK_AT and not clock.ticked then
        clock.ticked = true
        ns.GameSound("turn")
    end
    if left <= 0 and not clock.played then
        clock.played = true
        ns.match.Play(state.bet[mine] == state.cur and "k" or "f")
    end
end)

-- Whether each player has the odds coach on, for the bulb on their nameplate.
-- Each player tells the others at the table whenever that or the table changes.
local coachFlags, coachSent = {}, nil

local function Heard(t, seat)
    local name = t and t.seats[seat]
    local entry = name and coachFlags[t.id] and coachFlags[t.id][seat]
    return entry ~= nil and entry.name == name and entry or nil
end

function holdem.CoachFlag(t, seat)
    local entry = Heard(t, seat)
    return entry ~= nil and entry.on
end

-- The Jesters each have a voice of their own: { race, sex }.
local JESTER_VOICES = { Jester = { 7, 0 }, Jinx = { 7, 1 }, Jangles = { 8, 0 }, Juggles = { 3, 0 }, Jollo = { 2, 0 } }

-- Whose voice a seat speaks in: yours, a Jester's, or what another player sent.
function holdem.SeatVoice(t, seat)
    local name = t and t.seats[seat]
    if not name then return end
    if T.IsBot(name) then
        local voice = JESTER_VOICES[T.BotName(t, seat)] or JESTER_VOICES.Jester
        return voice[1], voice[2]
    end
    if ns.IsMe(name) then return ns.MyVoice() end
    local entry = Heard(t, seat)
    if entry and entry.race then return entry.race, entry.sex end
end

local function Others(t)
    local list = {}
    for _, name in ipairs(t.seats) do
        if name and not ns.IsMe(name) and not T.IsBot(name) then list[#list + 1] = name end
    end
    return list
end

local function CoachOn(match, t)
    return ns.GameOption("holdem", "coach") and holdem.coach.Allowed(t, match.state) and "1" or "0"
end

local function MyVoiceFields()
    local race, sex = ns.MyVoice()
    return race and tostring(race) or "0", sex and tostring(sex) or "0"
end

-- Someone we haven't heard from yet (after a /reload, say) is asked to answer.
local function SendCoach()
    local match, t = Playing()
    if not match then return end
    local on = CoachOn(match, t)
    local others = Others(t)
    local key = t.id .. ":" .. on .. ":" .. table.concat(others, ",")
    if key == coachSent then return end
    coachSent = key
    local heard = coachFlags[t.id] or {}
    for _, name in ipairs(others) do
        local entry = heard[T.SeatOf(t, name)]
        local ask = (entry == nil or entry.name ~= name) and "1" or "0"
        local race, sex = MyVoiceFields()
        ns.net.ToPlayer(name, "COACH", { t.id, on, ask, race, sex })
    end
end

comm.On("COACH", function(sender, _, _, id, on, ask, race, sex)
    local match, t = Playing()
    local seat = t and t.id == id and T.SeatOf(t, sender)
    if not seat then return end
    race, sex = tonumber(race), tonumber(sex)
    coachFlags[id] = coachFlags[id] or {}
    coachFlags[id][seat] = { name = t.seats[seat], on = on == "1",
        race = race and race > 0 and race or nil, sex = (sex == 1) and 1 or 0 }
    if ask == "1" then
        local myRace, mySex = MyVoiceFields()
        ns.net.ToPlayer(sender, "COACH", { id, CoachOn(match, t), "0", myRace, mySex })
    end
    ns.Notify("MATCH", ns.match.Current())
end)

ns.Listen("MATCH", function()
    Clock()
    Deal()
    Ask()
    SendCoach()
end)
