local _, ns = ...

-- Darts: 301, 501, Cricket and Cutthroat Cricket for 2 to 4 players.
-- A throw is two slider stops; every client turns them into the same landing
-- spot with the table's seeded wobble, so only the stops are sent.
local darts = {
    name = "Darts",
    icon = "game-darts",
    seats = 4,
    minSeats = 2,
    version = 2,
    modes = { { "301", "301" }, { "501", "501" }, { "cricket", "Cricket" }, { "cutthroat", "Cutthroat" } },
    modeLabel = "Game",
    defaultMode = "cricket",
    tableRules = {
        { key = "aim", label = "Aim speed", short = "Aim", default = "normal",
            choices = { { "easy", "Easy" }, { "normal", "Normal" }, { "hard", "Hard" } } },
        { key = "rounds", label = "Stop after 20 rounds", default = true, on = "20 rounds", off = "No round limit" },
    },
}

local MODULUS = 2147483647
local ROUNDS = 20
local DARTS = 3
-- Board sizes in thousandths of the double ring's outer edge (a 170 mm board).
local BULL, OUTER_BULL = 37, 94
local TRIPLE_IN, TRIPLE_OUT = 582, 629
local DOUBLE_IN, DOUBLE_OUT = 953, 1000
local REACH = 1200
local WOBBLE = 60
local ORDER = { 20, 1, 18, 4, 13, 6, 10, 15, 2, 17, 3, 19, 7, 16, 8, 11, 14, 9, 12, 5 }
local TARGETS = { 20, 19, 18, 17, 16, 15, 25 }
local atan2 = math.atan2 or math.atan

darts.ORDER, darts.TARGETS, darts.ROUNDS, darts.REACH = ORDER, TARGETS, ROUNDS, REACH

local function Cricket(state)
    return state.mode == "cricket" or state.mode == "cutthroat"
end
darts.IsCricket = Cricket

-- Where a landing spot scores: "T20", "D16", "S5", "SB" (25), "DB" (50) or "M".
local function HitAt(x, y)
    local r2 = x * x + y * y
    if r2 > DOUBLE_OUT * DOUBLE_OUT then
        return "M"
    elseif r2 <= BULL * BULL then
        return "DB"
    elseif r2 <= OUTER_BULL * OUTER_BULL then
        return "SB"
    end
    local degrees = math.deg(atan2(x, y))
    local number = ORDER[math.floor(((degrees + 9) % 360) / 18) + 1]
    if r2 >= DOUBLE_IN * DOUBLE_IN then
        return "D" .. number
    elseif r2 >= TRIPLE_IN * TRIPLE_IN and r2 <= TRIPLE_OUT * TRIPLE_OUT then
        return "T" .. number
    end
    return "S" .. number
end
darts.HitAt = HitAt

-- Number (25 for the bull), how many times it counts, and its points.
local function Parts(code)
    if code == "M" then
        return nil, 0, 0
    end
    local kind, rest = code:sub(1, 1), code:sub(2)
    local number = rest == "B" and 25 or tonumber(rest)
    local times = kind == "T" and 3 or kind == "D" and 2 or 1
    return number, times, number * times
end
darts.Parts = Parts

local function IsDouble(code)
    return code:sub(1, 1) == "D"
end

-- Where to aim for a throw, in board thousandths.
function darts.AimFor(code)
    if code == "DB" then
        return 0, 0
    end
    local number, times = Parts(code)
    if not number then
        return 0, -1150
    end
    if number == 25 then
        return 0, 66
    end
    local index
    for i, n in ipairs(ORDER) do
        if n == number then index = i end
    end
    local radius = times == 3 and 605 or times == 2 and 977 or 790
    local angle = math.rad((index - 1) * 18)
    return math.floor(math.sin(angle) * radius + 0.5), math.floor(math.cos(angle) * radius + 0.5)
end

-- Slider stops (0 to 1000, top to bottom for y) to board thousandths and back.
local function FromStops(sx, sy)
    return math.floor((sx - 500) * REACH / 500 + 0.5), math.floor((500 - sy) * REACH / 500 + 0.5)
end

function darts.ToStops(x, y)
    return math.floor(x * 500 / REACH + 500 + 0.5), math.floor(500 - y * 500 / REACH + 0.5)
end

local function Next(state)
    state.rng = (state.rng * 16807) % MODULUS
    return state.rng
end

-- The hand never lands exactly where you aimed: a small seeded wobble, the same on every client.
local function Wobble(state)
    local sum = Next(state) % 101 + Next(state) % 101 + Next(state) % 101 - 150
    return math.floor(sum * WOBBLE / 150)
