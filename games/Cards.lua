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

-- Lounge and Eldritch are dark decks: a charcoal face, a rim in the room's colour
-- and pips that glow in their own suit's colour. Celestial is pearl, with a gold rim.
-- Lounge and Celestial tables have rails of their own (railArt, coloured, not tinted),
-- their own studs or none, and the Lounge's print glows. The Tavern plays on a dark
-- striped wood tabletop with the name inlaid in pale wood.
local DECKS = {
    classic = { name = "Card Room", face = RGB(246, 240, 226), red = RGB(186, 28, 40), black = RGB(26, 26, 32),
        trim = RGB(176, 138, 60), steel = RGB(206, 208, 216), rail = RGB(150, 92, 52), line = RGB(196, 150, 70),
        stitch = RGB(226, 204, 166), stud = RGB(220, 176, 92), shine = 0.4, felt = "felt-green",
        room = "cardroom", print = RGB(232, 226, 170), railArt = "rail-classic", printArt = "room-print-gold",
        printAlpha = 0.9 },
    mali = { name = "Lounge", face = RGB(34, 33, 38), red = RGB(226, 66, 158), black = RGB(120, 184, 255),
        trim = RGB(186, 130, 255), steel = RGB(196, 188, 222), glow = "suit", glowAlpha = 0.3,
        rim = RGB(186, 130, 255), rail = RGB(40, 36, 46),
        line = RGB(170, 90, 230), stitch = RGB(232, 172, 236), stud = RGB(204, 198, 220), shine = 0.18,
        felt = "lounge-velvet", room = "lounge", print = RGB(255, 110, 210), printGlow = true, printAlpha = 0.35,
        railArt = "rail-mali", studs = false },
    tavern = { name = "Tavern", face = RGB(232, 212, 172), red = RGB(150, 40, 28), black = RGB(52, 36, 26),
        trim = RGB(190, 140, 60), steel = RGB(200, 196, 188), rail = RGB(176, 122, 74), line = RGB(200, 150, 70),
        stitch = RGB(242, 222, 182), stud = RGB(196, 136, 80), shine = 0.35, felt = "ebony",
        room = "tavern", print = RGB(226, 196, 150), printAlpha = 0.3 },
    fel = { name = "Eldritch", face = RGB(34, 33, 38), red = RGB(255, 128, 50), black = RGB(220, 146, 255),
        trim = RGB(124, 186, 94), steel = RGB(196, 206, 190), glow = "suit", glowAlpha = 0.3,
        rim = RGB(124, 186, 94), rail = RGB(58, 62, 52),
        line = RGB(110, 220, 60), stitch = RGB(140, 226, 96), stud = RGB(138, 146, 150), shine = 0.45,
        felt = "felstone", room = "felden", print = RGB(170, 240, 130) },
    frost = { name = "Celestial", face = RGB(244, 238, 228), red = RGB(178, 40, 112), black = RGB(52, 40, 124),
        trim = RGB(206, 168, 84), steel = RGB(214, 214, 226), glow = RGB(190, 150, 255), glowAlpha = 0.3,
        rim = RGB(206, 172, 96), rail = RGB(176, 196, 214), line = RGB(230, 240, 250),
        stitch = RGB(244, 250, 255), stud = RGB(230, 236, 250), shine = 0.35, felt = "starfield",
        room = "terrace", print = RGB(220, 226, 255), printAlpha = 0.28,
        railArt = "rail-frost", noStitch = true, studArt = "stud-star" },
}
local ORDER = { "classic", "mali", "tavern", "fel", "frost" }

function cards.Deck(key)
    return DECKS[key] or DECKS.classic
end

