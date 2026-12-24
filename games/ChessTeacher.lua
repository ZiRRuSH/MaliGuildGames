local _, ns = ...
local chess = ns.games.chess
local E = chess.engine

-- What Kibitz knows, apart from the screen: setting up a lesson's positions, judging a move
-- against what a step wants, his answers, Pawn Wars, and the daily puzzle. The chess school
-- window asks; the tests ask the same questions without it.
local teacher = {}
ns.chessTeacher = teacher

local START = "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1"
local HOMES = { w = { b1 = true, g1 = true, c1 = true, f1 = true }, b = { b8 = true, g8 = true, c8 = true, f8 = true } }
local NAMES = { k = "king", q = "queen", r = "rook", b = "bishop", n = "knight", p = "pawn" }
teacher.NAMES = NAMES

local function Other(side)
    return side == "w" and "b" or "w"
end

-- Board marks ----------------------------------------------------------------------------

-- "e4:move d5:attack" as { { "e4", "move" }, { "d5", "attack" } }.
function teacher.Marks(text)
    local marks = {}
    for square, role in tostring(text or ""):gmatch("(%a%d):(%a+)") do
        marks[#marks + 1] = { square, role }
    end
    return marks
end

-- "c4-f7:defend g1-g3-f3:move" as { { { "c4", "f7" }, "defend" }, ... }.
function teacher.Arrows(text)
    local arrows = {}
    for path, role in tostring(text or ""):gmatch("([%a%d%-]+):(%a+)") do
        local squares = {}
        for square in path:gmatch("%a%d") do squares[#squares + 1] = square end
        arrows[#arrows + 1] = { squares, role }
    end
    return arrows
end

-- Everything a step colours on the board. An arrow for the wanted move also rings the square
-- it goes to: red where there's a piece to take.
function teacher.Teach(step, state)
    local teach = { squares = teacher.Marks(step.mark), outlines = teacher.Marks(step.ring), arrows = {} }
    -- A move arrow starts at the piece that moves, so where a step allows for more than one
    -- line, only the one on the board shows.
    for _, arrow in ipairs(teacher.Arrows(step.arrows)) do
        local there = state and state.board[chess.Parse(arrow[1][1])]
        if arrow[2] ~= "move" or not state or (there and there ~= ".") then teach.arrows[#teach.arrows + 1] = arrow end
    end
    local wants = type(step.want) == "table" and step.want or { step.want }
    local ringed = {}
    for _, mark in ipairs(teach.outlines) do ringed[mark[1]] = true end
    for _, arrow in ipairs(teach.arrows) do
        local from, to = arrow[1][1], arrow[1][#arrow[1]]
        for _, want in ipairs(wants) do
            if type(want) == "string" and want:sub(1, 2) == from and want:sub(3, 4) == to and not ringed[to] then
                local there = state and state.board[chess.Parse(to)]
                ringed[to] = true
                teach.outlines[#teach.outlines + 1] = { to, there and there ~= "." and "attack" or "move" }
            end
        end
    end
    return teach
end

-- The piece a step picks up for you, so its moves show: the square it names, the one every
-- wanted move starts from, or in a hunt your only piece.
function teacher.Pick(step, state)
    if step.kind == "hunt" then
        local found
        for sq = 21, 98 do
            local piece = state.board[sq]
            if piece ~= "." and piece ~= "x" and chess.Owner(piece) == state.side then
                if found then return nil end
                found = sq
            end
        end
        return found and chess.Name(found)
    end
    if type(step.pick) == "string" then return step.pick end
    if not step.pick then return nil end
    local from
    for _, want in ipairs(type(step.want) == "table" and step.want or { step.want }) do
        if type(want) ~= "string" or not want:match("^%l%d%l%d") then return nil end
        local piece = state.board[chess.Parse(want:sub(1, 2))]
        if piece ~= "." and chess.Owner(piece) == state.side then
            if from and want:sub(1, 2) ~= from then return nil end
            from = want:sub(1, 2)
        end
    end
    return from
end

-- A knight's move as an arrow through its corner: the long leg first.
function teacher.MoveArrow(uci)
    local from, to = uci:sub(1, 2), uci:sub(3, 4)
    local df = to:byte(1) - from:byte(1)
    local dr = to:byte(2) - from:byte(2)
    if (math.abs(df) == 1 and math.abs(dr) == 2) then
        return { { from, from:sub(1, 1) .. to:sub(2, 2), to }, "move" }
    elseif (math.abs(df) == 2 and math.abs(dr) == 1) then
        return { { from, to:sub(1, 1) .. from:sub(2, 2), to }, "move" }
    end
    return { { from, to }, "move" }
end

-- Lessons and positions ----------------------------------------------------------------------

-- A puzzle's hint in two halves: what kind of first move it starts with, then what mates.
local KEY_HINTS = {
    quiet = "The first move isn't a check or a capture: it's a quiet one that leaves no way out.",
    sac = "The first move gives something up on purpose.",
    check = "It starts with a check, but not the first one you'd think of.",
    capture = "It starts with a capture.",
}
local HINTS = {
    backrank = "Look at the back rank: his own pawns keep the king in.",
    smothered = "The last move is a knight check where the king is wrapped up in his own pieces.",
    q = "Your queen gives the mate.", r = "Your rook gives the mate.", b = "A bishop gives the mate.",
    n = "A knight gives the mate.", p = "A pawn gives the mate.", k = "Moving your king opens the mate.",
}
teacher.HINTS, teacher.KEY_HINTS = HINTS, KEY_HINTS
local NUMBERS = { "one", "two", "three" }
teacher.NUMBERS = NUMBERS

-- "fen|moves|hint|seconds" as a table: the line from the first move to the mate, the hint's
-- two halves ("quiet:q"), and for a mate in three every second move that still mates in time.
function teacher.Puzzle(text)
    local fields = {}
    for field in (tostring(text) .. "|"):gmatch("(.-)|") do fields[#fields + 1] = field end
    local list, seconds = {}, {}
    for uci in (fields[2] or ""):gmatch("%S+") do list[#list + 1] = uci end
    for uci in (fields[4] or ""):gmatch("[^,%s]+") do
        if uci ~= "-" then seconds[#seconds + 1] = uci end
    end
    local hint = fields[3] or ""
    local kind, mate = hint:match("^(%a+):(%a+)$")
    return { fen = fields[1], moves = list, hint = hint, kind = kind, mate = mate or hint, seconds = seconds,
        n = math.floor((#list + 1) / 2) }
end

-- The steps a puzzle is played as: the first move, Kibitz's answer, and so on to the mate.
-- In a lesson they end with an instruction like any step; the daily puzzle says what it wants
-- once, when it opens. From the second move on, any move that still mates in time counts;
-- Kibitz answers the line's own move with the line's answer, any other with a fresh one.
function teacher.PuzzleSteps(puzzle, say, inLesson)
    local side = puzzle.fen:match(" ([wb]) ")
    local n, line = puzzle.n, puzzle.moves
    local function Turn(text) return inLesson and text or nil end
    local hint = (KEY_HINTS[puzzle.kind] and (KEY_HINTS[puzzle.kind] .. " ") or "") .. (HINTS[puzzle.mate] or "Look at every check.")
    if n <= 1 then
        return { { fen = puzzle.fen, side = side, want = "mate", lead = say, task = "Checkmate in one", hint = hint,
            turn = Turn("Checkmate me in one move."), good = "Checkmate!" } }
    end
    local steps = {
        { fen = puzzle.fen, side = side, want = line[1], reply = line[2], lead = say, task = "Mate in " .. NUMBERS[n],
          hint = hint .. " Only one first move works, whatever the answer.",
          turn = Turn("Find the first move. Only one works, and checkmate follows" .. (n == 3 and " in three." or ".")) },
    }
    if n == 3 then
        steps[2] = { want = #puzzle.seconds > 0 and puzzle.seconds or { line[3] }, reply = { [line[3]] = line[4], default = "bot" },
            task = "Keep going", hint = "Keep him boxed in: find the move that leaves him no way out next turn.",
            turn = Turn("Now the second move: keep him boxed in.") }
    end
    steps[#steps + 1] = { want = "mate", task = "Checkmate", hint = "Look at every check you have.", turn = Turn("Now finish it: checkmate."),
        good = "Mate in " .. NUMBERS[n] .. "!" }
    return steps
end

-- A lesson's steps, with its puzzle steps filled in from the puzzle set.
function teacher.Steps(lesson)
    local steps = {}
    for _, step in ipairs(lesson.steps) do
        if step.pool then
            local text = ns.chessPuzzles.lessons[step.pool][step.n]
            for _, each in ipairs(teacher.PuzzleSteps(teacher.Puzzle(text), step.say, true)) do steps[#steps + 1] = each end
        else
            steps[#steps + 1] = step
        end
    end
    return steps
end

-- The position a step starts from: its own, or the one the last step ended on.
function teacher.Position(step, previous)
    if step.fen then
        return chess.Lesson(step.fen)
    elseif step.moves then
        local state = chess.Lesson(START)
        for uci in step.moves:gmatch("%S+") do
            assert(chess.LessonMove(state, uci), "a lesson's moves don't play: " .. uci)
        end
        return state
    end
    return previous
end

-- A lesson's whole line, for Kibitz to play through while you watch: a segment for each
-- position the lesson sets up, with the moves played from it (Kibitz's, then the wanted move,
-- the first that's legal, then his answer).
function teacher.Line(lesson)
    local segments, state, segment = {}, nil, nil
    for _, step in ipairs(lesson.steps) do
        if step.fen or step.moves or not state then
            state = teacher.Position(step, nil)
            segment = { fen = chess.Fen(state), side = step.side or state.side, moves = {} }
            segments[#segments + 1] = segment
        end
        local function Play(uci)
            if uci and chess.LessonMove(state, uci) then
                segment.moves[#segment.moves + 1] = uci
                return uci
            end
        end
        Play(step.pre)
        local played
        for _, want in ipairs(type(step.want) == "table" and step.want or { step.want }) do
            played = played or Play(want)
        end
        local reply = played and teacher.Reply(step, played)
        if reply ~= "bot" then Play(reply) end
    end
    return segments
end

-- A copy of everything about a position the board shows, to start a step over from.
function teacher.Snapshot(state)
    local copy = { fen = chess.Fen(state), moves = {}, sans = {}, captured = { w = {}, b = {} }, last = state.last }
    for i, v in ipairs(state.moves) do copy.moves[i] = v end
    for i, v in ipairs(state.sans) do copy.sans[i] = v end
    for side, list in pairs(state.captured) do
        for i, v in ipairs(list) do copy.captured[side][i] = v end
    end
    return copy
end

function teacher.Restore(copy)
    local state = chess.Lesson(copy.fen)
    for i, v in ipairs(copy.moves) do state.moves[i] = v end
    for i, v in ipairs(copy.sans) do state.sans[i] = v end
    for side, list in pairs(copy.captured) do
        for i, v in ipairs(list) do state.captured[side][i] = v end
    end
    state.last = copy.last
    return state
end

-- A side with no king never answers: a lone piece practising, or a hunt.
function teacher.Stays(state, step)
    return step.kind ~= "game" and state.kings[Other(state.side)] == nil
end

-- Judging moves -----------------------------------------------------------------------

local function Play(state, uci, stay)
    local copy = chess.Lesson(chess.Fen(state))
    local m = chess.LessonMove(copy, uci, stay)
    return copy, m
end

-- Whether the piece a move lands can be taken straight back.
function teacher.Safe(state, uci, stay)
    local after, m = Play(state, uci, false)
    if not m then return false end
    if stay then return true end
    for _, reply in ipairs(chess.LegalMoves(after)) do
        if reply.to == m.to then return false end
    end
    return true
end

local function Matches(want, uci)
    return want == uci or (#want == 4 and #uci == 5 and uci:sub(1, 4) == want)
end

-- Whether a legal move is what the step wants, and if not, what Kibitz says about it.
function teacher.Judge(state, step, uci)
    local want = step.want
    local stay = teacher.Stays(state, step)
    local why = step.why and (step.why[uci] or step.why[uci:sub(1, 4)])
    local right
    if want == "*" then
        right = true
    elseif want == "mate" then
        local after = Play(state, uci, stay)
        right = after.result ~= nil and after.result.reason == "checkmate"
        if not right and not why and after.result and after.result.reason == "stalemate" then
            why = "Careful! That's stalemate: no check, but no move either. It's a draw."
        end
    elseif type(want) == "string" and want:match("^safe:") then
        right = uci:sub(1, 2) == want:sub(6, 7) and teacher.Safe(state, uci, stay)
        if uci:sub(1, 2) == want:sub(6, 7) and not right and not why then
            why = "I could take her there. Find a square none of my pieces reach."
        end
    elseif want == "develop" then
        local piece = state.board[chess.Parse(uci:sub(1, 2))]:lower()
        local home = HOMES[state.side][uci:sub(1, 2)]
        right = home and (piece == "n" or piece == "b") and teacher.Safe(state, uci, stay) or false
        if home and (piece == "n" or piece == "b") and not right and not why then
            why = "Out it comes, but I could take it there. Pick a safer square."
        end
    elseif type(want) == "table" then
        right = false
        for _, each in ipairs(want) do right = right or Matches(each, uci) end
    else
        right = Matches(want, uci)
    end
    return right, why
end

-- The move to show after two misses, when there's one to show.
function teacher.Answer(state, step)
    local want = step.want
    if type(want) == "table" then want = want[1] end
    if type(want) == "string" and want:match("^%a%d%a%d") then return want:match("^%a%d%a%d[qrbn]?") end
    for _, m in ipairs(chess.LegalMoves(state)) do
        local uci = chess.Uci(m)
        if want ~= "*" and teacher.Judge(state, step, uci) then return uci end
    end
end

-- Kibitz's set answer to a move, or "bot" when he thinks of one.
function teacher.Reply(step, uci)
    local reply = step.reply
    if type(reply) == "table" then reply = reply[uci] or reply[uci:sub(1, 4)] or reply.default end
    return reply
end

-- Whether every one of the other side's pieces is gone.
function teacher.Cleared(state, side)
    for sq = 21, 98 do
        local piece = state.board[sq]
        if piece ~= E.EMPTY and piece ~= E.OFF and E.Owner(piece) == Other(side) then return false end
    end
    return true
end

-- Kibitz says moves in words: "Nf6" is "knight to f6".
function teacher.Words(state, uci)
    local piece = state.board[chess.Parse(uci:sub(1, 2))]
    if not piece or piece == E.EMPTY then return uci end
    local kind = piece:lower()
    local to = uci:sub(3, 4)
    if kind == "k" and math.abs(to:byte(1) - uci:byte(1)) == 2 then
        return to:sub(1, 1) == "g" and "castles kingside" or "castles queenside"
    end
    local target = state.board[chess.Parse(to)]
    local takes = target ~= E.EMPTY or (kind == "p" and uci:sub(1, 1) ~= to:sub(1, 1))
    local promo = NAMES[uci:sub(5, 5)]
    return NAMES[kind] .. (takes and " takes " or " to ") .. to .. (promo and ", and it becomes a " .. promo or "")
end

-- Pawn Wars ------------------------------------------------------------------------------

-- Over when a pawn reaches the far side, or the side to move has no move: who won, or nil.
function teacher.PawnWarsWinner(state)
    local last = state.moves[#state.moves]
    if last and #last == 5 then
        return Other(state.side)
    end
    if #chess.LegalMoves(state) == 0 then
        return Other(state.side)
    end
end

local function PawnScore(state, side)
    local score, board = 0, state.board
    for sq = 21, 98 do
        local piece = board[sq]
        if piece == "P" or piece == "p" then
            local mine = (piece == "P") == (side == "w")
            local rank = E.RankOf(sq)
            local file = E.FileOf(sq)
            local steps = piece == "P" and rank - 1 or 6 - rank
            local value = 100 + steps * steps * 8
            local passed = true
            for f = file - 1, file + 1 do
                if f >= 0 and f <= 7 then
                    for r = 0, 7 do
                        local ahead = piece == "P" and r > rank or r < rank
                        local other = board[21 + f + r * 10]
                        if ahead and other == (piece == "P" and "p" or "P") then passed = false end
                    end
                end
            end
            if passed then value = value + 30 + steps * 25 end
            score = score + (mine and value or -value)
        end
    end
    return score
end

local WIN = 100000

local function PawnSearch(state, depth)
    local moves = chess.LegalMoves(state)
    if #moves == 0 then return -WIN end
    if depth == 0 then return PawnScore(state, state.side) end
    local best = -WIN * 2
    for _, m in ipairs(moves) do
        if not m.promo or m.promo == "q" then
            local score
            if m.promo then
                score = WIN
            else
                local undo = E.Make(state, m)
                score = -PawnSearch(state, depth - 1)
                E.Unmake(state, m, undo)
            end
            if score > best then best = score end
        end
    end
    return best
end

-- Kibitz's Pawn Wars move: a short look ahead, and now and then a move a beginner might make.
function teacher.PawnWarsMove(state, random)
    random = random or math.random
    local moves, scored = chess.LegalMoves(state), {}
    for _, m in ipairs(moves) do
        if not m.promo or m.promo == "q" then
            local score
            if m.promo then
                score = WIN
            else
                local undo = E.Make(state, m)
                score = -PawnSearch(state, 1)
                E.Unmake(state, m, undo)
            end
            scored[#scored + 1] = { m = m, score = score + random(0, 40) }
        end
    end
    table.sort(scored, function(a, b) return a.score > b.score end)
    local pick = scored[1]
    if pick.score < WIN / 2 and #scored > 1 and random() < 0.2 then
        pick = scored[random(1, math.min(4, #scored))]
    end
    return chess.Uci(pick.m)
end

-- Graduation coaching ----------------------------------------------------------------------

local VALUES = { p = 1, n = 3, b = 3, r = 5, q = 9, k = 0 }

-- After your move in the graduation game: a piece of yours Kibitz could take for nothing.
function teacher.Hanging(state, side)
    local worst
    for _, m in ipairs(chess.LegalMoves(state)) do
        local target = state.board[m.to]
        if target ~= E.EMPTY and E.Owner(target) == side then
            local value = VALUES[target:lower()]
            local undo = E.Make(state, m)
            local guarded = false
            for _, back in ipairs(chess.LegalMoves(state)) do
                if back.to == m.to then guarded = true break end
            end
            E.Unmake(state, m, undo)
            if not guarded and value >= 3 and (not worst or value > worst.value) then
                worst = { value = value, square = chess.Name(m.to), name = NAMES[target:lower()] }
            end
        end
    end
    return worst
end

-- Daily puzzle -------------------------------------------------------------------------------

-- Your own calendar day, counted from 1970: the puzzle turns over at your midnight.
function teacher.Today()
    local now = date("*t")
    return math.floor(time({ year = now.year, month = now.month, day = now.day, hour = 12 }) / 86400)
end

-- The puzzle for a day: 365 mates in two or three, mixed, in a fixed order, so none comes back
-- within a year. Mondays quietly always get a mate in three, from a list of their own, one a week.
-- Day 0, 1 January 1970, was a Thursday, so day + 3 is a whole number of weeks on a Monday.
function teacher.Daily(day)
    local P = ns.chessPuzzles
    if (day + 3) % 7 == 0 and P.monday and #P.monday > 0 then
        local week = math.floor((day + 3) / 7) % #P.monday + 1
        return P.monday[week], week
    end
    return P.daily[day % #P.daily + 1], day % #P.daily + 1
end
