local _, ns = ...
local holdem = ns.games.holdem

-- The odds coach. It only knows what its player can see: their two cards, the
-- board, the pot and the betting. It deals the rest of the hand out at random
-- a few thousand times, giving each opponent the kind of hand their betting
-- suggests, and counts how often you win.
local coach = {}
holdem.coach = coach

-- Every starting hand from strongest to weakest, ranked by how often it beats
-- one random hand.
local ORDER = [[
AA KK QQ JJ TT 99 88 AKs AQs 77 AKo AJs AQo ATs KQs 66 AJo KJs ATo A9s KTs A7s A8s KQo A9o KJo A6s 55 QJs A5s
K9s KTo A8o QJo A4s QTs A7o A5o A3s K8s K9o Q9s QTo K7s JTs 44 A2s A6o A4o A3o Q8s K6s J9s Q9o K8o A2o K4s
K5s K7o JTo J8s Q7s K6o T9s K3s 33 Q8o J9o K5o Q5s Q6s K2s J7s K4o Q7o T8s K3o Q4s T9o Q3s J8o 98s 22 K2o Q6o
J7o J6s Q5o T7s J5s Q2s 97s T8o J4s Q4o Q3o 98o T6s J6o 87s 96s J3s J5o T7o Q2o J2s T5s 97o T4s J4o 86s 76s
T6o 95s T3s J3o 87o J2o 96o 85s T2s 86o T4o T5o 75s 93s 94s 95o 92s 65s T3o 74s 84s 76o 54s 64s T2o 94o 82s
83s 85o 73s 75o 65o 93o 63s 53s 84o 74o 92o 43s 64o 54o 52s 83o 72s 62s 42s 32s 82o 73o 53o 63o 43o 52o 72o
62o 42o 32o]]

-- The share of starting hands a player is taken to hold: any hand, then after
-- a bet, a raise, and more than one.
local SHARES = { [0] = 1, 0.5, 0.25, 0.15 }
local EVALS = 6000
local FEWEST, MOST = 1000, 3000
local STRONG = 0.15
local RANKS = holdem.RANKS

