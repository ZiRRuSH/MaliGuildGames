local _, ns = ...

-- Kablammo!: two hidden fleets on 10x10 grids. Each player's layout stays on
-- their own client; Ready sends only a fingerprint of it. Shots are answered
-- by the defender's addon, and at the end both layouts are revealed and
-- checked against the fingerprints and every answer given.
local kablammo = {
    name = "Kablammo!",
    icon = "game-kablammo",
    seats = 2,
    version = 2,
    modes = { { "harbor", "Harbor" }, { "siege", "Siege" } },
    tableRules = {
        { key = "salvo", label = "Salvo: a shot for each piece afloat", default = false, on = "Salvo", off = "One shot a turn" },
        { key = "mega", label = "Mega Bomb: one per player", default = false, on = "Mega Bomb", off = "No Mega Bomb" },
    },
}

local SIZE = 10
local CELLS = SIZE * SIZE
local FLEET = { 5, 4, 3, 3, 2 }
local PIECES = {
    harbor = { "Juggernaut", "Frigate", "Submarine", "Zeppelin", "Gyrocopter" },
    siege = { "Demolisher", "Siege Wagon", "Catapult", "Shredder", "Rocket Cart" },
}
local ART = {
    harbor = { "juggernaut", "frigate", "submarine", "zeppelin", "gyrocopter" },
    siege = { "demolisher", "siegewagon", "catapult", "shredder", "rocketcart" },
}
local KEEP_SECRETS = 3 * 24 * 3600

kablammo.SIZE, kablammo.FLEET, kablammo.PIECES, kablammo.ART = SIZE, FLEET, PIECES, ART

local function Other(seat)
    return 3 - seat
end

local function Cell(row, column)
    return row * SIZE + column
end

local function RowColumn(cell)
    return math.floor(cell / SIZE), cell % SIZE
end
kablammo.Cell, kablammo.RowColumn = Cell, RowColumn

