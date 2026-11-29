local _, ns = ...

local COLUMNS, ROWS = 7, 6
local DIRECTIONS = { { 1, 0 }, { 0, 1 }, { 1, 1 }, { 1, -1 } }

local four = {
    name = "Four in a Row",
    icon = "game-four",
    seats = 2,
    turnHint = "Click a column to drop a disc.",
    options = {
        { key = "ghost", label = "Show where your disc will land", default = true },
        { key = "lastMove", label = "Highlight the newest disc", default = true },
    },
    columns = COLUMNS,
    rows = ROWS,
}

four.rules = {
    { "The goal", "Line up four of your discs: across, up and down, or diagonally." },
    { "Playing", "Click a column to drop a disc. It falls to the lowest empty space. Take turns until someone connects four, or the board fills up for a draw." },
}

local function Index(column, row)
    return (row - 1) * COLUMNS + column
end
four.Index = Index

local function Cell(state, column, row)
    if column < 1 or column > COLUMNS or row < 1 or row > ROWS then
        return nil
    end
    return state.cells[Index(column, row)]
end

local function DropRow(state, column)
    for row = 1, ROWS do
        if state.cells[Index(column, row)] == 0 then
            return row
        end
    end
end
four.DropRow = DropRow

local function Winner(state)
    for row = 1, ROWS do
        for column = 1, COLUMNS do
            local seat = Cell(state, column, row)
            if seat and seat ~= 0 then
                for _, d in ipairs(DIRECTIONS) do
                    local line = { Index(column, row) }
                    for step = 1, 3 do
                        if Cell(state, column + d[1] * step, row + d[2] * step) ~= seat then
                            line = nil
                            break
                        end
                        line[#line + 1] = Index(column + d[1] * step, row + d[2] * step)
                    end
                    if line then
                        return seat, line
                    end
                end
            end
        end
    end
end

local function Settle(state)
    state.winner, state.line = Winner(state)
    state.draw = not state.winner and state.moves == COLUMNS * ROWS
end

function four.New(_, first)
    local state = { cells = {}, turn = first or 1, moves = 0 }
    for index = 1, COLUMNS * ROWS do
        state.cells[index] = 0
    end
    return state
end

function four.Turn(state)
    if state.winner or state.draw then
        return nil
    end
    return state.turn
end

function four.Legal(state, seat, move)
    local column = tonumber(move)
    return four.Turn(state) == seat and column ~= nil and column == math.floor(column)
        and column >= 1 and column <= COLUMNS and DropRow(state, column) ~= nil
end

function four.Apply(state, seat, move)
    local column = tonumber(move)
    local row = DropRow(state, column)
    state.cells[Index(column, row)] = seat
    state.moves = state.moves + 1
    state.last = Index(column, row)
    Settle(state)
    state.turn = 3 - seat
    return row
end

function four.Result(state)
    if state.winner then
        return { winner = state.winner, line = state.line }
    elseif state.draw then
        return { draw = true }
    end
end

-- Watchers see seat 1 as solid discs and seat 2 as rings.
function four.SeatName(_, seat)
    return seat == 1 and "solid discs" or "rings"
end

function four.Save(state)
    return table.concat(state.cells) .. state.turn
end

function four.Load(text)
    if type(text) ~= "string" or #text ~= COLUMNS * ROWS + 1 or text:find("[^012]") then
        return nil
    end
    local state = { cells = {}, moves = 0, turn = tonumber(text:sub(-1)) }
    for index = 1, COLUMNS * ROWS do
        local seat = tonumber(text:sub(index, index))
        state.cells[index] = seat
        if seat ~= 0 then
            state.moves = state.moves + 1
        end
    end
    if state.turn ~= 1 and state.turn ~= 2 then
        return nil
    end
    Settle(state)
    return state
end

ns.RegisterGame("four", four)