-- The decks by their rooms' names; with match, "Match the room" comes first.
function cards.DeckChoices(match)
    local list = match and { { "room", "Match the room" } } or {}
    for _, key in ipairs(ORDER) do list[#list + 1] = { key, DECKS[key].name } end
    return list
end

-- Cards ------------------------------------------------------------------------
-- A card is its face plus up to five layers that each cover the whole card,
-- every one tinted by the deck. The layers come from two atlases in the order
-- art/make_cards.py packs them: the number cards, the aces, the picture cards
-- in each suit, then the ace's ring, trim and steel for the jack, queen and
-- king, the joker's cap and bells, and the word JOKER.

local SUIT_INDEX = { c = 0, d = 1, h = 2, s = 3 }
local COURT_INDEX = { J = 0, Q = 1, K = 2 }
local SLOT_W, SLOT_H, PAD_X, PAD_Y, PER_ROW, PER_ATLAS = 146, 204, 9, 12, 7, 35
local GLOW_W, GLOW_H, GPAD_X, GPAD_Y, GPER_ROW = 73, 102, 4, 6, 14
local RING, TRIM, STEEL, CAP, WORD = 52, 53, 56, 59, 63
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
    card.shade = Texture("OVERLAY", 3, "face")
    card.shade:SetTexCoord(FACE[1], FACE[2], FACE[3], FACE[4])
    card.shade:SetVertexColor(0, 0, 0, 0)
    card.frame = Texture("ARTWORK", 6, "card-frame")
    card.frame:SetTexCoord(FACE[1], FACE[2], FACE[3], FACE[4])
    card.rim = Texture("OVERLAY", 2, "card-rim")
    card.rim:SetTexCoord(FACE[1], FACE[2], FACE[3], FACE[4])
    card.all = { card.halo, card.shadow, card.face, card.glow, card.back, card.shade, card.rim, card.frame }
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
        self.rim:SetShown(deck.rim ~= nil)
        self.frame:SetShown(deck.rim ~= nil and code ~= nil)
        if deck.rim then
            Tint(self.rim, deck.rim, 0.9)
            Tint(self.frame, deck.rim, 0.32)
        end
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
                Use(1, TRIM + k, deck.trim)
                Use(2, 40 + k * 4 + suit, color)
                Use(3, STEEL + k, deck.steel)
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
                Tint(self.glow, deck.glow == "suit" and color or deck.glow, deck.glowAlpha or 0.6)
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
    local flags = outline and "OUTLINE" or ""
    style.OwnFont(text, cards.FONT, size, flags)
    if not text:SetFont(cards.FONT, size, flags) then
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
-- The crown is drawn to be worn on a 30px ring (art/make_crown.py prints these):
-- its band sits on the ring's top-left, tipped back. A ring of another size scales it.
local CROWN_SIZE, CROWN_X, CROWN_Y = 29.6, -12.2, 17.4

function cards.WearCrown(texture, ring, ringSize)
    local k = (ringSize or 30) / 30
    texture:SetSize(CROWN_SIZE * k, CROWN_SIZE * k)
    texture:ClearAllPoints()
    texture:SetPoint("CENTER", ring, "CENTER", CROWN_X * k, CROWN_Y * k)
    parts.Art(texture, MEDIA .. "crown")
end

function cards.Table(parent, width, height, studSize)
    local tbl = CreateFrame("Frame", nil, parent)
    tbl:SetSize(width, height)
    tbl.felt = tbl:CreateTexture(nil, "BACKGROUND", nil, -6)
    tbl.felt:SetAllPoints()
    -- With a room behind the table, an oval mask trims the felt's corners;
    -- without one, the surround paints them over in the window's colour.
    if cards.CanMask() then
        tbl.mask = tbl:CreateMaskTexture()
        tbl.mask:SetTexture(ns.parts.File(MEDIA .. "room-mask"), "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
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
        rail.quarter = quarter
        tbl.surround[i], tbl.rail[i], tbl.trim[i], tbl.shadow[i] = surround, rail, trim, shadow
        tbl.shine[i], tbl.stitch[i] = shine, stitch
    end
    tbl.studs = {}
    local rx = width / 2 * 476 / 512
    local ry = height / 2 * 222 / 256
    for i = 1, STUDS do
        local stud = tbl:CreateTexture(nil, "BORDER", nil, 3)
        local a = (i - 0.5) / STUDS * math.pi * 2
        stud:SetSize(studSize or 8, studSize or 8)
        stud:SetPoint("CENTER", tbl, "CENTER", math.cos(a) * rx, math.sin(a) * ry)
        parts.Art(stud, MEDIA .. "stud")
        tbl.studs[i] = stud
    end

    -- lookKey: whose table this is, a deck's key for its rail, studs and lettering.
    -- felt: the top, its own felt unless a plain one goes in its place.
    function tbl:Apply(lookKey, felt, open)
        local look = cards.Deck(lookKey)
        local room = style.Color("background")
        local masked = open and self.mask ~= nil
        local art = look.railArt or "rail"
        for i = 1, 4 do
            local rail = self.rail[i]
            self.surround[i]:SetShown(not masked)
            self.surround[i]:SetVertexColor(room[1], room[2], room[3], 1)
            if rail.art ~= art then
                rail.art = art
                parts.Art(rail, MEDIA .. art)
                rail:SetTexCoord(rail.quarter[2], rail.quarter[3], rail.quarter[4], rail.quarter[5])
            end
            if look.railArt then rail:SetVertexColor(1, 1, 1, 1) else Tint(rail, look.rail) end
            self.shine[i]:SetVertexColor(1, 1, 1, look.shine)
            self.stitch[i]:SetShown(not look.noStitch)
            Tint(self.stitch[i], look.stitch)
            Tint(self.trim[i], look.line)
        end
        local studArt = look.studArt or "stud"
        for _, stud in ipairs(self.studs) do
            stud:SetShown(look.studs ~= false)
            if stud.art ~= studArt then
                stud.art = studArt
                parts.Art(stud, MEDIA .. studArt)
            end
            Tint(stud, look.stud)
        end
        local printArt = look.printArt or "room-print"
        if self.print.art ~= printArt then
            self.print.art = printArt
            parts.Art(self.print, MEDIA .. printArt)
        end
        self.print:SetBlendMode(look.printGlow and "ADD" or "BLEND")
        if look.printArt then
            self.print:SetVertexColor(1, 1, 1, look.printAlpha or 1)
        else
            self.print:SetVertexColor(look.print[1], look.print[2], look.print[3], look.printAlpha or 0.2)
        end
        local key = felt or look.felt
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

-- set picks the sheets: the outlined Poppins by default, or ns.chalkGlyphs.
-- A chalk letter that comes up again in the same words uses its second hand.
function cards.Glide(parent, set)
    local glide = CreateFrame("Frame", nil, parent)
    glide.letters = {}
    glide.color = { 1, 1, 1 }

    function glide:SetText(text, size)
        local sheets = set or ns.glyphs
        local font = sheets and sheets[size]
        if not font or not text then return false end
        local list = Letters(text)
        for _, ch in ipairs(list) do
            if not font.letters[ch] then return false end
        end
        local scale = size / font.drawn
        local pen = 0
        local seen = {}
        for i, ch in ipairs(list) do
            local place = font.letters[ch]
            seen[ch] = (seen[ch] or 0) + 1
            local x, y = place[1], place[2]
            if place[5] and seen[ch] % 2 == 0 then x, y = place[5], place[6] end
            local letter = self.letters[i]
            if not letter then
                letter = self:CreateTexture(nil, "OVERLAY")
                if letter.SetSnapToPixelGrid then letter:SetSnapToPixelGrid(false) end
                if letter.SetTexelSnappingBias then letter:SetTexelSnappingBias(0) end
                self.letters[i] = letter
            end
            parts.Art(letter, MEDIA .. font.sheet)
            letter:SetTexCoord(x / font.width, (x + place[3]) / font.width, y / font.height, (y + font.cell) / font.height)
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

-- The room behind a game: a wall that repeats, maybe a lower panel and a
-- moulding, lamps, a pool of light behind the table and dark edges. Places are
-- fractions of the room's width and height. light: how the lights move, "pulse"
-- (everything breathes slowly) or "candle" (the wall lamps flicker); steady without.
local ROOMS = {
    cardroom = { name = "Card Room", wall = "room-damask", size = 112, tint = RGB(150, 150, 150),
        lower = { tile = "room-panel", size = 150, from = 0.6, tint = RGB(150, 150, 150) },
        moulding = RGB(150, 112, 58),
        lamps = { { 0.11, 0.25, RGB(255, 196, 120) }, { 0.89, 0.25, RGB(255, 196, 120) } },
        pool = RGB(255, 214, 160), poolAlpha = 0.3, vignette = 0.8 },
    lounge = { name = "Lounge", wall = "room-tufted", size = 128, tint = RGB(160, 160, 160),
        lamps = { { 0.08, 0.72, RGB(255, 140, 220) }, { 0.92, 0.72, RGB(255, 140, 220) } },
        haze = { 0.5, 1.05, 1.3, 0.5, RGB(220, 90, 230), 0.35 },
        pool = RGB(200, 120, 255), poolAlpha = 0.3, vignette = 0.85, light = "pulse" },
    tavern = { name = "Tavern", wall = "room-planks", size = 192, tint = RGB(150, 150, 150),
        moulding = RGB(96, 60, 34), mouldingAt = 0.63,
        lamps = { { 0.1, 0.2, RGB(255, 170, 80) }, { 0.9, 0.2, RGB(255, 170, 80) } },
        pool = RGB(255, 190, 120), poolAlpha = 0.32, vignette = 0.8, light = "candle" },
    felden = { name = "Eldritch", wall = "room-stone", size = 160, tint = RGB(92, 112, 96),
        lamps = { { 0.08, 0.72, RGB(120, 255, 90) }, { 0.92, 0.72, RGB(120, 255, 90) } },
        haze = { 0.5, 1.05, 1.3, 0.5, RGB(90, 220, 60), 0.35 },
        pool = RGB(140, 255, 110), poolAlpha = 0.22, vignette = 0.85, light = "pulse" },
    terrace = { name = "Celestial", sky = "room-sky", stars = "room-stars", size = 256,
        haze = { 0.62, 0.22, 1.1, 0.45, RGB(110, 90, 190), 0.3 },
        glowBelow = { RGB(120, 90, 200), 0.4 },
        pool = RGB(150, 170, 255), poolAlpha = 0.16, vignette = 0.6 },
}
local ROOM_ORDER = { "cardroom", "lounge", "tavern", "felden", "terrace" }
local UNDER_EDGE = 40 / 128

-- A room's own colour and how its lights move, for things that should match it.
function cards.RoomAccent(key)
    local spec = ROOMS[key]
    return spec and spec.pool or ROOMS.lounge.pool
end

function cards.RoomLight(key)
    local spec = ROOMS[key]
    return spec and spec.light
end

function cards.RoomList()
    local list = {}
    for _, key in ipairs(ROOM_ORDER) do list[#list + 1] = { key, ROOMS[key].name } end
    return list
end

-- A card game's rooms, and Plain for none.
function cards.RoomChoices()
    local choices = cards.RoomList()
    choices[#choices + 1] = { "plain", "Plain" }
    return choices
end

-- A card game's tables: each room's own, then the plain felts, after "Match the room".
function cards.TableChoices()
    local choices = cards.DeckChoices(true)
    for _, felt in ipairs(ns.PlainFelts()) do choices[#choices + 1] = felt end
    return choices
end

local ROOM_DECKS = {}
for key, deck in pairs(DECKS) do ROOM_DECKS[deck.room] = key end

local function GameDefault(gameId, key)
    local game = ns.games[gameId]
    for _, option in ipairs(game and game.options or {}) do
        if option.key == key then return option.default end
    end
end

-- A card game's room comes first, and its table and deck match the room unless
-- the player picked one; Plain, with no room, gets the Card Room's. Returns the
-- room ("plain" for none), the table's look, its felt and the deck of cards.
function cards.Chosen(gameId)
    local roomKey = ns.GameOption(gameId, "room")
    if roomKey ~= "plain" and not ROOMS[roomKey] then
        local fallback = GameDefault(gameId, "room")
        roomKey = ROOMS[fallback] and fallback or "cardroom"
    end
    local own = ROOM_DECKS[roomKey] or "classic"
    local look, felt = ns.GameOption(gameId, "table"), nil
    if not DECKS[look] then
        if ns.IsPlainFelt(look) then felt = look end
        look = own
    end
    local deck = ns.GameOption(gameId, "deck")
    if not DECKS[deck] then deck = own end
    return roomKey, look, felt or DECKS[look].felt, deck
end

function cards.ChosenDeck(gameId)
    local _, _, _, deck = cards.Chosen(gameId)
    return deck
end

local function Repeat(texture, path, width, height, size, left, top)
    left, top = left or 0, top or 0
    path = ns.parts.File(path)
    if pcall(texture.SetTexture, texture, path, "REPEAT", "REPEAT") then
        texture:SetTexCoord(-left / size, (width - left) / size, -top / size, (height - top) / size)
    else
        texture:SetTexture(path)
        texture:SetTexCoord(0, 1, 0, 1)
    end
end

function cards.Room(parent, width, height)
    local room = CreateFrame("Frame", nil, parent)
    room:SetSize(width, height)
    -- A room can reach past its own frame to fill a bigger window: the wall
    -- carries on, while the lights stay where they are.
    local reach = { 0, 0, 0, 0 }
    room.reach = reach
    local clock = 0
    room.wall = room:CreateTexture(nil, "BACKGROUND", nil, -8)
    room.lower = room:CreateTexture(nil, "BACKGROUND", nil, -7)
    room.moulding = room:CreateTexture(nil, "BACKGROUND", nil, -6)
    room.mouldingShade = room:CreateTexture(nil, "BACKGROUND", nil, -6)
    room.stars = room:CreateTexture(nil, "BACKGROUND", nil, -6)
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
    room.under = {}
    for i = 1, 9 do
        local piece = room:CreateTexture(nil, "BORDER", nil, 3)
        parts.Art(piece, MEDIA .. "room-under")
        piece:SetBlendMode("ADD")
        room.under[i] = piece
    end
    room.oval = Light("BORDER", 3)
    room.oval:Hide()
    room.edge = room:CreateTexture(nil, "BORDER", nil, 5)
    room.edge:SetVertexColor(0, 0, 0, 0.7)
    room.edge:Hide()
    room.lamps = {}
    for i = 1, 2 do
        local wash = Light("BORDER", 2)
        parts.Art(wash, MEDIA .. "room-wash")
        room.lamps[i] = { halo = wash }
    end
    -- The dark edges are eight pieces of one picture, so they stay as wide as
    -- the game's picture makes them however far the room reaches.
    room.shines = {}
    room.vignette = {}
    for i = 1, 8 do
        local piece = room:CreateTexture(nil, "ARTWORK", nil, 0)
        parts.Art(piece, MEDIA .. "room-vignette")
        room.vignette[i] = piece
    end

    -- A texture draws past its frame's edge, so a light reaching outside the
    -- room is cut down to the part inside it.
    local function Place(texture, x, y, w, h)
        local left, top = x * width - w / 2, y * height - h / 2
        local l, t = math.max(left, -reach[1]), math.max(top, -reach[2])
        local r, b = math.min(left + w, width + reach[3]), math.min(top + h, height + reach[4])
        texture:ClearAllPoints()
        if r <= l or b <= t then
            texture:Hide()
            return
        end
        texture:SetPoint("TOPLEFT", room, "TOPLEFT", l, -t)
        texture:SetPoint("BOTTOMRIGHT", room, "TOPLEFT", r, -b)
        texture:SetTexCoord((l - left) / w, (r - left) / w, (t - top) / h, (b - top) / h)
    end

    -- A piece of a picture cut to the room the same way: box and texture coords.
    local function Clip(texture, l, t, r, b, u0, u1, v0, v1)
        local cl, ct = math.max(l, -reach[1]), math.max(t, -reach[2])
        local cr, cb = math.min(r, width + reach[3]), math.min(b, height + reach[4])
        texture:ClearAllPoints()
        if cr <= cl or cb <= ct then
            texture:Hide()
            return
        end
        texture:SetPoint("TOPLEFT", room, "TOPLEFT", cl, -ct)
        texture:SetPoint("BOTTOMRIGHT", room, "TOPLEFT", cr, -cb)
        local du, dv = (u1 - u0) / (r - l), (v1 - v0) / (b - t)
        texture:SetTexCoord(u0 + (cl - l) * du, u0 + (cr - l) * du, v0 + (ct - t) * dv, v0 + (cb - t) * dv)
    end

    local function Cover(texture)
        texture:ClearAllPoints()
        texture:SetPoint("TOPLEFT", room, "TOPLEFT", -reach[1], reach[2])
        texture:SetPoint("BOTTOMRIGHT", room, "BOTTOMRIGHT", reach[3], -reach[4])
    end

    local EDGE = 0.32
    local CUTS = { { 0, EDGE }, { EDGE, 1 - EDGE }, { 1 - EDGE, 1 } }

    local function Edges()
        local across, down = EDGE * width, EDGE * height
        local xs = { -reach[1], across - reach[1], width + reach[3] - across, width + reach[3] }
        local ys = { -reach[2], down - reach[2], height + reach[4] - down, height + reach[4] }
        local i = 0
        for row = 1, 3 do
            for column = 1, 3 do
                if row ~= 2 or column ~= 2 then
                    i = i + 1
                    local piece = room.vignette[i]
                    piece:ClearAllPoints()
                    piece:SetPoint("TOPLEFT", room, "TOPLEFT", xs[column], -ys[row])
                    piece:SetPoint("BOTTOMRIGHT", room, "TOPLEFT", xs[column + 1], -ys[row + 1])
                    piece:SetTexCoord(CUTS[column][1], CUTS[column][2], CUTS[row][1], CUTS[row][2])
                end
            end
        end
    end

    -- The lobby's room takes the window's size whenever it changes.
    function room:Resize(newWidth, newHeight)
        if width == newWidth and height == newHeight then return end
        width, height = newWidth, newHeight
        self:SetSize(width, height)
        if self.key then self:Apply(self.key) end
    end

    function room:Extend(left, top, right, bottom)
        if reach[1] == left and reach[2] == top and reach[3] == right and reach[4] == bottom then return end
        reach[1], reach[2], reach[3], reach[4] = left, top, right, bottom
        if self.key then self:Apply(self.key) end
    end

    -- A game says where its play is, in the room's pixels: the light pools
    -- there (x, y, w, h), the lamps go where the game leaves wall (false: none),
    -- and haze = false drops the room's haze. Light from under the table is
    -- either under = { left, top, right, bottom, { reach left, top, right,
    -- bottom }, alpha, art } for a square table, its box just inside the
    -- table's edges and fading out over each reach, or oval = { x, y, w, h,
    -- alpha, art } for a round one, art drawn for that table and its reach.
    function room:Focus(focus)
        self.focus = focus
        if self.key then self:Apply(self.key) end
    end

    -- A light the game lays over its play surface, under its pieces.
    function room:Shine(texture, alpha)
        parts.Art(texture, MEDIA .. "room-glow")
        texture:SetBlendMode("ADD")
        self.shines[#self.shines + 1] = { texture = texture, alpha = alpha }
        if self.key then self:Apply(self.key) end
    end

    function room:Apply(key)
        local spec = ROOMS[key]
        self.spec, self.key = spec, key
        self:SetShown(spec ~= nil)
        for _, shine in ipairs(self.shines) do shine.texture:SetShown(spec ~= nil) end
        if not spec then return end
        local fullWidth, fullHeight = width + reach[1] + reach[3], height + reach[2] + reach[4]
        Cover(self.wall)
        Cover(self.stars)
        Edges()
        if spec.sky then
            parts.Art(self.wall, MEDIA .. spec.sky)
            self.wall:SetTexCoord(0, 1, 0, 1)
            self.wall:SetVertexColor(1, 1, 1, 1)
            Repeat(self.stars, MEDIA .. spec.stars, fullWidth, fullHeight, spec.size, reach[1], reach[2])
            self.stars:Show()
        else
            Repeat(self.wall, MEDIA .. spec.wall, fullWidth, fullHeight, spec.size, reach[1], reach[2])
            Tint(self.wall, spec.tint)
            self.stars:Hide()
        end
        local lower = not self.flat and spec.lower or nil
        self.lower:SetShown(lower ~= nil)
        if lower then
            self.lower:ClearAllPoints()
            self.lower:SetPoint("TOPLEFT", room, "TOPLEFT", -reach[1], -lower.from * height)
            self.lower:SetPoint("BOTTOMRIGHT", room, "BOTTOMRIGHT", reach[3], -reach[4])
            Repeat(self.lower, MEDIA .. lower.tile, fullWidth, height * (1 - lower.from) + reach[4], lower.size, reach[1], 0)
            Tint(self.lower, lower.tint)
        end
        local at = not self.flat and (spec.mouldingAt or (lower and lower.from)) or nil
        self.moulding:SetShown(spec.moulding ~= nil and at ~= nil)
        self.mouldingShade:SetShown(spec.moulding ~= nil and at ~= nil)
        if spec.moulding and at then
            self.moulding:SetColorTexture(spec.moulding[1], spec.moulding[2], spec.moulding[3], 1)
            self.moulding:ClearAllPoints()
            self.moulding:SetPoint("TOPLEFT", room, "TOPLEFT", -reach[1], -at * height + 4)
            self.moulding:SetPoint("TOPRIGHT", room, "TOPRIGHT", reach[3], -at * height + 4)
            self.moulding:SetHeight(7)
            self.mouldingShade:SetColorTexture(0, 0, 0, 0.55)
            self.mouldingShade:ClearAllPoints()
            self.mouldingShade:SetPoint("TOPLEFT", self.moulding, "BOTTOMLEFT")
            self.mouldingShade:SetPoint("TOPRIGHT", self.moulding, "BOTTOMRIGHT")
            self.mouldingShade:SetHeight(4)
        end
        local focus = not self.flat and self.focus or nil
        -- A game can move a room's lamps or put them out, but can't hang lamps
        -- in a room that has none, like the open sky.
        local places = spec.lamps
        if places and focus and focus.lamps ~= nil then places = focus.lamps or nil end
        for i, lamp in ipairs(self.lamps) do
            local place = not self.flat and places and places[i] or nil
            lamp.halo:SetShown(place ~= nil)
            if place then
                Place(lamp.halo, place[1], place[2], 340, 380)
                lamp.color = place[3] or spec.lamps[i] and spec.lamps[i][3] or spec.lamps[1][3]
                lamp.phase = i * 1.7
            end
        end
        local haze = not self.flat and spec.haze or nil
        if focus and focus.haze == false then haze = nil end
        self.haze:SetShown(haze ~= nil)
        if haze then
            Place(self.haze, haze[1], haze[2], haze[3] * width, haze[4] * height)
            self.haze:SetVertexColor(haze[5][1], haze[5][2], haze[5][3], haze[6])
        end
        local below = not self.flat and spec.glowBelow or nil
        self.below:SetShown(below ~= nil)
        if below then
            Place(self.below, 0.5, 1.05, width * 1.6, height * 0.9)
            self.below:SetVertexColor(below[1][1], below[1][2], below[1][3], below[2])
        end
        -- A flat room (the lobby's floor) is lit evenly from the middle.
        if self.flat then
            Place(self.pool, 0.5, 0.5, width * 1.3, height * 1.3)
        elseif focus and focus.x then
            Place(self.pool, focus.x / width, focus.y / height, focus.w, focus.h)
        else
            Place(self.pool, 0.5, 0.46, width * 1.1, height * 1.1)
        end
        self.pool:SetVertexColor(spec.pool[1], spec.pool[2], spec.pool[3], spec.poolAlpha)
        -- The glow from under the table is nine pieces of one picture, so its
        -- fade keeps the same width however big the table is.
        local under = focus and focus.under or nil
        for _, piece in ipairs(self.under) do piece:SetShown(under ~= nil) end
        local oval = focus and focus.oval or nil
        self.oval:SetShown(oval ~= nil)
        self.edge:SetShown(oval ~= nil)
        if oval then
            parts.Art(self.oval, MEDIA .. oval[6])
            Place(self.oval, oval[1] / width, oval[2] / height, oval[3], oval[4])
            parts.Art(self.edge, MEDIA .. oval[6]:gsub("oval", "edge"))
            Place(self.edge, oval[1] / width, oval[2] / height, oval[3], oval[4])
            self.underAlpha = oval[5]
        end
        if under then
            for _, piece in ipairs(self.under) do parts.Art(piece, MEDIA .. (under[7] or "room-under")) end
            local reach = under[5]
            local xs = { under[1] - reach[1], under[1], under[3], under[3] + reach[3] }
            local ys = { under[2] - reach[2], under[2], under[4], under[4] + reach[4] }
            local cut = { 0, UNDER_EDGE, 1 - UNDER_EDGE, 1 }
            local i = 0
            for row = 1, 3 do
                for column = 1, 3 do
                    i = i + 1
                    Clip(self.under[i], xs[column], ys[row], xs[column + 1], ys[row + 1],
                        cut[column], cut[column + 1], cut[row], cut[row + 1])
                end
            end
            self.underAlpha = under[6]
        end
        for _, piece in ipairs(self.vignette) do piece:SetVertexColor(1, 1, 1, spec.vignette) end
        local pool = spec.pool
        self.shineColor = { (pool[1] + 1) / 2, (pool[2] + 1) / 2, (pool[3] + 1) / 2 }
        self:Flicker(clock)
    end

    -- How bright a light is now, from 0 to 1: a pulse breathes slowly, a candle
    -- flickers, anything else holds steady.
    local function Strength(kind, now, phase)
        if kind == "pulse" then
            return 0.8 + 0.2 * math.sin(now * 1.4 + phase)
        elseif kind == "candle" then
            local wave = 0.5 * math.sin(now * 7.3 + phase) + 0.3 * math.sin(now * 13.1 + phase * 2)
                + 0.2 * math.sin(now * 2.9 + phase)
            return 0.9 + 0.09 * wave
        end
        return 0.9
    end

    -- Wall lamps flicker or breathe as the room does; the light on and under
    -- the table only breathes, since a candle doesn't hang over the table.
    function room:Flicker(now)
        local spec = self.spec
        if not spec then return end
        local kind = spec.light
        for _, lamp in ipairs(self.lamps) do
            local color = lamp.color
            if color and lamp.halo:IsShown() then
                lamp.halo:SetVertexColor(color[1], color[2], color[3], 0.5 * Strength(kind, now, lamp.phase))
            end
        end
        local glow = kind == "pulse" and Strength(kind, now, 0.8) / 0.9 or 1
        local pool = spec.pool
        if self.under[1]:IsShown() then
            for _, piece in ipairs(self.under) do
                piece:SetVertexColor(pool[1], pool[2], pool[3], self.underAlpha * glow)
            end
        end
        if self.oval:IsShown() then self.oval:SetVertexColor(pool[1], pool[2], pool[3], self.underAlpha * glow) end
        local color = self.shineColor
        for _, shine in ipairs(self.shines) do
            shine.texture:SetVertexColor(color[1], color[2], color[3], shine.alpha * (0.7 + 0.3 * glow))
        end
    end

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
