local _, ns = ...
local style, parts = ns.style, ns.parts

-- Playing cards, chips and the card table, shared by every card game. Each
-- card is put together from white parts tinted by its deck's colours, so five
-- decks cost one set of art. art/make_cards_preview.py builds cards the same
-- way, to check the art outside the game.
local cards = {}
ns.cards = cards

local MEDIA = style.MEDIA .. "cards\\"
local CARD_V = 180 / 256
-- Every card picture leaves a few empty texels round the card, and is drawn that
-- much bigger. A tilted texture's own edge isn't smoothed by the game, but its
-- contents are, so the card's edge has to fall inside the picture.
local MARGIN = 4
local GROW_X, GROW_Y = (128 + 2 * MARGIN) / 128, (180 + 2 * MARGIN) / 180
local FACE = { (64 - MARGIN) / 256, (192 + MARGIN) / 256, (38 - MARGIN) / 256, (218 + MARGIN) / 256 }
cards.BACK_COORDS = { 64 / 256, 192 / 256, 38 / 256, 218 / 256 }

local function RGB(r, g, b)
    return { r / 255, g / 255, b / 255 }
end

local DECKS = {
    classic = { name = "Classic", face = RGB(246, 240, 226), red = RGB(186, 28, 40), black = RGB(26, 26, 32),
        trim = RGB(176, 138, 60), steel = RGB(206, 208, 216), rail = RGB(150, 92, 52), line = RGB(196, 150, 70),
        stitch = RGB(226, 204, 166), stud = RGB(220, 176, 92), shine = 0.4, felt = "felt-green",
        room = "cardroom", print = RGB(232, 226, 170) },
    mali = { name = "Mali", face = RGB(38, 26, 56), red = RGB(236, 92, 196), black = RGB(214, 200, 246),
        trim = RGB(160, 110, 230), steel = RGB(196, 188, 222), glow = RGB(200, 90, 240), rail = RGB(40, 36, 46),
        line = RGB(170, 90, 230), stitch = RGB(176, 118, 236), stud = RGB(204, 198, 220), shine = 0.38,
        felt = "felt-violet", room = "lounge", print = RGB(215, 190, 255) },
    tavern = { name = "Tavern", face = RGB(232, 212, 172), red = RGB(150, 40, 28), black = RGB(52, 36, 26),
        trim = RGB(190, 140, 60), steel = RGB(200, 196, 188), rail = RGB(176, 122, 74), line = RGB(200, 150, 70),
        stitch = RGB(242, 222, 182), stud = RGB(196, 136, 80), shine = 0.35, felt = "goblin",
        room = "tavern", print = RGB(255, 225, 170) },
    fel = { name = "Fel", face = RGB(22, 32, 20), red = RGB(140, 236, 70), black = RGB(222, 228, 200),
        trim = RGB(110, 200, 60), steel = RGB(196, 206, 190), glow = RGB(120, 240, 60), rail = RGB(58, 62, 52),
        line = RGB(110, 220, 60), stitch = RGB(140, 226, 96), stud = RGB(138, 146, 150), shine = 0.45,
        felt = "felstone", room = "felden", print = RGB(170, 240, 130) },
    frost = { name = "Frost", face = RGB(236, 244, 250), red = RGB(176, 34, 76), black = RGB(28, 46, 84),
        trim = RGB(110, 170, 220), steel = RGB(200, 214, 230), rail = RGB(176, 196, 214), line = RGB(230, 240, 250),
        stitch = RGB(244, 250, 255), stud = RGB(228, 234, 244), shine = 0.3, felt = "ice",
        room = "terrace", print = RGB(230, 240, 255) },
}
local ORDER = { "classic", "mali", "tavern", "fel", "frost" }

function cards.Deck(key)
    return DECKS[key] or DECKS.classic
end

