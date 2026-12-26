local _, ns = ...
local comm, T = ns.comm, ns.tables
local holdem = ns.games.holdem

-- Hold'em at a guild table: each player's two cards go from the dealer (the
-- host) straight to that player in a whisper, through CardNet, and a turn left
-- too long plays itself.
local TURN_LIMIT, WARN_AT, TICK_AT = 60, 15, 10
local BETTING = { pre = true, flop = true, turn = true, river = true }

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

local function Dealt(state, seat)
    for _, s in ipairs(state.dealt) do
        if s == seat then return true end
    end
    return false
end

ns.cardnet.Register(holdem, {
    Owed = function(state, seat) return Dealing(state) and Dealt(state, seat) end,
    Wants = function(state, seat) return state.inHand[seat] end,
    Deal = holdem.Deal,
    Held = function(state, seat) return holdem.Hole(state, seat) ~= nil end,
    Receive = holdem.Receive,
})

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

ns.cardnet.Every(function()
    local match = Playing()
    if not match then return end
    local state, mine = match.state, ns.match.MySeat()
    if not clock.start or not mine or state.turn ~= mine or not BETTING[state.phase] or state.deal > 0 then return end
    local left = TURN_LIMIT - (GetTime() - clock.start)
    if left <= WARN_AT and not clock.warned then
        clock.warned = true
        ns.GameSound("turn")
    end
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

function holdem.SeatVoice(t, seat)
    return ns.voices.Of(t, seat)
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
    coachFlags[id] = coachFlags[id] or {}
    coachFlags[id][seat] = { name = t.seats[seat], on = on == "1" }
    -- Players on 0.4 only send their voice along with the coach flag.
    ns.voices.Learn(t, seat, race, sex)
    if ask == "1" then
        local myRace, mySex = MyVoiceFields()
        ns.net.ToPlayer(sender, "COACH", { id, CoachOn(match, t), "0", myRace, mySex })
    end
    ns.Notify("MATCH", ns.match.Current())
end)

ns.Listen("MATCH", function()
    Clock()
    SendCoach()
end)
