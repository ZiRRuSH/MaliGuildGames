local _, ns = ...
local style, parts, cards, T = ns.style, ns.parts, ns.cards, ns.tables

-- The lobby as a room: each table drawn small on the floor the way its own
-- game draws it, in the style you picked for that game, with its seats
-- around it and a caption below. Tables fill a grid a row at a time.
local room = {}
ns.lobbyRoom = room

local CELL_W, CELL_H = 210, 190
room.CELL_W, room.CELL_H = CELL_W, CELL_H
local CAPTION_Y, CAPTION_H = 150, 36
local TOKEN = 22
local CARD_W, CARD_H = 140, 78
local POOL_K = 0.19
local BOARD, BORDER = 76, 5
local DARTBOARD = 64
local SHUFFLE_W, SHUFFLE_H = 96, 117
local SPOT = 34
local OPEN = { 0.45, 0.87, 0.47 }
local DIM = { 0.66, 0.66, 0.66 }
local WARN = { 1, 0.62, 0.25 }
local CREAM = { 0.95, 0.9, 0.78 }
local GLOW = style.MEDIA .. "cards\\room-glow"
local OVAL = style.MEDIA .. "cards\\room-mask"
local CARD_GAMES = { spades = true, hearts = true, thirtyone = true, holdem = true }
local CROSS = { [1] = { 270 }, [2] = { 180, 0 }, [3] = { 90, 210, 330 }, [4] = { 90, 180, 270, 0 } }

local function Kind(gameId)
    if CARD_GAMES[gameId] then return "cards" end
    if gameId == "billiards" or gameId == "chess" or gameId == "darts" or gameId == "shuffleboard" then return gameId end
    return "other"
end

-- Seats round an oval: a cross for up to four, otherwise a row above and a
-- row below, going round the table.
local function RoundSeat(index, count, rx, ry)
    if count <= 4 then
        local a = math.rad(CROSS[count][index])
        return math.cos(a) * rx, math.sin(a) * ry
    end
    local top = math.ceil(count / 2)
    local i, n, y = index, top, ry
    if index > top then
        n = count - top
        i, y = n - (index - top) + 1, -ry
    end
    return (i - (n + 1) / 2) * 44, y
end

local function SideSeat(index, half)
    return index == 1 and -half or half, 0
end

local function CardMini(cell)
    local mini = CreateFrame("Frame", nil, cell)
    mini:SetSize(CARD_W, CARD_H)
    mini.stageY = 74
    mini.felt = cards.Table(mini, CARD_W, CARD_H, 5)
    mini.felt:SetPoint("CENTER")
    local top = CreateFrame("Frame", nil, mini)
    top:SetAllPoints()
    top:SetFrameLevel(mini.felt:GetFrameLevel() + 2)
    mini.icon = top:CreateTexture(nil, "ARTWORK")
    mini.icon:SetSize(22, 22)
    mini.icon:SetPoint("CENTER", 0, 9)
    mini.name = cards.Text(top, 9)
    mini.name:SetPoint("CENTER", 0, -14)
    function mini:Paint(t)
        local game = ns.games[t.game]
        local _, look, felt = cards.Chosen(t.game)
        self.felt:Apply(look, felt, true)
        parts.Art(self.icon, style.Icon(game.icon))
        self.icon:SetVertexColor(CREAM[1], CREAM[2], CREAM[3], 0.9)
        self.name:SetText(game.name:upper())
        self.name:SetTextColor(CREAM[1], CREAM[2], CREAM[3])
    end
    function mini:SeatAt(index, count)
        return RoundSeat(index, count, CARD_W / 2 + 19, CARD_H / 2 + 18)
    end
    return mini
end

local racks = {}

