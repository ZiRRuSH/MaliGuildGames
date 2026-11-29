-- Greedle rules tests. Run from the addon folder: texlua tests/greedle-test.lua

local ROOT = (arg and arg[0] and arg[0]:match("^(.-)tests[/\\]")) or ""
local ns = {}
for _, file in ipairs({ "Games.lua", "games/Greedle.lua", "games/GreedleBot.lua" }) do
    assert(loadfile(ROOT .. file))("MaliGuildGames", ns)
end
local greedle = ns.games.greedle

local passed, failed = 0, 0
local function Test(name, fn)
    local ok, err = pcall(fn)
    if ok then
        passed = passed + 1
        print("ok    " .. name)
    else
        failed = failed + 1
        print("FAIL  " .. name .. "\n      " .. tostring(err))
    end
end

local function Check(condition, message)
    if not condition then error(message, 2) end
end

-- A game mid-turn with the given dice showing.
local function Showing(dice, seats)
    local state = greedle.New(seats or 2, 1, 42)
    state.dice, state.rolled = dice, true
    return state
end

Test("scoring: singles, sets, doubling, straights and pairs", function()
    local S = greedle.Score
    Check(S({ 1 }) == 100 and S({ 5 }) == 50 and S({ 1, 5 }) == 150, "singles")
    Check(S({ 2, 2, 2 }) == 200 and S({ 1, 1, 1 }) == 1000 and S({ 6, 6, 6 }) == 600, "three of a kind")
    Check(S({ 4, 4, 4, 4 }) == 800 and S({ 4, 4, 4, 4, 4 }) == 1600 and S({ 1, 1, 1, 1, 1, 1 }) == 8000, "extra dice double")
    Check(S({ 1, 2, 3, 4, 5, 6 }) == 1500, "straight")
    Check(S({ 2, 2, 3, 3, 4, 4 }) == 1500, "three pairs")
    Check(S({ 1, 1, 1, 1, 5, 5 }) == 2100, "four 1s and two 5s beats three pairs")
    Check(S({ 2 }) == nil and S({ 1, 2 }) == nil and S({ 3, 3 }) == nil, "dice that don't score")
    Check(greedle.CanScore({ 2, 3, 4, 6, 6, 3 }) == false and greedle.CanScore({ 2, 3, 3, 3 }), "can score")
end)

Test("a turn: roll, keep, roll again, bank", function()
    local state = greedle.New(2, 1, 7)
    Check(greedle.Turn(state) == 1 and greedle.Legal(state, 1, "r") and not greedle.Legal(state, 2, "r"), "start")
    Check(not greedle.Legal(state, 1, "k1b"), "kept before rolling")
    state = Showing({ 1, 5, 2, 3, 4, 6 })
    Check(greedle.Legal(state, 1, "k1r") and greedle.Legal(state, 1, "k12b"), "keeping scoring dice")
    Check(not greedle.Legal(state, 1, "k13b"), "kept a die that doesn't score")
    Check(not greedle.Legal(state, 1, "k11r") and not greedle.Legal(state, 1, "k9r"), "bad picks")
    greedle.Apply(state, 1, "k12b")
    Check(state.scores[1] == 150 and greedle.Turn(state) == 2, "bank: " .. state.scores[1])
    Check(state.last.kind == "bank" and state.last.points == 150, "last turn shown")
end)

Test("too greedy: a roll with nothing to keep loses the turn", function()
    local state = greedle.New(2, 1, 1)
    -- Find a seed position where the second roll busts.
    local found
    for seed = 1, 500 do
        state = greedle.New(2, 1, seed)
        greedle.Apply(state, 1, "r")
        if greedle.Turn(state) == 1 then
            for i, v in ipairs(state.dice) do
                if v == 1 or v == 5 then
                    local copy = greedle.Load(greedle.Save(state))
                    greedle.Apply(copy, 1, "k" .. i .. "r")
                    if greedle.Turn(copy) == 2 then found = copy end
                    break
                end
            end
        end
        if found then break end
    end
    Check(found, "no bust found")
    Check(found.scores[1] == 0 and found.last.kind == "bust" and found.last.points > 0, "points not lost")
    Check(greedle.Note(found) == "Greedy! The last roll scored nothing.", "no bust note")
end)

