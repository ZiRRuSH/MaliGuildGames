local _, ns = ...
local style, parts = ns.style, ns.parts
local darts = ns.games.darts

local WIDTH, HEIGHT = 560, 340
local WALL = 316
local FACE = 280
local CENTER_X, CENTER_Y = 150, -150
local SCALE = FACE / 2 / 1300
local REACH = darts.REACH * SCALE
local SCORE_WIDTH = WIDTH - 12 - WALL - 12 - 12
local DART = 56
local FLIGHT = 0.22
local SWEEP = { x = 2.0, y = 1.8 }
-- Aim speed is a table rule, so every player's lines sweep alike.
local PACE = { easy = 1.6, normal = 1, hard = 0.77 }
local MARK = 18
local CALL_SIZE = 13
local SEAT_COLORS = { { 0.92, 0.3, 0.26 }, { 0.3, 0.56, 0.95 }, { 0.95, 0.78, 0.28 }, { 0.46, 0.86, 0.4 } }

darts.options = {
    { key = "board", label = "Board", default = "classic",
        choices = { { "classic", "Classic pub" }, { "fel", "Fel" }, { "arcane", "Arcane" } } },
    { key = "wall", label = "Wall", default = "oak", choices = ns.SurfaceChoices() },
    { key = "dartStyle", label = "Show throws as", default = "darts",
        choices = { { "darts", "Darts" }, { "marks", "X marks" } } },
}

local function Media(name)
    return style.MEDIA .. "darts\\" .. name
end

local function ToPixels(x, y)
    return CENTER_X + x * SCALE, CENTER_Y + y * SCALE
end

local function Name(seat, t)
    local name = t and t.seats[seat]
    if not name then
        return "Seat " .. seat
    end
    return ns.IsMe(name) and "You" or ns.FirstName(name)
end

local function ScoreName(seat, t)
    local name = t and t.seats[seat]
    return name and ns.FirstName(name) or ("Seat " .. seat)
end

-- "Triple 20", "Double 16", "Bullseye" and so on, for the call after each dart.
local function Call(code)
    if code == "M" then
        return "Miss"
    elseif code == "DB" then
        return "Bullseye!"
    elseif code == "SB" then
        return "Bull, 25"
    end
    local kind, number = code:sub(1, 1), code:sub(2)
    if kind == "T" then
        return number == "20" and "Triple 20!" or ("Triple " .. number)
    elseif kind == "D" then
        return "Double " .. number
    end
    return number
end

-- How big and what color a call is, by how good the hit was.
local function Tier(code)
    local kind = code:sub(1, 1)
    if code == "M" then
        return 0, { 0.62, 0.62, 0.62 }
    elseif code == "DB" then
        return 7, { 1, 0.82, 0.2 }, true
    elseif code == "SB" then
        return 3, { 1, 0.82, 0.2 }
    elseif kind == "T" then
        return 5, parts.Legible(style.Color("accent")), code == "T20"
    elseif kind == "D" then
        return 3, parts.Legible(style.Color("secondary"))
    end
    return 0, { 0.95, 0.93, 0.9 }
end

