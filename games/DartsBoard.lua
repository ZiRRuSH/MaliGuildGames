local _, ns = ...
local style, parts, cards, kit = ns.style, ns.parts, ns.cards, ns.tablekit
local darts = ns.games.darts

-- Measured from the board's top left. The dartboard hangs in a pub cabinet on
-- the room's wall; its doors are chalkboards for the score.
local WIDTH, HEIGHT = 900, 584
local CX, CY = 450, 292
local CAB, DOOR, LIP = 560, 160, 16
local FACE = 498
local SCALE = FACE / 2 / 1300
local REACH = darts.REACH * SCALE
local TRACK_X, TRACK_Y = CY + CAB / 2 - LIP - 7, CX + CAB / 2 - LIP - 7
local LEFT_DOOR, RIGHT_DOOR = CX - CAB / 2 - DOOR / 2, CX + CAB / 2 + DOOR / 2
local SLATE_W, SLATE_TOP, SLATE_BOTTOM = DOOR - 2 * LIP, CY - CAB / 2 + LIP, CY + CAB / 2 - LIP
-- Real size: the board's double ring is 170 mm out, so a dart's 38 mm flights span about 35 px.
local DART = FACE * 64 / 404
local DOT = 14
local FLIGHT = 0.22
-- Your own throw: the ring shows where the dart can land, then the dart arrives.
local RING_LEAD, RING_FADE, RING_REACH = 0.25, 0.15, 85
local SWEEP = { x = 2.0, y = 1.8 }
-- Aim speed is a table rule, so every player's lines sweep alike.
local PACE = { easy = 1.6, normal = 1, hard = 0.77 }
local MARK = 28
local SEAT_COLORS = { { 0.92, 0.3, 0.26 }, { 0.3, 0.56, 0.95 }, { 0.95, 0.78, 0.28 }, { 0.46, 0.86, 0.4 } }
local BOARD_COLORS = {
    classic = { { 0.86, 0.2, 0.18 }, { 0.22, 0.4, 0.88 }, { 0.95, 0.76, 0.2 }, { 0.95, 0.95, 0.93 } },
    mali = { { 1, 0.36, 0.72 }, { 0.36, 0.82, 1 }, { 0.8, 0.82, 0.88 }, { 0.98, 0.78, 0.3 } },
    tavern = { { 0.86, 0.5, 0.26 }, { 0.26, 0.62, 0.32 }, { 0.86, 0.72, 0.36 }, { 0.93, 0.89, 0.78 } },
    fel = { { 0.5, 0.95, 0.25 }, { 0.68, 0.42, 0.96 }, { 0.93, 0.89, 0.78 }, { 1, 0.56, 0.2 } },
    frost = { { 0.86, 0.2, 0.26 }, { 0.98, 0.8, 0.3 }, { 0.26, 0.4, 0.78 }, { 0.96, 0.97, 1 } },
    arcane = { { 0.98, 0.78, 0.34 }, { 0.4, 0.84, 1 }, { 0.95, 0.42, 0.66 }, { 0.94, 0.94, 0.98 } },
}
local BOARD_GLOW = {
    classic = { 1, 0.78, 0.35 }, mali = { 1, 0.36, 0.78 }, tavern = { 1, 0.67, 0.31 },
    fel = { 0.47, 0.94, 0.27 }, frost = { 0.59, 0.78, 1 }, arcane = { 0.96, 0.76, 0.36 },
}
-- Each board's aim lines: a colour that suits the board but stands out on it.
darts.AIM = {
    classic = { 1, 0.84, 0.36 }, tavern = { 0.97, 0.95, 0.88 }, mali = { 1, 0.74, 0.22 },
    fel = { 1, 0.56, 0.2 }, arcane = { 0.42, 0.8, 1 }, frost = { 1, 0.8, 0.32 },
}
-- The dark boards light up: a glow behind them in the cabinet, and their own lights on
-- top. Lounge and Celestial breathe; Eldritch simmers, with lightning now and then.
darts.LIGHTS = {
    mali = { color = { 1, 0.3, 0.78 }, period = 4 },
    arcane = { color = { 0.6, 0.44, 1 }, period = 6.5 },
    fel = { color = { 0.42, 1, 0.26 }, storm = true },
}
local PAINT = { 0.91, 0.87, 0.75 }
local CHALK = { 0.95, 0.94, 0.9 }
local CHALK_DIM = { 0.7, 0.7, 0.66 }
local HANDS = 6
local HISTORY = 13
-- Down the left door: title, the arrow over the thrower, names, color dashes, then the rows.
local NAME_Y, ARROW_Y, DASH_Y, ROWS_Y = 62, 44, 76, 104
local ROW_GAP, TOTAL_GAP = 56, 32
local ROOM = "felden"
local ROOM_BOARDS = { cardroom = "classic", lounge = "mali", tavern = "tavern", felden = "fel", terrace = "arcane" }

local MODE_NAMES = { ["301"] = "301", ["501"] = "501", cricket = "CRICKET", cutthroat = "CUTTHROAT" }

