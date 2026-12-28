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
    { "arcane", "Celestial", { 0.50, 0.39, 0.66 }, { 0.19, 0.11, 0.29 }, { 0.82, 0.66, 1 } },
    { "fel", "Eldritch", { 0.42, 0.55, 0.36 }, { 0.12, 0.22, 0.12 }, { 0.66, 1, 0.42 } },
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

-- Surfaces for card tables and billiards cloth. Most are 256px tiles that repeat;
-- "whole" ones are a single picture cropped to fit, measured as 512x256. The first
-- five are the rooms' own tables, then the Lounge's and Eldritch's billiards cloths;
-- plain ones can go on any card table instead.
local surfaces = {
    { "felt-green", "Card Room felt" },
    { "lounge-velvet", "Lounge velvet", "whole" },
    { "ebony", "Tavern ebony", "whole" },
    { "felstone", "Eldritch stone" },
    { "starfield", "Celestial stars", "whole" },
    { "lounge-cloth", "Lounge cloth", "whole" },
    { "eldritch-cloth", "Eldritch cloth", "whole" },
    { "felt-violet", "Violet felt", plain = true },
    { "felt-crimson", "Crimson felt", plain = true },
    { "felt-blue", "Royal felt", plain = true },
}
local surfaceByKey = {}
for _, surface in ipairs(surfaces) do
    surfaceByKey[surface[1]] = surface
end
local TILE, WHOLE_WIDTH, WHOLE_HEIGHT = 256, 512, 256

-- Repeat a tile across a texture. A client that won't wrap gets it stretched.
local function Tile(texture, path, width, height)
    path = ns.parts.File(path)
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
    if surface[3] == "whole" then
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

-- The plain felts, as choices, and whether a key is one of them.
function ns.PlainFelts()
    local choices = {}
    for _, surface in ipairs(surfaces) do
        if surface.plain then choices[#choices + 1] = { surface[1], surface[2] } end
    end
    return choices
end

function ns.IsPlainFelt(key)
    local surface = surfaceByKey[key]
    return surface ~= nil and surface.plain == true
end
