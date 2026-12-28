local _, ns = ...
local style, parts, cards, kit = ns.style, ns.parts, ns.cards, ns.tablekit
local chess = ns.games.chess

local SQUARE, PAD = 44, 12
local STRIP, LIST_WIDTH = 22, 168
local VALUES = { p = 1, n = 3, b = 3, r = 5, q = 9, k = 0 }
local SHORT_REASONS = {
    checkmate = "Checkmate", stalemate = "Stalemate", material = "Dead position", fifty = "Fifty-move rule",
    repetition = "Repetition", agreement = "Draw agreed",
}
local NAMES = { k = "king", q = "queen", r = "rook", b = "bishop", n = "knight", p = "pawn" }
local WHITE_FILL, WHITE_LINE = { 0.97, 0.96, 1 }, { 0.08, 0.05, 0.11 }
local BLACK_FILL = { 0.055, 0.025, 0.08 }
local CHECK = { 0.92, 0.25, 0.25 }

-- The Modern look: the board in its frame, plaques and trays on the left, the
-- scoresheet on the right, all in a room. Measured from the top left.
local MW, MH = 900, 584
local MSQ, RIM = 62, 34
local MX, MY = (MW - MSQ * 8) / 2, (MH - MSQ * 8) / 2
local SIDE_X, SIDE_W = 18, 142
local SHEET_X, SHEET_Y, SHEET_W, SHEET_H = 740, 24, 144, 536
local ROWS, ROW_H = 18, 26
local SLIDE, FADE = 0.18, 0.3
local INK = { 0.16, 0.15, 0.32 }
local ROOM = "terrace"
local ROOM_BOARDS = { cardroom = "leather", lounge = "marble", tavern = "inlay", felden = "slate", terrace = "starlight" }
local ROOM_SETS = { cardroom = "cafe-wood", lounge = "slim-marble", tavern = "staunton-wood", felden = "crystal",
    terrace = "staunton-marble" }
local SURFACES = { { "leather", "Card Room leather" }, { "marble", "Lounge marble" }, { "inlay", "Tavern inlay" },
    { "slate", "Eldritch slate" }, { "starlight", "Celestial starlight" }, { "ice", "Frosted glass" } }
local SETS = { { "staunton-wood", "Staunton, wood" }, { "staunton-marble", "Staunton, marble" },
    { "cafe-wood", "Café, wood" }, { "slim-marble", "Slim, marble" }, { "slim-metal", "Slim, brass and pewter" },
    { "crystal", "Crystal" }, { "fantasy", "Fantasy" } }
-- Each board's moves panel: the writing, the title, the rule under it, the row lines, the numbers.
local SHEETS = {
    inlay = { ink = { 0.93, 0.93, 0.88 }, title = { 0.96, 0.9, 0.7 }, rule = { 0.93, 0.93, 0.88, 0.7 },
        line = { 1, 1, 1, 0.13 }, number = { 0.68, 0.7, 0.66 } },
    leather = { ink = { 0.16, 0.15, 0.32 }, title = { 0.45, 0.16, 0.12 }, rule = { 0.45, 0.16, 0.12, 0.8 },
        line = { 0.71, 0.75, 0.84, 0.9 }, number = { 0.47, 0.43, 0.39 } },
    marble = { ink = { 0.26, 0.13, 0.36 }, title = { 0.55, 0.22, 0.5 }, rule = { 0.86, 0.59, 0.81, 0.85 },
        line = { 0.86, 0.79, 0.89, 0.9 }, number = { 0.52, 0.45, 0.54 } },
    slate = { ink = { 0.58, 1, 0.42 }, title = { 0.47, 1, 0.31 }, rule = { 0.47, 1, 0.31, 0.6 },
        line = { 0.47, 1, 0.31, 0.15 }, number = { 0.42, 0.62, 0.38 } },
    starlight = { ink = { 0.92, 0.88, 1 }, title = { 0.8, 0.67, 1 }, rule = { 0.8, 0.67, 1, 0.7 },
        line = { 0.8, 0.67, 1, 0.15 }, number = { 0.62, 0.56, 0.8 } },
    ice = { ink = { 0.1, 0.2, 0.42 }, title = { 0.2, 0.34, 0.6 }, rule = { 0.3, 0.45, 0.75, 0.7 },
        line = { 0.45, 0.6, 0.85, 0.4 }, number = { 0.36, 0.44, 0.58 } },
}
local COORDS = { inlay = { 0.9, 0.78, 0.59 }, marble = { 0.27, 0.2, 0.31 }, slate = { 0.59, 0.94, 0.47 },
    leather = { 0.94, 0.86, 0.67 }, ice = { 0.86, 0.92, 1 }, starlight = { 0.86, 0.8, 1 } }
local TRIM = { inlay = { 0.77, 0.6, 0.28 }, marble = { 0.93, 0.55, 0.86 }, slate = { 0.43, 0.86, 0.24 },
    leather = { 0.82, 0.67, 0.31 }, ice = { 0.67, 0.82, 1 }, starlight = { 0.78, 0.63, 1 } }
local GRID = { slate = { 0.47, 1, 0.31 } }
local LAST = { inlay = { 1, 0.55, 0.12 }, marble = { 0.93, 0.55, 0.86 }, slate = { 0.43, 0.86, 0.24 },
    leather = { 0.86, 0.32, 0.2 }, ice = { 0.45, 0.72, 1 }, starlight = { 0.45, 0.85, 1 } }

