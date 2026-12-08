local _, ns = ...
local kablammo = ns.games.kablammo

-- Jester at Kablammo!: he hides his pieces at random, hunts on a checkerboard
-- (Hard weighs every square by how many pieces could still sit there), and
-- once he scores a hit he works along the line until the piece goes down.
kablammo.botLevels = { { "easy", "Easy" }, { "normal", "Normal" }, { "hard", "Hard" } }
kablammo.botPace = 1.1

local SIZE, FLEET = kablammo.SIZE, kablammo.FLEET
local Cell, RowColumn = kablammo.Cell, kablammo.RowColumn

local function Shots(state, seat)
    local shot = {}
    for _, s in ipairs(state.shots[seat]) do
        shot[s.cell] = s.result or "?"
    end
    return shot
end

-- Hits that don't yet belong to a sunk piece. Each sinking answer says
-- exactly where its piece lay.
local function OpenHits(state, seat)
    local shot = Shots(state, seat)
    local open = {}
    for cell, result in pairs(shot) do
        if result == "h" or kablammo.SunkPiece(result) then open[cell] = true end
    end
    for _, result in pairs(shot) do
        local _, cells = kablammo.SunkPiece(result)
        for _, cell in ipairs(cells or {}) do open[cell] = nil end
    end
    return open, shot
end

local function Free(shot, row, column)
    return row >= 0 and row < SIZE and column >= 0 and column < SIZE and shot[Cell(row, column)] == nil
end

-- Squares next to open hits, lines first: two hits in a row point the way.
local function Targets(open, shot)
    local scored = {}
    for cell in pairs(open) do
        local row, column = RowColumn(cell)
        for _, step in ipairs({ { 0, 1 }, { 0, -1 }, { 1, 0 }, { -1, 0 } }) do
            local back = Cell(row - step[1], column - step[2])
            local inLine = row - step[1] >= 0 and row - step[1] < SIZE and column - step[2] >= 0
                and column - step[2] < SIZE and open[back]
            local r, c = row + step[1], column + step[2]
            while inLine and r >= 0 and r < SIZE and c >= 0 and c < SIZE and open[Cell(r, c)] do
                r, c = r + step[1], c + step[2]
            end
            if Free(shot, r, c) then
                local target = Cell(r, c)
                scored[target] = math.max(scored[target] or 0, inLine and 10 or 1)
            end
        end
    end
    return scored
end

-- How many ways the pieces still afloat could cover each square.
local function Density(state, seat, shot)
    local sunk, wrecked = {}, {}
    for _, result in pairs(shot) do
        local piece, cells = kablammo.SunkPiece(result)
        if piece then sunk[piece] = true end
        for _, c in ipairs(cells or {}) do wrecked[c] = true end
    end
    local weight = {}
    for piece, length in ipairs(FLEET) do
        if not sunk[piece] then
            for cell = 0, SIZE * SIZE - 1 do
                for _, way in ipairs({ "h", "v" }) do
                    local cells = kablammo.PieceCells(cell, way, length)
                    local fits = cells ~= nil
                    for _, c in ipairs(cells or {}) do
                        local result = shot[c]
                        if result == "m" or wrecked[c] then fits = false end
                    end
                    if fits then
                        for _, c in ipairs(cells) do
                            if shot[c] == nil then weight[c] = (weight[c] or 0) + 1 end
                        end
                    end
                end
            end
        end
    end
    return weight
end

local function Pick(scored, count)
    local list = {}
    for cell, score in pairs(scored) do
        list[#list + 1] = { cell = cell, score = score + math.random() * 0.5 }
    end
    table.sort(list, function(a, b) return a.score > b.score end)
    local picked = {}
    for i = 1, math.min(count, #list) do picked[i] = list[i].cell end
    return picked
end

local function Hunt(state, seat, level, shot)
    local scored = {}
    if level == "hard" then
        scored = Density(state, seat, shot)
    else
        for cell = 0, SIZE * SIZE - 1 do
            if shot[cell] == nil then
                local row, column = RowColumn(cell)
                scored[cell] = (level == "easy" or (row + column) % 2 == 0) and 1 or 0.1
            end
        end
    end
    return scored
end

function kablammo.Bot(state, seat, level)
    if state.phase == "setup" then
        local layout = kablammo.RandomLayout()
        return kablammo.Commit(state, seat, layout)
    elseif kablammo.Automatic(state, seat) then
        return kablammo.AutoMove(state, seat)
    end
    local open, shot = OpenHits(state, seat)
    local count = kablammo.ShotsAllowed(state, seat)
    local scored = Hunt(state, seat, level, shot)
    if level ~= "easy" or math.random() < 0.5 then
        for cell, score in pairs(Targets(open, shot)) do
            scored[cell] = (scored[cell] or 0) + score * 1000
        end
    end
    if state.mega and not state.megaUsed[seat] and next(open) == nil and #state.shots[seat] >= 6
        and math.random() < (level == "easy" and 0.15 or 0.5) then
        local best = Pick(scored, 1)[1]
        if best then
            return "b" .. best
        end
    end
    local picked = Pick(scored, count)
    return "f" .. table.concat(picked, ",")
end