local function PoolMini(cell)
    local pooltable, physics = ns.pooltable, ns.poolphysics
    local edge = pooltable.RAIL * POOL_K
    local w, h = (physics.W + 2 * pooltable.RAIL) * POOL_K, (physics.H + 2 * pooltable.RAIL) * POOL_K
    local mini = CreateFrame("Frame", nil, cell)
    mini:SetSize(w, h)
    mini.stageY = 74
    mini.felt = pooltable.Build(mini, function(texture, x, y)
        texture:SetPoint("TOPLEFT", mini, "TOPLEFT", edge + x, -(edge + y))
    end, POOL_K)
    mini.felt.floor:Hide()
    local top = CreateFrame("Frame", nil, mini)
    top:SetAllPoints()
    top:SetFrameLevel(mini:GetFrameLevel() + 2)
    local size = physics.R * 2 * POOL_K * 1.2
    mini.balls = {}
    for n = 0, 15 do
        local ball = top:CreateTexture(nil, "ARTWORK", nil, 1)
        ball:SetSize(size, size)
        parts.Art(ball, style.Icon("disc"))
        local color = pooltable.BALLS[n]
        if n > 8 then
            ball:SetVertexColor(0.97, 0.95, 0.9, 1)
            ball.band = top:CreateTexture(nil, "ARTWORK", nil, 2)
            ball.band:SetSize(size * 0.6, size * 0.6)
            ball.band:SetPoint("CENTER", ball)
            parts.Art(ball.band, style.Icon("disc"))
            ball.band:SetVertexColor(color[1], color[2], color[3], 1)
        else
            ball:SetVertexColor(color[1], color[2], color[3], 1)
        end
        mini.balls[n] = ball
    end
    function mini:Paint(t)
        self.felt:Paint((pooltable.Resolve()))
        local mode = t.mode == "nine" and "nine" or "eight"
        racks[mode] = racks[mode] or ns.games.billiards.Racked(mode)
        local rack = racks[mode]
        for n, ball in pairs(self.balls) do
            local spot = rack[n]
            ball:SetShown(spot ~= nil)
            if ball.band then ball.band:SetShown(spot ~= nil) end
            if spot then
                ball:ClearAllPoints()
                ball:SetPoint("CENTER", self, "TOPLEFT", edge + spot.x * POOL_K, -(edge + spot.y * POOL_K))
            end
        end
    end
    function mini:SeatAt(index)
        return SideSeat(index, w / 2 + 20)
    end
    return mini
end

