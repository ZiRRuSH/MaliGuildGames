local addonName, ns = ...
local style = ns.style

local parts = {}
ns.parts = parts

local REST = { 0.81, 0.78, 0.85 }
local painters = {}

style.Configure({ default = "Mali" })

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

function parts.Art(texture, path)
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
        end
        self:SetVertexColor(color[1], color[2], color[3])
    end
    icon:Paint()
    parts.OnRepaint(function() icon:Paint() end)
    return icon
end

-- A first-initial circle in the player's class color.
local TOKEN_DARK = { 0.06, 0.05, 0.08 }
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
    avatar.ring = parts.Icon(avatar, "ring", size, "border")
    avatar.ring:SetPoint("CENTER")
    avatars[avatar] = true
    function avatar:SetPlayer(name)
        self.name = name
        if not name then
            self.disc:Hide()
            self.badgeRing:Hide()
            self.letter:Hide()
            self.ring:Show()
            return
        end
        local r, g, b = ns.ClassColor(name)
        self.ring:Hide()
        self.disc:Show()
        self.letter:Show()
        parts.Art(self.letter, LetterArt(name))
        if ns.BadgeRings() then
            self.disc:SetVertexColor(TOKEN_DARK[1], TOKEN_DARK[2], TOKEN_DARK[3])
            self.badgeRing:SetVertexColor(r, g, b)
            self.badgeRing:Show()
            self.letter:SetVertexColor(r, g, b)
        else
            self.disc:SetVertexColor(r, g, b)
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
        local selection = style.Color("selection")
        self.top:SetVertexColor(selection[1], selection[2], selection[3])
        self.game:SetVertexColor(0.93, 0.9, 0.98)
    end
    local function Tip(owner)
        local t = picture.table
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
        local rules = ns.TableRulesLabel(t.game, t.rules)
        if rules then lines[#lines + 1] = rules end
        if open > 0 and picture.canSit then
            lines[#lines + 1] = (open == 1 and "1 seat open" or (open .. " seats open")) .. ", click one to sit."
        end
        local game = ns.games[t.game]
        ns.ui.Tip(owner, game and ns.GameLabel(t.game, t.mode) or "A game you don't have yet", table.concat(lines, "\n"))
    end
    picture:SetScript("OnEnter", Tip)
    picture:SetScript("OnLeave", function() GameTooltip:Hide() end)
    function picture:SetTable(t, onSeat)
        self.table, self.canSit = t, onSeat ~= nil
        local game = ns.games[t.game]
        parts.Art(self.game, style.Icon(game and game.icon or "table"))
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
                seat.plus = parts.Icon(seat, "plus", math.floor(seatSize * 0.6), "border")
                seat.plus:SetPoint("CENTER")
                seat:SetScript("OnEnter", Tip)
                seat:SetScript("OnLeave", function() GameTooltip:Hide() end)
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
    menu.width, menu.y, menu.refresh = width or 260, -10, {}
    function menu:AddCheck(label, get, set)
        local check = CreateFrame("CheckButton", nil, self, "UICheckButtonTemplate")
        check:SetPoint("TOPLEFT", 8, self.y)
        style.Check(check)
        check:SetScript("OnClick", function(box) set(box:GetChecked() and true or false) end)
        ns.ui.Label(self, label, 40, self.y - 9)
        table.insert(self.refresh, function() check:SetChecked(get() and true or false) end)
        self.y = self.y - 28
        return check
    end
    function menu:AddDropdown(label, entries, get, set)
        ns.ui.Label(self, label, 12, self.y - 2, "GameFontNormalSmall")
        local dropdown = ns.ui.Dropdown(self, self.width - 24, entries, get, set)
        dropdown:SetPoint("TOPLEFT", 12, self.y - 18)
        table.insert(self.refresh, function() dropdown:Update() end)
        self.y = self.y - 52
        return dropdown
    end
    function menu:AddDivider()
        local divider = self:CreateTexture(nil, "ARTWORK")
        divider:SetColorTexture(1, 1, 1, 0.08)
        divider:SetPoint("TOPLEFT", 12, self.y - 2)
        divider:SetSize(self.width - 24, 1)
        self.y = self.y - 8
    end
    function menu:AddButton(label, onClick)
        local button = parts.Button(self, label, 100)
        button:SetPoint("TOPLEFT", 12, self.y)
        button:SetScript("OnClick", function()
            self:Hide()
            onClick()
        end)
        self.y = self.y - 34
        return button
    end
    function menu:Refresh()
        for _, refresh in ipairs(self.refresh) do refresh() end
    end
    function menu:Finish()
        self:SetSize(self.width, -self.y + 6)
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
function parts.ChatLog(parent)
    local log = CreateFrame("ScrollingMessageFrame", nil, parent)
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
    grip:SetScript("OnMouseDown", function() window:StartSizing("BOTTOMRIGHT") end)
    grip:SetScript("OnMouseUp", function()
        window:StopMovingOrSizing()
        if ns.charDB then
            ns.charDB.sizes = ns.charDB.sizes or {}
            ns.charDB.sizes[key] = { math.floor(window:GetWidth() + 0.5), math.floor(window:GetHeight() + 0.5) }
        end
        style.Resnap()
        onResize(true)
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

-- The kit's Flavor window sits at a fixed level, so ours would always cover it.
-- Hook it into the same raise-on-click as our windows.
function ns.ToggleFlavor()
    ns.flavor.Toggle()
    local flavor = _G[addonName .. "Flavor"]
    if flavor and not flavor.maliFront then
        flavor.maliFront = true
        flavor:HookScript("OnShow", function(self) ns.ui.Front(self) end)
        flavor:HookScript("OnMouseDown", function(self) ns.ui.Front(self) end)
    end
    if flavor and flavor:IsShown() then
        ns.ui.Front(flavor)
    end
end