local function Choices(first, list)
    local choices = { { "room", first } }
    for _, item in ipairs(list) do choices[#choices + 1] = item end
    return choices
end

chess.options = {
    { key = "look", label = "Look", default = "modern", choices = { { "modern", "Modern" }, { "classic", "Classic" } } },
    { key = "room", label = "Room", default = ROOM, choices = cards.RoomList(), look = "modern" },
    { key = "surface", label = "Board", default = "room", choices = Choices("Match the room", SURFACES), look = "modern" },
    { key = "set", label = "Pieces", default = "room", choices = Choices("Match the room", SETS), look = "modern" },
    { key = "pieces", label = "Piece style", default = "staunton", look = "classic",
        choices = { { "staunton", "Staunton" }, { "classic", "Classic" }, { "shard", "Mali Shard" }, { "arcane", "Celestial" } } },
    { key = "board", label = "Board colors", default = "midnight", choices = ns.BoardChoices(), look = "classic" },
    { key = "notation", label = "Move notation", default = "icons", look = "classic",
        choices = { { "icons", "Piece icons" }, { "letters", "Letters" } } },
    { key = "hints", label = "Show where pieces can move", default = true, divider = true },
    { key = "lastMove", label = "Highlight the last move", default = true },
    { key = "coords", label = "Show board coordinates", default = true },
    { key = "flip", label = "Flip the board", default = false },
    { key = "voices", label = "Character voices", default = true },
    { key = "chatter", label = "Jester chatter at practice", default = true },
}

local function PiecePath(piece, layer)
    local set = ns.GameOption("chess", "pieces")
    return style.MEDIA .. "chess\\" .. set .. "-" .. NAMES[piece:lower()] .. "-" .. layer
end

local function Modern(name)
    return style.MEDIA .. "chess\\modern\\" .. name
end

-- The board you've chosen, for the lobby's little copy of it: the modern
-- look's squares, rim and trim, or the classic look's colours.
function chess.ChosenBoard()
    if ns.GameOption("chess", "look") == "classic" then
        local light, dark, edge = ns.BoardPalette(ns.GameOption("chess", "board"))
        return { light = light, dark = dark, edge = edge }
    end
    local roomKey = ns.GameOption("chess", "room")
    if not ROOM_BOARDS[roomKey] then roomKey = ROOM end
    local surface = ns.GameOption("chess", "surface")
    if not COORDS[surface] then surface = ROOM_BOARDS[roomKey] end
    return { squares = Modern("board-" .. surface), rim = Modern("rim-" .. surface), edge = TRIM[surface] }
end

local function PaintPiece(holder, piece, edge)
    if not piece then
        holder.fill:Hide()
        holder.line:Hide()
        holder.glow:Hide()
        return
    end
    local white = piece:upper() == piece
    parts.Art(holder.fill, PiecePath(piece, "fill"))
    parts.Art(holder.line, PiecePath(piece, "line"))
    parts.Art(holder.glow, PiecePath(piece, "glow"))
    local fill = white and WHITE_FILL or BLACK_FILL
    local line = white and WHITE_LINE or edge
    holder.fill:SetVertexColor(fill[1], fill[2], fill[3])
    holder.line:SetVertexColor(line[1], line[2], line[3])
    holder.glow:SetVertexColor(edge[1], edge[2], edge[3], 0.7)
    holder.fill:Show()
    holder.line:Show()
    holder.glow:SetShown(not white)
end

local function PieceLayers(parent, size, layer)
    local holder = {}
    holder.glow = parent:CreateTexture(nil, layer or "ARTWORK", nil, 1)
    holder.fill = parent:CreateTexture(nil, layer or "ARTWORK", nil, 2)
    holder.line = parent:CreateTexture(nil, layer or "ARTWORK", nil, 3)
    for _, texture in pairs(holder) do
        texture:SetSize(size, size)
        texture:SetPoint("CENTER")
    end
    return holder
end

-- A turned piece in the Modern set, or nothing.
local function PaintModel(texture, piece, set)
    texture:SetShown(piece ~= nil)
    if piece then
        local side = piece:upper() == piece and "white" or "black"
        parts.Art(texture, Modern(set .. "-" .. side .. "-" .. NAMES[piece:lower()]))
    end
end

-- The lesson colours: gold for the move, red for an attack or a target, blue for a defence.
-- The lesson colours on each board, chosen to stand out from both its squares and its pieces:
-- a move to make, a piece under attack, a piece defended; and how much the lines' light
-- adds, less on the pale boards, where added light would only wash a line out.
local TEACH = {
    starlight = { move = { 0.31, 0.88, 1 }, attack = { 1, 0.27, 0.45 }, defend = { 0.55, 1, 0.4 }, bloom = 0.85 },
    slate = { move = { 1, 0.79, 0.29 }, attack = { 1, 0.33, 0.26 }, defend = { 0.37, 0.8, 1 }, bloom = 0.85 },
    inlay = { move = { 0.18, 0.86, 1 }, attack = { 1, 0.2, 0.4 }, defend = { 0.45, 1, 0.45 }, bloom = 0.55 },
    marble = { move = { 0, 0.7, 1 }, attack = { 1, 0.2, 0.3 }, defend = { 0.2, 0.85, 0.4 }, bloom = 0.4 },
    leather = { move = { 0.25, 0.68, 1 }, attack = { 1, 0.25, 0.2 }, defend = { 0.8, 0.4, 1 }, bloom = 0.45 },
    ice = { move = { 1, 0.6, 0.1 }, attack = { 1, 0.2, 0.35 }, defend = { 0.25, 0.85, 0.45 }, bloom = 0.4 },
}
chess.teachColors = TEACH

-- Teaching arrows lie on top of the pieces but start and end clear of them. How close an
-- arrow may come to a piece, in pixels from its square's centre, by the piece and the side of
-- it the arrow is on (n is above it on screen): the tail is the round end leaving the piece,
-- the head the point coming in. Measured against every set's pieces (tests/arrow_reach.py).
local ARROW_REACH = {
    p = { tail = { n = 21, ne = 28.5, e = 20, se = 38.5, s = 37.5, sw = 38.5, w = 20, nw = 22 },
        head = { n = 17.5, ne = 24, e = 16, se = 35.5, s = 33, sw = 35.5, w = 16, nw = 18 } },
    n = { tail = { n = 37.5, ne = 26, e = 22, se = 38.5, s = 37.5, sw = 38.5, w = 30.5, nw = 33 },
        head = { n = 33.5, ne = 23, e = 17.5, se = 35.5, s = 33, sw = 35.5, w = 26, nw = 29 } },
    b = { tail = { n = 31.5, ne = 27, e = 21.5, se = 38.5, s = 37.5, sw = 38.5, w = 21.5, nw = 24.5 },
        head = { n = 27.5, ne = 25, e = 17.5, se = 35.5, s = 33, sw = 35.5, w = 17.5, nw = 20.5 } },
    r = { tail = { n = 31.5, ne = 31.5, e = 25.5, se = 38.5, s = 37.5, sw = 38.5, w = 25.5, nw = 31.5 },
        head = { n = 27.5, ne = 27, e = 21, se = 35.5, s = 33, sw = 35.5, w = 21, nw = 27 } },
    q = { tail = { n = 33.5, ne = 31, e = 23, se = 38.5, s = 37.5, sw = 38.5, w = 23, nw = 31 },
        head = { n = 29, ne = 27, e = 19, se = 35.5, s = 33, sw = 35.5, w = 19, nw = 28 } },
    k = { tail = { n = 37.5, ne = 33.5, e = 23.5, se = 38.5, s = 37.5, sw = 38.5, w = 23.5, nw = 31.5 },
        head = { n = 33.5, ne = 32, e = 19, se = 35.5, s = 33, sw = 35.5, w = 19, nw = 30 } },
}
-- Into an empty square the head reaches a little way in, or further on a short arrow so
-- it still reads as one; and an arrow is never shorter than ARROW_MIN.
local ARROW_EMPTY, ARROW_SHORT, ARROW_MIN = 15.5, 36, 24

-- The arrow pictures (art/make_chess_school.py makes the same lists).
local ARROW_LENGTHS, GLOW_LENGTHS = {}, {}
for i = 0, 29 do ARROW_LENGTHS[#ARROW_LENGTHS + 1] = math.floor(24 * 1.12 ^ i + 0.5) end
for i = 0, 15 do GLOW_LENGTHS[#GLOW_LENGTHS + 1] = math.floor(24 * 1.25 ^ i + 0.5) end
local ARROW_TURNS = { 29, 33, 37, 41, 45 }
chess.arrowArt = { lengths = ARROW_LENGTHS, glows = GLOW_LENGTHS, turns = ARROW_TURNS }

-- The centre of a square on the board as it's drawn, from the board's top left.
local function Spot(name, flipped)
    local sq = chess.Parse(name)
    local file, rank = (sq - 21) % 10, math.floor((sq - 21) / 10)
    local column, row = flipped and 7 - file or file, flipped and rank or 7 - rank
    return MX + (column + 0.5) * MSQ, MY + (row + 0.5) * MSQ
end

local function Sign(v)
    return v > 0.25 and 1 or (v < -0.25 and -1 or 0)
end

local function Side(x, y)
    return (Sign(y) < 0 and "n" or Sign(y) > 0 and "s" or "") .. (Sign(x) > 0 and "e" or Sign(x) < 0 and "w" or "")
end

local function Unit(from, to)
    local x, y = to[1] - from[1], to[2] - from[2]
    local length = math.sqrt(x * x + y * y)
    return { x / length, y / length }, length
end

-- A teaching arrow through the squares given: two for a line, three for a knight's L (its
-- long leg first). piece(name) says what stands on a square, if anything. Gives the points
-- the arrow runs through, tail to tip, and for a knight the long leg's way (a) and the short
-- leg's (b) and its length.
function chess.Arrow(squares, flipped, piece)
    piece = piece or function() end
    local spots = {}
    for i, name in ipairs(squares) do
        local x, y = Spot(name, flipped)
        spots[i] = { x, y }
    end
    local first, last = squares[1], squares[#squares]
    local out = Unit(spots[1], spots[2])
    local into, gap = Unit(spots[#spots - 1], spots[#spots])
    local mover, target = piece(first), piece(last)
    local tail = mover and ARROW_REACH[mover].tail[Side(out[1], out[2])] or ARROW_EMPTY
    local head = target and ARROW_REACH[target].head[Side(-into[1], -into[2])] or ARROW_EMPTY
    if #spots == 3 then
        local turn = ARROW_TURNS[1]
        for _, h in ipairs(ARROW_TURNS) do
            if h <= gap - head then turn = h end
        end
        local corner = spots[2]
        return { knight = true, a = out, b = into, turn = turn,
            points = { { spots[1][1] + out[1] * tail, spots[1][2] + out[2] * tail }, corner,
                { corner[1] + into[1] * turn, corner[2] + into[2] * turn } } }
    end
    if gap - tail - head < ARROW_SHORT and not target then
        head = math.max(0, gap - tail - ARROW_SHORT)
    end
    if gap - tail - head < ARROW_MIN then
        local shrink = math.max(0, gap - ARROW_MIN) / (tail + head)
        tail, head = tail * shrink, head * shrink
    end
    return { a = out, length = gap - tail - head,
        points = { { spots[1][1] + out[1] * tail, spots[1][2] + out[2] * tail },
            { spots[2][1] - out[1] * head, spots[2][2] - out[2] * head } } }
end

function chess.ArrowPoints(squares, flipped, piece)
    return chess.Arrow(squares, flipped, piece).points
end
chess.arrowSizes = { tube = 7, head = 21, tip = 17, reach = ARROW_REACH, empty = ARROW_EMPTY, least = ARROW_MIN }
-- Where the board puts things, for the chess school's panel and plaques.
chess.layout = { sideX = SIDE_X, sideW = SIDE_W, plaques = { top = 30, bottom = 510 }, square = MSQ, x = MX, y = MY,
    width = MW, height = MH }
chess.Modern = function(name) return style.MEDIA .. "chess\\modern\\" .. name end

local function Repeat(texture, path, width, height, tile)
    path = parts.File(path)
    if pcall(texture.SetTexture, texture, path, "REPEAT", "REPEAT") then
        texture:SetTexCoord(0, width / tile, 0, height / tile)
    else
        parts.Art(texture, path)
        texture:SetTexCoord(0, 1, 0, 1)
    end
end

function chess.Board(parent)
    local boardSize = SQUARE * 8
    local width = PAD + boardSize + PAD + LIST_WIDTH + PAD
    local height = PAD + STRIP + 4 + boardSize + 4 + STRIP + PAD
    local board = CreateFrame("Frame", nil, parent)
    board:SetSize(width, height)
    board.width, board.height = width, height
    board.classicSize = { width, height }
    style.Panel(board, 0.7)
    board.cells = {}

    local At, Layer = kit.Placing(board)

    board.room = cards.Room(board, MW - 2, MH - 2)
    board.room:SetPoint("CENTER")
    board.room:SetFrameLevel(board:GetFrameLevel())
    board.modern = Layer(1)

    local area = CreateFrame("Frame", nil, board)
    area:SetSize(boardSize, boardSize)
    area:SetPoint("TOPLEFT", PAD, -(PAD + STRIP + 4))
    area:SetFrameLevel(board:GetFrameLevel() + 3)
    local pieceLayer, flyLayer = Layer(6), Layer(10)
    local arrowLayer = Layer(8)
    board.arrowBits = {}
    -- A lamp over the board and a glow from under its frame. The chat's glass
    -- can start just below the board, so the glow there fades out sooner.
    local middleX, middleY = MX + MSQ * 4, MY + MSQ * 4
    local outer0, outer1, top0, top1 = MX - RIM - 1, MX + MSQ * 8 + RIM - 1, MY - RIM - 1, MY + MSQ * 8 + RIM - 1
    board.room:Focus({ x = middleX - 1, y = middleY - 1, w = (MSQ * 8 + 2 * RIM) * 1.45, h = (MSQ * 8 + 2 * RIM) * 1.35,
        lamps = { { 0.09, 0.14 }, { 0.91, 0.14 } },
        under = { outer0 + 10, top0 + 18, outer1 - 10, top1 - 12, { 100, 80, 100, 30 }, 0.42 } })
    board.shine = Layer(5):CreateTexture(nil, "BACKGROUND")
    board.shine:SetSize(MSQ * 8 * 1.7, MSQ * 8 * 1.7)
    board.shine:SetPoint("CENTER", board, "TOPLEFT", middleX, -middleY)
    board.room:Shine(board.shine, 0.12)

    -- Display position (column, row from the top) to the board square under it.
    local function SquareAt(column, row)
        if board.flipped then
            return chess.Square(7 - column, row)
        end
        return chess.Square(column, 7 - row)
    end

    for row = 0, 7 do
        for column = 0, 7 do
            local cell = CreateFrame("Button", nil, area)
            cell:SetSize(SQUARE, SQUARE)
            cell:SetPoint("TOPLEFT", column * SQUARE, -row * SQUARE)
            cell.column, cell.row = column, row
            cell.back = cell:CreateTexture(nil, "BACKGROUND")
            cell.back:SetAllPoints()
            cell.tint = cell:CreateTexture(nil, "BORDER")
            cell.tint:SetAllPoints()
            cell.tint:Hide()
            cell.teach = cell:CreateTexture(nil, "BORDER", nil, 2)
            cell.teach:SetAllPoints()
            parts.Art(cell.teach, Modern("teach-glow"))
            cell.teach:Hide()
            cell.frame = cell:CreateTexture(nil, "BORDER", nil, 3)
            cell.frame:SetAllPoints()
            parts.Art(cell.frame, Modern("teach-frame"))
            cell.frame:Hide()
            cell.bloom = cell:CreateTexture(nil, "BORDER", nil, 4)
            cell.bloom:SetAllPoints()
            parts.Art(cell.bloom, Modern("teach-bloom"))
            cell.bloom:SetBlendMode("ADD")
            cell.bloom:Hide()
            cell.alarm = cell:CreateTexture(nil, "BORDER", nil, 1)
            cell.alarm:SetPoint("CENTER")
            cell.alarm:SetSize(SQUARE, SQUARE)
            parts.Art(cell.alarm, style.Icon("disc"))
            cell.alarm:SetVertexColor(CHECK[1], CHECK[2], CHECK[3], 0.55)
            cell.alarm:Hide()
            cell.piece = PieceLayers(cell, SQUARE - 4)
            cell.dot = cell:CreateTexture(nil, "OVERLAY")
            cell.dot:SetSize(12, 12)
            cell.dot:SetPoint("CENTER")
            parts.Art(cell.dot, style.Icon("disc"))
            cell.dot:Hide()
            cell.ring = cell:CreateTexture(nil, "OVERLAY")
            cell.ring:SetAllPoints()
            parts.Art(cell.ring, style.Icon("frame-corners"))
            cell.ring:Hide()
            cell.pick = cell:CreateTexture(nil, "OVERLAY", nil, 1)
            cell.pick:SetAllPoints()
            parts.Art(cell.pick, style.Icon("frame-square"))
            cell.pick:Hide()
            cell.file = cell:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            style.Font(cell.file, 9, "medium")
            cell.file:SetPoint("BOTTOMRIGHT", -2, 2)
            cell.rank = cell:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            style.Font(cell.rank, 9, "medium")
            cell.rank:SetPoint("TOPLEFT", 2, -2)
            -- Modern pieces stand on their square and reach into the one behind,
            -- so nearer rows draw over farther ones.
            cell.shadow = pieceLayer:CreateTexture(nil, "BORDER")
            cell.shadow:SetSize(MSQ * 0.72, MSQ * 0.3)
            cell.shadow:SetPoint("CENTER", cell, "BOTTOM", 2, 9)
            parts.Art(cell.shadow, Modern("shadow"))
            cell.shadow:Hide()
            cell.model = pieceLayer:CreateTexture(nil, "ARTWORK", nil, row - 8)
            cell.model:SetSize(MSQ * 1.1, MSQ * 1.1)
            cell.model:SetPoint("BOTTOM", cell, "BOTTOM", 0, 1)
            cell.model:Hide()
            cell:SetScript("OnClick", function(self) board:Click(SquareAt(self.column, self.row)) end)
            board.cells[#board.cells + 1] = cell
        end
    end

    local function CellOf(sq)
        for _, cell in ipairs(board.cells) do
            if SquareAt(cell.column, cell.row) == sq then return cell end
        end
    end

    local function Strip(anchor, y)
        local strip = CreateFrame("Frame", nil, board)
        strip:SetSize(boardSize, STRIP)
        strip:SetPoint(anchor, area, anchor == "BOTTOMLEFT" and "TOPLEFT" or "BOTTOMLEFT", 0, y)
        strip.icons = {}
        for index = 1, 15 do
            local holder = CreateFrame("Frame", nil, strip)
            holder:SetSize(STRIP, STRIP)
            holder:SetPoint("LEFT", (index - 1) * (STRIP - 2), 0)
            holder.piece = PieceLayers(holder, STRIP)
            strip.icons[index] = holder
        end
        strip.lead = strip:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        style.Font(strip.lead, 11, "medium")
        strip.lead:SetTextColor(0.75, 0.73, 0.7)
        return strip
    end
    board.topStrip = Strip("BOTTOMLEFT", 4)
    board.bottomStrip = Strip("TOPLEFT", -4)

    board.list = parts.MoveList(board, LIST_WIDTH, boardSize)
    board.list:SetPoint("TOPLEFT", area, "TOPRIGHT", PAD, 0)
    board.moves = board.list.moves

    -- Modern: the frame around the squares ------------------------------------

    local modern = board.modern
    local function Box(region, x0, y0, x1, y1)
        region:ClearAllPoints()
        region:SetPoint("TOPLEFT", board, "TOPLEFT", x0, -y0)
        region:SetPoint("BOTTOMRIGHT", board, "TOPLEFT", x1, -y1)
    end

    local frame = { rims = {}, studs = {}, letters = {}, grid = {} }
    board.frame = frame
    local outer0, outer1 = MX - RIM, MX + MSQ * 8 + RIM
    local top0, top1 = MY - RIM, MY + MSQ * 8 + RIM
    frame.shadow = modern:CreateTexture(nil, "BACKGROUND")
    Box(frame.shadow, outer0 - 6, top0 + 2, outer1 + 14, top1 + 18)
    frame.shadow:SetColorTexture(0, 0, 0, 0.35)
    for i, box in ipairs({ { outer0, top0, outer1, MY }, { outer0, MY + MSQ * 8, outer1, top1 },
        { outer0, MY, MX, MY + MSQ * 8 }, { MX + MSQ * 8, MY, outer1, MY + MSQ * 8 } }) do
        local rim = modern:CreateTexture(nil, "ARTWORK")
        Box(rim, box[1], box[2], box[3], box[4])
        rim.w, rim.h = box[3] - box[1], box[4] - box[2]
        frame.rims[i] = rim
    end
    frame.edge = modern:CreateTexture(nil, "ARTWORK", nil, 1)
    Box(frame.edge, MX - 3, MY - 3, MX + MSQ * 8 + 3, MY + MSQ * 8 + 3)
    for i, corner in ipairs({ { outer0, top0 }, { outer1, top0 }, { outer0, top1 }, { outer1, top1 } }) do
        local stud = modern:CreateTexture(nil, "OVERLAY")
        stud:SetSize(RIM * 0.62, RIM * 0.62)
        At(stud, corner[1] + (i % 2 == 1 and RIM / 2 or -RIM / 2), corner[2] + (i <= 2 and RIM / 2 or -RIM / 2))
        stud:SetTexCoord(0, 0.25, 0.75, 1)
        frame.studs[i] = stud
    end
    for i = 1, 8 do
        for _, spot in ipairs({ { "top", MX + (i - 0.5) * MSQ, MY - RIM / 2 }, { "bottom", MX + (i - 0.5) * MSQ, top1 - RIM / 2 },
            { "left", outer0 + RIM / 2, MY + (i - 0.5) * MSQ }, { "right", outer1 - RIM / 2, MY + (i - 0.5) * MSQ } }) do
            local text = kit.Text(modern, 13, false)
            text:SetJustifyH("CENTER")
            At(text, spot[2], spot[3])
            text.edge, text.index = spot[1], i
            frame.letters[#frame.letters + 1] = text
        end
    end
    for i = 0, 8 do
        for _, vertical in ipairs({ true, false }) do
            local line = modern:CreateTexture(nil, "OVERLAY", nil, 1)
            if vertical then
                Box(line, MX + i * MSQ - 1, MY, MX + i * MSQ + 1, MY + MSQ * 8)
            else
                Box(line, MX, MY + i * MSQ - 1, MX + MSQ * 8, MY + i * MSQ + 1)
            end
            line:SetBlendMode("ADD")
            frame.grid[#frame.grid + 1] = line
        end
    end

    -- Modern: plaques, trays and the scoresheet --------------------------------

    local function Plaque(y)
        local plaque = { y = y }
        plaque.back = modern:CreateTexture(nil, "ARTWORK")
        Box(plaque.back, SIDE_X - 6, y - 4, SIDE_X + SIDE_W + 6, y + 48)
        plaque.back:SetTexCoord(0, 1, 0, 0.25)
        plaque.glow = modern:CreateTexture(nil, "OVERLAY")
        plaque.glow:SetSize(30, 30)
        At(plaque.glow, SIDE_X + 18, y + 22)
        plaque.glow:SetTexCoord(0.25, 0.5, 0.75, 1)
        plaque.glow:SetBlendMode("ADD")
        plaque.name = kit.Text(modern, 16, false)
        plaque.name:SetJustifyH("LEFT")
        plaque.name:SetPoint("LEFT", board, "TOPLEFT", SIDE_X + 34, -(y + 22))
        plaque.name:SetWidth(SIDE_W - 42)
        plaque.name:SetWordWrap(false)
        return plaque
    end

    local function Tray(y)
        local tray = { y = y, icons = {} }
        tray.back = modern:CreateTexture(nil, "ARTWORK")
        Box(tray.back, SIDE_X - 6, y - 4, SIDE_X + SIDE_W + 6, y + 104)
        tray.back:SetTexCoord(0, 1, 0.25, 0.75)
        for index = 1, 16 do
            local icon = modern:CreateTexture(nil, "OVERLAY", nil, index <= 8 and 1 or 2)
            icon:SetSize(30, 30)
            At(icon, SIDE_X + 22 + ((index - 1) % 8) * 14, y + 34 + math.floor((index - 1) / 8) * 34, "CENTER")
            icon:Hide()
            tray.icons[index] = icon
        end
        tray.lead = kit.Text(modern, 12, true, { 0.95, 0.92, 0.85 })
        tray.lead:SetPoint("BOTTOMRIGHT", board, "TOPLEFT", SIDE_X + SIDE_W - 8, -(y + 92))
        return tray
    end

    board.plaques = { top = Plaque(30), bottom = Plaque(510) }
    board.trays = { top = Tray(84), bottom = Tray(400) }

    -- Handwriting on the scoresheet: letter pictures where the sheet has them.
    local function Ink()
        local ink = { glide = cards.Glide(modern, ns.chalkGlyphs), plain = kit.Text(modern, 13, false) }
        ink.glide:Hide()
        ink.plain:Hide()
        -- A move too long for its column is written smaller, in plain letters.
        function ink:Set(text, x, y, room)
            self.text = text
            self.glide:Hide()
            self.plain:Hide()
            if not text or text == "" then
                return
            end
            local shown = self.glide:SetText(text, 14) and self.glide or self.plain
            if shown == self.glide and room and self.glide:GetWidth() > room then
                shown = self.plain
            end
            if shown == self.plain then
                cards.Letter(self.plain, room and 11 or 13, false)
                self.plain:SetText(text)
            end
            local ink = board.sheetInk or INK
            shown:SetTextColor(ink[1], ink[2], ink[3])
            shown:ClearAllPoints()
            shown:SetPoint("LEFT", board, "TOPLEFT", x, -y)
            shown:Show()
        end
        return ink
    end

    local sheet = { rows = {} }
    board.sheet = sheet
    sheet.shadow = modern:CreateTexture(nil, "BACKGROUND", nil, 1)
    Box(sheet.shadow, SHEET_X + 4, SHEET_Y + 6, SHEET_X + SHEET_W + 8, SHEET_Y + SHEET_H + 10)
    sheet.shadow:SetColorTexture(0, 0, 0, 0.35)
    sheet.paper = modern:CreateTexture(nil, "ARTWORK")
    Box(sheet.paper, SHEET_X, SHEET_Y, SHEET_X + SHEET_W, SHEET_Y + SHEET_H)
    parts.Art(sheet.paper, Modern("sheet-inlay"))
    sheet.title = kit.Text(modern, 15, false, { 0.45, 0.16, 0.12 })
    sheet.title:SetText("MOVES")
    At(sheet.title, SHEET_X + SHEET_W / 2, SHEET_Y + 22)
    sheet.rule = modern:CreateTexture(nil, "ARTWORK", nil, 1)
    Box(sheet.rule, SHEET_X + 13, SHEET_Y + 38, SHEET_X + SHEET_W - 13, SHEET_Y + 39)
    sheet.rule:SetColorTexture(0.45, 0.16, 0.12, 0.8)
    for index = 1, ROWS do
        local y = SHEET_Y + 44 + (index - 1) * ROW_H
        local row = { y = y + ROW_H / 2 }
        row.line = modern:CreateTexture(nil, "ARTWORK", nil, 1)
        Box(row.line, SHEET_X + 13, y + ROW_H - 2, SHEET_X + SHEET_W - 13, y + ROW_H - 1)
        row.line:SetColorTexture(0.71, 0.75, 0.84, 0.9)
        row.number = kit.Text(modern, 10, false, { 0.47, 0.43, 0.39 })
        row.number:SetPoint("LEFT", board, "TOPLEFT", SHEET_X + 14, -row.y)
        row.white, row.black = Ink(), Ink()
        sheet.rows[index] = row
    end

    board.floatKit = kit.Floats(flyLayer, board)
    board.floats = board.floatKit.list
    board.ghost = pieceLayer:CreateTexture(nil, "OVERLAY")
    board.ghost:SetSize(MSQ * 1.1, MSQ * 1.1)
    board.ghost:Hide()
    local speaker = ns.voices.Speaker("chess")

    -- Promotion picker: the four pieces to choose from, over a dimmed board. In the modern look
    -- it's a plate of the board's own tray art (frame and felt), with the board's lesson colour
    -- lighting the piece under the mouse; the classic look keeps the Mali panel.
    local PROMOS = { { "q", "Queen" }, { "r", "Rook" }, { "b", "Bishop" }, { "n", "Knight" } }
    local picker = CreateFrame("Frame", nil, board)
    picker:SetPoint("CENTER", area, "CENTER")
    picker:SetFrameLevel(board:GetFrameLevel() + 9)
    picker:EnableMouse(true)
    style.Panel(picker)
    picker.dim = picker:CreateTexture(nil, "BACKGROUND", nil, -8)
    picker.dim:SetPoint("TOPLEFT", area, "TOPLEFT")
    picker.dim:SetPoint("BOTTOMRIGHT", area, "BOTTOMRIGHT")
    picker.dim:SetColorTexture(0, 0, 0, 0.45)
    picker.plate = {}
    for i = 1, 3 do
        for j = 1, 3 do
            local piece = picker:CreateTexture(nil, "BACKGROUND", nil, -6)
            piece.i, piece.j = i, j
            picker.plate[#picker.plate + 1] = piece
        end
    end
    picker.title = kit.Text(picker, 12, true, { 0.95, 0.92, 0.98 })
    picker.title:SetText("Promote your pawn")
    picker:Hide()
    picker.buttons = {}
    for index, promo in ipairs(PROMOS) do
        local button = CreateFrame("Button", nil, picker)
        button.piece = PieceLayers(button, SQUARE - 4)
        button.model = button:CreateTexture(nil, "ARTWORK", nil, 4)
        button.model:SetAllPoints()
        button.model:Hide()
        button.lit = button:CreateTexture(nil, "BORDER", nil, 1)
        button.lit:SetAllPoints()
        parts.Art(button.lit, Modern("teach-glow"))
        button.lit:Hide()
        button.label = kit.Text(button, 10, false, { 0.82, 0.78, 0.88 })
        button.label:SetPoint("TOP", button, "BOTTOM", 0, -1)
        button.label:SetText(promo[2])
        button.promo = promo[1]
        button:SetScript("OnClick", function(self)
            local uci = picker.uci .. self.promo
            picker:Hide()
            board.selected = nil
            board:Submit(uci)
        end)
        button:SetScript("OnEnter", function(self)
            self.lit:SetShown(board.look == "modern")
            self.label:SetTextColor(1, 1, 1)
        end)
        button:SetScript("OnLeave", function(self)
            self.lit:Hide()
            self.label:SetTextColor(0.82, 0.78, 0.88)
        end)
        picker.buttons[index] = button
    end
    board.picker = picker

    -- The picker's size and parts for a square size: a title, four pieces with their names,
    -- and in the modern look a nine-piece plate whose corners stay the art's own shape.
    local function LayPicker(size, modern)
        local pad, gap, top, bottom = modern and 26 or 10, modern and 8 or 4, modern and 34 or 22, modern and 34 or 22
        local w, h = pad * 2 + size * 4 + gap * 3, top + size + bottom
        picker:SetSize(w, h)
        picker.title:ClearAllPoints()
        picker.title:SetPoint("TOP", picker, "TOP", 0, modern and -15 or -5)
        for index, button in ipairs(picker.buttons) do
            button:SetSize(size, size)
            button:ClearAllPoints()
            button:SetPoint("TOPLEFT", picker, "TOPLEFT", pad + (index - 1) * (size + gap), -top)
        end
        local corner = 26
        local cut = 32 / 256
        local xs, ys = { 0, corner, w - corner, w }, { 0, corner, h - corner, h }
        local us, vs = { 0, cut, 1 - cut, 1 }, { 0.25, 0.25 + cut, 0.75 - cut, 0.75 }
        for _, piece in ipairs(picker.plate) do
            local i, j = piece.i, piece.j
            piece:ClearAllPoints()
            piece:SetPoint("TOPLEFT", picker, "TOPLEFT", xs[j], -ys[i])
            piece:SetPoint("BOTTOMRIGHT", picker, "TOPLEFT", xs[j + 1], -ys[i + 1])
            piece.coords = { us[j], us[j + 1], vs[i], vs[i + 1] }
            piece:SetShown(modern)
        end
        if picker.maliFill then
            picker.maliFill:SetShown(not modern)
            for _, edge in ipairs(picker.maliEdges or {}) do edge:SetShown(not modern) end
        end
    end
    LayPicker(SQUARE, false)

    -- Switching looks resizes the board; the window fits it again.
    function board:SetLook(look)
        if self.look == look then
            return
        end
        self.look = look
        local isModern = look == "modern"
        local w, h = isModern and MW or self.classicSize[1], isModern and MH or self.classicSize[2]
        self:SetSize(w, h)
        self.width, self.height = w, h
        if self.maliFill then
            self.maliFill:SetShown(not isModern)
            for _, edge in ipairs(self.maliEdges or {}) do edge:SetShown(not isModern) end
        end
        modern:SetShown(isModern)
        self.topStrip:SetShown(not isModern)
        self.bottomStrip:SetShown(not isModern)
        self.list:SetShown(not isModern)
        local size = isModern and MSQ or SQUARE
        area:SetSize(size * 8, size * 8)
        area:ClearAllPoints()
        if isModern then
            area:SetPoint("TOPLEFT", self, "TOPLEFT", MX, -MY)
        else
            area:SetPoint("TOPLEFT", self, "TOPLEFT", PAD, -(PAD + STRIP + 4))
        end
        for _, cell in ipairs(self.cells) do
            cell:SetSize(size, size)
            cell:ClearAllPoints()
            cell:SetPoint("TOPLEFT", area, "TOPLEFT", cell.column * size, -cell.row * size)
            cell.alarm:SetSize(size, size)
            cell.dot:SetSize(isModern and 16 or 12, isModern and 16 or 12)
        end
        LayPicker(size, isModern)
        self.roomKey = nil
        if not isModern then
            self.room:Apply(nil)
        end
        if self.Refit then self.Refit() end
    end

    function board:Seats(state)
        local seats = {}
        for seat = 1, 2 do
            local side = chess.SideOf(state, seat)
            if side then seats[side] = seat end
        end
        return seats
    end

    function board:PaintFrame(surface, coords)
        local look, sheet = SHEETS[surface], self.sheet
        parts.Art(sheet.paper, Modern("sheet-" .. surface))
        sheet.title:SetTextColor(look.title[1], look.title[2], look.title[3])
        sheet.rule:SetColorTexture(look.rule[1], look.rule[2], look.rule[3], look.rule[4])
        for _, row in ipairs(sheet.rows) do
            row.line:SetColorTexture(look.line[1], look.line[2], look.line[3], look.line[4])
            row.number:SetTextColor(look.number[1], look.number[2], look.number[3])
        end
        self.sheetInk = look.ink
        local path = Modern("rim-" .. surface)
        for _, rim in ipairs(frame.rims) do Repeat(rim, path, rim.w, rim.h, 64) end
        local trim = TRIM[surface]
        frame.edge:SetColorTexture(trim[1], trim[2], trim[3], 1)
        for _, stud in ipairs(frame.studs) do
            parts.Art(stud, Modern("parts-" .. surface))
            stud:SetTexCoord(0, 0.25, 0.75, 1)
        end
        local ink = COORDS[surface]
        for _, text in ipairs(frame.letters) do
            local i = text.index
            local value
            if text.edge == "top" or text.edge == "bottom" then
                value = ("abcdefgh"):sub(self.flipped and 9 - i or i, self.flipped and 9 - i or i)
            else
                value = tostring(self.flipped and i or 9 - i)
            end
            text:SetText(coords and value or "")
            text:SetTextColor(ink[1], ink[2], ink[3])
        end
        local glow = GRID[surface]
        for _, line in ipairs(frame.grid) do
            line:SetShown(glow ~= nil)
            if glow then line:SetColorTexture(glow[1], glow[2], glow[3], 0.55) end
        end
    end

    function board:PaintSides(state, set, surface, t)
        local seats = self:Seats(state)
        local bottomSide = self.flipped and "b" or "w"
        for place, side in pairs({ bottom = bottomSide, top = bottomSide == "w" and "b" or "w" }) do
            local plaque, tray = self.plaques[place], self.trays[place]
            local partsPath = Modern("parts-" .. surface)
            parts.Art(plaque.back, partsPath)
            plaque.back:SetTexCoord(0, 1, 0, 0.25)
            parts.Art(plaque.glow, partsPath)
            plaque.glow:SetTexCoord(0.25, 0.5, 0.75, 1)
            local seat = seats[side]
            local name = seat and t and t.seats[seat]
            local label = name and (ns.tables.IsBot(name) and ns.tables.BotName(t, seat) or ns.FirstName(name))
                or (side == "w" and "White" or "Black")
            local color = seat and kit.SeatColor(t, seat) or { 0.8, 0.8, 0.8 }
            plaque.name:SetText(label)
            plaque.name:SetTextColor(color[1], color[2], color[3])
            plaque.turning = not state.result and state.side == side
            -- The school writes its own names on the plaques and puts its panel where the trays go.
            local school = self.school ~= nil
            plaque.name:SetShown(not school)
            plaque.glow:SetShown(plaque.turning and not school)
            parts.Art(tray.back, partsPath)
            tray.back:SetTexCoord(0, 1, 0.25, 0.75)
            tray.back:SetShown(not school)
            tray.lead:SetShown(not school)
            local taken = state.captured[side]
            for index, icon in ipairs(tray.icons) do
                PaintModel(icon, not school and taken[index] or nil, set)
            end
            local lead = 0
            for _, piece in ipairs(state.captured[side]) do lead = lead + VALUES[piece:lower()] end
            for _, piece in ipairs(state.captured[side == "w" and "b" or "w"]) do lead = lead - VALUES[piece:lower()] end
            tray.lead:SetText(lead > 0 and ("+" .. lead) or "")
        end
    end

    -- The result takes two lines under the moves, the score and then why, each kept inside the paper.
    function board:PaintSheet(state)
        local plies = #state.sans
        local ending = self.result and { self.resultScore, self.resultReason } or {}
        local moveLines = math.ceil(plies / 2)
        local lines = moveLines + #ending
        local first = math.max(1, lines - ROWS + 1)
        for index, row in ipairs(sheet.rows) do
            local line = first + index - 1
            local whitePly, blackPly = line * 2 - 1, line * 2
            if whitePly <= plies then
                row.number:SetText(line .. ".")
                row.white:Set(state.sans[whitePly], SHEET_X + 32, row.y, 52)
                row.black:Set(state.sans[blackPly], SHEET_X + 88, row.y, SHEET_W - 98)
            elseif ending[line - moveLines] then
                row.number:SetText("")
                row.white:Set(ending[line - moveLines], SHEET_X + 16, row.y, SHEET_W - 29)
                row.black:Set(nil)
            else
                row.number:SetText("")
                row.white:Set(nil)
                row.black:Set(nil)
            end
        end
    end

    function board:Paint()
        local state = self.state
        if not state then
            return
        end
        local look = ns.GameOption("chess", "look") == "classic" and not self.school and "classic" or "modern"
        self:SetLook(look)
        local isModern = look == "modern"
        local light, dark, edge = ns.BoardPalette(ns.GameOption("chess", "board"))
        local secondary = parts.Legible(style.Color("secondary"))
        local hints = self.school and true or ns.GameOption("chess", "hints")
        local coords = ns.GameOption("chess", "coords")
        local showLast = ns.GameOption("chess", "lastMove")
        local roomKey = ns.GameOption("chess", "room")
        if not ROOM_BOARDS[roomKey] then roomKey = ROOM end
        local surface = ns.GameOption("chess", "surface")
        if not COORDS[surface] then surface = ROOM_BOARDS[roomKey] end
        local set = ns.GameOption("chess", "set")
        local known = false
        for _, item in ipairs(SETS) do known = known or item[1] == set end
        if not known then set = ROOM_SETS[roomKey] end
        self.surfaceKey, self.setKey = surface, set
        if isModern then
            if self.roomKey ~= roomKey then
                self.roomKey = roomKey
                self.room:Apply(roomKey)
            end
            self:PaintFrame(surface, coords)
            self:PaintSides(state, set, surface, self.table)
            self:PaintSheet(state)
        end
        local targets = {}
        if self.selected then
            for _, m in ipairs(chess.MovesFrom(state, self.selected)) do
                targets[m.to] = m
            end
            if self.rookCastle then
                targets[self.rookCastle.king] = self.rookCastle.move
            end
        end
        local squares = Modern("board-" .. surface)
        for _, cell in ipairs(self.cells) do
            local sq = SquareAt(cell.column, cell.row)
            local file, rank = (sq - 21) % 10, math.floor((sq - 21) / 10)
            local isLight = (file + rank) % 2 == 1
            local piece = chess.PieceAt(state, file, rank)
            if isModern then
                parts.Art(cell.back, squares)
                local u = ((file * 5 + rank * 3) % 2) * 0.5
                local v = isLight and 0 or 0.5
                if (file + rank * 2) % 4 >= 2 then
                    cell.back:SetTexCoord(u + 0.5, u, v, v + 0.5)
                else
                    cell.back:SetTexCoord(u, u + 0.5, v, v + 0.5)
                end
                cell.back:SetVertexColor(1, 1, 1, 1)
                PaintPiece(cell.piece, nil, edge)
                local sliding = self.slide and self.slide.cell == cell
                PaintModel(cell.model, piece, set)
                cell.shadow:SetShown(piece ~= nil)
                if not sliding then
                    cell.model:ClearAllPoints()
                    cell.model:SetPoint("BOTTOM", cell, "BOTTOM", 0, 1)
                end
            else
                local color = isLight and light or dark
                cell.back:SetColorTexture(color[1], color[2], color[3], 1)
                PaintPiece(cell.piece, piece, edge)
                cell.model:Hide()
                cell.shadow:Hide()
            end
            local last = showLast and state.last and (state.last.from == sq or state.last.to == sq)
            if isModern then
                local trim = LAST[surface]
                parts.Art(cell.tint, Modern("last-move"))
                cell.tint:SetTexCoord(0, 1, 0, 1)
                cell.tint:SetVertexColor(trim[1], trim[2], trim[3], state.last and state.last.to == sq and 1 or 0.6)
            else
                cell.tint:SetVertexColor(1, 1, 1, 1)
                cell.tint:SetColorTexture(secondary[1], secondary[2], secondary[3], 0.32)
            end
            cell.tint:SetShown(last and true or false)
            local king = piece and piece:lower() == "k" and chess.Owner(piece) == state.side
            cell.alarm:SetShown(king and state.inCheck and not state.result and true or false)
            local target = targets[sq]
            local mark = isModern and { 1, 0.92, 0.6 } or (isLight and dark or light)
            cell.dot:SetVertexColor(mark[1], mark[2], mark[3], 0.85)
            cell.ring:SetVertexColor(mark[1], mark[2], mark[3], 0.85)
            cell.dot:SetShown(hints and target ~= nil and not piece or false)
            cell.ring:SetShown(hints and target ~= nil and piece ~= nil and chess.Owner(piece) ~= state.side or false)
            local pick = isModern and TRIM[surface] or edge
            cell.pick:SetVertexColor(pick[1], pick[2], pick[3], 0.95)
            cell.pick:SetShown(self.selected == sq)
            local text = isLight and dark or light
            cell.file:SetTextColor(text[1], text[2], text[3], 0.9)
            cell.rank:SetTextColor(text[1], text[2], text[3], 0.9)
            cell.file:SetText((coords and not isModern and cell.row == 7) and ("abcdefgh"):sub(file + 1, file + 1) or "")
            cell.rank:SetText((coords and not isModern and cell.column == 0) and tostring(rank + 1) or "")
        end
        local bottomSide = self.flipped and "b" or "w"
        for strip, side in pairs({ [self.bottomStrip] = bottomSide, [self.topStrip] = bottomSide == "w" and "b" or "w" }) do
            local taken = state.captured[side]
            for index, holder in ipairs(strip.icons) do
                PaintPiece(holder.piece, not isModern and taken[index] or nil, edge)
            end
            local lead = 0
            for _, piece in ipairs(state.captured[side]) do lead = lead + VALUES[piece:lower()] end
            for _, piece in ipairs(state.captured[side == "w" and "b" or "w"]) do lead = lead - VALUES[piece:lower()] end
            strip.lead:ClearAllPoints()
            strip.lead:SetPoint("LEFT", strip, "LEFT", math.max(1, #taken) * (STRIP - 2) + 8, 0)
            strip.lead:SetText(lead > 0 and ("+" .. lead) or "")
        end
        local partsPath = Modern("parts-" .. (self.surfaceKey or "starlight"))
        for _, piece in ipairs(picker.plate) do
            parts.Art(piece, partsPath)
            piece:SetTexCoord(piece.coords[1], piece.coords[2], piece.coords[3], piece.coords[4])
        end
        local lit = (TEACH[self.surfaceKey] or TEACH.starlight).move
        for _, button in ipairs(picker.buttons) do
            local mySide = chess.SideOf(state, self.mine) or "w"
            local piece = mySide == "w" and button.promo:upper() or button.promo
            PaintPiece(button.piece, not isModern and piece or nil, edge)
            PaintModel(button.model, isModern and piece or nil, set)
            button.lit:SetVertexColor(lit[1], lit[2], lit[3], 0.9)
        end
        self:PaintTeach()
    end

    -- Teaching marks: tinted squares, outlined targets and arrows, in the lesson colours.
    -- teach = { squares = { { "e4", "move" } }, outlines = { { "f7", "attack" } },
    --           arrows = { { { "c4", "f7" }, "defend" }, { { "g1", "g3", "f3" }, "move" } } }
    function board:Teach(teach)
        self.teach = teach
        self:PaintTeach()
    end

    -- Puts a picture on the board without turning the texture itself: the picture is w by h
    -- (in board units), its point (ox, oy) lands on origin, its x runs along a stretched by sx
    -- and its y along b. Only rect = { x0, y0, x1, y1 } of it is shown, the whole by default.
    -- Lying along a line or a column, the box drawn is the picture exactly; on a diagonal the
    -- box is wider, and the picture's clear margins fill the rest.
    local function Place(texture, origin, a, b, ox, oy, w, h, sx, rect, color, alpha)
        rect = rect or { 0, 0, w, h }
        local left, top, right, bottom = math.huge, math.huge, -math.huge, -math.huge
        for _, corner in ipairs({ { rect[1], rect[2] }, { rect[3], rect[2] }, { rect[1], rect[4] }, { rect[3], rect[4] } }) do
            local dx, dy = (corner[1] - ox) * sx, corner[2] - oy
            local x, y = origin[1] + a[1] * dx + b[1] * dy, origin[2] + a[2] * dx + b[2] * dy
            left, right = math.min(left, x), math.max(right, x)
            top, bottom = math.min(top, y), math.max(bottom, y)
        end
        texture:ClearAllPoints()
        texture:SetPoint("TOPLEFT", board, "TOPLEFT", left, -top)
        texture:SetPoint("BOTTOMRIGHT", board, "TOPLEFT", right, -bottom)
        local function UV(x, y)
            local px, py = x - origin[1], y - origin[2]
            return (ox + (px * a[1] + py * a[2]) / sx) / w, (oy + px * b[1] + py * b[2]) / h
        end
        local ulx, uly = UV(left, top)
        local llx, lly = UV(left, bottom)
        local urx, ury = UV(right, top)
        local lrx, lry = UV(right, bottom)
        texture:SetTexCoord(ulx, uly, llx, lly, urx, ury, lrx, lry)
        texture:SetVertexColor(color[1], color[2], color[3], alpha)
        texture:Show()
    end

    local function Pow2(n)
        local size = 8
        while size < n do size = size * 2 end
        return size
    end

    -- The picture of the length nearest to length, by ratio.
    local function Nearest(list, length)
        local best = list[1]
        for _, value in ipairs(list) do
            if math.abs(math.log(value / length)) < math.abs(math.log(best / length)) then best = value end
        end
        return best
    end

    function board:PaintTeach()
        local teach = self.look == "modern" and self.teach or nil
        for _, cell in ipairs(self.cells) do
            cell.teach:Hide()
            cell.frame:Hide()
            cell.bloom:Hide()
        end
        for _, bit in ipairs(self.arrowBits) do bit:Hide() end
        if not teach then
            return
        end
        local palette = TEACH[self.surfaceKey] or TEACH.starlight
        -- Added light shows on a dark square but only washes a line out on a light one.
        local function Bloom(cell, name, color, share)
            local light = (name:byte(1) - 96 + name:byte(2) - 48) % 2 == 1
            cell.bloom:SetVertexColor(color[1], color[2], color[3], palette.bloom * share * (light and 0.3 or 1))
            cell.bloom:Show()
        end
        for _, mark in ipairs(teach.squares or {}) do
            local cell, color = CellOf(chess.Parse(mark[1])), palette[mark[2]]
            cell.teach:SetVertexColor(color[1], color[2], color[3], 1)
            cell.teach:Show()
            Bloom(cell, mark[1], color, 1)
        end
        for _, mark in ipairs(teach.outlines or {}) do
            local cell, color = CellOf(chess.Parse(mark[1])), palette[mark[2]]
            cell.frame:SetVertexColor(color[1], color[2], color[3], 1)
            cell.frame:Show()
            Bloom(cell, mark[1], color, 0.8)
        end
        local used = 0
        local function Take(path, layer, sub, blend)
            used = used + 1
            local bit = self.arrowBits[used]
            if not bit then
                bit = arrowLayer:CreateTexture(nil, "ARTWORK")
                self.arrowBits[used] = bit
            end
            parts.Art(bit, Modern(path))
            bit:SetDrawLayer(layer, sub)
            bit:SetBlendMode(blend or "BLEND")
            return bit
        end
        local state = self.state
        local function Piece(name)
            local at = state and state.board[chess.Parse(name)]
            if at and at ~= "." and at ~= "x" then return at:lower() end
        end
        local GLOW = 0.45
        for _, mark in ipairs(teach.arrows or {}) do
            local arrow, color = chess.Arrow(mark[1], self.flipped, Piece), palette[mark[2]]
            local tail = arrow.points[1]
            if arrow.knight then
                local a, b = arrow.a, { -arrow.b[1], -arrow.b[2] }
                local corner, turn = arrow.points[2], arrow.turn
                local long = math.abs((corner[1] - tail[1]) * a[1] + (corner[2] - tail[2]) * a[2])
                local function From(d) return { tail[1] + a[1] * d, tail[2] + a[2] * d } end
                Place(Take("arrow-knight-glow-tail", "ARTWORK", 0, "ADD"), tail, a, b, 24, 32, 64, 64, 1, nil, color, GLOW)
                Place(Take("arrow-knight-glow-strip", "ARTWORK", 0, "ADD"), From(40), a, b, 0, 32, 8, 64, (long - 72) / 8, nil,
                    color, GLOW)
                Place(Take("arrow-knight-glow-turn-" .. turn, "ARTWORK", 0, "ADD"), corner, a, b, 32, 96, 64, 128, 1,
                    { 0, 64 - turn, 64, 128 }, color, GLOW)
                Place(Take("arrow-knight-tail", "ARTWORK", 1), tail, a, b, 8, 16, 16, 32, 1, nil, color, 1)
                Place(Take("arrow-knight-strip", "ARTWORK", 1), From(8), a, b, 0, 16, 8, 32, (long - 24) / 8, nil, color, 1)
                Place(Take("arrow-knight-turn-" .. turn, "ARTWORK", 1), corner, a, b, 16, 112, 32, 128, 1,
                    { 0, 96 - turn, 32, 128 }, color, 1)
            else
                local a = arrow.a
                local b = { -a[2], a[1] }
                local glow = Nearest(GLOW_LENGTHS, arrow.length)
                Place(Take("arrow-glow-" .. glow, "ARTWORK", 0, "ADD"), tail, a, b, 24, 32, 2 * Pow2((glow + 48) / 2), 64,
                    arrow.length / glow, nil, color, GLOW)
                local length = Nearest(ARROW_LENGTHS, arrow.length)
                Place(Take("arrow-" .. length, "ARTWORK", 1), tail, a, b, 8, 16, Pow2(length + 16), 32, arrow.length / length,
                    nil, color, 1)
            end
        end
    end

    -- Figurine notation: the piece letter becomes the piece itself, in the chosen set.
    local function Notation(san, color)
        if ns.GameOption("chess", "notation") == "letters" then
            return san
        end
        local tint = string.format("%d:%d:%d", math.floor(color[1] * 255), math.floor(color[2] * 255), math.floor(color[3] * 255))
        local function Figure(letter)
            local path = ns.parts.File(style.MEDIA .. "chess\\" .. ns.GameOption("chess", "pieces") .. "-" .. NAMES[letter:lower()] .. "-fill")
            return "|T" .. path .. ":15:15:0:1:64:64:0:64:0:64:" .. tint .. "|t"
        end
        return (san:gsub("^([KQRBN])", Figure):gsub("=([QRBN])", function(letter) return "=" .. Figure(letter) end))
    end

    -- The score and the reason, apart: the scoresheet writes them on two lines.
    local function ResultParts(state, result)
        local score
        if result.draw then
            score = "\194\189-\194\189"
        else
            score = chess.SideOf(state, result.winner) == "w" and "1-0" or "0-1"
        end
        local reason = SHORT_REASONS[result.reason]
        if result.resigned then
            reason = (chess.SideOf(state, result.resigned) == "w" and "White" or "Black") .. " resigns"
        elseif result.left then
            reason = (chess.SideOf(state, result.left) == "w" and "White" or "Black") .. " left"
        elseif result.abandoned then
            return "Game abandoned", nil
        end
        return score, reason
    end

    function board:FillMoves()
        local state = self.state
        if self.result then
            self.resultScore, self.resultReason = ResultParts(state, self.result)
            self.resultText = self.resultReason and (self.resultScore .. "  " .. self.resultReason) or self.resultScore
        else
            self.resultScore, self.resultReason, self.resultText = nil, nil, nil
        end
        self.list:Fill(#state.sans, function(ply, color) return Notation(state.sans[ply], color) end,
            self.resultText)
    end

    -- Castling works by clicking the king's destination, the rook while the
    -- king is picked, or the king while the rook is picked.
    local function CastleWith(state, kingSq, rookSq)
        for _, m in ipairs(chess.MovesFrom(state, kingSq)) do
            if m.flag == "castle" and ((m.to > m.from) == (rookSq > kingSq)) then
                return m
            end
        end
    end

    -- A move goes to the game, or to the chess school when the board is teaching.
    function board:Submit(uci)
        if self.school then
            self.school:Play(uci)
        else
            ns.match.Play(uci)
        end
    end

    function board:Click(sq)
        local state = self.state
        if self.school and self.school.ready then
            self.school:Ready()
            return
        end
        if self.school and self.school.wantsSquare then
            self.school:Square(chess.Name(sq))
            return
        end
        if not state or not self.canPlay then
            return
        end
        picker:Hide()
        local mySide = state.side
        local piece = state.board[sq]
        local own = piece and chess.Owner(piece) == mySide
        if self.selected then
            local chosen
            for _, m in ipairs(chess.MovesFrom(state, self.selected)) do
                if m.to == sq then
                    chosen = chosen or m
                end
            end
            local selectedPiece = state.board[self.selected]:lower()
            if not chosen and own and selectedPiece == "k" and piece:lower() == "r" then
                chosen = CastleWith(state, self.selected, sq)
            elseif not chosen and own and selectedPiece == "r" and piece:lower() == "k" then
                chosen = CastleWith(state, sq, self.selected)
            end
            if chosen then
                local uci = chess.Name(chosen.from) .. chess.Name(chosen.to)
                if chosen.promo then
                    picker.uci = uci
                    picker:Show()
                    self:Paint()
                    return
                end
                self.selected, self.rookCastle = nil, nil
                self:Submit(uci)
                return
            end
        end
        if own and self.selected ~= sq then
            self.selected = sq
            self.rookCastle = nil
            if piece:lower() == "r" then
                local kingSq = state.kings[mySide]
                local castle = CastleWith(state, kingSq, sq)
                if castle then
                    self.rookCastle = { king = kingSq, move = castle }
                end
            end
        else
            self.selected, self.rookCastle = nil, nil
        end
        self:Paint()
    end

    -- Picks up one of your pieces for you, as if you'd clicked it, so its moves show.
    function board:Pick(name)
        local state = self.state
        local sq = name and chess.Parse(name)
        local piece = sq and state and state.board[sq]
        if not self.canPlay or not piece or piece == "." or chess.Owner(piece) ~= state.side then return end
        self.selected, self.rookCastle = sq, nil
        self:Paint()
    end

    -- A new move: the piece slides over, a captured one fades, and check or mate is called.
    function board:Arrive(state, before, result)
        local last = state.last
        if not last or self.look ~= "modern" then
            return
        end
        local from, to = CellOf(last.from), CellOf(last.to)
        local now = GetTime()
        if from and to then
            self.slide = { cell = to, dx = (from.column - to.column) * MSQ, dy = (to.row - from.row) * MSQ, start = now }
        end
        for _, side in ipairs({ "w", "b" }) do
            local taken = state.captured[side]
            if #taken > (before[side] or 0) and to then
                parts.Art(self.ghost, Modern(self.setKey .. "-" .. (taken[#taken]:upper() == taken[#taken] and "white"
                    or "black") .. "-" .. NAMES[taken[#taken]:lower()]))
                self.ghost:ClearAllPoints()
                self.ghost:SetPoint("BOTTOM", to, "BOTTOM", 0, 1)
                self.fade = { start = now }
            end
        end
        local cx, cy = MX + MSQ * 4, MY + MSQ * 4
        local mate = state.inCheck and #chess.LegalMoves(state) == 0
        if mate or (result and result.reason == "checkmate") then
            self.floatKit:Add("call", "Checkmate!", kit.GOLD, true, cx, cy, now + SLIDE)
        elseif state.inCheck and not result then
            self.floatKit:Add("call", "Check!", { 1, 0.45, 0.38 }, true, cx, cy, now + SLIDE)
        end
    end

    function board:Update(state, mine, canPlay, result)
        local changed = self.state ~= state or self.moveCount ~= #state.sans or self.shownResult ~= result
            or self.notation ~= ns.GameOption("chess", "notation") .. ns.GameOption("chess", "pieces")
        local grown = self.moveCount and #state.sans - self.moveCount
        local moved = grown == 1 or (grown == 2 and state.sans[#state.sans] == chess.PASS)
        local fresh = self.state ~= nil and result ~= nil and self.shownResult ~= result
        local before = self.taken or {}
        self.state, self.mine, self.canPlay, self.result = state, mine, canPlay, result
        local match = not self.school and ns.match.Current() or nil
        self.table = match and ns.tables.Get(match.tableId)
        local mySide = chess.SideOf(state, mine)
        local flip = ns.GameOption("chess", "flip") and true or false
        self.flipped = (mySide == "b") ~= flip
        if changed or not canPlay then
            self.selected, self.rookCastle = nil, nil
            picker:Hide()
        end
        if changed then
            self.moveCount, self.shownResult = #state.sans, result
            self.notation = ns.GameOption("chess", "notation") .. ns.GameOption("chess", "pieces")
            self:FillMoves()
        end
        self.taken = { w = #state.captured.w, b = #state.captured.b }
        self:Paint()
        if moved then
            self:Arrive(state, before, result)
            self:PaintMotion()
        end
        if moved and not self.school then
            for _, side in ipairs({ "w", "b" }) do
                local taken = state.captured[side]
                if #taken > (before[side] or 0) and taken[#taken]:lower() == "q" then
                    ns.chatter.Moment(self.table, "queen_lost", chess.SideOf(state, 1) == side and 2 or 1, 2)
                end
            end
            if state.inCheck and not result then
                ns.chatter.Moment(self.table, "check", chess.SideOf(state, 1) == state.side and 2 or 1, 1)
            end
        end
        if self.school then
            return
        end
        local gameKey = match and (match.tableId .. ":" .. match.gameNumber) or ""
        if result and result.winner and self.cheered ~= gameKey then
            self.cheered = gameKey
            if moved or fresh then speaker:Say(self.table, result.winner, "thank", true) end
        elseif not result then
            self.cheered = nil
        end
    end

    function board:PaintMotion()
        local now = GetTime()
        local slide = self.slide
        if slide then
            local t = math.min(1, (now - slide.start) / SLIDE)
            local ease = 1 - (1 - t) * (1 - t)
            slide.cell.model:ClearAllPoints()
            slide.cell.model:SetPoint("BOTTOM", slide.cell, "BOTTOM", slide.dx * (1 - ease), slide.dy * (1 - ease) + 1)
            slide.cell.model:SetDrawLayer("OVERLAY", 7)
            if t >= 1 then
                slide.cell.model:SetDrawLayer("ARTWORK", slide.cell.row - 8)
                self.slide = nil
            end
        end
        local fade = self.fade
        self.ghost:SetShown(fade ~= nil)
        if fade then
            local t = (now - fade.start) / FADE
            self.ghost:SetAlpha(math.max(0, 1 - t))
            if t >= 1 then
                self.fade = nil
                self.ghost:Hide()
            end
        end
    end

    board:SetScript("OnUpdate", function(self, elapsed)
        if self.slide or self.fade then
            self:PaintMotion()
        end
        self.floatKit:Step(GetTime(), elapsed)
        local pulse = 0.6 + 0.4 * math.abs(math.sin(GetTime() * 2.5))
        for _, plaque in pairs(self.plaques) do
            if plaque.turning then plaque.glow:SetAlpha(pulse) end
        end
    end)

    board:SetLook(ns.GameOption("chess", "look") == "classic" and "classic" or "modern")
    parts.OnRepaint(function() board:Paint() end)
    return board
end
