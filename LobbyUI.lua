local addonName, ns = ...
local style, parts, cards, T, kit = ns.style, ns.parts, ns.cards, ns.tables, ns.tablekit

ns.flavor.Configure({ print = ns.Print })

-- The lobby is a room: the tables stand on its floor, with the players, the
-- guild chat and the buttons on dark glass over it. The list view keeps the
-- older rows for anyone who'd rather read than look.
local WIDTH, HEIGHT = 900, 660
local MIN_WIDTH, MIN_HEIGHT, MAX_WIDTH, MAX_HEIGHT = 760, 560, 1500, 1150
local FLOOR_TOP = 41
local SIDE, MARGIN, GAP = 220, 14, 14
local BAR_TOP, BAR_H = -52, 40
local AREA_TOP = -102
local TABLE_HEIGHT, LIST_PAD = 76, 10
local PLAYER_HEIGHT, PLAYERS_TOP, PLAYERS_BOTTOM = 36, -36, 10
local PICTURE, BADGE = 64, 28
local CHAT_MIN, CHAT_START, CHAT_GAP, MORE_BAND = 120, 150, 8, 32
local GLASS = 0.55
local STATUS = {
    lobby = "|cff9d9d9dIn lobby|r",
    seated = "|cff72df79Seated|r",
    playing = "|cff72df79Playing|r",
    watching = "|cff9d9d9dWatching|r",
    away = "|cff9d9d9dAway|r",
}
local HEADINGS = { guild = "GUILD", friends = "FRIENDS", others = "OTHERS", offline = "OFFLINE FRIENDS" }

local window
local tableRows, playerRows = {}, {}
local tableCount, playerCount = 0, 0
local tableOffset, playerOffset = 0, 0
local areaWidth = 0

local function View()
    return ns.db and ns.db.lobbyView == "list" and "list" or "room"
end

function ns.LobbyRoomKey()
    local key = ns.db and ns.db.lobbyRoom
    for _, entry in ipairs(cards.RoomList()) do
        if entry[1] == key then return key end
    end
    return "lounge"
end

