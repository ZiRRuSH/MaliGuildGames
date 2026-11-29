local _, ns = ...
local style, parts = ns.style, ns.parts
local checkers = ns.games.checkers

local SQUARE, PAD = 44, 12
local STRIP = 20
local LIGHT_FILL, LIGHT_LINE = { 0.97, 0.96, 1 }, { 0.08, 0.05, 0.11 }
local DARK_FILL = { 0.055, 0.025, 0.08 }

checkers.options = {
    { key = "hints", label = "Show where pieces can move", default = true },
    { key = "lastMove", label = "Highlight the last move", default = true },
    { key = "flip", label = "Flip the board", default = false },
    { key = "board", label = "Board colors", default = "midnight", choices = ns.BoardChoices() },
}

local function PieceLayers(parent, size)
    local holder = {}
    holder.glow = parent:CreateTexture(nil, "ARTWORK", nil, 1)
    holder.fill = parent:CreateTexture(nil, "ARTWORK", nil, 2)
    holder.line = parent:CreateTexture(nil, "ARTWORK", nil, 3)
    for _, texture in pairs(holder) do
        texture:SetSize(size, size)
        texture:SetPoint("CENTER")
    end
    return holder
end

local function PaintPiece(holder, piece, edge)
    if not piece or piece == "." then
        holder.fill:Hide()
        holder.line:Hide()
        holder.glow:Hide()
        return
    end
    local light = piece:lower() == "w"
    local kind = (piece == "B" or piece == "W") and "king" or "man"
    for layer, texture in pairs(holder) do
        parts.Art(texture, style.MEDIA .. "checkers\\checker-" .. kind .. "-" .. layer)
    end
    local fill = light and LIGHT_FILL or DARK_FILL
    local line = light and LIGHT_LINE or edge
    holder.fill:SetVertexColor(fill[1], fill[2], fill[3])
    holder.line:SetVertexColor(line[1], line[2], line[3])
    holder.glow:SetVertexColor(edge[1], edge[2], edge[3], 0.7)
    holder.fill:Show()
    holder.line:Show()
    holder.glow:SetShown(not light)
end

