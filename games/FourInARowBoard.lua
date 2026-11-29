local _, ns = ...
local style, parts = ns.style, ns.parts
local four = ns.games.four

local CELL, DISC = 34, 26
local PAD = 12
local PARTNERS = {
    { 242 / 255, 158 / 255, 59 / 255 },
    { 108 / 255, 255 / 255, 154 / 255 },
    { 226 / 255, 210 / 255, 255 / 255 },
}

local function Hue(color)
    local r, g, b = color[1], color[2], color[3]
    local high, low = math.max(r, g, b), math.min(r, g, b)
    if high == low then
        return 0
    end
    local d = high - low
    local h
    if high == r then
        h = ((g - b) / d) % 6
    elseif high == g then
        h = (b - r) / d + 2
    else
        h = (r - g) / d + 4
    end
    return h * 60
end

-- The other side always gets whichever partner color sits furthest from your accent.
local function Partner(accent)
    local best, distance = PARTNERS[1], -1
    local hue = Hue(accent)
    for _, color in ipairs(PARTNERS) do
        local d = math.abs(Hue(color) - hue) % 360
        d = math.min(d, 360 - d)
        if d > distance then
            best, distance = color, d
        end
    end
    return best
end
four.Partner = Partner

function four.Board(parent)
    local width, height = four.columns * CELL + PAD * 2, four.rows * CELL + PAD * 2
    local board = CreateFrame("Frame", nil, parent)
    board:SetSize(width, height)
    board.width, board.height = width, height
    style.Panel(board, 0.7)
    board.cells = {}
    board.columns = {}

    local function Center(column, row)
        return PAD + (column - 0.5) * CELL, PAD + (row - 0.5) * CELL
    end

    for row = 1, four.rows do
        for column = 1, four.columns do
            local x, y = Center(column, row)
            local cell = {}
            cell.hole = parts.Icon(board, "ring", DISC, "border")
            cell.hole:SetPoint("CENTER", board, "BOTTOMLEFT", x, y)
            cell.disc = board:CreateTexture(nil, "ARTWORK")
            cell.disc:SetSize(DISC, DISC)
            cell.disc:SetPoint("CENTER", board, "BOTTOMLEFT", x, y)
            parts.Art(cell.disc, style.Icon("disc"))
            cell.rim = board:CreateTexture(nil, "OVERLAY")
            cell.rim:SetSize(DISC, DISC)
            cell.rim:SetPoint("CENTER", board, "BOTTOMLEFT", x, y)
            parts.Art(cell.rim, style.Icon("ring"))
            cell.mark = board:CreateTexture(nil, "OVERLAY")
            cell.mark:SetSize(DISC + 8, DISC + 8)
            cell.mark:SetPoint("CENTER", board, "BOTTOMLEFT", x, y)
            parts.Art(cell.mark, style.Icon("ring"))
            cell.mark:Hide()
            cell.glow = board:CreateTexture(nil, "OVERLAY")
            cell.glow:SetSize(DISC + 8, DISC + 8)
            cell.glow:SetPoint("CENTER", board, "BOTTOMLEFT", x, y)
            parts.Art(cell.glow, style.Icon("ring"))
            cell.glow:Hide()
            board.cells[four.Index(column, row)] = cell
        end
    end

    board.ghost = board:CreateTexture(nil, "OVERLAY")
    board.ghost:SetSize(DISC, DISC)
    parts.Art(board.ghost, style.Icon("disc"))
    board.ghost:Hide()

    -- Your seat is drawn solid in your accent; the other is a ring in the partner color.
    local function Paint(cell, seat, mine)
        if seat == 0 then
            cell.disc:Hide()
            cell.rim:Hide()
            return
        end
        local accent = style.Color("accent")
        local partner = Partner(accent)
        local own = seat == mine or (not mine and seat == 1)
        local color = own and accent or partner
        cell.disc:SetVertexColor(color[1], color[2], color[3], own and 1 or 0.28)
        cell.disc:Show()
        cell.rim:SetVertexColor(color[1], color[2], color[3], 1)
        cell.rim:SetShown(not own)
    end

    function board:Update(state, mine, canPlay, result)
        self.state, self.mine, self.canPlay, self.result = state, mine, canPlay, result
        -- The newest disc gets an outline in the theme's secondary color until the next move.
        local secondary = parts.Legible(style.Color("secondary"))
        for index, cell in ipairs(self.cells) do
            Paint(cell, state.cells[index], mine)
            cell.glow:Hide()
            cell.mark:SetVertexColor(secondary[1], secondary[2], secondary[3], 0.9)
            cell.mark:SetShown(index == state.last and not result and ns.GameOption("four", "lastMove") and true or false)
        end
        self.winning = {}
        if result and result.line then
            for _, index in ipairs(result.line) do
                self.winning[#self.winning + 1] = self.cells[index].glow
            end
        end
        if not canPlay then
            self.ghost:Hide()
        end
    end

    local function ShowGhost(column)
        local row = board.canPlay and board.state and ns.GameOption("four", "ghost") and four.DropRow(board.state, column)
        if not row then
            board.ghost:Hide()
            return
        end
        local x, y = Center(column, row)
        local accent = style.Color("accent")
        board.ghost:ClearAllPoints()
        board.ghost:SetPoint("CENTER", board, "BOTTOMLEFT", x, y)
        board.ghost:SetVertexColor(accent[1], accent[2], accent[3], 0.35)
        board.ghost:Show()
    end

    for column = 1, four.columns do
        local button = CreateFrame("Button", nil, board)
        button:SetSize(CELL, height - PAD * 2)
        button:SetPoint("BOTTOMLEFT", PAD + (column - 1) * CELL, PAD)
        button.column = column
        button:SetScript("OnEnter", function() ShowGhost(column) end)
        button:SetScript("OnLeave", function() board.ghost:Hide() end)
        button:SetScript("OnClick", function()
            if board.canPlay and ns.match.Play(tostring(column)) then
                ShowGhost(column)
            end
        end)
        board.columns[column] = button
    end

    local clock = 0
    board:SetScript("OnUpdate", function(self, delta)
        if not self.winning or #self.winning == 0 then
            return
        end
        clock = clock + delta
        local highlight = style.Color("accent")
        local alpha = 0.55 + 0.45 * math.sin(clock * 4)
        for _, glow in ipairs(self.winning) do
            glow:SetVertexColor(highlight[1], highlight[2], highlight[3], alpha)
            glow:Show()
        end
    end)

    parts.OnRepaint(function()
        if board.state then
            board:Update(board.state, board.mine, board.canPlay, board.result)
        end
    end)
    return board
end