end

local function Land(state, sx, sy)
    local x, y = FromStops(sx, sy)
    x = x + Wobble(state)
    y = y + Wobble(state)
    return x, y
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
    for _, s in ipairs(state.active) do
        if s > seat then return s end
    end
    return state.active[1]
end

local function Closed(state, seat, target)
    return (state.marks[seat][target] or 0) >= 3
end

local function MarkCount(state, seat)
    local total = 0
    for _, target in ipairs(TARGETS) do
        total = total + math.min(3, state.marks[seat][target] or 0)
    end
    return total
end

local function AllClosed(state, seat)
    for _, target in ipairs(TARGETS) do
        if not Closed(state, seat, target) then return false end
    end
    return true
end

local function Win(state, seat, reason)
    state.result = { winner = seat, reason = reason }
end

-- How well a seat stands: the best score, then the most marks.
local function Standing(state, seat)
    local score = state.scores[seat]
    if state.mode == "cricket" then
        return score * 100 + MarkCount(state, seat)
    elseif state.mode == "cutthroat" then
        return -score * 100 + MarkCount(state, seat)
    end
    return -score
end

-- Out of rounds: the best standing wins; otherwise it's a draw.
local function FinishOnRounds(state)
    local best, winners
    for _, seat in ipairs(state.active) do
        local key = Standing(state, seat)
        if not best or key > best then
            best, winners = key, { seat }
        elseif key == best then
            winners[#winners + 1] = seat
        end
    end
    if #winners == 1 then
        Win(state, winners[1], "rounds")
    else
        state.result = { draw = true, reason = "rounds" }
    end
end

local function StartTurn(state, seat)
    state.turn = seat
    state.darts = {}
    state.turnStart = state.scores[seat]
    state.openedAtStart = state.opened[seat] and true or false
    state.turnMarks = 0
end

local function EndTurn(state, bust)
    local seat = state.turn
    state.last = { seat = seat, darts = state.darts, bust = bust or nil }
    if bust then
        state.lastTurn[seat] = "x"
    elseif Cricket(state) then
        state.lastTurn[seat] = state.turnMarks
    else
        state.lastTurn[seat] = state.turnStart - state.scores[seat]
    end
    state.thrown[seat] = state.thrown[seat] + 1
    local done = state.limit
    for _, s in ipairs(state.active) do
        if state.thrown[s] < ROUNDS then done = false end
    end
    if done then
        state.darts = {}
        FinishOnRounds(state)
        return
    end
    StartTurn(state, NextSeat(state, seat))
end

-- Each throw also notes what it did (dart.points, dart.closed, dart.gave...),
-- for the call on the board. That's display only and isn't saved.
local function ThrowX01(state, seat, code, dart)
    local number, _, value = Parts(code)
    local double = IsDouble(code)
    if state.mode == "301" and not state.opened[seat] then
        if not double then
            dart.shut = number ~= nil
            return
        end
        state.opened[seat] = true
    end
    if not number then
        return
    end
    local left = state.scores[seat] - value
    if left < 0 or left == 1 or (left == 0 and not double) then
        state.scores[seat] = state.turnStart
        state.opened[seat] = state.openedAtStart or nil
        return "bust"
    end
    dart.points = value
    state.scores[seat] = left
    if left == 0 then
        return "out"
    end
end

local function ThrowCricket(state, seat, code, dart)
    local number, times = Parts(code)
    local counts = false
    for _, target in ipairs(TARGETS) do
        if target == number then counts = true end
    end
    if not counts then
        return
    end
    for _ = 1, times do
        local marks = state.marks[seat][number] or 0
        if marks < 3 then
            state.marks[seat][number] = marks + 1
            state.turnMarks = state.turnMarks + 1
            dart.closed = marks + 1 == 3 and number or dart.closed
        else
            for _, other in ipairs(state.active) do
                if other ~= seat and not Closed(state, other, number) then
                    if state.mode == "cutthroat" then
                        state.scores[other] = state.scores[other] + number
                        dart.gave = (dart.gave or 0) + number
                        dart.to = dart.to == nil and other or (dart.to ~= other and 0 or other)
                    else
                        state.scores[seat] = state.scores[seat] + number
                        dart.points = (dart.points or 0) + number
                        break
                    end
                end
            end
            state.turnMarks = state.turnMarks + 1
        end
    end
    if AllClosed(state, seat) then
        for _, other in ipairs(state.active) do
            if other ~= seat then
                if state.mode == "cutthroat" and state.scores[other] < state.scores[seat] then return end
                if state.mode == "cricket" and state.scores[other] > state.scores[seat] then return end
            end
        end
        return "closed"
    end
end

local function Parse(move)
    local sx, sy = tostring(move):match("^(%d+),(%d+)$")
    sx, sy = tonumber(sx), tonumber(sy)
    if not sx or sx > 1000 or sy > 1000 then
        return nil
    end
    return sx, sy
end

function darts.New(seatCount, first, seed, active, mode, rules)
    mode = ns.GameMode("darts", mode)
    rules = rules or ns.TableRules("darts")
    local state = {
        mode = mode, aim = rules.aim, limit = rules.rounds, seats = seatCount,
        active = {}, scores = {}, marks = {}, opened = {}, thrown = {},
        lastTurn = {}, darts = {}, rng = (tonumber(seed) or 1) % (MODULUS - 1) + 1,
    }
    local start = mode == "301" and 301 or mode == "501" and 501 or 0
    for seat = 1, seatCount do
        if not active or active[seat] then
            state.active[#state.active + 1] = seat
            state.scores[seat] = start
            state.marks[seat] = {}
            state.thrown[seat] = 0
        end
    end
    StartTurn(state, IsActive(state, first) and first or NextSeat(state, first or 1))
    return state
end

function darts.Turn(state)
    if state.result then
        return nil
    end
    return state.turn
end

function darts.Legal(state, seat, move)
    return darts.Turn(state) == seat and Parse(move) ~= nil
end

function darts.Apply(state, seat, move)
    local sx, sy = Parse(move)
    local x, y = Land(state, sx, sy)
    local code = HitAt(x, y)
    local dart = { code = code, x = x, y = y }
    state.darts[#state.darts + 1] = dart
    local outcome
    if Cricket(state) then
        outcome = ThrowCricket(state, seat, code, dart)
    else
        outcome = ThrowX01(state, seat, code, dart)
    end
    if outcome == "out" or outcome == "closed" then
        state.last = { seat = seat, darts = state.darts }
        state.lastTurn[seat] = Cricket(state) and state.turnMarks or (state.turnStart - state.scores[seat])
        state.darts = {}
        Win(state, seat, outcome)
    elseif outcome == "bust" or #state.darts >= DARTS then
        dart.bust = outcome == "bust" or nil
        EndTurn(state, outcome == "bust")
    end
end

-- A player who leaves is out; the rest play on while two or more remain.
function darts.Drop(state, seat)
    if state.result or not IsActive(state, seat) then
        return state.result
    end
    local wasTurn = state.turn == seat
    for i, s in ipairs(state.active) do
        if s == seat then table.remove(state.active, i) break end
    end
    if #state.active <= 1 then
        if state.active[1] then
            Win(state, state.active[1], "alone")
        else
            state.result = { abandoned = true }
        end
        return state.result
    end
    if wasTurn then
        StartTurn(state, NextSeat(state, seat))
    end
    local done = state.limit
    for _, s in ipairs(state.active) do
        if state.thrown[s] < ROUNDS then done = false end
    end
    if done then
        FinishOnRounds(state)
    end
    return state.result
end

function darts.Out(state, seat)
    return not IsActive(state, seat)
end

-- At practice, resigning ends the game: whoever stands best among the rest wins.
function darts.ResignResult(state, seat)
    local best
    for _, s in ipairs(state.active) do
        if s ~= seat and (not best or Standing(state, s) > Standing(state, best)) then best = s end
    end
    return { winner = best, resigned = seat }
end

function darts.Result(state)
    return state.result
end

local REASONS = {
    out = "Checked out on a double.",
    closed = "Closed every number.",
    rounds = "Best score after " .. ROUNDS .. " rounds.",
    alone = "Everyone else left.",
}

function darts.ResultReason(result)
    return result and REASONS[result.reason]
end

function darts.Note(state)
    if state.result then
        return nil
    end
    local last = state.last
    if last and last.bust and #state.darts == 0 then
        return "Bust! The score goes back to where the turn started."
    end
end

function darts.SeatName(state, seat)
    if Cricket(state) then
        return string.format("%d points", state.scores[seat] or 0)
    end
    return string.format("%d left", state.scores[seat] or 0)
end

-- Throws worth trying for a finish, best first.
local THROWS = {}
for n = 20, 1, -1 do
    THROWS[#THROWS + 1] = "T" .. n
end
for n = 20, 1, -1 do
    THROWS[#THROWS + 1] = "S" .. n
end
THROWS[#THROWS + 1] = "SB"
THROWS[#THROWS + 1] = "DB"
for n = 20, 1, -1 do
    THROWS[#THROWS + 1] = "D" .. n
end
local FINISHES = { "D20", "D16", "D18", "D12", "D10", "D8", "D14", "D6", "D4", "D2", "D19", "D17", "D15",
    "D13", "D11", "D9", "D7", "D5", "D3", "D1", "DB" }
local finishOf = {}
for rank, code in ipairs(FINISHES) do
    finishOf[select(3, Parts(code))] = { code = code, rank = rank }
end
local setupCost = {}
for rank, code in ipairs(THROWS) do
    setupCost[code] = rank
end

local routes = {}

-- The best way to check out from a score in this many darts, as a list of throws.
function darts.Checkout(left, dartsLeft)
    if left < 2 or left > 170 or dartsLeft < 1 then
        return nil
    end
    local key = left * 4 + dartsLeft
    if routes[key] ~= nil then
        return routes[key] or nil
    end
    local best, bestCost
    local finish = finishOf[left]
    if finish then
        best, bestCost = { finish.code }, finish.rank
    end
    if not best and dartsLeft >= 2 then
        for _, first in ipairs(THROWS) do
            local rest = finishOf[left - select(3, Parts(first))]
            if rest then
                local cost = 1000 + setupCost[first] + rest.rank
                if not bestCost or cost < bestCost then
                    best, bestCost = { first, rest.code }, cost
                end
            end
        end
    end
    if not best and dartsLeft >= 3 then
        for _, first in ipairs(THROWS) do
            local afterFirst = left - select(3, Parts(first))
            if afterFirst > 1 then
                for _, second in ipairs(THROWS) do
                    local rest = finishOf[afterFirst - select(3, Parts(second))]
                    if rest then
                        local cost = 2000 + setupCost[first] * 2 + setupCost[second] + rest.rank
                        if not bestCost or cost < bestCost then
                            best, bestCost = { first, second, rest.code }, cost
                        end
                    end
                end
            end
        end
    end
    routes[key] = best or false
    return best
end

-- The whole game in one line, for syncing and /reload:
-- mode;seats;turn;rng;scores;marks;opened;thrown;turnStart;openedAtStart;darts;last;lastTurn;turnMarks;result;rules
local function SaveDarts(list)
    if #list == 0 then
        return "-"
    end
    local parts = {}
    for i, dart in ipairs(list) do
        parts[i] = dart.code .. "@" .. dart.x .. "@" .. dart.y
    end
    return table.concat(parts, "/")
end

local function LoadDarts(text)
    local list = {}
    if text == "-" then
        return list
    end
    for code, x, y in text:gmatch("([%w]+)@(%-?%d+)@(%-?%d+)") do
        list[#list + 1] = { code = code, x = tonumber(x), y = tonumber(y) }
    end
    return list
end

function darts.Save(state)
    local scores, marks, thrown, lastTurn, opened = {}, {}, {}, {}, {}
    for seat = 1, state.seats do
        local playing = IsActive(state, seat)
        scores[seat] = playing and tostring(state.scores[seat]) or "x"
        thrown[seat] = playing and state.thrown[seat] or 0
        lastTurn[seat] = state.lastTurn[seat] or ""
        local digits = {}
        for i, target in ipairs(TARGETS) do
            digits[i] = playing and math.min(9, state.marks[seat][target] or 0) or 0
        end
        marks[seat] = table.concat(digits)
        if state.opened[seat] then opened[#opened + 1] = seat end
    end
    local last = "-"
    if state.last then
        last = state.last.seat .. "," .. (state.last.bust and 1 or 0) .. "," .. SaveDarts(state.last.darts)
    end
    local result = "-"
    if state.result then
        result = state.result.winner and ("w" .. state.result.winner .. "," .. state.result.reason)
            or (state.result.draw and ("d," .. state.result.reason)) or "a"
    end
    return table.concat({
        state.mode, state.seats, state.turn, state.rng, table.concat(scores, ","), table.concat(marks, ","),
        #opened > 0 and table.concat(opened) or "-", table.concat(thrown, ","), state.turnStart,
        state.openedAtStart and 1 or 0, SaveDarts(state.darts), last, table.concat(lastTurn, ","),
        state.turnMarks or 0, result, state.aim .. "," .. (state.limit and 1 or 0),
    }, ";")
end

local function Split(text)
    local list = {}
    for field in (text .. ","):gmatch("([^,]*),") do list[#list + 1] = field end
    return list
end

function darts.Load(text)
    if type(text) ~= "string" then
        return nil
    end
    local f = {}
    for field in (text .. ";"):gmatch("([^;]*);") do f[#f + 1] = field end
    local seats = tonumber(f[2])
    local aim, limit = (f[16] or ""):match("^(%a+),([01])$")
    if #f ~= 16 or not aim or not seats or seats < 1 or seats > 8 or not ns.KnowsMode("darts", f[1]) then
        return nil
    end
    local state = {
        mode = f[1], aim = aim, limit = limit == "1", seats = seats, turn = tonumber(f[3]), rng = tonumber(f[4]),
        active = {}, scores = {},
        marks = {}, opened = {}, thrown = {}, lastTurn = {}, turnStart = tonumber(f[9]),
        openedAtStart = f[10] == "1", darts = LoadDarts(f[11]), turnMarks = tonumber(f[14]) or 0,
    }
    local scores, marks, thrown, lastTurn = Split(f[5]), Split(f[6]), Split(f[8]), Split(f[13])
    for seat = 1, seats do
        if scores[seat] and scores[seat] ~= "x" then
            state.active[#state.active + 1] = seat
            state.scores[seat] = tonumber(scores[seat]) or 0
            state.thrown[seat] = tonumber(thrown[seat]) or 0
            state.marks[seat] = {}
            local digits = marks[seat] or ""
            for i, target in ipairs(TARGETS) do
                local count = tonumber(digits:sub(i, i)) or 0
                if count > 0 then state.marks[seat][target] = count end
            end
        end
        local lt = lastTurn[seat]
        if lt == "x" then
            state.lastTurn[seat] = "x"
        elseif lt and lt ~= "" then
            state.lastTurn[seat] = tonumber(lt)
        end
    end
    if f[7] ~= "-" then
        for d in f[7]:gmatch("%d") do state.opened[tonumber(d)] = true end
    end
    local lastSeat, bust, list = f[12]:match("^(%d+),([01]),(.+)$")
    if lastSeat then
        state.last = { seat = tonumber(lastSeat), bust = bust == "1" or nil, darts = LoadDarts(list) }
    end
    local winner, reason = f[15]:match("^w(%d+),(%a+)$")
    if winner then
        state.result = { winner = tonumber(winner), reason = reason }
    elseif f[15]:match("^d,") then
        state.result = { draw = true, reason = f[15]:sub(3) }
    elseif f[15] == "a" then
        state.result = { abandoned = true }
    end
    if not state.turn or not state.rng or not state.turnStart or #state.active == 0 then
        return nil
    end
    return state
end

darts.rules = {
    { "Throwing", "A line sweeps across the board: click to stop it. Then a second line sweeps up and down: click again. The dart flies where they cross, give or take a little wobble. Three darts a turn." },
    { "Wobble", "Nobody's hand is perfectly steady, so each dart lands a little off from where the lines cross. Usually it's only a hair, and at most a bit more than the width of the triple ring. Right by the bull, that's enough to drift in or out, so a near miss can still score and a perfect aim can still slip. After your second click, a glowing ring shows everywhere that dart could land." },
    { "The board", "The thin outer ring is a double, the thin middle ring a triple. The outer bull is 25 and the bullseye is 50, which also counts as a double." },
    { "301", "Start on 301 and count down to exactly zero. Nothing counts until you hit a double, and the last dart must be a double too. Going below zero, or leaving 1, is a bust: your score goes back to where the turn started." },
    { "501", "Start on 501 and count down to exactly zero, finishing on a double. Busts work the same as in 301, but any dart starts you scoring." },
    { "Cricket", "Only 15 to 20 and the bull count. Three marks close a number: a single is one mark, a double two, a triple three (/, X, then a circled X). Once you've closed a number, more hits score its points while anyone else still has it open. Close everything with the most points to win." },
    { "Cutthroat", "Cricket turned around: once you've closed a number, more hits give its points to everyone who hasn't. Close everything with the fewest points to win." },
    { "Table rules", "The host picks them when starting the table. Aim speed (Easy, Normal or Hard) sets how fast the lines sweep, the same for everyone. With the round limit on, after " .. ROUNDS .. " rounds the best score wins: lowest left in 301 and 501, most points in Cricket, fewest in Cutthroat." },
}

ns.RegisterGame("darts", darts)