darts.options = {
    { key = "room", label = "Room", default = ROOM, choices = cards.RoomList() },
    { key = "board", label = "Board", default = "room",
        choices = { { "room", "Match the room" }, { "classic", "Card Room" }, { "mali", "Lounge" }, { "tavern", "Tavern" },
            { "fel", "Eldritch" }, { "arcane", "Celestial" }, { "frost", "Ice blue" } } },
    { key = "dartStyle", label = "Show throws as", default = "darts",
        choices = { { "darts", "Darts" }, { "marks", "X marks" }, { "dots", "Dots" } } },
    { key = "dartColors", label = "Player colors", default = "board",
        choices = { { "board", "Match the board" }, { "basic", "Basic" } } },
    { key = "voices", label = "Character voices", default = true },
    { key = "chatter", label = "Jester chatter at practice", default = true },
}

local function Media(name)
    return style.MEDIA .. "darts\\" .. name
end

-- The cabinet and board you've chosen, for the lobby's little copy of them.
function darts.ChosenBoard()
    local roomKey = ns.GameOption("darts", "room")
    if not ROOM_BOARDS[roomKey] then roomKey = ROOM end
    local faceKey = ns.GameOption("darts", "board")
    if faceKey == "room" or not BOARD_COLORS[faceKey] then faceKey = ROOM_BOARDS[roomKey] end
    return Media("cabinet-" .. roomKey), Media("board-" .. faceKey)
end

-- Moving pictures may sit between pixels, so they slide instead of stepping.
local function Smooth(texture)
    if texture.SetSnapToPixelGrid then texture:SetSnapToPixelGrid(false) end
    if texture.SetTexelSnappingBias then texture:SetTexelSnappingBias(0) end
    return texture
end

-- The dark boards' lights, made once with the board.
function darts.Fit(board, cabinetLayer, At)
    board.backlight = cabinetLayer:CreateTexture(nil, "ARTWORK", nil, 1)
    board.backlight:SetSize(CAB - 2 * LIP, CAB - 2 * LIP)
    At(board.backlight, CX, CY)
    board.backlight:SetBlendMode("ADD")
    parts.Art(board.backlight, Media("backlight"))
    board.lights = cabinetLayer:CreateTexture(nil, "OVERLAY", nil, 1)
    board.lights:SetSize(FACE, FACE)
    At(board.lights, CX, CY)
    board.lights:SetBlendMode("ADD")
end

-- The chosen board's aim colour and lights. Setting a texture's colour or picture can
-- put it back on the pixel grid, so the moving lines are let go again after.
function darts.Light(board, faceKey)
    if board.lit == faceKey then return end
    board.lit = faceKey
    local aim = darts.AIM[faceKey] or darts.AIM.classic
    for _, bar in ipairs({ board.trackX, board.trackY, board.lineX, board.lineY }) do
        bar:SetColorTexture(aim[1], aim[2], aim[3], 0.9)
        Smooth(bar)
    end
    board.markerX:SetVertexColor(aim[1], aim[2], aim[3], 1)
    board.markerY:SetVertexColor(aim[1], aim[2], aim[3], 1)
    local spec = darts.LIGHTS[faceKey]
    board.glow = spec
    board.backlight:SetShown(spec ~= nil)
    board.lights:SetShown(spec ~= nil)
    if spec then parts.Art(board.lights, Media("lights-" .. faceKey)) end
end

function darts.Shine(board, now)
    local spec = board.glow
    if not spec then return end
    local level
    if spec.storm then
        level = 0.3 + 0.05 * math.sin(now * 1.7)
        board.strike = board.strike or now + 2 + math.random() * 3
        if now > board.strike + 0.8 then board.strike = now + 4 + math.random() * 7 end
        for _, flash in ipairs({ { 0, 0.9 }, { 0.11, 0.45 }, { 0.29, 0.75 } }) do
            local since = now - board.strike - flash[1]
            if since >= 0 then level = level + flash[2] * math.exp(-since / 0.07) end
        end
    else
        level = 0.3 + 0.6 * (0.5 - 0.5 * math.cos(now * 2 * math.pi / spec.period))
    end
    level = math.min(1, level)
    board.backlight:SetVertexColor(spec.color[1], spec.color[2], spec.color[3], level)
    board.lights:SetVertexColor(1, 1, 1, level)
end

local function ToPixels(x, y)
    return CX + x * SCALE, CY - y * SCALE
end

local function Name(seat, t)
    local name = t and t.seats[seat]
    if not name then return "Seat " .. seat end
    return ns.IsMe(name) and "You" or ns.FirstName(name)
end

local function ScoreName(seat, t)
    local name = t and t.seats[seat]
    if name and ns.tables.IsBot(name) then return ns.tables.BotName(t, seat) end
    return name and ns.FirstName(name) or ("Seat " .. seat)
end

-- Class colors in chalk: a little lighter, so they read on the slate.
local function NameColor(t, seat)
    local color = kit.SeatColor(t, seat)
    return { color[1] * 0.75 + 0.25, color[2] * 0.75 + 0.25, color[3] * 0.75 + 0.25 }
end

