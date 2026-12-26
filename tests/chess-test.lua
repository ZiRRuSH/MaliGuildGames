-- Chess rules tests. Run from the addon folder: texlua tests/chess-test.lua
-- Perft counts are the standard published values (chessprogramming.org "Perft Results").

local ROOT = (arg and arg[0] and arg[0]:match("^(.-)tests[/\\]")) or ""
local ns = {}
for _, file in ipairs({ "Games.lua", "games/Chess.lua", "games/ChessBot.lua", "games/ChessLessons.lua",
    "games/ChessPuzzles.lua", "games/ChessTeacher.lua" }) do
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

-- The chess school ------------------------------------------------------------------------

local teacher, lessons = ns.chessTeacher, ns.chessLessons

-- A square name on the board, or nil.
local function SquareName(text)
    return type(text) == "string" and text:match("^[a-h][1-8]$") ~= nil
end

-- Takes every piece of the other side with stay moves, one capture at a time, by searching
-- for the nearest capture. Fails if a piece can't be reached.
local function Hunt(state)
    local side = state.side
    for _ = 1, 16 do
        if teacher.Cleared(state, side) then return true end
        local seen, queue, found = { [chess.Fen(state)] = true }, { { fen = chess.Fen(state), path = {} } }, nil
        while #queue > 0 and not found do
            local node = table.remove(queue, 1)
            local here = chess.Lesson(node.fen)
            for _, m in ipairs(chess.LegalMoves(here)) do
                local uci = chess.Uci(m)
                local path = { table.unpack(node.path) }
                path[#path + 1] = uci
                if here.board[m.to] ~= "." then
                    found = path
                    break
                end
                local next = chess.Lesson(node.fen)
                chess.LessonMove(next, uci, true)
                local key = chess.Fen(next)
                if not seen[key] and #path < 8 then
                    seen[key] = true
                    queue[#queue + 1] = { fen = key, path = path }
                end
            end
        end
        if not found then return false end
        for _, uci in ipairs(found) do chess.LessonMove(state, uci, true) end
    end
    return teacher.Cleared(state, side)
end

-- Plays a lesson the right way through, checking every step can be done as written.
local function Walk(lesson)
    local state
    for index, step in ipairs(teacher.Steps(lesson)) do
        local where = lesson.id .. " step " .. index
        state = teacher.Position(step, state)
        Check(state, where .. ": no position")
        if step.pre then
            Check(chess.LessonMove(state, step.pre), where .. ": Kibitz's first move " .. step.pre .. " isn't legal")
        end
        Check(not step.side or state.side == step.side, where .. ": it isn't the student's move")
        Check(index == 1 or not (step.fen or step.moves) or step.lead, where .. ": a new position with no lead-in line")
        for _, mark in ipairs(teacher.Marks(step.mark)) do Check(SquareName(mark[1]), where .. ": bad mark") end
        for _, mark in ipairs(teacher.Marks(step.ring)) do Check(SquareName(mark[1]), where .. ": bad ring") end
        for _, arrow in ipairs(teacher.Arrows(step.arrows)) do
            local squares = arrow[1]
            Check(#squares == 2 or #squares == 3, where .. ": an arrow needs two squares, or three for a knight")
            for _, sq in ipairs(squares) do Check(SquareName(sq), where .. ": bad arrow square") end
            if #squares == 3 then
                local function Leg(from, to)
                    return to:byte(1) - from:byte(1), to:byte(2) - from:byte(2)
                end
                local f1, r1 = Leg(squares[1], squares[2])
                local f2, r2 = Leg(squares[2], squares[3])
                local long = (math.abs(f1) == 2 and r1 == 0) or (f1 == 0 and math.abs(r1) == 2)
                local short = (math.abs(f2) == 1 and r2 == 0) or (f2 == 0 and math.abs(r2) == 1)
                Check(long and short and (f1 == 0) ~= (f2 == 0), where .. ": a knight's arrow goes two squares, then one to the side: "
                    .. table.concat(squares, "-"))
            end
        end
        -- Kibitz's words match the board: what he calls highlighted, outlined, an arrow or the
        -- dots is there to see.
        local words = table.concat(type(step.say) == "table" and step.say or { step.say or "" }, " ") .. " "
            .. (step.turn or "") .. " " .. (step.hint or "")
        words = words:lower()
        local shown = teacher.Teach(step, state)
        local seen = {
            highlight = #shown.squares > 0, outline = #shown.outlines > 0, arrow = #shown.arrows > 0,
            dot = step.pick ~= nil or step.kind == "hunt" or words:find("dots appear") ~= nil,
        }
        for word, ok in pairs(seen) do
            Check(not words:find(word) or ok, where .. ": Kibitz mentions something " .. word .. "ed that isn't on the board")
        end
        for _, word in ipairs({ "lit up", "light it", "glow", "gold", "shaded", "tinted" }) do
            Check(not words:find(word), where .. ": says \"" .. word .. "\", not one of the board's words")
        end
        if step.pick or step.kind == "hunt" then
            local name = teacher.Pick(step, state)
            local piece = name and state.board[chess.Parse(name)]
            Check(piece and piece ~= "." and chess.Owner(piece) == state.side, where .. ": nothing of yours to pick up")
        end
        Check(type(step.task) == "string" and #step.task <= 30, where .. ": no task, or one too long for the panel")
        Check(type(step.turn) == "string" and step.turn:match("^%u") and step.turn:match("[.!?]$"),
            where .. ": no instruction, or one that isn't a sentence")
        local kind = step.kind or "move"
        if kind == "square" then
            Check(SquareName(step.want), where .. ": a square step needs a square")
        elseif kind == "hunt" then
            Check(Hunt(state), where .. ": the pieces can't all be taken")
        elseif kind == "mate" or kind == "game" then
            Check(#chess.LegalMoves(state) > 0 and not state.result, where .. ": nothing to play")
        else
            local stay = teacher.Stays(state, step)
            local right
            for _, m in ipairs(chess.LegalMoves(state)) do
                local uci = chess.Uci(m)
                local ok = teacher.Judge(state, step, uci)
                if ok and (type(step.want) ~= "string" or step.want == "*" or step.want == "mate" or step.want == "develop"
                    or step.want:match("^safe:") or uci:sub(1, #step.want) == step.want) then
                    right = right or uci
                end
            end
            Check(right, where .. ": no legal move does what it wants (" .. tostring(type(step.want) == "table" and step.want[1] or step.want) .. ")")
            for move in pairs(step.why or {}) do
                local legal = false
                for _, m in ipairs(chess.LegalMoves(state)) do legal = legal or chess.Uci(m):sub(1, 4) == move end
                Check(legal, where .. ": a 'why' for a move that isn't legal: " .. move)
                Check(not teacher.Judge(state, step, move), where .. ": a 'why' for a right move: " .. move)
            end
            if type(step.want) == "table" then
                -- Every choice from a piece that's here is legal; a choice from an empty square
                -- belongs to another way through the lesson (Qh5 or Qf3, then Qxf7 from either).
                for _, uci in ipairs(step.want) do
                    local piece = state.board[chess.Parse(uci:sub(1, 2))]
                    if piece ~= "." and chess.Owner(piece) == state.side then
                        local legal = false
                        for _, m in ipairs(chess.LegalMoves(state)) do legal = legal or chess.Uci(m):sub(1, 4) == uci end
                        Check(legal, where .. ": a wanted move isn't legal: " .. uci)
                    end
                end
            end
            chess.LessonMove(state, right, stay)
            if step.want == "mate" then
                Check(state.result and state.result.reason == "checkmate", where .. ": the mate isn't a mate")
            end
            local reply = teacher.Reply(step, right)
            if reply == "bot" then
                reply = chess.Bot(chess.Lesson(chess.Fen(state)), nil, "normal")
            end
            if reply then
                Check(chess.LessonMove(state, reply), where .. ": Kibitz's answer " .. reply .. " isn't legal")
            end
        end
    end
end

Test("school: 39 lessons in four parts, in order, each with an intro and steps, then graduation", function()
    Check(#lessons.list == 39 and lessons.graduation.steps[1].game == "graduation", "lessons: " .. #lessons.list)
    local counts, seen, part = {}, {}, 1
    for _, lesson in ipairs(lessons.list) do
        Check(lesson.part >= part, lesson.id .. " is out of part order")
        part = lesson.part
        counts[part] = (counts[part] or 0) + 1
        Check(not seen[lesson.id], "two lessons called " .. lesson.id)
        seen[lesson.id] = true
        Check(#lesson.intro >= 2 and #lesson.steps >= 1 and lesson.name and lesson.title, lesson.id .. " is missing parts")
        Check(lesson.part ~= 3 or (lesson.outro and #lesson.outro >= 2), lesson.id .. ": an opening with no word on where to go from there")
        if lesson.part == 3 then
            -- Kibitz plays the whole line through before and after: every move of the lesson.
            local line, moves = teacher.Line(lesson), 0
            for _, step in ipairs(lesson.steps) do
                moves = moves + (step.pre and 1 or 0) + 1 + (step.reply and 1 or 0)
            end
            local played = 0
            for _, segment in ipairs(line) do played = played + #segment.moves end
            Check(lesson.watch and #lesson.watch == #line and played == moves,
                lesson.id .. ": the line to watch doesn't play every move (" .. played .. " of " .. moves .. ")")
        end
    end
    Check(counts[1] == 13 and counts[2] == 7 and counts[3] == 9 and counts[4] == 10,
        "lessons per part: " .. table.concat({ counts[1], counts[2], counts[3], counts[4] }, ", "))
end)

Test("school: every lesson plays through as written", function()
    for _, lesson in ipairs(lessons.list) do Walk(lesson) end
    Walk(lessons.graduation)
end)

Test("school: a wrong move gets Kibitz's reason, and two misses show the answer", function()
    local fourmove
    for _, lesson in ipairs(lessons.list) do if lesson.id == "fourmove" then fourmove = lesson end end
    local steps = teacher.Steps(fourmove)
    local state = teacher.Position(steps[1])
    chess.LessonMove(state, "e2e4") chess.LessonMove(state, "e7e5")
    chess.LessonMove(state, "f1c4") chess.LessonMove(state, "b8c6")
    chess.LessonMove(state, "d1h5") chess.LessonMove(state, "g8f6")
    local ok, why = teacher.Judge(state, steps[4], "c4f7")
    Check(not ok and why and why:find("e7"), "Bxf7 wasn't explained: " .. tostring(why))
    Check(teacher.Judge(state, steps[4], "h5f7"), "Qxf7 wasn't right")
    Check(teacher.Answer(state, steps[4]) == "h5f7", "the answer isn't Qxf7")
    local mate = teacher.Position({ fen = "7k/8/5K2/8/8/8/8/6Q1 w - - 0 1" })
    ok, why = teacher.Judge(mate, { want = "mate" }, "g1g6")
    Check(not ok and why and why:find("stalemate"), "a stalemate wasn't called one: " .. tostring(why))
    Check(teacher.Answer(mate, { want = "mate" }) == "g1g7", "the mate shown isn't Qg7")
end)

Test("school: Kibitz says moves in words, and a knight's arrow bends", function()
    local state = chess.Lesson("rnbqkbnr/pppppppp/8/8/4P3/8/PPPP1PPP/RNBQKBNR b KQkq - 0 1")
    Check(teacher.Words(state, "g8f6") == "knight to f6", teacher.Words(state, "g8f6"))
    local castle = chess.Lesson("4k3/8/8/8/8/8/8/4K2R w K - 0 1")
    Check(teacher.Words(castle, "e1g1") == "castles kingside", teacher.Words(castle, "e1g1"))
    local promote = chess.Lesson("8/1k3P2/8/8/8/8/8/K7 w - - 0 1")
    Check(teacher.Words(promote, "f7f8q") == "pawn to f8, and it becomes a queen", teacher.Words(promote, "f7f8q"))
    Check(teacher.Answer(promote, { want = "f7f8q" }) == "f7f8q" and teacher.Answer(promote, { want = "mate" }) == nil,
        "a promotion's answer lost its piece")
    local arrow = teacher.MoveArrow("g1f3")
    Check(#arrow[1] == 3 and arrow[1][2] == "g3", "the knight's L doesn't turn at g3: " .. table.concat(arrow[1], " "))
end)

Test("school: Pawn Wars ends on the far rank or with no move, and Kibitz plays legal moves", function()
    local state = chess.Lesson("8/pppppppp/8/8/8/8/PPPPPPPP/8 w - - 0 1")
    for _ = 1, 200 do
        if teacher.PawnWarsWinner(state) then break end
        local uci
        if state.side == "w" then
            local moves = chess.LegalMoves(state)
            uci = chess.Uci(moves[math.random(#moves)])
        else
            uci = teacher.PawnWarsMove(state)
        end
        Check(chess.LessonMove(state, uci), "an illegal Pawn Wars move: " .. uci)
    end
    Check(teacher.PawnWarsWinner(state), "the game never ended")
    local won = chess.Lesson("8/4P3/8/8/8/8/8/1p6 w - - 0 1")
    chess.LessonMove(won, "e7e8q")
    Check(teacher.PawnWarsWinner(won) == "w", "a pawn on the last rank didn't win")
    local stuck = chess.Lesson("8/8/8/8/8/p7/P7/8 w - - 0 1")
    Check(teacher.PawnWarsWinner(stuck) == "b", "having no move didn't lose")
end)

-- Mates in one: the moves that mate.
local function Mates(state)
    local list = {}
    for _, m in ipairs(chess.LegalMoves(state)) do
        local after = chess.Lesson(chess.Fen(state))
        chess.LessonMove(after, chess.Uci(m))
        if after.result and after.result.reason == "checkmate" then list[#list + 1] = chess.Uci(m) end
    end
    return list
end

-- Whether the side to move mates within n moves whatever the answers (n of 3 is slow here, so
-- only a few are checked that deep).
local Forced
local function AnswersLose(state, n)
    local replies = chess.LegalMoves(state)
    if #replies == 0 then return state.result and state.result.reason == "checkmate" end
    if n == 0 then return false end
    for _, r in ipairs(replies) do
        local next = chess.Lesson(chess.Fen(state))
        chess.LessonMove(next, chess.Uci(r))
        if not Forced(next, n) then return false end
    end
    return true
end
function Forced(state, n)
    if n == 1 then return #Mates(state) > 0 end
    for _, m in ipairs(chess.LegalMoves(state)) do
        local after = chess.Lesson(chess.Fen(state))
        chess.LessonMove(after, chess.Uci(m))
        if AnswersLose(after, n - 1) then return true end
    end
    return false
end

local function Keys(state, n, stopAt)
    local keys = {}
    for _, m in ipairs(chess.LegalMoves(state)) do
        local after = chess.Lesson(chess.Fen(state))
        chess.LessonMove(after, chess.Uci(m))
        if AnswersLose(after, n - 1) then keys[#keys + 1] = chess.Uci(m) end
        if #keys >= stopAt then break end
    end
    return keys
end

Test("puzzles: 365 a day, 53 Mondays and more besides, every line plays and ends in mate, never a mate in one", function()
    local P = ns.chessPuzzles
    Check(#P.daily == 365 and #P.monday == 53 and #P.extra >= 200, "daily " .. #P.daily .. ", monday " .. #P.monday .. ", extra " .. #P.extra)
    local seen, threes, quiet, total = {}, 0, 0, 0
    local all = {}
    for _, list in ipairs({ P.daily, P.monday, P.extra }) do for _, text in ipairs(list) do all[#all + 1] = text end end
    for _, list in pairs(P.lessons) do for _, text in ipairs(list) do all[#all + 1] = text end end
    for _, text in ipairs(all) do
        local puzzle = teacher.Puzzle(text)
        Check(not seen[puzzle.fen], "a puzzle comes twice: " .. puzzle.fen)
        seen[puzzle.fen] = true
        Check(puzzle.n == 2 or puzzle.n == 3, "not a mate in two or three: " .. text)
        local state = chess.FromFen(puzzle.fen)
        Check(state and not chess.engine.InCheck(state, state.side == "w" and "b" or "w"), "a broken position: " .. puzzle.fen)
        state = chess.Lesson(puzzle.fen)
        Check(#Mates(state) == 0, "there's a mate in one: " .. puzzle.fen)
        local key = puzzle.moves[1]
        local taken = state.board[chess.Parse(key:sub(3, 4))] ~= chess.engine.EMPTY
        local after = chess.Lesson(puzzle.fen)
        chess.LessonMove(after, key)
        local check = chess.engine.InCheck(after, after.side)
        local takeable = false
        for _, m in ipairs(chess.LegalMoves(after)) do
            if chess.Uci(m):sub(3, 4) == key:sub(3, 4) then takeable = true end
        end
        local fits = { sac = takeable, check = check, capture = taken and not check, quiet = not taken and not check }
        Check(teacher.Answer(chess.Lesson(puzzle.fen), teacher.PuzzleSteps(puzzle)[1]) == key, "the answer shown isn't the first move: " .. text)
        Check(fits[puzzle.kind], "the first move isn't a " .. puzzle.kind .. ": " .. text)
        for i, uci in ipairs(puzzle.moves) do
            if i == 3 and puzzle.n == 3 then
                local legal = {}
                for _, m in ipairs(chess.LegalMoves(state)) do legal[chess.Uci(m)] = true end
                local listed = false
                for _, second in ipairs(puzzle.seconds) do
                    Check(legal[second], "a second move that isn't legal: " .. second .. " in " .. puzzle.fen)
                    listed = listed or second == uci
                end
                Check(listed, "the line's second move isn't among the seconds: " .. text)
            end
            Check(chess.LessonMove(state, uci), "an illegal move " .. uci .. " in " .. puzzle.fen)
            if i < #puzzle.moves then Check(not state.result, "over too soon: " .. puzzle.fen) end
        end
        Check(state.result and state.result.reason == "checkmate", "doesn't end in mate: " .. text)
        Check(teacher.KEY_HINTS[puzzle.kind] and teacher.HINTS[puzzle.mate], "no hint for " .. puzzle.hint)
        total = total + 1
        if puzzle.n == 3 then threes = threes + 1 end
        if puzzle.kind ~= "check" then quiet = quiet + 1 end
    end
    for _, text in ipairs(P.monday) do Check(teacher.Puzzle(text).n == 3, "a Monday that isn't a mate in three: " .. text) end
    Check(threes > total / 4, "mates in three: " .. threes .. " of " .. total)
    Check(quiet > total / 2, "puzzles that don't start with a check: " .. quiet .. " of " .. total)
end)

Test("puzzles: only one first move works, checked here for every tenth mate in two and a few in three", function()
    local P = ns.chessPuzzles
    for index = 1, #P.daily, 10 do
        local puzzle = teacher.Puzzle(P.daily[index])
        if puzzle.n == 2 then
            local keys = Keys(chess.Lesson(puzzle.fen), 2, 2)
            Check(#keys == 1 and keys[1] == puzzle.moves[1], "mate-in-two keys " .. table.concat(keys, " ") .. " for " .. puzzle.fen)
        end
    end
    for index = 1, 3 do
        local puzzle = teacher.Puzzle(P.monday[index])
        local state = chess.Lesson(puzzle.fen)
        Check(not Forced(state, 2), "a Monday mate in three has a mate in two: " .. puzzle.fen)
        local after = chess.Lesson(puzzle.fen)
        chess.LessonMove(after, puzzle.moves[1])
        Check(AnswersLose(after, 2), "the first move doesn't mate in three: " .. puzzle.fen)
    end
end)

Test("puzzles: the day is your own calendar day, so the puzzle turns over at your midnight and Monday is your Monday", function()
    local clock
    local realDate, realTime = date, time
    date, time = function(format) return os.date(format, clock) end, os.time
    local function At(day, hour, min)
        clock = os.time({ year = 2026, month = 12, day = day, hour = hour, min = min })
        return teacher.Today()
    end
    local sunday, monday, late = At(20, 23, 59), At(21, 0, 1), At(21, 23, 59)
    date, time = realDate, realTime
    Check(monday == sunday + 1 and late == monday, "the day doesn't turn over at midnight: " .. sunday .. " " .. monday .. " " .. late)
    Check((sunday + 3) % 7 ~= 0 and (monday + 3) % 7 == 0, "December 21, 2026 isn't counted as a Monday")
    Check(teacher.Puzzle(teacher.Daily(monday)).n == 3, "your Monday isn't a mate in three")
end)

Test("puzzles: Mondays are always a mate in three, and nothing repeats within a year", function()
    local seen = {}
    for day = 20000, 20363 do
        local text = teacher.Daily(day)
        local monday = (day + 3) % 7 == 0
        Check(not seen[text], "day " .. day .. " repeats a puzzle")
        seen[text] = true
        Check(not monday or teacher.Puzzle(text).n == 3, "Monday " .. day .. " isn't a mate in three")
    end
    -- 1970-01-05, day 4, was a Monday.
    Check(teacher.Puzzle(teacher.Daily(4)).n == 3 and teacher.Daily(4) == teacher.Daily(4 + 7 * 53), "Mondays don't come round")
    Check(teacher.Daily(20001) == teacher.Daily(20001 + 365) or (20001 + 3) % 7 == 0 or (20001 + 365 + 3) % 7 == 0,
        "the year doesn't come round")
end)

print(string.format("\n%d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
