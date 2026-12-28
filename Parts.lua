local addonName, ns = ...
local style = ns.style

local parts = {}
ns.parts = parts

local REST = { 0.81, 0.78, 0.85 }
local OPEN = { 0.93, 0.91, 0.87 }
local painters = {}

style.Configure({ default = "Soulstone" })

-- Tinted icons stay visible even when a theme color is dark.
function parts.Legible(color)
    local light = 0.2126 * color[1] + 0.7152 * color[2] + 0.0722 * color[3]
    if light >= 0.45 then
        return color
    end
    local t = (0.45 - light) / (1 - light)
    return { color[1] + (1 - color[1]) * t, color[2] + (1 - color[2]) * t, color[3] + (1 - color[3]) * t }
end

function parts.OnRepaint(callback)
    painters[#painters + 1] = callback
end

style.OnApply(function()
    for _, callback in ipairs(painters) do
        callback()
    end
end)

-- Color sweeps: a bar that fills uncovers its flavor's colors, dark to bright.
local SWEEPS = {
    ["Soulstone"] = "#5A3AA8 #7E57D6 #A97FFA #D080EC #F277C6 #FF7596 #FF8E78 #FFAA72 #FFC87E #FFE09C #FFF3CF",
    ["Mali"] = "#4D3373 #8A6CC4 #B898EE #DBA3B4 #F29E3B #FFC46B #FFE6B8",
    ["Jazz 92"] = "#A8007C #E700FF #8A4DFF #0095F2 #00D0E0 #00FFBB",
    ["Eldritch"] = "#1F4F18 #4A9A28 #8FE63A #B8EC52 #D4F070 #F4FFCC",
    ["Terminal"] = "#0E4A24 #1F8F4A #4CD97B #7FE0A0 #A6FFBF #E8FFF0",
    ["Amber CRT"] = "#5A3200 #B36A00 #FFB000 #FFC85C #FFD98A #FFF4DA",
    ["Rave 99"] = "#C01A78 #FF3FA4 #B45CFF #4FA8FF #3FF0FF #7DFFA0 #C6FF3F",
    ["Trance State"] = "#3A2BB0 #7A5CF0 #B18CFF #7FA8FF #4FC3FF #8FE9FF #E6FBFF",
    ["Midnight"] = "#2F3F86 #5273D0 #7AA2F7 #9A9EF7 #BB9AF7 #E2D4FF",
    ["Ember"] = "#6A160A #C23A18 #FF5A2C #FF8C42 #FFB04E #FFD166 #FFF1C4",
    ["Graphite"] = "#1F3550 #2B6AA8 #3D9CF0 #8CC8FF #BCD6EE #E6E8EC",
    ["Rosewater"] = "#6E2648 #B8527E #F28FB0 #F6AEC4 #FFD1DC #FFF2F0",
}
local SWEEP_STEP = 2

local function Mix(a, b, t)
    return { a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t, a[3] + (b[3] - a[3]) * t }
end

-- A preset's own sweep, or one built from someone's own accent and secondary.
function parts.SweepColors()
    for _, preset in ipairs(style.presets) do
        local list = SWEEPS[preset.name]
        if list and style.ColorsMatch(preset.colors) then
            local stops = {}
            for hex in list:gmatch("#(%x+)") do
                stops[#stops + 1] = { tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255 }
            end
            return stops
        end
    end
    local accent, secondary = style.Color("accent"), style.Color("secondary")
    local black = { 0, 0, 0 }
    return { Mix(black, accent, 0.4), Mix(black, accent, 0.7), accent, Mix(accent, secondary, 0.6), Mix(secondary, { 1, 1, 1 }, 0.5) }
end

local function SweepAt(stops, t)
    local spot = math.max(0, math.min(1, t)) * (#stops - 1)
    local index = math.min(math.floor(spot), #stops - 2)
    return Mix(stops[index + 1], stops[index + 2], spot - index)
end
parts.SweepAt = SweepAt

-- A dark, greyer copy of a sweep colour, keep of the way from base toward it.
function parts.SweepGray(c, base, keep)
    local grey = (c[1] + c[2] + c[3]) / 3
    local muted = Mix({ grey, grey, grey }, c, 0.45)
    return Mix(base, muted, keep)
end

-- Lays a sweep over a bar's track. The colors stay put and a cover in the
-- track's color hides what hasn't filled yet; a thin light tip marks the edge,
-- with a soft glow behind it in the sweep's color at that spot.
function parts.SweepBar(parent, track, width, height, trackColor)
    local bar = { slices = {}, amount = 0 }
    for x = 0, width - 1, SWEEP_STEP do
        local slice = parent:CreateTexture(nil, "ARTWORK", nil, 1)
        slice:SetPoint("BOTTOMLEFT", track, "BOTTOMLEFT", x, 0)
        slice:SetSize(math.min(SWEEP_STEP, width - x), height)
        bar.slices[#bar.slices + 1] = slice
    end
    bar.cover = parent:CreateTexture(nil, "ARTWORK", nil, 2)
    bar.cover:SetColorTexture(trackColor[1], trackColor[2], trackColor[3], 1)
    bar.cover:SetPoint("BOTTOMRIGHT", track, "BOTTOMRIGHT", 0, 0)
    bar.glow = parent:CreateTexture(nil, "ARTWORK", nil, 3)
    parts.Art(bar.glow, style.MEDIA .. "cards\\room-glow")
    bar.glow:SetSize(44, 22)
    bar.tip = parent:CreateTexture(nil, "ARTWORK", nil, 4)
    bar.tip:SetColorTexture(1, 0.98, 0.95, 0.9)
    bar.tip:SetSize(2, height)

    function bar:Paint()
        self.stops = parts.SweepColors()
        for i, slice in ipairs(self.slices) do
            local c = SweepAt(self.stops, ((i - 1) * SWEEP_STEP + SWEEP_STEP / 2) / width)
            slice:SetColorTexture(c[1], c[2], c[3], 1)
        end
        self:SetFill(self.amount)
    end

    function bar:SetFill(amount)
        amount = math.max(0, math.min(1, amount or 0))
        self.amount = amount
        local filled = width * amount
        self.cover:SetShown(amount < 1)
        self.cover:SetSize(math.max(1, width - filled), height)
        local lit = amount > 0
        self.tip:SetShown(lit)
        self.glow:SetShown(lit)
        if not lit then return end
        local c = SweepAt(self.stops, amount)
        self.glow:SetVertexColor(c[1], c[2], c[3], 0.6)
        self.glow:ClearAllPoints()
        self.glow:SetPoint("CENTER", track, "LEFT", filled, 0)
        self.tip:ClearAllPoints()
        self.tip:SetPoint("BOTTOMLEFT", track, "BOTTOMLEFT", math.max(0, math.min(width - 2, filled - 1)), 0)
    end

    bar:Paint()
    parts.OnRepaint(function() bar:Paint() end)
    return bar
end

function parts.Button(parent, text, width)
    local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    button:SetSize(width, 22)
    button:SetText(text)
    style.Button(button)
    return button
end

function parts.Text(parent, object)
    local text = parent:CreateFontString(nil, "OVERLAY", object)
    style.Text(text, object)
    text:SetJustifyH("LEFT")
    return text
end

-- Our art is drawn at 64 px and shown much smaller. Trilinear filtering
-- shrinks it from pre-made smaller copies instead of blending pixels on the
-- fly, which keeps thin rings and letters crisp at small sizes.
local trilinear = true

-- Our pictures ship as PNG, and the game only finds a PNG when the path says so.
-- The kit's line icons stay TGA.
local ICONS = style.MEDIA .. "icons\\"
function parts.File(path)
    if type(path) == "string" and path:sub(1, #style.MEDIA) == style.MEDIA
        and path:sub(1, #ICONS) ~= ICONS and not path:find("%.%w+$") then
        return path .. ".png"
    end
    return path
end

function parts.Art(texture, path)
    path = parts.File(path)
    if trilinear then
        local ok = pcall(texture.SetTexture, texture, path, "CLAMP", "CLAMP", "TRILINEAR")
        if ok then
            return
        end
        trilinear = false
    end
    texture:SetTexture(path)
end

function parts.Icon(parent, name, size, role)
    local icon = parent:CreateTexture(nil, "ARTWORK")
    icon:SetSize(size, size)
    parts.Art(icon, style.Icon(name))
    icon.role = role or "rest"
    function icon:Paint()
        local color = REST
        if self.role == "accent" then
            color = parts.Legible(style.Color("accent"))
        elseif self.role == "border" then
            color = parts.Legible(style.Color("border"))
        elseif self.role == "open" then
            color = OPEN
        end
        self:SetVertexColor(color[1], color[2], color[3])
    end
    icon:Paint()
    parts.OnRepaint(function() icon:Paint() end)
    return icon
end

-- A first-initial circle in the player's class color.
local TOKEN_DARK = { 0.06, 0.05, 0.08 }
-- An open seat is the same everywhere: mint, whatever the theme or class colours.
local MINT, MINT_MARK, EDGE = { 0.28, 0.93, 0.69 }, { 0.03, 0.16, 0.11 }, { 0.04, 0.12, 0.09 }
-- An open seat's token is a little smaller than a player's, with a tight glow.
local OPEN, HALO = 0.82, 1.32
local avatars = setmetatable({}, { __mode = "k" })

-- Accented capitals use the plain letter's token.
local PLAIN = {}
for letters, plain in pairs({ ["ÀÁÂÃÄÅàáâãäå"] = "a", ["Çç"] = "c", ["ÈÉÊËèéêë"] = "e", ["ÌÍÎÏìíîï"] = "i",
    ["Ññ"] = "n", ["ÒÓÔÕÖØòóôõöø"] = "o", ["ÙÚÛÜùúûü"] = "u", ["Ýý"] = "y" }) do
    for char in letters:gmatch("[\194-\244][\128-\191]*") do
        PLAIN[char] = plain
    end
end

local function LetterArt(name)
    local initial = ns.Initial(name)
    local plain = initial:match("^%a$") and initial:lower() or PLAIN[initial]
    return style.MEDIA .. "letters\\letter-" .. (plain or "unknown")
end

function ns.BadgeRings()
    return not (ns.db and ns.db.badgeRings == false)
end

function ns.SetBadgeRings(on)
    ns.db.badgeRings = on and true or false
    for avatar in pairs(avatars) do
        avatar:SetPlayer(avatar.name)
    end
    ns.Notify("BADGES")
end

-- A player's initial on a token in their class color. The letters are drawn
-- art, centered on their own shape, so they sit true at any size.
function parts.Avatar(parent, size)
    local avatar = CreateFrame("Frame", nil, parent)
    avatar:SetSize(size, size)
    avatar.disc = avatar:CreateTexture(nil, "ARTWORK", nil, 1)
    avatar.disc:SetAllPoints()
    parts.Art(avatar.disc, style.Icon("disc"))
    avatar.badgeRing = avatar:CreateTexture(nil, "ARTWORK", nil, 2)
    avatar.badgeRing:SetAllPoints()
    parts.Art(avatar.badgeRing, style.MEDIA .. "letters\\token-ring")
    avatar.letter = avatar:CreateTexture(nil, "ARTWORK", nil, 3)
    avatar.letter:SetAllPoints()
    -- The open-seat look: a soft mint halo and a dark edge around a mint token with a dark plus.
    avatar.halo = avatar:CreateTexture(nil, "BACKGROUND", nil, 1)
    local open = math.floor(size * OPEN + 0.5)
    avatar.halo:SetSize(open * HALO, open * HALO)
    avatar.halo:SetPoint("CENTER")
    parts.Art(avatar.halo, style.MEDIA .. "lobby\\seat-halo")
    avatar.halo:SetVertexColor(MINT[1], MINT[2], MINT[3], 0.75)
    avatar.edge = avatar:CreateTexture(nil, "ARTWORK", nil, 0)
    avatar.edge:SetSize(open + 3, open + 3)
    avatar.edge:SetPoint("CENTER")
    parts.Art(avatar.edge, style.MEDIA .. "lobby\\seat-edge")
    avatar.edge:SetVertexColor(EDGE[1], EDGE[2], EDGE[3], 1)
    avatar.plus = avatar:CreateTexture(nil, "ARTWORK", nil, 4)
    avatar.plus:SetSize(math.floor(open * 0.62 + 0.5), math.floor(open * 0.62 + 0.5))
    avatar.plus:SetPoint("CENTER")
    parts.Art(avatar.plus, style.Icon("plus"))
    avatar.plus:SetVertexColor(MINT_MARK[1], MINT_MARK[2], MINT_MARK[3], 1)
    avatars[avatar] = true
    function avatar:SetPlayer(name)
        self.name = name
        self.halo:SetShown(not name)
        self.edge:SetShown(not name)
        self.plus:SetShown(not name)
        self.disc:ClearAllPoints()
        if not name then
            self.disc:SetSize(open, open)
            self.disc:SetPoint("CENTER")
            self.disc:Show()
            self.disc:SetVertexColor(MINT[1], MINT[2], MINT[3], 1)
            self.badgeRing:Hide()
            self.letter:Hide()
            return
        end
        local r, g, b = ns.ClassColor(name)
        self.disc:SetAllPoints()
        self.disc:Show()
        self.letter:Show()
        parts.Art(self.letter, LetterArt(name))
        if ns.BadgeRings() then
            self.disc:SetVertexColor(TOKEN_DARK[1], TOKEN_DARK[2], TOKEN_DARK[3], 1)
            self.badgeRing:SetVertexColor(r, g, b)
            self.badgeRing:Show()
            self.letter:SetVertexColor(r, g, b)
        else
            self.disc:SetVertexColor(r, g, b, 1)
            self.badgeRing:Hide()
            self.letter:SetVertexColor(TOKEN_DARK[1], TOKEN_DARK[2], TOKEN_DARK[3])
        end
    end
    avatar:SetPlayer(nil)
    return avatar
end

local SEAT_ANGLES = {
    [1] = { 90 },
    [2] = { 180, 0 },
    [3] = { 90, 210, 330 },
    [4] = { 90, 180, 270, 0 },
}

local function SeatAngles(count)
    if SEAT_ANGLES[count] then
        return SEAT_ANGLES[count]
    end
    local angles = {}
    for index = 1, count do
        angles[index] = 90 + (index - 1) * 360 / count
    end
    return angles
end

-- An open seat lights up in the accent colour under the mouse.
function parts.Mint(texture, alpha)
    texture:SetVertexColor(MINT[1], MINT[2], MINT[3], alpha)
end

-- An open seat's halo brightens under the mouse, and so do a darts spot's footprints.
function parts.LightSeat(seat, on)
    seat.avatar.halo:SetVertexColor(MINT[1], MINT[2], MINT[3], on and 1 or 0.75)
    if seat.prints then seat.prints:SetVertexColor(MINT[1], MINT[2], MINT[3], on and 1 or 0.8) end
end

-- Each game's own colour, behind its icon in the lobby list.
local GAME_COLORS = {
    holdem = { 0.16, 0.48, 0.27 }, spades = { 0.27, 0.29, 0.66 }, hearts = { 0.66, 0.17, 0.21 },
    thirtyone = { 0.72, 0.5, 0.12 }, billiards = { 0.1, 0.48, 0.5 }, chess = { 0.46, 0.3, 0.18 },
    darts = { 0.8, 0.38, 0.1 }, shuffleboard = { 0.62, 0.42, 0.16 },
}

-- What a table is and who's at it, shown over its picture.
function parts.TableTip(owner, t, canSit, hint)
    if not t then return end
    local names, open = {}, 0
    for _, seated in ipairs(t.seats) do
        if seated then
            names[#names + 1] = ns.IsMe(seated) and "You" or ns.FirstName(seated)
        else
            open = open + 1
        end
    end
    local lines = { #names > 0 and table.concat(names, " vs ") or "Nobody seated yet" }
    local rules = ns.TableRulesLabel(t.game, t.rules, t.mode)
    if rules then lines[#lines + 1] = rules end
    if open > 0 and canSit then
        lines[#lines + 1] = (open == 1 and "1 seat open" or (open .. " seats open")) .. ", click one to sit."
    end
    if hint then lines[#lines + 1] = hint end
    local game = ns.games[t.game]
    ns.ui.Tip(owner, game and ns.GameLabel(t.game, t.mode) or "A game you don't have yet", table.concat(lines, "\n"))
end

-- A table seen from above: the game on the tabletop and a seat each side.
-- Empty seats show a plus, and clicking one sits you down.
function parts.TablePicture(parent, size)
    local picture = CreateFrame("Frame", nil, parent)
    picture:SetSize(size, size)
    picture:EnableMouse(true)
    local topSize = math.floor(size * 0.44 + 0.5)
    picture.top = picture:CreateTexture(nil, "BORDER")
    picture.top:SetSize(topSize, topSize)
    picture.top:SetPoint("CENTER")
    parts.Art(picture.top, style.Icon("disc"))
    picture.rim = parts.Icon(picture, "ring", topSize, "border")
    picture.rim:SetPoint("CENTER")
    picture.game = picture:CreateTexture(nil, "ARTWORK")
    picture.game:SetSize(math.floor(topSize * 0.62 + 0.5), math.floor(topSize * 0.62 + 0.5))
    picture.game:SetPoint("CENTER")
    picture.seats = {}
    function picture:Paint()
        local color = self.table and GAME_COLORS[self.table.game] or style.Color("selection")
        self.top:SetVertexColor(color[1], color[2], color[3])
        self.game:SetVertexColor(0.96, 0.94, 0.9)
    end
    local function Tip(owner) parts.TableTip(owner, picture.table, picture.canSit) end
    picture:SetScript("OnEnter", Tip)
    picture:SetScript("OnLeave", function() GameTooltip:Hide() end)
    function picture:SetTable(t, onSeat)
        self.table, self.canSit = t, onSeat ~= nil
        local game = ns.games[t.game]
        parts.Art(self.game, style.Icon(game and game.icon or "table"))
        self:Paint()
        local angles = SeatAngles(#t.seats)
        local seatSize = math.floor(size * (#t.seats > 2 and 0.26 or 0.34) + 0.5)
        for index, seated in ipairs(t.seats) do
            local seat = self.seats[index]
            if seat and seat.size ~= seatSize then
                seat:SetSize(seatSize, seatSize)
                seat.avatar:SetSize(seatSize, seatSize)
                seat.size = seatSize
            end
            if not seat then
                seat = CreateFrame("Button", nil, self)
                seat:SetSize(seatSize, seatSize)
                seat.avatar = parts.Avatar(seat, seatSize)
                seat.size = seatSize
                seat.avatar:SetPoint("CENTER")
                seat.plus = seat.avatar.plus
                seat:SetScript("OnEnter", function(self)
                    parts.LightSeat(self, true)
                    Tip(self)
                end)
                seat:SetScript("OnLeave", function(self)
                    parts.LightSeat(self, false)
                    GameTooltip:Hide()
                end)
                self.seats[index] = seat
            end
            local angle = math.rad(angles[index])
            local radius = size * (#t.seats > 2 and 0.39 or 0.36)
            seat:ClearAllPoints()
            seat:SetPoint("CENTER", self, "CENTER", radius * math.cos(angle), radius * math.sin(angle))
            seat.avatar:SetPlayer(seated or nil)
            seat.plus:SetShown(not seated)
            seat.index = index
            seat:SetScript("OnClick", function()
                if not seated and onSeat then onSeat(index) end
            end)
            seat:Show()
        end
        for index = #t.seats + 1, #self.seats do
            self.seats[index]:Hide()
        end
    end
    picture:Paint()
    parts.OnRepaint(function() picture:Paint() end)
    return picture
end

-- A move list in rows of number, first player's move, second player's move,
-- with the newest move marked and a result line at the end. It follows the
-- game unless the player has scrolled back to look.
local ROW, LIST_TOP = 18, 26
local LIST_TEXT = { 0.9, 0.88, 0.84 }

function parts.MoveList(parent, width, height)
    local list = CreateFrame("Frame", nil, parent)
    list:SetSize(width, height)
    style.Panel(list, 0.5)
    list.title = list:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    style.Font(list.title, 11, "medium")
    list.title:SetPoint("TOPLEFT", 10, -8)
    list.title:SetText("Moves")
    local view = height - LIST_TOP - 6
    local moves = CreateFrame("ScrollFrame", nil, list)
    moves:SetPoint("TOPLEFT", 4, -LIST_TOP)
    moves:SetSize(width - 8, view)
    moves.content = CreateFrame("Frame", nil, moves)
    moves.content:SetSize(width - 8, view)
    moves:SetScrollChild(moves.content)
    moves.rows, moves.offset, moves.view = {}, 0, view
    moves:EnableMouseWheel(true)
    function moves:ScrollTo(offset)
        self.offset = math.max(0, math.min(offset, self.range or 0))
        self:SetVerticalScroll(self.offset)
    end
    moves:SetScript("OnMouseWheel", function(self, delta)
        self:ScrollTo(self.offset - delta * ROW * 2)
    end)
    list.moves = moves
    local column = math.floor((width - 38) / 2)

    local function Row(index)
        local row = moves.rows[index]
        if row then
            return row
        end
        row = CreateFrame("Frame", nil, moves.content)
        row:SetSize(width - 8, ROW)
        row:SetPoint("TOPLEFT", 0, -(index - 1) * ROW)
        row.shade = row:CreateTexture(nil, "BACKGROUND")
        row.shade:SetAllPoints()
        row.shade:SetColorTexture(1, 1, 1, index % 2 == 0 and 0.035 or 0)
        row.number = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.number:SetPoint("LEFT", 0, 0)
        row.number:SetWidth(24)
        row.number:SetJustifyH("RIGHT")
        row.number:SetTextColor(0.55, 0.53, 0.58)
        row.cells = {}
        for side = 1, 2 do
            local cell = CreateFrame("Frame", nil, row)
            cell:SetSize(column - 2, ROW)
            cell:SetPoint("LEFT", 30 + (side - 1) * column, 0)
            cell.mark = cell:CreateTexture(nil, "BORDER")
            cell.mark:SetAllPoints()
            cell.text = cell:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            cell.text:SetPoint("LEFT", 4, 0)
            cell.text:SetPoint("RIGHT", -2, 0)
            cell.text:SetJustifyH("LEFT")
            cell.text:SetWordWrap(false)
            row.cells[side] = cell
        end
        row.result = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.result:SetPoint("LEFT", 6, 0)
        row.result:SetPoint("RIGHT", -6, 0)
        row.result:SetJustifyH("CENTER")
        moves.rows[index] = row
        return row
    end

    -- count moves, each drawn by Format(ply, color); result is the closing line, if any.
    function list:Fill(count, Format, result)
        local following = moves.offset >= (moves.range or 0) - 1
        local accent = parts.Legible(style.Color("accent"))
        local full = math.ceil(count / 2)
        local rows = full + (result and 1 or 0)
        for index = 1, math.max(rows, #moves.rows) do
            local row = Row(index)
            row:SetShown(index <= rows)
            if index <= full then
                row.number:SetText(index .. ".")
                row.result:SetText("")
                for side = 1, 2 do
                    local cell = row.cells[side]
                    local ply = (index - 1) * 2 + side
                    local latest = ply == count
                    local color = latest and accent or LIST_TEXT
                    cell.text:SetText(ply <= count and Format(ply, color) or "")
                    cell.text:SetTextColor(color[1], color[2], color[3])
                    cell.mark:SetColorTexture(accent[1], accent[2], accent[3], 0.16)
                    cell.mark:SetShown(latest)
                end
            elseif index == rows and result then
                row.number:SetText("")
                for side = 1, 2 do
                    row.cells[side].text:SetText("")
                    row.cells[side].mark:Hide()
                end
                row.result:SetText(result)
                row.result:SetTextColor(accent[1], accent[2], accent[3])
            end
        end
        moves.content:SetHeight(math.max(moves.view, rows * ROW))
        moves.range = math.max(0, rows * ROW - moves.view)
        moves:ScrollTo(following and moves.range or moves.offset)
    end
    return list
end

-- A small options menu that floats above everything, opened from a gear button.
-- It stays out of its window's stack, which caps how high a child can sit.
function parts.Menu(window, gear, width)
    local menu = CreateFrame("Frame", nil, UIParent)
    menu:SetFrameStrata("FULLSCREEN_DIALOG")
    menu:SetToplevel(true)
    menu:SetClampedToScreen(true)
    style.ScaleWindow(menu)
    menu:EnableMouse(true)
    style.Panel(menu)
    menu:Hide()
    menu:SetPoint("TOPRIGHT", gear, "BOTTOMRIGHT", 0, -4)
    menu.width, menu.refresh, menu.items = width or 260, {}, {}
    -- Each row knows its height and how to place itself; a row with a "when"
    -- shows only while it applies, and the rest close up around it.
    local function Row(height, when, place, ...)
        local row = { height = height, when = when, place = place, regions = { ... } }
        menu.items[#menu.items + 1] = row
        return row
    end
    function menu:AddCheck(label, get, set, when)
        local check = CreateFrame("CheckButton", nil, self, "UICheckButtonTemplate")
        style.Check(check)
        check:SetScript("OnClick", function(box) set(box:GetChecked() and true or false) end)
        local text = ns.ui.Label(self, label, 40, 0)
        Row(26, when, function(y)
            check:SetPoint("TOPLEFT", 8, y)
            text:SetPoint("TOPLEFT", 40, y - 9)
        end, check, text)
        table.insert(self.refresh, function() check:SetChecked(get() and true or false) end)
        return check
    end
    function menu:AddDropdown(label, entries, get, set, when)
        local text = ns.ui.Label(self, label, 12, 0, "GameFontNormalSmall")
        local dropdown = ns.ui.Dropdown(self, self.width - 24, entries, get, set)
        Row(48, when, function(y)
            text:SetPoint("TOPLEFT", 12, y - 2)
            dropdown:SetPoint("TOPLEFT", 12, y - 18)
        end, text, dropdown)
        table.insert(self.refresh, function() dropdown:Update() end)
        return dropdown
    end
    function menu:AddHeading(label)
        local text = ns.ui.Label(self, label, 12, 0, "GameFontNormalSmall")
        Row(20, nil, function(y) text:SetPoint("TOPLEFT", 12, y - 2) end, text)
    end
    function menu:AddDivider(when)
        local divider = self:CreateTexture(nil, "ARTWORK")
        divider:SetColorTexture(1, 1, 1, 0.08)
        divider:SetSize(self.width - 24, 1)
        Row(10, when, function(y) divider:SetPoint("TOPLEFT", 12, y - 4) end, divider)
    end
    -- A row that opens something: an icon, a title, a line about it, and a chevron.
    function menu:AddEntry(label, detail, onClick, icon)
        local button = CreateFrame("Button", nil, self)
        button:SetSize(self.width - 16, 46)
        button.back = button:CreateTexture(nil, "BACKGROUND")
        button.back:SetAllPoints()
        button.back:SetColorTexture(1, 1, 1, 0)
        button.icon = button:CreateTexture(nil, "ARTWORK")
        button.icon:SetSize(20, 20)
        button.icon:SetPoint("LEFT", 10, 0)
        button.icon:SetTexture(style.Icon(icon))
        button.title = parts.Text(button, "GameFontHighlight")
        button.title:SetPoint("TOPLEFT", 40, -7)
        button.title:SetText(label)
        button.detail = parts.Text(button, "GameFontHighlightSmall")
        button.detail:SetPoint("TOPLEFT", 40, -26)
        button.detail:SetPoint("RIGHT", -28, 0)
        button.detail:SetWordWrap(false)
        button.chevron = button:CreateTexture(nil, "ARTWORK")
        button.chevron:SetSize(12, 12)
        button.chevron:SetPoint("RIGHT", -10, 0)
        button.chevron:SetTexture(style.Icon("chevron-right"))
        button.chevron:SetVertexColor(0.7, 0.66, 0.76)
        button:SetScript("OnEnter", function(b) b.back:SetColorTexture(1, 1, 1, 0.07) end)
        button:SetScript("OnLeave", function(b) b.back:SetColorTexture(1, 1, 1, 0) end)
        button:SetScript("OnClick", function()
            self:Hide()
            onClick()
        end)
        Row(50, nil, function(y) button:SetPoint("TOPLEFT", 8, y) end, button)
        table.insert(self.refresh, function()
            local text, color, tint = detail()
            button.detail:SetText(text)
            color = color or { 0.75, 0.73, 0.8 }
            button.detail:SetTextColor(color[1], color[2], color[3])
            tint = tint or { 0.84, 0.81, 0.9 }
            button.icon:SetVertexColor(tint[1], tint[2], tint[3])
        end)
        return button
    end
    function menu:AddButton(label, onClick)
        local button = parts.Button(self, label, 100)
        button:SetScript("OnClick", function()
            self:Hide()
            onClick()
        end)
        Row(34, nil, function(y) button:SetPoint("TOPLEFT", 12, y - 2) end, button)
        return button
    end
    function menu:Layout()
        local y = -10
        for _, row in ipairs(self.items) do
            local shown = not row.when or row.when()
            for _, region in ipairs(row.regions) do region:SetShown(shown) end
            if shown then
                for _, region in ipairs(row.regions) do region:ClearAllPoints() end
                row.place(y)
                y = y - row.height
            end
        end
        self:SetSize(self.width, -y + 6)
    end
    function menu:Refresh()
        self:Layout()
        for _, refresh in ipairs(self.refresh) do refresh() end
    end
    function menu:Finish()
        self:Layout()
        style.Prime(self)
    end
    menu:HookScript("OnShow", function(self) self:Refresh() end)
    menu:HookScript("OnShow", function() style.SetIconActive(gear, true) end)
    menu:HookScript("OnHide", function() style.SetIconActive(gear, false) end)
    gear:SetScript("OnClick", function() menu:SetShown(not menu:IsShown()) end)
    window:HookScript("OnHide", function() menu:Hide() end)
    return menu
end

-- Flavor, raised over whatever opened it.
function parts.OpenFlavor()
    local flavor = _G[addonName .. "Flavor"]
    if flavor and flavor:IsShown() then
        ns.ui.Front(flavor)
    else
        ns.ToggleFlavor()
    end
end

-- Chat uses the game's chat font, which covers every language players type in.
-- The log sits at the bottom of the space it's given and is only as tall as the
-- whole lines that fit, so the top line is never cut in half; callers place it
-- like any frame, and the spare sliver stays empty above it.
function parts.ChatLog(parent)
    local box = CreateFrame("Frame", nil, parent)
    local log = CreateFrame("ScrollingMessageFrame", nil, box)
    log.box = box
    log:SetPoint("BOTTOMLEFT")
    log:SetPoint("BOTTOMRIGHT")
    log.SetPoint = function(_, ...) box:SetPoint(...) end
    log.ClearAllPoints = function() box:ClearAllPoints() end
    function log:Snap()
        local _, size = self:GetFont()
        local spacing = self.GetSpacing and self:GetSpacing()
        local line = (size or 0) + (type(spacing) == "number" and spacing or 0)
        local height = box:GetHeight() or 0
        if line > 0 and height > 0 then self:SetHeight(math.max(line, math.floor(height / line) * line)) end
    end
    box:SetScript("OnSizeChanged", function() log:Snap() end)
    log:SetFontObject(ChatFontNormal)
    log:SetJustifyH("LEFT")
    log:SetFading(false)
    log:SetMaxLines(200)
    log:EnableMouseWheel(true)
    log:SetScript("OnMouseWheel", function(self, delta)
        if delta > 0 then self:ScrollUp() else self:ScrollDown() end
    end)
    function log:Fill(lines)
        self:Clear()
        for _, line in ipairs(lines) do
            self:AddMessage(line)
        end
    end
    return log
end

-- Slash commands typed into our boxes go to the game's own chat box instead.
local function HandToGameChat(text)
    local open = ChatFrame_OpenChat or (ChatFrameUtil and ChatFrameUtil.OpenChat)
    if open then
        open(text, DEFAULT_CHAT_FRAME)
        return true
    end
    ns.Print("Slash commands only work in the game's chat box.")
    return false
end

local focused

-- Chat boxes are sticky: after sending, the box keeps the keyboard so you can
-- keep talking. Enter on an empty box, Esc, or leaving the window gives it back.
function parts.ChatInput(parent, onSend)
    local input = CreateFrame("EditBox", nil, parent)
    input:SetFontObject(ChatFontNormal)
    input:SetHeight(24)
    input:SetAutoFocus(false)
    input:SetMaxBytes(ns.chat.MAX_BYTES)
    style.EditBox(input, "Say something...")
    input:SetScript("OnEnterPressed", function(self)
        local text = self:GetText() or ""
        if text:match("^%s*$") then
            self:SetText("")
            self:ClearFocus()
        elseif text:match("^%s*/") then
            self:SetText("")
            self:ClearFocus()
            HandToGameChat((text:match("^%s*(.-)%s*$")))
        elseif onSend(text) then
            self:SetText("")
        end
    end)
    input:SetScript("OnEscapePressed", function(self)
        self:SetText("")
        self:ClearFocus()
    end)
    input:HookScript("OnEditFocusGained", function(self) focused = self end)
    input:HookScript("OnEditFocusLost", function(self)
        if focused == self then focused = nil end
    end)
    local window = parent
    while window and not window.isMaliWindow and window.GetParent do
        window = window:GetParent()
    end
    input.window = window
    if window then
        window:HookScript("OnHide", function() input:ClearFocus() end)
    end
    return input
end

local function ReleaseChatFocus(window)
    if focused and focused.window ~= window then
        focused:ClearFocus()
    end
end

local function Clamp(value, low, high)
    return math.max(low, math.min(high, value))
end

-- How much of the screen a window can use, in its own units, less a margin.
local function ScreenRoom(window)
    local scale, screen = window:GetEffectiveScale(), UIParent:GetEffectiveScale()
    if not scale or scale <= 0 or not screen then return end
    return UIParent:GetWidth() * screen / scale - 20, UIParent:GetHeight() * screen / scale - 20
end

local resizables = {}

-- Adds a corner grip; onResize(final) runs while dragging and once on release.
-- A window never grows past the screen, so its grip always stays in reach.
function parts.Resizable(window, key, bounds, onResize)
    window:SetResizable(true)
    window.bounds = { bounds[1], bounds[2], bounds[3], bounds[4] }
    function window:ApplyBounds()
        local b = self.bounds
        local maxWidth, maxHeight = b[3], b[4]
        local roomWidth, roomHeight = ScreenRoom(self)
        if roomWidth then
            maxWidth = math.max(b[1], math.min(maxWidth, roomWidth))
            maxHeight = math.max(b[2], math.min(maxHeight, roomHeight))
        end
        if self.SetResizeBounds then
            self:SetResizeBounds(b[1], b[2], maxWidth, maxHeight)
        else
            if self.SetMinResize then self:SetMinResize(b[1], b[2]) end
            if self.SetMaxResize then self:SetMaxResize(maxWidth, maxHeight) end
        end
        local width, height = self:GetWidth(), self:GetHeight()
        local fitWidth, fitHeight = Clamp(width, b[1], maxWidth), Clamp(height, b[2], maxHeight)
        if fitWidth ~= width or fitHeight ~= height then
            self:SetSize(fitWidth, fitHeight)
        end
    end
    function window:SetMinHeight(height)
        self.bounds[2] = height
        self.bounds[4] = math.max(self.bounds[4], height)
        self:ApplyBounds()
    end
    local sizes = ns.charDB and ns.charDB.sizes
    local saved = sizes and sizes[key]
    if saved then
        window:SetSize(saved[1], saved[2])
    end
    window:ApplyBounds()

    local grip = CreateFrame("Button", nil, window)
    grip:SetSize(14, 14)
    grip:SetPoint("BOTTOMRIGHT", -2, 2)
    grip.icon = parts.Icon(grip, "resize", 12)
    grip.icon:SetPoint("CENTER")
    grip:SetScript("OnEnter", function()
        grip.icon.role = "accent"
        grip.icon:Paint()
    end)
    grip:SetScript("OnLeave", function()
        grip.icon.role = "rest"
        grip.icon:Paint()
    end)
    -- The grip drags the size itself rather than leaving it to the game, which
    -- could jump a window to a new size on the first click. The top left corner
    -- stays put, and the size follows the mouse from where it was pressed.
    local function Cursor()
        local x, y = GetCursorPosition()
        local scale = window:GetEffectiveScale()
        return x / scale, y / scale
    end
    local function Resize()
        local drag = grip.drag
        local x, y = Cursor()
        local b = window.bounds
        local width = Clamp(drag.width + x - drag.x, b[1], math.max(b[1], math.min(drag.maxWidth, b[3])))
        local height = Clamp(drag.height + drag.y - y, b[2], math.max(b[2], math.min(drag.maxHeight, b[4])))
        if width ~= window:GetWidth() or height ~= window:GetHeight() then window:SetSize(width, height) end
    end
    local Finish
    local function Drag()
        if IsMouseButtonDown and not IsMouseButtonDown("LeftButton") then
            Finish()
        else
            Resize()
        end
    end
    grip:SetScript("OnMouseDown", function(_, button)
        if button and button ~= "LeftButton" then return end
        local left, top = window:GetLeft(), window:GetTop()
        if not left or not top then return end
        window:ClearAllPoints()
        window:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
        local x, y = Cursor()
        local screen = UIParent:GetEffectiveScale() / window:GetEffectiveScale()
        grip.drag = { x = x, y = y, width = window:GetWidth(), height = window:GetHeight(),
            maxWidth = UIParent:GetWidth() * screen - left, maxHeight = top }
        grip:SetScript("OnUpdate", Drag)
    end)
    -- Letting go ends it, and so does the window closing mid-drag.
    function Finish()
        local dragged = grip.drag ~= nil
        grip.drag = nil
        grip:SetScript("OnUpdate", nil)
        if ns.charDB then
            ns.charDB.sizes = ns.charDB.sizes or {}
            ns.charDB.sizes[key] = { math.floor(window:GetWidth() + 0.5), math.floor(window:GetHeight() + 0.5) }
        end
        -- A window that keeps its place keeps the corner it was sized from.
        local placed = dragged and window:GetScript("OnDragStop")
        if placed then placed(window) end
        style.Resnap()
        onResize(true)
    end
    grip:SetScript("OnMouseUp", function()
        if grip.drag then Resize() end
        Finish()
    end)
    grip:SetScript("OnHide", function()
        if grip.drag then Finish() end
    end)
    window.grip = grip
    window:HookScript("OnSizeChanged", function() onResize(false) end)
    window:HookScript("OnShow", function(self) self:ApplyBounds() end)
    resizables[#resizables + 1] = window
    return window
end

-- A new resolution or UI scale can leave a window bigger than the screen.
local screenWatch = CreateFrame("Frame")
screenWatch:RegisterEvent("DISPLAY_SIZE_CHANGED")
screenWatch:RegisterEvent("UI_SCALE_CHANGED")
screenWatch:SetScript("OnEvent", function()
    for _, window in ipairs(resizables) do window:ApplyBounds() end
end)

function parts.Window(name, width, height, title)
    local window = CreateFrame("Frame", name, UIParent)
    window:SetSize(width, height)
    window:SetPoint("CENTER")
    window:SetMovable(true)
    window:SetClampedToScreen(true)
    window:EnableMouse(true)
    window:RegisterForDrag("LeftButton")
    window:SetScript("OnDragStart", window.StartMoving)
    window:SetScript("OnDragStop", window.StopMovingOrSizing)
    window:Hide()
    style.ScaleWindow(window)
    ns.ui.Skin(window)
    style.Divider(window, -40)
    style.CloseButton(window)
    window.title = ns.ui.Label(window, title, 16, -14, "GameFontNormalLarge")
    window.isMaliWindow = true
    -- Raising the whole tree keeps one window's children from poking through another.
    window:HookScript("OnShow", function(self) ns.ui.Front(self) end)
    window:HookScript("OnMouseDown", function(self)
        ns.ui.Front(self)
        ReleaseChatFocus(self)
    end)
    return window
end

-- The kit's Flavor window raises itself on show and click; this covers the first open.
function ns.ToggleFlavor()
    ns.flavor.Toggle()
    local flavor = _G[addonName .. "Flavor"]
    if flavor and flavor:IsShown() then
        ns.ui.Front(flavor)
    end
end