local function Tables()
    local list = {}
    for _, t in pairs(T.All()) do
        list[#list + 1] = t
    end
    local rank = { open = 1, full = 2, playing = 3 }
    local here = T.Where(ns.player)
    table.sort(list, function(a, b)
        local aMine, bMine = a == here, b == here
        if aMine ~= bMine then
            return aMine
        end
        if rank[a.state] ~= rank[b.state] then
            return (rank[a.state] or 4) < (rank[b.state] or 4)
        end
        return T.Name(a):lower() < T.Name(b):lower()
    end)
    return list
end

local function Sorted(list)
    table.sort(list, function(a, b) return a:lower() < b:lower() end)
    return list
end

-- Guildmates, friends, anyone else at a table with you, then friends who are away.
local function Players()
    local groups = { guild = {}, friends = {}, others = {} }
    for name in pairs(ns.peers) do
        if not ns.IsMe(name) and ns.IsOnline(name) then
            local group = ns.IsGuildmate(name) and "guild" or (ns.friends.Is(name) and "friends") or "others"
            table.insert(groups[group], name)
        end
    end
    local entries = {}
    for _, key in ipairs({ "guild", "friends", "others" }) do
        if #groups[key] > 0 then
            entries[#entries + 1] = { heading = HEADINGS[key] }
            for _, name in ipairs(Sorted(groups[key])) do entries[#entries + 1] = { name = name } end
        end
    end
    local offline = ns.friends.Offline()
    if #offline > 0 then
        entries[#entries + 1] = { heading = HEADINGS.offline }
        for _, name in ipairs(offline) do entries[#entries + 1] = { name = name, offline = true } end
    end
    return entries
end

local function Describe(t)
    if not T.Supported(t) then
        return (t.gameName or t.game) .. "  |cff9d9d9dNeeds a newer version|r"
    end
    local text = t.open and "Open" or "Private"
    if t.state == "playing" then
        text = "Playing"
    elseif t.state == "full" then
        text = "Full"
    end
    if t.watcherCount > 0 then
        text = text .. ", " .. t.watcherCount .. " watching"
    end
    return ns.GameLabel(t.game, t.mode) .. "  |cff9d9d9d" .. text .. "|r"
end

local function Joinable(t)
    return T.Supported(t) and t.state ~= "playing" and not T.IsFull(t) and (t.open or T.SeatOf(t, ns.player)) and true
        or false
end

-- Somewhere else, or free to leave where you are for this table.
local function Away(t)
    local here = T.Where(ns.player)
    return not here or (here ~= t and T.Free())
end

local function CanSit(t)
    return Away(t) and T.Pending() == nil and Joinable(t) and t.open and true or false
end

local function Hint(t)
    local here = T.Where(ns.player)
    if here == t then
        return "Click to open the table."
    elseif Away(t) and T.Pending() == nil and t.watch and T.Supported(t) then
        return "Click the table to watch."
    end
end

local function OpenTable(t)
    local here = T.Where(ns.player)
    if here == t then
        ns.ShowTable(t)
    elseif Away(t) and T.Pending() == nil and t.watch and T.Supported(t) then
        T.Watch(t.id)
    end
end

-- "More" pointers: where tables or players are out of view, a chevron in the
-- room's colour says so, bobbing gently, and a click scrolls that way. The
-- tables' pointers are pills with a count; the players' is the chevron alone.
local function Mix(color, amount)
    return { color[1] + (1 - color[1]) * amount, color[2] + (1 - color[2]) * amount, color[3] + (1 - color[3]) * amount }
end

local function MoreChevron(parent, size, up)
    local chevron = parts.Icon(parent, "chevron-down", size)
    if up then chevron:SetTexCoord(0, 1, 1, 0) end
    return chevron
end

-- The bob, and the glow breathing with the room's lamps where they breathe.
local function Animate(self, elapsed)
    self.clock = (self.clock or 0) + elapsed
    local bob = 1.5 * math.sin(self.clock * 3)
    self.chevron:ClearAllPoints()
    self.chevron:SetPoint(self.anchor[1], self.anchor[2], self.up and bob or -bob)
    if self.glow and self.color then
        local breath = cards.RoomLight(ns.LobbyRoomKey()) == "pulse" and 0.8 + 0.2 * math.sin(self.clock * 1.4) or 0.9
        local lit = self:IsMouseOver() and 1.5 or 1
        self.glow:SetVertexColor(self.color[1], self.color[2], self.color[3], 0.38 * breath * lit)
    end
end

local function MorePill(up)
    local pill = CreateFrame("Button", nil, window)
    pill:SetSize(84, 24)
    pill.up = up
    pill.glow = pill:CreateTexture(nil, "BACKGROUND", nil, -1)
    parts.Art(pill.glow, style.MEDIA .. "cards\\room-glow")
    pill.glow:SetBlendMode("ADD")
    pill.glow:SetPoint("TOPLEFT", -22, 14)
    pill.glow:SetPoint("BOTTOMRIGHT", 22, -14)
    pill.edge = cards.Rounded(pill, "round", 12, "BACKGROUND", 0)
    pill.inner = CreateFrame("Frame", nil, pill)
    pill.inner:SetPoint("TOPLEFT", 1, -1)
    pill.inner:SetPoint("BOTTOMRIGHT", -1, 1)
    pill.fill = cards.Rounded(pill.inner, "round", 11, "BACKGROUND", 0)
    pill.fill:SetColor(0.04, 0.03, 0.06, 0.82)
    pill.chevron = MoreChevron(pill.inner, 12, up)
    pill.anchor = { "LEFT", 12 }
    pill.text = parts.Text(pill.inner, "GameFontHighlightSmall")
    pill.text:SetPoint("LEFT", pill, "LEFT", 31, 0)
    pill:SetScript("OnUpdate", Animate)
    -- Centred over the tables, but never under the bar beside it.
    function pill:Place()
        local spot = self.spot
        if not spot then return end
        local x = spot.limit and math.min(spot.x, spot.limit - self:GetWidth() / 2) or spot.x
        self:ClearAllPoints()
        self:SetPoint("CENTER", window, "TOPLEFT", x, spot.y)
    end
    function pill:Paint(count, color)
        self:SetShown(count > 0)
        if count <= 0 then return end
        self.color = color
        self.text:SetText(count .. " more")
        local ok, width = pcall(self.text.GetStringWidth, self.text)
        if not ok or type(width) ~= "number" or width <= 0 then width = #self.text:GetText() * 6.4 end
        self:SetWidth(math.floor(31 + width + 14 + 0.5))
        self:Place()
        local light = Mix(color, 0.45)
        self.edge:SetColor(color[1], color[2], color[3], 0.85)
        self.chevron:SetVertexColor(light[1], light[2], light[3], 1)
        self.text:SetTextColor(light[1], light[2], light[3])
        Animate(self, 0)
    end
    return pill
end

local function RefreshRoom(list)
    local here, role = T.Where(ns.player)
    window.room:Fill(list, {
        here = here, role = role, mine = T.Mine(), CanSit = CanSit, Hint = Hint,
    })
end

local function RefreshList(list)
    tableOffset = math.max(0, math.min(tableOffset, #list - tableCount))
    local here, role = T.Where(ns.player)
    local busy = T.Pending() ~= nil
    for index, row in ipairs(tableRows) do
        local t = index <= tableCount and list[index + tableOffset]
        row.table = t
        if t then
            local supported = T.Supported(t)
            local open = Joinable(t)
            row.picture:SetTable(t, function(seat)
                if Away(t) and open then T.Sit(t.id, seat) end
            end)
            style.SetText(row.name, T.Name(t))
            row.lock:SetShown(not t.open)
            local tag
            if T.Mine() == t then
                tag = "Your table"
            elseif here == t then
                tag = role == "watch" and "Watching" or "You're here"
            end
            row.tag:SetText(tag or "")
            row.tag:SetShown(tag ~= nil)
            row.lock:ClearAllPoints()
            row.lock:SetPoint("LEFT", tag and row.tag or row.name, "RIGHT", 6, 0)
            row.mine:SetShown(tag ~= nil)
            row.bar:SetShown(tag ~= nil)
            row.detail:SetText(Describe(t))
            if here == t then
                row.sit:SetText("Open")
                row.sit:SetFill(kit.MALI)
                row.sit:SetEnabled(true)
                row.watch:SetText(T.Mine() == t and "Close" or "Leave")
                row.watch:SetFill(kit.STOP)
                row.watch:SetEnabled(true)
                row.watch:Show()
            else
                row.watch:SetFill(kit.PLAIN)
                row.watch:SetText("Watch")
                row.sit:SetFill(kit.GO)
                row.sit:SetText("Sit")
                row.sit:SetEnabled(Away(t) and not busy and open and t.open and true or false)
                row.watch:SetShown(t.watch and supported)
                row.watch:SetEnabled(Away(t) and not busy)
            end
            row:Show()
        else
            row:Hide()
        end
    end
end

local function RefreshTables()
    local list = Tables()
    local here, role = T.Where(ns.player)
    local busy = T.Pending() ~= nil
    if View() == "room" then
        RefreshRoom(list)
    else
        RefreshList(list)
    end
    local color = cards.RoomAccent(ns.LobbyRoomKey())
    local above, below
    if View() == "room" then
        local room = window.room
        above = room.offset * room.columns
        below = #list - (room.offset + room.rows) * room.columns
    else
        above, below = tableOffset, #list - tableOffset - tableCount
    end
    window.moreUp:Paint(above, color)
    window.moreDown:Paint(below, color)
    window.noTables:SetShown(#list == 0)
    window.create:SetText(not here and "New table" or (role == "watch" and "Back to table" or "Your table"))
    window.create:SetFill(here and ns.tablekit.MALI or ns.tablekit.GO)
    window.create:SetEnabled(not busy)
    window.joining:SetShown(busy)
end

local function RefreshPlayers()
    local entries = Players()
    playerOffset = math.max(0, math.min(playerOffset, #entries - playerCount))
    local online = 0
    for _, entry in ipairs(entries) do
        if entry.name and not entry.offline then online = online + 1 end
    end
    for index, row in ipairs(playerRows) do
        local entry = index <= playerCount and entries[index + playerOffset]
        row.player = entry and entry.name
        if entry and entry.heading then
            row.heading:SetText(entry.heading)
            row.heading:Show()
            row.avatar:Hide()
            row.name:Hide()
            row.status:Hide()
            row:Show()
        elseif entry then
            local name = entry.name
            row.heading:Hide()
            row.avatar:Show()
            row.name:Show()
            row.status:Show()
            row.avatar:SetPlayer(name)
            row.avatar:SetAlpha(entry.offline and 0.45 or 1)
            style.SetText(row.name, name)
            row.name:SetAlpha(entry.offline and 0.5 or 1)
            row.where, row.version, row.offline = nil, nil, entry.offline
            if entry.offline then
                row.status:SetText("|cff6e6a74Offline|r")
            else
                local status, t = T.StatusOf(name)
                local peer = ns.peers[name]
                local compared = peer and ns.CompareVersions(peer.version, ns.VERSION) or 0
                if compared < 0 then
                    row.status:SetText("|cff9d9d9dOlder|r")
                elseif compared > 0 then
                    row.status:SetText("|cffff9f40Newer|r")
                else
                    row.status:SetText(STATUS[status])
                end
                row.where = t
                row.version = peer and peer.version
            end
            row:Show()
        else
            row:Hide()
        end
    end
    local more = #entries - playerOffset - playerCount
    window.morePlayers:SetShown(more > 0)
    if more > 0 then
        local light = Mix(cards.RoomAccent(ns.LobbyRoomKey()), 0.45)
        window.morePlayers.chevron:SetVertexColor(light[1], light[2], light[3], 1)
    end
    window.noPlayers:SetShown(online == 0)
    window.noPlayers:ClearAllPoints()
    window.noPlayers:SetPoint("TOPLEFT", window.players, "TOPLEFT", 12,
        PLAYERS_TOP - 6 - math.min(#entries, playerCount) * PLAYER_HEIGHT)
end

local function Refresh()
    if not window or not window:IsShown() then
        return
    end
    local guild = ns.MyGuild()
    window.chatLabel:SetText("Guild Lobby: " .. (guild or ""))
    if window.hasGuild ~= (guild ~= nil) then
        window:Layout()
        return
    end
    RefreshTables()
    RefreshPlayers()
end

local function Glass(parent, corner)
    local glass = CreateFrame("Frame", nil, parent)
    glass.fill = cards.Rounded(glass, "round", corner or 12, "BACKGROUND", 0)
    glass.fill:SetColor(0, 0, 0, GLASS)
    return glass
end

local function CreateTableRow()
    local row = CreateFrame("Frame", nil, window)
    row:SetHeight(TABLE_HEIGHT)
    row:SetFrameLevel(window.listPanel:GetFrameLevel() + 1)
    row.picture = parts.TablePicture(row, PICTURE)
    row.picture:SetPoint("LEFT", 0, 0)
    row.name = parts.Text(row, "GameFontHighlight")
    row.name:SetPoint("BOTTOMLEFT", row, "LEFT", PICTURE + 12, 2)
    row.tag = parts.Text(row, "GameFontHighlightSmall")
    row.tag:SetPoint("LEFT", row.name, "RIGHT", 8, 0)
    row.lock = parts.Icon(row, "lock", 12, "accent")
    row.lock:SetPoint("LEFT", row.name, "RIGHT", 6, 0)
    row.mine = row:CreateTexture(nil, "BACKGROUND")
    row.mine:SetPoint("TOPLEFT", -8, 1)
    row.mine:SetPoint("BOTTOMRIGHT", 4, -1)
    row.bar = row:CreateTexture(nil, "BORDER")
    row.bar:SetPoint("TOPLEFT", -8, 1)
    row.bar:SetPoint("BOTTOMLEFT", -8, -1)
    row.bar:SetWidth(2)
    local function Paint()
        local accent = parts.Legible(style.Color("accent"))
        row.mine:SetColorTexture(accent[1], accent[2], accent[3], 0.07)
        row.bar:SetColorTexture(accent[1], accent[2], accent[3], 0.9)
        row.tag:SetTextColor(accent[1], accent[2], accent[3])
    end
    Paint()
    parts.OnRepaint(Paint)
    row.detail = parts.Text(row, "GameFontHighlightSmall")
    row.detail:SetPoint("TOPLEFT", row, "LEFT", PICTURE + 12, -3)
    row.sit = kit.Action(row, "Sit", 62, 26, kit.GO)
    row.sit:SetPoint("RIGHT", -76, 0)
    row.sit:SetScript("OnClick", function()
        local t = row.table
        if not t then return end
        if T.Where(ns.player) == t then
            ns.ShowTable(t)
        else
            T.Sit(t.id, 0)
        end
    end)
    row.watch = kit.Action(row, "Watch", 68, 26)
    row.watch:SetPoint("RIGHT", 0, 0)
    row.watch:SetScript("OnClick", function()
        local t = row.table
        if not t then return end
        if T.Where(ns.player) == t then
            T.Leave()
        else
            T.Watch(t.id)
        end
    end)
    return row
end

local function PlayerTip(row)
    if not row.player then return end
    local lines = {}
    if ns.friends.OnList(row.player) then
        lines[#lines + 1] = "Your friend"
    elseif ns.friends.Is(row.player) then
        lines[#lines + 1] = "You've played together"
    end
    if row.offline then
        lines[#lines + 1] = "Not in " .. ns.TITLE .. " right now."
        ns.ui.Tip(row, row.player, table.concat(lines, "\n"))
        return
    end
    if row.where then
        lines[#lines + 1] = "At " .. T.Name(row.where)
    end
    lines[#lines + 1] = ns.TITLE .. " " .. tostring(row.version or "?")
    local compared = row.version and ns.CompareVersions(row.version, ns.VERSION) or 0
    if compared < 0 then
        lines[#lines + 1] = "Older than yours (" .. ns.VERSION .. "), so they can't join your games until they update."
    elseif compared > 0 then
        lines[#lines + 1] = "Newer than yours (" .. ns.VERSION .. "). Update to play with them."
    end
    local path = ns.net.Path(row.player)
    if path and path.guild == false and ns.IsGuildmate(row.player) then
        lines[#lines + 1] = "Your guild messages don't reach them, so they're whispered instead."
    end
    ns.ui.Tip(row, row.player, table.concat(lines, "\n"))
end

local function CreatePlayerRow()
    local panel = window.players
    local row = CreateFrame("Frame", nil, panel)
    row:SetSize(SIDE - 20, PLAYER_HEIGHT)
    row:EnableMouse(true)
    row.heading = parts.Text(row, "GameFontDisableSmall")
    row.heading:SetPoint("BOTTOMLEFT", 2, 6)
    row.avatar = parts.Avatar(row, BADGE)
    row.avatar:SetPoint("LEFT", 2, 0)
    -- The name gets the whole width beside the token, with the status under it.
    row.name = parts.Text(row, "GameFontHighlightSmall")
    row.name:SetPoint("TOPLEFT", row, "TOPLEFT", BADGE + 10, -5)
    row.name:SetWidth(SIDE - 20 - BADGE - 14)
    row.name:SetWordWrap(false)
    row.status = parts.Text(row, "GameFontHighlightSmall")
    style.Font(row.status, 10)
    row.status:SetPoint("TOPLEFT", row, "TOPLEFT", BADGE + 10, -21)
    row:SetScript("OnEnter", PlayerTip)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return row
end

-- The chat keeps the height it's given; the tables take the rest, as many
-- whole rows as fit, with a strip under them for the "more" pill. Without a
-- guild there's no lobby chat, and the tables reach the bottom.
local function ChatHeight(space, unit, pad, least)
    local most = space - CHAT_GAP - pad - MORE_BAND - least * unit
    local wanted = ns.charDB and ns.charDB.lobbyChat or CHAT_START
    return math.floor(math.max(CHAT_MIN, math.min(wanted, most)))
end

local function Layout()
    local width, height = window:GetWidth(), window:GetHeight()
    window.floor:Resize(width - 2, height - FLOOR_TOP - 1)
    local side = width - MARGIN - SIDE
    areaWidth = side - GAP - MARGIN
    local room = View() == "room"
    local unit = room and ns.lobbyRoom.CELL_H or TABLE_HEIGHT
    local pad = room and 0 or 2 * LIST_PAD
    local least = room and 1 or 2
    local space = height + AREA_TOP - MARGIN
    window.hasGuild = ns.MyGuild() ~= nil
    local areaHeight = space
    if window.hasGuild then areaHeight = space - CHAT_GAP - ChatHeight(space, unit, pad, least) end
    local rows = math.max(least, math.floor((areaHeight - pad - MORE_BAND) / unit))

    window.bar:ClearAllPoints()
    window.bar:SetPoint("TOPRIGHT", window, "TOPLEFT", side - GAP, BAR_TOP)
    window.room:ClearAllPoints()
    window.room:SetPoint("TOPLEFT", MARGIN, AREA_TOP)
    window.room:Layout(areaWidth, areaHeight - MORE_BAND)
    window.room:SetShown(room)
    window.listPanel:ClearAllPoints()
    window.listPanel:SetPoint("TOPLEFT", MARGIN, AREA_TOP)
    window.listPanel:SetSize(areaWidth, areaHeight)
    window.listPanel:SetShown(not room)
    tableCount = room and 0 or rows
    for index = 1, math.max(tableCount, #tableRows) do
        if index <= tableCount then
            tableRows[index] = tableRows[index] or CreateTableRow()
            local row = tableRows[index]
            row:SetWidth(areaWidth - 2 * LIST_PAD - 8)
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", MARGIN + LIST_PAD + 8, AREA_TOP - LIST_PAD - (index - 1) * TABLE_HEIGHT)
        else
            tableRows[index]:Hide()
        end
    end
    window.noTables:ClearAllPoints()
    window.noTables:SetPoint("TOP", window, "TOPLEFT", MARGIN + areaWidth / 2, AREA_TOP - (room and 60 or 24))
    window.noTables:SetWidth(areaWidth - 60)

    local chatTop = AREA_TOP - areaHeight - CHAT_GAP
    window.chatPanel:SetShown(window.hasGuild)
    window.chatPanel:ClearAllPoints()
    window.chatPanel:SetPoint("TOPLEFT", MARGIN, chatTop)
    window.chatPanel:SetPoint("BOTTOMRIGHT", window, "BOTTOMLEFT", MARGIN + areaWidth, MARGIN)
    window.moreUp.spot = { x = MARGIN + areaWidth / 2, y = (BAR_TOP + AREA_TOP) / 2 - 1,
        limit = side - GAP - window.bar:GetWidth() - 10 }
    window.moreDown.spot = { x = MARGIN + areaWidth / 2, y = AREA_TOP - areaHeight + MORE_BAND / 2 }
    window.moreUp:Place()
    window.moreDown:Place()
    window.chatInput:SetWidth(areaWidth - 24)
    window.chatRule:SetWidth(areaWidth - 24)
    window.chatGrip:SetWidth(areaWidth)

    window.morePlayers:ClearAllPoints()
    window.morePlayers:SetPoint("BOTTOM", window, "BOTTOMRIGHT", -MARGIN - (SIDE - MARGIN) / 2, MARGIN + 2)
    window.players:ClearAllPoints()
    window.players:SetPoint("TOPLEFT", side, BAR_TOP)
    window.players:SetPoint("BOTTOMRIGHT", -MARGIN, MARGIN)
    playerCount = math.max(1, math.floor((height - MARGIN + BAR_TOP + PLAYERS_TOP - PLAYERS_BOTTOM) / PLAYER_HEIGHT))
    for index = 1, math.max(playerCount, #playerRows) do
        if index <= playerCount then
            playerRows[index] = playerRows[index] or CreatePlayerRow()
            local row = playerRows[index]
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", window.players, "TOPLEFT", 10, PLAYERS_TOP - (index - 1) * PLAYER_HEIGHT)
        else
            playerRows[index]:Hide()
        end
    end
    Refresh()
end

-- The line above the chat drags it taller or shorter; what's saved is the
-- chat's height, so resizing the window only changes how many tables fit.
local function PaintGrip()
    local color = style.Color((window.chatGrip:IsMouseOver() or window.chatGrip.dragging) and "accent" or "border")
    window.chatRule:SetColorTexture(color[1], color[2], color[3], 0.8)
end

local function DragChat()
    local room = View() == "room"
    local unit = room and ns.lobbyRoom.CELL_H or TABLE_HEIGHT
    local pad = room and 0 or 2 * LIST_PAD
    local least = room and 1 or 2
    local space = window:GetHeight() + AREA_TOP - MARGIN
    local _, y = GetCursorPosition()
    local wanted = y / window:GetEffectiveScale() - window:GetBottom() - MARGIN
    local most = space - CHAT_GAP - pad - MORE_BAND - least * unit
    local chat = math.floor(math.max(CHAT_MIN, math.min(wanted, most)))
    if chat ~= (ns.charDB.lobbyChat or -1) then
        ns.charDB.lobbyChat = chat
        Layout()
    end
end

local function SetUpGrip()
    local grip = window.chatGrip
    grip:SetScript("OnEnter", PaintGrip)
    grip:SetScript("OnLeave", PaintGrip)
    grip:SetScript("OnMouseDown", function(self)
        self.dragging = true
        self:SetScript("OnUpdate", DragChat)
        PaintGrip()
    end)
    grip:SetScript("OnMouseUp", function(self)
        self.dragging = false
        self:SetScript("OnUpdate", nil)
        PaintGrip()
    end)
    grip:SetScript("OnDoubleClick", function()
        ns.charDB.lobbyChat = nil
        Layout()
    end)
    parts.OnRepaint(PaintGrip)
end

local function SetView(view)
    ns.db.lobbyView = view
    window.roomButton:SetFill(view == "room" and kit.MALI or kit.PLAIN)
    window.listButton:SetFill(view == "list" and kit.MALI or kit.PLAIN)
    Layout()
end

local function CreateLobby()
    window = parts.Window(addonName .. "Lobby", WIDTH, HEIGHT, ns.TITLE)
    ns.lobbyWindow = window
    window.Layout = Layout
    local saved = ns.charDB and ns.charDB.lobbyPoint
    if saved then
        window:ClearAllPoints()
        window:SetPoint(saved[1], UIParent, saved[2], saved[3], saved[4])
    end
    window:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, relative, x, y = self:GetPoint()
        ns.charDB.lobbyPoint = { point, relative, x, y }
    end)
    window:EnableMouseWheel(true)
    window:SetScript("OnMouseWheel", function(self, delta)
        local x = GetCursorPosition() / self:GetEffectiveScale()
        if x - self:GetLeft() > self:GetWidth() - SIDE - MARGIN then
            playerOffset = playerOffset - delta
        elseif View() == "room" then
            self.room:Scroll(delta)
        else
            tableOffset = tableOffset - delta
        end
        Refresh()
    end)
    tinsert(UISpecialFrames, addonName .. "Lobby")
    local base = window:GetFrameLevel()

    -- The room fills everything below the title, evenly lit, and is redrawn at
    -- the window's size whenever that changes.
    window.floor = cards.Room(window, WIDTH - 2, HEIGHT - FLOOR_TOP - 1)
    window.floor:SetPoint("TOPLEFT", 1, -FLOOR_TOP)
    window.floor:SetFrameLevel(base + 1)
    window.floor.flat = true
    window.floor:Apply(ns.LobbyRoomKey())

    window.room = ns.lobbyRoom.Create(window)
    window.room:SetFrameLevel(base + 3)
    window.moreUp, window.moreDown = MorePill(true), MorePill(false)
    for _, pill in ipairs({ window.moreUp, window.moreDown }) do
        pill:SetFrameLevel(base + 12)
        pill:SetScript("OnClick", function(self)
            local step = self.up and 1 or -1
            if View() == "room" then window.room:Scroll(step) else tableOffset = tableOffset - step end
            Refresh()
        end)
    end
    local morePlayers = CreateFrame("Button", nil, window)
    morePlayers:SetSize(28, 18)
    morePlayers:SetFrameLevel(base + 12)
    morePlayers.chevron = MoreChevron(morePlayers, 14, false)
    morePlayers.anchor = { "CENTER", 0 }
    morePlayers:SetScript("OnUpdate", Animate)
    morePlayers:SetScript("OnClick", function()
        playerOffset = playerOffset + 1
        Refresh()
    end)
    window.morePlayers = morePlayers
    window.room.onSit = function(t, seat) T.Sit(t.id, seat) end
    window.room.onOpen = OpenTable
    window.listPanel = Glass(window)
    window.listPanel:SetFrameLevel(base + 3)

    window.bar = Glass(window, 10)
    window.bar:SetFrameLevel(base + 3)
    window.bar:SetSize(266, BAR_H)
    window.roomButton = kit.Action(window.bar, "Room", 62, 26)
    window.roomButton:SetPoint("LEFT", 8, 0)
    window.roomButton:SetScript("OnClick", function() SetView("room") end)
    window.listButton = kit.Action(window.bar, "List", 62, 26)
    window.listButton:SetPoint("LEFT", window.roomButton, "RIGHT", 4, 0)
    window.listButton:SetScript("OnClick", function() SetView("list") end)
    window.create = kit.Action(window.bar, "New table", 108, 26, kit.GO)
    window.create:SetPoint("RIGHT", -8, 0)
    window.create:SetScript("OnClick", function() ns.ShowNewTable() end)
    window.joining = parts.Text(window, "GameFontHighlightSmall")
    window.joining:SetPoint("RIGHT", window.bar, "LEFT", -10, 0)
    window.joining:SetText("|cff9d9d9dJoining...|r")
    window.joining:Hide()

    window.noTables = parts.Text(window, "GameFontHighlight")
    window.noTables:SetJustifyH("CENTER")
    window.noTables:SetText("No tables yet. Start one with New table, and your guildmates and friends can sit or watch.")

    window.players = Glass(window)
    window.players:SetFrameLevel(base + 3)
    window.playersLabel = ns.ui.Label(window.players, "Players", 12, -12, "GameFontNormalSmall")
    window.noPlayers = parts.Text(window.players, "GameFontHighlightSmall")
    window.noPlayers:SetWidth(SIDE - 24)
    window.noPlayers:SetText("Guildmates and friends with the addon show up here a few seconds after they log in.")

    local chat = Glass(window)
    chat:SetFrameLevel(base + 3)
    window.chatPanel = chat
    window.chatRule = chat:CreateTexture(nil, "ARTWORK")
    window.chatRule:SetHeight(1)
    window.chatRule:SetPoint("TOPLEFT", 12, -1)
    window.chatLabel = ns.ui.Label(chat, "Guild Lobby", 12, -10, "GameFontNormalSmall")
    window.chatGrip = CreateFrame("Button", nil, chat)
    window.chatGrip:SetHeight(9)
    window.chatGrip:SetPoint("LEFT", chat, "TOPLEFT", 0, 0)
    window.chatGrip:SetFrameLevel(chat:GetFrameLevel() + 3)
    window.chat = parts.ChatLog(chat)
    window.chat:SetPoint("TOPLEFT", 12, -30)
    window.chat:SetPoint("BOTTOMRIGHT", -12, 12 + 24 + 8)
    window.chat:Fill(ns.chat.Lines("lobby"))
    window.chatInput = parts.ChatInput(chat, function(text) return ns.chat.Send("lobby", text) end)
    window.chatInput:SetPoint("BOTTOMLEFT", 12, 12)

    -- Lobby options live behind a gear, like each game's.
    window.gear = style.IconButton(window, "gear", 22, 14)
    window.gear:SetPoint("TOPRIGHT", -34, -8)
    window.gear:HookScript("OnEnter", function(self) ns.ui.Tip(self, "Options", "Room, badges, sounds, notices and Flavor") end)
    window.gear:HookScript("OnLeave", function() GameTooltip:Hide() end)
    -- Chess on your own, behind a pawn: the daily puzzle and Kibitz's school. A dot on the pawn
    -- means today's puzzle is still waiting.
    window.pawn = style.IconButton(window, "pawn", 22, 14)
    window.pawn:SetPoint("RIGHT", window.gear, "LEFT", -6, 0)
    window.pawn:HookScript("OnEnter", function(self) ns.ui.Tip(self, "Chess", "The daily chess puzzle and Kibitz's Chess School") end)
    window.pawn:HookScript("OnLeave", function() GameTooltip:Hide() end)
    window.pawnDot = window.pawn:CreateTexture(nil, "OVERLAY")
    window.pawnDot:SetSize(7, 7)
    window.pawnDot:SetPoint("CENTER", window.pawn, "TOPRIGHT", -4, -4)
    window.pawnDot:SetTexture(style.Icon("disc"))
    window.pawnDot:SetVertexColor(1, 0.47, 0.24)
    window.chessMenu = parts.Menu(window, window.pawn, 300)
    window.chessMenu:AddHeading("CHESS")
    local school = ns.chessSchool
    window.chessMenu.puzzle = window.chessMenu:AddEntry("Daily chess puzzle", function()
        local streak = school.Streak()
        local days = streak > 0 and ("  Streak: " .. streak .. (streak == 1 and " day" or " days")) or ""
        if school.SolvedToday() then
            return "Solved today." .. days, { 0.43, 0.86, 0.47 }, { 0.43, 0.86, 0.47 }
        end
        return "Today's puzzle is waiting." .. days, { 1, 0.78, 0.3 }, { 1, 0.66, 0.24 }
    end, school.OpenDaily, "pawn")
    window.chessMenu.school = window.chessMenu:AddEntry("Kibitz's Chess School", function()
        local done, total = school.DoneCount()
        if school.Done(total) then return "Graduated!", { 1, 0.78, 0.3 } end
        return done .. " of " .. total .. " lessons done", { 0.43, 0.86, 0.47 }
    end, school.Open, "pawn")
    window.chessMenu:Finish()
    local function PaintPawn()
        window.pawnDot:SetShown(not school.SolvedToday())
    end
    window:HookScript("OnShow", PaintPawn)
    ns.Listen("CHESSSCHOOL", function()
        PaintPawn()
        if window.chessMenu:IsShown() then window.chessMenu:Refresh() end
    end)
    PaintPawn()

    window.menu = parts.Menu(window, window.gear, 300)
    window.menu:AddDropdown("Lobby room", function()
        local list = {}
        for _, room in ipairs(cards.RoomList()) do list[#list + 1] = { label = room[2], value = room[1] } end
        return list
    end, ns.LobbyRoomKey, function(key)
        ns.db.lobbyRoom = key
        window.floor:Apply(key)
        ns.Notify("LOBBYROOM")
        window.menu:Refresh()
    end)
    window.menu:AddCheck("Ring-style player badges", ns.BadgeRings, ns.SetBadgeRings)
    window.menu:AddCheck("Game sounds", ns.SoundsOn, ns.SetSoundsOn)
    window.menu:AddCheck("Invites from outside your guild and friends", ns.StrangerInvites, ns.SetStrangerInvites)
    window.menu:AddDivider()
    window.menu:AddHeading("While the lobby is closed")
    local notices = ns.notices
    window.menu:AddCheck("Show lobby chat in main chat", function() return notices.On("chat") end,
        function(on) notices.Set("chat", on) end)
    window.menu:AddCheck("Announce new tables", function() return notices.On("tables") end,
        function(on) notices.Set("tables", on) end)
    window.menu:AddCheck("Gold minimap button for new chat", function() return notices.On("glow") end,
        function(on) notices.Set("glow", on) end)
    window.menu:AddCheck("Notice sound", function() return notices.On("sound") end,
        function(on) notices.Set("sound", on) end)
    window.menu:AddDivider()
    window.menu:AddButton("Flavor...", parts.OpenFlavor)
    window.menu:Finish()
    ns.Listen("SOUNDS", function() window.menu:Refresh() end)
    ns.Listen("NOTICES", function() window.menu:Refresh() end)
    ns.Listen("OPTIONS", function() window.menu:Refresh() end)

    SetUpGrip()
    parts.Resizable(window, "lobby", { MIN_WIDTH, MIN_HEIGHT, MAX_WIDTH, MAX_HEIGHT }, Layout)
    window:HookScript("OnShow", function()
        ns.notices.Seen()
        ns.RequestRoster()
        Layout()
    end)
    window.roomButton:SetFill(View() == "room" and kit.MALI or kit.PLAIN)
    window.listButton:SetFill(View() == "list" and kit.MALI or kit.PLAIN)
    style.Prime(window)
    Layout()
end

-- The guild roster only refreshes when asked, so keep it fresh while the lobby is open.
local ROSTER_EVERY = 30
local function KeepRosterFresh()
    if window and window:IsShown() then
        ns.RequestRoster()
    end
    C_Timer.After(ROSTER_EVERY, KeepRosterFresh)
end
C_Timer.After(ROSTER_EVERY, KeepRosterFresh)

function ns.ToggleLobby()
    if not window then
        CreateLobby()
    end
    window:SetShown(not window:IsShown())
    if window:IsShown() and ns.ShowWelcome then ns.ShowWelcome() end
end

ns.Listen("LOADED", function()
    style.Init(ns.db)
    style.Apply()
end)
ns.Listen("LOGIN", function() style.Settle() end)
ns.Listen("PEERS", Refresh)
ns.Listen("ROSTER", Refresh)
ns.Listen("TABLES", Refresh)
ns.Listen("FRIENDS", Refresh)
ns.Listen("MATCH", Refresh)
parts.OnRepaint(Refresh)

ns.Listen("CHAT", function(scope, line)
    if scope ~= "lobby" or not window then
        return
    end
    if line then
        window.chat:AddMessage(line)
    else
        window.chat:Fill(ns.chat.Lines("lobby"))
    end
end)
