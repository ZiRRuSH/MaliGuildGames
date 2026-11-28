-- Checkers rules tests. Run from the addon folder: texlua tests/checkers-test.lua
-- Perft counts are the published ones for American checkers (OEIS A133046).

local ROOT = (arg and arg[0] and arg[0]:match("^(.-)tests[/\\]")) or ""
local ns = {}
for _, file in ipairs({ "Games.lua", "games/Checkers.lua", "games/CheckersBot.lua" }) do
    assert(loadfile(ROOT .. file))("MaliGuildGames", ns)
end
local checkers = ns.games.checkers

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

-- A position from a list of { square = piece }, dark seat 1.
local function Position(pieces, side, half)
    local squares = {}
    for n = 1, 32 do squares[n] = pieces[n] or "." end
    return assert(checkers.Load(table.concat(squares) .. "," .. (side or "b") .. "," .. (half or 0) .. ",1"))
end

local function MoveTexts(state)
    local list = {}
    for _, move in ipairs(checkers.LegalMoves(state)) do list[#list + 1] = checkers.Text(move) end
    table.sort(list)
    return table.concat(list, " ")
end

Test("perft from the start matches the published counts", function()
    local expected = { 7, 49, 302, 1469, 7361, 36768, 179740 }
    local state = checkers.New(2, 1)
    for depth, count in ipairs(expected) do
        local got = checkers.Perft(state, depth)
        Check(got == count, string.format("depth %d: got %d, expected %d", depth, got, count))
    end
    Check(checkers.Save(state) == checkers.Save(checkers.New(2, 1)), "perft left the position changed")
end)

Test("the start: dark moves first, seven ways", function()
    local state = checkers.New(2, 2)
    Check(checkers.Turn(state) == 2, "the first player should be dark")
    Check(checkers.SeatName(state, 2) == "dark" and checkers.SeatName(state, 1) == "light", "seat names")
    Check(MoveTexts(state) == "10-14 10-15 11-15 11-16 12-16 9-13 9-14", "moves: " .. MoveTexts(state))
end)

Test("a jump is required when one is there", function()
    local state = Position({ [1] = "b", [14] = "b", [18] = "w" })
    Check(MoveTexts(state) == "14x23", "moves: " .. MoveTexts(state))
    Check(checkers.Note(state) == "A jump is required.", "no note")
    Check(not checkers.Legal(state, 1, "1-5"), "a plain move was allowed")
end)

Test("a jump sequence must be finished, and crowning ends it", function()
    local state = Position({ [14] = "b", [18] = "w", [27] = "w" })
    Check(MoveTexts(state) == "14x23x32", "moves: " .. MoveTexts(state))
    Check(not checkers.Legal(state, 1, "14x23"), "stopped halfway")
    checkers.Apply(state, 1, "14x23x32")
    Check(state.board[32] == "B" and state.board[18] == "." and state.board[27] == ".", "board after the double jump")
    Check(state.captured.b == 2, "captures not counted")
end)

Test("a man crowned mid-jump stops, even if a king could go on", function()
    local state = Position({ [22] = "b", [26] = "w", [27] = "w" })
    Check(MoveTexts(state) == "22x31", "moves: " .. MoveTexts(state))
end)

Test("a king can jump in a full circle back over its own square", function()
    local state = Position({ [14] = "B", [18] = "w", [19] = "w", [11] = "w", [10] = "w" })
    local circle = false
    for _, move in ipairs(checkers.LegalMoves(state)) do
        if #move.captured == 4 and move.path[#move.path] == 14 then circle = true end
    end
    Check(circle, "no four-piece circle: " .. MoveTexts(state))
end)

Test("men only go forward; kings go both ways", function()
    local man = Position({ [23] = "b", [18] = "w" })
    Check(MoveTexts(man) == "23-26 23-27", "a man jumped backward: " .. MoveTexts(man))
    local king = Position({ [23] = "B", [18] = "w" })
    Check(MoveTexts(king) == "23x14", "a king didn't jump backward: " .. MoveTexts(king))
end)

Test("winning by taking every piece, or leaving no moves", function()
    local state = Position({ [14] = "b", [18] = "w" })
    checkers.Apply(state, 1, "14x23")
    local result = checkers.Result(state)
    Check(result and result.winner == 1 and result.reason == "captured", "no win when the last piece went")
    local blocked = Position({ [1] = "b", [10] = "b", [5] = "w" }, "w")
    result = checkers.Result(blocked)
    Check(result and result.winner == 1 and result.reason == "blocked", "no win for a blocked side")
end)

Test("draws: forty moves without progress, and repetition", function()
    local slow = Position({ [1] = "B", [32] = "W" }, "w", 79)
    checkers.Apply(slow, 2, "32-27")
    Check(checkers.Result(slow) and checkers.Result(slow).reason == "progress", "no forty-move draw")
    local state = Position({ [1] = "B", [32] = "W" }, "w")
    for _ = 1, 2 do
        for _, move in ipairs({ { 2, "32-27" }, { 1, "1-6" }, { 2, "27-32" }, { 1, "6-1" } }) do
            if not checkers.Result(state) then checkers.Apply(state, move[1], move[2]) end
        end
    end
    Check(checkers.Result(state) and checkers.Result(state).reason == "repetition", "no repetition draw")
end)

Test("save, load and archive round trips", function()
    local state = checkers.New(2, 2)
    for _, move in ipairs({ "11-15", "23-19", "9-14", "22-17" }) do
        checkers.Apply(state, checkers.Turn(state), move)
    end
    local copy = checkers.Load(checkers.Save(state))
    Check(copy and checkers.Save(copy) == checkers.Save(state), "save round trip")
    Check(not checkers.Save(state):find(":"), "save would break a message")
    local restored = checkers.Restore(checkers.Archive(state))
    Check(restored and checkers.Save(restored) == checkers.Save(state) and #restored.moves == 4, "archive round trip")
    Check(not checkers.Load("nonsense") and not checkers.Restore("1 99-1"), "junk accepted")
end)

Test("only the player to move can move", function()
    local state = checkers.New(2, 1)
    Check(checkers.Legal(state, 1, "11-15") and not checkers.Legal(state, 2, "11-15"), "turns")
end)

Test("computer: takes the jump, finishes it, and plays only legal moves", function()
    math.randomseed(5)
    local state = Position({ [1] = "b", [14] = "b", [18] = "w", [27] = "w", [30] = "w" })
    Check(checkers.Bot(state, 1, "easy") == "14x23x32", "didn't take the double jump")
    for _, levels in ipairs({ { "easy", "normal" }, { "normal", "easy" } }) do
        local game = checkers.New(2, 1)
        local plies = 0
        while checkers.Turn(game) and plies < 200 do
            local seat = checkers.Turn(game)
            local before = checkers.Save(game)
            local move = checkers.Bot(game, seat, levels[seat])
            Check(checkers.Save(game) == before, "the search changed the board")
            Check(checkers.Legal(game, seat, move), "illegal move " .. tostring(move))
            checkers.Apply(game, seat, move)
            plies = plies + 1
        end
    end
end)

Test("computer: Normal beats Easy", function()
    math.randomseed(9)
    local wins = 0
    for game = 1, 2 do
        local state = checkers.New(2, game)
        local plies = 0
        while checkers.Turn(state) and plies < 300 do
            local seat = checkers.Turn(state)
            checkers.Apply(state, seat, checkers.Bot(state, seat, seat == 1 and "normal" or "easy"))
            plies = plies + 1
        end
        local result = checkers.Result(state)
        if result and result.winner == 1 then wins = wins + 1 end
    end
    Check(wins == 2, "Normal won only " .. wins .. " of 2")
end)

Test("computer: takes a draw only when behind or in an even, bare ending", function()
    local start = checkers.New(2, 1)
    Check(not checkers.BotAcceptsDraw(start, 2, "normal"), "took a draw at the start")
    local behind = Position({ [1] = "b", [32] = "W", [31] = "W", [30] = "W" })
    Check(checkers.BotAcceptsDraw(behind, 1, "hard"), "refused while far behind")
    local even = Position({ [1] = "B", [32] = "W" })
    Check(checkers.BotAcceptsDraw(even, 1, "normal"), "refused a king-against-king draw")
end)

print(string.format("\n%d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
