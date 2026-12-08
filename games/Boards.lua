local _, ns = ...

-- Board colors shared by every square-board game. Each has light and dark
-- squares, plus the edge color that outlines dark pieces on it.
local boards = {
    { "midnight", "Midnight", { 0.34, 0.41, 0.59 }, { 0.13, 0.16, 0.26 }, { 0.67, 0.78, 1 } },
    { "mali", "Mali", { 0.44, 0.37, 0.55 }, { 0.17, 0.13, 0.24 }, { 0.98, 0.68, 0.33 } },
    { "walnut", "Walnut", { 0.72, 0.55, 0.38 }, { 0.35, 0.22, 0.14 }, { 1, 0.85, 0.62 } },
    { "wood", "Wood", { 0.87, 0.75, 0.59 }, { 0.59, 0.41, 0.27 }, { 1, 0.88, 0.67 } },
    { "slate", "Slate", { 0.58, 0.62, 0.67 }, { 0.27, 0.30, 0.35 }, { 0.85, 0.92, 1 } },
    { "marble", "Marble", { 0.84, 0.84, 0.84 }, { 0.5, 0.5, 0.53 }, { 0.95, 0.95, 1 } },
    { "tournament", "Tournament green", { 0.93, 0.93, 0.82 }, { 0.46, 0.59, 0.34 }, { 0.9, 1, 0.78 } },
    { "arcane", "Arcane", { 0.50, 0.39, 0.66 }, { 0.19, 0.11, 0.29 }, { 0.82, 0.66, 1 } },
    { "fel", "Fel", { 0.42, 0.55, 0.36 }, { 0.12, 0.22, 0.12 }, { 0.66, 1, 0.42 } },
    { "ember", "Ember", { 0.70, 0.46, 0.33 }, { 0.30, 0.14, 0.10 }, { 1, 0.72, 0.45 } },
    { "frost", "Frost", { 0.80, 0.87, 0.94 }, { 0.40, 0.53, 0.68 }, { 0.86, 0.95, 1 } },
    { "coral", "Coral", { 0.93, 0.80, 0.74 }, { 0.67, 0.38, 0.38 }, { 1, 0.85, 0.82 } },
}

local byKey = {}
for _, board in ipairs(boards) do
    byKey[board[1]] = board
end