Test("hot dice: keeping all six rolls all six again", function()
    local state = Showing({ 1, 1, 1, 5, 5, 5 })
    state.kept, state.turnScore = {}, 0
    greedle.Apply(state, 1, "k123456r")
    local rolled = greedle.Turn(state) == 1 and state.dice or state.last.dice
    Check(#rolled == 6, "hot dice rolled " .. #rolled .. " dice, not six")
    if greedle.Turn(state) == 1 then
        Check(#state.kept == 0 and state.turnScore == 1500, "turn points not carried")
    else
        Check(state.last.kind == "bust" and state.last.points == 1500, "a hot-dice bust lost the wrong points")
    end
end)

Test("the final round: everyone else gets one more turn", function()
    local state = greedle.New(3, 1, 99)
    state.scores[1] = greedle.TARGET - 100
    state.dice, state.rolled = { 1, 2, 3, 4, 6, 6 }, true
    greedle.Apply(state, 1, "k1b")
    Check(state.finalFrom == 1 and greedle.Turn(state) == 2 and greedle.Note(state) == "Final round!", "final round not started")
    for _, seat in ipairs({ 2, 3 }) do
        Check(greedle.Turn(state) == seat, "seat " .. seat .. " skipped")
        state.dice, state.rolled = { 5, 2, 3, 4, 6, 6 }, true
        greedle.Apply(state, seat, "k1b")
    end
    local result = greedle.Result(state)
    Check(result and result.winner == 1 and result.reason == "score", "winner after the final round")
    state = greedle.New(2, 1, 5)
    state.scores[1] = greedle.TARGET
    state.scores[2] = greedle.TARGET - 50
    state.finalFrom, state.finalLeft, state.turn = 1, { [2] = true }, 2
    state.dice, state.rolled = { 5, 2, 3, 4, 6, 6 }, true
    greedle.Apply(state, 2, "k1b")
    Check(greedle.Result(state).draw, "a tie at the top should be a draw")
end)

Test("players leaving: the rest play on, the last one wins", function()
    local state = greedle.New(3, 1, 3)
    greedle.Apply(state, 1, "r")
    Check(not greedle.Drop(state, 1), "game ended with two left")
    Check(greedle.Turn(state) == 2 and #state.dice == 0, "the leaver's turn didn't pass on")
    Check(not greedle.Legal(state, 1, "r"), "a dropped seat can still play")
    local result = greedle.Drop(state, 3)
    Check(result and result.winner == 2 and result.reason == "alone", "last player standing")
end)

Test("seats: only the seated play, starting from the first seated", function()
    local state = greedle.New(6, 1, 11, { [2] = true, [5] = true })
    Check(#state.active == 2 and greedle.Turn(state) == 2, "first seated should start")
    state.dice, state.rolled = { 1, 2, 3, 4, 6, 6 }, true
    greedle.Apply(state, 2, "k1b")
    Check(greedle.Turn(state) == 5, "turn should skip empty seats")
end)

Test("the same seed gives the same game on every client", function()
    local a, b = greedle.New(2, 1, 12345), greedle.New(2, 1, 12345)
    for _ = 1, 3 do
        greedle.Apply(a, greedle.Turn(a), "r")
        greedle.Apply(b, greedle.Turn(b), "r")
        Check(greedle.Save(a) == greedle.Save(b), "clients rolled differently")
    end
    local c = greedle.New(2, 1, 54321)
    greedle.Apply(c, 1, "r")
    local d = greedle.New(2, 1, 12345)
    greedle.Apply(d, 1, "r")
    Check(greedle.Save(c) ~= greedle.Save(d), "different seeds rolled the same")
end)

Test("save and load round trip, and junk is refused", function()
    local state = greedle.New(4, 2, 77, { [1] = true, [2] = true, [4] = true })
    greedle.Apply(state, 2, "r")
    local text = greedle.Save(state)
    Check(not text:find(":"), "save would break a message")
    Check(#text < 200, "save too long for a message: " .. #text)
    local copy = greedle.Load(text)
    Check(copy and greedle.Save(copy) == text, "round trip")
    Check(not greedle.Load("nonsense") and not greedle.Load("1;2;3"), "junk accepted")
end)

Test("whole games with random legal moves always finish", function()
    math.randomseed(3)
    for game = 1, 30 do
        local state = greedle.New(3, 1, game * 31)
        local steps = 0
        while greedle.Turn(state) and steps < 5000 do
            local seat = greedle.Turn(state)
            if not state.rolled then
                greedle.Apply(state, seat, "r")
            else
                local options = {}
                for mask = 1, 2 ^ #state.dice - 1 do
                    local picks, values = "", {}
                    for i = 1, #state.dice do
                        if math.floor(mask / 2 ^ (i - 1)) % 2 == 1 then
                            picks, values[#values + 1] = picks .. i, state.dice[i]
                        end
                    end
                    if greedle.Score(values) then options[#options + 1] = picks end
                end
                local move = "k" .. options[math.random(#options)] .. (math.random() < 0.4 and "b" or "r")
                Check(greedle.Legal(state, seat, move), "illegal " .. move)
                greedle.Apply(state, seat, move)
            end
            steps = steps + 1
        end
        Check(greedle.Result(state), "game " .. game .. " never finished")
    end
end)

Test("computer: legal moves, and Normal beats Easy over many games", function()
    math.randomseed(8)
    local wins = { 0, 0 }
    for game = 1, 40 do
        local state = greedle.New(2, game % 2 + 1, game * 977)
        local steps = 0
        while greedle.Turn(state) and steps < 5000 do
            local seat = greedle.Turn(state)
            local move = greedle.Bot(state, seat, seat == 1 and "normal" or "easy")
            Check(greedle.Legal(state, seat, move), "illegal " .. tostring(move))
            greedle.Apply(state, seat, move)
            steps = steps + 1
        end
        local result = greedle.Result(state)
        if result and result.winner then wins[result.winner] = wins[result.winner] + 1 end
    end
    Check(wins[1] > wins[2] * 1.5, "Normal " .. wins[1] .. " vs Easy " .. wins[2])
end)

Test("computer: in the final round, banks only to beat the leader", function()
    local state = greedle.New(2, 1, 21)
    state.scores[1], state.scores[2] = 5200, 4000
    state.finalFrom, state.finalLeft, state.turn = 1, { [2] = true }, 2
    state.dice, state.rolled, state.turnScore = { 1, 2, 3, 4, 6, 6 }, true, 300
    Check(greedle.Bot(state, 2, "normal"):sub(-1) == "r", "banked short of the leader")
    state.turnScore = 1200
    Check(greedle.Bot(state, 2, "normal"):sub(-1) == "b", "kept rolling with the win in hand")
end)

Test("every save loads back to the same game, all game long", function()
    for seed = 1, 60 do
        local state = greedle.New(3, 1, seed * 101)
        for _ = 1, 300 do
            local seat = greedle.Turn(state)
            if not seat then break end
            greedle.Apply(state, seat, greedle.Bot(state, seat, "normal"))
            local text = greedle.Save(state)
            Check(greedle.Save(greedle.Load(text)) == text, "seed " .. seed .. ": " .. text)
            Check(not text:find("%.%d"), "a fraction crept into the save: " .. text)
        end
    end
end)

print(string.format("\n%d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
