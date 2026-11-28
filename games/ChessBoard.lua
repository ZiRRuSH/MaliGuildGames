local _, ns = ...
local style, parts = ns.style, ns.parts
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

chess.options = {
    { key = "hints", label = "Show where pieces can move", default = true },
    { key = "lastMove", label = "Highlight the last move", default = true },
    { key = "coords", label = "Show board coordinates", default = true },
    { key = "flip", label = "Flip the board", default = false },
    { key = "pieces", label = "Piece style", default = "staunton",
        choices = { { "staunton", "Staunton" }, { "classic", "Classic" }, { "shard", "Mali Shard" }, { "arcane", "Arcane" } } },
    { key = "board", label = "Board colors", default = "midnight", choices = ns.BoardChoices() },
    { key = "notation", label = "Move notation", default = "icons",
        choices = { { "icons", "Piece icons" }, { "letters", "Letters" } } },
}

local function PiecePath(piece, layer)
    local set = ns.GameOption("chess", "pieces")
    return style.MEDIA .. "chess\\" .. set .. "-" .. NAMES[piece:lower()] .. "-" .. layer
end

local function PaintPiece(holder, piece, edge)
    if not piece then
        holder.fill:Hide()
        holder.line:Hide()
        holder.glow:Hide()
        return
    end
    local white = piece:upper() == piece
    holder.fill:SetTexture(PiecePath(piece, "fill"))
    holder.line:SetTexture(PiecePath(piece, "line"))
    holder.glow:SetTexture(PiecePath(piece, "glow"))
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

