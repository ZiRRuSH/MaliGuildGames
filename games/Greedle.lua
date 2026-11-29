local _, ns = ...

-- Greedle: a goblin's game of greed. Roll six dice, set aside what scores,
-- then bank your points or push your luck. A roll with nothing to keep loses
-- the whole turn. First to the target ends it; everyone else gets one last turn.
local greedle = {
    name = "Greedle",
    icon = "game-greedle",
    seats = 6,
    minSeats = 2,
    turnHint = "Pick the dice to keep, then roll again or bank.",
}

local TARGET = 5000
local DICE = 6
local MODULUS = 2147483647
greedle.TARGET = TARGET

-- Scores a set of dice where every die must count, or nil if any doesn't.
local function Score(values)
    local counts = { 0, 0, 0, 0, 0, 0 }
    for _, v in ipairs(values) do counts[v] = counts[v] + 1 end
    local best
    if #values == 6 then
        local straight, pairs, quad = true, 0, false
        for face = 1, 6 do
            if counts[face] ~= 1 then straight = false end
            if counts[face] == 2 then pairs = pairs + 1 end
            if counts[face] == 4 then quad = true end
        end
        if straight or pairs == 3 or (quad and pairs == 1) then
            best = 1500
        end
    end
    local total = 0
    for face = 1, 6 do
        local c = counts[face]
        if c >= 3 then
            local value = face == 1 and 1000 or face * 100
            for _ = 4, c do value = value * 2 end
            total = total + value
        elseif c > 0 and face == 1 then
            total = total + 100 * c
        elseif c > 0 and face == 5 then
            total = total + 50 * c
        elseif c > 0 then
            total = nil
            break
        end
    end
    if total and total > 0 and (not best or total > best) then
        best = total
    end
    return best
end
greedle.Score = Score

-- Whether any set of these dice scores at all.
local function CanScore(values)
    local counts = { 0, 0, 0, 0, 0, 0 }
    for _, v in ipairs(values) do counts[v] = counts[v] + 1 end
    if counts[1] > 0 or counts[5] > 0 then
        return true
    end
    for face = 1, 6 do
        if counts[face] >= 3 then return true end
    end
    return Score(values) ~= nil
end
greedle.CanScore = CanScore

local function Roll(state, count)
    local dice = {}
    for i = 1, count do
        state.rng = (state.rng * 16807) % MODULUS
        dice[i] = state.rng % 6 + 1
    end
    return dice
end

local function IsActive(state, seat)
    for _, s in ipairs(state.active) do
        if s == seat then return true end
    end
    return false
end

local function NextSeat(state, seat)
    local n = #state.active
    for i, s in ipairs(state.active) do
        if s == seat then
            return state.active[i % n + 1]
        end
    end
    -- The seat left the game; the next active seat after it takes over.
    for _, s in ipairs(state.active) do
        if s > seat then return s end
    end
    return state.active[1]
end

