local _, ns = ...
local four = ns.games.four

local COLUMNS, ROWS = four.columns, four.rows
local ORDER = { 4, 3, 5, 2, 6, 1, 7 }
local WIN = 100000
local LEVELS = {
    easy = { depth = 2, noise = 40, blunder = 0.3 },
    normal = { depth = 4, noise = 4 },
    hard = { depth = 7 },
}
four.botLevels = { { "easy", "Easy" }, { "normal", "Normal" }, { "hard", "Hard" } }

-- Every run of four cells on the board, and the runs through each cell, built once.
local WINDOWS, THROUGH = {}, {}
do
    local directions = { { 1, 0 }, { 0, 1 }, { 1, 1 }, { 1, -1 } }
    for row = 1, ROWS do
        for column = 1, COLUMNS do
            for _, d in ipairs(directions) do
                local endColumn, endRow = column + d[1] * 3, row + d[2] * 3
                if endColumn >= 1 and endColumn <= COLUMNS and endRow >= 1 and endRow <= ROWS then
                    local window = {}
                    for step = 0, 3 do
                        window[#window + 1] = four.Index(column + d[1] * step, row + d[2] * step)
                    end
                    WINDOWS[#WINDOWS + 1] = window
                    for _, i in ipairs(window) do
                        THROUGH[i] = THROUGH[i] or {}
                        table.insert(THROUGH[i], window)
                    end
                end
            end
        end
    end
end

local cells, heights, pause, nodes

local function Wins(seat, index)
    for _, window in ipairs(THROUGH[index]) do
        if cells[window[1]] == seat and cells[window[2]] == seat
            and cells[window[3]] == seat and cells[window[4]] == seat then
            return true
        end
    end
    return false
end

local function Score(seat)
    local other = 3 - seat
    local score = 0
    for _, window in ipairs(WINDOWS) do
        local mine, theirs = 0, 0
        for _, i in ipairs(window) do
            local v = cells[i]
            if v == seat then mine = mine + 1 elseif v == other then theirs = theirs + 1 end
        end
        if theirs == 0 then
            if mine == 3 then score = score + 50 elseif mine == 2 then score = score + 10 end
        elseif mine == 0 then
            if theirs == 3 then score = score - 60 elseif theirs == 2 then score = score - 10 end
        end
    end
    for row = 1, ROWS do
        local v = cells[four.Index(4, row)]
        if v == seat then score = score + 6 elseif v == other then score = score - 6 end
    end
    return score
end

local function Search(seat, depth, alpha, beta, filled)
    nodes = nodes + 1
    if nodes % 400 == 0 then pause() end
    if filled == COLUMNS * ROWS then return 0 end
    if depth == 0 then return Score(seat) end
    for _, column in ipairs(ORDER) do
        local row = heights[column] + 1
        if row <= ROWS then
            local index = four.Index(column, row)
            cells[index], heights[column] = seat, row
            local score
            if Wins(seat, index) then
                score = WIN + depth
            else
                score = -Search(3 - seat, depth - 1, -beta, -alpha, filled + 1)
            end
            cells[index], heights[column] = 0, row - 1
            if score >= beta then return beta end
            if score > alpha then alpha = score end
        end
    end
    return alpha
end

-- Returns the column to drop in, as text.
function four.Bot(state, seat, level, yield)
    local settings = LEVELS[level] or LEVELS.normal
    pause, nodes = yield or function() end, 0
    cells, heights = {}, {}
    for i, v in ipairs(state.cells) do cells[i] = v end
    local filled = 0
    for column = 1, COLUMNS do
        heights[column] = (four.DropRow(state, column) or ROWS + 1) - 1
        filled = filled + heights[column]
    end
    local open = {}
    for _, column in ipairs(ORDER) do
        if heights[column] < ROWS then open[#open + 1] = column end
    end
    if #open == 0 then return nil end
    -- Even on Easy, a win on the board is always taken.
    for _, column in ipairs(open) do
        local index = four.Index(column, heights[column] + 1)
        cells[index] = seat
        local won = Wins(seat, index)
        cells[index] = 0
        if won then return tostring(column) end
    end
    if settings.blunder and math.random() < settings.blunder then
        return tostring(open[math.random(#open)])
    end
    local best, bestScore = nil, -WIN * 2
    for _, column in ipairs(open) do
        local row = heights[column] + 1
        local index = four.Index(column, row)
        cells[index], heights[column] = seat, row
        local score = -Search(3 - seat, settings.depth - 1, -WIN * 2, WIN * 2, filled + 1)
        cells[index], heights[column] = 0, row - 1
        if settings.noise then
            score = score + math.random(-settings.noise, settings.noise)
        end
        if score > bestScore then
            best, bestScore = column, score
        end
    end
    return tostring(best)
end

function four.BotAcceptsDraw()
    return false
end