function cards.DeckChoices()
    local list = {}
    for _, key in ipairs(ORDER) do list[#list + 1] = { key, DECKS[key].name } end
    return list
end

-- Cards ------------------------------------------------------------------------
-- A card is its face plus up to five layers that each cover the whole card,
-- every one tinted by the deck. The layers come from two atlases in the order
-- art/make_cards.py packs them: the number cards, the aces, the picture cards
-- in each suit, then the ace's ring, the picture panel, trim and steel for the
-- jack, queen and king, the joker's cap and bells, and the word JOKER.

local SUIT_INDEX = { c = 0, d = 1, h = 2, s = 3 }
local COURT_INDEX = { J = 0, Q = 1, K = 2 }
local SLOT_W, SLOT_H, PAD_X, PAD_Y, PER_ROW, PER_ATLAS = 146, 204, 9, 12, 7, 35
local GLOW_W, GLOW_H, GPAD_X, GPAD_Y, GPER_ROW = 73, 102, 4, 6, 14
local RING, PANEL, TRIM, STEEL, CAP, WORD = 52, 53, 54, 57, 60, 64
local LAYERS = 5

local function Slot(texture, index)
    local atlas = index < PER_ATLAS and "a" or "b"
    local j = index % PER_ATLAS
    local x, y = (j % PER_ROW) * SLOT_W + PAD_X, math.floor(j / PER_ROW) * SLOT_H + PAD_Y
    parts.Art(texture, MEDIA .. "layers-" .. atlas)
    texture:SetTexCoord((x - MARGIN) / 1024, (x + 128 + MARGIN) / 1024, (y - MARGIN) / 1024, (y + 180 + MARGIN) / 1024)
end

local function GlowSlot(texture, index)
    local x = (index % GPER_ROW) * GLOW_W + GPAD_X
    local y = math.floor(index / GPER_ROW) * GLOW_H + GPAD_Y
    local m = MARGIN / 2
    texture:SetTexCoord((x - m) / 1024, (x + 64 + m) / 1024, (y - m) / 512, (y + 90 + m) / 512)
end

local function Tint(texture, color, alpha)
    texture:SetVertexColor(color[1], color[2], color[3], alpha or 1)
end

-- Whether this client turns a texture as a whole. Some clients rotate by
-- rewriting the texture coordinates instead, which would spoil an atlas.
local tilts
function cards.CanTilt()
    if tilts == nil then
        tilts = false
        local probe = UIParent:CreateTexture(nil, "BACKGROUND")
        if probe.SetRotation and probe.GetTexCoord then
            probe:SetTexCoord(0.1, 0.2, 0.3, 0.4)
            local ok = pcall(probe.SetRotation, probe, 0.3)
            local c = { pcall(probe.GetTexCoord, probe) }
            local want = { 0.1, 0.3, 0.1, 0.4, 0.2, 0.3, 0.2, 0.4 }
            tilts = ok and c[1] == true
            for i, v in ipairs(want) do
                if type(c[i + 1]) ~= "number" or math.abs(c[i + 1] - v) > 0.001 then tilts = false end
            end
            pcall(probe.SetRotation, probe, 0)
        end
        probe:Hide()
    end
    return tilts
end

-- A card of a set width. card:SetCard("Ah", "mali") shows a face, "BJ" and
-- "LJ" the big and little jokers; card:SetCard(nil, deck) shows the back.
function cards.New(parent, width)
    local card = CreateFrame("Frame", nil, parent)
    local w, h = width, width * 180 / 128
    card:SetSize(w, h)
    card.w, card.h, card.squeeze, card.tilt = w, h, 1, 0

    local function Texture(layer, sub, path)
        local texture = card:CreateTexture(nil, layer, nil, sub)
        if path then parts.Art(texture, MEDIA .. path) end
        return texture
    end

    card.halo = Texture("BACKGROUND", 0, "card-halo")
    card.halo:SetTexCoord(0, 1, 0, CARD_V)
    card.halo:Hide()
    card.shadow = Texture("BACKGROUND", 1, "card-shadow")
    card.shadow:SetTexCoord(0, 1, 0, CARD_V)
    card.face = Texture("BORDER", 0, "face")
    card.face:SetTexCoord(FACE[1], FACE[2], FACE[3], FACE[4])
    card.glow = Texture("ARTWORK", -1, "glow")
    card.glow:SetBlendMode("ADD")
    card.layers = {}
    for i = 1, LAYERS do card.layers[i] = Texture("ARTWORK", i) end
    card.back = Texture("OVERLAY", 0)
    card.back:SetTexCoord(FACE[1], FACE[2], FACE[3], FACE[4])
    card.shade = Texture("OVERLAY", 1, "face")
    card.shade:SetTexCoord(FACE[1], FACE[2], FACE[3], FACE[4])
    card.shade:SetVertexColor(0, 0, 0, 0)
    card.all = { card.halo, card.shadow, card.face, card.glow, card.back, card.shade }
    for _, texture in ipairs(card.layers) do card.all[#card.all + 1] = texture end

    local function Use(i, index, color)
        local texture = card.layers[i]
        Slot(texture, index)
        Tint(texture, color)
        texture:Show()
    end

    function card:SetCard(code, deckKey)
        local deck = cards.Deck(deckKey)
        self.code, self.deckKey = code, deckKey
        for _, texture in ipairs(self.layers) do texture:Hide() end
        self.glow:Hide()
        Tint(self.face, deck.face)
        parts.Art(self.back, MEDIA .. "back-" .. (DECKS[deckKey] and deckKey or "classic"))
        self.down = code == nil
        if code == "BJ" or code == "LJ" then
            local big = code == "BJ"
            local tints = big and { deck.red, deck.trim, deck.black, deck.trim }
                or { deck.black, deck.black, deck.black, deck.trim }
            for i = 1, 4 do Use(i, CAP + i - 1, tints[i]) end
            Use(5, WORD, big and deck.red or deck.black)
        elseif code then
            local rank, suit = code:sub(1, 1), SUIT_INDEX[code:sub(2, 2)]
            local color = (suit == 1 or suit == 2) and deck.red or deck.black
            local glow
            if COURT_INDEX[rank] then
                local k = COURT_INDEX[rank]
                local f = deck.face
                local lift = f[1] + f[2] + f[3] < 300 / 255 and 16 / 255 or 0
                Use(1, PANEL, { f[1] * 0.92 + lift, f[2] * 0.92 + lift, f[3] * 0.92 + lift })
                Use(2, TRIM + k, deck.trim)
                Use(3, 40 + k * 4 + suit, color)
                Use(4, STEEL + k, deck.steel)
            elseif rank == "A" then
                Use(1, RING, deck.trim)
                Use(2, 36 + suit, color)
                glow = 36 + suit
            else
                local n = rank == "T" and 10 or tonumber(rank)
                glow = (n - 2) * 4 + suit
                Use(1, glow, color)
            end
            if glow and deck.glow then
                GlowSlot(self.glow, glow)
                Tint(self.glow, deck.glow, 0.6)
                self.glow:Show()
            end
        end
        self:Squeeze(self.squeeze)
        self:Show()
    end

    -- Squeezing to zero and back, swapping sides halfway, turns a card over.
    function card:Squeeze(amount, showBack)
        self.squeeze = amount
        local sw = math.max(0.01, w * amount)
        for _, texture in ipairs(self.all) do
            texture:ClearAllPoints()
            texture:SetPoint("CENTER", self, "CENTER", 0, 0)
            texture:SetSize(sw * GROW_X, h * GROW_Y)
        end
        self.halo:SetSize(sw * 1.16 + 0.01, h * 1.12)
        self.shadow:SetSize(sw * 1.1 + 0.01, h * 1.08)
        self.shadow:SetPoint("CENTER", self, "CENTER", 2, -3)
        local back = showBack
        if back == nil then back = self.down end
        self.back:SetShown(back and true or false)
        self.face:SetShown(not back)
        for _, texture in ipairs(self.layers) do
            if back then texture:SetAlpha(0) else texture:SetAlpha(1) end
        end
        self.glow:SetAlpha(back and 0 or 1)
    end

    -- Tilts the whole card, when the client can turn textures as a whole.
    function card:SetTilt(angle)
        angle = cards.CanTilt() and angle or 0
        if angle == self.tilt then return end
        self.tilt = angle
        for _, texture in ipairs(self.all) do
            texture:SetRotation(angle)
            -- Snapping each corner to the pixel grid makes a tilted edge step.
            if texture.SetSnapToPixelGrid then texture:SetSnapToPixelGrid(angle == 0) end
            if texture.SetTexelSnappingBias then texture:SetTexelSnappingBias(angle == 0 and 0.5 or 0) end
        end
    end

    -- Darkened rather than faded, so the table doesn't show through.
    function card:SetDim(amount)
        self.shade:SetVertexColor(0, 0, 0, amount or 0)
    end

    function card:SetHalo(color)
        self.halo:SetShown(color ~= nil)
        if color then self.halo:SetVertexColor(color[1], color[2], color[3], 0.95) end
    end

    card:Hide()
    return card
end

-- Rounded panels -----------------------------------------------------------------
-- A white rounded square cut into nine, so the corners keep their shape at any size.

local NINE = {
    { "TOPLEFT", 0, 0.25, 0, 0.25 }, { "TOP", 0.25, 0.75, 0, 0.25 }, { "TOPRIGHT", 0.75, 1, 0, 0.25 },
    { "LEFT", 0, 0.25, 0.25, 0.75 }, { "CENTER", 0.25, 0.75, 0.25, 0.75 }, { "RIGHT", 0.75, 1, 0.25, 0.75 },
    { "BOTTOMLEFT", 0, 0.25, 0.75, 1 }, { "BOTTOM", 0.25, 0.75, 0.75, 1 }, { "BOTTOMRIGHT", 0.75, 1, 0.75, 1 },
}

-- Out spreads it past the frame's edges: { left, top, right, bottom }, for shadows.
function cards.Rounded(frame, path, corner, layer, sub, out)
    local box = { pieces = {} }
    local l, t, r, b = 0, 0, 0, 0
    if out then l, t, r, b = out[1], out[2], out[3], out[4] end
    for i, piece in ipairs(NINE) do
        local texture = frame:CreateTexture(nil, layer or "BACKGROUND", nil, sub or 0)
        parts.Art(texture, MEDIA .. path)
        texture:SetTexCoord(piece[2], piece[3], piece[4], piece[5])
        local point = piece[1]
        local left, right = point:find("LEFT"), point:find("RIGHT")
        local top, bottom = point:find("TOP"), point:find("BOTTOM")
        local dx = left and -l or (right and r or 0)
        local dy = top and t or (bottom and -b or 0)
        if (left or right) and (top or bottom) then
            texture:SetSize(corner, corner)
            texture:SetPoint(point, frame, point, dx, dy)
        elseif left or right then
            texture:SetWidth(corner)
            texture:SetPoint("TOP" .. point, frame, "TOP" .. point, dx, t - corner)
            texture:SetPoint("BOTTOM" .. point, frame, "BOTTOM" .. point, dx, corner - b)
        elseif top or bottom then
            texture:SetHeight(corner)
            texture:SetPoint(point .. "LEFT", frame, point .. "LEFT", corner - l, dy)
            texture:SetPoint(point .. "RIGHT", frame, point .. "RIGHT", r - corner, dy)
        else
            texture:SetPoint("TOPLEFT", frame, "TOPLEFT", corner - l, t - corner)
            texture:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", r - corner, corner - b)
        end
        box.pieces[i] = texture
    end
    function box:SetColor(r, g, b, a)
        for _, texture in ipairs(self.pieces) do texture:SetVertexColor(r, g, b, a or 1) end
    end
    function box:SetShown(shown)
        for _, texture in ipairs(self.pieces) do texture:SetShown(shown) end
    end
    function box:SetAlpha(alpha)
        for _, texture in ipairs(self.pieces) do texture:SetAlpha(alpha) end
    end
    return box
end

-- Lettering ------------------------------------------------------------------------
-- Card tables have their own type, a bold rounded face, kept apart from the
-- Style Kit's font settings so the table always lines up the same.

cards.FONT = style.MEDIA .. "fonts\\Poppins-Bold.ttf"

-- The game loads a font file the first time something asks for it, and a line
-- drawn before then can stay blank until its words change. Asking at load
-- time has Poppins ready before any table opens.
do
    local warm = UIParent:CreateFontString(nil, "BACKGROUND")
    warm:SetFont(cards.FONT, 12, "")
    warm:SetText("0123456789,")
    warm:SetAlpha(0)
end

-- Sets every line of text under a frame again, so the game draws each afresh.
function cards.Redraw(object)
    if object:GetObjectType() == "FontString" then
        local text = object:GetText()
        if text and text ~= "" then
            object:SetText("")
            object:SetText(text)
        end
        return
    end
    for _, region in ipairs({ object:GetRegions() }) do
        if region:GetObjectType() == "FontString" then cards.Redraw(region) end
    end
    for _, child in ipairs({ object:GetChildren() }) do cards.Redraw(child) end
end

function cards.Text(parent, size, outline, layer)
    local text = parent:CreateFontString(nil, layer or "OVERLAY")
    text:SetShadowColor(0, 0, 0, outline and 0.9 or 0.6)
    text:SetShadowOffset(1, -1)
    cards.Letter(text, size, outline)
    return text
end

-- Poppins draws its capitals from a tenth of its size below the top of the
-- line; this places a line by where its capitals start, measured in game.
function cards.CapTop(text, point, x, capTop)
    text:ClearAllPoints()
    text:SetPoint(point, x, -(capTop - math.floor(text.cardSize * 0.1 + 0.5)))
end

-- A Poppins capital's ink sits a little above the middle of its line, and a
-- few lean to one side of their width. These nudges, measured from the font in
-- em, put a single letter dead centre on whatever it's anchored to.
local LETTER_NUDGE = { B = -0.013, D = -0.014, F = -0.017, J = 0.025, K = -0.021, L = -0.021, P = -0.018,
    R = -0.011 }

function cards.CenterLetter(text, target, letter)
    local size = text.cardSize or 14
    text:ClearAllPoints()
    text:SetPoint("CENTER", target, "CENTER", (LETTER_NUDGE[letter] or 0) * size, -0.05 * size)
end

function cards.Letter(text, size, outline)
    if text.cardSize == size and text.cardOutline == outline then return end
    text.cardSize, text.cardOutline = size, outline
    if not text:SetFont(cards.FONT, size, outline and "OUTLINE" or "") then
        text:SetFontObject(GameFontHighlight)
    end
end

-- Chips ------------------------------------------------------------------------

cards.DENOMS = { 1, 5, 25, 100, 500 }
local CHIP_W, CHIP_H = 60 / 512, 41 / 64
local CLUSTER = { { -0.5, 1 }, { 0.5, 1 }, { -1, 0 }, { 0, 0 }, { 1, 0 } }

-- An amount as columns of chips, biggest first: { denomination index, count }.
function cards.Columns(amount, high, most)
    local columns = {}
    amount = math.max(0, math.floor(amount or 0))
    for i = #cards.DENOMS, 1, -1 do
        local n = math.floor(amount / cards.DENOMS[i])
        amount = amount - n * cards.DENOMS[i]
        while n > 0 and #columns < most do
            columns[#columns + 1] = { i, math.min(n, high) }
            n = n - high
        end
    end
    return columns
end

-- Chips piled at a point: "cluster" huddles them in two rows the way players
-- keep their stacks, "row" lines them up for a bet, "left" lines them up from
-- the left edge for the pot.
function cards.Pile(parent)
    local pile = CreateFrame("Frame", nil, parent)
    pile:SetSize(1, 1)
    pile.chips = {}

    local function Chip(i)
        local chip = pile.chips[i]
        if not chip then
            chip = pile:CreateTexture(nil, "ARTWORK")
            pile.chips[i] = chip
        end
        return chip
    end

    function pile:Set(amount, deckKey, size, kind, alpha)
        local key = table.concat({ amount or 0, deckKey or "", size, kind, alpha or 1 }, ":")
        if key == self.key then return end
        self.key, self.amount = key, amount or 0
        local high = kind == "row" and 6 or 8
        local columns = cards.Columns(amount, high, kind == "left" and 3 or 5)
        local chipH, step = size * 41 / 60, size * 0.12
        local path = MEDIA .. "chips-" .. (DECKS[deckKey] and deckKey or "classic")
        local used = 0
        for c, column in ipairs(columns) do
            local x, y, row = 0, 0, 0
            if kind == "cluster" then
                local spot = CLUSTER[c]
                x, y = spot[1] * size * 0.98, spot[2] * size * 0.4
                row = spot[2] > 0 and -8 or 0
            elseif kind == "row" then
                x = (c - (#columns + 1) / 2) * size * 1.1
            else
                x = (c - 1) * size * 1.1 + size / 2
                row = -8
            end
            for k = 1, column[2] do
                used = used + 1
                local chip = Chip(used)
                parts.Art(chip, path)
                local cell = (column[1] - 1) * 64 / 512
                chip:SetTexCoord(cell + 2 / 512, cell + 2 / 512 + CHIP_W, 21 / 64, 21 / 64 + CHIP_H)
                chip:SetDrawLayer("ARTWORK", math.min(7, row + k - 1))
                chip:SetSize(size, chipH)
                chip:ClearAllPoints()
                chip:SetPoint("CENTER", self, "CENTER", x, y + (k - 1) * step)
                chip:SetVertexColor(1, 1, 1, alpha or 1)
                chip:Show()
            end
        end
        for i = used + 1, #self.chips do self.chips[i]:Hide() end
    end

    return pile
end

-- The table --------------------------------------------------------------------

-- The rail art is one corner of a 1024 by 512 table; these are its sizes there.
cards.RAIL_OUTER, cards.RAIL_INNER = { 500 / 1024, 244 / 512 }, { 452 / 1024, 200 / 512 }
local QUARTERS = {
    { "TOPLEFT", 0, 1, 0, 1 }, { "TOPRIGHT", 1, 0, 0, 1 }, { "BOTTOMLEFT", 0, 1, 1, 0 }, { "BOTTOMRIGHT", 1, 0, 1, 0 },
}
local STUDS = 24
local SHADOW_GROW = 1.12
-- Where the felt print sits, in the units art/make_rooms.py draws the felt in.
local PRINT = { 70, 34, 592, 148 }

local canMask
function cards.CanMask()
    if canMask == nil then
        local ok, mask = pcall(function() return UIParent:CreateMaskTexture() end)
        local texture = UIParent:CreateTexture()
        canMask = ok and mask ~= nil and type(texture.AddMaskTexture) == "function"
        texture:Hide()
        if ok and mask and mask.Hide then mask:Hide() end
    end
    return canMask
end

-- An oval card table: the felt, the padded rail with its studs, and the room
-- around it painted over the felt's corners.
function cards.Table(parent, width, height)
    local tbl = CreateFrame("Frame", nil, parent)
    tbl:SetSize(width, height)
    tbl.felt = tbl:CreateTexture(nil, "BACKGROUND", nil, -6)
    tbl.felt:SetAllPoints()
    -- With a room behind the table, an oval mask trims the felt's corners;
    -- without one, the surround paints them over in the window's colour.
    if cards.CanMask() then
        tbl.mask = tbl:CreateMaskTexture()
        tbl.mask:SetTexture(MEDIA .. "room-mask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        tbl.mask:SetAllPoints(tbl.felt)
        tbl.felt:AddMaskTexture(tbl.mask)
    end
    tbl.print = tbl:CreateTexture(nil, "BACKGROUND", nil, -5)
    tbl.print:SetSize(width * PRINT[3] / 732, height * PRINT[4] / 430)
    tbl.print:SetPoint("TOPLEFT", tbl, "TOPLEFT", width * PRINT[1] / 732, -height * PRINT[2] / 430)
    parts.Art(tbl.print, MEDIA .. "room-print")
    tbl.shade = CreateFrame("Frame", nil, tbl)
    tbl.shade:SetSize(width * SHADOW_GROW, height * SHADOW_GROW)
    tbl.shade:SetPoint("CENTER", tbl, "CENTER", 0, -8)
    tbl.surround, tbl.rail, tbl.trim, tbl.shadow, tbl.shine, tbl.stitch = {}, {}, {}, {}, {}, {}
    for i, quarter in ipairs(QUARTERS) do
        local surround = tbl:CreateTexture(nil, "BACKGROUND", nil, -4)
        local shadow = tbl:CreateTexture(nil, "BACKGROUND", nil, -3)
        local trim = tbl:CreateTexture(nil, "BACKGROUND", nil, -2)
        local rail = tbl:CreateTexture(nil, "BORDER", nil, 0)
        local shine = tbl:CreateTexture(nil, "BORDER", nil, 1)
        shine:SetBlendMode("ADD")
        local stitch = tbl:CreateTexture(nil, "BORDER", nil, 2)
        for _, texture in ipairs({ surround, trim, rail, shadow, shine, stitch }) do
            local within = texture == shadow and tbl.shade or tbl
            texture:SetSize(within == tbl and width / 2 or width * SHADOW_GROW / 2,
                within == tbl and height / 2 or height * SHADOW_GROW / 2)
            texture:SetPoint(quarter[1], within, quarter[1], 0, 0)
            texture:SetTexCoord(quarter[2], quarter[3], quarter[4], quarter[5])
        end
        parts.Art(surround, MEDIA .. "surround")
        parts.Art(shadow, MEDIA .. "shadow")
        parts.Art(trim, MEDIA .. "trim")
        parts.Art(rail, MEDIA .. "rail")
        parts.Art(shine, MEDIA .. "rail-shine")
        parts.Art(stitch, MEDIA .. "rail-stitch")
        tbl.surround[i], tbl.rail[i], tbl.trim[i], tbl.shadow[i] = surround, rail, trim, shadow
        tbl.shine[i], tbl.stitch[i] = shine, stitch
    end
    tbl.studs = {}
    local rx = width / 2 * 476 / 512
    local ry = height / 2 * 222 / 256
    for i = 1, STUDS do
        local stud = tbl:CreateTexture(nil, "BORDER", nil, 3)
        local a = (i - 0.5) / STUDS * math.pi * 2
        stud:SetSize(8, 8)
        stud:SetPoint("CENTER", tbl, "CENTER", math.cos(a) * rx, math.sin(a) * ry)
        parts.Art(stud, MEDIA .. "stud")
        tbl.studs[i] = stud
    end

    function tbl:Apply(deckKey, surface, open)
        local deck = cards.Deck(deckKey)
        local room = style.Color("background")
        local masked = open and self.mask ~= nil
        for i = 1, 4 do
            self.surround[i]:SetShown(not masked)
            self.surround[i]:SetVertexColor(room[1], room[2], room[3], 1)
            Tint(self.rail[i], deck.rail)
            self.shine[i]:SetVertexColor(1, 1, 1, deck.shine)
            Tint(self.stitch[i], deck.stitch)
            Tint(self.trim[i], deck.line)
        end
        for _, stud in ipairs(self.studs) do Tint(stud, deck.stud) end
        self.print:SetVertexColor(deck.print[1], deck.print[2], deck.print[3], 0.2)
        local key = surface ~= "deck" and surface or deck.felt
        ns.SurfacePaint(self.felt, key, width, height, key:find("^felt") ~= nil)
    end

    return tbl
end

-- Words that glide ---------------------------------------------------------------

-- The game draws text on whole pixels, so slow-moving words step a pixel at a
-- time. These words are made of letter pictures, which can sit between pixels.
-- SetText answers false for a size or a letter the sheets don't have.
local function Letters(text)
    local list = {}
    for ch in text:gmatch("[%z\1-\127\194-\244][\128-\191]*") do list[#list + 1] = ch end
    return list
end

function cards.Glide(parent)
    local glide = CreateFrame("Frame", nil, parent)
    glide.letters = {}
    glide.color = { 1, 1, 1 }

    function glide:SetText(text, size)
        local font = ns.glyphs and ns.glyphs[size]
        if not font or not text then return false end
        local list = Letters(text)
        for _, ch in ipairs(list) do
            if not font.letters[ch] then return false end
        end
        local scale = size / font.drawn
        local pen = 0
        for i, ch in ipairs(list) do
            local place = font.letters[ch]
            local letter = self.letters[i]
            if not letter then
                letter = self:CreateTexture(nil, "OVERLAY")
                if letter.SetSnapToPixelGrid then letter:SetSnapToPixelGrid(false) end
                if letter.SetTexelSnappingBias then letter:SetTexelSnappingBias(0) end
                self.letters[i] = letter
            end
            parts.Art(letter, MEDIA .. font.sheet)
            letter:SetTexCoord(place[1] / font.width, (place[1] + place[3]) / font.width,
                place[2] / font.height, (place[2] + font.cell) / font.height)
            letter:SetSize(place[3] * scale, font.cell * scale)
            letter:ClearAllPoints()
            letter:SetPoint("TOPLEFT", self, "TOPLEFT", pen - font.pad * scale, font.top * scale)
            letter:SetVertexColor(self.color[1], self.color[2], self.color[3], 1)
            letter:Show()
            pen = pen + place[4] * scale
        end
        for i = #list + 1, #self.letters do self.letters[i]:Hide() end
        self.count = #list
        self:SetSize(math.max(1, pen), size)
        self.text = text
        return true
    end

    function glide:SetTextColor(r, g, b)
        self.color = { r, g, b }
        for i = 1, self.count or 0 do self.letters[i]:SetVertexColor(r, g, b, 1) end
    end

    return glide
end

-- Rooms ------------------------------------------------------------------------

-- The room behind a card table: a wall that repeats, maybe a lower panel and a
-- moulding, lamps that flicker, a pool of light on the table and dark edges.
-- Places are fractions of the room's width and height.
local ROOMS = {
    cardroom = { name = "Card room", wall = "room-damask", size = 112, tint = RGB(150, 150, 150),
        lower = { tile = "room-panel", size = 150, from = 0.6, tint = RGB(150, 150, 150) },
        moulding = RGB(150, 112, 58),
        lamps = { { 0.11, 0.25, RGB(255, 196, 120) }, { 0.89, 0.25, RGB(255, 196, 120) } },
        pool = RGB(255, 214, 160), poolAlpha = 0.3, vignette = 0.8 },
    lounge = { name = "Lounge", wall = "room-tufted", size = 128, tint = RGB(160, 160, 160),
        lamps = { { 0.08, 0.72, RGB(255, 140, 220) }, { 0.92, 0.72, RGB(255, 140, 220) } },
        haze = { 0.5, 1.05, 1.3, 0.5, RGB(220, 90, 230), 0.35 },
        pool = RGB(200, 120, 255), poolAlpha = 0.3, vignette = 0.85 },
    tavern = { name = "Tavern", wall = "room-planks", size = 192, tint = RGB(150, 150, 150),
        moulding = RGB(96, 60, 34), mouldingAt = 0.63,
        lamps = { { 0.1, 0.2, RGB(255, 170, 80) }, { 0.9, 0.2, RGB(255, 170, 80) } },
        pool = RGB(255, 190, 120), poolAlpha = 0.32, vignette = 0.8 },
    felden = { name = "Fel den", wall = "room-stone", size = 160, tint = RGB(92, 112, 96),
        lamps = { { 0.08, 0.72, RGB(120, 255, 90) }, { 0.92, 0.72, RGB(120, 255, 90) } },
        haze = { 0.5, 1.05, 1.3, 0.5, RGB(90, 220, 60), 0.35 },
        pool = RGB(140, 255, 110), poolAlpha = 0.22, vignette = 0.85 },
    terrace = { name = "Night terrace", sky = "room-sky", stars = "room-stars", size = 256,
        haze = { 0.62, 0.22, 1.1, 0.45, RGB(110, 90, 190), 0.3 },
        glowBelow = { RGB(120, 90, 200), 0.4 },
        pool = RGB(150, 170, 255), poolAlpha = 0.16, vignette = 0.6 },
}
local ROOM_ORDER = { "cardroom", "lounge", "tavern", "felden", "terrace" }

function cards.RoomChoices()
    local choices = { { "deck", "Match the deck" } }
    for _, key in ipairs(ROOM_ORDER) do choices[#choices + 1] = { key, ROOMS[key].name } end
    choices[#choices + 1] = { "plain", "Plain" }
    return choices
end

local function Repeat(texture, path, width, height, size)
    if pcall(texture.SetTexture, texture, path, "REPEAT", "REPEAT") then
        texture:SetTexCoord(0, width / size, 0, height / size)
    else
        texture:SetTexture(path)
        texture:SetTexCoord(0, 1, 0, 1)
    end
end

function cards.Room(parent, width, height)
    local room = CreateFrame("Frame", nil, parent)
    room:SetSize(width, height)
    room.wall = room:CreateTexture(nil, "BACKGROUND", nil, -8)
    room.wall:SetAllPoints()
    room.lower = room:CreateTexture(nil, "BACKGROUND", nil, -7)
    room.moulding = room:CreateTexture(nil, "BACKGROUND", nil, -6)
    room.mouldingShade = room:CreateTexture(nil, "BACKGROUND", nil, -6)
    room.stars = room:CreateTexture(nil, "BACKGROUND", nil, -6)
    room.stars:SetAllPoints()
    room.stars:SetBlendMode("ADD")
    room.lights = {}
    local function Light(layer, sub)
        local light = room:CreateTexture(nil, layer or "BORDER", nil, sub or 0)
        parts.Art(light, MEDIA .. "room-glow")
        light:SetBlendMode("ADD")
        room.lights[#room.lights + 1] = light
        return light
    end
    room.haze = Light("BORDER", 0)
    room.below = Light("BORDER", 0)
    room.pool = Light("BORDER", 1)
    room.lamps = {}
    for i = 1, 2 do
        local wash = Light("BORDER", 2)
        parts.Art(wash, MEDIA .. "room-wash")
        room.lamps[i] = { halo = wash }
    end
    room.vignette = room:CreateTexture(nil, "ARTWORK", nil, 0)
    room.vignette:SetAllPoints()
    parts.Art(room.vignette, MEDIA .. "room-vignette")

    -- A texture draws past its frame's edge, so a light reaching outside the
    -- room is cut down to the part inside it.
    local function Place(texture, x, y, w, h)
        local left, top = x * width - w / 2, y * height - h / 2
        local l, t = math.max(left, 0), math.max(top, 0)
        local r, b = math.min(left + w, width), math.min(top + h, height)
        texture:ClearAllPoints()
        if r <= l or b <= t then
            texture:Hide()
            return
        end
        texture:SetPoint("TOPLEFT", room, "TOPLEFT", l, -t)
        texture:SetPoint("BOTTOMRIGHT", room, "TOPLEFT", r, -b)
        texture:SetTexCoord((l - left) / w, (r - left) / w, (t - top) / h, (b - top) / h)
    end

    function room:Apply(key)
        local spec = ROOMS[key]
        self.spec = spec
        self:SetShown(spec ~= nil)
        if not spec then return end
        if spec.sky then
            parts.Art(self.wall, MEDIA .. spec.sky)
            self.wall:SetTexCoord(0, 1, 0, 1)
            self.wall:SetVertexColor(1, 1, 1, 1)
            Repeat(self.stars, MEDIA .. spec.stars, width, height, spec.size)
            self.stars:Show()
        else
            Repeat(self.wall, MEDIA .. spec.wall, width, height, spec.size)
            Tint(self.wall, spec.tint)
            self.stars:Hide()
        end
        local lower = spec.lower
        self.lower:SetShown(lower ~= nil)
        if lower then
            self.lower:ClearAllPoints()
            self.lower:SetPoint("TOPLEFT", room, "TOPLEFT", 0, -lower.from * height)
            self.lower:SetPoint("BOTTOMRIGHT")
            Repeat(self.lower, MEDIA .. lower.tile, width, height * (1 - lower.from), lower.size)
            Tint(self.lower, lower.tint)
        end
        local at = spec.mouldingAt or (lower and lower.from)
        self.moulding:SetShown(spec.moulding ~= nil and at ~= nil)
        self.mouldingShade:SetShown(spec.moulding ~= nil and at ~= nil)
        if spec.moulding and at then
            self.moulding:SetColorTexture(spec.moulding[1], spec.moulding[2], spec.moulding[3], 1)
            self.moulding:ClearAllPoints()
            self.moulding:SetPoint("TOPLEFT", room, "TOPLEFT", 0, -at * height + 4)
            self.moulding:SetPoint("TOPRIGHT", room, "TOPRIGHT", 0, -at * height + 4)
            self.moulding:SetHeight(7)
            self.mouldingShade:SetColorTexture(0, 0, 0, 0.55)
            self.mouldingShade:ClearAllPoints()
            self.mouldingShade:SetPoint("TOPLEFT", self.moulding, "BOTTOMLEFT")
            self.mouldingShade:SetPoint("TOPRIGHT", self.moulding, "BOTTOMRIGHT")
            self.mouldingShade:SetHeight(4)
        end
        for i, lamp in ipairs(self.lamps) do
            local place = spec.lamps and spec.lamps[i]
            lamp.halo:SetShown(place ~= nil)
            if place then
                Place(lamp.halo, place[1], place[2], 340, 380)
                lamp.color = place[3]
                lamp.phase = i * 1.7
            end
        end
        local haze = spec.haze
        self.haze:SetShown(haze ~= nil)
        if haze then
            Place(self.haze, haze[1], haze[2], haze[3] * width, haze[4] * height)
            self.haze:SetVertexColor(haze[5][1], haze[5][2], haze[5][3], haze[6])
        end
        local below = spec.glowBelow
        self.below:SetShown(below ~= nil)
        if below then
            Place(self.below, 0.5, 1.05, width * 1.6, height * 0.9)
            self.below:SetVertexColor(below[1][1], below[1][2], below[1][3], below[2])
        end
        Place(self.pool, 0.5, 0.46, width * 1.1, height * 1.1)
        self.pool:SetVertexColor(spec.pool[1], spec.pool[2], spec.pool[3], spec.poolAlpha)
        self.vignette:SetVertexColor(1, 1, 1, spec.vignette)
        self:Flicker(0)
    end

    -- Candles and lanterns breathe a little; the night sky holds still.
    function room:Flicker(now)
        for _, lamp in ipairs(self.lamps) do
            local color = lamp.color
            if color and lamp.halo:IsShown() then
                local p = lamp.phase
                local wave = 0.5 * math.sin(now * 7.3 + p) + 0.3 * math.sin(now * 13.1 + p * 2) + 0.2 * math.sin(now * 2.9 + p)
                local strength = 0.86 + 0.08 * wave
                lamp.halo:SetVertexColor(color[1], color[2], color[3], 0.5 * strength)
            end
        end
    end

    local clock = 0
    room:SetScript("OnUpdate", function(self, elapsed)
        clock = clock + elapsed
        self:Flicker(clock)
    end)

    return room
end

-- Tweens -----------------------------------------------------------------------

function cards.Ease(t)
    t = math.max(0, math.min(1, t))
    return 1 - (1 - t) * (1 - t) * (1 - t)
end
