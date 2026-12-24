-- Darts rules tests. Run from the addon folder: texlua tests/darts-test.lua

local ROOT = (arg and arg[0] and arg[0]:match("^(.-)tests[/\\]")) or ""
local ns = {}
for _, file in ipairs({ "Games.lua", "games/Darts.lua", "games/DartsBot.lua" }) do
    assert(loadfile(ROOT .. file))("MaliGuildGames", ns)
end
local darts = ns.games.darts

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

local function Copy(state)
    return darts.Load(darts.Save(state))
end

-- Finds slider stops that land on a given throw with the game's next wobble, and throws them.
local function Throw(state, seat, code)
    local x, y = darts.AimFor(code)
    local sx, sy = darts.ToStops(x, y)
    for radius = 0, 40 do
        for dx = -radius, radius do
            for dy = -radius, radius do
                if math.max(math.abs(dx), math.abs(dy)) == radius then
                    local move = (sx + dx) .. "," .. (sy + dy)
                    local test = Copy(state)
                    local before = #test.darts
                    darts.Apply(test, seat, move)
                    local thrown = test.darts[before + 1] or (test.last and test.last.darts[before + 1])
                    if thrown and thrown.code == code then
                        darts.Apply(state, seat, move)
                        return move
                    end
                end
            end
        end
    end
    error("couldn't land " .. code)
end

local function Game(mode, seats, first)
    return darts.New(seats or 2, first or 1, 99, nil, mode)
end

Test("board: rings and numbers land where a real board has them", function()
    local H = darts.HitAt
    Check(H(0, 0) == "DB" and H(0, 30) == "DB" and H(0, 60) == "SB" and H(80, 0) == "SB", "bulls")
    Check(H(0, 605) == "T20" and H(0, 977) == "D20" and H(0, 800) == "S20" and H(0, 300) == "S20", "the 20")
    Check(H(0, 1001) == "M" and H(-900, -900) == "M", "off the board")
    Check(H(605, 0) == "T6" and H(0, -605) == "T3" and H(-605, 0) == "T11", "6, 3 and 11 at the quarters")
    local a = math.rad(18)
    Check(H(math.floor(math.sin(a) * 800), math.floor(math.cos(a) * 800)) == "S1", "1 next to the 20")
    Check(H(math.floor(math.sin(math.rad(8.5)) * 800), math.floor(math.cos(math.rad(8.5)) * 800)) == "S20"
        and H(math.floor(math.sin(math.rad(9.5)) * 800), math.floor(math.cos(math.rad(9.5)) * 800)) == "S1", "segment edge")
    Check(H(0, 581) == "S20" and H(0, 583) == "T20" and H(0, 629) == "T20" and H(0, 631) == "S20", "triple ring edges")
    for _, n in ipairs(darts.ORDER) do
        for _, kind in ipairs({ "S", "D", "T" }) do
            Check(H(darts.AimFor(kind .. n)) == kind .. n, "aiming at " .. kind .. n .. " misses")
        end
    end
    Check(H(darts.AimFor("SB")) == "SB" and H(darts.AimFor("DB")) == "DB", "aiming at the bulls")
end)

Test("slider stops map onto the board and back", function()
    for _, code in ipairs({ "T20", "D3", "S11", "SB" }) do
        local x, y = darts.AimFor(code)
        local sx, sy = darts.ToStops(x, y)
        Check(sx >= 0 and sx <= 1000 and sy >= 0 and sy <= 1000, "stops out of range")
        local state = Game("501")
        state.rng = 1
        local copy = Copy(state)
        darts.Apply(copy, 1, sx .. "," .. sy)
        local landed = copy.darts[1]
        Check(math.abs(landed.x - x) <= 63 and math.abs(landed.y - y) <= 63, code .. " landed too far off")
    end
    Check(darts.ToStops(0, 0) == 500 and select(2, darts.ToStops(0, 1200)) == 0, "centre and top")
end)

