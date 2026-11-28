-- Chess rules tests. Run from the addon folder: texlua tests/chess-test.lua
-- Perft counts are the standard published values (chessprogramming.org "Perft Results").

local ROOT = (arg and arg[0] and arg[0]:match("^(.-)tests[/\\]")) or ""
local ns = {}
for _, file in ipairs({ "Games.lua", "games/Chess.lua", "games/ChessBot.lua" }) do
    assert(loadfile(ROOT .. file))("MaliGuildGames", ns)
end
local chess = ns.games.chess
local quick = arg and arg[1] == "quick"

local passed, failed = 0, 0
local function Test(name, fn)
    local started = os.clock()
    local ok, err = pcall(fn)
    local took = string.format(" (%.1f s)", os.clock() - started)
    if ok then
        passed = passed + 1
        print("ok    " .. name .. took)
    else
        failed = failed + 1
        print("FAIL  " .. name .. "\n      " .. tostring(err))
    end
end

local function Check(condition, message)
    if not condition then error(message, 2) end
end

local PERFT = {
    { "start position", "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1", { 20, 400, 8902, 197281 } },
    { "Kiwipete", "r3k2r/p1ppqpb1/bn2pnp1/3PN3/1p2P3/2N2Q1p/PPPBBPPP/R3K2R w KQkq - 0 1", { 48, 2039, 97862 } },
    { "position 3", "8/2p5/3p4/KP5r/1R3p1k/8/4P1P1/8 w - - 0 1", { 14, 191, 2812, 43238 } },
    { "position 4", "r3k2r/Pppp1ppp/1b3nbN/nP6/BBP1P3/q4N2/Pp1P2PP/R2Q1RK1 w kq - 0 1", { 6, 264, 9467 } },
    { "position 4 mirrored", "r2q1rk1/pP1p2pp/Q4n2/bbp1p3/Np6/1B3NBn/pPPP1PPP/R3K2R b KQ - 0 1", { 6, 264, 9467 } },
    { "position 5", "rnbq1k1r/pp1Pbppp/2p5/8/2B5/8/PPP1NnPP/RNBQK2R w KQ - 1 8", { 44, 1486, 62379 } },
    { "position 6", "r4rk1/1pp1qppp/p1np1n2/2b1p1B1/2B1P1b1/P1NP1N2/1PP1QPPP/R4RK1 w - - 0 10", { 46, 2079, 89890 } },
}

for _, case in ipairs(PERFT) do
    Test("perft: " .. case[1], function()
        local state = assert(chess.FromFen(case[2]), "bad FEN")
        for depth, expected in ipairs(case[3]) do
            if quick and depth > 3 then break end
            local got = chess.Perft(state, depth)
            Check(got == expected, string.format("depth %d: got %d, expected %d", depth, got, expected))
        end
        Check(chess.Fen(state) == case[2], "perft left the position changed")
    end)
end

-- Plays UCI moves from a FEN (or the start), alternating seats as the rules say.
local function Play(moves, fen, first)
    local state = fen and chess.Load(fen .. " " .. (first or 1)) or chess.New(2, first or 1)
    for uci in moves:gmatch("%S+") do
        local seat = chess.Turn(state)
        Check(seat and chess.Legal(state, seat, uci), "illegal move " .. uci .. " in " .. chess.Fen(state))
        chess.Apply(state, seat, uci)
    end
    return state
end

local function Has(state, uci)
    for _, m in ipairs(chess.LegalMoves(state)) do
        if chess.Uci(m) == uci then return true end
    end
    return false
end

Test("castling both ways, and the notation", function()
    local state = Play("", "r3k2r/8/8/8/8/8/8/R3K2R w KQkq - 0 1")
    Check(Has(state, "e1g1") and Has(state, "e1c1"), "castling missing")
    chess.Apply(state, 1, "e1g1")
    Check(state.sans[1] == "O-O", "san " .. state.sans[1])
    Check(chess.PieceAt(state, 5, 0) == "R" and chess.PieceAt(state, 6, 0) == "K", "rook didn't move")
    chess.Apply(state, 2, "e8c8")
    Check(state.sans[2] == "O-O-O", "san " .. state.sans[2])
    Check(chess.PieceAt(state, 3, 7) == "r" and chess.PieceAt(state, 2, 7) == "k", "rook didn't move")
end)

