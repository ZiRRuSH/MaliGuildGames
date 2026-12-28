local _, ns = ...
local style, parts, cards, kit, T = ns.style, ns.parts, ns.cards, ns.tablekit, ns.tables
local shuffle, physics = ns.games.shuffleboard, ns.shufflephysics

-- The table seen down its length from the thrower's end. The table is one picture
-- drawn through this camera (art/make_shuffleboard.py reads these numbers), and the
-- pucks are placed through the same camera, so they sit where the picture says.
local CAMERA = { focal = 1856.688, pitch = 0.545547, height = 925.691, back = 1112.110, cx = 450, cy = 306 }
local TABLE_BOX = { 236, 10, 664, 612 }
local GLOW_BOX = { 146, -60, 608, 732 }
local MAP_X0 = 740

local WIDTH, HEIGHT = 900, 612
local L, W, R = physics.L, physics.W, physics.R
local NEAR = physics.FRAME + physics.GUTTER
local OUT_L, HALF = L + 2 * NEAR, W / 2 + NEAR
local START = physics.START
local Z_GUTTER, Z_DROP = -9, -24
local FRAME_STEPS = 4
local STEP = physics.STEP
local GOLD = kit.GOLD
local MEDIA = style.MEDIA .. "shuffle\\"
local SOUNDS = style.MEDIA .. "sounds\\shuffle\\"
local NEAR_ZONE = 260

-- The game's Lua lets one function reach at most 60 locals from outside it, and the
-- board reaches a lot, so its measurements live in a few tables.

-- A plate in each top corner with that player's beads, the map and the race on the
-- right, the log across from it, and the throw along the bottom under the table's
-- near end. The map shows only where pucks can stop, from just short of the foul
-- line to the far end.
local LAYOUT = {
    plate = { w = 280, h = 78, at = { { 12, 14 }, { 608, 14 } }, minis = 39, beads = 62 },
    race = { y = 190, h = 26 },
    log = { x = 20, y = 303, w = 264, lines = 5 },
    power = { x = 180, y = 568, w = 540, h = 40, bar = 9, barH = 22 },
    throw = { x = 805, y = 588, w = 150, h = 44 },
    replay = { x = 95, y = 588, w = 150, h = 40 },
    right = 682, rightW = 206,
}
local MAP = { x0 = MAP_X0, top = LAYOUT.race.y + LAYOUT.race.h + 6, pad = 8 }
MAP.scale = (LAYOUT.rightW - 2 * MAP.pad) / (W + 2 * NEAR)
MAP.left, MAP.innerTop = LAYOUT.right + MAP.pad, MAP.top + MAP.pad
MAP.drawn = (OUT_L - MAP.x0) * MAP.scale
MAP.h = MAP.drawn + 2 * MAP.pad

-- Puck atlas: drums at five angles for each side, then along the foot each side's
-- icon, a shadow, a halo and each side's small icon, with room between them all.
-- A drum is drawn from inset inside its cell, so its edges never sample a neighbour.
local ATLAS = { drum = 96, w = 512, h = 256, diam = 64, baseX = 48, baseY = 60, inset = 6,
    bins = { 0.6073, 0.5401, 0.4760, 0.4272, 0.3959 },
    foot = 192, icons = { 0, 96 }, shadow = 192, halo = 288, small = { 384, 448 } }

-- The shapes in media/shuffle/parts (x, y, w, h), with room between them.
local PARTS = { w = 256, h = 128, dot = { 0, 0, 32, 32 }, ring = { 48, 0, 64, 64 }, cross = { 128, 0, 64, 64 },
    bead = { 8, 72, 48, 48 }, beadShine = { 72, 72, 48, 48 }, beadGlow = { 136, 72, 48, 48 } }
-- Beads: a brass rod along each plate's foot with a stop at each end, beads up to
-- step wide apart, drawn a little bigger so they touch; scored beads bright, the rest dim.
-- A dark side's beads are lifted to at least lift in their brightest channel, so they
-- show on the dark plate.
local BEADS = { step = 15, size = 1.08, gap = 40, rod = { 0.76, 0.6, 0.32 }, dim = 0.6, lift = 0.62 }

-- Chill Mode: the hand that throws never quite repeats itself (chillAngle degrees,
-- chillSpeed of its speed). Clutch Mode: the needle climbs to 100% in rise seconds
-- and on to the top of the bar, then comes back toward the mark, faster after a
-- hard throw. Within band of the mark the throw goes off line by how far off it
-- was, within sweet it stays nearly true, and past the band it's as far off line
-- as it gets; at low a swing left alone throws. The colours round the mark
-- (media/shuffle/meter) cover reach either side of it and fade in over fade.
local THROW = { chillAngle = 0.15, chillSpeed = 0.005, rise = 1.4, band = 0.15, sweet = 0.05, low = -0.22,
    top = physics.TOP, reach = 0.2, fade = 0.25 }

-- The bar shows the flavor's colour sweep up to 100% and warning orange past it.
-- Clutch's way back is a dark, greyer copy of the sweep, and Release! takes its colour.
local METER = {
    warn = { 0.95, 0.44, 0.2 }, track = { 0.16, 0.14, 0.2 },
    words = { "Throw", "Power!", "Release!" },
    buttons = { kit.GO, { 0.6, 0.37, 0.07 }, { 0.13, 0.29, 0.6 } },
}

local SETS = {
    vintage = { name = "Vintage", sides = { "Light", "Dark" },
        tint = { { 0.95, 0.8, 0.56 }, { 0.38, 0.25, 0.17 } } },
    standard = { name = "Standard", sides = { "Hearts", "Spades" },
        tint = { { 0.86, 0.16, 0.2 }, { 0.17, 0.27, 0.68 } } },
    neon = { name = "Neon", sides = { "Pink", "Cyan" },
        tint = { { 1, 0.36, 0.74 }, { 0.32, 0.88, 1 } }, glow = { { 1, 0.27, 0.67 }, { 0.24, 0.86, 1 } } },
    crystal = { name = "Crystal", sides = { "Sapphire", "Emerald" },
        tint = { { 0.4, 0.64, 1 }, { 0.38, 0.92, 0.3 } }, glow = { { 0.35, 0.62, 1 }, { 0.31, 0.92, 0.25 } } },
    marble = { name = "Marble", sides = { "Silver", "Gold" },
        tint = { { 0.9, 0.9, 0.94 }, { 0.88, 0.72, 0.38 } } },
    pearl = { name = "Pearl", sides = { "Gold", "Silver" },
        tint = { { 0.96, 0.88, 0.7 }, { 0.42, 0.46, 0.7 } } },
    brimstone = { name = "Brimstone", sides = { "Ember", "Soul" },
        tint = { { 1, 0.5, 0.14 }, { 0.66, 0.34, 1 } }, glow = { { 1, 0.46, 0.1 }, { 0.66, 0.3, 1 } } },
    celestial = { name = "Celestial", sides = { "Sun", "Galaxy" },
        tint = { { 1, 0.8, 0.34 }, { 0.4, 0.8, 1 } }, glow = { { 1, 0.76, 0.3 }, { 0.32, 0.78, 1 } } },
}
local SET_ORDER = { "vintage", "standard", "neon", "crystal", "marble", "pearl", "brimstone", "celestial" }
local TABLE_PUCKS = { classic = "standard", mali = "neon", tavern = "vintage", fel = "brimstone", frost = "celestial" }
local ROOM_TABLES = { cardroom = "classic", lounge = "mali", tavern = "tavern", felden = "fel", terrace = "frost" }
shuffle.SETS, shuffle.ROOM_TABLES = SETS, ROOM_TABLES