local function ChessMini(cell)
    local mini = CreateFrame("Frame", nil, cell)
    mini:SetSize(BOARD, BOARD)
    mini.stageY = 74
    mini.rim = mini:CreateTexture(nil, "BACKGROUND")
    mini.rim:SetAllPoints()
    mini.trim = mini:CreateTexture(nil, "BORDER")
    mini.trim:SetPoint("TOPLEFT", BORDER - 1, -(BORDER - 1))
    mini.trim:SetPoint("BOTTOMRIGHT", -(BORDER - 1), BORDER - 1)
    local square = (BOARD - 2 * BORDER) / 8
    mini.squares = {}
    for rank = 0, 7 do
        for file = 0, 7 do
            local sq = mini:CreateTexture(nil, "ARTWORK")
            sq:SetSize(square, square)
            sq:SetPoint("TOPLEFT", BORDER + file * square, -(BORDER + (7 - rank) * square))
            sq.file, sq.rank = file, rank
            mini.squares[#mini.squares + 1] = sq
        end
    end
    function mini:Paint()
        local board = ns.games.chess.ChosenBoard()
        local edge = board.edge
        self.trim:SetColorTexture(edge[1], edge[2], edge[3], 1)
        if board.squares then
            parts.Art(self.rim, board.rim)
            self.rim:SetVertexColor(1, 1, 1, 1)
        else
            self.rim:SetColorTexture(edge[1] * 0.35, edge[2] * 0.35, edge[3] * 0.35, 1)
        end
        for _, sq in ipairs(self.squares) do
            local light = (sq.file + sq.rank) % 2 == 1
            if board.squares then
                parts.Art(sq, board.squares)
                local u = ((sq.file * 5 + sq.rank * 3) % 2) * 0.5
                local v = light and 0 or 0.5
                sq:SetTexCoord(u, u + 0.5, v, v + 0.5)
                sq:SetVertexColor(1, 1, 1, 1)
            else
                local color = light and board.light or board.dark
                sq:SetColorTexture(color[1], color[2], color[3], 1)
            end
        end
    end
    function mini:SeatAt(index)
        return SideSeat(index, BOARD / 2 + 20)
    end
    return mini
end

-- The dartboard on its own, and each player's spot on the floor below it:
-- their token, or footprints where a seat is free.
local function DartsMini(cell)
    local mini = CreateFrame("Frame", nil, cell)
    mini:SetSize(DARTBOARD, DARTBOARD)
    mini.stageY = 54
    mini.face = mini:CreateTexture(nil, "ARTWORK")
    mini.face:SetAllPoints()
    function mini:Paint()
        local _, face = ns.games.darts.ChosenBoard()
        parts.Art(self.face, face)
    end
    function mini:SeatAt(index, count)
        return (index - (count + 1) / 2) * SPOT, -(DARTBOARD / 2 + 22)
    end
    mini.spots = true
    return mini
end

-- The shuffleboard table's scoring end from above, far end up, with a few pucks in
-- the zones: what the game is about, big enough to read in a cell. The table fades
-- away toward the thrower.
local SHUFFLE_X0, SHUFFLE_LEN, SHUFFLE_ACROSS = 730, 386, 316
local SHUFFLE_PUCKS = { { 1034, -34, 1 }, { 1020, 38, 2 }, { 962, 4, 1 }, { 904, 56, 2 } }

local function ShuffleMini(cell)
    local mini = CreateFrame("Frame", nil, cell)
    mini:SetSize(SHUFFLE_W, SHUFFLE_H)
    mini.stageY = 74
    mini.art = mini:CreateTexture(nil, "ARTWORK")
    mini.art:SetAllPoints()
    local top = CreateFrame("Frame", nil, mini)
    top:SetAllPoints()
    top:SetFrameLevel(mini:GetFrameLevel() + 2)
    mini.pucks = {}
    for i, spot in ipairs(SHUFFLE_PUCKS) do
        local puck = top:CreateTexture(nil, "ARTWORK")
        puck:SetSize(12, 12)
        puck:SetPoint("CENTER", mini, "TOPLEFT", (spot[2] + SHUFFLE_ACROSS / 2) / SHUFFLE_ACROSS * SHUFFLE_W,
            -(1116 - spot[1]) / SHUFFLE_LEN * SHUFFLE_H)
        mini.pucks[i] = puck
    end
    function mini:Paint()
        local deck, _, set = ns.games.shuffleboard.Resolve()
        if self.deck ~= deck then
            self.deck = deck
            parts.Art(self.art, style.MEDIA .. "shuffle\\mini-" .. deck)
        end
        if self.set ~= set then
            self.set = set
            for i, puck in ipairs(self.pucks) do
                local side = SHUFFLE_PUCKS[i][3]
                ns.games.shuffleboard.Icon(puck, set, side)
            end
        end
    end
    function mini:SeatAt(index)
        return SideSeat(index, SHUFFLE_W / 2 + 20)
    end
    return mini
end

local function OtherMini(cell)
    local mini = CreateFrame("Frame", nil, cell)
    mini:SetSize(80, 80)
    mini.stageY = 74
    mini.icon = mini:CreateTexture(nil, "ARTWORK")
    mini.icon:SetSize(40, 40)
    mini.icon:SetPoint("CENTER")
    parts.Art(mini.icon, style.Icon("table"))
    function mini:Paint() end
    function mini:SeatAt(index, count)
        return RoundSeat(index, math.min(count, 4), 56, 52)
    end
    return mini
end

local BUILDERS = { cards = CardMini, billiards = PoolMini, chess = ChessMini, darts = DartsMini, shuffleboard = ShuffleMini,
    other = OtherMini }

-- The table window draws the same tables, larger.
room.Kind = Kind
function room.Build(kind, parent)
    return BUILDERS[kind](parent)
end

local function Hex(color)
    return string.format("|cff%02x%02x%02x", math.floor(color[1] * 255 + 0.5), math.floor(color[2] * 255 + 0.5),
        math.floor(color[3] * 255 + 0.5))
end

-- The caption's second line: the game, then how the table stands.
function room.Detail(t)
    if not T.Supported(t) then
        return "Needs a newer version", WARN
    end
    local game = ns.games[t.game]
    local words = { game.name }
    local _, mode = ns.GameMode(t.game, t.mode)
    if mode then words[#words + 1] = mode end
    local free = 0
    for _, seated in ipairs(t.seats) do
        if not seated then free = free + 1 end
    end
    local color = DIM
    if t.state == "playing" then
        words[#words + 1] = "playing"
    elseif free == 0 then
        words[#words + 1] = "full"
    elseif not t.open then
        words[#words + 1] = "invite only"
    else
        words[#words + 1] = free == 1 and "open" or (free .. " seats open")
        color = OPEN
    end
    if (t.watcherCount or 0) > 0 then words[#words + 1] = t.watcherCount .. " watching" end
    return table.concat(words, ", "), color
end

local function SeatTip(seat)
    local cell = seat.cell
    local name = seat.player
    if name then
        local lines = {}
        ns.ui.Tip(seat, ns.IsMe(name) and "You" or name, #lines > 0 and table.concat(lines, "\n") or nil)
    elseif seat.prints:IsShown() then
        ns.ui.Tip(seat, "Open spot", cell.canSit and "Click to step up to the board." or nil)
    else
        ns.ui.Tip(seat, "Open seat", cell.canSit and "Click to sit here." or nil)
    end
end

local function NewSeat(cell)
    local seat = CreateFrame("Button", nil, cell)
    seat:SetSize(TOKEN, TOKEN)
    seat.cell = cell
    seat.avatar = parts.Avatar(seat, TOKEN)
    seat.avatar:SetPoint("CENTER")
    seat.plus = seat.avatar.plus
    -- A free spot at a darts board: footprints in the open seats' mint. Click them to step up.
    seat.prints = seat:CreateTexture(nil, "ARTWORK")
    seat.prints:SetSize(24, 24)
    seat.prints:SetPoint("CENTER")
    parts.Art(seat.prints, style.MEDIA .. "lobby\\footprints")
    parts.Mint(seat.prints, 0.8)
    seat:SetScript("OnClick", function(self)
        local c = self.cell
        if not self.player and c.canSit and c.view.onSit then c.view.onSit(c.table, self.index) end
    end)
    seat:SetScript("OnEnter", function(self)
        parts.LightSeat(self, true)
        SeatTip(self)
    end)
    seat:SetScript("OnLeave", function(self)
        parts.LightSeat(self, false)
        GameTooltip:Hide()
    end)
    return seat
end

local function NewCell(view)
    local cell = CreateFrame("Frame", nil, view)
    cell:SetSize(CELL_W, CELL_H)
    cell.view, cell.minis, cell.seats = view, {}, {}
    local level = cell:GetFrameLevel()
    cell.glow = cell:CreateTexture(nil, "BACKGROUND")
    parts.Art(cell.glow, GLOW)
    cell.glow:SetBlendMode("ADD")
    cell.outline = cell:CreateTexture(nil, "BACKGROUND", nil, 1)

    cell.hit = CreateFrame("Button", nil, cell)
    cell.hit:SetFrameLevel(level + 5)
    cell.hit:SetScript("OnClick", function()
        if cell.table and view.onOpen then view.onOpen(cell.table) end
    end)
    cell.hit:SetScript("OnEnter", function(self) parts.TableTip(self, cell.table, cell.canSit, cell.hint) end)
    cell.hit:SetScript("OnLeave", function() GameTooltip:Hide() end)

    local caption = CreateFrame("Frame", nil, cell)
    caption:SetFrameLevel(level + 6)
    caption:SetPoint("TOP", cell, "TOP", 0, -CAPTION_Y)
    caption:SetHeight(CAPTION_H)
    caption.fill = cards.Rounded(caption, "round", 10, "BACKGROUND", 0)
    caption.fill:SetColor(0, 0, 0, 0.55)
    caption.name = parts.Text(caption, "GameFontHighlight")
    caption.name:SetPoint("TOP", 0, -4)
    caption.name:SetJustifyH("CENTER")
    caption.detail = parts.Text(caption, "GameFontHighlightSmall")
    caption.detail:SetPoint("TOP", 0, -19)
    caption.detail:SetJustifyH("CENTER")
    caption.name:SetWordWrap(false)
    caption.detail:SetWordWrap(false)
    cell.caption = caption

    return cell
end

-- The measured text, or a guess from its length if the font isn't ready to measure.
local function Width(text, perLetter)
    local ok, width = pcall(text.GetStringWidth, text)
    if ok and type(width) == "number" and width > 0 then
        return width
    end
    local plain = (text:GetText() or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    return #plain * perLetter
end

-- ctx: here (the table you're at), role, mine (your own table), CanSit(t), Hint(t).
local function FillCell(cell, t, ctx)
    cell.table = t
    local kind = T.Supported(t) and Kind(t.game) or "other"
    for key, mini in pairs(cell.minis) do mini:SetShown(key == kind) end
    local mini = cell.minis[kind]
    if not mini then
        mini = BUILDERS[kind](cell)
        mini:SetFrameLevel(cell:GetFrameLevel() + 1)
        cell.minis[kind] = mini
    end
    mini:ClearAllPoints()
    mini:SetPoint("CENTER", cell, "TOP", 0, -mini.stageY)
    mini:Show()
    mini:Paint(t)
    cell.mini = mini

    cell.hit:ClearAllPoints()
    cell.hit:SetAllPoints(mini)
    cell.canSit, cell.hint = ctx.CanSit(t), ctx.Hint(t)

    local yours = ctx.here == t
    local accent = parts.Legible(style.Color("accent"))
    cell.glow:SetShown(yours)
    cell.outline:SetShown(yours)
    if yours then
        local w, h = mini:GetWidth(), mini:GetHeight()
        cell.glow:ClearAllPoints()
        cell.glow:SetPoint("CENTER", mini, "CENTER")
        cell.glow:SetSize(w * 1.5 + 30, h * 1.5 + 30)
        cell.glow:SetVertexColor(accent[1], accent[2], accent[3], 0.7)
        -- A gold edge just outside the table: an oval for card tables, a frame for the rest.
        cell.outline:ClearAllPoints()
        cell.outline:SetPoint("CENTER", mini, "CENTER")
        if kind == "cards" then
            parts.Art(cell.outline, OVAL)
            cell.outline:SetVertexColor(accent[1], accent[2], accent[3], 0.95)
            cell.outline:SetSize(w + 10, h + 8)
        else
            cell.outline:SetColorTexture(accent[1], accent[2], accent[3], 0.95)
            cell.outline:SetSize(w + 6, h + 6)
        end
    end

    cell.free = nil
    local count = #t.seats
    for index = 1, math.max(count, #cell.seats) do
        local seat = cell.seats[index]
        if index <= count then
            seat = seat or NewSeat(cell)
            cell.seats[index] = seat
            seat:SetFrameLevel(cell:GetFrameLevel() + 6)
            local name = t.seats[index] or nil
            seat.index, seat.player = index, name
            local x, y = mini:SeatAt(index, count)
            seat:ClearAllPoints()
            seat:SetPoint("CENTER", mini, "CENTER", x, y)
            local prints = mini.spots and not name
            seat.avatar:SetShown(not prints)
            seat.avatar:SetPlayer(name)
            seat.prints:SetShown(prints and true or false)
            if not name and not cell.free then cell.free = index end
            seat:Show()
        elseif seat then
            seat:Hide()
        end
    end

    local caption = cell.caption
    local tag
    if ctx.mine == t then
        tag = "Your table"
    elseif yours then
        tag = ctx.role == "watch" and "Watching" or "You're here"
    end
    style.SetText(caption.name, T.Name(t) .. (tag and ("  " .. Hex(accent) .. tag .. "|r") or ""))
    local detail, color = room.Detail(t)
    caption.detail:SetText(detail)
    caption.detail:SetTextColor(color[1], color[2], color[3])
    local width = math.floor(math.min(CELL_W - 4, math.max(Width(caption.name, 7), Width(caption.detail, 6.2)) + 24) + 0.5)
    caption:SetWidth(width)
    caption.name:SetWidth(width - 14)
    caption.detail:SetWidth(width - 14)
    cell:Show()
end

function room.Create(parent)
    local view = CreateFrame("Frame", nil, parent)
    view.cells, view.offset, view.columns, view.rows = {}, 0, 1, 1

    -- As many whole cells as fit; the columns share out the spare width.
    function view:Layout(width, height)
        self:SetSize(width, height)
        self.columns = math.max(1, math.floor(width / CELL_W))
        self.rows = math.max(1, math.floor(height / CELL_H))
        local pitch, rise = width / self.columns, math.max(CELL_H, height / self.rows)
        for index = 1, self.columns * self.rows do
            local cell = self.cells[index] or NewCell(self)
            self.cells[index] = cell
            local column, row = (index - 1) % self.columns, math.floor((index - 1) / self.columns)
            cell:ClearAllPoints()
            cell:SetPoint("TOPLEFT", self, "TOPLEFT", column * pitch + (pitch - CELL_W) / 2,
                -row * rise - (rise - CELL_H) / 2)
        end
        for index = self.columns * self.rows + 1, #self.cells do self.cells[index]:Hide() end
    end

    function view:Fill(list, ctx)
        local total = math.ceil(#list / self.columns)
        self.offset = math.max(0, math.min(self.offset, total - self.rows))
        local first = self.offset * self.columns
        for index = 1, self.columns * self.rows do
            local cell = self.cells[index]
            local t = list[first + index]
            if t then
                FillCell(cell, t, ctx)
            else
                cell.table = nil
                cell:Hide()
            end
        end
    end

    function view:Scroll(delta)
        self.offset = math.max(0, self.offset - delta)
    end

    return view
end
