local _, ns = ...
local darts = ns.games.darts

-- Jester at darts: pick a target like a pub regular would, then miss it by
-- however much his level allows.
darts.botLevels = { { "easy", "Easy" }, { "normal", "Normal" }, { "hard", "Hard" } }
darts.botPace = 0.8

-- How far his hand strays, in slider steps (the board's double ring is about 417 steps across).
local SPREAD = { easy = 40, normal = 18, hard = 9 }

local function Gauss()
    return (math.random() + math.random() + math.random() + math.random() - 2) * 1.7
end

local function DartsLeft(state)
    return 3 - #state.darts
end

local function X01Target(state, seat)
    local left = state.scores[seat]
    if state.mode == "301" and not state.opened[seat] then
        return "D20"
    end
    local route = darts.Checkout(left, DartsLeft(state))
    if route then
        return route[1]
    end
    if left > 170 or left - 60 >= 2 then
        return left - 60 >= 40 and "T20" or (left - 57 >= 2 and "T19" or "S20")
    end
    -- Too low for a finish this turn: set up an even number for a double next time.
    for n = 20, 1, -1 do
        local after = left - n
        if after >= 2 and after <= 40 and after % 2 == 0 then
            return "S" .. n
        end
    end
    return "S1"
end

local function Open(state, seat, target)
    return (state.marks[seat][target] or 0) < 3
end

local function Aim(target)
    return target == 25 and "DB" or ("T" .. target)
end

local function CricketTarget(state, seat, level)
    local others = {}
    for _, other in ipairs(state.active) do
        if other ~= seat then others[#others + 1] = other end
    end
    local mine = state.scores[seat]
    local behind = false
    for _, other in ipairs(others) do
        if state.mode == "cricket" and state.scores[other] >= mine then behind = true end
        if state.mode == "cutthroat" and state.scores[other] <= mine then behind = true end
    end
    if behind and level ~= "easy" then
        for _, target in ipairs(darts.TARGETS) do
            if not Open(state, seat, target) then
                for _, other in ipairs(others) do
                    if Open(state, other, target) then
                        return Aim(target)
                    end
                end
            end
        end
    end
    for _, target in ipairs(darts.TARGETS) do
        if Open(state, seat, target) then
            return Aim(target)
        end
    end
    return "DB"
end

function darts.Bot(state, seat, level)
    local target
    if level == "easy" and math.random() < 0.3 then
        target = "T" .. darts.ORDER[math.random(#darts.ORDER)]
    elseif darts.IsCricket(state) then
        target = CricketTarget(state, seat, level)
    else
        target = X01Target(state, seat)
    end
    local x, y = darts.AimFor(target)
    local sx, sy = darts.ToStops(x, y)
    local spread = SPREAD[level] or SPREAD.normal
    sx = math.max(0, math.min(1000, math.floor(sx + Gauss() * spread + 0.5)))
    sy = math.max(0, math.min(1000, math.floor(sy + Gauss() * spread + 0.5)))
    return sx .. "," .. sy
end