Test("every client lands the same dart from the same stops", function()
    local a, b = Game("cricket", 3), Game("cricket", 3)
    local moves = { "500,500", "512,180", "3,997", "700,300", "500,240", "460,520" }
    for _, move in ipairs(moves) do
        local seat = darts.Turn(a)
        Check(darts.Legal(a, seat, move), "legal " .. move)
        darts.Apply(a, seat, move)
        darts.Apply(b, seat, move)
    end
    Check(darts.Save(a) == darts.Save(b), "clients disagree")
    local c = darts.New(3, 1, 100, nil, "cricket")
    darts.Apply(c, 1, moves[1])
    local d = Game("cricket", 3)
    darts.Apply(d, 1, moves[1])
    Check(c.darts[1].x ~= d.darts[1].x or c.darts[1].y ~= d.darts[1].y, "the wobble doesn't depend on the seed")
end)

Test("moves: only the thrower, only two stops in range", function()
    local state = Game("501")
    Check(darts.Legal(state, 1, "0,1000") and not darts.Legal(state, 2, "500,500"), "turn")
    Check(not darts.Legal(state, 1, "1001,5") and not darts.Legal(state, 1, "5") and not darts.Legal(state, 1, "-3,4")
        and not darts.Legal(state, 1, "a,b") and not darts.Legal(state, 1, "1,2,3"), "bad stops")
end)

