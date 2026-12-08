local _, ns = ...
local holdem = ns.games.holdem

-- Jester at Hold'em: plays out random finishes to see how often his hand
-- wins, weighs that against what a call costs, and lets a personality colour
-- the rest. Each Jester seat at a practice table gets its own personality.
holdem.botLevels = { { "easy", "Easy" }, { "normal", "Normal" }, { "hard", "Hard" } }
holdem.botPace = 1.6
holdem.botSpread = 1.2
holdem.botSeats = 5
holdem.botNames = { "Jester", "Jinx", "Jangles", "Juggles", "Jollo" }

local PERSONALITIES = { "cautious", "bluffer", "station" }
local SIMS = { easy = 60, normal = 160, hard = 320 }
local NOISE = { easy = 0.16, normal = 0.06, hard = 0.02 }
local BATCH = 20

function holdem.Personality(seat)
    return PERSONALITIES[(seat - 2) % #PERSONALITIES + 1]
end

-- How often these two cards win against this many random hands, given the board.
function holdem.Equity(hole, board, opponents, sims, yield)
    local used = {}
    for _, c in ipairs(hole) do used[c] = true end
    for _, c in ipairs(board) do used[c] = true end
    local rest = {}
    for _, c in ipairs(holdem.Deck()) do
        if not used[c] then rest[#rest + 1] = c end
    end
    local need = opponents * 2 + (5 - #board)
    local won = 0
    for sim = 1, sims do
        for i = 1, need do
            local j = math.random(i, #rest)
            rest[i], rest[j] = rest[j], rest[i]
        end
        local full = {}
        for _, c in ipairs(board) do full[#full + 1] = c end
        for i = opponents * 2 + 1, need do full[#full + 1] = rest[i] end
        local mine = { hole[1], hole[2] }
        for _, c in ipairs(full) do mine[#mine + 1] = c end
        local myValue = holdem.Best(mine)
        local best, ties = true, 0
        for o = 0, opponents - 1 do
            local theirs = { rest[o * 2 + 1], rest[o * 2 + 2] }
            for _, c in ipairs(full) do theirs[#theirs + 1] = c end
            local value = holdem.Best(theirs)
            if value > myValue then
                best = false
                break
            elseif value == myValue then
                ties = ties + 1
            end
        end
        if best then won = won + 1 / (ties + 1) end
        if yield and sim % BATCH == 0 then yield() end
    end
    return won / sims
end

local function Clamp(state, seat, to)
    local least, most = holdem.RaiseRange(state, seat)
    if not least then return nil end
    to = math.floor(to + 0.5)
    return math.max(least, math.min(most, to))
end

function holdem.Bot(state, seat, level, yield)
    if state.phase == "show" then
        local cards, salt = holdem.Hole(state, seat)
        return cards and ("s" .. cards .. (salt or ""))
    end
    local hole = holdem.Split(holdem.Hole(state, seat) or "")
    if #hole < 2 then
        return holdem.Legal(state, seat, "k") and "k" or "f"
    end
    local board = holdem.Split(state.board)
    local opponents = #holdem.InHand(state) - 1
    local equity = holdem.Equity(hole, board, opponents, SIMS[level] or SIMS.normal, yield)
    equity = math.max(0, math.min(1, equity + (math.random() * 2 - 1) * (NOISE[level] or 0)))
    local personality = holdem.Personality(seat)
    local toCall = holdem.ToCall(state, seat)
    local pot = holdem.PotTotal(state)
    local odds = toCall > 0 and toCall / (pot + toCall) or 0
    -- What "strong" means shrinks as more players stay in.
    local fair = 1 / (opponents + 1)
    local strong = fair + (1 - fair) * 0.45
    local entry = fair * 1.05
    local raise = nil
    if personality == "cautious" then
        strong, entry, odds = strong + 0.08, fair * 1.3, odds + 0.06
    elseif personality == "bluffer" then
        strong, entry = strong - 0.05, fair * 0.95
        if toCall == 0 and math.random() < 0.22 then raise = pot * 0.6 end
        if toCall > 0 and math.random() < 0.08 then raise = state.cur + pot * 0.8 end
    else
        strong, entry, odds = strong + 0.12, fair * 0.8, odds * 0.55
    end
    if #board == 0 and toCall > 0 and equity < entry and not raise then
        return "f"
    end
    if equity >= strong then
        local size = equity > strong + 0.2 and 1.0 or 0.6
        raise = math.max(raise or 0, state.cur + pot * size)
    end
    if raise and personality ~= "station" or (raise and math.random() < 0.3) then
        local to = Clamp(state, seat, raise)
        if to and holdem.Legal(state, seat, "r" .. to) then return "r" .. to end
    end
    if toCall == 0 then return "k" end
    if equity >= odds then return "c" end
    return "f"
end