-- A layout is five pieces as "cell" + "h" (across) or "v" (down): "01h06v42h58v83h".
function kablammo.PieceCells(cell, way, length)
    local row, column = RowColumn(cell)
    local list = {}
    for i = 0, length - 1 do
        local r, c = row + (way == "v" and i or 0), column + (way == "h" and i or 0)
        if r >= SIZE or c >= SIZE then
            return nil
        end
        list[#list + 1] = Cell(r, c)
    end
    return list
end

-- A sinking answer names the piece and where it lay: "s345h" is piece 3 at
-- square 45, across. The shooter's board draws the wreck from it.
function kablammo.SunkPiece(result)
    local index, cell, way = tostring(result or ""):match("^s([1-5])(%d%d)([hv])$")
    if not index then
        return nil
    end
    index, cell = tonumber(index), tonumber(cell)
    local cells = kablammo.PieceCells(cell, way, FLEET[index])
    if not cells then
        return nil
    end
    return index, cells, cell, way
end

function kablammo.ParseLayout(text)
    if type(text) ~= "string" or #text ~= #FLEET * 3 then
        return nil
    end
    local pieces, taken = {}, {}
    for index, length in ipairs(FLEET) do
        local cell, way = text:sub(index * 3 - 2, index * 3 - 1), text:sub(index * 3, index * 3)
        cell = cell:match("^%d%d$") and tonumber(cell)
        if not cell or (way ~= "h" and way ~= "v") then
            return nil
        end
        local cells = kablammo.PieceCells(cell, way, length)
        if not cells then
            return nil
        end
        for _, c in ipairs(cells) do
            if taken[c] then
                return nil
            end
            taken[c] = index
        end
        pieces[index] = { cell = cell, way = way, cells = cells }
    end
    return pieces, taken
end

function kablammo.LayoutText(pieces)
    local parts = {}
    for index, piece in ipairs(pieces) do
        parts[index] = string.format("%02d%s", piece.cell, piece.way)
    end
    return table.concat(parts)
end

function kablammo.RandomLayout(random)
    random = random or math.random
    while true do
        local pieces, taken, ok = {}, {}, true
        for index, length in ipairs(FLEET) do
            local placed
            for _ = 1, 200 do
                local way = random(2) == 1 and "h" or "v"
                local cells = kablammo.PieceCells(random(CELLS) - 1, way, length)
                local free = cells ~= nil
                for _, c in ipairs(cells or {}) do
                    if taken[c] then free = false end
                end
                if free then
                    for _, c in ipairs(cells) do taken[c] = index end
                    placed = { cell = cells[1], way = way, cells = cells }
                    break
                end
            end
            if not placed then
                ok = false
                break
            end
            pieces[index] = placed
        end
        if ok then
            return kablammo.LayoutText(pieces), pieces
        end
    end
end

-- Two independent rolling hashes, so finding another layout with the same print is impractical.
function kablammo.Fingerprint(layout, salt)
    local text = tostring(layout) .. "." .. tostring(salt)
    local a, b = 7, 11
    for i = 1, #text do
        local byte = text:byte(i)
        a = (a * 31 + byte) % 4294967291
        b = (b * 131 + byte * 7) % 2147483629
    end
    return string.format("%08x%08x", a, b)
end

-- Where each player's own layout is kept between reloads, on their own character only.
local function Secrets()
    ns.charDB = ns.charDB or {}
    ns.charDB.kablammo = ns.charDB.kablammo or {}
    return ns.charDB.kablammo
end

function kablammo.Secret(state, seat)
    return Secrets()[state.key .. "-" .. seat]
end

-- Keeps a layout for this game and returns the Ready move that commits to it.
-- Once kept, it can't be replaced: the pieces are locked.
function kablammo.Commit(state, seat, layout)
    local secrets = Secrets()
    local now = time and time() or 0
    for key, secret in pairs(secrets) do
        if now - (secret.at or 0) > KEEP_SECRETS then secrets[key] = nil end
    end
    local key = state.key .. "-" .. seat
    if not secrets[key] then
        local salt = string.format("%06x%06x", math.random(0, 0xffffff), math.random(0, 0xffffff))
        secrets[key] = { layout = layout, salt = salt, at = now }
    end
    return "r" .. kablammo.Fingerprint(secrets[key].layout, secrets[key].salt)
end

local function SunkCount(list)
    local count = 0
    for _, shot in ipairs(list) do
        if shot.result and shot.result:sub(1, 1) == "s" then count = count + 1 end
    end
    return count
end

-- Pieces a player still has afloat: five, less those sunk by the other player's shots.
function kablammo.Afloat(state, seat)
    return #FLEET - SunkCount(state.shots[Other(seat)])
end

function kablammo.ShotsAllowed(state, seat)
    return state.salvo and kablammo.Afloat(state, seat) or 1
end

local function ShotAt(state, seat, cell)
    for _, shot in ipairs(state.shots[seat]) do
        if shot.cell == cell then return shot end
    end
end
kablammo.ShotAt = ShotAt

-- The plus a Mega Bomb covers, minus squares off the board or already shot.
function kablammo.MegaCells(state, seat, center)
    local row, column = RowColumn(center)
    local list = {}
    for _, offset in ipairs({ { 0, 0 }, { -1, 0 }, { 1, 0 }, { 0, -1 }, { 0, 1 } }) do
        local r, c = row + offset[1], column + offset[2]
        if r >= 0 and r < SIZE and c >= 0 and c < SIZE and not ShotAt(state, seat, Cell(r, c)) then
            list[#list + 1] = Cell(r, c)
        end
    end
    return list
end

-- What a layout says about shots: "m" miss, "h" hit, or the sinking answer above.
function kablammo.Answers(layout, previous, cells)
    local pieces, taken = kablammo.ParseLayout(layout)
    if not pieces then
        return nil
    end
    local hit = {}
    for _, shot in ipairs(previous) do
        if shot.result and shot.result ~= "m" then hit[shot.cell] = true end
    end
    local answers = {}
    for i, cell in ipairs(cells) do
        local index = taken[cell]
        if not index then
            answers[i] = "m"
        else
            hit[cell] = true
            local afloat = false
            for _, c in ipairs(pieces[index].cells) do
                if not hit[c] then afloat = true end
            end
            answers[i] = afloat and "h"
                or string.format("s%d%02d%s", index, pieces[index].cell, pieces[index].way)
        end
    end
    return answers
end

-- Checks every answer a player gave against the layout they revealed: misses
-- off their pieces, hits on them, and exactly one sinking hit per piece that
-- went down, naming where that piece really lay.
function kablammo.Verify(state, seat, layout, salt)
    local pieces, taken = kablammo.ParseLayout(layout)
    if not pieces or kablammo.Fingerprint(layout, salt) ~= state.commits[seat] then
        return false
    end
    local answered = {}
    for _, shot in ipairs(state.shots[Other(seat)]) do
        if shot.result then
            answered[shot.cell] = shot.result
            local on = taken[shot.cell]
            if (shot.result == "m") ~= (on == nil) then
                return false
            end
        end
    end
    for index, piece in ipairs(pieces) do
        local hits, sinks = 0, 0
        for _, cell in ipairs(piece.cells) do
            local result = answered[cell]
            local sunk, _, at, way = kablammo.SunkPiece(result)
            if sunk == index and at == piece.cell and way == piece.way then
                sinks = sinks + 1
            elseif result and result ~= "h" then
                return false
            end
            if result then hits = hits + 1 end
        end
        if sinks ~= (hits == #piece.cells and 1 or 0) then
            return false
        end
    end
    return true
end

local function Parse(move)
    local kind, rest = tostring(move):match("^(%a)(.*)$")
    return kind, rest
end

local function CellList(text)
    local cells, seen = {}, {}
    for token in (text .. ","):gmatch("([^,]*),") do
        local cell = token:match("^%d%d?$") and tonumber(token)
        if not cell or cell >= CELLS or seen[cell] then
            return nil
        end
        seen[cell] = true
        cells[#cells + 1] = cell
    end
    return cells
end

function kablammo.New(seatCount, first, seed, _, mode, rules)
    rules = rules or ns.TableRules("kablammo")
    return {
        mode = ns.GameMode("kablammo", mode), salvo = rules.salvo, mega = rules.mega,
        key = tostring(seed or 0), first = first or 1, turn = first or 1, phase = "setup",
        commits = {}, ready = {}, shots = { {}, {} }, megaUsed = {}, reveals = {}, bad = {},
    }
end

function kablammo.Pending(state)
    local pending = state.pending
    if not pending then
        return nil
    end
    local list = {}
    for _, shot in ipairs(state.shots[pending]) do
        if not shot.result then list[#list + 1] = shot.cell end
    end
    return pending, list
end

function kablammo.Turn(state)
    if state.result then
        return nil
    elseif state.phase == "setup" then
        return not state.ready[1] and 1 or (not state.ready[2] and 2 or nil)
    elseif state.phase == "reveal" then
        return state.reveals[1] == nil and 1 or (state.reveals[2] == nil and 2 or nil)
    elseif state.pending then
        return Other(state.pending)
    end
    return state.turn
end

-- The moves a player's own addon makes for them: sending Ready once it's their
-- turn to (moves go one at a time), answering shots, and the final reveal.
function kablammo.Automatic(state, seat)
    if kablammo.Turn(state) ~= seat then
        return false
    elseif state.phase == "setup" then
        return kablammo.Secret(state, seat) ~= nil
    end
    return state.phase == "reveal" or state.pending ~= nil
end

function kablammo.Legal(state, seat, move)
    if state.result or (seat ~= 1 and seat ~= 2) then
        return false
    end
    local kind, rest = Parse(move)
    if kind == "r" then
        return state.phase == "setup" and kablammo.Turn(state) == seat and rest:match("^%x+$") ~= nil and #rest == 16
    elseif state.phase == "reveal" then
        return kind == "v" and kablammo.Turn(state) == seat and (rest == "x" or rest:match("^%w+%.%x+$") ~= nil)
    elseif state.phase ~= "play" then
        return false
    end
    if kind == "a" then
        local shooter, cells = kablammo.Pending(state)
        if not shooter or seat ~= Other(shooter) then
            return false
        end
        local sunk, hit = {}, {}
        for _, shot in ipairs(state.shots[shooter]) do
            if shot.result then
                local index = kablammo.SunkPiece(shot.result)
                if index then sunk[index] = true end
                if shot.result ~= "m" then hit[shot.cell] = true end
            end
        end
        local tokens = {}
        for token in (rest .. ","):gmatch("([^,]*),") do
            if token ~= "m" and token ~= "h" and not kablammo.SunkPiece(token) then
                return false
            end
            tokens[#tokens + 1] = token
        end
        if #tokens ~= #cells then
            return false
        end
        for i, token in ipairs(tokens) do
            if token ~= "m" then hit[cells[i]] = true end
        end
        -- A sunk piece must cover the square that sank it, and every one of its squares must be a hit.
        for i, token in ipairs(tokens) do
            local index, pieceCells = kablammo.SunkPiece(token)
            if index then
                if sunk[index] then return false end
                sunk[index] = true
                local covers = false
                for _, c in ipairs(pieceCells) do
                    if not hit[c] then return false end
                    if c == cells[i] then covers = true end
                end
                if not covers then return false end
            end
        end
        return true
    end
    if state.pending or state.turn ~= seat then
        return false
    end
    if kind == "f" then
        local cells = CellList(rest)
        if not cells or #cells ~= kablammo.ShotsAllowed(state, seat) then
            return false
        end
        for _, cell in ipairs(cells) do
            if ShotAt(state, seat, cell) then return false end
        end
        return true
    elseif kind == "b" then
        local center = rest:match("^%d%d?$") and tonumber(rest)
        return state.mega and not state.megaUsed[seat] and center ~= nil and center < CELLS
            and not ShotAt(state, seat, center)
    end
    return false
end

local function Finish(state)
    local winner = state.winner
    if state.bad[winner] then
        state.result = { winner = Other(winner), reason = "mismatch", flagged = winner }
    else
        state.result = { winner = winner, reason = "sunk", flagged = state.bad[Other(winner)] and Other(winner) or nil }
    end
end

function kablammo.Apply(state, seat, move)
    local kind, rest = Parse(move)
    if kind == "r" then
        state.ready[seat], state.commits[seat] = true, rest
        if state.ready[1] and state.ready[2] then
            state.phase, state.turn = "play", state.first
        end
    elseif kind == "f" or kind == "b" then
        local cells = kind == "f" and CellList(rest) or kablammo.MegaCells(state, seat, tonumber(rest))
        table.sort(cells)
        if kind == "b" then state.megaUsed[seat] = true end
        state.last = { seat = seat, cells = cells, mega = kind == "b" or nil }
        for _, cell in ipairs(cells) do
            table.insert(state.shots[seat], { cell = cell })
        end
        state.pending = seat
    elseif kind == "a" then
        local shooter = state.pending
        local tokens = {}
        for token in (rest .. ","):gmatch("([^,]*),") do tokens[#tokens + 1] = token end
        local i = 0
        for _, shot in ipairs(state.shots[shooter]) do
            if not shot.result then
                i = i + 1
                shot.result = tokens[i]
            end
        end
        state.pending = nil
        if SunkCount(state.shots[shooter]) >= #FLEET then
            state.phase, state.winner = "reveal", shooter
        else
            state.turn = Other(shooter)
        end
    elseif kind == "v" then
        local layout, salt = rest:match("^(%w+)%.(%x+)$")
        state.reveals[seat] = layout or "x"
        state.bad[seat] = not kablammo.Verify(state, seat, layout, salt) or nil
        if state.reveals[1] and state.reveals[2] then
            Finish(state)
        end
    end
end

-- The move a player's own addon makes for them when it's their turn to answer or reveal.
function kablammo.AutoMove(state, seat)
    local secret = kablammo.Secret(state, seat)
    if state.phase == "setup" then
        return secret and ("r" .. kablammo.Fingerprint(secret.layout, secret.salt))
    elseif state.phase == "reveal" then
        return secret and ("v" .. secret.layout .. "." .. secret.salt) or "vx"
    end
    local shooter, cells = kablammo.Pending(state)
    if not shooter or not secret then
        return nil
    end
    local answered = {}
    for _, shot in ipairs(state.shots[shooter]) do
        if shot.result then answered[#answered + 1] = shot end
    end
    return "a" .. table.concat(kablammo.Answers(secret.layout, answered, cells), ",")
end

function kablammo.Result(state)
    return state.result
end

function kablammo.ResultReason(result)
    if not result then
        return nil
    elseif result.reason == "mismatch" then
        return "The fleet that sank the other didn't match its fingerprint or answers, so the win goes the other way."
    elseif result.reason == "sunk" then
        return result.flagged and "Sank the whole fleet, but the losing fleet didn't match its fingerprint or answers."
            or "Sank the whole fleet."
    end
end

function kablammo.Note(state)
    if state.result and state.result.flagged then
        return "A revealed fleet didn't match its fingerprint or answers."
    end
end

function kablammo.SeatName(state, seat)
    if state.phase == "setup" then
        return state.ready[seat] and "Ready" or "Placing"
    end
    local afloat = kablammo.Afloat(state, seat)
    return afloat == 1 and "1 piece afloat" or (afloat .. " pieces afloat")
end

function kablammo.PieceName(state, index)
    return (PIECES[state.mode] or PIECES.harbor)[index]
end

-- mode;salvo;mega;key;first;turn;phase;commits;ready;shots1;shots2;pending;megaUsed;reveals;bad;winner;result;last;wrecks
-- Each player's shots are a 100-letter grid: "." not shot, "?" waiting, "m", "h", or the sunk piece's number.
-- Wrecks are where each sunk piece lay, "345h" per piece, for both players: "345h/".
local function SaveShots(list)
    local grid = {}
    for cell = 1, CELLS do grid[cell] = "." end
    for _, shot in ipairs(list) do
        local result = shot.result or "?"
        grid[shot.cell + 1] = result:sub(1, 1) == "s" and result:sub(2, 2) or result
    end
    return table.concat(grid)
end

local function LoadShots(text)
    if #text ~= CELLS then
        return nil
    end
    local list = {}
    for cell = 0, CELLS - 1 do
        local mark = text:sub(cell + 1, cell + 1)
        if mark == "?" then
            list[#list + 1] = { cell = cell }
        elseif mark == "m" or mark == "h" then
            list[#list + 1] = { cell = cell, result = mark }
        elseif mark:match("^[1-5]$") then
            list[#list + 1] = { cell = cell, result = "s" .. mark }
        elseif mark ~= "." then
            return nil
        end
    end
    return list
end

local function SaveLast(last)
    if not last then
        return "-"
    end
    local cells = {}
    for i, cell in ipairs(last.cells) do cells[i] = cell end
    return last.seat .. "-" .. table.concat(cells, ".") .. (last.mega and "-b" or "")
end

local function LoadLast(text)
    local seat, cells, mega = text:match("^(%d)%-([%d%.]*)(%-?b?)$")
    if not seat then
        return nil
    end
    local list = {}
    for cell in cells:gmatch("%d+") do list[#list + 1] = tonumber(cell) end
    return { seat = tonumber(seat), cells = list, mega = mega == "-b" or nil }
end

local function SaveWrecks(list)
    local wrecks = {}
    for _, shot in ipairs(list) do
        if kablammo.SunkPiece(shot.result) then wrecks[#wrecks + 1] = shot.result:sub(2) end
    end
    table.sort(wrecks)
    return table.concat(wrecks)
end

local function LoadWrecks(list, text)
    local at = {}
    for wreck in text:gmatch("%d%d%d[hv]") do at[wreck:sub(1, 1)] = wreck end
    for _, shot in ipairs(list) do
        local index = shot.result and shot.result:match("^s(%d)$")
        if index then
            if not at[index] then return false end
            shot.result = "s" .. at[index]
            if not kablammo.SunkPiece(shot.result) then return false end
        end
    end
    return true
end

local function Pair(t, encode)
    return (t[1] and encode(t[1]) or "-") .. "/" .. (t[2] and encode(t[2]) or "-")
end

function kablammo.Save(state)
    local result = "-"
    if state.result then
        result = state.result.winner and ("w" .. state.result.winner .. "," .. state.result.reason .. ","
            .. (state.result.flagged or 0)) or (state.result.abandoned and "a" or "-")
    end
    local function Yes() return "1" end
    return table.concat({
        state.mode, state.salvo and 1 or 0, state.mega and 1 or 0, state.key, state.first, state.turn, state.phase,
        Pair(state.commits, tostring), Pair(state.ready, Yes), SaveShots(state.shots[1]), SaveShots(state.shots[2]),
        state.pending or 0, Pair(state.megaUsed, Yes), Pair(state.reveals, tostring), Pair(state.bad, Yes),
        state.winner or 0, result, SaveLast(state.last),
        SaveWrecks(state.shots[1]) .. "/" .. SaveWrecks(state.shots[2]),
    }, ";")
end

local function LoadPair(text, decode)
    local a, b = tostring(text):match("^([^/]*)/([^/]*)$")
    if not a then
        return nil
    end
    return { a ~= "-" and decode(a) or nil, b ~= "-" and decode(b) or nil }
end

function kablammo.Load(text)
    if type(text) ~= "string" then
        return nil
    end
    local f = {}
    for field in (text .. ";"):gmatch("([^;]*);") do f[#f + 1] = field end
    if #f ~= 19 or not ns.KnowsMode("kablammo", f[1]) then
        return nil
    end
    local function Same(value) return value end
    local function Yes() return true end
    local state = {
        mode = f[1], salvo = f[2] == "1", mega = f[3] == "1", key = f[4], first = tonumber(f[5]),
        turn = tonumber(f[6]), phase = f[7], commits = LoadPair(f[8], Same), ready = LoadPair(f[9], Yes),
        shots = { LoadShots(f[10]), LoadShots(f[11]) }, pending = tonumber(f[12]) ~= 0 and tonumber(f[12]) or nil,
        megaUsed = LoadPair(f[13], Yes), reveals = LoadPair(f[14], Same), bad = LoadPair(f[15], Yes),
        winner = tonumber(f[16]) ~= 0 and tonumber(f[16]) or nil, last = f[18] ~= "-" and LoadLast(f[18]) or nil,
    }
    if not state.first or not state.turn or not state.commits or not state.ready or not state.shots[1]
        or not state.shots[2] or not state.megaUsed or not state.reveals or not state.bad then
        return nil
    end
    local wrecks1, wrecks2 = f[19]:match("^([%dhv]*)/([%dhv]*)$")
    if not wrecks1 or not LoadWrecks(state.shots[1], wrecks1) or not LoadWrecks(state.shots[2], wrecks2) then
        return nil
    end
    local winner, reason, flagged = f[17]:match("^w(%d),(%a+),(%d)$")
    if winner then
        state.result = { winner = tonumber(winner), reason = reason, flagged = flagged ~= "0" and tonumber(flagged) or nil }
    elseif f[17] == "a" then
        state.result = { abandoned = true }
    end
    return state
end

kablammo.rules = {
    { "Setting up", "Place your five pieces on your own grid: click a piece to pick it up, click a square to put it down, and right-click to turn it. Shuffle places them at random. Click Ready when you're happy. Once both players are ready, the pieces are locked in for the rest of the game." },
    { "Firing", "Take turns picking a square on your opponent's grid. Their addon answers right away: a miss, a hit, or a sunk piece when its last square is hit. A sunk piece shows as a wreck where it lay, and the strip under each grid tracks which pieces are still afloat. Sink all five of their pieces to win." },
    { "Salvo", "With Salvo on, you fire one shot for each of your pieces still afloat, all at once. Losing pieces means fewer shots." },
    { "Mega Bomb", "With Mega Bomb on, each player gets one, shown by the bomb icon. It hits a square and the four around it, and uses your whole turn." },
    { "Fair play", "Ready sends only a fingerprint of your layout, so nobody can see where your pieces are. When the game ends, both layouts are revealed and checked against their fingerprints and every answer given. If anything doesn't match, everyone at the table is told." },
}

ns.RegisterGame("kablammo", kablammo)