Test("501: three darts a turn, counting down", function()
    local state = Game("501")
    Throw(state, 1, "T20")
    Throw(state, 1, "T20")
    Check(darts.Turn(state) == 1 and state.scores[1] == 381, "first two darts")
    Throw(state, 1, "T20")
    Check(state.scores[1] == 321 and darts.Turn(state) == 2 and state.lastTurn[1] == 180, "180 and pass")
    Check(state.last.seat == 1 and #state.last.darts == 3 and #state.darts == 0, "last turn kept for the board")
    Check(darts.SeatName(state, 1) == "321 left", "seat name")
end)

Test("501: busts and finishing on a double", function()
    local state = Game("501")
    state.scores[1], state.turnStart = 40, 40
    Throw(state, 1, "S5")
    Throw(state, 1, "T20")
    Check(state.scores[1] == 40 and darts.Turn(state) == 2 and state.last.bust and state.lastTurn[1] == "x",
        "below zero busts back to the turn's start and ends it")
    Check(darts.Note(state):find("Bust"), "bust note")
    Throw(state, 2, "M")
    Throw(state, 2, "M")
    Throw(state, 2, "M")
    Throw(state, 1, "D20")
    Check(state.result and state.result.winner == 1 and state.result.reason == "out", "D20 on 40 wins")
    Check(state.last.seat == 1 and state.last.darts[1].code == "D20" and darts.Turn(state) == nil, "winning dart shown")

    state = Game("501")
    state.scores[1], state.turnStart = 41, 41
    Throw(state, 1, "D20")
    Check(state.scores[1] == 41 and state.last.bust, "leaving 1 busts")
    state = Game("501")
    state.scores[1], state.turnStart = 20, 20
    Throw(state, 1, "S20")
    Check(state.scores[1] == 20 and not state.result, "finishing on a single busts")
    state = Game("501")
    state.scores[1], state.turnStart = 50, 50
    Throw(state, 1, "DB")
    Check(state.result and state.result.winner == 1, "the bullseye is a double")
end)

Test("301: nothing counts until a double", function()
    local state = Game("301")
    Throw(state, 1, "T20")
    Check(state.scores[1] == 301 and not state.opened[1], "a treble before the double")
    Throw(state, 1, "D20")
    Check(state.scores[1] == 261 and state.opened[1], "the opening double counts")
    Throw(state, 1, "T20")
    Check(state.scores[1] == 201 and darts.Turn(state) == 2, "scoring after")
    Throw(state, 2, "DB")
    Check(state.scores[2] == 251 and state.opened[2], "opening on the bull")

    state = Game("301")
    state.scores[1], state.turnStart = 30, 30
    Throw(state, 1, "D16")
    Check(state.scores[1] == 30 and not state.opened[1] and state.last.bust, "a bust on the opening turn shuts you again")
    state = Game("501")
    Throw(state, 1, "S1")
    Check(state.scores[1] == 500, "501 is straight in")
end)

Test("cricket: marks, closing and scoring", function()
    local state = Game("cricket")
    Throw(state, 1, "T20")
    Check(state.marks[1][20] == 3 and state.scores[1] == 0, "a treble closes")
    Throw(state, 1, "S20")
    Check(state.scores[1] == 20, "scoring on a closed number")
    Throw(state, 1, "S14")
    Check(state.lastTurn[1] == 4 and darts.Turn(state) == 2, "14 doesn't count; four marks")
    Throw(state, 2, "D20")
    Throw(state, 2, "S20")
    Throw(state, 2, "SB")
    Check(state.marks[2][20] == 3 and state.marks[2][25] == 1 and state.scores[2] == 0, "closing without points")
    Throw(state, 1, "T20")
    Check(state.scores[1] == 20, "no points once everyone has closed it")
    Throw(state, 1, "DB")
    Check(state.marks[1][25] == 2, "the bullseye is two marks")
    Check(darts.SeatName(state, 1) == "20 points", "seat name")
end)

Test("cricket: extra hits score once, however many players are still open", function()
    local state = Game("cricket", 3)
    state.marks[1][20] = 3
    Throw(state, 1, "T20")
    Check(state.scores[1] == 60 and state.scores[2] == 0 and state.scores[3] == 0, "scored " .. state.scores[1])
    state.marks[2][20], state.marks[3][20] = 3, 3
    Throw(state, 1, "S20")
    Check(state.scores[1] == 60, "scored on a number everyone has closed")
end)

Test("cricket: closing everything wins only with the points", function()
    local state = Game("cricket")
    for _, target in ipairs({ 20, 19, 18, 17, 16, 15 }) do
        state.marks[1][target] = 3
    end
    state.marks[1][25] = 2
    state.scores[1], state.scores[2] = 10, 40
    Throw(state, 1, "SB")
    Check(not state.result, "closed but behind")
    state.scores[1] = 40
    Throw(state, 1, "S20")
    Check(state.scores[1] == 60 and state.result and state.result.winner == 1 and state.result.reason == "closed",
        "scoring the lead with everything closed wins")
end)

Test("cutthroat: points go to the players still open; fewest wins", function()
    local state = Game("cutthroat", 3)
    state.marks[1][20] = 3
    state.marks[3][20] = 3
    Throw(state, 1, "T20")
    Check(state.scores[2] == 60 and state.scores[1] == 0 and state.scores[3] == 0, "only seat 2 is open on 20")
    Throw(state, 1, "S1")
    Throw(state, 1, "S1")
    for _, target in ipairs({ 20, 19, 18, 17, 16, 15, 25 }) do
        state.marks[2][target] = 3
    end
    state.marks[2][25] = 2
    state.scores[3] = 5
    Throw(state, 2, "SB")
    Check(not state.result, "closed but not lowest")
    state = Game("cutthroat", 3)
    for _, target in ipairs({ 20, 19, 18, 17, 16, 15, 25 }) do
        state.marks[1][target] = 3
    end
    state.marks[1][15] = 2
    state.scores[1], state.scores[2], state.scores[3] = 5, 30, 0
    Throw(state, 1, "S15")
    Check(not state.result, "closed but someone has fewer")
    Throw(state, 1, "S15")
    Check(state.scores[2] == 45 and state.scores[3] == 15, "the extra 15 goes to both players still open")
    Check(state.result and state.result.winner == 1, "closed and now fewest wins")
    state = Game("cutthroat", 2)
    for _, target in ipairs({ 20, 19, 18, 17, 16, 15 }) do
        state.marks[1][target] = 3
    end
    state.scores[1], state.scores[2] = 25, 25
    Throw(state, 1, "DB")
    Check(state.marks[1][25] == 2 and not state.result, "still one bull short")
    Throw(state, 1, "SB")
    Check(state.result and state.result.winner == 1, "tied for fewest is enough")
end)

Test("twenty rounds: the best score wins, or it's a draw", function()
    local state = Game("501")
    state.thrown[1], state.thrown[2] = 19, 19
    Throw(state, 1, "T20")
    Throw(state, 1, "T20")
    Throw(state, 1, "T20")
    Check(not state.result, "seat 2 still to throw")
    Throw(state, 2, "S1")
    Throw(state, 2, "S1")
    Throw(state, 2, "S1")
    Check(state.result and state.result.winner == 1 and state.result.reason == "rounds", "lowest left wins")
    state = Game("cricket")
    state.thrown[1], state.thrown[2] = 19, 19
    for _ = 1, 6 do Throw(state, darts.Turn(state), "M") end
    Check(state.result and state.result.draw, "nothing between them is a draw")
    state = Game("cutthroat")
    state.thrown[1], state.thrown[2] = 19, 19
    state.scores[1] = 50
    for _ = 1, 6 do Throw(state, darts.Turn(state), "M") end
    Check(state.result and state.result.winner == 2, "fewest points wins cutthroat")
end)

Test("table rules: no round limit, and the rules saved with the game", function()
    local state = darts.New(2, 1, 99, nil, "cricket", { aim = "easy", rounds = false })
    Check(state.aim == "easy" and state.limit == false, "rules not taken")
    state.thrown[1], state.thrown[2] = 19, 19
    for _ = 1, 9 do Throw(state, darts.Turn(state), "M") end
    Check(not state.result and state.thrown[1] == 21, "stopped at 20 rounds with the limit off")
    local back = darts.Load(darts.Save(state))
    Check(back.aim == "easy" and back.limit == false, "rules lost in a save")
    local plain = Game("501")
    Check(plain.aim == "normal" and plain.limit == true, "defaults")
    Check(darts.Load((darts.Save(plain):gsub(";normal,1$", ";normal,7"))) == nil, "a bad rules field loads")
end)

Test("table rules: encoded short, read back safely", function()
    Check(ns.EncodeTableRules("darts", { aim = "easy", rounds = false }) == "aim=easy,rounds=0", "encode")
    Check(ns.EncodeTableRules("darts", { aim = "normal", rounds = true }) == "", "defaults send nothing")
    local rules = ns.TableRules("darts", "aim=hard,rounds=0")
    Check(rules.aim == "hard" and rules.rounds == false, "decode")
    rules = ns.TableRules("darts", "aim=turbo,colour=red")
    Check(rules.aim == "normal" and rules.rounds == true and rules.colour == nil, "bad values and unknown keys ignored")
    Check(ns.TableRulesLabel("darts", "aim=easy,rounds=0") == "Aim: Easy \194\183 No round limit", "label")
    Check(ns.TableRulesLabel("darts", "") == nil, "no label for the defaults")
end)

Test("each dart notes what it did, for the call on the board", function()
    local state = Game("301")
    Throw(state, 1, "T20")
    Check(state.darts[1].shut and not state.darts[1].points, "301 before the double")
    Throw(state, 1, "D20")
    Check(state.darts[2].points == 40 and not state.darts[2].shut, "the opening double")
    state = Game("cricket", 3)
    Throw(state, 1, "D20")
    Check(not state.darts[1].closed, "two marks don't close")
    Throw(state, 1, "D20")
    Check(state.darts[2].closed == 20 and state.darts[2].points == 20, "closed with one extra mark scoring")
    state = Game("cutthroat", 3)
    state.marks[1][19] = 3
    state.marks[3][19] = 3
    Throw(state, 1, "S19")
    Check(state.darts[1].gave == 19 and state.darts[1].to == 2, "points given to the one player open")
    state.marks[3][19] = 0
    Throw(state, 1, "S19")
    Check(state.darts[2].gave == 38 and state.darts[2].to == 0, "points given to several players")
    Check(not darts.Save(state):find("gave"), "notes leaked into the save")
end)

Test("a player who left saves the same however the game was rebuilt", function()
    local state = Game("cricket", 3)
    Throw(state, 1, "T20")
    Throw(state, 1, "M")
    Throw(state, 1, "M")
    darts.Drop(state, 1)
    local rebuilt = darts.Load(darts.Save(state))
    Check(darts.Save(rebuilt) == darts.Save(state), "a left seat's marks or rounds survive in one copy only")
end)

Test("players leaving: the rest play on", function()
    local state = Game("501", 3)
    Throw(state, 1, "S20")
    Check(darts.Drop(state, 1) == nil and darts.Turn(state) == 2 and #state.darts == 0, "the thrower leaves mid-turn")
    Check(state.turnStart == 501, "turn starts clean for the next player")
    Check(darts.Drop(state, 3) and state.result.winner == 2 and state.result.reason == "alone", "last one standing")
    state = darts.New(4, 1, 5, { true, nil, true, true }, "cricket")
    Check(#state.active == 3 and darts.Turn(state) == 1, "an empty seat isn't dealt in")
    Throw(state, 1, "M")
    Throw(state, 1, "M")
    Throw(state, 1, "M")
    Check(darts.Turn(state) == 3, "empty seat skipped")
end)

Test("save and load: whole games in every mode come back exactly", function()
    math.randomseed(11)
    for _, mode in ipairs({ "301", "501", "cricket", "cutthroat" }) do
        for game = 1, 15 do
            local state = darts.New(2 + game % 3, 1, game * 7919, nil, mode)
            local moves = 0
            while not state.result and moves < 400 do
                local seat = darts.Turn(state)
                local move = darts.Bot(state, seat, ({ "easy", "normal", "hard" })[game % 3 + 1])
                Check(darts.Legal(state, seat, move), "bot made an illegal move")
                darts.Apply(state, seat, move)
                local text = darts.Save(state)
                Check(darts.Save(darts.Load(text)) == text, "round trip broke in " .. mode .. ": " .. text)
                Check(not text:find(":"), "a colon would break the message")
                moves = moves + 1
            end
            Check(state.result, mode .. " game never ended")
        end
    end
    Check(darts.Load("nonsense") == nil and darts.Load("bowling;2;1;5;0,0;-;-;0,0;0;0;-;-;,;0;-") == nil, "bad saves")
end)

Test("checkout routes add up and finish on a double", function()
    local impossible = { [169] = true, [168] = true, [166] = true, [165] = true, [163] = true, [162] = true, [159] = true }
    for left = 2, 170 do
        local route = darts.Checkout(left, 3)
        if impossible[left] then
            Check(route == nil, left .. " has no three-dart finish")
        else
            Check(route, "no route for " .. left)
            local total = 0
            for _, code in ipairs(route) do total = total + select(3, darts.Parts(code)) end
            Check(total == left and route[#route]:sub(1, 1) == "D", "bad route for " .. left)
        end
    end
    local r = darts.Checkout(170, 3)
    Check(r[1] == "T20" and r[2] == "T20" and r[3] == "DB", "170")
    Check(darts.Checkout(40, 1)[1] == "D20" and #darts.Checkout(100, 2) == 2 and darts.Checkout(100, 1) == nil, "short routes")
    Check(darts.Checkout(1, 3) == nil and darts.Checkout(171, 3) == nil, "out of range")
end)

Test("Jester: a harder Jester scores more", function()
    math.randomseed(3)
    local function Average(level)
        local total, count = 0, 0
        for game = 1, 30 do
            local state = darts.New(2, 1, game * 31, nil, "501")
            for _ = 1, 9 do
                local before = state.scores[1]
                if state.result or darts.Turn(state) ~= 1 then break end
                darts.Apply(state, 1, darts.Bot(state, 1, level))
                if not state.last or state.last.seat ~= 1 or #state.darts > 0 then
                    total = total + (before - state.scores[1])
                    count = count + 1
                end
            end
        end
        return total / math.max(1, count)
    end
    local easy, hard = Average("easy"), Average("hard")
    Check(hard > easy + 8, string.format("hard %.1f vs easy %.1f a dart", hard, easy))
end)

Test("resigning: out once dropped, and at practice the best of the rest wins", function()
    local s = Game("501", 3)
    s.scores = { 200, 140, 260 }
    local result = darts.ResignResult(s, 1)
    Check(result.winner == 2 and result.resigned == 1, "501: the lowest score left should win")
    local c = Game("cricket", 3)
    c.scores = { 0, 15, 40 }
    Check(darts.ResignResult(c, 3).winner == 2, "cricket: the most points among the rest should win")
    Check(not darts.Out(c, 2), "out before dropping")
    darts.Drop(c, 2)
    Check(darts.Out(c, 2) and not darts.Out(c, 1), "not out after dropping")
end)

print(string.format("\n%d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