local function TableChoices()
    local list = { { "room", "Match the room" } }
    for _, choice in ipairs(cards.DeckChoices()) do list[#list + 1] = choice end
    return list
end

local function PuckChoices()
    local list = { { "table", "Match the table" } }
    for _, key in ipairs(SET_ORDER) do list[#list + 1] = { key, SETS[key].name } end
    return list
end

shuffle.options = {
    { key = "room", label = "Room", default = "lounge", choices = cards.RoomList() },
    { key = "deck", label = "Table", default = "room", choices = TableChoices() },
    { key = "pucks", label = "Pucks", default = "table", choices = PuckChoices() },
    { key = "actions", label = "Show Floating Combat Text", default = true },
    { key = "voices", label = "Character voices", default = true },
    { key = "chatter", label = "Jester chatter at practice", default = true },
}

-- The room, table and pucks you've chosen.
function shuffle.Resolve()
    local roomKey = ns.GameOption("shuffleboard", "room")
    if not ROOM_TABLES[roomKey] then roomKey = "lounge" end
    local deck = ns.GameOption("shuffleboard", "deck")
    if not TABLE_PUCKS[deck] then deck = ROOM_TABLES[roomKey] end
    local set = ns.GameOption("shuffleboard", "pucks")
    if not SETS[set] then set = TABLE_PUCKS[deck] end
    return deck, roomKey, set
end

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

function shuffle.Status(state, mine, t)
    if state.result then return nil end
    local turn = state.turn
    if turn ~= mine then return SeatLabel(t, turn) .. " is throwing." end
    local left = 4 - state.thrown[mine]
    local text = "Your throw. " .. (left == 1 and "Your last puck" or (left .. " pucks left")) .. " this round."
    if state.hammer == mine and left == 1 and state.thrown[3 - mine] == 4 then
        text = text .. " The hammer: you throw last."
    end
    if state.mode == "clutch" then
        return text .. " Click the table to aim, then Throw."
    end
    return text .. " Click the table to aim, set the power, then Throw."
end

-- The camera ------------------------------------------------------------------------
local cosP, sinP = math.cos(CAMERA.pitch), math.sin(CAMERA.pitch)

-- A point on the playfield (x along it from its near edge, y across from the
-- thrower's left, z up) to the board, and how many board units a table unit
-- across is there.
local function Project(x, y, z)
    local dX, dZ = x + NEAR + CAMERA.back, (z or 0) - CAMERA.height
    local depth = dX * cosP - dZ * sinP
    local k = CAMERA.focal / depth
    return CAMERA.cx + (y - W / 2) * k, CAMERA.cy - (dX * sinP + dZ * cosP) * k, k
end
shuffle.Project = Project

-- A board point back down onto the playfield (or a plane z above it).
local function Unproject(bx, by, z)
    local u, v = bx - CAMERA.cx, CAMERA.cy - by
    local dx = CAMERA.focal * cosP + v * sinP
    local dz = -CAMERA.focal * sinP + v * cosP
    if dz >= -1e-6 then return nil end
    local t = ((z or 0) - CAMERA.height) / dz
    return -CAMERA.back + t * dx - NEAR, t * u + W / 2
end
shuffle.Unproject = Unproject

-- How flat a puck's top looks here, as its height over its width.
local function Flatness(x)
    local _, y0, k = Project(x, 0)
    local _, y1 = Project(x + 1, 0)
    return (y0 - y1) / k
end

local function Bin(x)
    local ratio = Flatness(x)
    local best, bestD = 1, math.huge
    for i, r in ipairs(ATLAS.bins) do
        local d = math.abs(r - ratio)
        if d < bestD then best, bestD = i, d end
    end
    return best
end

-- How far down a puck sits: on the playfield, sinking into a gutter as it goes
-- over, and over the far end dropping out of sight behind it.
local function Height(x, y)
    local side, far = math.max(-x, -y, y - W), x - L
    if far > 0 and far >= side then return Z_DROP * math.min(1, far / (2 * R)) end
    if side <= 0 then return 0 end
    return Z_GUTTER * math.min(1, side / R)
end

local function MapPoint(x, y)
    return MAP.left + (y - W / 2 + HALF) * MAP.scale, MAP.innerTop + (OUT_L - (x + NEAR)) * MAP.scale
end

local function Gauss()
    return (math.random() + math.random() + math.random() + math.random() - 2) * 1.7
end

local function Clamp(v, a, b)
    return math.max(a, math.min(b, v))
end

local function Part(texture, name)
    local box = PARTS[name]
    parts.Art(texture, MEDIA .. "parts")
    texture:SetTexCoord(box[1] / PARTS.w, (box[1] + box[3]) / PARTS.w, box[2] / PARTS.h, (box[2] + box[4]) / PARTS.h)
end

-- A puck set's icon for one side, for the plates and the lobby.
function shuffle.Icon(texture, set, side)
    local x = ATLAS.icons[side]
    parts.Art(texture, MEDIA .. "pucks-" .. set)
    texture:SetTexCoord(x / ATLAS.w, (x + 64) / ATLAS.w, ATLAS.foot / ATLAS.h, 1)
end

function shuffle.Board(parent)
    local board = CreateFrame("Frame", nil, parent)
    board:SetSize(WIDTH, HEIGHT)
    board.width, board.height = WIDTH, HEIGHT
    style.Panel(board, 0.7)
    local At, Layer = kit.Placing(board)
    local Text, Panel = kit.Text, kit.Panel

    board.room = cards.Room(board, WIDTH - 2, HEIGHT - 2)
    board.room:SetPoint("CENTER")
    board.room:SetFrameLevel(board:GetFrameLevel())
    local tableLayer, shadowLayer, puckLayer = Layer(2), Layer(3), Layer(4)
    local plateLayer, flyLayer, inputLayer = Layer(32), Layer(36), Layer(40)
    board.puckLayer = puckLayer

    -- The table, and the room's light pooled on it.
    local bx0, by0, bx1, by1 = TABLE_BOX[1], TABLE_BOX[2], TABLE_BOX[3], TABLE_BOX[4]
    board.surface = tableLayer:CreateTexture(nil, "ARTWORK")
    board.surface:SetSize(bx1 - bx0, by1 - by0)
    At(board.surface, bx0, by0, "TOPLEFT")
    -- Light that follows the table's own outline, and its shadow at the edge.
    board.room:Focus({ x = WIDTH / 2 - 1, y = 290, w = 460, h = 660, lamps = false, haze = false,
        oval = { GLOW_BOX[1] + GLOW_BOX[3] / 2 - 1, GLOW_BOX[2] + GLOW_BOX[4] / 2 - 1, GLOW_BOX[3], GLOW_BOX[4],
            0.5, "room-oval-shuffle" } })
    board.shines = {}
    for i, spot in ipairs({ { 0.93, 150 }, { 0.55, 250 } }) do
        local sx, sy, k = Project(L * spot[1], W / 2)
        local shine = shadowLayer:CreateTexture(nil, "BACKGROUND")
        shine:SetSize(spot[2] * k * 1.6, spot[2] * k * 0.9)
        At(shine, sx, sy)
        board.room:Shine(shine, 0.13)
        board.shines[i] = shine
    end

    -- The map: the far end of the table from above. -----------------------------------
    local map = CreateFrame("Frame", nil, plateLayer)
    map:SetSize(LAYOUT.rightW, MAP.h)
    At(map, LAYOUT.right, MAP.top, "TOPLEFT")
    Panel(map, 10)
    map.art = map:CreateTexture(nil, "ARTWORK")
    map.art:SetSize(LAYOUT.rightW - 2 * MAP.pad, MAP.drawn)
    map.art:SetPoint("TOPLEFT", MAP.pad, -MAP.pad)
    map.art:SetVertexColor(0.86, 0.85, 0.84, 1)
    board.map = map
    board.mapTop = CreateFrame("Frame", nil, map)
    board.mapTop:SetAllPoints()
    board.mapTop:SetFrameLevel(map:GetFrameLevel() + 2)
    board.cross = board.mapTop:CreateTexture(nil, "OVERLAY", nil, 4)
    Part(board.cross, "cross")
    board.cross:SetSize(22, 22)
    board.cross:Hide()

    -- Pucks -------------------------------------------------------------------------
    local function Cell(texture, u0, v0, w, h)
        texture:SetTexCoord(u0 / ATLAS.w, (u0 + w) / ATLAS.w, v0 / ATLAS.h, (v0 + h) / ATLAS.h)
    end

    board.pucks, board.spare = {}, {}

    local function NewPuck()
        local puck = CreateFrame("Frame", nil, puckLayer)
        puck.body = puck:CreateTexture(nil, "ARTWORK")
        puck.body:SetAllPoints()
        puck.mark = puck:CreateTexture(nil, "OVERLAY")
        Part(puck.mark, "ring")
        puck.mark:SetBlendMode("ADD")
        puck.mark:Hide()
        puck.shadow = shadowLayer:CreateTexture(nil, "ARTWORK", nil, 0)
        puck.halo = shadowLayer:CreateTexture(nil, "ARTWORK", nil, 2)
        puck.halo:SetBlendMode("ADD")
        puck.map = board.mapTop:CreateTexture(nil, "ARTWORK", nil, 1)
        puck.mapRing = board.mapTop:CreateTexture(nil, "ARTWORK", nil, 2)
        Part(puck.mapRing, "ring")
        puck.mapRing:SetVertexColor(GOLD[1], GOLD[2], GOLD[3], 1)
        puck.mapRing:Hide()
        return puck
    end

    local function Dress(puck, set, side)
        if puck.set == set and puck.side == side then return end
        puck.set, puck.side, puck.bin = set, side, nil
        local path = MEDIA .. "pucks-" .. set
        parts.Art(puck.body, path)
        parts.Art(puck.shadow, path)
        Cell(puck.shadow, ATLAS.shadow, ATLAS.foot, 64, 64)
        puck.shadow:SetVertexColor(0, 0, 0, 0.55)
        parts.Art(puck.halo, path)
        Cell(puck.halo, ATLAS.halo, ATLAS.foot, 64, 64)
        local glow = SETS[set].glow and SETS[set].glow[side]
        puck.halo.on = glow ~= nil
        if glow then puck.halo:SetVertexColor(glow[1], glow[2], glow[3], 0.55) end
        parts.Art(puck.map, path)
        Cell(puck.map, ATLAS.small[side], ATLAS.foot, 32, 32)
    end

    -- Put a puck at a place on the table: its drum for that angle, sized for its
    -- distance, sorted later; its shadow under it, and its spot on the map.
    local function Place(puck, x, y, alpha)
        local z = Height(x, y)
        local seen = (alpha or 1) * (x > L and math.max(0, 1 - (x - L) / (2 * R)) or 1)
        local sx, sy, k = Project(x, y, z)
        local bin = Bin(x)
        local scale, span = 2 * R * k / ATLAS.diam, ATLAS.drum - 2 * ATLAS.inset
        local size = span * scale
        local top = sy - (ATLAS.baseY - ATLAS.inset) * scale
        local left = sx - (ATLAS.baseX - ATLAS.inset) * scale
        local shown = size
        -- In the far gutter the end of the playfield hides the puck's lower part.
        if x > L and z < 0 then
            local _, edge = Project(L, y, 0)
            shown = math.min(size, edge - top)
        end
        if shown <= 0.5 or seen <= 0.01 then
            puck:Hide()
            puck.shadow:Hide()
            puck.halo:Hide()
        else
            local u0, v0 = (bin - 1) * ATLAS.drum + ATLAS.inset, (puck.side - 1) * ATLAS.drum + ATLAS.inset
            puck.body:SetTexCoord(u0 / ATLAS.w, (u0 + span) / ATLAS.w, v0 / ATLAS.h, (v0 + span * shown / size) / ATLAS.h)
            puck:ClearAllPoints()
            puck:SetPoint("TOPLEFT", board, "TOPLEFT", left, -top)
            puck:SetSize(size, shown)
            puck:SetAlpha(seen)
            puck:Show()
            local flat = Flatness(x)
            local shade = 2 * R * k * 1.3
            puck.shadow:SetSize(shade, shade * flat)
            At(puck.shadow, sx + 0.06 * shade, sy + 0.12 * shade * flat)
            puck.shadow:SetAlpha(seen * (z < 0 and 0.5 or 1))
            puck.shadow:Show()
            if puck.halo.on and z >= 0 then
                local glow = 2 * R * k * 2.4
                puck.halo:SetSize(glow, glow * flat)
                At(puck.halo, sx, sy)
                puck.halo:SetAlpha(seen)
                puck.halo:Show()
            else
                puck.halo:Hide()
            end
            if puck.mark:IsShown() then
                puck.mark:ClearAllPoints()
                local across = 2 * R * k
                puck.mark:SetPoint("CENTER", puck, "TOPLEFT", (ATLAS.baseX - ATLAS.inset) * scale,
                    -((ATLAS.baseY - ATLAS.inset) * scale - 0.38 * across * flat))
                puck.mark:SetSize(across * 1.26, across * 1.26 * flat)
            end
        end
        puck.x, puck.y, puck.depth = x, y, x
        local mx, my = MapPoint(x, y)
        local onMap = x + NEAR >= MAP.x0 + R and my <= MAP.innerTop + MAP.drawn
        puck.map:SetShown(onMap)
        if onMap then
            local m = 2 * R * MAP.scale
            puck.map:SetSize(m, m)
            puck.map:ClearAllPoints()
            puck.map:SetPoint("CENTER", board, "TOPLEFT", mx, -my)
            puck.map:SetAlpha(alpha or 1)
            puck.mapRing:ClearAllPoints()
            puck.mapRing:SetPoint("CENTER", board, "TOPLEFT", mx, -my)
            puck.mapRing:SetSize(m * 1.5, m * 1.5)
        end
        puck.mapRing:SetShown(onMap and puck.mark:IsShown())
    end

    local function HidePuck(puck)
        puck:Hide()
        puck.shadow:Hide()
        puck.halo:Hide()
        puck.map:Hide()
        puck.mapRing:Hide()
        puck.mark:Hide()
        puck.x = nil
    end

    function board:Puck(id)
        local puck = self.pucks[id]
        if not puck then
            puck = table.remove(self.spare) or NewPuck()
            self.pucks[id] = puck
        end
        return puck
    end

    function board:ClearPucks()
        for id, puck in pairs(self.pucks) do
            HidePuck(puck)
            self.spare[#self.spare + 1] = puck
            self.pucks[id] = nil
        end
    end

    -- Further pucks behind nearer ones.
    local order = {}
    function board:Sort()
        wipe(order)
        for _, puck in pairs(self.pucks) do
            if puck.x and puck:IsShown() then order[#order + 1] = puck end
        end
        if self.hand:IsShown() then order[#order + 1] = self.hand end
        if self.ghost:IsShown() then order[#order + 1] = self.ghost end
        table.sort(order, function(a, b) return a.depth > b.depth end)
        local base = puckLayer:GetFrameLevel()
        for i, puck in ipairs(order) do
            if puck:GetFrameLevel() ~= base + i then puck:SetFrameLevel(base + i) end
        end
    end

    -- Guides: dots down the aim line, a ring where it's aimed, both on the table
    -- under the pucks. ----------------------------------------------------------------
    board.dots, board.mapDots = {}, {}
    local dotCount, mapDotCount = 0, 0
    local function Dot(list, layer, i)
        local dot = list[i]
        if not dot then
            dot = layer:CreateTexture(nil, "OVERLAY", nil, 3)
            Part(dot, "dot")
            list[i] = dot
        end
        return dot
    end

    -- From just past the puck at x0, y0 toward x1, y1, stopping short of the ring
    -- there when there is one.
    local function AimLine(x0, y0, x1, y1, color, alpha, reach, ring)
        local dx, dy = x1 - x0, y1 - y0
        local len = math.sqrt(dx * dx + dy * dy)
        local from, to = R + 6, len - (ring and (R * 1.25 + 4) or 0)
        if to - from < 1 then return end
        local steps = math.max(1, math.floor((to - from) / 24))
        for i = 0, steps do
            local f = (from + (to - from) * i / steps) / len
            local x, y = x0 + dx * f, y0 + dy * f
            local sx, sy, k = Project(x, y, 0)
            dotCount = dotCount + 1
            local dot = Dot(board.dots, shadowLayer, dotCount)
            local size = 10 * k
            dot:SetSize(size, size * Flatness(x))
            At(dot, sx, sy)
            dot:SetVertexColor(color[1], color[2], color[3], alpha * (reach and (1 - i / steps * 0.5) or 1))
            dot:Show()
            if x + NEAR >= MAP.x0 then
                local mx, my = MapPoint(x, y)
                mapDotCount = mapDotCount + 1
                local mdot = Dot(board.mapDots, board.mapTop, mapDotCount)
                mdot:SetSize(7, 7)
                mdot:ClearAllPoints()
                mdot:SetPoint("CENTER", board, "TOPLEFT", mx, -my)
                mdot:SetVertexColor(color[1], color[2], color[3], alpha)
                mdot:Show()
            end
        end
    end

    board.target = shadowLayer:CreateTexture(nil, "OVERLAY", nil, 4)
    Part(board.target, "ring")
    board.target:Hide()

    -- The puck in your hand at the near end, and a faint one where a click would move it.
    board.hand = NewPuck()
    board.ghost = NewPuck()
    board.handRing = shadowLayer:CreateTexture(nil, "ARTWORK", nil, 3)
    Part(board.handRing, "ring")
    board.handRing:SetVertexColor(GOLD[1], GOLD[2], GOLD[3], 0.9)
    board.handRing:Hide()
    HidePuck(board.hand)
    HidePuck(board.ghost)

    -- Plates, the bead board, the log ------------------------------------------------
    board.plates = {}
    for seat = 1, 2 do
        local plate = kit.Plate(plateLayer, LAYOUT.plate.w, LAYOUT.plate.h)
        At(plate, LAYOUT.plate.at[seat][1], LAYOUT.plate.at[seat][2], "TOPLEFT")
        plate.ring:ClearAllPoints()
        plate.ring:SetPoint("TOPLEFT", 7, -8)
        plate.name:SetWidth(LAYOUT.plate.w - 110)
        plate.detail:SetWidth(LAYOUT.plate.w - 155)
        plate.tag:ClearAllPoints()
        plate.tag:SetPoint("TOPRIGHT", plate, "TOPRIGHT", -8, -8)
        plate.minis = {}
        for k = 1, 4 do
            local mini = plate.top:CreateTexture(nil, "ARTWORK", nil, 1)
            mini:SetSize(20, 20)
            mini:SetPoint("CENTER", plate, "TOPRIGHT", -18 - (4 - k) * 25, -LAYOUT.plate.minis)
            mini.empty = plate.top:CreateTexture(nil, "ARTWORK", nil, 0)
            Part(mini.empty, "ring")
            mini.empty:SetVertexColor(0.8, 0.78, 0.86, 0.5)
            mini.empty:SetSize(20, 20)
            mini.empty:SetPoint("CENTER", mini, "CENTER")
            plate.minis[k] = mini
        end
        board.plates[seat] = plate
    end

    -- Each plate's beads run along its foot; the race and round sit over the map.
    local beads = CreateFrame("Frame", nil, plateLayer)
    beads:SetSize(LAYOUT.rightW, LAYOUT.race.h)
    At(beads, LAYOUT.right, LAYOUT.race.y, "TOPLEFT")
    Panel(beads, 8)
    beads.title = Text(beads, 11, false, { 0.94, 0.92, 0.88 })
    cards.CapTop(beads.title, "TOP", 0, 9)
    beads.wires, beads.rows = {}, {}
    for seat = 1, 2 do
        local top = board.plates[seat].top
        local wire = top:CreateTexture(nil, "ARTWORK", nil, 0)
        wire:SetColorTexture(BEADS.rod[1], BEADS.rod[2], BEADS.rod[3], 0.95)
        wire:SetSize(LAYOUT.plate.w - 24, 3)
        wire:SetPoint("TOPLEFT", 12, -(LAYOUT.plate.beads - 1.5))
        local lit = top:CreateTexture(nil, "ARTWORK", nil, 1)
        lit:SetColorTexture(1, 0.9, 0.6, 0.5)
        lit:SetSize(LAYOUT.plate.w - 24, 1)
        lit:SetPoint("TOPLEFT", wire, "TOPLEFT", 0, 0)
        wire.stops = {}
        for i, x in ipairs({ 12, LAYOUT.plate.w - 12 }) do
            local stop = top:CreateTexture(nil, "ARTWORK", nil, 3)
            Part(stop, "dot")
            stop:SetVertexColor(BEADS.rod[1], BEADS.rod[2], BEADS.rod[3], 1)
            stop:SetSize(9, 9)
            stop:SetPoint("CENTER", board.plates[seat], "TOPLEFT", x, -LAYOUT.plate.beads)
            wire.stops[i] = stop
        end
        beads.wires[seat] = wire
        beads.rows[seat] = {}
    end
    board.beads = beads

    board.log = CreateFrame("Frame", nil, plateLayer)
    board.log:SetSize(LAYOUT.log.w, 16 * LAYOUT.log.lines)
    At(board.log, LAYOUT.log.x, LAYOUT.log.y, "TOPLEFT")
    board.log.lines, board.history = {}, {}
    for i = 1, LAYOUT.log.lines do
        local line = kit.LogLines(board.log, 11, { 0.9, 0.88, 0.92 })
        line:SetPoint("TOPLEFT", 0, -(i - 1) * 16)
        line:SetWidth(LAYOUT.log.w)
        board.log.lines[i] = line
    end

    -- The throw along the bottom: Replay, the bar, Throw. ----------------------------
    local power = CreateFrame("Frame", nil, plateLayer)
    local BAR, BAR_H = LAYOUT.power.bar, LAYOUT.power.barH
    power:SetSize(LAYOUT.power.w, LAYOUT.power.h)
    At(power, LAYOUT.power.x, LAYOUT.power.y, "TOPLEFT")
    Panel(power, 10)
    local TRACK_W = LAYOUT.power.w - 24
    -- The track, what's filled, the colours round Clutch's mark, its mark, a tick at
    -- 100% and a notch where a swing's power was set.
    local function Bar(sub, r, g, b, a)
        local bar = power:CreateTexture(nil, "ARTWORK", nil, sub)
        bar:SetColorTexture(r, g, b, a)
        return bar
    end
    power.track = Bar(0, METER.track[1], METER.track[2], METER.track[3], 1)
    power.track:SetPoint("BOTTOMLEFT", 12, BAR)
    power.track:SetSize(TRACK_W, BAR_H)
    power.slices = {}
    for x = 0, TRACK_W - 1, 2 do
        local slice = power:CreateTexture(nil, "ARTWORK", nil, 1)
        slice.mid = 12 + x + 1
        slice:SetPoint("BOTTOMLEFT", 12 + x, BAR)
        slice:SetSize(math.min(2, TRACK_W - x), BAR_H)
        power.slices[#power.slices + 1] = slice
    end
    power.cover = Bar(2, METER.track[1], METER.track[2], METER.track[3], 1)
    power.glow = power:CreateTexture(nil, "ARTWORK", nil, 4)
    parts.Art(power.glow, style.MEDIA .. "cards\\room-glow")
    power.glow:SetSize(72, 38)
    power.tip = Bar(5, 1, 0.98, 0.95, 0.9)
    power.shade = power:CreateTexture(nil, "ARTWORK", nil, 3)
    parts.Art(power.shade, MEDIA .. "meter")
    power.shade:Hide()
    power.shadeAlpha = 0
    power.mark = Bar(6, 1, 1, 1, 1)
    power.tickEdge = Bar(5, 0, 0, 0, 0.9)
    power.tick = Bar(6, GOLD[1], GOLD[2], GOLD[3], 1)
    power.notchEdge = Bar(5, 0, 0, 0, 0.9)
    power.notch = Bar(6, GOLD[1], GOLD[2], GOLD[3], 1)
    power.needleEdge = power:CreateTexture(nil, "OVERLAY", nil, 0)
    power.needleEdge:SetColorTexture(0, 0, 0, 0.9)
    power.needleEdge:SetSize(5, 22)
    power.needle = power:CreateTexture(nil, "OVERLAY", nil, 1)
    power.needle:SetColorTexture(1, 1, 1, 1)
    power.needle:SetSize(3, 20)
    power.value = Text(power, 15, true, { 1, 1, 1 })
    power.value:SetPoint("CENTER", power, "BOTTOMLEFT", 12 + TRACK_W / 2, BAR + BAR_H / 2)
    power:EnableMouse(true)
    board.power = power

    -- Where a value sits on the bar: Clutch's runs from just past the mark to the
    -- top, Chill's from nothing to the top.
    local function Along(value, clutch)
        local low = clutch and THROW.low or 0
        return 12 + (value - low) / (THROW.top - low) * TRACK_W
    end

    board.throw = kit.Button(plateLayer, "Throw", LAYOUT.throw.w, LAYOUT.throw.h, kit.GO, 18)
    At(board.throw, LAYOUT.throw.x, LAYOUT.throw.y)
    board.replay = kit.Button(plateLayer, "Replay", LAYOUT.replay.w, LAYOUT.replay.h, kit.PLAIN, 13)
    At(board.replay, LAYOUT.replay.x, LAYOUT.replay.y)

    board.floatKit = kit.Floats(flyLayer, board)
    board.speaker = ns.voices.Speaker("shuffleboard")

    -- Input ---------------------------------------------------------------------------
    function board:CursorIn(frame)
        if not GetCursorPosition or not frame:GetLeft() then return nil end
        local x, y = GetCursorPosition()
        local scale = frame:GetEffectiveScale()
        return x / scale - frame:GetLeft(), frame:GetTop() - y / scale
    end

    -- Where the cursor points on the table, from the table or the map.
    function board:CursorTable()
        local bx, by = self:CursorIn(self)
        if not bx then return nil end
        if bx >= MAP.left and bx <= MAP.left + LAYOUT.rightW - 2 * MAP.pad and by >= MAP.innerTop
            and by <= MAP.innerTop + MAP.drawn then
            local X = OUT_L - (by - MAP.innerTop) / MAP.scale
            local Y = (bx - MAP.left) / MAP.scale - HALF
            return X - NEAR, Y + W / 2, "map"
        end
        if bx < TABLE_BOX[1] or bx > TABLE_BOX[3] then return nil end
        local x, y = Unproject(bx, by)
        if not x then return nil end
        return x, y, "table"
    end

    local tableInput = CreateFrame("Frame", nil, inputLayer)
    tableInput:SetSize(TABLE_BOX[3] - TABLE_BOX[1], TABLE_BOX[4] - TABLE_BOX[2])
    At(tableInput, TABLE_BOX[1], TABLE_BOX[2], "TOPLEFT")
    local mapInput = CreateFrame("Frame", nil, inputLayer)
    mapInput:SetSize(LAYOUT.rightW - 2 * MAP.pad, MAP.drawn)
    At(mapInput, MAP.left, MAP.innerTop, "TOPLEFT")
    for _, input in ipairs({ tableInput, mapInput }) do
        input:SetScript("OnMouseDown", function(_, button)
            if button == "LeftButton" then board:Press() end
        end)
        input:SetScript("OnMouseUp", function(_, button)
            if button == "RightButton" then board:Unlock() end
        end)
        input:SetScript("OnMouseWheel", function(_, delta) board:Nudge(delta * 0.01) end)
    end
    board.inputs = { tableInput, mapInput }

    -- During a Clutch swing any click on the board counts.
    local swingCatch = CreateFrame("Frame", nil, inputLayer)
    swingCatch:SetAllPoints(board)
    swingCatch:SetFrameLevel(inputLayer:GetFrameLevel() + 5)
    swingCatch:EnableMouse(true)
    swingCatch:SetScript("OnMouseDown", function(_, button)
        if button == "LeftButton" then board:SwingClick() end
    end)
    swingCatch:Hide()
    board.swingCatch = swingCatch

    power:SetScript("OnMouseDown", function(_, button)
        if button == "LeftButton" and board:Mine() and board.state.mode ~= "clutch" then board.dragging = true end
    end)
    power:SetScript("OnMouseUp", function() board.dragging = false end)
    power:SetScript("OnMouseWheel", function(_, delta) board:Nudge(delta * 0.01) end)
    if power.EnableMouseWheel then power:EnableMouseWheel(true) end

    board.throw:SetScript("OnClick", function() board:ThrowClick() end)
    board.replay:SetScript("OnClick", function() board:Replay() end)

    board.lane, board.power01 = W / 2, 1

    function board:Mine()
        local state = self.state
        return state and self.canPlay and self.mine and state.turn == self.mine and not state.result
            and not self.play and true or false
    end

    -- A click on the table: the near end moves your puck across, further on
    -- sets the aim there (again to move it). Right-click lets the aim go.
    function board:Press()
        if not self:Mine() or self.swing then return end
        local x, y, where = self:CursorTable()
        if not x then return end
        if where == "table" and x < NEAR_ZONE and x > -NEAR then
            self.lane = physics.Q(Clamp(y, R, W - R))
        else
            self.aim = { x = Clamp(x, START + 60, L + 40), y = Clamp(y, -20, W + 20) }
            self.locked = true
            self.lastCursor = { x, y }
        end
        self:PaintPower()
        self:PaintAim()
    end

    function board:AimAt(x, y)
        self.aim = { x = x, y = y }
        self.locked = true
        self:PaintPower()
        self:PaintAim()
    end

    function board:SetLane(y)
        self.lane = physics.Q(Clamp(y, R, W - R))
        self:PaintAim()
    end

    function board:Unlock()
        if self.swing then return end
        self.locked = false
        self:PaintPower()
        self:PaintAim()
    end

    function board:Nudge(amount)
        if not self:Mine() or self.state.mode == "clutch" then return end
        self.power01 = Clamp(math.floor((self.power01 + amount) * 100 + 0.5) / 100, 0, THROW.top)
        self:PaintPower()
    end

    function board:SetPower(amount)
        self.power01 = Clamp(amount, 0, THROW.top)
        self:PaintPower()
    end

    -- The throw as a move: from where your puck is, at the aim, as hard as the
    -- power says against the aim's distance, with the hand's small wander and
    -- whatever the swing put on it.
    function board:MoveFor(amount, miss)
        local aim = self.aim
        local dx, dy = aim.x - START, aim.y - self.lane
        if dx < 1 then dx = 1 end
        local speed = math.min(physics.Hardest(), physics.Speed(amount, math.sqrt(dx * dx + dy * dy)))
        local stray = shuffle.Wander(speed) * Gauss()
        if self.state.mode == "clutch" then
            stray = stray + (miss or 0) * (0.8 + 2.2 * physics.Hardness(speed))
        else
            stray = stray + THROW.chillAngle * Gauss()
            speed = speed * (1 + THROW.chillSpeed * Gauss())
        end
        local tx, ty = shuffle.Turned(dx, dy, stray)
        speed = Clamp(speed, physics.MIN_SPEED, physics.MAX_SPEED)
        return shuffle.ThrowMove({ y = self.lane, dx = tx, dy = ty, speed = speed })
    end

    function board:Fire(amount, miss)
        if not self:Mine() or not self.aim or not self.locked then return false end
        local move = self:MoveFor(amount, miss)
        if ns.match.Play(move) then
            self.thrownOnce = true
            self.locked = false
            return true
        end
        return false
    end

    function board:ThrowClick()
        if not self:Mine() or not self.locked then return end
        if self.state.mode == "clutch" then
            self:SwingClick()
        else
            self:Fire(self.power01)
        end
    end

    -- Clutch Mode: start, power on the way up, then the mark on the way back.
    function board:SwingClick()
        if not self:Mine() or not self.locked then return end
        local now = GetTime()
        local swing = self.swing
        if not swing then
            self.swing = { phase = "up", start = now, needle = 0 }
            self.swingCatch:Show()
        elseif swing.phase == "up" then
            swing.power = Clamp(swing.needle, 0, THROW.top)
            swing.phase, swing.start, swing.from = "down", now, swing.power
        elseif swing.phase == "down" and swing.turned and swing.needle > 0.5 then
            -- A power click that comes late, after the needle turned at the top of the bar
            -- on its own, is still the power click: the power stays the top, and the
            -- return goes on. Nobody means to release that far above the mark.
            swing.turned = nil
        elseif swing.phase == "down" then
            self:EndSwing(swing.needle)
            return
        end
        self:PaintPower()
    end

    -- How fast the needle comes back to the mark: quicker after a hard throw.
    function board:SwingBack(amount)
        if not self.aim then return 1.4 end
        local dx, dy = self.aim.x - START, self.aim.y - self.lane
        local speed = physics.Speed(amount, math.sqrt(dx * dx + dy * dy))
        return 1.4 + 0.8 * physics.Hardness(speed)
    end

    function board:EndSwing(needle)
        local swing = self.swing
        self.swing = nil
        self.swingCatch:Hide()
        local off = math.abs(needle)
        local miss = off <= THROW.sweet and needle / THROW.sweet * 0.15 or Clamp((off - THROW.sweet) / (THROW.band - THROW.sweet) * 0.85 + 0.15, 0, 1)
        if needle < 0 then miss = -math.abs(miss) else miss = math.abs(miss) end
        self.lastMiss = miss
        self:Fire(swing.power, miss)
        self:PaintPower()
    end

    function board:StepSwing(now)
        local swing = self.swing
        if not swing then return end
        if not self:Mine() then
            self.swing = nil
            self.swingCatch:Hide()
            return
        end
        -- A hitch in the game doesn't move the needle: no frame advances it more than a little.
        local gap = now - (swing.stepped or now)
        if gap > 0.1 then swing.start = swing.start + gap - 0.05 end
        swing.stepped = now
        local t = now - swing.start
        if swing.phase == "up" then
            swing.needle = t / THROW.rise
            if swing.needle >= THROW.top then
                swing.needle, swing.power, swing.turned = THROW.top, THROW.top, true
                swing.phase, swing.start, swing.from = "down", now, THROW.top
            end
        else
            swing.needle = swing.from - t * self:SwingBack(swing.power)
            if swing.needle <= THROW.low then
                self:EndSwing(THROW.low)
                return
            end
        end
        self:PaintPower()
    end

    -- Hover: an unlocked aim follows the mouse; with Shift a locked one moves a
    -- tenth as far as the mouse does.
    function board:Hover()
        local x, y, where = self:CursorTable()
        self.hoverLane = nil
        if not x then
            self.lastCursor = nil
            return
        end
        if where == "table" and x < NEAR_ZONE and x > -NEAR then
            self.hoverLane = Clamp(y, R, W - R)
            self.lastCursor = nil
            return
        end
        local fine = IsShiftKeyDown and IsShiftKeyDown()
        if self.locked then
            if fine and self.lastCursor and self.aim then
                self.aim.x = Clamp(self.aim.x + (x - self.lastCursor[1]) * 0.1, START + 60, L + 40)
                self.aim.y = Clamp(self.aim.y + (y - self.lastCursor[2]) * 0.1, -20, W + 20)
            end
            self.lastCursor = { x, y }
        else
            self.aim = { x = Clamp(x, START + 60, L + 40), y = Clamp(y, -20, W + 20) }
            self.lastCursor = nil
        end
    end

    -- Sound ---------------------------------------------------------------------------
    local function Sound(name)
        if not ns.SoundsOn() or not PlaySoundFile then return end
        local ok, willPlay, handle = pcall(PlaySoundFile, SOUNDS .. name .. ".ogg", "SFX")
        return ok and willPlay and handle or nil
    end
    board.Sound = Sound

    -- The log, floats and voices --------------------------------------------------------
    function board:PaintLog()
        kit.PaintLog(self.log, self.history, LAYOUT.log.w)
    end

    function board:Log(text)
        if self.play then
            self.play.log[#self.play.log + 1] = text
            return
        end
        self.history[#self.history + 1] = text
        while #self.history > LAYOUT.log.lines do table.remove(self.history, 1) end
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
        if not ns.GameOption("shuffleboard", "actions") then return end
        self:Later(function()
            local at = LAYOUT.plate.at[seat]
            self.floatKit:Add(seat, text, color, big, at[1] + LAYOUT.plate.w / 2, at[2] + LAYOUT.plate.h + 22, GetTime())
        end)
    end

    function board:Headline(seat, text, color, at)
        if not ns.GameOption("shuffleboard", "actions") then return end
        local t = self.table
        local name = seat and t and SeatLabel(t, seat) or ""
        local seatColor = seat and t and kit.SeatColor(t, seat) or GOLD
        self:Later(function()
            local now = GetTime()
            self.floatKit:Drop("headline")
            self.floatKit:Drop("headline-name")
            if name ~= "" then self.floatKit:Add("headline-name", name, seatColor, false, WIDTH / 2, 232, now) end
            self.floatKit:Add("headline", text, color, "huge", WIDTH / 2, 272, now)
        end, at)
    end

    -- Fifteen seconds left on your throw.
    ns.Listen("TURNCLOCK", function(game)
        local seat = ns.match.MySeat()
        if game == shuffle and seat and board:IsVisible() then board:Headline(seat, "15 seconds!", { 1, 0.42, 0.36 }) end
    end)

    -- A float over a puck that counted, where it lies.
    function board:Over(x, y, text, color, at)
        if not ns.GameOption("shuffleboard", "actions") then return end
        self:Later(function()
            local sx, sy, k = Project(x, y, 0)
            self.floatKit:Add("count" .. x .. y, text, color, false, sx, sy - 34 * k, GetTime())
        end, at)
    end

    function board:Say(seat, voice, important, at)
        self:Later(function()
            if self.table then self.speaker:Say(self.table, seat, voice, important) end
        end, at)
    end

    function board:Turn(moment)
        self.turns = self.turns or {}
        self.turns[moment] = (self.turns[moment] or 0) + 1
        return self.turns[moment]
    end

    -- Playback ------------------------------------------------------------------------
    -- A throw plays from where everything was, the way it was worked out, with each
    -- hit and drop heard at its moment; pucks short of the line fade off after, and
    -- at a round's end the pucks that scored light up before the table is cleared.

    function board:Later(fn, at)
        local play = self.play
        if not play then
            fn()
        elseif at then
            play.queued = (play.queued or 0) + 1
            play.timed[#play.timed + 1] = { at, fn, play.queued }
        else
            play.atEnd[#play.atEnd + 1] = fn
        end
    end

    function board:Busy()
        return self.play ~= nil
    end

    local FADE, SCORE_HOLD = 0.4, 1.6

    function board:StartPlay(action, replay)
        self:ClearPucks()
        self.slideSound = nil
        local list = {}
        for _, h in ipairs(action.events.hits) do list[#list + 1] = { h[1] * STEP, h[4] > 200 and "clack" or "clack-soft" } end
        for _, d in ipairs(action.events.drops) do list[#list + 1] = { d[1] * STEP, "drop" } end
        table.sort(list, function(a, b) return a[1] < b[1] end)
        local frames = action.frames
        local slide = #frames * FRAME_STEPS * STEP
        self.play = { action = action, frames = frames, sounds = list, next = 1, log = {}, timed = {}, atEnd = {},
            replay = replay, slide = slide, finish = slide + FADE + (action.score and not replay and SCORE_HOLD or 0) }
        local set = self.set
        for _, p in ipairs(action.before) do
            local puck = self:Puck(p.id)
            Dress(puck, set, p.seat)
            Place(puck, p.x, p.y)
        end
        local thrown = self:Puck(action.id)
        Dress(thrown, set, action.seat)
        Place(thrown, START, action.throw.y / physics.GRID)
        self.dead = {}
        for _, id in ipairs(action.dead) do self.dead[id] = true end
        Sound("release")
        self.slideSound = Sound(slide > 2.2 and "slide" or "slide-short")
        self:Sort()
    end

    function board:StepPlay(now)
        local play = self.play
        play.start = play.start or now
        local t = now - play.start
        local frames = play.frames
        local step = t / STEP
        local i = math.floor(step / FRAME_STEPS) + 1
        local a = frames[math.min(i, #frames)]
        local b = frames[math.min(i + 1, #frames)]
        local mix = i >= #frames and 0 or (step - a.t) / math.max(1, b.t - a.t)
        for k, entry in ipairs(a) do
            local puck = self.pucks[entry[1]]
            local other = b[k]
            if puck then
                local x = entry[2] + (other[2] - entry[2]) * mix
                local y = entry[3] + (other[3] - entry[3]) * mix
                local alpha = 1
                if t > play.slide and self.dead[entry[1]] then alpha = math.max(0, 1 - (t - play.slide) / FADE) end
                Place(puck, x, y, alpha)
            end
        end
        if t > play.slide and self.slideSound and StopSound then
            pcall(StopSound, self.slideSound, 300)
            self.slideSound = nil
        end
        local played = 0
        while play.sounds[play.next] and play.sounds[play.next][1] <= t do
            if played < 3 then Sound(play.sounds[play.next][2]) end
            played = played + 1
            play.next = play.next + 1
        end
        local k = 1
        while play.timed[k] do
            local entry = play.timed[k]
            if entry[1] <= t then
                table.remove(play.timed, k)
                entry[2]()
            else
                k = k + 1
            end
        end
        self:Sort()
        if t >= play.finish then
            self:EndPlay()
            self:Paint()
            if ns.RefreshGame then ns.RefreshGame() end
        end
    end

    function board:EndPlay()
        local play = self.play
        if not play then return end
        self.play = nil
        if self.slideSound and StopSound then pcall(StopSound, self.slideSound, 200) end
        self.slideSound = nil
        table.sort(play.timed, function(a, b) return a[1] < b[1] or (a[1] == b[1] and a[3] < b[3]) end)
        for _, entry in ipairs(play.timed) do entry[2]() end
        for _, line in ipairs(play.log) do self:Log(line) end
        for _, fn in ipairs(play.atEnd) do fn() end
        for _, puck in pairs(self.pucks) do puck.mark:Hide() puck.mapRing:Hide() end
        self:ClearPucks()
    end

    function board:Replay()
        if self.play or not self.lastThrow then return false end
        self:StartPlay(self.lastThrow, true)
        self:Paint()
        return true
    end

    -- Jester stepping up: his puck goes to where he'll throw from and his line
    -- reaches down the table, then he lets go.
    function board:Preview(seat, move)
        local throw = shuffle.ParseThrow(move)
        if not throw or self.play then return end
        self.preview = { seat = seat, throw = throw, start = GetTime() }
        self:PaintAim()
    end

    -- Drawing ---------------------------------------------------------------------------

    function board:Dress()
        local deck, roomKey, set = shuffle.Resolve()
        if self.deck ~= deck then
            self.deck = deck
            parts.Art(self.surface, MEDIA .. "table-" .. deck)
            parts.Art(self.map.art, MEDIA .. "map-" .. deck)
        end
        if self.roomKey ~= roomKey then
            self.roomKey = roomKey
            self.room:Apply(roomKey)
        end
        if self.set ~= set then
            self.set = set
            for _, puck in pairs(self.pucks) do Dress(puck, set, puck.side or 1) end
            for _, bead in ipairs(self.beads.rows[1]) do bead.tinted = nil end
            for _, bead in ipairs(self.beads.rows[2]) do bead.tinted = nil end
            self.platesSet = nil
        end
    end

    local function Span(texture, x0, x1, bottom, height)
        texture:ClearAllPoints()
        texture:SetPoint("BOTTOMLEFT", x0, bottom)
        texture:SetSize(math.max(1, x1 - x0), height)
    end

    -- Lays the sweep for this mode and way, once per change: the colours stay put
    -- and a cover in the track's colour hides what isn't filled.
    local function PaintSweep(p, clutch, back)
        local key = (clutch and "clutch" or "chill") .. (back and " back" or "")
        if p.sweepKey == key then return end
        p.sweepKey = key
        local stops = parts.SweepColors()
        local zero, full = Along(0, clutch), Along(1, clutch)
        p.sweepStops, p.sweepZero, p.sweepFull = stops, zero, full
        for _, slice in ipairs(p.slices) do
            local c = slice.mid >= full and METER.warn or parts.SweepAt(stops, (slice.mid - zero) / (full - zero))
            if back then c = parts.SweepGray(c, METER.track, 0.42) end
            slice:SetColorTexture(c[1], c[2], c[3], 1)
            slice:SetShown(slice.mid >= zero)
        end
        p.release = parts.SweepGray(parts.SweepAt(stops, 0.3), METER.track, 0.62)
    end

    -- Uncovers the bar up to x; the glow (and Chill's light tip) sit at the edge.
    local function Fill(p, x, glow, tip)
        local right = 12 + TRACK_W
        p.cover:SetShown(x < right)
        Span(p.cover, x, right, BAR, BAR_H)
        p.glow:SetShown(glow)
        p.tip:SetShown(tip)
        if glow then
            local c = x >= p.sweepFull and METER.warn
                or parts.SweepAt(p.sweepStops, (x - p.sweepZero) / (p.sweepFull - p.sweepZero))
            p.glow:SetVertexColor(c[1], c[2], c[3], 0.6)
            p.glow:ClearAllPoints()
            p.glow:SetPoint("CENTER", p, "BOTTOMLEFT", x, BAR + BAR_H / 2)
        end
        if tip then Span(p.tip, math.max(12, x - 1), math.max(12, x - 1) + 2, BAR, BAR_H) end
    end

    -- The bar: Chill's power, or Clutch's needle climbing and coming back
    -- through the colours round the mark, with the reading on the bar itself.
    function board:PaintPower()
        local p = self.power
        local state = self.state
        local clutch = state and state.mode == "clutch" or false
        local mine = self:Mine()
        local swing = clutch and mine and self.swing or nil
        local back = swing ~= nil and swing.phase == "down"
        local full = Along(1, clutch)
        p.tick:SetShown(not back)
        p.tickEdge:SetShown(not back)
        Span(p.tickEdge, full - 2, full + 2, BAR - 4, BAR_H + 8)
        Span(p.tick, full - 1, full + 1, BAR - 3, BAR_H + 6)
        p.mark:SetShown(clutch)
        p.needle:SetShown(swing ~= nil)
        p.needleEdge:SetShown(swing ~= nil)
        p.notch:SetShown(back)
        p.notchEdge:SetShown(back)
        local amount, word
        if clutch then
            local zero = Along(0, true)
            Span(p.mark, zero - 1, zero + 1, BAR - 5, BAR_H + 10)
            Span(p.shade, Along(-THROW.reach, true), Along(THROW.reach, true), BAR, BAR_H)
            amount = swing and (swing.power or swing.needle)
            local needle = swing and swing.needle or 0
            local at = Along(needle, true)
            Span(p.needle, at - 1.5, at + 1.5, BAR - 4, BAR_H + 8)
            Span(p.needleEdge, at - 2.5, at + 2.5, BAR - 5, BAR_H + 10)
            local reach = back and needle or (amount or 0)
            PaintSweep(p, true, back)
            local lit = swing ~= nil and reach > 0
            Fill(p, lit and Along(Clamp(reach, 0, THROW.top), true) or 12, lit and not back, false)
            if back then
                local set = Along(swing.power, true)
                Span(p.notchEdge, set - 2.5, set + 2.5, BAR - 4, BAR_H + 8)
                Span(p.notch, set - 1.5, set + 1.5, BAR - 3, BAR_H + 6)
            end
            word = not swing and 1 or (back and 3 or 2)
        else
            amount = self.power01
            PaintSweep(p, false, false)
            local lit = amount > 0
            Fill(p, Along(Clamp(amount, 0, THROW.top)), lit, lit)
            word = 1
        end
        if mine and not self.locked then
            p.value:SetTextColor(0.86, 0.84, 0.9)
            p.value:SetText("Click the table to aim")
        else
            p.value:SetTextColor(1, 1, 1)
            p.value:SetText(mine and amount and (math.floor(Clamp(amount, 0, THROW.top) * 100 + 0.5) .. "%") or "")
        end
        local throw = self.throw
        local fill = word == 3 and p.release or METER.buttons[word]
        if throw.word ~= word then
            if throw.word and mine then throw.popped = GetTime() end
            throw.word = word
            throw:SetLabel(METER.words[word])
        end
        if throw.fillColor ~= fill then
            throw.fillColor = fill
            throw:Refresh()
        end
        throw:SetLive(mine and self.locked and true or false)
    end

    function board:PaintAim()
        dotCount, mapDotCount = 0, 0
        for _, dot in ipairs(self.dots) do dot:Hide() end
        for _, dot in ipairs(self.mapDots) do dot:Hide() end
        self.target:Hide()
        self.cross:Hide()
        self.handRing:Hide()
        HidePuck(self.hand)
        HidePuck(self.ghost)
        if self.play then return end
        local state = self.state
        local preview = self.preview
        if preview then
            local throw = preview.throw
            local y0 = throw.y / physics.GRID
            Dress(self.hand, self.set, preview.seat)
            Place(self.hand, START, y0)
            self.hand.depth = START
            local grow = math.min(1, (GetTime() - preview.start) / 0.5)
            local len = math.sqrt(throw.dx * throw.dx + throw.dy * throw.dy)
            local reach = math.min(physics.Reach(throw.speed, state.quirks), L + 20 - START) * grow
            AimLine(START, y0, START + throw.dx / len * reach, y0 + throw.dy / len * reach, { 1, 1, 1 }, 0.55, true)
            self:Sort()
            return
        end
        if not self:Mine() then
            self:Sort()
            return
        end
        Dress(self.hand, self.set, self.mine)
        Place(self.hand, START, self.lane)
        self.hand.depth = START
        local sx, sy, k = Project(START, self.lane)
        self.handRing:SetSize(2 * R * k * 1.55, 2 * R * k * 1.55 * Flatness(START))
        At(self.handRing, sx, sy)
        self.handRing:SetAlpha(0.55 + 0.3 * math.abs(math.sin(GetTime() * 3)))
        self.handRing:Show()
        if self.hoverLane and math.abs(self.hoverLane - self.lane) > 2 then
            Dress(self.ghost, self.set, self.mine)
            Place(self.ghost, START, self.hoverLane, 0.4)
            self.ghost.depth = START + 0.1
        end
        local aim = self.aim
        if aim then
            local color = self.locked and { 1, 0.95, 0.85 } or { 1, 1, 1 }
            AimLine(START, self.lane, aim.x, aim.y, color, self.locked and 0.85 or 0.4, false, true)
            local tx, ty, tk = Project(aim.x, aim.y, 0)
            self.target:SetSize(2 * R * tk * 1.25, 2 * R * tk * 1.25 * Flatness(aim.x))
            At(self.target, tx, ty)
            self.target:SetVertexColor(GOLD[1], GOLD[2], GOLD[3], self.locked and 0.95 or 0.4)
            self.target:Show()
            if aim.x + NEAR >= MAP.x0 then
                local mx, my = MapPoint(aim.x, aim.y)
                self.cross:ClearAllPoints()
                self.cross:SetPoint("CENTER", self, "TOPLEFT", mx, -my)
                self.cross:SetVertexColor(GOLD[1], GOLD[2], GOLD[3], self.locked and 1 or 0.5)
                self.cross:Show()
            end
        end
        self:Sort()
    end

    -- Beads fill most of the rod, leaving a clear gap between what's scored and what isn't.
    local function BeadLayout(race)
        local width = LAYOUT.plate.w - 24
        return math.min(BEADS.step, (width - BEADS.gap) / race), width
    end

    function board:PaintBeads(state, now, round)
        self.beadState, self.beadRound = state, round
        local beads = self.beads
        local race = state.race
        beads.title:SetText("Race to " .. race .. "  \194\183  Round " .. (round or state.round))
        local step, width = BeadLayout(race)
        local size = step * BEADS.size
        local set = SETS[self.set] or SETS.vintage
        local moving = false
        for seat = 1, 2 do
            local row = beads.rows[seat]
            local tint, glow = set.tint[seat], set.glow and set.glow[seat]
            local score = math.min(race, state.scores[seat])
            local top = self.plates[seat].top
            for i = 1, math.max(race, #row) do
                local bead = row[i]
                if i <= race then
                    if not bead then
                        bead = top:CreateTexture(nil, "ARTWORK", nil, 3)
                        Part(bead, "bead")
                        bead.shine = top:CreateTexture(nil, "ARTWORK", nil, 4)
                        Part(bead.shine, "beadShine")
                        bead.glow = top:CreateTexture(nil, "ARTWORK", nil, 2)
                        Part(bead.glow, "beadGlow")
                        bead.glow:SetBlendMode("ADD")
                        row[i] = bead
                    end
                    local scored = i <= score
                    local look = self.set .. (scored and "+" or "-")
                    if bead.tinted ~= look then
                        bead.tinted = look
                        local k = math.max(1, BEADS.lift / math.max(tint[1], tint[2], tint[3]))
                        k = k * (scored and 1 or BEADS.dim)
                        bead:SetVertexColor(tint[1] * k, tint[2] * k, tint[3] * k, scored and 1 or 0.85)
                        bead.shine:SetAlpha(scored and 1 or 0.4)
                        if glow then bead.glow:SetVertexColor(glow[1], glow[2], glow[3], 0.8) end
                    end
                    bead.glow:SetShown(scored and glow ~= nil)
                    bead:SetSize(size, size)
                    bead.shine:SetSize(size, size)
                    bead.glow:SetSize(size * 2, size * 2)
                    -- Scored beads slide left; the rest wait at the right.
                    local goal = scored and (12 + (i - 0.5) * step) or (12 + width - (race - i + 0.5) * step)
                    if not bead.at or not now then bead.at = goal end
                    if math.abs(bead.at - goal) > 0.3 then
                        bead.at = bead.at + (goal - bead.at) * 0.25
                        moving = true
                    else
                        bead.at = goal
                    end
                    for _, part in ipairs({ bead, bead.shine, bead.glow }) do
                        part:ClearAllPoints()
                        part:SetPoint("CENTER", self.plates[seat], "TOPLEFT", bead.at, -LAYOUT.plate.beads)
                    end
                    bead:Show()
                    bead.shine:Show()
                elseif bead then
                    bead:Hide()
                    bead.shine:Hide()
                    bead.glow:Hide()
                end
            end
        end
        self.beadsMoving = moving
    end

    function board:PaintPlates(state, t)
        local set = SETS[self.set] or SETS.vintage
        for seat, plate in ipairs(self.plates) do
            plate:Fresh(self.set)
            plate:SetPlayer(SeatLabel(t, seat, true), kit.SeatColor(t, seat))
            -- The cap marks who throws first this round; the other player holds the hammer.
            local side = Hex({ 0.86, 0.84, 0.9 }) .. set.sides[seat] .. "|r"
            plate.detail:SetText(state.hammer == seat and not state.result and (side .. "  \194\183  Hammer") or side)
            plate:SetTag(tostring(state.scores[seat]), { 0.2, 0.17, 0.26 })
            plate.crown:SetShown(3 - state.hammer == seat and not state.result)
            plate.turn:SetShown(state.turn == seat and not state.result)
            local left = 4 - state.thrown[seat]
            for k, mini in ipairs(plate.minis) do
                if self.platesSet ~= self.set then shuffle.Icon(mini, self.set, seat) end
                mini:SetShown(k <= left)
                mini.empty:SetShown(k > left)
            end
        end
        self.platesSet = self.set
    end

    function board:PaintTable(state)
        if self.play then return end
        local seen = {}
        for _, p in ipairs(state.pucks) do
            seen[p.id] = true
            local puck = self:Puck(p.id)
            Dress(puck, self.set, p.seat)
            Place(puck, p.x, p.y)
        end
        for id, puck in pairs(self.pucks) do
            if not seen[id] then
                HidePuck(puck)
                self.spare[#self.spare + 1] = puck
                self.pucks[id] = nil
            end
        end
    end

    function board:Paint()
        local state = self.state
        if not state then return end
        self:Dress()
        if not self.play then
            self:PaintPlates(state, self.table)
            self:PaintBeads(state, GetTime())
            self:PaintTable(state)
        end
        local mine = self:Mine()
        for _, input in ipairs(self.inputs) do
            input:EnableMouse(mine)
            if input.EnableMouseWheel then input:EnableMouseWheel(mine) end
        end
        if not mine then
            self.dragging, self.hoverLane, self.lastCursor = false, nil, nil
            if self.swing then
                self.swing = nil
                self.swingCatch:Hide()
            end
        end
        self.replay:SetShown(self.lastThrow ~= nil and not self.play)
        self.throw:SetShown(state.result == nil)
        self:PaintPower()
        self:PaintAim()
    end

    board:SetScript("OnUpdate", function(self, elapsed)
        local now = GetTime()
        if self.play then self:StepPlay(now) end
        self.floatKit:Step(now, elapsed)
        if self.swing then self:StepSwing(now) end
        if self.beadsMoving and self.beadState then self:PaintBeads(self.beadState, now, self.beadRound) end
        local p, throw = self.power, self.throw
        local want = self.swing and self.swing.phase == "down" and 1 or 0
        if p.shadeAlpha ~= want then
            local step = (elapsed or 0) / THROW.fade
            p.shadeAlpha = want > p.shadeAlpha and math.min(want, p.shadeAlpha + step) or math.max(want, p.shadeAlpha - step)
            p.shade:SetAlpha(p.shadeAlpha)
            p.shade:SetShown(p.shadeAlpha > 0)
        end
        -- Throw breathes while it waits on you and pops when its word changes.
        if throw:IsEnabled() and not throw.hover then
            local c = throw.fillColor
            throw.glow:SetColor(math.min(1, c[1] * 2 + 0.2), math.min(1, c[2] * 2 + 0.2), math.min(1, c[3] * 2 + 0.2),
                0.12 + 0.1 * (1 + math.sin(now * 3.2)))
        end
        if throw.popped then
            local t = (now - throw.popped) / 0.18
            local grow = t < 1 and 1 + 0.08 * math.sin(t * math.pi) or 1
            throw:SetSize(LAYOUT.throw.w * grow, LAYOUT.throw.h * grow)
            if t >= 1 then throw.popped = nil end
        end
        if self.state and not self.play then
            if self:Mine() then
                if self.dragging then
                    if IsMouseButtonDown and not IsMouseButtonDown("LeftButton") then
                        self.dragging = false
                    else
                        local bx = self:CursorIn(self.power)
                        if bx then self:SetPower((bx - 12) / TRACK_W * THROW.top) end
                    end
                end
                if self:IsMouseOver() and not self.swing then self:Hover() end
                self:PaintAim()
            elseif self.preview then
                self:PaintAim()
            end
        end
        local pulse = 0.55 + 0.45 * math.abs(math.sin(now * 3))
        local start, limit
        if shuffle.TurnClock then start, limit = shuffle.TurnClock() end
        for seat, plate in ipairs(self.plates) do
            if plate.turn:IsShown() then plate.turn:SetAlpha(pulse) end
            local on = self.state and self.state.turn == seat and not self.state.result
            plate:SetClock(on and start and math.max(0, limit - (now - start)) or nil, limit)
        end
    end)

    -- What happened in a throw, said and shown --------------------------------------
    local ZONE_WORDS = { [1] = "in the 1", [2] = "in the 2", [3] = "in the 3" }

    function board:Tell(action, state)
        local t = self.table
        local seat, other = action.seat, 3 - action.seat
        local who = Named(t, seat)
        local me = Mine(t, seat)
        local mine
        for _, p in ipairs(state.pucks) do
            if p.id == action.id then mine = p end
        end
        if action.score then
            for _, p in ipairs(action.frames[#action.frames]) do
                if p[1] == action.id then mine = { x = p[2], y = p[3], down = p[4] } end
            end
        end
        local dead = false
        for _, id in ipairs(action.dead) do if id == action.id then dead = true end end
        local line
        local knocked = #action.knocked
        if action.off then
            line = who .. (action.off == "end" and " slid one off the end" or " slid one into the gutter")
        elseif mine and not dead then
            local worth = shuffle.Worth(mine.x)
            if worth == 4 then
                line = who .. (me and " hang one off the end" or " hangs one off the end")
            else
                line = who .. (me and " put one " or " puts one ") .. (ZONE_WORDS[worth] or "on the table")
            end
        else
            line = who .. " came up short"
        end
        if knocked > 0 then
            local words = knocked == 1 and "one of " or (knocked == 2 and "two of " or "three of ")
            line = line .. ", knocking " .. words .. (Mine(t, other) and "yours" or (SeatLabel(t, other) .. "'s")) .. " off"
        end
        self:Log(line)
        local shout = shuffle.Shout(action)
        local at = self.play and self.play.slide or nil
        if shout then
            self:Headline(seat, shout, GOLD, at)
            if knocked > 0 then
                ns.chatter.Moment(t, "shuffle_knock", seat, knocked >= 2 and 2 or 1)
                if self:Turn("knock") % 2 == 0 then
                    self:Say(other, "sigh", false, at)
                else
                    self:Say(seat, "cheer", false, at)
                end
            else
                ns.chatter.Moment(t, "shuffle_hanger", seat, 1)
                self:Say(seat, "cheer", false, at)
            end
        elseif action.off then
            ns.chatter.Moment(t, "shuffle_off", seat, 1)
            if self:Turn("off") % 3 == 0 then self:Say(seat, "sigh", false, at) end
        end
        local score = action.score
        if score then
            local hold = (self.play and self.play.slide or 0) + FADE
            local winner = score.scorer
            if winner then
                local last = action.frames[#action.frames]
                for _, c in ipairs(score.counted) do
                    for _, p in ipairs(last) do
                        if p[1] == c.id then
                            self:Over(p[2], p[3], "+" .. c.worth, GOLD, hold)
                            self:Later(function()
                                local puck = self.pucks[c.id]
                                if puck then puck.mark:Show() puck.mapRing:Show() end
                            end, hold)
                        end
                    end
                end
                local text = state.result and "Wins the game!" or ("Scores " .. score.points .. "!")
                self:Headline(winner, text, GOLD, hold + 0.1)
                self:Log(Named(t, winner) .. (Mine(t, winner) and " score " or " scores ") .. score.points
                    .. " in round " .. action.round)
                self:Later(function()
                    Sound("bead")
                    self:PaintBeads(state, GetTime(), action.round)
                    for s, plate in ipairs(self.plates) do plate:SetTag(tostring(state.scores[s]), { 0.2, 0.17, 0.26 }) end
                end, hold + 0.3)
                if state.result then
                    if winner ~= seat or Mine(t, 3 - winner) then self:Say(3 - winner, "cry", true, hold) end
                    self:Say(winner, "thank", true, hold + 0.2)
                else
                    if score.points >= 3 then ns.chatter.Moment(t, "shuffle_round", winner, 2) end
                    self:Say(winner, "cheer", true, hold + 0.2)
                end
            else
                self:Headline(nil, "No score", { 0.86, 0.84, 0.9 }, hold + 0.1)
                self:Log("Round " .. action.round .. ": no score")
            end
        end
    end

    function board:Update(state, mine, canPlay, result)
        local match = ns.match.Current()
        self.table = match and T.Get(match.tableId)
        local first = self.matchKey ~= state.key
        self.state, self.mine, self.canPlay, self.result = state, mine, canPlay, result
        self.matchKey = state.key
        if first then
            self.history = {}
            self:PaintLog()
            self:EndPlay()
            self.preview = nil
            self.lastThrow = state.action and state.action.kind == "throw" and state.action or nil
            self.lane, self.aim, self.locked = W / 2, nil, false
            for _, row in ipairs(self.beads.rows) do
                for _, bead in ipairs(row) do bead.at = nil end
            end
        end
        local action = state.action
        if action and action ~= self.lastAction and not first and action.kind == "throw" then
            self.preview = nil
            self:EndPlay()
            self:Dress()
            self:StartPlay(action)
            self.lastThrow = action
            self:Tell(action, state)
        end
        self.lastAction = action
        self:Paint()
    end

    shuffle.onPreview = function(_, seat, move) board:Preview(seat, move) end
    parts.OnRepaint(function()
        board.power.sweepKey = nil
        board:Paint()
    end)
    return board
end
