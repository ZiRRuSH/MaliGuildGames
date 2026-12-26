local _, ns = ...
local style, parts, cards, kit, T = ns.style, ns.parts, ns.cards, ns.tablekit, ns.tables
local pool, physics = ns.games.billiards, ns.poolphysics

local WIDTH, HEIGHT = 900, 612
local W, H, R = physics.W, physics.H, physics.R
local RAIL, CUSH = 36, 9
local TX, TY = 64, 100
local FX, FY = TX + RAIL, TY + RAIL
local OUT_W, OUT_H = W + 2 * RAIL, H + 2 * RAIL
local PAD = 1.6
local CELL = 64 / 1024
local TILTS = 10
-- Turned layers sample a square just big enough for the ball, so its corners
-- never reach the next cell of the atlas at any angle.
local TIGHT = 0.7
local FRAME_STEPS = 4
local STEP = physics.STEP
local PULL_MAX = 110
local LOG_W = 290
local GOLD, DARK = kit.GOLD, kit.DARK
local RED = { 0.95, 0.42, 0.36 }
local MEDIA = style.MEDIA .. "pool\\"
local TABLE = MEDIA .. "table\\"
local PIECE_LEVEL = ns.pooltable.LEVEL
local LINE_ALPHA = 0.32
local SOUNDS = style.MEDIA .. "sounds\\pool\\"
local atan2 = math.atan2 or function(y, x) return math.atan(y, x) end
local unpack = unpack or table.unpack

local COLORS = ns.pooltable.BALLS

-- Each deck's table: its cloth, and the colours for its rails, cushions, pocket caps and diamonds.
local THEMES = ns.pooltable.THEMES


