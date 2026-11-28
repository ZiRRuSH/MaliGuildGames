local _, ns = ...
local checkers = ns.games.checkers
local E = checkers.engine

-- Jester's checkers: alpha-beta over the rules' own move generator, scoring
-- material, kings, how far men have come, and a guarded back row.

local MAN, KING = 100, 165
local WIN = 100000
local LEVELS = {
    easy = { depth = 2, noise = 40, blunder = 0.2 },
    normal = { depth = 5, noise = 6 },
    hard = { depth = 12, time = 2 },
}
checkers.botLevels = { { "easy", "Easy" }, { "normal", "Normal" }, { "hard", "Hard" } }

local Clock = GetTime or os.clock
local nodes, deadline, aborted, pause

local function Evaluate(state)
    local score = 0
    for n = 1, 32 do
        local piece = state.board[n]
        if piece ~= E.EMPTY then
            local side = piece:lower()
            local row, column = E.Pos(n)
            local value
            if E.IsKing(piece) then
                value = KING + (3.5 - math.abs(column - 3.5)) * 3
            else
                local advanced = side == "b" and row or 7 - row
                value = MAN + advanced * 4
                if advanced == 0 then value = value + 10 end
                if column >= 2 and column <= 5 then value = value + 4 end
            end
            score = score + (side == state.side and value or -value)
        end
    end
    return score
end
checkers.Evaluate = Evaluate

local function Tick()
    nodes = nodes + 1
    if nodes % 300 == 0 then
        pause()
        if deadline and Clock() > deadline then
            aborted = true
        end
    end
end

local function Search(state, depth, alpha, beta, ply)
    Tick()
    if aborted then return 0 end
    local moves = E.LegalMoves(state)
    if #moves == 0 then
        return -WIN + ply
    end
    -- Forced jumps don't count against the depth, so exchanges are seen through.
    if depth <= 0 and #moves[1].captured == 0 then
        return Evaluate(state)
    end
    table.sort(moves, function(a, b) return #a.captured > #b.captured end)
    for _, move in ipairs(moves) do
        local undo = E.Make(state, move)
        local score = -Search(state, depth - 1, -beta, -alpha, ply + 1)
        E.Unmake(state, move, undo)
        if aborted then return 0 end
        if score >= beta then return beta end
        if score > alpha then alpha = score end
    end
    return alpha
end

-- Returns the move as text; yield, if given, lets the search span several frames.
function checkers.Bot(state, _, level, yield)
    local settings = LEVELS[level] or LEVELS.normal
    pause = yield or function() end
    nodes, aborted = 0, false
    deadline = settings.time and (Clock() + settings.time) or nil
    local moves = E.LegalMoves(state)
    if #moves == 0 then
        return nil
    end
    if #moves == 1 then
        return checkers.Text(moves[1])
    end
    if settings.blunder and math.random() < settings.blunder then
        return checkers.Text(moves[math.random(#moves)])
    end
    local best
    for depth = 1, settings.depth do
        local current, bestScore = nil, -WIN * 2
        for _, move in ipairs(moves) do
            local undo = E.Make(state, move)
            local score = -Search(state, depth - 1, -WIN * 2, WIN * 2, 1)
            E.Unmake(state, move, undo)
            if aborted then break end
            if settings.noise then
                score = score + math.random(-settings.noise, settings.noise)
            end
            if score > bestScore then
                current, bestScore = move, score
            end
        end
        if aborted then break end
        best = current
        -- Search the best move first next time round.
        for index, move in ipairs(moves) do
            if move == best then
                table.remove(moves, index)
                table.insert(moves, 1, move)
                break
            end
        end
        if bestScore >= WIN - 100 then break end
    end
    return checkers.Text(best or moves[1])
end

-- Takes a draw when behind, or when it's down to a few even kings.
function checkers.BotAcceptsDraw(state, seat, level)
    local score = Evaluate(state)
    if checkers.SideOf(state, seat) ~= state.side then
        score = -score
    end
    if level == "easy" then
        return score < 50
    end
    local pieces = 0
    for n = 1, 32 do
        if state.board[n] ~= E.EMPTY then pieces = pieces + 1 end
    end
    return score < -120 or (pieces <= 6 and math.abs(score) < 40)
end