local function Prefix(name, count)
    local out = ""
    for char in name:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
        out = out .. char
        count = count - 1
        if count == 0 then break end
    end
    return out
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

-- How a call looks, by how good the hit was: its color, and big for the best.
local function Tier(code)
    local kind = code:sub(1, 1)
    if code == "M" then
        return { 0.62, 0.62, 0.62 }
    elseif code == "DB" then
        return { 1, 0.82, 0.2 }, true
    elseif code == "SB" then
        return { 1, 0.82, 0.2 }
    elseif kind == "T" then
        return parts.Legible(style.Color("accent")), code == "T20"
    elseif kind == "D" then
        return parts.Legible(style.Color("secondary"))
    end
    return { 0.95, 0.93, 0.9 }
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

local function Short(code)
    if code == "M" then return "Miss" end
    if code == "SB" then return "25" end
    if code == "DB" then return "Bull" end
    if code:sub(1, 1) == "S" then return code:sub(2) end
    return code
end

function darts.Board(parent)
    local board = CreateFrame("Frame", nil, parent)
    board:SetSize(WIDTH, HEIGHT)
    board.width, board.height = WIDTH, HEIGHT
    style.Panel(board, 0.7)

    local At, Layer = kit.Placing(board)

    board.room = cards.Room(board, WIDTH - 2, HEIGHT - 2)
    board.room:SetPoint("CENTER")
    board.room:SetFrameLevel(board:GetFrameLevel())
    local cabinetLayer, chalkLayer, dartLayer, clickLayer, flyLayer = Layer(2), Layer(4), Layer(6), Layer(8), Layer(10)

    -- The cabinet: the middle around the board, and a door on each side.
    board.cabinet = cabinetLayer:CreateTexture(nil, "ARTWORK")
    board.cabinet:SetSize(CAB, CAB)
    At(board.cabinet, CX, CY)
    board.doors = {}
    for i, x in ipairs({ LEFT_DOOR, RIGHT_DOOR }) do
        local door = cabinetLayer:CreateTexture(nil, "ARTWORK")
        door:SetSize(DOOR, CAB)
        At(door, x, CY)
        board.doors[i] = door
    end

    board.face = cabinetLayer:CreateTexture(nil, "OVERLAY")
    board.face:SetSize(FACE, FACE)
    At(board.face, CX, CY)

    -- Clicks anywhere on the picture throw.
    board.target = CreateFrame("Frame", nil, clickLayer)
    board.target:SetAllPoints(board)
    board.target:EnableMouse(true)
    board.target:SetScript("OnMouseDown", function() board:Click() end)

    local accent = style.Color("accent")
    local function Bar(w, h)
        local bar = dartLayer:CreateTexture(nil, "ARTWORK", nil, 1)
        bar:SetSize(w, h)
        bar:SetColorTexture(accent[1], accent[2], accent[3], 0.75)
        return Smooth(bar)
    end
    board.trackX = Bar(REACH * 2, 3)
    At(board.trackX, CX, TRACK_X)
    board.trackY = Bar(3, REACH * 2)
    At(board.trackY, TRACK_Y, CY)
    board.lineX = Bar(2, FACE)
    board.lineY = Bar(FACE, 2)
    board.markerX = dartLayer:CreateTexture(nil, "OVERLAY", nil, 2)
    board.markerX:SetSize(16, 16)
    parts.Art(board.markerX, Media("marker-up"))
    Smooth(board.markerX)
    board.markerY = dartLayer:CreateTexture(nil, "OVERLAY", nil, 2)
    board.markerY:SetSize(16, 16)
    parts.Art(board.markerY, Media("marker-left"))
    Smooth(board.markerY)

    darts.Fit(board, cabinetLayer, At)

    -- The ring's line sits at 0.64 of the picture's half width.
    board.halo = Smooth(dartLayer:CreateTexture(nil, "OVERLAY", nil, 3))
    board.halo:SetSize(2 * RING_REACH * SCALE / 0.64, 2 * RING_REACH * SCALE / 0.64)
    board.halo:SetBlendMode("ADD")
    parts.Art(board.halo, Media("aim-ring"))
    board.halo:Hide()

    board.darts = {}
    for i = 1, 3 do
        local dart = CreateFrame("Frame", nil, dartLayer)
        dart:SetSize(DART, DART)
        dart:SetFrameLevel(dartLayer:GetFrameLevel() + 1)
        dart.body = Smooth(dart:CreateTexture(nil, "ARTWORK"))
        dart.body:SetAllPoints()
        parts.Art(dart.body, Media("dart"))
        dart.flight = Smooth(dart:CreateTexture(nil, "ARTWORK", nil, 1))
        dart.flight:SetAllPoints()
        parts.Art(dart.flight, Media("dart-flight"))
        dart.mark = Smooth(dart:CreateTexture(nil, "ARTWORK", nil, 2))
        dart.mark:SetSize(20, 20)
        dart.mark:SetPoint("CENTER")
        parts.Art(dart.mark, Media("hit-x"))
        dart.dot = {}
        for layer, name in ipairs({ "dot", "dot-fill", "dot-shine" }) do
            local part = Smooth(dart:CreateTexture(nil, "ARTWORK", nil, 2 + layer))
            part:SetSize(DOT, DOT)
            part:SetPoint("CENTER")
            parts.Art(part, Media(name))
            dart.dot[layer] = part
        end
        dart:Hide()
        board.darts[i] = dart
    end

    -- Chalkboards ---------------------------------------------------------------

    -- Printed on the board in paint: ordinary letters.
    local function Paint(size)
        local text = kit.Text(chalkLayer, size, false, PAINT)
        text:SetJustifyH("CENTER")
        return text
    end

    local function Rule(x, y, w, h)
        local rule = chalkLayer:CreateTexture(nil, "ARTWORK")
        rule:SetColorTexture(PAINT[1], PAINT[2], PAINT[3], 0.55)
        rule:SetSize(w, h)
        At(rule, x, y)
        return rule
    end

    -- Written in chalk: letter pictures, or plain text for a letter the sheets lack.
    local function Chalk()
        local chalk = { glide = cards.Glide(chalkLayer, ns.chalkGlyphs), plain = kit.Text(chalkLayer, 14, false) }
        chalk.plain:SetJustifyH("CENTER")
        chalk.glide:Hide()
        chalk.plain:Hide()

        function chalk:Set(text, size, x, y, color, fit)
            color = color or CHALK
            if not text or text == "" then
                self.glide:Hide()
                self.plain:Hide()
                self.text = nil
                return
            end
            if fit then
                while #text > 1 and self.glide:SetText(text, size) and self.glide:GetWidth() > fit do
                    text = text:sub(1, -2):gsub("[\192-\255][\128-\191]*$", "")
                end
            end
            self.text = text
            if self.glide:SetText(text, size) then
                self.shown = self.glide
                self.plain:Hide()
            else
                self.shown = self.plain
                self.glide:Hide()
                cards.Letter(self.plain, size, false)
                self.plain:SetText(text)
            end
            self.shown:SetTextColor(color[1], color[2], color[3])
            self.shown:SetAlpha(1)
            At(self.shown, x, y)
            self.shown:Show()
        end

        function chalk:Width()
            if not self.text then return 0 end
            return self.shown == self.glide and self.glide:GetWidth() or self.plain:GetStringWidth()
        end

        return chalk
    end

    local function Strike(seed)
        local strike = chalkLayer:CreateTexture(nil, "OVERLAY")
        parts.Art(strike, Media("chalk-marks"))
        local hand = seed % HANDS
        strike:SetTexCoord(hand * 64 / 512, (hand + 1) * 64 / 512, 192 / 256, 1)
        strike:SetVertexColor(CHALK[1], CHALK[2], CHALK[3], 0.85)
        strike:Hide()
        return strike
    end

    local left = { x0 = LEFT_DOOR - SLATE_W / 2, x1 = LEFT_DOOR + SLATE_W / 2 }
    board.left = left
    left.title = Paint(14)
    At(left.title, LEFT_DOOR, SLATE_TOP + 18)
    left.underline = Rule(LEFT_DOOR, SLATE_TOP + 31, SLATE_W - 16, 1)
    left.arrow = chalkLayer:CreateTexture(nil, "ARTWORK")
    left.arrow:SetSize(16, 16)
    parts.Art(left.arrow, Media("chalk-arrow"))
    left.arrow:SetVertexColor(CHALK[1], CHALK[2], CHALK[3], 1)
    left.arrow:Hide()
    left.labels, left.names, left.points, left.dividers, left.swatches = {}, {}, {}, {}, {}
    for index, target in ipairs(darts.TARGETS) do
        local label = Paint(target == 25 and 11 or 14)
        label:SetText(target == 25 and "BULL" or tostring(target))
        left.labels[index] = label
    end
    left.pointsRule = Rule(LEFT_DOOR, SLATE_BOTTOM - 52, SLATE_W - 16, 1)
    for i = 1, 4 do
        left.names[i] = Chalk()
        left.points[i] = Chalk()
        left.dividers[i] = Rule(0, 0, 1, 1)
        left.swatches[i] = chalkLayer:CreateTexture(nil, "ARTWORK")
        left.swatches[i]:SetSize(16, 3)
    end
    left.marks = {}
    for column = 1, 4 do
        left.marks[column] = {}
        for index = 1, #darts.TARGETS do
            local mark = chalkLayer:CreateTexture(nil, "ARTWORK", nil, 1)
            mark:SetSize(MARK, MARK)
            parts.Art(mark, Media("chalk-marks"))
            mark:SetVertexColor(CHALK[1], CHALK[2], CHALK[3], 1)
            mark:Hide()
            left.marks[column][index] = mark
        end
    end
    left.totals, left.strikes = {}, {}
    for column = 1, 4 do
        left.totals[column], left.strikes[column] = {}, {}
        for row = 1, HISTORY do
            left.totals[column][row] = Chalk()
            left.strikes[column][row] = Strike(column * 7 + row)
        end
    end

    local right = {}
    board.right = right
    local function Field(label, y)
        local text = Paint(10)
        text:SetText(label)
        text:SetJustifyH("LEFT")
        At(text, RIGHT_DOOR - SLATE_W / 2 + 10, y, "LEFT")
        return { label = text, value = Chalk(), more = Chalk(), y = y }
    end
    right.round = Field("ROUND", SLATE_TOP + 20)
    right.dart = Field("DART", SLATE_TOP + 104)
    right.aim = Field("AIM", SLATE_TOP + 188)
    right.turn = Field("THIS TURN", SLATE_TOP + 272)
    right.last = Field("LAST TURN", SLATE_TOP + 356)
    right.finish = Field("FINISH", SLATE_TOP + 440)

    -- The floating words.
    board.floatKit = kit.Floats(flyLayer, board)
    board.floats = board.floatKit.list
    board.history = {}
    local speaker = ns.voices.Speaker("darts")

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
            self.ring = { x = CX + (aim.x - 500) * REACH / 500, y = CY + (y - 500) * REACH / 500, start = GetTime() }
            if not ns.match.Play(aim.x .. "," .. y) then
                self.waiting, self.ring = nil, nil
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
            local px = CX + (x - 500) * REACH / 500
            At(self.markerX, px, TRACK_X)
            At(self.lineX, px, CY)
        end
        if y then
            local py = CY + (y - 500) * REACH / 500
            At(self.markerY, TRACK_Y, py)
            At(self.lineY, CX, py)
        end
    end

    function board:Colors()
        if ns.GameOption("darts", "dartColors") == "basic" then return SEAT_COLORS end
        return BOARD_COLORS[self.faceKey] or SEAT_COLORS
    end

    function board:PaintRing(now)
        local ring = self.ring
        local shown = ring ~= nil and (not ring.ends or now < ring.ends)
        self.halo:SetShown(shown)
        if not shown then
            return
        end
        local glow = BOARD_GLOW[self.faceKey] or BOARD_GLOW.classic
        local fade = ring.ends and math.min(1, (ring.ends - now) / RING_FADE) or 1
        local grow = math.min(1, (now - ring.start) / 0.08)
        self.halo:SetVertexColor(glow[1], glow[2], glow[3], math.max(0, fade * grow))
        At(self.halo, ring.x, ring.y)
    end

    function board:PaintDarts()
        local list, seat = self:Visible()
        local colors = self:Colors()
        local color = colors[seat or 1] or colors[1]
        local look = ns.GameOption("darts", "dartStyle")
        local now = GetTime()
        local flying = self.flying
        for i, dart in ipairs(self.darts) do
            local thrown = list[i]
            local coming = flying and flying.index == i and now < flying.starts
            dart:SetShown(thrown ~= nil and thrown.code ~= "M" and not coming or false)
            if thrown and thrown.code ~= "M" then
                local px, py = ToPixels(thrown.x, thrown.y)
                local size, ox, oy = DART, 0, 0
                dart.body:SetShown(look == "darts")
                dart.flight:SetShown(look == "darts")
                dart.mark:SetShown(look == "marks")
                for _, part in ipairs(dart.dot) do part:SetShown(look == "dots") end
                dart.mark:SetVertexColor(color[1], color[2], color[3], 1)
                dart.dot[2]:SetVertexColor(color[1], color[2], color[3], 1)
                if look == "darts" and flying and flying.index == i and now < flying.ends then
                    local t = math.max(0, 1 - (flying.ends - now) / FLIGHT)
                    local away = (1 - t) * (1 - t)
                    size, ox, oy = DART * (1 + away * 1.6), away * 60, away * 70
                    dart:SetAlpha(0.4 + 0.6 * t)
                else
                    dart:SetAlpha(1)
                end
                dart:SetSize(size, size)
                At(dart, px + ox, py + oy)
                dart.flight:SetVertexColor(color[1], color[2], color[3], 1)
            end
        end
    end

    -- The scores: Cricket's marks either side of the numbers, or a column of
    -- totals per player with the old ones crossed out.
    local function Columns(state)
        local list = {}
        for seat = 1, state.seats do
            if state.scores[seat] ~= nil then list[#list + 1] = seat end
        end
        return list
    end

    -- Over each column: the name in the player's class color, a letter or two
    -- when the column is too narrow (two when someone else shares the first),
    -- a dash in their dart color, and an arrow over whoever is throwing.
    function board:PaintNames(state, t, columns, spots)
        local names = {}
        for column, seat in ipairs(columns) do names[column] = ScoreName(seat, t) end
        local colors = self:Colors()
        local turn = not state.result and state.turn
        left.arrow:Hide()
        for column = 1, 4 do
            local seat, spot, chalk, dash = columns[column], spots[column], left.names[column], left.swatches[column]
            dash:SetShown(seat ~= nil)
            if seat then
                local name, tint = names[column], NameColor(t, seat)
                chalk:Set(name, 14, spot.x, SLATE_TOP + NAME_Y, tint)
                if chalk:Width() > spot.width - 4 then
                    local letters = 1
                    for other, rival in ipairs(names) do
                        if other ~= column and Prefix(rival, 1):lower() == Prefix(name, 1):lower() then letters = 2 end
                    end
                    chalk:Set(Prefix(name, letters), 14, spot.x, SLATE_TOP + NAME_Y, tint)
                end
                chalk.shown:SetAlpha((not turn or turn == seat) and 1 or 0.6)
                local color = colors[seat] or colors[1]
                dash:SetColorTexture(color[1], color[2], color[3], 0.9)
                At(dash, spot.x, SLATE_TOP + DASH_Y)
                if turn == seat then
                    left.arrow:Show()
                    At(left.arrow, spot.x, SLATE_TOP + ARROW_Y)
                end
            else
                chalk:Set(nil)
            end
        end
    end

    local function CricketSpots(count)
        local inner = 13
        local half = SLATE_W / 2 - inner
        local leftCount = math.ceil(count / 2)
        local spots = {}
        for i = 1, count do
            local onLeft = i <= leftCount
            local n = onLeft and leftCount or (count - leftCount)
            local k = onLeft and i or (i - leftCount)
            local width = half / n
            local start = onLeft and left.x0 or (LEFT_DOOR + inner)
            spots[i] = { x = start + (k - 0.5) * width, width = width, side = onLeft and 1 or 2 }
        end
        return spots
    end

    function board:PaintCricket(state, t)
        local columns = Columns(state)
        local spots = CricketSpots(#columns)
        left.title:SetText(MODE_NAMES[state.mode])
        for index, label in ipairs(left.labels) do
            label:Show()
            At(label, LEFT_DOOR, SLATE_TOP + ROWS_Y + (index - 1) * ROW_GAP)
        end
        for _, divider in ipairs(left.dividers) do divider:Hide() end
        left.pointsRule:Show()
        self:PaintNames(state, t, columns, spots)
        for column = 1, 4 do
            local seat, spot = columns[column], spots[column]
            local size = spot and math.min(MARK, math.floor(spot.width - 2)) or MARK
            for index, mark in ipairs(left.marks[column]) do
                local count = seat and math.min(3, state.marks[seat][darts.TARGETS[index]] or 0) or 0
                mark:SetShown(count > 0)
                if count > 0 then
                    local hand = (seat * 5 + index) % HANDS
                    mark:SetTexCoord(hand * 64 / 512, (hand + 1) * 64 / 512, (count - 1) * 64 / 256, count * 64 / 256)
                    mark:SetSize(size, size)
                    At(mark, spot.x, SLATE_TOP + ROWS_Y + (index - 1) * ROW_GAP)
                end
            end
            if seat then
                left.points[column]:Set(tostring(state.scores[seat]), spot.width >= 40 and 18 or 14, spot.x, SLATE_BOTTOM - 32)
            else
                left.points[column]:Set(nil)
            end
            for row = 1, HISTORY do
                left.totals[column][row]:Set(nil)
                left.strikes[column][row]:Hide()
            end
        end
        -- Side by side scores that would touch: the second drops half a line.
        for column = 2, #columns do
            local a, b = spots[column - 1], spots[column]
            if a.side == b.side then
                local pa, pb = left.points[column - 1], left.points[column]
                if (pa:Width() + pb:Width()) / 2 + 3 > b.x - a.x then
                    pb:Set(pb.text, 14, b.x, SLATE_BOTTOM - 14)
                end
            end
        end
    end

    -- Each player's totals so far this game, kept as they change.
    function board:History(state)
        local match = ns.match.Current()
        local key = match and (match.tableId .. ":" .. match.gameNumber) or ""
        if self.historyKey ~= key then
            self.historyKey, self.history = key, {}
        end
        local start = state.mode == "301" and 301 or 501
        for seat = 1, state.seats do
            local score = state.scores[seat]
            if score then
                local list = self.history[seat]
                if not list then
                    list = { start }
                    local last = tonumber(state.lastTurn[seat])
                    if last and last > 0 and score + last ~= start and score ~= start then list[#list + 1] = score + last end
                    self.history[seat] = list
                end
                if list[#list] ~= score then list[#list + 1] = score end
            end
        end
        return self.history
    end

    function board:PaintX01(state, t)
        local columns = Columns(state)
        local history = self:History(state)
        left.title:SetText(MODE_NAMES[state.mode])
        for _, label in ipairs(left.labels) do label:Hide() end
        left.pointsRule:Hide()
        local width = SLATE_W / math.max(1, #columns)
        local spots = {}
        for column = 1, #columns do spots[column] = { x = left.x0 + (column - 0.5) * width, width = width } end
        for i = 1, 4 do
            local divider = left.dividers[i]
            divider:SetShown(i < #columns)
            if i < #columns then
                divider:SetSize(1, SLATE_BOTTOM - SLATE_TOP - 50)
                At(divider, left.x0 + i * width, (SLATE_TOP + 36 + SLATE_BOTTOM - 14) / 2)
            end
        end
        self:PaintNames(state, t, columns, spots)
        for column = 1, 4 do
            local seat = columns[column]
            for _, mark in ipairs(left.marks[column]) do mark:Hide() end
            left.points[column]:Set(nil)
            local x = left.x0 + (column - 0.5) * width
            local list = seat and history[seat] or {}
            local shown = math.min(HISTORY, #list)
            for row = 1, HISTORY do
                local chalk, strike = left.totals[column][row], left.strikes[column][row]
                local value = list[#list - shown + row]
                if row <= shown and value then
                    local current = row == shown
                    local y = SLATE_TOP + ROWS_Y + (row - 1) * TOTAL_GAP
                    chalk:Set(tostring(value), current and width >= 45 and 18 or 14, x, y, current and CHALK or CHALK_DIM)
                    strike:SetShown(not current)
                    if not current then
                        strike:SetSize(math.min(width - 6, 44), 16)
                        At(strike, x, y)
                    end
                else
                    chalk:Set(nil)
                    strike:Hide()
                end
            end
        end
    end

    function board:PaintTurn(state, t)
        local cricket = darts.IsCricket(state)
        local round = 1
        if state.turn and state.thrown[state.turn] then round = state.thrown[state.turn] + 1 end
        local roundText = state.result and "Done" or (state.limit and (math.min(darts.ROUNDS, round) .. " of " .. darts.ROUNDS)
            or tostring(round))
        local x = RIGHT_DOOR - SLATE_W / 2 + 10
        -- A value too wide for the board carries on underneath.
        local function Line(chalk, text, y, fit)
            chalk:Set(text, 14, x, y, nil, fit)
            if chalk.shown and text then
                chalk.shown:ClearAllPoints()
                chalk.shown:SetPoint("LEFT", board, "TOPLEFT", x, -y)
            end
        end
        local function Value(field, text, fit)
            field.text = text
            local first, rest = text, nil
            if text and not fit then
                field.value:Set(text, 14, x, field.y + 20)
                if field.value.shown and field.value.shown:GetWidth() > SLATE_W - 20 and text:find(" ") then
                    local words = {}
                    for word in text:gmatch("%S+") do words[#words + 1] = word end
                    local half = math.ceil(#words / 2)
                    first, rest = table.concat(words, " ", 1, half), table.concat(words, " ", half + 1)
                end
            end
            Line(field.value, first, field.y + 20, fit)
            Line(field.more, rest, field.y + 38)
        end
        Value(right.round, roundText)
        if state.result then
            local winner = state.result.winner
            right.dart.label:SetText(winner and "WINNER" or "GAME OVER")
            Value(right.dart, winner and ScoreName(winner, t) or nil, winner and SLATE_W - 16)
        else
            right.dart.label:SetText("DART")
            Value(right.dart, math.min(3, #state.darts + 1) .. " of 3")
        end
        local aimName = state.aim == "easy" and "Easy" or state.aim == "hard" and "Hard" or "Normal"
        Value(right.aim, aimName .. (state.limit and "" or ", no limit"))
        local turnDarts = {}
        for i = 1, 3 do
            turnDarts[i] = state.darts[i] and Short(state.darts[i].code) or "-"
        end
        Value(right.turn, not state.result and table.concat(turnDarts, "  ") or nil)
        local last = state.last
        local lastText
        if last then
            local total = state.lastTurn[last.seat]
            if total == "x" then
                total = "Bust"
            elseif cricket then
                total = total == 1 and "1 mark" or (tostring(total) .. " marks")
            end
            lastText = ScoreName(last.seat, t) .. ": " .. tostring(total)
        end
        Value(right.last, lastText, SLATE_W - 16)
        local finish
        if cricket then
            right.finish.label:SetText("STILL OPEN")
            local seat = state.turn or self.mine
            if seat and state.marks[seat] and not state.result then
                local open = {}
                for _, target in ipairs(darts.TARGETS) do
                    if (state.marks[seat][target] or 0) < 3 then open[#open + 1] = target == 25 and "B" or tostring(target) end
                end
                finish = #open > 0 and table.concat(open, " ") or "All closed"
            end
        else
            right.finish.label:SetText("FINISH")
            if not state.result and state.turn and (state.mode ~= "301" or state.opened[state.turn]) then
                local route = darts.Checkout(state.scores[state.turn], 3 - #state.darts)
                if route then
                    local list = {}
                    for i, code in ipairs(route) do list[i] = Short(code) end
                    finish = table.concat(list, "  ")
                end
            elseif state.mode == "301" and state.turn and not state.opened[state.turn] and not state.result then
                finish = "Needs a double"
            end
        end
        Value(right.finish, finish)
        self.finishText = finish or ""
    end

    function board:Paint()
        local state = self.state
        if not state then
            return
        end
        local t = self.table
        local roomKey = ns.GameOption("darts", "room")
        if not ROOM_BOARDS[roomKey] then roomKey = ROOM end
        if self.roomKey ~= roomKey then
            self.roomKey = roomKey
            self.room:Apply(roomKey)
            parts.Art(self.cabinet, Media("cabinet-" .. roomKey))
            for i, door in ipairs(self.doors) do
                parts.Art(door, Media("door-" .. roomKey))
                if i == 2 then door:SetTexCoord(1, 0, 0, 1) else door:SetTexCoord(0, 1, 0, 1) end
            end
        end
        local faceKey = ns.GameOption("darts", "board")
        if faceKey == "room" or not BOARD_COLORS[faceKey] then faceKey = ROOM_BOARDS[roomKey] end
        self.faceKey = faceKey
        darts.Light(self, faceKey)
        local face = Media("board-" .. faceKey)
        if face ~= self.faceArt then
            self.faceArt = face
            parts.Art(self.face, face)
        end
        if darts.IsCricket(state) then
            self:PaintCricket(state, t)
        else
            self:PaintX01(state, t)
        end
        self:PaintTurn(state, t)
        self:PaintMotion()
    end

    -- The parts that move every frame: the sweeping lines and a dart in flight.
    function board:PaintMotion()
        self:PaintAim()
        self:PaintRing(GetTime())
        self:PaintDarts()
    end

    board:SetScript("OnUpdate", function(self, elapsed)
        if not self.state then
            return
        end
        local now = GetTime()
        if self.flying and now >= self.flying.ends then
            self.flying = nil
        end
        local ring = self.ring
        if ring and now >= (ring.ends or ring.start + 3) then
            self.ring = nil
            self.halo:Hide()
        end
        if not self.aim and self.canPlay and not self.waiting and not self.flying and not self.ring then
            self.aim = { phase = "x", start = now }
            self:Paint()
        elseif self.aim or self.flying or self.ring then
            self:PaintMotion()
        end
        self.floatKit:Step(now, elapsed)
        darts.Shine(self, now)
        if left.arrow:IsShown() then
            left.arrow:SetAlpha(0.6 + 0.4 * math.abs(math.sin(now * 2.5)))
        end
    end)

    local function Float(key, text, color, big, x, y, delay)
        x = math.max(70, math.min(WIDTH - 70, x))
        y = math.max(30, math.min(HEIGHT - 30, y))
        board.floatKit:Add(key, text, color, big, x, y, GetTime() + (delay or 0))
    end

    function board:Announce(state, dart, seat, lead)
        local t = self.table
        local color, big = Tier(dart.code)
        local x, y = ToPixels(dart.x, dart.y)
        Float("call", Call(dart.code), color, big, x, y - 34, lead)
        local worth = Worth(state, dart, t)
        if worth then Float("worth", worth, { 0.85, 0.83, 0.8 }, false, x, y - 8, lead) end
        if dart.code == "DB" then
            speaker:Say(t, seat, "cheer")
            ns.chatter.Moment(t, "bull", seat, 1)
        elseif dart.gave then
            speaker:Say(t, seat, "laugh")
        end
        local last = state.last
        if #state.darts == 0 and last and last.darts[#last.darts] == dart and not state.result then
            local total = state.lastTurn[last.seat]
            local summary, tint
            if total == "x" then
                summary, tint = "Bust!", { 1, 0.45, 0.38 }
                speaker:Say(t, last.seat, "sigh", true)
                ns.chatter.Moment(t, "bust", last.seat, 2)
            elseif darts.IsCricket(state) then
                summary = total == 1 and "1 mark" or (total .. " marks")
            else
                summary = "Turn: " .. total
                if total == 180 then
                    speaker:Say(t, last.seat, "cheer", true)
                    ns.chatter.Moment(t, "ton80", last.seat, 3)
                end
            end
            if last.seat ~= self.mine then
                summary = Name(last.seat, t) .. ": " .. summary
            end
            Float("summary", summary, tint or kit.GOLD, true, CX, CY - 40, 0.45 + lead)
        end
    end

    function board:Update(state, mine, canPlay, result)
        local list = (#state.darts > 0 and state.darts) or (state.last and state.last.darts) or {}
        local newest = self.seenRng and state.rng ~= self.seenRng and list[#list]
        local thrower = #state.darts > 0 and state.turn or (state.last and state.last.seat)
        self.seenRng = state.rng
        self.waiting = nil
        if not canPlay then
            self.aim = nil
        end
        self.state, self.mine, self.canPlay, self.result = state, mine, canPlay, result
        local match = ns.match.Current()
        self.table = match and ns.tables.Get(match.tableId)
        if newest then
            local now, lead = GetTime(), 0
            local ring = self.ring
            if ring and thrower == mine and not ring.ends then
                lead = math.max(0, ring.start + RING_LEAD - now)
                ring.ends = now + lead + FLIGHT + RING_FADE
            end
            self.flying = newest.code ~= "M" and { index = #list, starts = now + lead, ends = now + lead + FLIGHT } or nil
            self:Announce(state, newest, thrower, lead)
        end
        local ended = state.result and state.result.winner
        local gameKey = match and (match.tableId .. ":" .. match.gameNumber) or ""
        if ended and self.cheered ~= gameKey then
            self.cheered = gameKey
            if newest then speaker:Say(self.table, ended, "thank", true) end
        elseif not ended then
            self.cheered = nil
        end
        self:Paint()
    end

    parts.OnRepaint(function() board:Paint() end)
    return board
end