Test("no castling out of, through or into check, or after moving", function()
    Check(not Has(Play("", "r3k2r/8/8/8/4r3/8/8/R3K2R w KQkq - 0 1"), "e1g1"), "castled out of check")
    Check(not Has(Play("", "r3k2r/8/8/8/5r2/8/8/R3K2R w KQkq - 0 1"), "e1g1"), "castled through check")
    Check(not Has(Play("", "r3k2r/8/8/8/6r1/8/8/R3K2R w KQkq - 0 1"), "e1g1"), "castled into check")
    Check(Has(Play("", "r3k2r/8/8/8/1r6/8/8/R3K2R w KQkq - 0 1"), "e1c1"), "b1 attacked shouldn't stop long castling")
    local state = Play("h1h2 a8a7 h2h1 a7a8", "r3k2r/8/8/8/8/8/8/R3K2R w KQkq - 0 1")
    Check(not Has(state, "e1g1") and Has(state, "e1c1"), "rook move didn't cost the right")
    Check(chess.Fen(state):find(" Qk ", 1, true), "rights " .. chess.Fen(state))
end)

Test("capturing a rook on its corner removes that castling right", function()
    local state = Play("b2h8", "r3k2r/8/8/8/8/8/1B6/R3K2R w KQkq - 0 1")
    Check(chess.Fen(state):find(" KQq ", 1, true), "rights " .. chess.Fen(state))
end)

