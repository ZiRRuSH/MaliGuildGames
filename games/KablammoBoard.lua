local _, ns = ...
local style, parts = ns.style, ns.parts
local K = ns.games.kablammo

local SIZE = K.SIZE
local CELL = 26
local GRID = CELL * SIZE
local LEFT, TOP = 16, -44
local GAP = 40
local WIDTH = LEFT * 2 + GRID * 2 + GAP
local TRACK = 14
local HEIGHT = 352 + TRACK + 10
local CALL_TIME = 1.6
local FLAME_FRAMES = 16
local FLAME_FPS = 14

local function Media(name)
    return style.MEDIA .. "kablammo\\" .. name
end

local function FirstName(t, seat)
    local name = t and t.seats[seat]
    if not name then
        return "Seat " .. seat
    end
    return ns.tables.IsBot(name) and "Jester" or ns.FirstName(name)
end

-- One 10x10 grid: the ground, faint lines, a button per square for clicks and marks.
local function Grid(board, x, title)
    local grid = CreateFrame("Frame", nil, board)
    grid:SetPoint("TOPLEFT", x, TOP)
    grid:SetSize(GRID, GRID)
    grid.ground = grid:CreateTexture(nil, "BACKGROUND")
    grid.ground:SetAllPoints()
    grid.lines = {}
    for i = 1, SIZE - 1 do
        for _, across in ipairs({ true, false }) do
            local line = grid:CreateTexture(nil, "BORDER")
            if across then
                line:SetPoint("TOPLEFT", 0, -i * CELL)
                line:SetSize(GRID, 1)
            else
                line:SetPoint("TOPLEFT", i * CELL, 0)
                line:SetSize(1, GRID)
            end
            line:SetColorTexture(0.08, 0.05, 0.03, 0.4)
            grid.lines[#grid.lines + 1] = line
            local shine = grid:CreateTexture(nil, "BORDER")
            shine:SetPoint("TOPLEFT", line, "TOPLEFT", across and 0 or 1, across and -1 or 0)
            shine:SetSize(across and GRID or 1, across and 1 or GRID)
            shine:SetColorTexture(1, 0.94, 0.82, 0.08)
        end
    end
    grid.title = parts.Text(board, "GameFontNormalSmall")
    grid.title:SetPoint("BOTTOMLEFT", grid, "TOPLEFT", 0, 6)
    grid.title:SetText(title)
    grid.cells = {}
    for cell = 0, SIZE * SIZE - 1 do
        local row, column = K.RowColumn(cell)
        local button = CreateFrame("Button", nil, grid)
        button:SetSize(CELL, CELL)
        button:SetPoint("TOPLEFT", column * CELL, -row * CELL)
        button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        button:SetFrameLevel(grid:GetFrameLevel() + 3)
        button.cell = cell
        button.glow = button:CreateTexture(nil, "BACKGROUND")
        button.glow:SetAllPoints()
        button.glow:Hide()
        button.mark = button:CreateTexture(nil, "OVERLAY")
        button.mark:SetPoint("CENTER")
        button.mark:SetSize(CELL, CELL)
        button.mark:Hide()
        grid.cells[cell] = button
    end
    grid.pieces = {}
    for index = 1, #K.FLEET do
        local piece = grid:CreateTexture(nil, "ARTWORK")
        piece:Hide()
        grid.pieces[index] = piece
    end
    return grid
end

-- Under each grid, its five pieces in a row: whole while afloat, a wreck once sunk.
local function Tracker(board, grid)
    local slots, x = {}, 0
    for index, length in ipairs(K.FLEET) do
        local slot = CreateFrame("Button", nil, board)
        slot:SetSize(length * TRACK, TRACK)
        slot:SetPoint("TOPLEFT", grid, "BOTTOMLEFT", x, -6)
        slot.art = slot:CreateTexture(nil, "ARTWORK")
        slot.art:SetAllPoints()
        slot.art:SetTexCoord(0, length * 32 / 256, 0, 1)
        slot:SetScript("OnEnter", function(self)
            if self.name then
                ns.ui.Tip(self, self.name, length .. " squares" .. (self.sunk and ", sunk" or ", afloat"))
            end
        end)
        slot:SetScript("OnLeave", function() GameTooltip:Hide() end)
        slots[index] = slot
        x = x + length * TRACK + (GRID - 17 * TRACK) / 4
    end
    return slots
end

-- Where each piece a shooter sank lay, by piece number, from the sinking answers.
local function Wrecks(shots)
    local wrecks = {}
    for _, shot in ipairs(shots or {}) do
        local index, cells, cell, way = K.SunkPiece(shot.result)
        if index then wrecks[index] = { cells = cells, cell = cell, way = way } end
    end
    return wrecks
end

local function PlacePiece(texture, mode, index, cell, way, wrecked)
    local art = (K.ART[mode] or K.ART.harbor)[index] .. (wrecked and "-wreck" or "")
    local length = K.FLEET[index]
    local row, column = K.RowColumn(cell)
    local reach = length * 32 / 256
    if way == "h" then
        parts.Art(texture, Media(art))
        texture:SetTexCoord(0, reach, 0, 1)
        texture:SetSize(length * CELL, CELL)
    else
        parts.Art(texture, Media(art .. "-up"))
        texture:SetTexCoord(0, 1, 0, reach)
        texture:SetSize(CELL, length * CELL)
    end
    texture:ClearAllPoints()
    texture:SetPoint("TOPLEFT", column * CELL, -row * CELL)
    texture:Show()
end

function K.Board(parent)
    local board = CreateFrame("Frame", nil, parent)
    board:SetSize(WIDTH, HEIGHT)
    board.width, board.height = WIDTH, HEIGHT
    style.Panel(board, 0.7)

    board.home = Grid(board, LEFT, "Your fleet")
    board.away = Grid(board, LEFT + GRID + GAP, "Their side")

    board.status = parts.Text(board, "GameFontHighlight")
    board.status:SetPoint("TOPLEFT", LEFT, -10)
    board.status:SetWidth(WIDTH - LEFT * 2)

    board.call = parts.Text(board, "GameFontNormalLarge")
    board.call:SetPoint("BOTTOM", board.away, "TOP", 0, 22)

    board.home.tracker = Tracker(board, board.home)
    board.away.tracker = Tracker(board, board.away)
    board.burning = {}

    local below = TOP - GRID - 12 - TRACK - 10
    board.shuffle = parts.Button(board, "Shuffle", 80)
    board.shuffle:SetPoint("TOPLEFT", LEFT, below)
    board.ready = parts.Button(board, "Ready", 80)
    board.ready:SetPoint("LEFT", board.shuffle, "RIGHT", 8, 0)
    board.hint = parts.Text(board, "GameFontHighlightSmall")
    board.hint:SetPoint("LEFT", board.ready, "RIGHT", 10, 0)
    board.hint:SetTextColor(0.62, 0.62, 0.62)
    board.hint:SetText("Right-click turns a piece.")

    local right = LEFT + GRID + GAP
    board.pips = {}
    for i = 1, #K.FLEET do
        local pip = board:CreateTexture(nil, "ARTWORK")
        pip:SetSize(14, 14)
        pip:SetPoint("TOPLEFT", right + (i - 1) * 18, below - 6)
        parts.Art(pip, Media("shot"))
        board.pips[i] = pip
    end
    board.fire = parts.Button(board, "Fire", 80)
    board.fire:SetPoint("TOPLEFT", right + 100, below)
    board.mega = CreateFrame("Button", nil, board)
    board.mega:SetSize(30, 30)
    board.mega:SetPoint("TOPRIGHT", board, "TOPRIGHT", -LEFT, below + 3)
    board.mega.icon = board.mega:CreateTexture(nil, "ARTWORK")
    board.mega.icon:SetAllPoints()
    parts.Art(board.mega.icon, Media("mega-bomb"))
    board.mega.ring = board.mega:CreateTexture(nil, "BACKGROUND")
    board.mega.ring:SetPoint("CENTER")
    board.mega.ring:SetSize(36, 36)
    board.mega:SetScript("OnEnter", function(self)
        ns.ui.Tip(self, "Mega Bomb", board.megaUsed and "Already used." or
            "Hits a square and the four around it. Click it, then pick a square. Uses your whole turn.")
    end)
    board.mega:SetScript("OnLeave", function() GameTooltip:Hide() end)

    board.selected = {}

    -- What the player sees: their own grid on the left, the other side on the right.
    -- Watchers see seat 1 on the left and never see pieces that haven't been revealed.
    function board:Sides()
        local own = self.mine or 1
        return own, 3 - own
    end

    function board:Layout()
        local state = self.state
        local own = self:Sides()
        if self:Placing() then
            return self.draft
        end
        local secret = self.mine and K.Secret(state, own)
        return secret and K.ParseLayout(secret.layout)
    end

    function board:Placing()
        local state = self.state
        return self.mine ~= nil and state.phase == "setup" and not state.ready[self.mine] and not self.result
            and not K.Secret(state, self.mine)
    end

    function board:Aiming()
        local state = self.state
        return self.mine ~= nil and state.phase == "play" and not state.pending and state.turn == self.mine
            and not self.result
    end

    function board:Ghost()
        local held = self.held and self.draft and self.draft[self.held]
        if not held or not self.hover then
            return nil
        end
        local cells = K.PieceCells(self.hover, self.heldWay or held.way, K.FLEET[self.held])
        if not cells then
            return {}, false
        end
        local fits = true
        for index, piece in ipairs(self.draft) do
            if index ~= self.held then
                for _, a in ipairs(piece.cells) do
                    for _, b in ipairs(cells) do
                        if a == b then fits = false end
                    end
                end
            end
        end
        return cells, fits
    end

    function board:Move(index, cell, way)
        local piece = self.draft[index]
        local cells = K.PieceCells(cell, way, K.FLEET[index])
        if not cells then
            return false
        end
        for other, placed in ipairs(self.draft) do
            if other ~= index then
                for _, a in ipairs(placed.cells) do
                    for _, b in ipairs(cells) do
                        if a == b then return false end
                    end
                end
            end
        end
        piece.cell, piece.way, piece.cells = cell, way, cells
        return true
    end

    -- Turning keeps the clicked square where it is, sliding the piece along
    -- its new direction as little as it takes to fit.
    function board:Turn(index, cell)
        local piece = self.draft[index]
        local way = piece.way == "h" and "v" or "h"
        local length = K.FLEET[index]
        local along = 0
        for i, c in ipairs(piece.cells) do
            if c == cell then along = i - 1 end
        end
        local row, column = K.RowColumn(cell)
        local tried = {}
        for distance = 0, length - 1 do
            for _, shift in ipairs({ along - distance, along + distance }) do
                if shift >= 0 and shift < length and not tried[shift] then
                    tried[shift] = true
                    local r, c = row - (way == "v" and shift or 0), column - (way == "h" and shift or 0)
                    if r >= 0 and c >= 0 and self:Move(index, r * K.SIZE + c, way) then
                        return true
                    end
                end
            end
        end
        return false
    end

    function board:PieceAt(cell)
        for index, piece in ipairs(self.draft or {}) do
            for _, c in ipairs(piece.cells) do
                if c == cell then return index end
            end
        end
    end

    function board:ClickHome(cell, button)
        if not self:Placing() then
            return
        end
        if button == "RightButton" then
            if self.held then
                self.heldWay = (self.heldWay or self.draft[self.held].way) == "h" and "v" or "h"
            else
                local index = self:PieceAt(cell)
                if index and not self:Turn(index, cell) then
                    self.message = "There's no room to turn it there."
                end
            end
        elseif self.held then
            if self:Move(self.held, cell, self.heldWay or self.draft[self.held].way) then
                self.held, self.heldWay = nil, nil
            else
                self.message = "It doesn't fit there."
            end
        else
            self.held, self.heldWay = self:PieceAt(cell), nil
        end
        self:Paint()
    end

    function board:ClickAway(cell)
        if not self:Aiming() or K.ShotAt(self.state, self.mine, cell) then
            return
        end
        if self.megaArmed then
            self.megaArmed = nil
            ns.match.Play("b" .. cell)
            return
        end
        local allowed = K.ShotsAllowed(self.state, self.mine)
        if allowed == 1 then
            ns.match.Play("f" .. cell)
            return
        end
        if self.selected[cell] then
            self.selected[cell] = nil
        elseif self:SelectedCount() < allowed then
            self.selected[cell] = true
        end
        self:Paint()
    end

    function board:SelectedCount()
        local count = 0
        for _ in pairs(self.selected) do count = count + 1 end
        return count
    end

    for cell, button in pairs(board.home.cells) do
        button:SetScript("OnClick", function(_, which) board:ClickHome(cell, which) end)
        button:SetScript("OnEnter", function() board.hover = cell board:PaintGhost() end)
        button:SetScript("OnLeave", function() if board.hover == cell then board.hover = nil end board:PaintGhost() end)
    end
    for cell, button in pairs(board.away.cells) do
        button:SetScript("OnClick", function() board:ClickAway(cell) end)
        button:SetScript("OnEnter", function() board.aimAt = cell board:PaintAim() end)
        button:SetScript("OnLeave", function() if board.aimAt == cell then board.aimAt = nil end board:PaintAim() end)
    end
    board.shuffle:SetScript("OnClick", function()
        local _, pieces = K.RandomLayout()
        board.draft, board.held, board.heldWay = pieces, nil, nil
        board:Paint()
    end)
    -- Ready locks the pieces at once; the move itself goes out when it's this player's turn to send it.
    board.ready:SetScript("OnClick", function()
        if board:Placing() and board.draft then
            board.held, board.heldWay = nil, nil
            local move = K.Commit(board.state, board.mine, K.LayoutText(board.draft))
            if K.Turn(board.state) == board.mine then
                ns.match.Play(move)
            end
            board:Paint()
        end
    end)
    board.fire:SetScript("OnClick", function()
        local cells = {}
        for cell in pairs(board.selected) do cells[#cells + 1] = cell end
        table.sort(cells)
        if board:Aiming() and #cells == K.ShotsAllowed(board.state, board.mine) then
            wipe(board.selected)
            ns.match.Play("f" .. table.concat(cells, ","))
        end
    end)
    board.mega:SetScript("OnClick", function()
        if board:Aiming() and board.state.mega and not board.state.megaUsed[board.mine] then
            board.megaArmed = not board.megaArmed or nil
            wipe(board.selected)
            board:Paint()
        end
    end)

    function board:PaintGhost()
        local cells, fits = self:Ghost()
        local on = {}
        for _, c in ipairs(cells or {}) do on[c] = true end
        for cell, button in pairs(self.home.cells) do
            local piece = self.held and self.draft[self.held]
            local holding = piece and not on[cell] and self:PieceAt(cell) == self.held
            if on[cell] then
                button.glow:SetColorTexture(fits and 0.4 or 0.9, fits and 0.9 or 0.3, 0.4, 0.35)
                button.glow:Show()
            elseif holding then
                button.glow:SetColorTexture(1, 1, 1, 0.18)
                button.glow:Show()
            else
                button.glow:Hide()
            end
        end
    end

    function board:PaintAim()
        local accent = parts.Legible(style.Color("accent"))
        local aiming = self.state and self:Aiming()
        local plus = {}
        if aiming and self.megaArmed and self.aimAt then
            for _, c in ipairs(K.MegaCells(self.state, self.mine, self.aimAt)) do plus[c] = true end
        end
        for cell, button in pairs(self.away.cells) do
            local lit = aiming and (self.selected[cell] or plus[cell] or (self.aimAt == cell and not self.megaArmed))
            button.glow:SetShown(lit and true or false)
            if lit then
                button.glow:SetColorTexture(accent[1], accent[2], accent[3], self.selected[cell] and 0.5 or 0.3)
            end
        end
    end

    function board:PaintMarks(grid, shots, mode)
        for _, button in pairs(grid.cells) do
            button.mark:Hide()
            button.mark:ClearAllPoints()
            button.mark:SetPoint("CENTER")
            button.mark:SetSize(CELL, CELL)
            button.mark:SetTexCoord(0, 1, 0, 1)
            button.burning = nil
        end
        local wrecked = {}
        for _, wreck in pairs(Wrecks(shots)) do
            for _, c in ipairs(wreck.cells) do wrecked[c] = true end
        end
        for _, shot in ipairs(shots) do
            local button = grid.cells[shot.cell]
            local art = shot.result == "m" and (mode == "siege" and "crater" or "splash")
                or (shot.result and "fire" or nil)
            if wrecked[shot.cell] then
                self:Burn(button)
            elseif art then
                parts.Art(button.mark, Media(art))
                button.mark:SetAlpha(1)
                button.mark:Show()
            elseif not shot.result then
                parts.Art(button.mark, Media(mode == "siege" and "crater" or "splash"))
                button.mark:SetAlpha(0.45)
                button.mark:Show()
            end
        end
    end

    -- A wreck burns: each square plays the flame flipbook at its own size and
    -- starting frame, rising from the bottom of the square.
    function board:Burn(button)
        local size = CELL * (0.9 + (button.cell * 7 % 10) / 30)
        parts.Art(button.mark, Media("flames"))
        button.mark:ClearAllPoints()
        button.mark:SetPoint("BOTTOM", button, "BOTTOM", (button.cell * 3 % 5) - 2, 1)
        button.mark:SetSize(size, size)
        button.mark:SetAlpha(1)
        button.mark:Show()
        button.burning = (button.cell * 5) % FLAME_FRAMES
        self.burning[button] = true
        self:Flicker(button, GetTime())
    end

    function board:Flicker(button, now)
        local frame = math.floor(now * FLAME_FPS + button.burning) % FLAME_FRAMES
        local column, row = frame % 4, math.floor(frame / 4)
        button.mark:SetTexCoord(column / 4, (column + 1) / 4, row / 4, (row + 1) / 4)
        button.frame = frame
    end

    -- Sunk pieces show as wrecks where they lay, on either grid; the rest of a
    -- fleet shows only to its owner, or to everyone once it's revealed.
    function board:PaintPieces(grid, layout, mode, shots, faded)
        for _, texture in ipairs(grid.pieces) do
            texture:Hide()
        end
        local wrecks = Wrecks(shots)
        for index = 1, #K.FLEET do
            local texture, wreck, piece = grid.pieces[index], wrecks[index], layout and layout[index]
            if wreck then
                PlacePiece(texture, mode, index, wreck.cell, wreck.way, true)
                texture:SetAlpha(1)
            elseif piece then
                PlacePiece(texture, mode, index, piece.cell, piece.way)
                texture:SetAlpha(faded and 0.55 or ((self.held == index) and 0.5 or 1))
            end
        end
        local names = K.PIECES[mode] or K.PIECES.harbor
        for index, slot in ipairs(grid.tracker) do
            local art = (K.ART[mode] or K.ART.harbor)[index]
            parts.Art(slot.art, Media(art .. (wrecks[index] and "-wreck" or "")))
            slot.art:SetAlpha(wrecks[index] and 0.75 or 1)
            slot.name, slot.sunk = names[index], wrecks[index] ~= nil
        end
    end

    function board:StatusText()
        local state, t = self.state, self.table
        local own, other = self:Sides()
        if self.result then
            return ""
        elseif state.phase == "setup" then
            if self:Placing() then
                return self.held and "Click a square to put it down, or right-click to turn it."
                    or "Place your fleet: click a piece to move it. Click Ready when you're set."
            elseif self.mine then
                return "Ready. Waiting for " .. FirstName(t, other) .. " to finish placing."
            end
            return "Both players are placing their pieces."
        elseif state.phase == "reveal" then
            return "Revealing both fleets..."
        elseif self:Aiming() then
            local allowed = K.ShotsAllowed(state, own)
            if self.megaArmed then
                return "Mega Bomb armed: pick a square."
            elseif allowed > 1 then
                return string.format("Your turn: pick %d squares, then Fire.", allowed)
            end
            return "Your turn: pick a square on their side."
        elseif state.pending then
            return FirstName(t, 3 - state.pending) .. " is checking the damage..."
        end
        return FirstName(t, state.turn) .. " is aiming..."
    end

    function board:Paint()
        local state = self.state
        if not state then
            return
        end
        local mode = state.mode
        local own, other = self:Sides()
        for _, grid in ipairs({ self.home, self.away }) do
            parts.Art(grid.ground, Media("ground-" .. mode))
        end
        local t = self.table
        self.home.title:SetText(self.mine and "Your fleet" or (FirstName(t, own) .. "'s fleet"))
        self.away.title:SetText(self.mine and (FirstName(t, other) .. "'s side") or (FirstName(t, other) .. "'s fleet"))
        if self:Placing() and not self.draft then
            local _, pieces = K.RandomLayout()
            self.draft = pieces
        end
        self:PaintPieces(self.home, self:Layout(), mode, state.shots[other])
        local revealed = state.reveals[other] and K.ParseLayout(state.reveals[other])
        self:PaintPieces(self.away, revealed, mode, state.shots[own], true)
        self:PaintMarks(self.home, state.shots[other], mode)
        self:PaintMarks(self.away, state.shots[own], mode)

        local placing, aiming = self:Placing(), self:Aiming()
        self.shuffle:SetShown(placing)
        self.ready:SetShown(placing)
        self.hint:SetShown(placing)
        local allowed = state.phase == "play" and K.ShotsAllowed(state, own) or 0
        local salvo = state.salvo and state.phase == "play" and self.mine ~= nil
        local chosen = self:SelectedCount()
        local accent = parts.Legible(style.Color("accent"))
        for i, pip in ipairs(self.pips) do
            pip:SetShown(salvo and i <= allowed)
            local spent = aiming and i <= chosen
            pip:SetVertexColor(spent and 0.45 or accent[1], spent and 0.45 or accent[2], spent and 0.45 or accent[3], 1)
        end
        self.fire:SetShown(salvo and aiming and allowed > 1 and not self.megaArmed)
        self.fire:SetEnabled(chosen == allowed)
        self.fire:SetText(allowed > 1 and ("Fire " .. allowed) or "Fire")
        self.megaUsed = state.megaUsed[own]
        self.mega:SetShown(state.mega and self.mine ~= nil and state.phase ~= "setup")
        self.mega.icon:SetDesaturated(self.megaUsed and true or false)
        self.mega.icon:SetAlpha(self.megaUsed and 0.35 or 1)
        self.mega.ring:SetColorTexture(accent[1], accent[2], accent[3], self.megaArmed and 0.45 or 0)

        self.status:SetText(self.message or self:StatusText())
        self.message = nil
        self:PaintGhost()
        self:PaintAim()
    end

    -- A short call over the target grid for each answered volley.
    function board:Announce(state)
        local last = state.last
        if not last then
            return
        end
        local results = {}
        for _, shot in ipairs(state.shots[last.seat]) do
            for _, cell in ipairs(last.cells) do
                if shot.cell == cell and shot.result then results[#results + 1] = shot.result end
            end
        end
        if #results == 0 then
            return
        end
        local hits, sunk = 0, nil
        for _, result in ipairs(results) do
            if result ~= "m" then hits = hits + 1 end
            local index = K.SunkPiece(result)
            if index then sunk = index end
        end
        local text
        if sunk then
            text = "Sunk the " .. K.PieceName(state, sunk) .. "!"
        elseif hits > 1 then
            text = hits .. " hits!"
        elseif hits == 1 then
            text = "Hit!"
        else
            text = #results > 1 and "All misses" or "Miss"
        end
        if last.mega then
            text = "Kablammo! " .. text
        end
        self.call:SetText(text)
        self.callUntil = GetTime() + CALL_TIME
    end

    board:SetScript("OnUpdate", function(self)
        local now = GetTime()
        for button in pairs(self.burning) do
            if button.burning then
                self:Flicker(button, now)
            else
                self.burning[button] = nil
            end
        end
        if self.callUntil then
            local left = self.callUntil - GetTime()
            if left <= 0 then
                self.callUntil = nil
                self.call:SetText("")
            else
                self.call:SetAlpha(math.min(1, left / 0.4))
            end
        end
    end)

    function board:Update(state, mine, canPlay, result)
        local match = ns.match.Current()
        local key = match and (match.tableId .. ":" .. match.gameNumber)
        if key ~= self.key then
            self.key, self.draft, self.held, self.heldWay, self.megaArmed, self.answered = key, nil, nil, nil, nil, nil
            wipe(self.selected)
        end
        local answered = 0
        for _, list in ipairs(state.shots) do
            for _, shot in ipairs(list) do
                if shot.result then answered = answered + 1 end
            end
        end
        if self.answered and answered > self.answered then
            self:Announce(state)
        end
        self.answered = answered
        self.state, self.mine, self.canPlay, self.result = state, mine, canPlay, result
        self.table = match and ns.tables.Get(match.tableId)
        if not self:Aiming() then
            wipe(self.selected)
            self.megaArmed = nil
        end
        self:Paint()
    end

    parts.OnRepaint(function() board:Paint() end)
    return board
end

function K.Status(state, seat, t)
    if state.phase == "setup" then
        if seat and not state.ready[seat] and not K.Secret(state, seat) then
            return "Place your fleet, then click Ready."
        end
        return "Waiting for both fleets to be placed."
    elseif state.phase == "reveal" then
        return "Revealing both fleets."
    end
end
