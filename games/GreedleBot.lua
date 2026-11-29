local _, ns = ...
local greedle = ns.games.greedle

-- Jester at Greedle: keep the dice that leave the best chances, and bank once
-- the turn is worth more than the risk of the dice left to roll.
greedle.botLevels = { { "easy", "Easy" }, { "normal", "Normal" }, { "hard", "Hard" } }
greedle.botPace = 0.9

local DICE = 6
-- Roughly what rolling this many dice is still worth, chance of busting included.
local AHEAD = { [1] = 25, [2] = 55, [3] = 100, [4] = 170, [5] = 250, [6] = 350 }
-- Bank once a turn reaches this much, by dice left to roll.
local BANK = { [1] = 200, [2] = 300, [3] = 400, [4] = 700, [5] = 2000, [6] = math.huge }

local function Options(state)
    local options = {}
    local dice = state.dice
    for mask = 1, 2 ^ #dice - 1 do
        local picks, values = "", {}
        for i = 1, #dice do
            if math.floor(mask / 2 ^ (i - 1)) % 2 == 1 then
                picks = picks .. i
                values[#values + 1] = dice[i]
            end
        end
        local score = greedle.Score(values)
        if score then
            local left = DICE - #state.kept - #values
            options[#options + 1] = { picks = picks, score = score, left = left == 0 and DICE or left }
        end
    end
    return options
end

local function Leader(state, seat)
    local best = 0
    for _, other in ipairs(state.active) do
        if other ~= seat then best = math.max(best, state.scores[other]) end
    end
    return best
end

function greedle.Bot(state, seat, level)
    if not state.rolled then
        return "r"
    end
    local options = Options(state)
    local pick
    if level == "easy" then
        pick = options[math.random(#options)]
    else
        local best = -1
        for _, option in ipairs(options) do
            local value = option.score + AHEAD[option.left]
            if value > best then
                best, pick = value, option
            end
        end
    end
    local total = state.turnScore + pick.score
    local after = state.scores[seat] + total
    local bank
    if level == "easy" then
        bank = total >= 300 + math.random(0, 3) * 100 or pick.left <= 1
    else
        bank = total >= BANK[pick.left]
        if after >= greedle.TARGET then
            bank = true
        end
    end
    if level == "hard" or level == "normal" then
        -- In the final round, banking short of the leader just loses slower.
        if state.finalFrom and state.finalFrom ~= seat then
            bank = after > Leader(state, seat)
        elseif level == "hard" and Leader(state, seat) >= greedle.TARGET - 1000 and after < Leader(state, seat) then
            bank = bank and total >= 500
        end
    end
    return "k" .. pick.picks .. (bank and "b" or "r")
end