Test("en passant, only on the very next move", function()
    local state = Play("e2e4 a7a6 e4e5 d7d5")
    Check(Has(state, "e5d6"), "en passant missing")
    chess.Apply(state, 1, "e5d6")
    Check(state.sans[#state.sans] == "exd6", "san " .. state.sans[#state.sans])
    Check(chess.PieceAt(state, 3, 4) == nil, "captured pawn still there")
    local late = Play("e2e4 a7a6 e4e5 d7d5 a2a3 a6a5")
    Check(not Has(late, "e5d6"), "en passant a move late")
end)

Test("en passant that would expose the king is illegal", function()
    local state = Play("", "8/8/8/KPp4r/8/8/8/7k w - c6 0 2")
    Check(not Has(state, "b5c6"), "pinned en passant allowed")
end)

Test("promotion offers four pieces and notation shows them", function()
    local state = Play("", "4k3/1P6/8/8/8/8/8/4K3 w - - 0 1")
    for _, p in ipairs({ "q", "r", "b", "n" }) do
        Check(Has(state, "b7b8" .. p), "missing promotion to " .. p)
    end
    Check(not Has(state, "b7b8"), "promotion without a piece allowed")
    chess.Apply(state, 1, "b7b8q")
    Check(state.sans[1] == "b8=Q+", "san " .. state.sans[1])
    Check(chess.PieceAt(state, 1, 7) == "Q", "no queen")
end)

Test("disambiguation in notation", function()
    local state = Play("", "4k3/8/8/8/8/8/8/1N1NK3 w - - 0 1")
    chess.Apply(state, 1, "b1c3")
    Check(state.sans[1] == "Nbc3", "san " .. state.sans[1])
    state = Play("", "4k3/8/8/8/R7/8/8/R3K3 w - - 0 1")
    chess.Apply(state, 1, "a1a2")
    Check(state.sans[1] == "R1a2", "san " .. state.sans[1])
end)

Test("checkmate: fool's mate", function()
    local state = Play("f2f3 e7e5 g2g4 d8h4")
    Check(state.sans[4] == "Qh4#", "san " .. state.sans[4])
    local result = chess.Result(state)
    Check(result and result.winner == 2 and result.reason == "checkmate", "no checkmate")
    Check(chess.Turn(state) == nil, "game not over")
end)

Test("stalemate", function()
    local state = Play("c6b6", "k7/8/2Q5/8/8/8/8/K7 w - - 0 1")
    local result = chess.Result(state)
    Check(result and result.draw and result.reason == "stalemate", "no stalemate")
end)

Test("insufficient material", function()
    Check(chess.Result(Play("", "4k3/8/8/8/8/8/8/4K3 w - - 0 1")).reason == "material", "K v K")
    Check(chess.Result(Play("", "4k3/8/8/8/8/8/8/2B1K3 w - - 0 1")).reason == "material", "K+B v K")
    Check(chess.Result(Play("", "4k3/8/8/8/8/8/8/2N1K3 w - - 0 1")).reason == "material", "K+N v K")
    local same = chess.Result(Play("", "5b1k/8/8/8/8/8/8/2B1K3 w - - 0 1"))
    Check(same and same.reason == "material", "same-color bishops (c1 and f8 are both dark)")
    Check(not chess.Result(Play("", "2b1k3/8/8/8/8/8/8/2B1K3 w - - 0 1")), "opposite-color bishops can still mate")
    Check(not chess.Result(Play("", "4k3/8/8/8/8/8/8/1NN1K3 w - - 0 1")), "two knights still play on")
    Check(not chess.Result(Play("", "4k3/8/8/8/8/8/4P3/4K3 w - - 0 1")), "a pawn can still mate")
end)

Test("threefold repetition", function()
    local state = Play("g1f3 g8f6 f3g1 f6g8 g1f3 g8f6 f3g1")
    Check(not chess.Result(state), "drawn too early")
    chess.Apply(state, 2, "f6g8")
    local result = chess.Result(state)
    Check(result and result.reason == "repetition", "no repetition draw")
end)

Test("fifty-move rule", function()
    local state = Play("", "4k3/8/8/8/8/8/8/R3K3 w - - 99 80")
    Check(not chess.Result(state), "drawn early")
    chess.Apply(state, 1, "a1a2")
    Check(chess.Result(state).reason == "fifty", "no fifty-move draw")
    local reset = Play("e2e3", "4k3/8/8/8/8/8/4P3/R3K3 w - - 99 80")
    Check(not chess.Result(reset), "a pawn move should reset the count")
end)

Test("FEN, save and archive round trips", function()
    local state = Play("e2e4 c7c5 g1f3 d7d6 d2d4 c5d4 f3d4 g8f6 b1c3 a7a6")
    Check(chess.Fen(state) == "rnbqkb1r/1p2pppp/p2p1n2/8/3NP3/2N5/PPP2PPP/R1BQKB1R w KQkq - 0 6", chess.Fen(state))
    local copy = chess.Load(chess.Save(state))
    Check(copy and chess.Fen(copy) == chess.Fen(state), "save round trip")
    local restored = chess.Restore(chess.Archive(state))
    Check(restored and chess.Fen(restored) == chess.Fen(state), "archive round trip")
    Check(table.concat(restored.sans, " ") == table.concat(state.sans, " "), "notation lost")
    Check(chess.Load("nonsense") == nil and chess.Load("8/8/8/8/8/8/8/8 w - - 0 1 1") == nil, "bad save accepted")
    Check(chess.Restore("1 e2e5") == nil, "illegal archive accepted")
end)

Test("seats and colors: the first player is white", function()
    local state = chess.New(2, 2)
    Check(chess.Turn(state) == 2 and chess.SideOf(state, 2) == "w" and chess.SideOf(state, 1) == "b", "colors wrong")
    Check(not chess.Legal(state, 1, "e7e5"), "black moved first")
end)

Test("captured pieces are tracked", function()
    local state = Play("e2e4 d7d5 e4d5 d8d5")
    Check(table.concat(state.captured.w) == "p" and table.concat(state.captured.b) == "P", "captures wrong")
end)

-- The computer player

local function BotMove(fen, level)
    local state = chess.Load(fen .. " 1")
    local before = chess.Fen(state)
    local move = chess.Bot(state, chess.Turn(state), level)
    Check(chess.Fen(state) == before, "the search left the position changed")
    return move
end

Test("computer: finds a mate in one at every level but Easy", function()
    for _, level in ipairs({ "normal", "hard" }) do
        local move = BotMove("6k1/5ppp/8/8/8/8/8/R5K1 w - - 0 1", level)
        Check(move == "a1a8", level .. " played " .. tostring(move))
        move = BotMove("r5k1/8/8/8/8/8/5PPP/6K1 b - - 0 1", level)
        Check(move == "a8a1", level .. " as black played " .. tostring(move))
    end
end)

Test("computer: takes a free queen and doesn't grab a defended pawn with it", function()
    Check(BotMove("4k3/8/8/3q4/8/8/8/3RK3 w - - 0 1", "normal") == "d1d5", "left the queen")
    local move = BotMove("4k3/2p5/3p4/8/8/8/8/3QK3 w - - 0 1", "normal")
    Check(move ~= "d1d6", "took the defended pawn with the queen")
end)

Test("computer: gets its own king out of check and promotes", function()
    local move = BotMove("4k3/8/8/8/8/8/3r4/4K3 w - - 0 1", "normal")
    local state = chess.Load("4k3/8/8/8/8/8/3r4/4K3 w - - 0 1 1")
    Check(chess.Legal(state, 1, move), "illegal reply to check: " .. tostring(move))
    Check(move == "e1d2", "didn't take the hanging rook: " .. tostring(move))
    Check(BotMove("8/P6k/8/8/8/8/8/K7 w - - 0 1", "normal") == "a7a8q", "didn't promote to a queen")
end)

Test("computer: every level plays only legal moves through whole games", function()
    math.randomseed(7)
    for _, pair in ipairs({ { "easy", "normal" }, { "normal", "easy" } }) do
        local state = chess.New(2, 1)
        local plies = 0
        while chess.Turn(state) and plies < 60 do
            local seat = chess.Turn(state)
            local move = chess.Bot(state, seat, pair[seat])
            Check(move and chess.Legal(state, seat, move), "illegal move " .. tostring(move) .. " in " .. chess.Fen(state))
            chess.Apply(state, seat, move)
            plies = plies + 1
        end
    end
end)

Test("computer: Hard stops on time", function()
    local state = chess.Load("r1bqkb1r/pppp1ppp/2n2n2/4p3/2B1P3/5N2/PPPP1PPP/RNBQK2R w KQkq - 4 4 1")
    local start = os.clock()
    local move = chess.Bot(state, 1, "hard")
    Check(chess.Legal(state, 1, move), "illegal move " .. tostring(move))
    Check(os.clock() - start < 4, "took " .. (os.clock() - start) .. " s")
end)

Test("computer: takes a draw only when it's losing or the ending is level", function()
    local even = chess.New(2, 1)
    Check(not chess.BotAcceptsDraw(even, 2, "normal"), "took a draw at the start")
    Check(not chess.BotAcceptsDraw(even, 2, "hard"), "Hard took a draw at the start")
    Check(chess.BotAcceptsDraw(even, 2, "easy"), "Easy refused a draw at the start")
    local losing = chess.Load("4k3/8/8/8/8/8/8/QQQ1K3 b - - 0 1 1")
    Check(chess.BotAcceptsDraw(losing, 2, "hard"), "black down three queens refused a draw")
    Check(not chess.BotAcceptsDraw(losing, 1, "easy"), "white up three queens took a draw")
    local ending = chess.Load("4k3/pp6/8/8/8/8/PP6/4K3 w - - 0 1 1")
    Check(chess.BotAcceptsDraw(ending, 2, "normal"), "refused a level pawn ending")
    -- Mid-trade, the position as it stands is misleading: white just took a knight that will be retaken.
    local trade = chess.Load("r1bqkb1r/pppp1ppp/2N2n2/4p3/4P3/8/PPPP1PPP/RNBQKB1R b KQkq - 0 4 1")
    Check(not chess.BotAcceptsDraw(trade, 2, "normal"), "took a draw mid-trade")
end)

print(string.format("\n%d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