-- What a dart did, after the call: points, a close, or points handed to others.
local function Worth(state, dart, t)
    if darts.IsCricket(state) then
        local list = {}
        if dart.closed then
            list[#list + 1] = "Closed " .. (dart.closed == 25 and "Bull" or dart.closed)
        end
        if dart.points then
            list[#list + 1] = "+" .. dart.points
        end
        if dart.gave then
            list[#list + 1] = "+" .. dart.gave .. " to " .. (dart.to and dart.to > 0 and Name(dart.to, t) or "everyone open")
        end
        return #list > 0 and table.concat(list, "  ") or nil
    end
    if dart.shut then
        return "No double yet"
    end
    local kind = dart.code:sub(1, 1)
    if dart.points and (kind == "T" or kind == "D") then
        return tostring(dart.points)
    end
end

-- A call that pops up on the board, rises and fades.
local function Popup(parent)
    local popup = CreateFrame("Frame", nil, parent)
    popup:SetFrameLevel(parent:GetFrameLevel() + 6)
    popup.back = popup:CreateTexture(nil, "BACKGROUND")
    popup.back:SetAllPoints()
    popup.back:SetColorTexture(0.04, 0.03, 0.06, 0.72)
    popup.text = parts.Text(popup, "GameFontHighlight")
    popup.text:SetPoint("CENTER")
    popup.text:SetJustifyH("CENTER")
    popup:Hide()

    function popup:Play(text, color, bonus, x, y, life, pop, delay)
        style.Font(self.text, CALL_SIZE + bonus)
        self.text:SetText(text)
        self.text:SetTextColor(color[1], color[2], color[3])
        local width, height = self.text:GetStringWidth() + 18, self.text:GetStringHeight() + 8
        self:SetSize(width, height)
        self.x = math.max(width / 2 + 4, math.min(WALL - width / 2 - 4, x))
        self.y = math.min(-height / 2 - 4, math.max(-WALL + height / 2 + 24, y))
        self.start, self.life, self.pop = GetTime() + (delay or 0), life, pop
        self:Animate()
    end

    function popup:Animate()
        local now = GetTime()
        if not self.start or now >= self.start + self.life then
            self.start = nil
            self:Hide()
            return false
        end
        if now < self.start then
            self:Hide()
            return true
        end
        local age = now - self.start
        self:Show()
        self:SetAlpha(math.min(1, (self.start + self.life - now) / 0.4))
        self:SetScale(self.pop and age < 0.15 and (1.35 - age / 0.15 * 0.35) or 1)
        self:ClearAllPoints()
        self:SetPoint("CENTER", parent, "TOPLEFT", self.x, self.y + age * 16)
        return true
    end

    return popup
end

local function Short(code)
    if code == "M" then return "Miss" end
    if code == "SB" then return "25" end
    if code == "DB" then return "Bull" end
    if code:sub(1, 1) == "S" then return code:sub(2) end
    return code
end

local MODE_NAMES = { ["301"] = "301", ["501"] = "501", cricket = "Cricket", cutthroat = "Cutthroat" }
local TOP = -40

function darts.Board(parent)
    local board = CreateFrame("Frame", nil, parent)
    board:SetSize(WIDTH, HEIGHT)
    board.width, board.height = WIDTH, HEIGHT
    style.Panel(board, 0.7)

    local wall = ns.SurfaceTray(board, WALL, WALL)
    wall:SetPoint("TOPLEFT", 12, -12)
    wall:EnableMouse(true)
    board.wall = wall

    board.face = wall:CreateTexture(nil, "ARTWORK")
    board.face:SetSize(FACE, FACE)
    board.face:SetPoint("CENTER", wall, "TOPLEFT", CENTER_X, CENTER_Y)

    local line = style.Color("accent")
    board.trackX = wall:CreateTexture(nil, "ARTWORK", nil, 1)
    board.trackX:SetSize(REACH * 2, 4)
    board.trackX:SetPoint("CENTER", wall, "TOPLEFT", CENTER_X, CENTER_Y - FACE / 2 - 10)
    board.trackY = wall:CreateTexture(nil, "ARTWORK", nil, 1)
    board.trackY:SetSize(4, REACH * 2)
    board.trackY:SetPoint("CENTER", wall, "TOPLEFT", CENTER_X + FACE / 2 + 10, CENTER_Y)
    board.markerX = wall:CreateTexture(nil, "OVERLAY", nil, 2)
    board.markerX:SetSize(16, 16)
    parts.Art(board.markerX, Media("marker-up"))
    board.markerY = wall:CreateTexture(nil, "OVERLAY", nil, 2)
    board.markerY:SetSize(16, 16)
    parts.Art(board.markerY, Media("marker-left"))
    board.lineX = wall:CreateTexture(nil, "OVERLAY", nil, 1)
    board.lineX:SetSize(2, FACE)
    board.lineY = wall:CreateTexture(nil, "OVERLAY", nil, 1)
    board.lineY:SetSize(FACE, 2)
    for _, piece in ipairs({ board.trackX, board.trackY, board.lineX, board.lineY }) do
        piece:SetColorTexture(line[1], line[2], line[3], 0.7)
    end

    board.darts = {}
    for i = 1, 3 do
        local dart = CreateFrame("Frame", nil, wall)
        dart:SetSize(DART, DART)
        dart:SetFrameLevel(wall:GetFrameLevel() + 3)
        dart.body = dart:CreateTexture(nil, "ARTWORK")
        dart.body:SetAllPoints()
        parts.Art(dart.body, Media("dart"))
        dart.flight = dart:CreateTexture(nil, "ARTWORK", nil, 1)
        dart.flight:SetAllPoints()
        parts.Art(dart.flight, Media("dart-flight"))
        dart.mark = dart:CreateTexture(nil, "ARTWORK", nil, 2)
        dart.mark:SetSize(MARK, MARK)
        dart.mark:SetPoint("CENTER")
        parts.Art(dart.mark, Media("hit-x"))
        dart:Hide()
        board.darts[i] = dart
    end

    board.call = Popup(wall)
    board.summary = Popup(wall)

    wall:SetScript("OnMouseDown", function() board:Click() end)

    -- Scoreboard
    local left = 12 + WALL + 12
    local scores = CreateFrame("Frame", nil, board)
    scores:SetPoint("TOPLEFT", left, -12)
    scores:SetSize(SCORE_WIDTH, HEIGHT - 24)
    style.Panel(scores, 0.5)
    board.scores = scores
    board.modeLine = parts.Text(scores, "GameFontNormalSmall")
    board.modeLine:SetPoint("TOPLEFT", 10, -8)
    board.round = parts.Text(scores, "GameFontHighlightSmall")
    board.round:SetPoint("TOPRIGHT", -10, -8)
    board.round:SetJustifyH("RIGHT")
    board.rules = parts.Text(scores, "GameFontHighlightSmall")
    board.rules:SetPoint("TOPLEFT", 10, -22)
    board.rules:SetTextColor(0.62, 0.62, 0.62)

    -- 301 and 501: one row per player.
    board.rows = {}
    for seat = 1, 4 do
        local row = CreateFrame("Frame", nil, scores)
        row:SetSize(SCORE_WIDTH - 12, 46)
        row:SetPoint("TOPLEFT", 6, TOP - (seat - 1) * 48)
        row.mark = row:CreateTexture(nil, "BACKGROUND")
        row.mark:SetAllPoints()
        row.flight = row:CreateTexture(nil, "ARTWORK")
        row.flight:SetSize(4, 34)
        row.flight:SetPoint("LEFT", 2, 0)
        row.avatar = parts.Avatar(row, 22)
        row.avatar:SetPoint("TOPLEFT", 10, -4)
        row.name = parts.Text(row, "GameFontHighlightSmall")
        row.name:SetPoint("LEFT", row.avatar, "RIGHT", 6, 0)
        row.name:SetWidth(90)
        row.name:SetWordWrap(false)
        row.detail = parts.Text(row, "GameFontHighlightSmall")
        row.detail:SetPoint("BOTTOMLEFT", 10, 5)
        row.detail:SetTextColor(0.62, 0.62, 0.62)
        row.score = parts.Text(row, "GameFontHighlight")
        style.Text(row.score, "GameFontHighlight", 9)
        row.score:SetPoint("RIGHT", -8, 0)
        row.score:SetJustifyH("RIGHT")
        board.rows[seat] = row
    end

    -- Cricket: numbers down the side, a column of marks per player.
    local grid = CreateFrame("Frame", nil, scores)
    grid:SetPoint("TOPLEFT", 6, TOP)
    grid:SetSize(SCORE_WIDTH - 12, 220)
    board.grid = grid
    grid.heads, grid.labels, grid.cells, grid.points = {}, {}, {}, {}
    for column = 1, 4 do
        local head = parts.Text(grid, "GameFontHighlightSmall")
        head:SetJustifyH("CENTER")
        head:SetWordWrap(false)
        grid.heads[column] = head
        grid.cells[column] = {}
        for index = 1, #darts.TARGETS do
            local cell = grid:CreateTexture(nil, "ARTWORK")
            cell:SetSize(20, 20)
            grid.cells[column][index] = cell
        end
        local points = parts.Text(grid, "GameFontHighlight")
        points:SetJustifyH("CENTER")
        grid.points[column] = points
    end
    grid.stripes = {}
    for index, target in ipairs(darts.TARGETS) do
        local label = parts.Text(grid, "GameFontNormal")
        label:SetPoint("LEFT", grid, "TOPLEFT", 6, -30 - (index - 1) * 24)
        label:SetText(target == 25 and "Bull" or tostring(target))
        grid.labels[index] = label
        local stripe = grid:CreateTexture(nil, "BACKGROUND")
        stripe:SetPoint("TOPLEFT", 0, -19 - (index - 1) * 24)
        stripe:SetSize(SCORE_WIDTH - 12, 22)
        grid.stripes[index] = stripe
    end

    -- This turn's darts, a finish to aim for, and what to do now.
    board.thisTurn = parts.Text(scores, "GameFontHighlightSmall")
    board.thisTurn:SetPoint("BOTTOMLEFT", 10, 52)
    board.finish = parts.Text(scores, "GameFontHighlightSmall")
    board.finish:SetPoint("BOTTOMLEFT", 10, 34)
    board.status = parts.Text(scores, "GameFontHighlightSmall")
    board.status:SetPoint("BOTTOMLEFT", 10, 10)
    board.status:SetWidth(SCORE_WIDTH - 20)
    board.status:SetWordWrap(true)

    function board:Visible()
        local state = self.state
        if #state.darts > 0 then
            return state.darts, state.turn
        elseif state.last then
            return state.last.darts, state.last.seat
        end
        return {}, nil
    end

    -- Aiming: the first click stops the line sweeping across, the second the one sweeping down.
    function board:Sweep(axis)
        local period = SWEEP[axis] * (PACE[self.state.aim] or 1)
        return math.floor(500 - 500 * math.cos((GetTime() - self.aim.start) * 2 * math.pi / period) + 0.5)
    end

    function board:Click()
        local aim = self.aim
        if not aim or not self.canPlay then
            return
        end
        if aim.phase == "x" then
            aim.x = self:Sweep("x")
            aim.phase, aim.start = "y", GetTime()
            ns.GameSound("move")
        else
            local y = self:Sweep("y")
            self.aim = nil
            self.waiting = true
            if not ns.match.Play(aim.x .. "," .. y) then
                self.waiting = nil
            end
        end
        self:Paint()
    end

    function board:PaintAim()
        local aim = self.aim
        local x = aim and (aim.phase == "x" and self:Sweep("x") or aim.x)
        local y = aim and aim.phase == "y" and self:Sweep("y")
        self.markerX:SetShown(aim ~= nil)
        self.lineX:SetShown(aim ~= nil)
        self.markerY:SetShown(y and true or false)
        self.lineY:SetShown(y and true or false)
        if x then
            local px = CENTER_X + (x - 500) * REACH / 500
            self.markerX:ClearAllPoints()
            self.markerX:SetPoint("CENTER", self.wall, "TOPLEFT", px, CENTER_Y - FACE / 2 - 10)
            self.lineX:ClearAllPoints()
            self.lineX:SetPoint("CENTER", self.wall, "TOPLEFT", px, CENTER_Y)
        end
        if y then
            local py = CENTER_Y - (y - 500) * REACH / 500
            self.markerY:ClearAllPoints()
            self.markerY:SetPoint("CENTER", self.wall, "TOPLEFT", CENTER_X + FACE / 2 + 10, py)
            self.lineY:ClearAllPoints()
            self.lineY:SetPoint("CENTER", self.wall, "TOPLEFT", CENTER_X, py)
        end
    end

    function board:PaintDarts()
        local list, seat = self:Visible()
        local color = SEAT_COLORS[seat or 1] or SEAT_COLORS[1]
        local marks = ns.GameOption("darts", "dartStyle") == "marks"
        local now = GetTime()
        for i, dart in ipairs(self.darts) do
            local thrown = list[i]
            dart:SetShown(thrown ~= nil and thrown.code ~= "M" or false)
            if thrown and thrown.code ~= "M" then
                local px, py = ToPixels(thrown.x, thrown.y)
                local size, ox, oy = DART, 0, 0
                dart.body:SetShown(not marks)
                dart.flight:SetShown(not marks)
                dart.mark:SetShown(marks)
                dart.mark:SetVertexColor(color[1], color[2], color[3], 1)
                if not marks and self.flying and self.flying.index == i and now < self.flying.ends then
                    local t = 1 - (self.flying.ends - now) / FLIGHT
                    local away = (1 - t) * (1 - t)
                    size, ox, oy = DART * (1 + away * 1.4), away * 120, -away * 90
                    dart:SetAlpha(0.4 + 0.6 * t)
                else
                    dart:SetAlpha(1)
                end
                dart:SetSize(size, size)
                dart:ClearAllPoints()
                dart:SetPoint("CENTER", self.wall, "TOPLEFT", px + ox, py + oy)
                dart.flight:SetVertexColor(color[1], color[2], color[3], 1)
            end
        end
    end

    function board:PaintX01(state, t, accent)
        for seat, row in ipairs(self.rows) do
            local playing = state.scores[seat] ~= nil
            local seated = seat <= state.seats and t and t.seats[seat]
            row:SetShown(seat <= state.seats and (playing or seated) and true or false)
            row.avatar:SetPlayer(seated or nil)
            style.SetText(row.name, ScoreName(seat, t))
            row.name:SetAlpha(playing and 1 or 0.45)
            local color = SEAT_COLORS[seat]
            row.flight:SetColorTexture(color[1], color[2], color[3], playing and 0.9 or 0.3)
            row.score:SetText(playing and tostring(state.scores[seat]) or "left")
            local last = state.lastTurn[seat]
            local detail = ""
            if state.mode == "301" and playing and not state.opened[seat] then
                detail = "Needs a double to start"
            elseif last == "x" then
                detail = "Last turn: bust"
            elseif last then
                detail = "Last turn: " .. last
            end
            row.detail:SetText(detail)
            local current = state.turn == seat and not state.result
            local won = state.result and state.result.winner == seat
            row.mark:SetColorTexture(accent[1], accent[2], accent[3], (current or won) and 0.18 or 0)
        end
    end

    function board:PaintCricket(state, t, accent)
        local grid = self.grid
        local columns = {}
        for seat = 1, state.seats do
            if state.scores[seat] ~= nil then columns[#columns + 1] = seat end
        end
        local labelWidth = 40
        local width = (SCORE_WIDTH - 12 - labelWidth) / math.max(1, #columns)
        for column = 1, 4 do
            local seat = columns[column]
            local head, points = grid.heads[column], grid.points[column]
            head:SetShown(seat ~= nil)
            points:SetShown(seat ~= nil)
            local x = labelWidth + (column - 0.5) * width
            for index, cell in ipairs(grid.cells[column]) do
                local count = seat and math.min(3, state.marks[seat][darts.TARGETS[index]] or 0) or 0
                cell:SetShown(count > 0)
                if count > 0 then
                    parts.Art(cell, Media("mark-" .. count))
                    local color = count == 3 and accent or { 0.9, 0.88, 0.84 }
                    cell:SetVertexColor(color[1], color[2], color[3], 1)
                    cell:ClearAllPoints()
                    cell:SetPoint("CENTER", grid, "TOPLEFT", x, -30 - (index - 1) * 24)
                end
            end
            if seat then
                head:ClearAllPoints()
                head:SetPoint("CENTER", grid, "TOPLEFT", x, -8)
                head:SetWidth(width - 2)
                local current = state.turn == seat and not state.result
                local won = state.result and state.result.winner == seat
                local color = (current or won) and accent or SEAT_COLORS[seat]
                head:SetText(ScoreName(seat, t))
                head:SetTextColor(color[1], color[2], color[3])
                points:ClearAllPoints()
                points:SetPoint("CENTER", grid, "TOPLEFT", x, -30 - #darts.TARGETS * 24)
                points:SetText(tostring(state.scores[seat]))
            end
        end
        for index, stripe in ipairs(grid.stripes) do
            stripe:SetColorTexture(1, 1, 1, index % 2 == 1 and 0.04 or 0)
        end
    end

    function board:Paint()
        local state = self.state
        if not state then
            return
        end
        local t = self.table
        self.wall:Apply(ns.GameOption("darts", "wall"))
        local face = Media("board-" .. ns.GameOption("darts", "board"))
        if face ~= self.faceArt then
            self.faceArt = face
            parts.Art(self.face, face)
        end
        local accent = parts.Legible(style.Color("accent"))
        local cricket = darts.IsCricket(state)
        self.modeLine:SetText(MODE_NAMES[state.mode] or "")
        local round = 1
        if state.turn and state.thrown[state.turn] then round = state.thrown[state.turn] + 1 end
        if state.result then
            self.round:SetText("")
        elseif state.limit then
            self.round:SetText("Round " .. math.min(darts.ROUNDS, round) .. " of " .. darts.ROUNDS)
        else
            self.round:SetText("Round " .. round)
        end
        local aimName = state.aim == "easy" and "Easy" or state.aim == "hard" and "Hard" or "Normal"
        self.rules:SetText("Aim: " .. aimName .. (state.limit and "" or "  \194\183  No round limit"))
        for _, row in ipairs(self.rows) do
            row:SetShown(false)
        end
        self.grid:SetShown(cricket)
        if cricket then
            self:PaintCricket(state, t, accent)
        else
            self:PaintX01(state, t, accent)
        end

        local turnDarts = {}
        for i = 1, 3 do
            turnDarts[i] = state.darts[i] and Short(state.darts[i].code) or "-"
        end
        self.thisTurn:SetText(state.result and "" or ("This turn:  " .. table.concat(turnDarts, "   ")))
        local finish = ""
        if not cricket and not state.result and state.turn and (state.mode ~= "301" or state.opened[state.turn]) then
            local route = darts.Checkout(state.scores[state.turn], 3 - #state.darts)
            if route then
                local list = {}
                for i, code in ipairs(route) do list[i] = Short(code) end
                finish = "|cff" .. string.format("%02x%02x%02x", accent[1] * 255, accent[2] * 255, accent[3] * 255)
                    .. "Finish: " .. table.concat(list, "  ") .. "|r"
            end
        end
        self.finish:SetText(finish)

        if state.result then
            self.status:SetText("Game over")
        elseif self.canPlay then
            local aim = self.aim
            local dart = "Dart " .. (#state.darts + 1) .. " of 3: "
            if aim and aim.phase == "y" then
                self.status:SetText(dart .. "click to stop the up-and-down line")
            elseif aim then
                self.status:SetText(dart .. "click to stop the line")
            else
                self.status:SetText(dart .. "here it comes...")
            end
        else
            self.status:SetText(state.turn == self.mine and "Your turn" or (Name(state.turn, t) .. " is throwing"))
        end

        self:PaintMotion()
    end

    -- The parts that move every frame: the sweeping lines, a dart in flight, the call fading.
    function board:PaintMotion()
        local calling = self.call:Animate()
        self.calling = self.summary:Animate() or calling
        self:PaintAim()
        self:PaintDarts()
    end

    board:SetScript("OnUpdate", function(self)
        if not self.state then
            return
        end
        if self.flying and GetTime() >= self.flying.ends then
            self.flying = nil
        end
        if not self.aim and self.canPlay and not self.waiting and not self.flying then
            self.aim = { phase = "x", start = GetTime() }
            self:Paint()
        elseif self.aim or self.flying or self.calling then
            self:PaintMotion()
        end
    end)

    function board:Announce(state, dart)
        local t = self.table
        local bonus, color, pop = Tier(dart.code)
        local worth = Worth(state, dart, t)
        local text = Call(dart.code) .. (worth and ("  |cffd8d4cc" .. worth .. "|r") or "")
        local x, y = ToPixels(dart.x, dart.y)
        self.call:Play(text, color, bonus, x, y + 30, 1.3, pop)
        self.calling = true
        local last = state.last
        if #state.darts == 0 and last and last.darts[#last.darts] == dart and not state.result then
            local total = state.lastTurn[last.seat]
            local summary, tint
            if total == "x" then
                summary, tint = "Bust!", { 1, 0.45, 0.38 }
            elseif darts.IsCricket(state) then
                summary = total == 1 and "1 mark" or (total .. " marks")
            else
                summary = "Turn: " .. total
            end
            if last.seat ~= self.mine then
                summary = Name(last.seat, t) .. ": " .. summary
            end
            self.summary:Play(summary, tint or parts.Legible(style.Color("accent")), 4, CENTER_X, CENTER_Y - 70, 1.6,
                false, 0.45)
        end
    end

    function board:Update(state, mine, canPlay, result)
        local list = (#state.darts > 0 and state.darts) or (state.last and state.last.darts) or {}
        local newest = self.seenRng and state.rng ~= self.seenRng and list[#list]
        self.seenRng = state.rng
        self.waiting = nil
        if not canPlay then
            self.aim = nil
        end
        self.state, self.mine, self.canPlay, self.result = state, mine, canPlay, result
        local match = ns.match.Current()
        self.table = match and ns.tables.Get(match.tableId)
        if newest then
            self.flying = newest.code ~= "M" and { index = #list, ends = GetTime() + FLIGHT } or nil
            self:Announce(state, newest)
        end
        self:Paint()
    end

    parts.OnRepaint(function() board:Paint() end)
    return board
end