local top = {}
do
    local count = 0
    for class in ORDER:gmatch("%S+") do
        count = count + (#class == 2 and 6 or (class:sub(3) == "s" and 4 or 12))
        top[class] = count / 1326
    end
end

local function Class(a, b)
    local ra, rb = RANKS:find(a:sub(1, 1), 1, true), RANKS:find(b:sub(1, 1), 1, true)
    if ra < rb then ra, rb = rb, ra end
    local class = RANKS:sub(ra, ra) .. RANKS:sub(rb, rb)
    if ra == rb then return class end
    return class .. (a:sub(2, 2) == b:sub(2, 2) and "s" or "o")
end

-- How far down the list of starting hands these two cards sit, 0 to 1.
function coach.Top(a, b)
    return top[Class(a, b)]
end

local function Category(cards)
    local _, category = holdem.Best(cards)
    return category
end

local function With(list, extra)
    local all = {}
    for _, c in ipairs(list) do all[#all + 1] = c end
    for _, c in ipairs(extra) do all[#all + 1] = c end
    return all
end

-- The cards still to come that would make a draw: a straight or better that
-- needs your cards, or better than the pair or two pair you have.
local function Outs(hole, board, unseen)
    local now = Category(With(hole, board))
    local ranks = { [hole[1]:sub(1, 1)] = true, [hole[2]:sub(1, 1)] = true }
    local count, straight, flush = 0, 0, 0
    for _, c in ipairs(unseen) do
        local mine = With(hole, board)
        mine[#mine + 1] = c
        local new = Category(mine)
        local shared = With(board, { c })
        if new > now and new > Category(shared) and (new >= 4 or (now >= 1 and ranks[c:sub(1, 1)])) then
            count = count + 1
            if new == 4 then straight = straight + 1 end
            if new == 5 then flush = flush + 1 end
        end
    end
    return count, straight, flush
end

local function Draw(hole, board, straight, flush, now)
    if #board >= 5 or now >= 4 then return nil end
    local suits = {}
    for _, c in ipairs(With(hole, board)) do
        local s = c:sub(2, 2)
        suits[s] = (suits[s] or 0) + 1
    end
    local flushDraw = flush > 0 and (suits[hole[1]:sub(2, 2)] == 4 or suits[hole[2]:sub(2, 2)] == 4)
    local straightDraw = straight > 0
    if flushDraw and straightDraw then return "Flush + straight" end
    if flushDraw then return "Flush draw" end
    if straightDraw then return straight >= 8 and "Straight draw" or "Gutshot" end
end

-- A job works the odds out a few hands at a time, so the game never stutters.
-- levels: one entry per opponent still in, 0 to 3 for how hard they've bet.
function coach.New(hole, board, levels, toCall, pot, canRaise)
    local job = { hole = hole, board = board, levels = levels, toCall = toCall or 0, pot = pot or 0,
        canRaise = canRaise, wins = 0, runs = 0 }
    local seen = {}
    for _, c in ipairs(hole) do seen[c] = true end
    for _, c in ipairs(board) do seen[c] = true end
    job.unseen = {}
    for _, c in ipairs(holdem.Deck()) do
        if not seen[c] then job.unseen[#job.unseen + 1] = c end
    end
    job.trials = math.max(FEWEST, math.min(MOST, math.floor(EVALS / (#levels + 1))))
    job.narrowed = false
    for _, level in ipairs(levels) do
        if level > 0 then job.narrowed = true end
    end
    if #board == 3 or #board == 4 then
        job.outs, job.straight, job.flush = Outs(hole, board, job.unseen)
    end
    job.now = Category(With(hole, board))
    -- On the river against one player, every hand they could hold is counted.
    if #levels == 0 then
        job.exact, job.wins, job.runs, job.trials = true, 1, 1, 0
    elseif #board == 5 and #levels == 1 then
        job.exact = true
        local mine = holdem.Best(With(hole, board))
        local share, wins, total = SHARES[math.min(3, levels[1])], 0, 0
        local unseen = job.unseen
        for i = 1, #unseen - 1 do
            for j = i + 1, #unseen do
                if top[Class(unseen[i], unseen[j])] <= share then
                    local theirs = holdem.Best(With(board, { unseen[i], unseen[j] }))
                    total = total + 1
                    if mine > theirs then
                        wins = wins + 1
                    elseif mine == theirs then
                        wins = wins + 0.5
                    end
                end
            end
        end
        job.wins, job.runs, job.trials = wins, math.max(1, total), 0
        if total == 0 then job.wins, job.runs = 1, 1 end
    end
    return job
end

-- Plays out up to this many hand evaluations; true once the job is done.
function coach.Step(job, budget)
    local pool, n = job.unseen, #job.unseen
    local hole, board, levels = job.hole, job.board, job.levels
    local spent, k = 0, 0
    local function Take()
        k = k + 1
        local j = math.random(k, n)
        pool[k], pool[j] = pool[j], pool[k]
        return pool[k]
    end
    while job.runs < job.trials and spent < budget do
        k = 0
        local full = { board[1], board[2], board[3], board[4], board[5] }
        for i = #board + 1, 5 do full[i] = Take() end
        local mine = holdem.Best({ hole[1], hole[2], full[1], full[2], full[3], full[4], full[5] })
        local best, ties = true, 1
        for _, level in ipairs(levels) do
            local share = SHARES[math.min(3, level)]
            local a, b
            for _ = 1, 30 do
                a = Take()
                b = Take()
                if share >= 1 or top[Class(a, b)] <= share then break end
                k = k - 2
            end
            local theirs = holdem.Best({ a, b, full[1], full[2], full[3], full[4], full[5] })
            if theirs > mine then
                best = false
            elseif theirs == mine then
                ties = ties + 1
            end
        end
        if best then job.wins = job.wins + 1 / ties end
        job.runs = job.runs + 1
        spent = spent + 1 + #levels
    end
    return job.runs >= job.trials
end

function coach.Done(job)
    return job.exact or job.runs >= job.trials
end

-- What the strip says: the draw, the chance to win and a word on the price.
function coach.Read(job)
    local win = job.runs > 0 and job.wins / job.runs or 0
    local read = { win = win, exact = job.exact, outs = job.outs, narrowed = job.narrowed }
    read.draw = Draw(job.hole, job.board, job.straight or 0, job.flush or 0, job.now)
    local unseen = #job.unseen
    if job.outs and job.outs > 0 then
        if #job.board == 3 then
            local miss = unseen - job.outs
            read.hit = 1 - (miss * (miss - 1)) / (unseen * (unseen - 1))
            read.by = "by the river"
        else
            read.hit = job.outs / unseen
            read.by = "on the river"
        end
    end
    local strong = 1 / (#job.levels + 1) + STRONG
    if job.toCall > 0 then
        read.need = job.toCall / (job.pot + job.toCall)
        if win >= read.need and win >= strong and job.canRaise then
            read.verdict = "raise"
        elseif win >= read.need then
            read.verdict = "call"
        else
            read.verdict = "pricey"
        end
    elseif win >= strong and job.canRaise then
        read.verdict = "bet"
    end
    return read
end

-- Worked out in one go, for tests.
function coach.Run(hole, board, levels, toCall, pot, canRaise)
    local job = coach.New(hole, board, levels, toCall, pot, canRaise)
    while not coach.Done(job) do coach.Step(job, 1000) end
    return coach.Read(job)
end

-- The host decides: on in a casual game unless switched off, off in a
-- tournament unless switched on.
function coach.Allowed(t, state)
    if not t then return true end
    local rules = ns.TableRules("holdem", t.rules)
    if rules.coach == "on" then return true end
    if rules.coach == "off" then return false end
    return (state and state.mode or t.mode) ~= "tourney"
end
