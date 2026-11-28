local _, ns = ...
local chess = ns.games.chess
local E = chess.engine

-- Jester's chess: a small alpha-beta search over the verified move generator,
-- scoring material plus where pieces stand, and following captures to the end
-- so it doesn't hang a piece just past its horizon.

local VALUE = { p = 100, n = 320, b = 330, r = 500, q = 900, k = 0 }
local MATE = 100000
local INFINITE = MATE * 2
local QUIESCE_DEPTH = 4
local LEVELS = {
    easy = { depth = 1, noise = 60, margin = 120, blunder = 0.15 },
    normal = { depth = 2, noise = 12 },
    hard = { depth = 4, time = 2.5 },
}
chess.botLevels = { { "easy", "Easy" }, { "normal", "Normal" }, { "hard", "Hard" } }

local Clock = GetTime or os.clock

local function Centrality(file, rank)
    return 3.5 - math.max(math.abs(file - 3.5), math.abs(rank - 3.5))
end

-- Bonus for where a piece stands, seen from its own side of the board.
local function Placement(kind, file, rank, endgame)
    if kind == "p" then
        local bonus = rank * 6
        if (file == 3 or file == 4) and (rank == 3 or rank == 4) then bonus = bonus + 15 end
        if rank == 6 then bonus = bonus + 25 end
        return bonus
    elseif kind == "n" then
        return Centrality(file, rank) * 10 - 12
    elseif kind == "b" then
        return Centrality(file, rank) * 5
    elseif kind == "r" then
        return rank == 6 and 15 or 0
    elseif kind == "q" then
        return Centrality(file, rank) * 2
    elseif kind == "k" then
        if endgame then
            return Centrality(file, rank) * 10
        end
        local bonus = rank == 0 and 10 or -rank * 15
        if rank == 0 and (file == 6 or file == 1 or file == 2) then bonus = bonus + 15 end
        return bonus
    end
    return 0
end

local function Evaluate(state)
    local board, EMPTY, OFF = state.board, E.EMPTY, E.OFF
    local heavy = 0
    for sq = 21, 98 do
        local piece = board[sq]
        if piece ~= EMPTY and piece ~= OFF then
            local kind = piece:lower()
            if kind ~= "p" and kind ~= "k" then heavy = heavy + VALUE[kind] end
        end
    end
    local endgame = heavy <= 1300
    local score = 0
    for sq = 21, 98 do
        local piece = board[sq]
        if piece ~= EMPTY and piece ~= OFF then
            local kind = piece:lower()
            local white = piece ~= kind
            local rank = E.RankOf(sq)
            local value = VALUE[kind] + Placement(kind, E.FileOf(sq), white and rank or 7 - rank, endgame)
            score = score + (white and value or -value)
        end
    end
    return state.side == "w" and score or -score
end
chess.Evaluate = Evaluate

local nodes, deadline, aborted, pause

local function Tick()
    nodes = nodes + 1
    if nodes % 150 == 0 then
        pause()
        if deadline and Clock() > deadline then
            aborted = true
        end
    end
end

-- Captures and promotions first, biggest victim by smallest attacker.
local function Order(state, moves, first)
    local board = state.board
    for _, m in ipairs(moves) do
        local victim = board[m.to]
        local score = 0
        if victim ~= E.EMPTY then
            score = VALUE[victim:lower()] * 10 - VALUE[board[m.from]:lower()]
        elseif m.flag == "ep" then
            score = 990
        end
        if m.promo then score = score + 8000 end
        if first and m.from == first.from and m.to == first.to and m.promo == first.promo then
            score = score + 100000
        end
        m.order = score
    end
    table.sort(moves, function(a, b) return a.order > b.order end)
end

local function Quiesce(state, alpha, beta, depth)
    Tick()
    if aborted then return 0 end
    local standing = Evaluate(state)
    if standing >= beta then return beta end
    if standing > alpha then alpha = standing end
    if depth <= 0 then return alpha end
    local captures = {}
    for _, m in ipairs(E.Legal(state)) do
        -- Quiet promotions stay out, or a promotion "waits" in the search forever.
        if state.board[m.to] ~= E.EMPTY or m.flag == "ep" then
            captures[#captures + 1] = m
        end
    end
    Order(state, captures)
    for _, m in ipairs(captures) do
        local undo = E.Make(state, m)
        local score = -Quiesce(state, -beta, -alpha, depth - 1)
        E.Unmake(state, m, undo)
        if aborted then return 0 end
        if score >= beta then return beta end
        if score > alpha then alpha = score end
    end
    return alpha
end

local function Search(state, depth, alpha, beta, ply)
    Tick()
    if aborted then return 0 end
    local moves = E.Legal(state)
    if #moves == 0 then
        return E.InCheck(state, state.side) and (-MATE + ply) or 0
    end
    if depth <= 0 then
        return Quiesce(state, alpha, beta, QUIESCE_DEPTH)
    end
    Order(state, moves)
    for _, m in ipairs(moves) do
        local undo = E.Make(state, m)
        local score = -Search(state, depth - 1, -beta, -alpha, ply + 1)
        E.Unmake(state, m, undo)
        if aborted then return 0 end
        if score >= beta then return beta end
        if score > alpha then alpha = score end
    end
    return alpha
end

-- Returns the move as UCI text. yield, if given, is called now and then so the
-- search can be spread over several frames.
function chess.Bot(state, _, level, yield)
    local settings = LEVELS[level] or LEVELS.normal
    pause = yield or function() end
    nodes, aborted = 0, false
    deadline = settings.time and (Clock() + settings.time) or nil
    local moves = E.Legal(state)
    if #moves == 0 then
        return nil
    end
    if settings.blunder and math.random() < settings.blunder then
        return chess.Uci(moves[math.random(#moves)])
    end
    local best, scores
    for depth = 1, settings.depth do
        Order(state, moves, best)
        local current, currentScores, alpha = nil, {}, -INFINITE
        for _, m in ipairs(moves) do
            local undo = E.Make(state, m)
            -- A full window at the root gives every move a real score, which the easier levels need.
            local score = -Search(state, depth - 1, -INFINITE, settings.noise and INFINITE or -alpha, 1)
            E.Unmake(state, m, undo)
            if aborted then break end
            if settings.noise then
                score = score + math.random(-settings.noise, settings.noise)
            end
            currentScores[m] = score
            if score > alpha then
                alpha, current = score, m
            end
        end
        if aborted and best then break end
        best, scores = current or best, currentScores
        if aborted or alpha >= MATE - 100 then break end
    end
    best = best or moves[1]
    if settings.margin and scores and scores[best] then
        local top = scores[best]
        local close = {}
        for m, score in pairs(scores) do
            if score >= top - settings.margin then close[#close + 1] = m end
        end
        best = close[math.random(#close)]
    end
    return chess.Uci(best)
end

-- Jester looks a move ahead, following captures, before answering a draw offer:
-- it takes the draw when it's losing, or in a level ending with little left.
-- Easy takes one whenever it isn't ahead.
function chess.BotAcceptsDraw(state, seat, level)
    pause, nodes, aborted, deadline = function() end, 0, false, nil
    local score = Search(state, 1, -INFINITE, INFINITE, 0)
    if chess.SideOf(state, seat) ~= state.side then
        score = -score
    end
    if level == "easy" then
        return score < 50
    end
    local material = 0
    for sq = 21, 98 do
        local piece = state.board[sq]
        if piece ~= E.EMPTY and piece ~= E.OFF then
            material = material + VALUE[piece:lower()]
        end
    end
    return score < -150 or (material <= 1400 and math.abs(score) < 60)
end
