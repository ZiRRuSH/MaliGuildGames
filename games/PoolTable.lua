local _, ns = ...
local style, parts, physics = ns.style, ns.parts, ns.poolphysics
local unpack = unpack or table.unpack

-- The billiards table, put together from pieces at any size: the game board
-- draws it full size and the lobby draws it small. The corners and side
-- pockets are cut from one drawing; between them, strips of rail, cushion and
-- cushion shadow are laid end to end. Each piece goes in the list for the
-- colour it takes from the table style.
local pooltable = {}
ns.pooltable = pooltable

local W, H = physics.W, physics.H
local RAIL, CUSH = 36, 9
local TABLE = style.MEDIA .. "pool\\table\\"
local CORNER_SPAN, SIDE_HALF, SIDE_DOWN = 70, 32, 28
local STRIP_FROM, STRIP_LEN = 100, 216
local PIECE_LAYERS = { "shade", "holes", "cushion", "rail", "caps" }
local PIECE_LEVEL = { shade = 0, marks = 1, holes = 2, cushion = 3, rail = 4, caps = 5, glow = 6, diamond = 7 }
local SIGHT = 9.6

pooltable.RAIL, pooltable.CUSH, pooltable.LEVEL = RAIL, CUSH, PIECE_LEVEL

-- Ball colours by number; 9 to 15 are the stripes of 1 to 7.
pooltable.BALLS = {
    [0] = { 0.97, 0.95, 0.9 }, { 0.93, 0.73, 0.09 }, { 0.11, 0.28, 0.73 }, { 0.81, 0.14, 0.14 }, { 0.38, 0.17, 0.59 },
    { 0.93, 0.44, 0.09 }, { 0.08, 0.5, 0.25 }, { 0.5, 0.12, 0.14 }, { 0.09, 0.09, 0.1 },
}
for n = 9, 15 do pooltable.BALLS[n] = pooltable.BALLS[n - 8] end

-- Each style's table: its cloth and cushions, and either rails of its own (art: their
-- pictures, pocket corners and sights drawn in their real colours) or the shared wood
-- tinted with colours for the rails, pocket caps and sights. sights: neon colours the
-- sights take in turn along each rail, lit additively; sightSize, how big they're drawn
-- if not the usual. cue and balls are what "Match the table" brings.
pooltable.THEMES = {
    classic = { cloth = "felt-green", art = "mahogany", cushion = { 0.13, 0.35, 0.21 }, cue = "classic", balls = "standard" },
    mali = { cloth = "lounge-cloth", tint = { 0.86, 0.84, 0.9 }, art = "marble", cushion = { 0.2, 0.15, 0.24 },
        glow = { 1, 0.3, 0.78 }, sights = { { 0.32, 0.86, 1 } }, cue = "mali", balls = "neon" },
    tavern = { cloth = "felt-crimson", tint = { 0.68, 0.52, 0.58 }, art = "oak", cushion = { 0.32, 0.07, 0.1 }, cue = "tavern", balls = "vintage" },
    fel = { cloth = "eldritch-cloth", art = "obsidian", cushion = { 0.07, 0.25, 0.11 },
        glow = { 0.47, 0.94, 0.24 }, sights = { { 0.69, 0.31, 1 } }, sightSize = 18, cue = "fel", balls = "glass" },
    frost = { cloth = "starfield", tint = { 0.62, 0.6, 0.74 }, rail = { 0.27, 0.21, 0.54 }, cushion = { 0.16, 0.11, 0.34 }, trim = { 0.86, 0.7, 0.38 },
        diamond = { 0.98, 0.95, 0.86 }, glow = { 0.62, 0.46, 1 }, cue = "frost", balls = "neon" },
    green = { cloth = "felt-green", rail = { 0.6, 0.34, 0.19 }, cushion = { 0.13, 0.35, 0.21 }, trim = { 0.69, 0.54, 0.24 },
        diamond = { 0.94, 0.91, 0.84 }, cue = "classic", balls = "standard" },
    violet = { cloth = "felt-violet", rail = { 0.22, 0.2, 0.26 }, cushion = { 0.27, 0.15, 0.39 }, trim = { 0.63, 0.43, 0.9 },
        diamond = { 0.84, 0.78, 0.96 }, cue = "mali", balls = "neon" },
    crimson = { cloth = "felt-crimson", rail = { 0.73, 0.48, 0.27 }, cushion = { 0.43, 0.11, 0.14 }, trim = { 0.75, 0.55, 0.24 },
        diamond = { 0.95, 0.87, 0.71 }, cue = "tavern", balls = "vintage" },
    moss = { cloth = "felt-green", tint = { 0.55, 0.72, 0.5 }, rail = { 0.25, 0.27, 0.23 }, cushion = { 0.07, 0.25, 0.11 },
        trim = { 0.43, 0.86, 0.24 }, diamond = { 0.55, 0.93, 0.31 }, glow = { 0.47, 0.94, 0.24 }, cue = "fel", balls = "glass" },
    ice = { cloth = "felt-blue", rail = { 0.73, 0.82, 0.92 }, cushion = { 0.12, 0.2, 0.42 }, trim = { 0.43, 0.67, 0.86 },
        diamond = { 0.93, 0.96, 0.98 }, cue = "ice", balls = "pearl" },
}
-- The first tables, kept to pick after the rooms' own, by their colours.
pooltable.MORE = { { "green", "Classic green" }, { "violet", "Violet" }, { "crimson", "Crimson" }, { "moss", "Moss" },
    { "ice", "Ice blue" } }