local function Finish(state, reason)
    local best, winners = -1, {}
    for _, seat in ipairs(state.active) do
        local score = state.scores[seat]
        if score > best then
            best, winners = score, { seat }
        elseif score == best then
            winners[#winners + 1] = seat
        end
    end
    if #winners == 1 then
        state.result = { winner = winners[1], reason = reason }
    else
        state.result = { draw = true, reason = reason }
    end
end

-- Ends the current turn and passes the dice, closing the game after the final round.
local function EndTurn(state)
    local seat = state.turn
    state.dice, state.kept, state.turnScore, state.rolled = {}, {}, 0, false
    if state.finalFrom then
        state.finalLeft[seat] = nil
        if next(state.finalLeft) == nil then
            Finish(state, "score")
            return
        end
    end
    -- Everyone after the player who set off the final round is still to play,
    -- so plain rotation reaches them all before coming back round.
    state.turn = NextSeat(state, seat)
end

local function RollAndCheck(state)
    local count = DICE - #state.kept
    state.dice = Roll(state, count)
    state.rolled = true
    if not CanScore(state.dice) then
        state.last = { kind = "bust", seat = state.turn, points = state.turnScore, dice = state.dice }
        EndTurn(state)
    end
end

local function Parse(state, move)
    if move == "r" then
        return { roll = true }
    end
    local picks, action = tostring(move):match("^k(%d+)([rb])$")
    if not picks then
        return nil
    end
    local chosen, values = {}, {}
    for digit in picks:gmatch("%d") do
        local index = tonumber(digit)
        if index < 1 or index > #state.dice or chosen[index] then
            return nil
        end
        chosen[index] = true
        values[#values + 1] = state.dice[index]
    end
    return { keep = chosen, values = values, bank = action == "b" }
end

function greedle.New(seatCount, first, seed, active)
    local state = {
        seats = seatCount, scores = {}, active = {}, dice = {}, kept = {},
        turnScore = 0, rolled = false, finalLeft = {},
        rng = (tonumber(seed) or 1) % (MODULUS - 1) + 1,
    }
    for seat = 1, seatCount do
        if not active or active[seat] then
            state.active[#state.active + 1] = seat
            state.scores[seat] = 0
        end
    end
    state.turn = IsActive(state, first) and first or NextSeat(state, first or 1)
    return state
end

function greedle.Turn(state)
    if state.result then
        return nil
    end
    return state.turn
end

function greedle.Legal(state, seat, move)
    if greedle.Turn(state) ~= seat then
        return false
    end
    local parsed = Parse(state, move)
    if not parsed then
        return false
    end
    if parsed.roll then
        return not state.rolled
    end
    return state.rolled and #parsed.values > 0 and Score(parsed.values) ~= nil
end

function greedle.Apply(state, seat, move)
    local parsed = Parse(state, move)
    state.last = nil
    if parsed.roll then
        RollAndCheck(state)
        return
    end
    local points = Score(parsed.values)
    for _, v in ipairs(parsed.values) do
        state.kept[#state.kept + 1] = v
    end
    state.turnScore = state.turnScore + points
    if parsed.bank then
        state.scores[seat] = state.scores[seat] + state.turnScore
        state.last = { kind = "bank", seat = seat, points = state.turnScore, dice = {} }
        if state.scores[seat] >= TARGET and not state.finalFrom then
            state.finalFrom = seat
            for _, other in ipairs(state.active) do
                if other ~= seat then state.finalLeft[other] = true end
            end
        end
        EndTurn(state)
        return
    end
    -- Every die scored: hot dice, all six roll again.
    if #state.kept == DICE then
        state.kept = {}
    end
    RollAndCheck(state)
end

-- A player who leaves is out; the game goes on while two or more remain.
function greedle.Drop(state, seat)
    if state.result or not IsActive(state, seat) then
        return state.result
    end
    local wasTurn = state.turn == seat
    for i, s in ipairs(state.active) do
        if s == seat then table.remove(state.active, i) break end
    end
    state.finalLeft[seat] = nil
    if #state.active <= 1 then
        if state.active[1] then
            state.result = { winner = state.active[1], reason = "alone" }
        else
            state.result = { abandoned = true }
        end
        return state.result
    end
    if state.finalFrom and next(state.finalLeft) == nil and state.finalFrom ~= seat then
        Finish(state, "score")
        return state.result
    end
    if wasTurn then
        state.turn = seat
        state.dice, state.kept, state.turnScore, state.rolled = {}, {}, 0, false
        state.turn = NextSeat(state, seat)
    end
    return state.result
end

function greedle.Result(state)
    return state.result
end

local REASONS = {
    score = "Highest score after the final round.",
    alone = "Everyone else left.",
}

function greedle.ResultReason(result)
    return result and REASONS[result.reason]
end

function greedle.Note(state)
    if state.result then
        return nil
    end
    if state.last and state.last.kind == "bust" then
        return "Greedy! The last roll scored nothing."
    end
    if state.finalFrom then
        return "Final round!"
    end
end

function greedle.SeatName(state, seat)
    return string.format("%d points", state.scores[seat] or 0)
end

-- The whole game in one line, for syncing and /reload:
-- seats;turn;rng;scores;dice;kept;turnScore;rolled;final;finalLeft;last;result
local function Digits(list)
    return #list > 0 and table.concat(list) or "-"
end

local function FromDigits(text)
    local list = {}
    if text ~= "-" then
        for d in text:gmatch("%d") do list[#list + 1] = tonumber(d) end
    end
    return list
end

function greedle.Save(state)
    local scores = {}
    for seat = 1, state.seats do
        scores[seat] = IsActive(state, seat) and tostring(state.scores[seat]) or "x"
    end
    local left = {}
    for seat = 1, state.seats do
        if state.finalLeft[seat] then left[#left + 1] = seat end
    end
    local last = "-"
    if state.last then
        last = (state.last.kind == "bust" and "x" or "b") .. "," .. state.last.seat .. "," .. state.last.points
            .. "," .. Digits(state.last.dice)
    end
    local result = "-"
    if state.result then
        result = state.result.winner and ("w" .. state.result.winner .. "," .. state.result.reason)
            or (state.result.draw and ("d," .. state.result.reason)) or "a"
    end
    return table.concat({
        state.seats, state.turn, state.rng, table.concat(scores, ","), Digits(state.dice), Digits(state.kept),
        state.turnScore, state.rolled and 1 or 0, state.finalFrom or 0, Digits(left), last, result,
    }, ";")
end

function greedle.Load(text)
    if type(text) ~= "string" then
        return nil
    end
    local f = {}
    for field in (text .. ";"):gmatch("([^;]*);") do f[#f + 1] = field end
    local seats = tonumber(f[1])
    if #f ~= 12 or not seats or seats < 1 or seats > 8 then
        return nil
    end
    local state = {
        seats = seats, turn = tonumber(f[2]), rng = tonumber(f[3]), scores = {}, active = {},
        dice = FromDigits(f[5]), kept = FromDigits(f[6]), turnScore = tonumber(f[7]) or 0,
        rolled = f[8] == "1", finalLeft = {},
    }
    local seat = 0
    for score in (f[4] .. ","):gmatch("([^,]*),") do
        seat = seat + 1
        if score ~= "x" then
            state.active[#state.active + 1] = seat
            state.scores[seat] = tonumber(score) or 0
        end
    end
    local final = tonumber(f[9])
    state.finalFrom = final and final > 0 and final or nil
    for _, s in ipairs(FromDigits(f[10])) do state.finalLeft[s] = true end
    local kind, lastSeat, points, dice = f[11]:match("^([xb]),(%d+),(%d+),([%d%-]+)$")
    if kind then
        state.last = { kind = kind == "x" and "bust" or "bank", seat = tonumber(lastSeat), points = tonumber(points),
            dice = FromDigits(dice) }
    end
    local winner, reason = f[12]:match("^w(%d+),(%a+)$")
    if winner then
        state.result = { winner = tonumber(winner), reason = reason }
    elseif f[12]:match("^d,") then
        state.result = { draw = true, reason = f[12]:sub(3) }
    elseif f[12] == "a" then
        state.result = { abandoned = true }
    end
    if not state.turn or not state.rng or #state.active == 0 then
        return nil
    end
    return state
end

greedle.rules = {
    { "The goal", "A goblin's game of greed. Score " .. TARGET .. " points first, then survive the final round: everyone else gets one last turn to beat you." },
    { "Your turn", "Roll all six dice. Set aside at least one scoring die, then either bank your points or roll the rest to push for more." },
    { "Too greedy", "If a roll has nothing that scores, you lose every point from that turn and the dice pass on." },
    { "Hot dice", "Set aside all six dice and you roll all six again, keeping your turn's points." },
    { "Scoring", "Single 1: 100\nSingle 5: 50\nThree of a kind: the face x 100 (three 1s: 1,000)\nEach extra matching die doubles it\nStraight 1 to 6: 1,500\nThree pairs: 1,500" },
}

ns.RegisterGame("greedle", greedle)