function checkers.Board(parent)
    local boardSize = SQUARE * 8
    local width = PAD + boardSize + PAD
    local height = PAD + STRIP + 4 + boardSize + 4 + STRIP + PAD
    local board = CreateFrame("Frame", nil, parent)
    board:SetSize(width, height)
    board.width, board.height = width, height
    style.Panel(board, 0.7)
    board.cells = {}

    local area = CreateFrame("Frame", nil, board)
    area:SetSize(boardSize, boardSize)
    area:SetPoint("TOPLEFT", PAD, -(PAD + STRIP + 4))

    -- Display position (column, row from the top) to the board's own row and column.
    local function At(column, row)
        if board.flipped then
            return 7 - row, 7 - column
        end
        return row, column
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
            cell.piece = PieceLayers(cell, SQUARE - 6)
            cell.dot = cell:CreateTexture(nil, "OVERLAY")
            cell.dot:SetSize(12, 12)
            cell.dot:SetPoint("CENTER")
            parts.Art(cell.dot, style.Icon("disc"))
            cell.dot:Hide()
            cell.pick = cell:CreateTexture(nil, "OVERLAY", nil, 1)
            cell.pick:SetAllPoints()
            parts.Art(cell.pick, style.Icon("frame-square"))
            cell.pick:Hide()
            cell:SetScript("OnClick", function(self)
                board:Click(checkers.Square(At(self.column, self.row)))
            end)
            board.cells[#board.cells + 1] = cell
        end
    end

    -- Pieces each side has taken, as a row of small men.
    local function Strip(anchor, y)
        local strip = CreateFrame("Frame", nil, board)
        strip:SetSize(boardSize, STRIP)
        strip:SetPoint(anchor, area, anchor == "BOTTOMLEFT" and "TOPLEFT" or "BOTTOMLEFT", 0, y)
        strip.icons = {}
        for index = 1, 12 do
            local holder = CreateFrame("Frame", nil, strip)
            holder:SetSize(STRIP, STRIP)
            holder:SetPoint("LEFT", (index - 1) * (STRIP - 4), 0)
            holder.piece = PieceLayers(holder, STRIP)
            strip.icons[index] = holder
        end
        return strip
    end
    board.topStrip = Strip("BOTTOMLEFT", 4)
    board.bottomStrip = Strip("TOPLEFT", -4)

    -- Moves still possible along the path clicked so far.
    local function Candidates(state, path)
        local list = {}
        for _, move in ipairs(checkers.LegalMoves(state)) do
            local matches = #move.path >= #path
            for i = 1, #path do
                if move.path[i] ~= path[i] then matches = false break end
            end
            if matches then list[#list + 1] = move end
        end
        return list
    end

    function board:Paint()
        local state = self.state
        if not state then
            return
        end
        local light, dark, edge = ns.BoardPalette(ns.GameOption("checkers", "board"))
        local secondary = parts.Legible(style.Color("secondary"))
        local hints = ns.GameOption("checkers", "hints") and self.canPlay
        local showLast = ns.GameOption("checkers", "lastMove")
        local path = self.path or {}
        local next, movable = {}, {}
        if hints then
            for _, move in ipairs(Candidates(state, path)) do
                if #path > 0 and move.path[#path + 1] then
                    next[move.path[#path + 1]] = true
                elseif #path == 0 then
                    movable[move.path[1]] = true
                end
            end
        end
        for _, cell in ipairs(self.cells) do
            local row, column = At(cell.column, cell.row)
            local sq = checkers.Square(row, column)
            local color = sq and dark or light
            cell.back:SetColorTexture(color[1], color[2], color[3], 1)
            PaintPiece(cell.piece, sq and state.board[sq], edge)
            local last = showLast and sq and state.last and (state.last.from == sq or state.last.to == sq)
            cell.tint:SetColorTexture(secondary[1], secondary[2], secondary[3], 0.32)
            cell.tint:SetShown(last and true or false)
            cell.dot:SetVertexColor(light[1], light[2], light[3], 0.85)
            cell.dot:SetShown(sq ~= nil and next[sq] == true)
            local picked = sq and path[#path] == sq
            -- When a jump is required, the pieces that can make it are outlined.
            local mustMove = sq and #path == 0 and state.mustJump and movable[sq]
            cell.pick:SetVertexColor(edge[1], edge[2], edge[3], mustMove and 0.55 or 0.95)
            cell.pick:SetShown((picked or mustMove) and true or false)
        end
        local bottomSide = self.flipped and "b" or "w"
        for strip, side in pairs({ [self.bottomStrip] = bottomSide, [self.topStrip] = bottomSide == "w" and "b" or "w" }) do
            local taken = state.captured[side]
            local piece = side == "w" and "b" or "w"
            for index, holder in ipairs(strip.icons) do
                PaintPiece(holder.piece, index <= taken and piece or nil, edge)
            end
        end
    end

    -- Click a piece, then each square it lands on; clicking the last square of
    -- a jump sequence plays the whole sequence when that's the only way there.
    function board:Click(sq)
        local state = self.state
        if not state or not self.canPlay or not sq then
            return
        end
        local path = self.path or {}
        local function Play(move)
            self.path = nil
            ns.match.Play(checkers.Text(move))
        end
        if #path > 0 then
            local extended = { unpack(path) }
            extended[#extended + 1] = sq
            local candidates = Candidates(state, extended)
            if #candidates == 0 and #path == 1 then
                local ending = {}
                for _, move in ipairs(Candidates(state, path)) do
                    if move.path[#move.path] == sq then ending[#ending + 1] = move end
                end
                if #ending == 1 then
                    Play(ending[1])
                    return
                end
            end
            if #candidates > 0 then
                for _, move in ipairs(candidates) do
                    if #move.path == #extended then
                        Play(move)
                        return
                    end
                end
                self.path = extended
                self:Paint()
                return
            end
        end
        if #Candidates(state, { sq }) > 0 then
            self.path = { sq }
        else
            self.path = nil
        end
        self:Paint()
    end

    function board:Update(state, mine, canPlay, result)
        local changed = self.state ~= state or self.moveCount ~= #state.moves
        self.state, self.mine, self.canPlay, self.result = state, mine, canPlay, result
        local mySide = checkers.SideOf(state, mine)
        local flip = ns.GameOption("checkers", "flip") and true or false
        self.flipped = (mySide == "b") ~= flip
        if changed or not canPlay then
            self.path = nil
        end
        self.moveCount = #state.moves
        self:Paint()
    end

    parts.OnRepaint(function() board:Paint() end)
    return board
end