-- The cues there are pictures of.
pooltable.CUES = { classic = true, mali = true, tavern = true, fel = true, frost = true, ice = true }

-- The room comes first and the table matches it, as darts does: each room has its table.
pooltable.ROOM_TABLES = { cardroom = "classic", lounge = "mali", tavern = "tavern", felden = "fel", terrace = "frost" }

-- The table style and room you've chosen for billiards.
function pooltable.Resolve()
    local roomKey = ns.GameOption("billiards", "room")
    if not pooltable.ROOM_TABLES[roomKey] then roomKey = "cardroom" end
    local deck = ns.GameOption("billiards", "deck")
    if not pooltable.THEMES[deck] then deck = pooltable.ROOM_TABLES[roomKey] end
    return deck, roomKey
end

-- place(texture, x, y) puts a texture's top-left corner x, y pixels from the
-- cloth's top-left corner; k is how many pixels a table unit takes.
function pooltable.Build(layer, place, k)
    local tbl = { tinted = { rail = {}, cushion = {}, caps = {}, diamond = {}, glow = {} }, k = k, place = place }

    local function Piece(name, x, y, w, h, sub, drawLayer)
        local texture = layer:CreateTexture(nil, drawLayer or "ARTWORK", nil, sub or 0)
        parts.Art(texture, TABLE .. name)
        texture.piece = name
        texture:SetSize(w * k, h * k)
        place(texture, x * k, y * k)
        return texture
    end

    tbl.floor = Piece("floor", -RAIL - 40, -RAIL - 40, W + 2 * RAIL + 80, H + 2 * RAIL + 80, -2, "BACKGROUND")
    tbl.cloth = layer:CreateTexture(nil, "BACKGROUND")
    tbl.cloth:SetSize((W + 2 * CUSH) * k, (H + 2 * CUSH) * k)
    place(tbl.cloth, -CUSH * k, -CUSH * k)
    Piece("falloff", 0, 0, W, H, 1, "BACKGROUND")
    Piece("light", 0, 0, W, H, 2, "BACKGROUND"):SetBlendMode("ADD")

    local function Glow(texture)
        texture:SetBlendMode("ADD")
        table.insert(tbl.tinted.glow, texture)
    end
    local CORNERS = { tl = { -RAIL, -RAIL }, tr = { W + RAIL - CORNER_SPAN, -RAIL },
        bl = { -RAIL, H + RAIL - CORNER_SPAN }, br = { W + RAIL - CORNER_SPAN, H + RAIL - CORNER_SPAN } }
    local SIDES = { top = -RAIL, bottom = H - SIDE_DOWN }
    for key, at in pairs(CORNERS) do
        Glow(Piece("corner-" .. key .. "-glow", at[1], at[2], CORNER_SPAN, CORNER_SPAN, PIECE_LEVEL.glow))
        for _, name in ipairs(PIECE_LAYERS) do
            local texture = Piece("corner-" .. key .. "-" .. name, at[1], at[2], CORNER_SPAN, CORNER_SPAN, PIECE_LEVEL[name])
            if tbl.tinted[name] then table.insert(tbl.tinted[name], texture) end
        end
    end
    for key, y in pairs(SIDES) do
        Glow(Piece("side-" .. key .. "-glow", W / 2 - SIDE_HALF, y, 2 * SIDE_HALF, RAIL + SIDE_DOWN, PIECE_LEVEL.glow))
        for _, name in ipairs(PIECE_LAYERS) do
            local texture = Piece("side-" .. key .. "-" .. name, W / 2 - SIDE_HALF, y, 2 * SIDE_HALF, RAIL + SIDE_DOWN,
                PIECE_LEVEL[name])
            if tbl.tinted[name] then table.insert(tbl.tinted[name], texture) end
        end
    end

    -- A strip is cut from the top rail, outer edge at its top; the other sides
    -- turn or flip it. Each length is laid in as many pieces as the grain needs
    -- to come round, so every piece takes a span of the strip from 0 to 1 at most.
    local STRIP_ACROSS = { rail = { -RAIL, -CUSH }, cushion = { -CUSH, 0 }, shade = { 0, 10 }, glow = { -6, 4 } }
    local RUNS = {
        top = { { CORNER_SPAN - RAIL, W / 2 - SIDE_HALF }, { W / 2 + SIDE_HALF, W + RAIL - CORNER_SPAN } },
        bottom = { { CORNER_SPAN - RAIL, W / 2 - SIDE_HALF }, { W / 2 + SIDE_HALF, W + RAIL - CORNER_SPAN } },
        left = { { CORNER_SPAN - RAIL, H + RAIL - CORNER_SPAN } },
        right = { { CORNER_SPAN - RAIL, H + RAIL - CORNER_SPAN } },
    }
    local function Strip(name, side, a, b, u0, u1)
        local near, far = STRIP_ACROSS[name][1], STRIP_ACROSS[name][2]
        local texture
        if side == "top" then
            texture = Piece("strip-" .. name, a, near, b - a, far - near, PIECE_LEVEL[name])
            texture.uv = { u0, u1, 0, 1 }
        elseif side == "bottom" then
            texture = Piece("strip-" .. name, a, H - far, b - a, far - near, PIECE_LEVEL[name])
            texture.uv = { u0, u1, 1, 0 }
        elseif side == "left" then
            texture = Piece("strip-" .. name, near, a, far - near, b - a, PIECE_LEVEL[name])
            texture.uv = { u0, 0, u1, 0, u0, 1, u1, 1 }
        else
            texture = Piece("strip-" .. name, W - far, a, far - near, b - a, PIECE_LEVEL[name])
            texture.uv = { u0, 1, u1, 1, u0, 0, u1, 0 }
        end
        texture:SetTexCoord(unpack(texture.uv))
        if name == "glow" then
            Glow(texture)
        elseif tbl.tinted[name] then
            table.insert(tbl.tinted[name], texture)
        end
    end
    for side, runs in pairs(RUNS) do
        for _, run in ipairs(runs) do
            local a = run[1]
            while a < run[2] - 0.01 do
                local turn = math.floor((a - STRIP_FROM) / STRIP_LEN)
                local start = STRIP_FROM + turn * STRIP_LEN
                local b = math.min(run[2], start + STRIP_LEN)
                for name in pairs(STRIP_ACROSS) do
                    Strip(name, side, a, b, (a - start) / STRIP_LEN, (b - start) / STRIP_LEN)
                end
                a = b
            end
        end
    end

    -- Sights in the rails.
    local function Sight(x, y, turned, n)
        local sight = Piece("diamond", x - SIGHT / 2, y - SIGHT / 2, SIGHT, SIGHT, PIECE_LEVEL.diamond)
        sight.n, sight.x, sight.y, sight.size = n, x, y, SIGHT
        if turned then
            sight.uv = { 0, 1, 1, 1, 0, 0, 1, 0 }
            sight:SetTexCoord(unpack(sight.uv))
        end
        table.insert(tbl.tinted.diamond, sight)
    end
    for _, i in ipairs({ 1, 2, 3, 5, 6, 7 }) do
        Sight(W * i / 8, -18, false, i)
        Sight(W * i / 8, H + 18, false, i)
    end
    for i = 1, 3 do
        Sight(-18, H * i / 4, true, i)
        Sight(W + 18, H * i / 4, true, i)
    end

    function tbl:Paint(deck)
        local theme = pooltable.THEMES[deck] or pooltable.THEMES.tavern
        if self.deck == deck then return end
        self.deck = deck
        ns.SurfacePaint(self.cloth, theme.cloth, (W + 2 * CUSH) * k, (H + 2 * CUSH) * k)
        local tint = theme.tint or { 1, 1, 1 }
        self.cloth:SetVertexColor(tint[1], tint[2], tint[3], 1)
        local function Tint(name, color, scale)
            for _, texture in ipairs(self.tinted[name]) do
                texture:SetVertexColor(math.min(1, color[1] * scale), math.min(1, color[2] * scale),
                    math.min(1, color[3] * scale), 1)
            end
        end
        -- Rails of a table's own come with their pocket corners drawn in, so the caps hide.
        local art = theme.art
        for _, name in ipairs({ "rail", "diamond" }) do
            for _, texture in ipairs(self.tinted[name]) do
                local path = TABLE .. (art and (art .. "\\") or "") .. texture.piece
                if texture.path ~= path then
                    texture.path = path
                    parts.Art(texture, path)
                    if texture.uv then texture:SetTexCoord(unpack(texture.uv)) end
                end
            end
        end
        for _, texture in ipairs(self.tinted.caps) do texture:SetShown(not art) end
        local size = theme.sightSize or SIGHT
        for _, sight in ipairs(self.tinted.diamond) do
            sight:SetBlendMode(theme.sights and "ADD" or "BLEND")
            if sight.size ~= size then
                sight.size = size
                sight:SetSize(size * self.k, size * self.k)
                sight:ClearAllPoints()
                self.place(sight, (sight.x - size / 2) * self.k, (sight.y - size / 2) * self.k)
            end
        end
        if art then
            Tint("rail", { 1, 1, 1 }, 1)
            Tint("diamond", { 1, 1, 1 }, 1)
            if theme.sights then
                for _, sight in ipairs(self.tinted.diamond) do
                    local c = theme.sights[sight.n % #theme.sights + 1]
                    sight:SetVertexColor(c[1], c[2], c[3], 1)
                end
            end
        else
            Tint("rail", theme.rail, 1.25)
            Tint("caps", theme.trim, 1)
            Tint("diamond", theme.diamond, 1)
        end
        Tint("cushion", theme.cushion, 1.16)
        for _, texture in ipairs(self.tinted.glow) do texture:SetShown(theme.glow ~= nil) end
        if theme.glow then Tint("glow", theme.glow, 1) end
    end

    return tbl
end