local function TableChoices()
    local list = cards.DeckChoices(true)
    for _, choice in ipairs(ns.pooltable.MORE) do list[#list + 1] = choice end
    return list
end

local function CueChoices()
    local list = { { "table", "Match the table" } }
    for _, choice in ipairs(cards.DeckChoices()) do list[#list + 1] = choice end
    list[#list + 1] = { "ice", "Ice blue" }
    return list
end

pool.options = {
    { key = "room", label = "Room", default = "cardroom", choices = cards.RoomList() },
    { key = "deck", label = "Table", default = "room", choices = TableChoices() },
    { key = "balls", label = "Balls", default = "table",
      choices = { { "table", "Match the table" }, { "standard", "Standard" }, { "glass", "Glass" }, { "pearl", "Pearl" },
          { "vintage", "Vintage" }, { "neon", "Neon" } } },
    { key = "cue", label = "Cue", default = "table", choices = CueChoices() },
    { key = "actions", label = "Show Floating Combat Text", default = true },
    { key = "voices", label = "Character voices", default = true },
    { key = "chatter", label = "Jester chatter at practice", default = true },
}

local function SeatLabel(t, seat, plain)
    local name = t and t.seats[seat]
    if not name then return "Seat " .. seat end
    if T.IsBot(name) then return T.BotName(t, seat) end
    if ns.IsMe(name) and not plain then return "You" end
    return ns.FirstName(name)
end

local function Hex(color)
    return string.format("|cff%02x%02x%02x", math.floor(color[1] * 255 + 0.5), math.floor(color[2] * 255 + 0.5),
        math.floor(color[3] * 255 + 0.5))
end

local GROUP_NAME = { solid = "Solids", stripe = "Stripes" }

-- Spin as players say it: tips of the cue from center, in quarters. The dial's
-- edge, as far as you can hit without a miscue, is two tips.
local FRACTION = { [1] = "¼", [2] = "½", [3] = "¾" }

local function Tips(amount)
    local quarters = math.floor(math.abs(amount) / 0.9 * 8 + 0.5)
    if quarters == 0 then return "" end
    local whole, part = math.floor(quarters / 4), quarters % 4
    return (whole > 0 and tostring(whole) or "") .. (FRACTION[part] or "") .. (quarters > 4 and " tips" or " tip")
end

function pool.Status(state, mine, t)
    if state.result then return nil end
    local turn = state.turn
    if turn ~= mine then
        local who = SeatLabel(t, turn)
        if state.phase == "choose" then return who .. " is choosing who shoots after the push-out." end
        return who .. (state.phase == "break" and " is breaking." or " is shooting.")
    end
    if state.phase == "choose" then return "Push-out: shoot from here, or hand the shot back." end
    if state.phase == "break" then return "Your break. Place the cue ball behind the line, aim, then pull back and let go." end
    local two = (state.spare or 0) > 0 and "Two shots. " or ""
    if state.inHand then
        return two .. "Ball in hand: click to place the cue ball" .. (state.inKitchen and " behind the line" or "") .. ", then aim."
    end
    local text = two .. "Your shot."
    if state.mode == "eight" then
        if pool.Cleared(state, mine) then
            text = text .. " Now the 8: click a pocket to call it, then shoot."
        else
            text = text .. (state.open and " The table is open." or (" You're " .. GROUP_NAME[state.groups[mine]]:lower() .. "."))
            if state.callAll then text = text .. " Click a pocket to call each shot." end
        end
    else
        text = text .. " Lowest ball: the " .. (pool.Lowest(state) or 9) .. "."
    end
    return text
end

-- A cell of the ball atlas, turned so its right-hand side faces angle (y down).
local function Cell(texture, col, row, angle, tight)
    local cu, cv, h = (col + 0.5) * CELL, (row + 0.5) * CELL, CELL / 2 * (tight or 1)
    if not angle or angle == 0 then
        texture:SetTexCoord(cu - h, cu + h, cv - h, cv + h)
        return
    end
    local c, s = math.cos(angle), math.sin(angle)
    local function Q(px, py)
        return cu + px * c + py * s, cv - px * s + py * c
    end
    local ulx, uly = Q(-h, -h)
    local llx, lly = Q(-h, h)
    local urx, ury = Q(h, -h)
    local lrx, lry = Q(h, h)
    texture:SetTexCoord(ulx, uly, llx, lly, urx, ury, lrx, lry)
end

local function Whole(texture, angle)
    local c, s = math.cos(angle), math.sin(angle)
    local function Q(px, py)
        return 0.5 + px * c + py * s, 0.5 - px * s + py * c
    end
    local ulx, uly = Q(-0.5, -0.5)
    local llx, lly = Q(-0.5, 0.5)
    local urx, ury = Q(0.5, -0.5)
    local lrx, lry = Q(0.5, 0.5)
    texture:SetTexCoord(ulx, uly, llx, lly, urx, ury, lrx, lry)
end

-- Rolling: a ball's turn, kept as a 3x3 matrix from its body to the table.
local function Spin(m, dx, dy)
    local d = math.sqrt(dx * dx + dy * dy)
    if d < 1e-6 then return end
    local kx, ky = -dy / d, dx / d
    local a = d / R
    local s, c = math.sin(a), 1 - math.cos(a)
    -- rotation about (kx, ky, 0): I + s K + c K^2
    local r11, r12, r13 = 1 - c * ky * ky, c * kx * ky, s * ky
    local r21, r22, r23 = c * kx * ky, 1 - c * kx * kx, -s * kx
    local r31, r32, r33 = -s * ky, s * kx, 1 - c * (kx * kx + ky * ky)
    local m1, m2, m3, m4, m5, m6, m7, m8, m9 = unpack(m)
    m[1], m[2], m[3] = r11 * m1 + r12 * m4 + r13 * m7, r11 * m2 + r12 * m5 + r13 * m8, r11 * m3 + r12 * m6 + r13 * m9
    m[4], m[5], m[6] = r21 * m1 + r22 * m4 + r23 * m7, r21 * m2 + r22 * m5 + r23 * m8, r21 * m3 + r22 * m6 + r23 * m9
    m[7], m[8], m[9] = r31 * m1 + r32 * m4 + r33 * m7, r31 * m2 + r32 * m5 + r33 * m8, r31 * m3 + r32 * m6 + r33 * m9
    local len = math.sqrt(m[3] * m[3] + m[6] * m[6] + m[9] * m[9])
    m[3], m[6], m[9] = m[3] / len, m[6] / len, m[9] / len
    local d = m[1] * m[3] + m[4] * m[6] + m[7] * m[9]
    m[1], m[4], m[7] = m[1] - d * m[3], m[4] - d * m[6], m[7] - d * m[9]
    len = math.sqrt(m[1] * m[1] + m[4] * m[4] + m[7] * m[7])
    m[1], m[4], m[7] = m[1] / len, m[4] / len, m[7] / len
end

local function StartTurn(n, key)
    local seed = (n * 7919 + #(key or "") * 104729) % 1000
    local m = { 1, 0, 0, 0, 1, 0, 0, 0, 1 }
    Spin(m, (seed % 13) - 6, (math.floor(seed / 13) % 11) - 5)
    return m
end

function pool.Board(parent)
    local board = CreateFrame("Frame", nil, parent)
    board:SetSize(WIDTH, HEIGHT)
    board.width, board.height = WIDTH, HEIGHT
    board.fieldX, board.fieldY = FX, FY
    style.Panel(board, 0.7)
    local At, Layer = kit.Placing(board)
    local Text, Panel = kit.Text, kit.Panel

    board.room = cards.Room(board, WIDTH - 2, HEIGHT - 2)
    board.room:SetPoint("CENTER")
    board.room:SetFrameLevel(board:GetFrameLevel())
    local tableLayer, shadowLayer, ballLayer, guideLayer, cueLayer, plateLayer, flyLayer, inputLayer =
        Layer(2), Layer(3), Layer(4), Layer(5), Layer(6), Layer(8), Layer(10), Layer(12)
    board.tableLayer, board.flyLayer = tableLayer, flyLayer

    -- The table itself is drawn by PoolTable, the same way the lobby draws it small.
    local felt = ns.pooltable.Build(tableLayer, function(texture, x, y) At(texture, FX + x, FY + y, "TOPLEFT") end, 1)
    board.feltTable, board.cloth, board.tinted, board.floor = felt, felt.cloth, felt.tinted, felt.floor
    -- A lamp over the table with three shades down the cloth, and light spreading
    -- from under the table. The room's own lamps and haze would only light the floor.
    -- The room is a pixel in from the board's edge.
    board.room:Focus({ x = FX + W / 2 - 1, y = FY + H / 2 - 1, w = OUT_W * 1.3, h = OUT_H * 1.7, lamps = false,
        haze = false, under = { TX + 3, TY + 15, TX + OUT_W - 7, TY + OUT_H + 11, { 100, 100, 100, 100 }, 0.45 } })
    board.shines = {}
    for i, along in ipairs({ 0.22, 0.5, 0.78 }) do
        local shine = shadowLayer:CreateTexture(nil, "BACKGROUND")
        shine:SetSize(H * 1.25, H * 1.25)
        At(shine, FX + W * along, FY + H / 2)
        board.room:Shine(shine, 0.15)
        board.shines[i] = shine
    end

    local function Piece(name, x, y, w, h, sub, layer)
        local texture = tableLayer:CreateTexture(nil, layer or "ARTWORK", nil, sub or 0)
        parts.Art(texture, TABLE .. name)
        texture:SetSize(w, h)
        At(texture, FX + x, FY + y, "TOPLEFT")
        return texture
    end

    -- The head string and the foot spot. The string sits over the lamp's light,
    -- which would wash it out, and lights up while you place behind it.
    local headString = shadowLayer:CreateTexture(nil, "BORDER")
    parts.Art(headString, TABLE .. "dash")
    headString:SetSize(1.5, H - 8)
    At(headString, FX + physics.HEAD[1], FY + 4, "TOP")
    if pcall(headString.SetTexture, headString, TABLE .. "dash", "REPEAT", "REPEAT") then
        headString:SetTexCoord(0, 1, 0, (H - 8) / 6)
    end
    headString:SetVertexColor(1, 1, 1, LINE_ALPHA)
    board.headString = headString
    local footSpot = tableLayer:CreateTexture(nil, "ARTWORK", nil, PIECE_LEVEL.marks)
    parts.Art(footSpot, MEDIA .. "balls")
    Cell(footSpot, 6, 0)
    footSpot:SetSize(10, 10)
    footSpot:SetVertexColor(1, 1, 1, 0.3)
    At(footSpot, FX + physics.FOOT[1], FY + physics.FOOT[2])
    board.pocketGlow = tableLayer:CreateTexture(nil, "OVERLAY")
    parts.Art(board.pocketGlow, MEDIA .. "balls")
    Cell(board.pocketGlow, 4, 0)
    board.pocketGlow:SetSize(64, 64)
    board.pocketGlow:SetVertexColor(GOLD[1], GOLD[2], GOLD[3], 0.9)
    board.pocketGlow:Hide()
    board.pocketMarks = {}
    for p, pocket in ipairs(physics.POCKETS) do
        local mark = tableLayer:CreateTexture(nil, "OVERLAY", nil, -1)
        parts.Art(mark, MEDIA .. "balls")
        Cell(mark, 4, 0)
        mark:SetSize(64, 64)
        mark:SetVertexColor(GOLD[1], GOLD[2], GOLD[3], 0.3)
        At(mark, FX + pocket[1], FY + pocket[2])
        mark:Hide()
        board.pocketMarks[p] = mark
    end

    -- Balls ---------------------------------------------------------------------------
    local BALL = 2 * R * PAD

    local function Atlas(layer, draw, sub)
        local texture = layer:CreateTexture(nil, draw or "ARTWORK", nil, sub or 0)
        parts.Art(texture, MEDIA .. "balls")
        texture:SetAllPoints()
        return texture
    end

    local function Turned(layer, sub)
        local texture = layer:CreateTexture(nil, "ARTWORK", nil, sub)
        parts.Art(texture, MEDIA .. "balls")
        texture:SetSize(BALL * TIGHT, BALL * TIGHT)
        texture:SetPoint("CENTER")
        return texture
    end

    board.balls = {}
    for n = 0, 15 do
        local ball = CreateFrame("Frame", nil, ballLayer)
        ball:SetSize(BALL, BALL)
        ball.shadow = CreateFrame("Frame", nil, shadowLayer)
        ball.shadow:SetSize(BALL, BALL)
        ball.shadowTex = Atlas(ball.shadow, "ARTWORK")
        ball.disc = Atlas(ball, "ARTWORK", 0)
        if n >= 9 then ball.band = Turned(ball, 1) end
        if n > 0 then
            ball.spot = Turned(ball, 2)
            ball.number = Turned(ball, 3)
        else
            ball.mark = Turned(ball, 2)
        end
        ball.shade = Atlas(ball, "OVERLAY", 0)
        ball.finish = Atlas(ball, "OVERLAY", 1)
        ball.shine = Atlas(ball, "OVERLAY", 2)
        ball.glow = Atlas(ball, "OVERLAY", 3)
        Cell(ball.glow, 4, 0)
        ball.glow:SetVertexColor(GOLD[1], GOLD[2], GOLD[3], 1)
        ball.glow:Hide()
        ball.n, ball.turn = n, StartTurn(n)
        board.balls[n] = ball
    end

    -- Ball sets change the material, never the colours a player reads the table by.
    -- The material (base, shading, shine, finish, shadow) comes from a small strip
    -- per set and is lit the same however the ball has rolled.
    local SETS = {
        standard = {},
        glass = { finish = "ADD", tintFinish = true, band = 0.8, shadowTint = true },
        pearl = { finish = "BLEND" },
        vintage = { finish = "BLEND", ivory = { 0.95, 0.9, 0.76 }, soften = 0.85 },
        neon = { finish = "ADD", tintFinish = true, halo = true, boost = 1.3, ivory = { 0.86, 0.94, 1 } },
    }

    local function Material(texture, set, i)
        parts.Art(texture, MEDIA .. "balls-" .. set)
        texture:SetTexCoord(i / 8, (i + 1) / 8, 0, 1)
    end

    -- Vintage softens a colour a little; neon pushes it, but keeps dark colours dark
    -- so maroon stays maroon beside red.
    local function SetColour(c, look)
        local grey = (c[1] + c[2] + c[3]) / 3
        if look.boost then
            local lift = grey < 0.3 and 0.92 or 1.08
            local function Push(x) return math.max(0, math.min(1, (grey + (x - grey) * look.boost) * lift)) end
            return { Push(c[1]), Push(c[2]), Push(c[3]) }
        end
        if look.soften then
            local k = look.soften
            return { (c[1] * k + grey * (1 - k)) * 1.02, (c[2] * k + grey * (1 - k)) * 0.98, (c[3] * k + grey * (1 - k)) * 0.9 }
        end
        return c
    end

    function board:ApplySet(set)
        if not SETS[set] then set = "standard" end
        local look = SETS[set]
        local white = look.ivory or COLORS[0]
        for n, ball in pairs(self.balls) do
            local color = SetColour(COLORS[n], look)
            Material(ball.disc, set, 0)
            Material(ball.shade, set, 1)
            Material(ball.shine, set, 2)
            Material(ball.finish, set, 3)
            Material(ball.shadowTex, set, 4)
            ball.finish:SetBlendMode(look.finish or "BLEND")
            ball.finish:SetShown(look.finish ~= nil)
            local body = (n >= 9 or n == 0) and white or color
            ball.disc:SetVertexColor(body[1], body[2], body[3])
            if ball.band then ball.band:SetVertexColor(color[1], color[2], color[3], look.band or 1) end
            if ball.spot then ball.spot:SetVertexColor(white[1], white[2], white[3]) end
            local tint = look.tintFinish and color or { 1, 1, 1 }
            if look.halo then
                local light = 0.2126 * color[1] + 0.7152 * color[2] + 0.0722 * color[3]
                local k = math.min(1, 0.25 + light * 1.6)
                tint = { color[1] * k, color[2] * k, color[3] * k }
            end
            ball.finish:SetVertexColor(tint[1], tint[2], tint[3])
            ball.shadowTex:SetBlendMode(look.halo and "ADD" or "BLEND")
            if look.halo then
                ball.shadowTex:SetVertexColor(tint[1], tint[2], tint[3])
            elseif look.shadowTint then
                ball.shadowTex:SetVertexColor(color[1] * 0.7, color[2] * 0.7, color[3] * 0.7)
            else
                ball.shadowTex:SetVertexColor(1, 1, 1)
            end
        end
        self.ballSetShown = set
    end
    board:ApplySet("standard")

    -- The number sits on one axis of the ball, printed on both sides; a stripe
    -- runs round the axis at right angles to it, so the number lands on the stripe.
    local function Tilt(ax, ay, az)
        if az < 0 then ax, ay, az = -ax, -ay, -az end
        local k = math.floor(math.acos(math.min(1, az)) / (math.pi / 2) * (TILTS - 1) + 0.5)
        return k, atan2(ay, ax)
    end

    local function Face(ball)
        local m = ball.turn
        local k, angle = Tilt(m[3], m[6], m[9])
        if ball.band then
            local bk, bangle = Tilt(m[1], m[4], m[7])
            Cell(ball.band, bk, 1, bangle, TIGHT)
        end
        if ball.spot then
            Cell(ball.spot, k, 2, angle, TIGHT)
            Cell(ball.number, ball.n - 1, 3 + k, angle, TIGHT)
        else
            Cell(ball.mark, k, 13, angle, TIGHT)
        end
    end
    board.Face = Face

    local function PlaceBall(ball, x, y)
        At(ball, FX + x, FY + y)
        At(ball.shadow, FX + x, FY + y)
        ball:Show()
        ball.shadow:Show()
        ball.x, ball.y = x, y
    end

    local function HideBall(ball)
        ball:Hide()
        ball.shadow:Hide()
        ball.x, ball.y = nil, nil
    end

    -- Guides: dots along the cue ball's line, a ghost ball where it meets the
    -- first ball, and where each goes after.
    board.dots = {}
    local function Dot(i)
        local dot = board.dots[i]
        if not dot then
            dot = guideLayer:CreateTexture(nil, "ARTWORK")
            parts.Art(dot, MEDIA .. "balls")
            Cell(dot, 6, 0)
            dot:SetSize(10, 10)
            board.dots[i] = dot
        end
        return dot
    end
    board.ghost = guideLayer:CreateTexture(nil, "OVERLAY")
    parts.Art(board.ghost, MEDIA .. "balls")
    Cell(board.ghost, 5, 0)
    board.ghost:SetSize(BALL, BALL)
    board.ghost:SetVertexColor(1, 1, 1, 0.75)

    local dotCount = 0
    local function Line(x0, y0, x1, y1, gap, color, alpha)
        local dx, dy = x1 - x0, y1 - y0
        local len = math.sqrt(dx * dx + dy * dy)
        local steps = math.floor(len / gap)
        for i = 1, steps do
            dotCount = dotCount + 1
            local dot = Dot(dotCount)
            At(dot, FX + x0 + dx * i / steps, FY + y0 + dy * i / steps)
            dot:SetVertexColor(color[1], color[2], color[3], alpha)
            dot:Show()
        end
    end

    -- The cue: two layers, the shaft and the butt in the table's wood, turned to the aim.
    local CUE_SIZE = 390
    board.cue = CreateFrame("Frame", nil, cueLayer)
    board.cue:SetSize(CUE_SIZE, CUE_SIZE)
    board.cueTex = board.cue:CreateTexture(nil, "ARTWORK")
    parts.Art(board.cueTex, MEDIA .. "cue-tavern")
    board.cueTex:SetAllPoints()
    board.cueShadow = CreateFrame("Frame", nil, shadowLayer)
    board.cueShadow:SetSize(CUE_SIZE, CUE_SIZE)
    board.cueShadow.tex = board.cueShadow:CreateTexture(nil, "ARTWORK")
    parts.Art(board.cueShadow.tex, MEDIA .. "cue-shadow")
    board.cueShadow.tex:SetAllPoints()
    board.cueShadow:Hide()
    board.cue:Hide()

    local function ShowCue(cx, cy, ux, uy, pull)
        local angle = atan2(uy, ux)
        local back = R + 3 + pull + 190 * CUE_SIZE / 390
        At(board.cue, FX + cx - ux * back, FY + cy - uy * back)
        Whole(board.cueTex, angle)
        Whole(board.cueShadow.tex, angle)
        -- the shadow falls down and to the right of the cue, away from the lamp
        At(board.cueShadow, FX + cx - ux * back + 8, FY + cy - uy * back + 11)
        board.cue:Show()
        board.cueShadow:Show()
    end

    -- Plates, the title and the balls still to play -----------------------------------
    board.plates = {}
    for seat = 1, 2 do
        local plate = kit.Plate(plateLayer, 230, 78)
        At(plate, seat == 1 and 142 or WIDTH - 142, 49)
        plate.ring:ClearAllPoints()
        plate.ring:SetPoint("TOPLEFT", 7, -8)
        plate.name:SetWidth(118)
        plate.detail:SetWidth(84)
        plate.tag:ClearAllPoints()
        plate.tag:SetPoint("TOPRIGHT", plate, "TOPRIGHT", -7, -7)
        plate.minis = {}
        board.plates[seat] = plate
    end
    board.minis = {}
    board.title = Text(plateLayer, 13, true, { 0.93, 0.9, 0.95 })
    At(board.title, WIDTH / 2, 20)
    board.row = {}

    -- A small ball for the plates and the 9-ball row. It can be any number,
    -- an empty ring once pocketed, flash gold as it drops, or wear a gold ring.
    local function Mini(layer, size)
        local mini = CreateFrame("Frame", nil, layer)
        mini:SetSize(size * PAD, size * PAD)
        mini.disc = Atlas(mini, "ARTWORK", 0)
        Cell(mini.disc, 0, 0)
        mini.band = Atlas(mini, "ARTWORK", 1)
        Cell(mini.band, TILTS - 1, 1, math.pi / 2)
        mini.spot = Atlas(mini, "ARTWORK", 2)
        Cell(mini.spot, 0, 2)
        mini.spot:SetVertexColor(COLORS[0][1], COLORS[0][2], COLORS[0][3])
        mini.number = Atlas(mini, "ARTWORK", 3)
        mini.shade = Atlas(mini, "OVERLAY", 0)
        Cell(mini.shade, 1, 0)
        mini.shine = Atlas(mini, "OVERLAY", 1)
        Cell(mini.shine, 2, 0)
        mini.empty = Atlas(mini, "ARTWORK", 4)
        Cell(mini.empty, 5, 0)
        mini.empty:SetVertexColor(0.8, 0.78, 0.86, 0.45)
        mini.ring = Atlas(mini, "OVERLAY", 2)
        Cell(mini.ring, 5, 0)
        mini.ring:SetVertexColor(GOLD[1], GOLD[2], GOLD[3], 1)
        mini.flash = Atlas(mini, "OVERLAY", 3)
        Cell(mini.flash, 4, 0)
        mini.flash:SetVertexColor(GOLD[1], GOLD[2], GOLD[3], 1)
        mini.flash:SetBlendMode("ADD")

        function mini:Set(n, gone, ringed)
            if self.n ~= n then
                self.n = n
                local color = COLORS[n]
                local white = COLORS[0]
                if n >= 9 then
                    self.disc:SetVertexColor(white[1], white[2], white[3])
                    self.band:SetVertexColor(color[1], color[2], color[3])
                else
                    self.disc:SetVertexColor(color[1], color[2], color[3])
                end
                Cell(self.number, n - 1, 3)
            end
            for _, part in ipairs({ self.disc, self.spot, self.number, self.shade, self.shine }) do part:SetShown(not gone) end
            self.band:SetShown(not gone and n >= 9)
            self.empty:SetShown(gone and true or false)
            self.ring:SetShown(ringed and not gone and true or false)
            self:Show()
        end

        function mini:Flash(alpha)
            self.flash:SetShown(alpha > 0)
            if alpha > 0 then
                self.flash:SetAlpha(alpha)
                local grow = 1 + 0.25 * alpha
                self.flash:ClearAllPoints()
                self.flash:SetPoint("CENTER")
                self.flash:SetSize(self:GetWidth() * grow, self:GetHeight() * grow)
            end
        end

        mini:Flash(0)
        board.minis[#board.minis + 1] = mini
        return mini
    end
    for n = 1, 9 do
        local mini = Mini(plateLayer, 20)
        At(mini, WIDTH / 2 + (n - 5) * 26, 54)
        board.row[n] = mini
    end
    for seat = 1, 2 do
        local plate = board.plates[seat]
        for k = 1, 8 do
            local mini = Mini(plate.top, 20)
            mini:SetPoint("CENTER", plate, "BOTTOMLEFT", 22 + (k - 1) * 27, 17)
            plate.minis[k] = mini
        end
    end

    -- Bottom: the log, power, the next-ball button and the spin dial --------------------
    local BOTTOM = TY + OUT_H + 10
    board.log = CreateFrame("Frame", nil, plateLayer)
    board.log:SetSize(LOG_W, 70)
    At(board.log, 20, BOTTOM, "TOPLEFT")
    board.log.lines, board.history = {}, {}
    for i = 1, 4 do
        local line = kit.LogLines(board.log, 11, { 0.9, 0.88, 0.92 })
        line:SetPoint("TOPLEFT", 0, -(i - 1) * 16)
        line:SetWidth(LOG_W)
        board.log.lines[i] = line
    end

    local power = CreateFrame("Frame", nil, plateLayer)
    power:SetSize(230, 54)
    At(power, WIDTH / 2, BOTTOM + 34)
    Panel(power, 10)
    power.label = Text(power, 11, false, { 0.82, 0.8, 0.88 })
    cards.CapTop(power.label, "TOPLEFT", 12, 9)
    power.label:SetText("Power")
    power.value = Text(power, 11, false, GOLD)
    cards.CapTop(power.value, "TOPRIGHT", -12, 9)
    power.track = power:CreateTexture(nil, "ARTWORK", nil, 0)
    power.track:SetColorTexture(0.16, 0.14, 0.2, 1)
    power.track:SetPoint("BOTTOMLEFT", 12, 11)
    power.track:SetSize(206, 12)
    power.fill = power:CreateTexture(nil, "ARTWORK", nil, 1)
    power.fill:SetPoint("BOTTOMLEFT", 12, 11)
    power.fill:SetSize(1, 12)
    board.power = power

    board.next = kit.Button(plateLayer, "Highlight targets", 132, 34, { 0.43, 0.31, 0.08 }, 12)
    At(board.next, WIDTH / 2 + 196, BOTTOM + 34)
    board.next:SetScript("OnClick", function() board:ShowNext() end)

    board.replay = kit.Button(plateLayer, "Replay", 92, 30, { 0.2, 0.17, 0.26 }, 12)
    At(board.replay, WIDTH / 2 - 176, BOTTOM + 34)
    board.replay:SetScript("OnClick", function() board:Replay() end)

    board.push = kit.Button(plateLayer, "Push out", 92, 30, { 0.2, 0.17, 0.26 }, 12)
    At(board.push, WIDTH / 2 - 176, BOTTOM + 34)
    board.push:SetScript("OnClick", function()
        board.pushing = not board.pushing
        board:Paint()
    end)
    board.take = kit.Button(plateLayer, "Shoot from here", 140, 34, { 0.16, 0.4, 0.23 }, 12)
    At(board.take, WIDTH / 2 - 74, BOTTOM + 34)
    board.take:SetScript("OnClick", function() ns.match.Play("a") end)
    board.back = kit.Button(plateLayer, "Hand it back", 120, 34, { 0.45, 0.15, 0.15 }, 12)
    At(board.back, WIDTH / 2 + 74, BOTTOM + 34)
    board.back:SetScript("OnClick", function() ns.match.Play("g") end)

    local dial = CreateFrame("Frame", nil, plateLayer)
    dial:SetSize(150, 64)
    At(dial, WIDTH - 99, BOTTOM + 34)
    Panel(dial, 10)
    dial.label = Text(dial, 11, false, { 0.82, 0.8, 0.88 })
    cards.CapTop(dial.label, "TOPLEFT", 10, 10)
    dial.label:SetText("Spin")
    dial.kind = Text(dial, 10, false, GOLD)
    cards.CapTop(dial.kind, "TOPLEFT", 10, 26)
    dial.across = Text(dial, 10, false, GOLD)
    cards.CapTop(dial.across, "TOPLEFT", 10, 40)
    dial.ball = CreateFrame("Frame", nil, dial)
    dial.ball:SetSize(56 * PAD, 56 * PAD)
    dial.ball:SetPoint("CENTER", dial, "RIGHT", -34, 0)
    for _, cell in ipairs({ { 0, 0 }, { 1, 0 }, { 2, 0 } }) do
        local texture = Atlas(dial.ball, "ARTWORK", cell[1])
        Cell(texture, cell[1], cell[2])
        if cell[1] == 0 then texture:SetVertexColor(COLORS[0][1], COLORS[0][2], COLORS[0][3]) end
    end
    dial.hair = {}
    for i = 1, 2 do
        local line = dial.ball:CreateTexture(nil, "OVERLAY", nil, 3)
        line:SetColorTexture(0, 0, 0, 0.25)
        line:SetPoint("CENTER")
        line:SetSize(i == 1 and 40 or 1, i == 1 and 1 or 40)
        dial.hair[i] = line
    end
    dial.point = dial.ball:CreateTexture(nil, "OVERLAY", nil, 4)
    parts.Art(dial.point, MEDIA .. "balls")
    Cell(dial.point, 6, 0)
    dial.point:SetSize(16, 16)
    dial.point:SetVertexColor(0.85, 0.15, 0.15, 1)
    dial:EnableMouse(true)
    dial:SetScript("OnMouseUp", function(self, button)
        if button == "RightButton" then
            board.spin = { 0, 0 }
        else
            local x, y = board:CursorIn(self.ball)
            if x then
                local half = self.ball:GetWidth() / 2
                local sx, sy = (x - half) / 28, (y - half) / 28
                local len = math.sqrt(sx * sx + sy * sy)
                if len > 0.9 then sx, sy = sx / len * 0.9, sy / len * 0.9 end
                board.spin = { sx, -sy }
            end
        end
        board:PaintSpin()
    end)
    board.dial = dial
    board.spin = { 0, 0 }

    function board:PaintSpin()
        local side, follow = self.spin[1], self.spin[2]
        self.dial.point:ClearAllPoints()
        self.dial.point:SetPoint("CENTER", self.dial.ball, "CENTER", side * 28, follow * 28)
        local up, across = Tips(follow), Tips(side)
        local lines = {}
        if up ~= "" then lines[#lines + 1] = (follow > 0 and "Top " or "Draw ") .. up end
        if across ~= "" then lines[#lines + 1] = (side < 0 and "Left " or "Right ") .. across end
        self.dial.kind:SetText(lines[1] or "Center")
        self.dial.across:SetText(lines[2] or "")
    end
    board:PaintSpin()

    board.floatKit = kit.Floats(flyLayer, board)
    board.speaker = ns.voices.Speaker("billiards")

    -- Input ----------------------------------------------------------------------------

    -- The cursor in a frame's own measurements, from its top left.
    function board:CursorIn(frame)
        if not GetCursorPosition or not frame:GetLeft() then return nil end
        local x, y = GetCursorPosition()
        local scale = frame:GetEffectiveScale()
        return x / scale - frame:GetLeft(), frame:GetTop() - y / scale
    end

    local function CursorTable()
        local x, y = board:CursorIn(board)
        if not x then return nil end
        return x - FX, y - FY
    end

    local input = CreateFrame("Frame", nil, inputLayer)
    input:SetSize(OUT_W, OUT_H)
    At(input, TX, TY, "TOPLEFT")
    input:EnableMouse(true)
    input:SetScript("OnMouseDown", function(_, button)
        if button == "LeftButton" then board:Press() end
    end)
    input:SetScript("OnMouseUp", function(_, button)
        if button == "RightButton" then
            board:Cancel()
        elseif button == "LeftButton" then
            board:Release()
        end
    end)
    input:SetScript("OnKeyDown", function(self, key)
        if self.SetPropagateKeyboardInput then self:SetPropagateKeyboardInput(key ~= "ESCAPE") end
        if key == "ESCAPE" then board:Cancel() end
    end)
    board.input = input

    -- Whose shot it is here, and what's being set up.
    function board:Mine()
        local state = self.state
        return state and self.canPlay and self.mine and state.turn == self.mine and not state.result
            and state.phase ~= "choose" and not self.play
    end

    -- Aiming at a point on the table (the mouse, or a test).
    function board:AimAt(x, y)
        local cue = self:CuePosition()
        if not cue then return end
        local dx, dy = x - cue[1], y - cue[2]
        local len = math.sqrt(dx * dx + dy * dy)
        if len < 1 then return end
        self.aim = { dx / len, dy / len }
    end

    -- The mouse aims by its direction from the cue ball, plus an offset. Holding
    -- Shift grows the offset against the mouse, so the cue turns a tenth as far;
    -- letting go keeps it, so the aim carries on from where it is.
    local FINE = 0.1

    function board:MouseAim(x, y)
        local cue = self:CuePosition()
        if not cue then return end
        local dx, dy = x - cue[1], y - cue[2]
        if dx * dx + dy * dy < 1 then return end
        local angle = atan2(dy, dx)
        local fine = IsShiftKeyDown and IsShiftKeyDown()
        if fine and self.aim and self.lastAngle then
            local turn = (angle - self.lastAngle + math.pi) % (2 * math.pi) - math.pi
            self.aimOffset = (self.aimOffset or 0) - turn * (1 - FINE)
        end
        self.lastAngle = angle
        local aim = angle + (self.aimOffset or 0)
        self.aim = { math.cos(aim), math.sin(aim) }
    end

    function board:CuePosition()
        local state = self.state
        if not state then return nil end
        if state.inHand then return self.placed end
        local cue = state.balls[0]
        return cue and not cue.down and { cue.x, cue.y } or nil
    end

    -- Calling: the 8 always, and every shot under "call every shot". The pockets
    -- sit on the rail, outside the cloth, so pointing at one never moves the aim.
    function board:NeedsCall()
        local state = self.state
        return state.mode == "eight" and state.phase == "play"
            and (state.callAll or pool.Cleared(state, self.mine)) and true or false
    end

    local function PocketAt(x, y, anywhere)
        if not x or (not anywhere and x >= 0 and x <= W and y >= 0 and y <= H) then return nil end
        for p, pocket in ipairs(physics.POCKETS) do
            local dx, dy = x - pocket[1], y - pocket[2]
            if dx * dx + dy * dy <= 30 * 30 then return p end
        end
    end

    -- A call can come first, or after letting go: then the shot waits, locked,
    -- and goes the moment a pocket is clicked.
    function board:CallPocket(p)
        if not self:Mine() or not self:NeedsCall() or not physics.POCKETS[p] then return false end
        self.callPocket = p
        local waiting = self.waiting
        if waiting then
            self.waiting = nil
            self:Fire(waiting.amount)
        else
            self:Paint()
        end
        return true
    end

    function board:Press()
        if not self:Mine() then return end
        local state = self.state
        if self:NeedsCall() and not (state.inHand and not self.placed) then
            local x, y = CursorTable()
            local p = PocketAt(x, y, self.waiting ~= nil)
            if p then
                self:CallPocket(p)
                return
            end
        end
        if self.waiting then return end
        if state.inHand and not self.placed then
            local x, y = CursorTable()
            if x then x, y = physics.Q(x), physics.Q(y) end
            if x and pool.Placeable(state, x, y) then
                self.placed = { x, y }
                self:Paint()
            end
            return
        end
        if not self.aim then return end
        local x, y = CursorTable()
        self.pressAt = x and { x, y } or { 0, 0 }
        self.pull = 0
    end

    function board:Place(x, y)
        local state = self.state
        if not state or not state.inHand then return false end
        x, y = physics.Q(x), physics.Q(y)
        if not pool.Placeable(state, x, y) then return false end
        self.placed = { x, y }
        self:Paint()
        return true
    end

    function board:Cancel()
        if self.waiting then
            self.waiting = nil
        elseif self.pressAt then
            self.pressAt, self.pull = nil, 0
        elseif self.callPocket then
            self.callPocket = nil
        elseif self.state and self.state.inHand and self.placed then
            self.placed = nil
        end
        self:Paint()
    end

    function board:Release(force)
        if not self:Mine() or not self.aim or self.waiting then
            self.pressAt = nil
            return
        end
        local pull = force and force * PULL_MAX or self.pull or 0
        local amount = pull / PULL_MAX
        self.pressAt, self.pull = nil, 0
        if amount < 0.02 then
            self:Paint()
            return
        end
        self:Fire(amount, pull)
    end

    function board:ShotFor(amount)
        local state = self.state
        local shot = {
            dx = math.floor(self.aim[1] * 10000 + 0.5), dy = math.floor(self.aim[2] * 10000 + 0.5),
            power = math.floor(math.max(0, math.min(1, amount)) * 1000 + 0.5),
            follow = math.floor(self.spin[2] * 100 + 0.5), side = math.floor(self.spin[1] * 100 + 0.5),
            push = self.pushing and state.pushAvailable or nil,
        }
        if self.callPocket and self:NeedsCall() then
            local cue = self:CuePosition()
            local n = cue and physics.FirstHit(state.balls, cue[1], cue[2], self.aim[1], self.aim[2], 0)
            if pool.Cleared(state, self.mine) then n = 8 end
            if n then shot.call = { n, self.callPocket } end
        end
        if state.inHand and self.placed then
            shot.cx = math.floor(self.placed[1] * physics.GRID + 0.5)
            shot.cy = math.floor(self.placed[2] * physics.GRID + 0.5)
        end
        return pool.ShotMove(shot)
    end

    function board:Fire(amount, pull)
        if self:NeedsCall() and not self.callPocket then
            self.waiting = { amount = amount, pull = pull or amount * PULL_MAX }
            self:Paint()
            return false
        end
        if ns.match.Play(self:ShotFor(amount)) then
            self.placed, self.pushing, self.callPocket, self.waiting = nil, false, nil, nil
            self.shotOnce = true
            self.spin = { 0, 0 }
            self:PaintSpin()
            return true
        end
        return false
    end

    -- Highlight targets: a short glow round the balls you may hit.
    function board:ShowNext()
        if not self.state or not self.mine then return end
        self.glowAt = GetTime()
        self.glowing = {}
        for _, n in ipairs(pool.Targets(self.state, self.mine)) do self.glowing[n] = true end
        self:PaintGlow()
    end

    function board:PaintGlow()
        local alpha = 0
        if self.glowAt then
            local t = GetTime() - self.glowAt
            if t < 0.25 then
                alpha = t / 0.25
            elseif t < 0.95 then
                alpha = 1
            elseif t < 1.6 then
                alpha = 1 - (t - 0.95) / 0.65
            else
                self.glowAt, self.glowing = nil, nil
            end
        end
        for n, ball in pairs(self.balls) do
            local on = alpha > 0 and self.glowing and self.glowing[n] and ball:IsShown()
            ball.glow:SetShown(on and true or false)
            if on then ball.glow:SetAlpha(alpha) end
        end
    end

    -- The log ------------------------------------------------------------------------

    function board:PaintLog()
        kit.PaintLog(self.log, self.history, LOG_W)
    end

    function board:Log(text)
        if self.play then
            self.play.log[#self.play.log + 1] = text
            return
        end
        self.history[#self.history + 1] = text
        while #self.history > 4 do table.remove(self.history, 1) end
        self:PaintLog()
    end

    local function Mine(t, seat)
        local name = t and t.seats[seat]
        return name and not T.IsBot(name) and ns.IsMe(name)
    end

    local function Named(t, seat)
        return Hex(kit.SeatColor(t, seat)) .. SeatLabel(t, seat) .. "|r"
    end

    function board:Float(seat, text, color, big)
        if not ns.GameOption("billiards", "actions") then return end
        local x = seat == 1 and 142 or WIDTH - 142
        self:Later(function() self.floatKit:Add(seat, text, color, big, x, 110, GetTime()) end)
    end

    -- The shot's main news, large over the middle of the table under the
    -- player's name. One a shot; anything else that shot said goes by the plate.
    function board:Headline(seat, text, color)
        if not ns.GameOption("billiards", "actions") then return end
        local t = self.table
        local name = t and SeatLabel(t, seat) or ""
        local seatColor = t and kit.SeatColor(t, seat) or GOLD
        self:Later(function()
            local now = GetTime()
            self.floatKit:Drop("headline")
            self.floatKit:Drop("headline-name")
            self.floatKit:Add("headline-name", name, seatColor, false, WIDTH / 2, TY + 122, now)
            self.floatKit:Add("headline", text, color, "huge", WIDTH / 2, TY + 162, now)
        end)
    end

    -- Fifteen seconds left on your shot.
    ns.Listen("TURNCLOCK", function(game)
        local seat = ns.match.MySeat()
        if game == pool and seat and board:IsVisible() then board:Headline(seat, "15 seconds!", { 1, 0.42, 0.36 }) end
    end)

    function board:Say(seat, voice, pause, step)
        self:Later(function()
            if self.table then self.speaker:Say(self.table, seat, voice, pause) end
        end, step)
    end

    -- What the players say after a shot: one moment, and a moment that comes
    -- round again takes turns between its lines. Counters pick the turns, so
    -- voices never use up the random numbers a game shares.
    function board:Turn(moment)
        self.turns = self.turns or {}
        self.turns[moment] = (self.turns[moment] or 0) + 1
        return self.turns[moment]
    end

    function board:Voice(action, state, shout, scratchAt, run)
        local seat, other = action.seat, pool.Other(action.seat)
        if action.breakShot and action.shot.power >= 800 then
            self:Say(seat, "charge", false)
            ns.chatter.Moment(self.table, "pool_break", seat, 1)
        end
        if action.verdict.foul == "scratch" then
            self:Say(seat, "sigh", true, scratchAt)
            ns.chatter.Moment(self.table, "scratch", seat, 2)
            local n = self:Turn("scratch")
            if n % 2 == 0 then self:Say(other, n % 6 == 0 and "rasp" or "laugh", true, scratchAt) end
        end
        local winner = action.rackWinner
        if not winner then
            if shout then
                ns.chatter.Moment(self.table, "pool_shot", seat, 1)
                if self:Turn("shout") % 2 == 0 then
                    self:Say(other, "congratulate", false)
                else
                    self:Say(seat, "cheer", false)
                end
            end
            return
        end
        if state.result then
            if winner ~= seat and state.mode == "eight" then self:Say(seat, "cry", true) end
            self:Say(winner, "thank", true)
        elseif run and run.clean and run.seat == winner and self:Turn("run") % 2 == 0 then
            self:Say(winner, "train", true)
        else
            self:Say(winner, "cheer", true)
        end
        if not state.result then ns.chatter.Moment(self.table, "rack", winner, 2) end
    end

    -- Sound: a handful of short samples, louder hits picking the harder ones.
    local function Sound(name)
        if not ns.SoundsOn() or not PlaySoundFile then return end
        pcall(PlaySoundFile, SOUNDS .. name .. ".ogg", "SFX")
    end
    board.Sound = Sound

    -- Playback -----------------------------------------------------------------------
    -- A shot plays from the positions it started from, the way it was simulated,
    -- with every hit, cushion and pocket heard at its moment.

    -- Something the shot causes, at its step of the roll (or when the balls stop),
    -- or now if nothing is rolling.
    function board:Later(fn, step)
        local play = self.play
        if not play then
            fn()
        elseif step then
            play.queued = (play.queued or 0) + 1
            play.timed[#play.timed + 1] = { step, fn, play.queued }
        else
            play.atEnd[#play.atEnd + 1] = fn
        end
    end

    function board:FlashBall(n)
        local now = GetTime()
        for _, mini in ipairs(self.minis) do
            if mini.n == n and mini:IsShown() then mini.flashAt = now end
        end
    end

    function board:Busy()
        return self.play ~= nil
    end

    -- While you place the cue ball behind the head string, it glows gold and breathes.
    function board:PaintLine(now)
        local state = self.state
        local behind = state and state.inHand and state.inKitchen and not self.placed and not self.play
            and not state.result and self:Mine()
        if behind then
            self.headString:SetVertexColor(GOLD[1], GOLD[2], GOLD[3], 0.7 + 0.2 * math.sin(now * 4))
            if not self.lineLit then self.headString:SetWidth(3) end
            self.lineLit = true
        elseif self.lineLit then
            self.headString:SetVertexColor(1, 1, 1, LINE_ALPHA)
            self.headString:SetWidth(1.5)
            self.lineLit = nil
        end
    end

    -- Jester lining up: his cue swings onto the line he chose, then draws back.
    function board:Preview(seat, move)
        local shot = pool.ParseShot(move)
        if not shot or move:sub(1, 1) ~= "s" or self.play then return end
        local target = atan2(shot.dy, shot.dx)
        self.preview = { seat = seat, shot = shot, start = GetTime(), target = target,
            from = target + (seat == 1 and 0.4 or -0.4) }
    end

    function board:PaintPreview(now)
        local preview, state = self.preview, self.state
        local shot = preview.shot
        local cue
        if shot.cx then
            cue = { shot.cx / physics.GRID, shot.cy / physics.GRID }
            PlaceBall(self.balls[0], cue[1], cue[2])
            Face(self.balls[0])
            self.balls[0]:SetAlpha(1)
        else
            local b = state.balls[0]
            if not b or b.down then return end
            cue = { b.x, b.y }
        end
        local t = now - preview.start
        local swing = math.min(1, t / 0.35)
        swing = swing * swing * (3 - 2 * swing)
        local angle = preview.from + (preview.target - preview.from) * swing
        local pull = t > 0.35 and math.min(1, (t - 0.35) / 0.2) * (0.25 + shot.power / 1000) * PULL_MAX * 0.7 or 0
        ShowCue(cue[1], cue[2], math.cos(angle), math.sin(angle), pull)
    end

    -- The last shot again, from where it started; the table comes back after.
    function board:Replay()
        if self.play or not self.lastShot then return false end
        self:StartPlay(self.lastShot, true)
        self:Paint()
        return true
    end

    function board:StartPlay(action, replay)
        local list = {}
        for _, h in ipairs(action.events.hits) do list[#list + 1] = { h[1], h[4] > 900 and "click-hard" or (h[4] > 300 and "click" or "click-soft") } end
        for _, c in ipairs(action.events.cushions) do
            if c[3] > 60 then list[#list + 1] = { c[1], c[3] > 300 and "cushion" or "cushion-soft" } end
        end
        for _, p in ipairs(action.events.pockets) do list[#list + 1] = { p[1], "pocket" } end
        table.sort(list, function(a, b) return a[1] < b[1] end)
        self.play = { frames = action.frames, sounds = list, next = 1, action = action, log = {}, timed = {}, atEnd = {} }
        self.play.replay = replay
        for _, p in ipairs(action.events.pockets) do
            if p[2] ~= 0 and not replay then self:Later(function() self:FlashBall(p[2]) end, p[1]) end
        end
        Sound(action.shot.power > 600 and "cue" or "cue-soft")
        for n, ball in pairs(self.balls) do
            local b = action.before[n]
            if b and not b.down then PlaceBall(ball, b.x, b.y) else HideBall(ball) end
        end
    end

    function board:StepPlay(now)
        local play = self.play
        -- The clock starts on the first frame drawn, not the one that worked the shot out.
        play.start = play.start or now
        local step = (now - play.start) / STEP
        local frames = play.frames
        local i = math.floor(step / FRAME_STEPS) + 1
        local done = i >= #frames
        local a = frames[math.min(i, #frames)]
        local b = frames[math.min(i + 1, #frames)]
        local mix = done and 0 or (step - a.t) / math.max(1, b.t - a.t)
        for k, entry in ipairs(a) do
            local ball = self.balls[entry[1]]
            local other = b[k]
            if entry[4] then
                if ball:IsShown() then HideBall(ball) end
            else
                local x = entry[2] + (other[2] - entry[2]) * mix
                local y = entry[3] + (other[3] - entry[3]) * mix
                if ball.x then Spin(ball.turn, x - ball.x, y - ball.y) end
                PlaceBall(ball, x, y)
                Face(ball)
            end
        end
        local played = 0
        while play.sounds[play.next] and play.sounds[play.next][1] <= step do
            if played < 3 then Sound(play.sounds[play.next][2]) end
            played = played + 1
            play.next = play.next + 1
        end
        local k = 1
        while play.timed[k] do
            local entry = play.timed[k]
            if entry[1] <= step then
                table.remove(play.timed, k)
                entry[2]()
            else
                k = k + 1
            end
        end
        if done and now - play.start > #frames * FRAME_STEPS * STEP + 0.35 then
            self:EndPlay()
            self:Paint()
            if ns.RefreshGame then ns.RefreshGame() end
        end
    end

    -- Everything still owed by a shot, in order, then the board is free.
    function board:EndPlay()
        local play = self.play
        if not play then return end
        self.play = nil
        table.sort(play.timed, function(a, b) return a[1] < b[1] or (a[1] == b[1] and a[3] < b[3]) end)
        for _, entry in ipairs(play.timed) do entry[2]() end
        for _, line in ipairs(play.log) do self:Log(line) end
        for _, fn in ipairs(play.atEnd) do fn() end
    end

    board:SetScript("OnUpdate", function(self, elapsed)
        local now = GetTime()
        if self.play then self:StepPlay(now) end
        if self.preview and not self.play then self:PaintPreview(now) end
        if self.glowAt then self:PaintGlow() end
        self:PaintLine(now)
        for _, mini in ipairs(self.minis) do
            if mini.flashAt then
                local t = now - mini.flashAt
                if t > 0.6 then
                    mini.flashAt = nil
                    mini:Flash(0)
                else
                    mini:Flash(t < 0.1 and t / 0.1 or 1 - (t - 0.1) / 0.5)
                end
            end
        end
        self.floatKit:Step(now, elapsed)
        if self.pressAt and self:Mine() then
            local x, y = CursorTable()
            if x and self.aim then
                local back = (self.pressAt[1] - x) * self.aim[1] + (self.pressAt[2] - y) * self.aim[2]
                self.pull = math.max(0, math.min(PULL_MAX, back))
            end
            self:PaintAim()
        elseif self:Mine() and self:IsMouseOver() then
            local x, y = CursorTable()
            if x then
                self.hoverPocket = nil
                if self.waiting then
                    self.hoverPocket = PocketAt(x, y, true)
                elseif self.state.inHand and not self.placed then
                    self.hover = { x, y }
                elseif self:NeedsCall() and PocketAt(x, y) then
                    self.hoverPocket = PocketAt(x, y)
                else
                    self:MouseAim(x, y)
                end
                self:PaintAim()
            end
        end
        local pulse = 0.55 + 0.45 * math.abs(math.sin(now * 3))
        local start, limit
        if pool.TurnClock then start, limit = pool.TurnClock() end
        for seat, plate in ipairs(self.plates) do
            if plate.turn:IsShown() then plate.turn:SetAlpha(pulse) end
            local on = self.state and self.state.turn == seat and not self.state.result
            plate:SetClock(on and start and math.max(0, limit - (now - start)) or nil, limit)
        end
    end)

    -- Drawing --------------------------------------------------------------------------

    function board:Dress()
        local deck, roomKey = ns.pooltable.Resolve()
        self.deck = deck
        self.feltTable:Paint(deck)
        local theme = THEMES[deck]
        local cue = ns.GameOption("billiards", "cue")
        if not ns.pooltable.CUES[cue] then cue = theme.cue end
        if self.cueShown ~= cue then
            self.cueShown = cue
            parts.Art(self.cueTex, MEDIA .. "cue-" .. cue)
        end
        if self.roomKey ~= roomKey then
            self.roomKey = roomKey
            self.room:Apply(roomKey)
        end
        local set = ns.GameOption("billiards", "balls")
        if set == "table" then set = theme.balls end
        if self.ballSet ~= set or self.setDeck ~= deck then
            self.ballSet, self.setDeck = set, deck
            self:ApplySet(set)
        end
    end

    function board:PaintAim()
        self:PaintLabel()
        dotCount = 0
        for _, dot in ipairs(self.dots) do dot:Hide() end
        self.ghost:Hide()
        self.cue:Hide()
        self.cueShadow:Hide()
        self.pocketGlow:Hide()
        for _, mark in ipairs(self.pocketMarks) do mark:Hide() end
        local state = self.state
        if self.preview and not self.play then
            self:PaintPreview(GetTime())
            return
        end
        if not self:Mine() then return end
        local placing = state.inHand and not self.placed
        local cueBall = self.balls[0]
        if placing then
            local spot = self.hover
            if spot then
                local ok = pool.Placeable(state, physics.Q(spot[1]), physics.Q(spot[2]))
                PlaceBall(cueBall, math.max(R, math.min(W - R, spot[1])), math.max(R, math.min(H - R, spot[2])))
                Face(cueBall)
                cueBall:SetAlpha(ok and 1 or 0.45)
            else
                HideBall(cueBall)
            end
            return
        end
        cueBall:SetAlpha(1)
        local cue = self:CuePosition()
        if cue and state.inHand then
            PlaceBall(cueBall, cue[1], cue[2])
            Face(cueBall)
        end
        if not cue or not self.aim then return end
        local ux, uy = self.aim[1], self.aim[2]
        local balls = state.balls
        local n, hx, hy = physics.FirstHit(balls, cue[1], cue[2], ux, uy, 0)
        if n then
            Line(cue[1], cue[2], hx, hy, 11, { 1, 1, 1 }, 0.7)
            At(self.ghost, FX + hx, FY + hy)
            self.ghost:Show()
            if state.guides ~= "aim" then
                local o = balls[n]
                local nx, ny = o.x - hx, o.y - hy
                local nl = math.sqrt(nx * nx + ny * ny)
                nx, ny = nx / nl, ny / nl
                local reach = 70
                local blocker, bx, by = physics.FirstHit(balls, o.x, o.y, nx, ny, n)
                if blocker and blocker ~= 0 then reach = math.min(reach, math.sqrt((bx - o.x) ^ 2 + (by - o.y) ^ 2)) end
                Line(o.x, o.y, o.x + nx * reach, o.y + ny * reach, 9, GOLD, 0.85)
                local along = ux * nx + uy * ny
                local tx, ty = ux - along * nx, uy - along * ny
                local tl = math.sqrt(tx * tx + ty * ty)
                if tl > 0.05 then Line(hx, hy, hx + tx / tl * 44 * tl, hy + ty / tl * 44 * tl, 9, { 1, 1, 1 }, 0.4) end
            end
        else
            local far = math.huge
            if ux > 0 then far = math.min(far, (W - R - cue[1]) / ux) elseif ux < 0 then far = math.min(far, (R - cue[1]) / ux) end
            if uy > 0 then far = math.min(far, (H - R - cue[2]) / uy) elseif uy < 0 then far = math.min(far, (R - cue[2]) / uy) end
            Line(cue[1], cue[2], cue[1] + ux * far, cue[2] + uy * far, 11, { 1, 1, 1 }, 0.5)
        end
        local calling = self:NeedsCall()
        local marked = calling and (self.callPocket or self.hoverPocket)
        if marked then
            local pocket = physics.POCKETS[marked]
            At(self.pocketGlow, FX + pocket[1], FY + pocket[2])
            self.pocketGlow:SetAlpha(self.callPocket == marked and 1 or (self.waiting and 0.75 or 0.4))
            self.pocketGlow:Show()
        end
        for _, mark in ipairs(self.pocketMarks) do mark:SetShown(self.waiting ~= nil) end
        local pull = self.waiting and self.waiting.pull or self.pull or 0
        ShowCue(cue[1], cue[2], ux, uy, pull)
        local amount = pull / PULL_MAX
        self.power.fill:SetSize(math.max(1, 206 * amount), 12)
        self.power.fill:SetColorTexture(0.35 + 0.6 * amount, 0.78 - 0.3 * amount, 0.35 - 0.2 * amount, 1)
        self.power.value:SetText(math.floor(amount * 100 + 0.5) .. "%")
    end

    function board:PaintLabel()
        local label = "Power"
        if self.waiting then
            label = "|cffffd24dCall your pocket|r"
        elseif not self.shotOnce then
            label = "Hold and pull back to shoot"
        end
        self.power.label:SetText(label)
    end

    function board:PaintPlates(state, t)
        for seat, plate in ipairs(self.plates) do
            plate:Fresh(state.mode)
            local tall = state.mode == "eight"
            if plate.tall ~= tall then
                plate.tall = tall
                plate:SetHeight(tall and 74 or 52)
                plate:ClearAllPoints()
                plate:SetPoint("TOP", self, "TOPLEFT", seat == 1 and 142 or WIDTH - 142, -9)
            end
            plate:SetPlayer(SeatLabel(t, seat, true), kit.SeatColor(t, seat))
            local detail
            if state.mode == "eight" then
                detail = state.open and "Open table" or GROUP_NAME[state.groups[seat]]
            else
                detail = state.turn == seat and (state.inHand and "Ball in hand" or "To shoot") or ""
            end
            if state.mode == "eight" and state.turn == seat and state.inHand and state.phase ~= "break" then
                detail = "Ball in hand"
            end
            if state.turn == seat and (state.spare or 0) > 0 then
                detail = (detail ~= "" and detail .. " \194\183 " or "") .. "|cffffd1002 shots|r"
            end
            if state.mode == "nine" and state.threeFoul and state.fouls[seat] == 2 then
                detail = (detail ~= "" and detail .. " \194\183 " or "") .. "|cffef6b5e2 fouls|r"
            end
            plate.detail:SetText(detail or "")
            plate:SetTag(state.wins[seat] .. (state.race > 1 and (" / " .. state.race) or ""), { 0.2, 0.17, 0.26 })
            plate.crown:SetShown(state.breaker == seat and not state.result)
            plate.turn:SetShown(state.turn == seat and not state.result)
            local group = state.groups[seat]
            local list = {}
            if state.mode == "eight" and group then
                for k = 1, 7 do list[k] = group == "stripe" and k + 8 or k end
                if pool.Cleared(state, seat) then list[8] = 8 end
            end
            for k, mini in ipairs(plate.minis) do
                local n = list[k]
                if n then
                    local b = state.balls[n]
                    mini:Set(n, not b or b.down, n == 8)
                else
                    mini:Hide()
                end
            end
            if #list > 0 then plate.detail:SetText(detail or "") end
        end
        local name = state.mode == "nine" and "9-Ball" or "8-Ball"
        self.title:SetText(name .. "  ·  Race to " .. state.race .. "  ·  Rack " .. state.rack)
        local lowest = pool.Lowest(state)
        for n, mini in ipairs(self.row) do
            local b = state.balls[n]
            if state.mode == "nine" then
                mini:Set(n, not b or b.down, n == lowest)
            else
                mini:Hide()
            end
        end
    end

    function board:Paint()
        local state = self.state
        if not state then return end
        self:Dress()
        if not self.play then self:PaintPlates(state, self.table) end
        if not self.play then
            for n, ball in pairs(self.balls) do
                local b = state.balls[n]
                if b and not b.down then
                    if ball.x then Spin(ball.turn, b.x - ball.x, b.y - ball.y) end
                    PlaceBall(ball, b.x, b.y)
                    Face(ball)
                else
                    HideBall(ball)
                end
            end
        end
        local mine = self:Mine()
        local choosing = self.canPlay and state.phase == "choose" and state.turn == self.mine and not state.result
        self.take:SetShown(choosing and true or false)
        self.back:SetShown(choosing and true or false)
        self.power:SetShown(not choosing)
        local pushing = mine and state.mode == "nine" and state.pushAvailable and state.phase == "play" and true or false
        self.push:SetShown(pushing)
        self.replay:SetShown(self.lastShot ~= nil and not self.play and not pushing and not choosing)
        self.push.fillColor = self.pushing and { 0.55, 0.38, 0.1 } or { 0.2, 0.17, 0.26 }
        self.push:Refresh()
        self.next:SetShown(mine and true or false)
        self.input:EnableMouse(mine and true or false)
        if self.input.EnableKeyboard then self.input:EnableKeyboard(self.waiting ~= nil) end
        if not mine then
            self.placed, self.pressAt, self.pull, self.aim = nil, nil, 0, nil
            self.callPocket, self.hoverPocket, self.waiting = nil, nil, nil
            self.aimOffset, self.lastAngle = nil, nil
            self.power.fill:SetSize(1, 12)
            self.power.value:SetText("")
        end
        self:PaintAim()
    end

    function board:Update(state, mine, canPlay, result)
        local match = ns.match.Current()
        self.table = match and T.Get(match.tableId)
        local t = self.table
        local first = self.matchKey ~= state.key
        self.state, self.mine, self.canPlay, self.result = state, mine, canPlay, result
        self.matchKey = state.key
        if first then
            self.history = {}
            self:PaintLog()
            self.play = nil
            self.rackRun, self.preview = nil, nil
            self.lastShot = state.action and state.action.kind == "shot" and state.action or nil
            for n, ball in pairs(self.balls) do ball.turn = StartTurn(n, state.key) end
        end
        local action = state.action
        if action and action ~= self.lastAction and not first and action.kind == "shot" then
            local verdict = action.verdict
            local who = Named(t, action.seat)
            self.preview = nil
            self:EndPlay()
            self:StartPlay(action)
            self.lastShot = action
            if action.breakShot then
                self.rackRun = { seat = action.seat, clean = true }
            elseif self.rackRun and action.seat ~= self.rackRun.seat then
                self.rackRun.clean = false
            end
            local made, scratchAt = {}, nil
            for _, p in ipairs(action.events.pockets) do
                if p[2] ~= 0 then made[#made + 1] = p[2] else scratchAt = p[1] end
            end
            if action.verdict.pushed then
                self:Log(who .. " pushed out")
            elseif #made > 0 then
                table.sort(made)
                self:Log(who .. (action.breakShot and " broke and made the " or " made the ") .. table.concat(made, ", "))
            else
                self:Log(who .. (action.breakShot and " broke" or " missed"))
            end
            -- The biggest news of the shot goes over the table: a rack won, then a
            -- shout, then a foul.
            local said = {}
            local run = self.rackRun
            if action.rackWinner then
                local clean = run and run.clean and run.seat == action.rackWinner
                local call = clean and (action.breakShot and "On the break!" or "Break and run!") or "Wins the rack!"
                said[#said + 1] = { action.rackWinner, state.result and "Wins the match!" or call, GOLD }
                if clean then
                    self:Log(Named(t, action.rackWinner) .. (action.breakShot and " won it on the break" or " broke and ran the rack"))
                end
            end
            local shout = pool.Shout(action, state)
            if shout then said[#said + 1] = { action.seat, shout, GOLD } end
            if verdict.foul then
                local why = { scratch = "Scratch", missed = "Foul: no ball hit", ["wrong ball"] = "Foul: wrong ball first",
                    ["no rail"] = "Foul: no cushion", ["their ball"] = "Foul: their ball" }
                local text = why[verdict.foul] or "Foul"
                if verdict.foul == "wrong ball" and verdict.hit then
                    text = "Foul: hit the " .. verdict.hit .. " first"
                    if verdict.lowest then text = text .. " (the " .. verdict.lowest .. " was lowest)" end
                end
                said[#said + 1] = { action.seat, text, RED }
                local other = pool.Other(action.seat)
                self:Log(Named(t, other) .. (Mine(t, other) and " have" or " has")
                    .. (state.pub and " two shots" or " ball in hand"))
            elseif verdict.theirs then
                said[#said + 1] = { action.seat, "Their ball: turn over", RED }
                self:Log(Named(t, action.seat) .. " sank their ball: turn over")
            elseif action.spareUsed then
                self:Log(Named(t, action.seat) .. (Mine(t, action.seat) and " take" or " takes") .. " the second shot")
            end
            for i, news in ipairs(said) do
                if i == 1 then
                    self:Headline(news[1], news[2], news[3])
                else
                    self:Float(news[1], news[2], news[3], false)
                end
            end
            if verdict.group then
                self:Float(action.seat, GROUP_NAME[verdict.group], GOLD, false)
            end
            self:Voice(action, state, shout, scratchAt, run)
            if state.mode == "nine" and state.threeFoul and verdict.foul then
                if action.rackWinner then
                    self:Log(who .. " fouled three times in a row")
                elseif state.fouls[action.seat] == 2 then
                    self:Log(who .. (Mine(t, action.seat) and " are" or " is") .. " on two fouls: one more loses the rack")
                end
            end
            if action.rackWinner then
                self.rackRun = nil
                self:Log(Named(t, action.rackWinner) .. " won rack " .. (state.result and state.rack or state.rack - 1))
            end
        elseif action and action ~= self.lastAction and not first and action.kind == "giveback" then
            self:Log(Named(t, action.seat) .. " handed the shot back")
            self:Say(action.seat, "no", false)
        elseif action and action ~= self.lastAction and not first and action.kind == "accept" then
            self:Log(Named(t, action.seat) .. " shoots from there")
            self:Say(action.seat, "nod", false)
        end
        self.lastAction = action
        self:Paint()
    end

    pool.onPreview = function(_, seat, move) board:Preview(seat, move) end
    parts.OnRepaint(function() board:Paint() end)
    return board
end