-- Choices for a game's "Board colors" option; "theme" follows Flavor.
function ns.BoardChoices()
    local choices = { { "theme", "Your theme" } }
    for _, board in ipairs(boards) do
        choices[#choices + 1] = { board[1], board[2] }
    end
    return choices
end

function ns.BoardColors(key)
    local board = byKey[key]
    if board then
        return board[3], board[4], board[5]
    end
end

local function Light(color)
    return 0.2126 * color[1] + 0.7152 * color[2] + 0.0722 * color[3]
end

local function Mix(a, b, t)
    return { a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t }
end

-- Light squares, dark squares and the dark pieces' edge for a board choice.
-- "Your theme" builds them from Flavor: light squares from the border color,
-- dark squares from the selection color, kept apart enough to read.
function ns.BoardPalette(key)
    local light, dark, edge = ns.BoardColors(key)
    if light then
        return light, dark, edge
    end
    local style, parts = ns.style, ns.parts
    local border, selection = style.Color("border"), style.Color("selection")
    light = { math.min(1, border[1] * 1.25), math.min(1, border[2] * 1.25), math.min(1, border[3] * 1.25) }
    dark = { selection[1] * 0.72, selection[2] * 0.72, selection[3] * 0.72 }
    while Light(light) < Light(dark) * 1.8 + 0.03 do
        light = Mix(light, { 1, 1, 1 }, 0.08)
    end
    edge = Mix(parts.Legible(style.Color("accent")), { 1, 1, 1 }, 0.35)
    return light, dark, edge
end

-- Table surfaces for the dice games. Most are 256px tiles that repeat under
-- the dice; "whole" ones are a single 512x256 picture cropped to fit, and
-- "theme" leaves the plain Flavor panel.
local surfaces = {
    { "felt-green", "Tavern felt", { 0.08, 0.2, 0.13 } },
    { "felt-crimson", "Crimson felt", { 0.24, 0.05, 0.08 } },
    { "felt-blue", "Royal felt", { 0.06, 0.11, 0.26 } },
    { "felt-violet", "Arcane felt", { 0.16, 0.09, 0.24 } },
    { "goblin", "Goblin casino", { 0.83, 0.67, 0.27 }, "gears" },
    { "oak", "Oak table", { 0.19, 0.11, 0.06 }, "whole" },
    { "felstone", "Fel-scorched stone", { 0.24, 0.59, 0.16 } },
    { "sand", "Desert sand", { 0.4, 0.3, 0.17 } },
    { "ice", "Frozen lake", { 0.59, 0.77, 0.88 } },
}
local surfaceByKey = {}
for _, surface in ipairs(surfaces) do
    surfaceByKey[surface[1]] = surface
end
local TILE, WHOLE_WIDTH, WHOLE_HEIGHT = 256, 512, 256

function ns.SurfaceChoices()
    local choices = {}
    for _, surface in ipairs(surfaces) do
        choices[#choices + 1] = { surface[1], surface[2] }
    end
    choices[#choices + 1] = { "theme", "Your theme" }
    return choices
end

-- Repeat a tile across a texture. A client that won't wrap gets it stretched.
local function Tile(texture, path, width, height)
    if pcall(texture.SetTexture, texture, path, "REPEAT", "REPEAT") then
        texture:SetTexCoord(0, width / TILE, 0, height / TILE)
    else
        texture:SetTexture(path)
        texture:SetTexCoord(0, 1, 0, 1)
    end
end

-- Paints a surface onto one texture of this size; any unknown key gets the first.
-- Stretched, one tile spans the whole width, the way a cloth covers a table.
function ns.SurfacePaint(texture, key, width, height, stretch)
    local surface = surfaceByKey[key] or surfaces[1]
    local path = ns.style.MEDIA .. "surfaces\\" .. surface[1]
    if surface[4] == "whole" then
        ns.parts.Art(texture, path)
        if stretch then
            texture:SetTexCoord(0, 1, 0, 1)
        else
            texture:SetTexCoord(0, math.min(1, width / WHOLE_WIDTH), 0, math.min(1, height / WHOLE_HEIGHT))
        end
    elseif stretch then
        ns.parts.Art(texture, path)
        texture:SetTexCoord(0, 1, 0, math.min(1, height / width))
    else
        Tile(texture, path, width, height)
    end
end

-- Surface choices for a card table, which always has one.
function ns.FeltChoices()
    local choices = { { "deck", "Match the deck" } }
    for _, surface in ipairs(surfaces) do
        choices[#choices + 1] = { surface[1], surface[2] }
    end
    return choices
end

-- A tray the dice sit on; tray:Apply(key) switches surfaces.
function ns.SurfaceTray(parent, width, height)
    local style, parts = ns.style, ns.parts
    local media = style.MEDIA .. "surfaces\\"
    local tray = CreateFrame("Frame", nil, parent)
    tray:SetSize(width, height)
    style.Panel(tray, 0.5)
    tray.surface = tray:CreateTexture(nil, "BACKGROUND", nil, -7)
    tray.surface:SetAllPoints()
    tray.shade = tray:CreateTexture(nil, "BACKGROUND", nil, 0)
    tray.shade:SetAllPoints()
    parts.Art(tray.shade, media .. "shade")
    tray.edges = {}
    for i, points in ipairs({ { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" },
        { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
        local edge = tray:CreateTexture(nil, "BORDER", nil, 7)
        edge:SetPoint(points[1])
        edge:SetPoint(points[2])
        if i <= 2 then edge:SetHeight(2) else edge:SetWidth(2) end
        tray.edges[i] = edge
    end
    tray.gears = {}
    for i, corner in ipairs({ { "TOPLEFT", 6, -6 }, { "TOPRIGHT", -6, -6 }, { "BOTTOMLEFT", 6, 6 }, { "BOTTOMRIGHT", -6, 6 } }) do
        local gear = tray:CreateTexture(nil, "BORDER", nil, 6)
        gear:SetSize(22, 22)
        gear:SetPoint(corner[1], corner[2], corner[3])
        parts.Art(gear, media .. "gear")
        tray.gears[i] = gear
    end

    function tray:Apply(key)
        local surface = surfaceByKey[key]
        if not surface and key ~= "theme" then
            surface = surfaces[1]
            key = surface[1]
        end
        if key == self.key and surface then
            return
        end
        self.key = key
        local textured = surface ~= nil
        self.surface:SetShown(textured)
        self.shade:SetShown(textured)
        for _, gear in ipairs(self.gears) do
            gear:SetShown(textured and surface[4] == "gears")
        end
        for _, edge in ipairs(self.edges) do
            edge:SetShown(textured)
            if textured then edge:SetColorTexture(surface[3][1], surface[3][2], surface[3][3], 1) end
        end
        if textured and surface[4] == "whole" then
            parts.Art(self.surface, media .. key)
            self.surface:SetTexCoord(0, self:GetWidth() / WHOLE_WIDTH, 0, self:GetHeight() / WHOLE_HEIGHT)
        elseif textured then
            Tile(self.surface, media .. key, self:GetWidth(), self:GetHeight())
        end
    end

    return tray
end