function chess.Board(parent)
    local boardSize = SQUARE * 8
    local width = PAD + boardSize + PAD + LIST_WIDTH + PAD
    local height = PAD + STRIP + 4 + boardSize + 4 + STRIP + PAD
    local board = CreateFrame("Frame", nil, parent)
    board:SetSize(width, height)
    board.width, board.height = width, height
    style.Panel(board, 0.7)
    board.cells = {}

    local area = CreateFrame("Frame", nil, board)
    area:SetSize(boardSize, boardSize)
    area:SetPoint("TOPLEFT", PAD, -(PAD + STRIP + 4))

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
            cell.alarm = cell:CreateTexture(nil, "BORDER", nil, 1)
            cell.alarm:SetPoint("CENTER")
            cell.alarm:SetSize(SQUARE, SQUARE)
            cell.alarm:SetTexture(style.Icon("disc"))
            cell.alarm:SetVertexColor(CHECK[1], CHECK[2], CHECK[3], 0.55)
            cell.alarm:Hide()
            cell.piece = PieceLayers(cell, SQUARE - 4)
            cell.dot = cell:CreateTexture(nil, "OVERLAY")
            cell.dot:SetSize(12, 12)
            cell.dot:SetPoint("CENTER")
            cell.dot:SetTexture(style.Icon("disc"))
            cell.dot:Hide()
            cell.ring = cell:CreateTexture(nil, "OVERLAY")
            cell.ring:SetSize(SQUARE - 2, SQUARE - 2)
            cell.ring:SetPoint("CENTER")
            cell.ring:SetTexture(style.Icon("ring"))
            cell.ring:Hide()
            cell.pick = cell:CreateTexture(nil, "OVERLAY", nil, 1)
            cell.pick:SetAllPoints()
            cell.pick:SetTexture(style.Icon("ring"))
            cell.pick:Hide()
            cell.file = cell:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            style.Font(cell.file, 9, "medium")
            cell.file:SetPoint("BOTTOMRIGHT", -2, 2)
            cell.rank = cell:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            style.Font(cell.rank, 9, "medium")
            cell.rank:SetPoint("TOPLEFT", 2, -2)
            cell:SetScript("OnClick", function(self) board:Click(SquareAt(self.column, self.row)) end)
            board.cells[#board.cells + 1] = cell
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

    -- Promotion picker: four pieces over the board until one is chosen.
    local picker = CreateFrame("Frame", nil, board)
    picker:SetSize(SQUARE * 4 + 16, SQUARE + 16)
    picker:SetPoint("CENTER", area, "CENTER")
    picker:SetFrameLevel(area:GetFrameLevel() + 20)
    style.Panel(picker)
    picker:Hide()
    picker.buttons = {}
    for index, promo in ipairs({ "q", "r", "b", "n" }) do
        local button = CreateFrame("Button", nil, picker)
        button:SetSize(SQUARE, SQUARE)
        button:SetPoint("LEFT", 8 + (index - 1) * SQUARE, 0)
        button.piece = PieceLayers(button, SQUARE - 4)
        button.promo = promo
        button:SetScript("OnClick", function(self)
            local uci = picker.uci .. self.promo
            picker:Hide()
            board.selected = nil
            ns.match.Play(uci)
        end)
        picker.buttons[index] = button
    end
    board.picker = picker

    function board:Paint()
        local state = self.state
        if not state then
            return
        end
        local light, dark, edge = ns.BoardPalette(ns.GameOption("chess", "board"))
        local secondary = parts.Legible(style.Color("secondary"))
        local hints = ns.GameOption("chess", "hints")
        local coords = ns.GameOption("chess", "coords")
        local showLast = ns.GameOption("chess", "lastMove")
        local targets = {}
        if self.selected then
            for _, m in ipairs(chess.MovesFrom(state, self.selected)) do
                targets[m.to] = m
            end
            if self.rookCastle then
                targets[self.rookCastle.king] = self.rookCastle.move
            end
        end
        for _, cell in ipairs(self.cells) do
            local sq = SquareAt(cell.column, cell.row)
            local file, rank = (sq - 21) % 10, math.floor((sq - 21) / 10)
            local isLight = (file + rank) % 2 == 1
            local color = isLight and light or dark
            cell.back:SetColorTexture(color[1], color[2], color[3], 1)
            local piece = chess.PieceAt(state, file, rank)
            PaintPiece(cell.piece, piece, edge)
            local last = showLast and state.last and (state.last.from == sq or state.last.to == sq)
            cell.tint:SetColorTexture(secondary[1], secondary[2], secondary[3], 0.32)
            cell.tint:SetShown(last and true or false)
            local king = piece and piece:lower() == "k" and chess.Owner(piece) == state.side
            cell.alarm:SetShown(king and state.inCheck and not state.result and true or false)
            local target = targets[sq]
            local mark = isLight and dark or light
            cell.dot:SetVertexColor(mark[1], mark[2], mark[3], 0.85)
            cell.ring:SetVertexColor(mark[1], mark[2], mark[3], 0.85)
            cell.dot:SetShown(hints and target ~= nil and not piece or false)
            cell.ring:SetShown(hints and target ~= nil and piece ~= nil and chess.Owner(piece) ~= state.side or false)
            cell.pick:SetVertexColor(edge[1], edge[2], edge[3], 0.95)
            cell.pick:SetShown(self.selected == sq)
            local text = isLight and dark or light
            cell.file:SetTextColor(text[1], text[2], text[3], 0.9)
            cell.rank:SetTextColor(text[1], text[2], text[3], 0.9)
            cell.file:SetText((coords and cell.row == 7) and ("abcdefgh"):sub(file + 1, file + 1) or "")
            cell.rank:SetText((coords and cell.column == 0) and tostring(rank + 1) or "")
        end
        local bottomSide = self.flipped and "b" or "w"
        for strip, side in pairs({ [self.bottomStrip] = bottomSide, [self.topStrip] = bottomSide == "w" and "b" or "w" }) do
            local taken = state.captured[side]
            for index, holder in ipairs(strip.icons) do
                PaintPiece(holder.piece, taken[index], edge)
            end
            local lead = 0
            for _, piece in ipairs(state.captured[side]) do lead = lead + VALUES[piece:lower()] end
            for _, piece in ipairs(state.captured[side == "w" and "b" or "w"]) do lead = lead - VALUES[piece:lower()] end
            strip.lead:ClearAllPoints()
            strip.lead:SetPoint("LEFT", strip, "LEFT", math.max(1, #taken) * (STRIP - 2) + 8, 0)
            strip.lead:SetText(lead > 0 and ("+" .. lead) or "")
        end
        for _, button in ipairs(picker.buttons) do
            local mySide = chess.SideOf(state, self.mine) or "w"
            PaintPiece(button.piece, mySide == "w" and button.promo:upper() or button.promo, edge)
        end
    end

    -- Figurine notation: the piece letter becomes the piece itself, in the chosen set.
    local function Notation(san, color)
        if ns.GameOption("chess", "notation") == "letters" then
            return san
        end
        local tint = string.format("%d:%d:%d", math.floor(color[1] * 255), math.floor(color[2] * 255), math.floor(color[3] * 255))
        local function Figure(letter)
            local path = style.MEDIA .. "chess\\" .. ns.GameOption("chess", "pieces") .. "-" .. NAMES[letter:lower()] .. "-fill"
            return "|T" .. path .. ":15:15:0:1:64:64:0:64:0:64:" .. tint .. "|t"
        end
        return (san:gsub("^([KQRBN])", Figure):gsub("=([QRBN])", function(letter) return "=" .. Figure(letter) end))
    end

    local function ResultLine(state, result)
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
            return "Game abandoned"
        end
        return reason and (score .. "  " .. reason) or score
    end

    function board:FillMoves()
        local state = self.state
        self.list:Fill(#state.sans, function(ply, color) return Notation(state.sans[ply], color) end,
            self.result and ResultLine(state, self.result))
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

    function board:Click(sq)
        local state = self.state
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
                ns.match.Play(uci)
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

    function board:Update(state, mine, canPlay, result)
        local changed = self.state ~= state or self.moveCount ~= #state.sans or self.shownResult ~= result
            or self.notation ~= ns.GameOption("chess", "notation") .. ns.GameOption("chess", "pieces")
        self.state, self.mine, self.canPlay, self.result = state, mine, canPlay, result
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
        self:Paint()
    end

    parts.OnRepaint(function() board:Paint() end)
    return board
end
