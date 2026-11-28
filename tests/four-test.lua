-- Rules tests for Four in a Row. Run from the addon folder: texlua tests/four-test.lua

local ROOT = (arg and arg[0] and arg[0]:match("^(.-)tests[/\\]")) or ""
local ns = {}
for _, file in ipairs({ "Games.lua", "games/FourInARow.lua", "games/FourInARowBot.lua" }) do
    assert(loadfile(ROOT .. file))("MaliGuildGames", ns)
end
local four = ns.games.four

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

-- Plays a column list, alternating seats from the first player.
local function Play(columns, first)
    local state = four.New(2, first or 1)
    for _, column in ipairs(columns) do
        local seat = four.Turn(state)
        Check(four.Legal(state, seat, tostring(column)), "illegal move in column " .. column)
        four.Apply(state, seat, tostring(column))
    end
    return state
end

Test("an empty board", function()
    local state = four.New(2, 1)
    Check(four.Turn(state) == 1 and not four.Result(state), "bad start")
    Check(four.Save(state) == string.rep("0", 42) .. "1", "save " .. four.Save(state))
end)

Test("discs fall to the bottom and stack", function()
    local state = Play({ 4, 4, 4 })
    Check(state.cells[four.Index(4, 1)] == 1, "first disc not at the bottom")
    Check(state.cells[four.Index(4, 2)] == 2, "second disc not on top")
    Check(state.cells[four.Index(4, 3)] == 1, "third disc not stacked")
end)

Test("a horizontal win", function()
    local result = four.Result(Play({ 1, 1, 2, 2, 3, 3, 4 }))
    Check(result and result.winner == 1 and #result.line == 4, "no horizontal win")
end)

Test("a vertical win", function()
    local result = four.Result(Play({ 1, 2, 1, 2, 1, 2, 1 }))
    Check(result and result.winner == 1, "no vertical win")
end)

Test("a rising diagonal win", function()
    local result = four.Result(Play({ 1, 2, 2, 3, 3, 4, 3, 4, 4, 7, 4 }))
    Check(result and result.winner == 1, "no rising diagonal")
end)

Test("a falling diagonal win", function()
    local result = four.Result(Play({ 7, 6, 6, 5, 5, 4, 5, 4, 4, 1, 4 }))
    Check(result and result.winner == 1, "no falling diagonal")
end)

Test("the second player can win", function()
    local result = four.Result(Play({ 1, 2, 1, 2, 1, 2, 7, 2 }))
    Check(result and result.winner == 2, "seat 2 didn't win")
end)

Test("no moves after a win, and nobody's turn", function()
    local state = Play({ 1, 1, 2, 2, 3, 3, 4 })
    Check(four.Turn(state) == nil, "still someone's turn")
    Check(not four.Legal(state, 2, "5"), "move allowed after the win")
end)

Test("illegal moves are refused", function()
    local state = Play({ 1, 1, 1, 1, 1, 1 })
    Check(not four.Legal(state, 1, "1"), "full column allowed")
    Check(not four.Legal(state, 2, "2"), "out of turn allowed")
    for _, bad in ipairs({ "0", "8", "x", "2.5", "", "-1" }) do
        Check(not four.Legal(state, 1, bad), "bad column '" .. bad .. "' allowed")
    end
end)

Test("a full board with no line is a draw", function()
    local columns = {}
    for _, pair in ipairs({ { 1, 2 }, { 3, 4 }, { 5, 6 } }) do
        for _ = 1, 3 do
            for _ = 1, 2 do
                columns[#columns + 1] = pair[1]
                columns[#columns + 1] = pair[2]
            end
            pair[1], pair[2] = pair[2], pair[1]
        end
    end
    for _ = 1, 6 do columns[#columns + 1] = 7 end
    local state = four.New(2, 1)
    for _, column in ipairs(columns) do
        local seat = four.Turn(state)
        if not seat then break end
        four.Apply(state, seat, tostring(column))
    end
    local result = four.Result(state)
    Check(state.moves == 42, "board not full: " .. state.moves .. " moves")
    Check(result and result.draw, "not a draw: " .. (result and tostring(result.winner) or "no result"))
end)

Test("save and load round trip, including a finished game", function()
    local state = Play({ 3, 4, 3, 4, 3 }, 2)
    local copy = four.Load(four.Save(state))
    Check(copy and four.Save(copy) == four.Save(state) and copy.turn == state.turn, "round trip failed")
    local won = Play({ 1, 1, 2, 2, 3, 3, 4 })
    Check(four.Result(four.Load(four.Save(won))).winner == 1, "win lost on load")
    Check(four.Load("nonsense") == nil and four.Load(string.rep("3", 43)) == nil, "bad save accepted")
end)

Test("the first player alternates", function()
    local state = four.New(2, 2)
    Check(four.Turn(state) == 2, "seat 2 should start")
end)

-- The computer player

Test("computer: takes a win, even on Easy", function()
    math.randomseed(1)
    for _ = 1, 20 do
        local state = Play({ 1, 5, 2, 5, 3, 6 })
        Check(four.Bot(state, 1, "easy") == "4", "Easy missed a win on the bottom row")
    end
    local state = Play({ 4, 1, 4, 2, 4, 3 })
    Check(four.Bot(state, 1, "hard") == "4", "Hard missed a vertical win")
end)

Test("computer: blocks a win on Normal and Hard", function()
    for _, level in ipairs({ "normal", "hard" }) do
        local state = Play({ 1, 7, 2, 7, 3 })
        Check(four.Bot(state, 2, level) == "4", level .. " didn't block")
    end
end)

Test("computer: plays only legal moves and leaves the board alone", function()
    math.randomseed(3)
    for _, levels in ipairs({ { "easy", "normal" }, { "normal", "easy" }, { "easy", "easy" } }) do
        local state = four.New(2, 1)
        while four.Turn(state) do
            local seat = four.Turn(state)
            local before = four.Save(state)
            local move = four.Bot(state, seat, levels[seat])
            Check(four.Save(state) == before, "the search changed the board")
            Check(four.Legal(state, seat, move), "illegal move " .. tostring(move))
            four.Apply(state, seat, move)
        end
        Check(four.Result(state), "game didn't finish")
    end
end)

Test("computer: Hard beats Easy", function()
    math.randomseed(4)
    local wins = 0
    for game = 1, 4 do
        local state = four.New(2, game % 2 + 1)
        while four.Turn(state) do
            local seat = four.Turn(state)
            four.Apply(state, seat, four.Bot(state, seat, seat == 1 and "hard" or "easy"))
        end
        if four.Result(state).winner == 1 then wins = wins + 1 end
    end
    Check(wins >= 3, "Hard won only " .. wins .. " of 4")
end)

print(string.format("\n%d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
