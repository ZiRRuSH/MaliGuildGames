local addonName, ns = ...
local style, parts, T = ns.style, ns.parts, ns.tables

ns.flavor.Configure({ print = ns.Print })

local WIDTH, HEIGHT = 700, 540
local MIN_WIDTH, MIN_HEIGHT, MAX_WIDTH, MAX_HEIGHT = 620, 460, 1200, 1000
local SIDE = 210
local MARGIN, GAP = 14, 16
local HEADER_TOP, RULE_Y = -48, -78
local TABLE_HEIGHT, TABLE_TOP = 66, -86
local PLAYER_HEIGHT, PLAYER_TOP = 30, -84
local PICTURE, BADGE = 64, 24
local CHAT_MIN = 150
local TABLE_MIN = 2
local STATUS = {
    lobby = "|cff9d9d9dIn lobby|r",
    seated = "|cff72df79Seated|r",
    playing = "|cff72df79Playing|r",
    watching = "|cff9d9d9dWatching|r",
    away = "|cff9d9d9dAway|r",
}

local window
local tableRows, playerRows = {}, {}
local tableCount, playerCount = 0, 0
local tableOffset, playerOffset = 0, 0
local listWidth = WIDTH - SIDE - MARGIN * 2 - GAP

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

local function Players()
    local list = {}
    for name in pairs(ns.peers) do
        if not ns.IsMe(name) and ns.IsOnline(name) then
            list[#list + 1] = name
        end
    end
    table.sort(list, function(a, b) return a:lower() < b:lower() end)
    return list
end

local function Describe(t)
    if not T.Supported(t) then
        return (t.gameName or t.game) .. "  |cff9d9d9dNeeds a newer Mali Guild Games|r"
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

local function RefreshTables()
    local list = Tables()
    tableOffset = math.max(0, math.min(tableOffset, #list - tableCount))
    local here, role = T.Where(ns.player)
    local busy = T.Pending() ~= nil
    for index, row in ipairs(tableRows) do
        local t = index <= tableCount and list[index + tableOffset]
        row.table = t
        if t then
            local supported = T.Supported(t)
            local open = supported and t.state ~= "playing" and not T.IsFull(t) and (t.open or T.SeatOf(t, ns.player))
            row.picture:SetTable(t, function(seat)
                if not here and open then T.Sit(t.id, seat) end
            end)
            style.SetText(row.name, T.Name(t))
            row.lock:SetShown(not t.open)
            -- Your own table, or the one you're at, is marked and kept at the top.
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
                row.sit:SetEnabled(true)
                row.watch:SetText(T.Mine() == t and "Close" or "Leave")
                row.watch:SetEnabled(true)
                style.SetButtonDanger(row.watch, true)
                row.watch:Show()
            else
                style.SetButtonDanger(row.watch, false)
                row.watch:SetText("Watch")
                row.sit:SetText("Sit")
                row.sit:SetEnabled(not here and not busy and open and t.open and true or false)
                row.watch:SetShown(t.watch and supported)
                row.watch:SetEnabled(not here and not busy)
            end
            row:Show()
        else
            row:Hide()
        end
    end
    window.noTables:SetShown(#list == 0)
    window.create:SetEnabled(not here and not busy)
    window.joining:SetShown(busy)
end

local function RefreshPlayers()
    local list = Players()
    playerOffset = math.max(0, math.min(playerOffset, #list - playerCount))
    local mine = T.Mine()
    local canInvite = mine and mine.state ~= "playing" and not T.IsFull(mine)
    for index, row in ipairs(playerRows) do
        local name = index <= playerCount and list[index + playerOffset]
        row.player = name
        if name then
            row.avatar:SetPlayer(name)
            style.SetText(row.name, name)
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
            row.invite:SetShown(canInvite and status ~= "seated" and status ~= "playing" or false)
            row:Show()
        else
            row:Hide()
        end
    end
    window.noPlayers:SetShown(#list == 0)
end

local function LobbyName()
    local guild = GetGuildInfo and GetGuildInfo("player")
    return guild and guild ~= "" and (guild .. " Lobby") or "Guild Lobby"
end

local function Refresh()
    if not window or not window:IsShown() then
        return
    end
    window.chatLabel:SetText(LobbyName())
    RefreshTables()
    RefreshPlayers()
end

local function CreateTableRow()
    local row = CreateFrame("Frame", nil, window)
    row:SetHeight(TABLE_HEIGHT)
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
    row.sit = parts.Button(row, "Sit", 60)
    row.sit:SetPoint("RIGHT", -72, 0)
    row.sit:SetScript("OnClick", function()
        local t = row.table
        if not t then return end
        if T.Where(ns.player) == t then
            ns.ShowTable(t)
        else
            T.Sit(t.id, 0)
        end
    end)
    row.watch = parts.Button(row, "Watch", 64)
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

local function CreatePlayerRow()
    local row = CreateFrame("Frame", nil, window)
    row:SetSize(SIDE, PLAYER_HEIGHT)
    row:EnableMouse(true)
    row.avatar = parts.Avatar(row, BADGE)
    row.avatar:SetPoint("LEFT", 2, 0)
    row.name = parts.Text(row, "GameFontHighlightSmall")
    row.name:SetPoint("LEFT", BADGE + 8, 0)
    row.name:SetWidth(104)
    row.name:SetWordWrap(false)
    row.status = parts.Text(row, "GameFontHighlightSmall")
    row.status:SetPoint("RIGHT", -26, 0)
    row.invite = style.IconButton(row, "plus", 20, 12)
    row.invite:SetPoint("RIGHT", 0, 0)
    row.invite:SetScript("OnClick", function()
        if row.player then T.Invite(row.player) end
    end)
    row.invite:HookScript("OnEnter", function(self) ns.ui.Tip(self, "Invite to your table") end)
    row.invite:HookScript("OnLeave", function() GameTooltip:Hide() end)
    row:SetScript("OnEnter", function(self)
        if not self.player then return end
        local lines = {}
        if self.where then
            lines[#lines + 1] = "At " .. T.Name(self.where)
        end
        lines[#lines + 1] = "Mali Guild Games " .. tostring(self.version or "?")
        local compared = self.version and ns.CompareVersions(self.version, ns.VERSION) or 0
        if compared < 0 then
            lines[#lines + 1] = "Older than yours (" .. ns.VERSION .. "), so they can't join your games until they update."
        elseif compared > 0 then
            lines[#lines + 1] = "Newer than yours (" .. ns.VERSION .. "). Update to play with them."
        end
        local path = ns.net.Path(self.player)
        if path and path.guild == false then
            lines[#lines + 1] = "Your guild messages don't reach them, so they're whispered instead."
        end
        ns.ui.Tip(self, self.player, table.concat(lines, "\n"))
    end)
    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return row
end

-- Everything below follows the window size, so dragging the grip shows more
-- rows and chat. Every column keeps the same margin from the window edge.
local function Layout()
    local width, height = window:GetWidth(), window:GetHeight()
    listWidth = width - SIDE - MARGIN * 2 - GAP
    local side = width - SIDE - MARGIN
    local wanted = math.max(CHAT_MIN, ns.charDB and ns.charDB.lobbyChat or CHAT_MIN)
    tableCount = math.max(TABLE_MIN, math.floor((height + TABLE_TOP - MARGIN - wanted) / TABLE_HEIGHT))
    local chatTop = TABLE_TOP - tableCount * TABLE_HEIGHT - 8
    for index = 1, tableCount do
        tableRows[index] = tableRows[index] or CreateTableRow()
        local row = tableRows[index]
        row:SetWidth(listWidth)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", MARGIN, TABLE_TOP - (index - 1) * TABLE_HEIGHT)
    end
    playerCount = math.max(1, math.floor((height + PLAYER_TOP - MARGIN) / PLAYER_HEIGHT))
    for index = 1, playerCount do
        playerRows[index] = playerRows[index] or CreatePlayerRow()
        local row = playerRows[index]
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", side, PLAYER_TOP - (index - 1) * PLAYER_HEIGHT)
    end
    window.create:ClearAllPoints()
    window.create:SetPoint("TOPLEFT", MARGIN + listWidth - 96, HEADER_TOP - 2)
    window.tablesRule:ClearAllPoints()
    window.tablesRule:SetPoint("TOPLEFT", MARGIN, RULE_Y)
    window.tablesRule:SetWidth(listWidth)
    window.playersRule:ClearAllPoints()
    window.playersRule:SetPoint("TOPLEFT", side, RULE_Y)
    window.playersRule:SetWidth(SIDE)
    window.split:ClearAllPoints()
    window.split:SetPoint("TOPLEFT", side - GAP / 2, HEADER_TOP)
    window.split:SetPoint("BOTTOMLEFT", side - GAP / 2, MARGIN)
    window.playersLabel:ClearAllPoints()
    window.playersLabel:SetPoint("TOPLEFT", side, HEADER_TOP - 7)
    window.noPlayers:ClearAllPoints()
    window.noPlayers:SetPoint("TOPLEFT", side, PLAYER_TOP - 6)
    window.noTables:SetWidth(listWidth)
    window.chatRule:ClearAllPoints()
    window.chatRule:SetPoint("TOPLEFT", MARGIN, chatTop)
    window.chatRule:SetWidth(listWidth)
    window.chatGrip:ClearAllPoints()
    window.chatGrip:SetPoint("LEFT", window.chatRule, "LEFT")
    window.chatGrip:SetWidth(listWidth)
    window.chatLabel:ClearAllPoints()
    window.chatLabel:SetPoint("TOPLEFT", MARGIN, chatTop - 10)
    window.chat:ClearAllPoints()
    window.chat:SetPoint("TOPLEFT", MARGIN, chatTop - 28)
    window.chat:SetPoint("BOTTOMRIGHT", window, "BOTTOMLEFT", MARGIN + listWidth, MARGIN + 24 + 8)
    window.chatInput:SetWidth(listWidth)
    Refresh()
end

-- The line above the chat drags up and down a whole table row at a time.
-- What's saved is the chat's height, so a taller window gives tables the room.
local function PaintGrip()
    local color = style.Color((window.chatGrip:IsMouseOver() or window.chatGrip.dragging) and "accent" or "border")
    window.chatRule:SetColorTexture(color[1], color[2], color[3], 0.8)
end

local function DragChat()
    local room = window:GetHeight() + TABLE_TOP - MARGIN
    local _, y = GetCursorPosition()
    local fromTop = window:GetTop() - y / window:GetEffectiveScale()
    local most = math.max(TABLE_MIN, math.floor((room - CHAT_MIN) / TABLE_HEIGHT))
    local rows = math.floor((fromTop + TABLE_TOP - 8) / TABLE_HEIGHT + 0.5)
    rows = math.min(most, math.max(TABLE_MIN, rows))
    if rows ~= tableCount then
        ns.charDB.lobbyChat = math.floor(room - rows * TABLE_HEIGHT)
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

local function CreateLobby()
    window = parts.Window(addonName .. "Lobby", WIDTH, HEIGHT, "Mali Guild Games")
    ns.lobbyWindow = window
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
        if x - self:GetLeft() > self:GetWidth() - SIDE - 16 then
            playerOffset = playerOffset - delta
        else
            tableOffset = tableOffset - delta
        end
        Refresh()
    end)
    tinsert(UISpecialFrames, addonName .. "Lobby")

    ns.ui.Label(window, "Tables", MARGIN, HEADER_TOP - 7, "GameFontNormalSmall")
    window.create = parts.Button(window, "New table", 96)
    window.create:SetScript("OnClick", function() ns.ShowNewTable() end)
    window.joining = parts.Text(window, "GameFontHighlightSmall")
    window.joining:SetPoint("RIGHT", window.create, "LEFT", -10, 0)
    window.joining:SetText("|cff9d9d9dJoining...|r")
    window.joining:Hide()
    window.tablesRule = style.Divider(window, RULE_Y, MARGIN, listWidth)
    window.playersRule = style.Divider(window, RULE_Y, MARGIN, SIDE)

    window.split = window:CreateTexture(nil, "BORDER")
    window.split:SetWidth(1)
    local function PaintSplit()
        local border = style.Color("border")
        window.split:SetColorTexture(border[1], border[2], border[3], 0.8)
    end
    PaintSplit()
    parts.OnRepaint(PaintSplit)
    window.playersLabel = ns.ui.Label(window, "Players", 0, 0, "GameFontNormalSmall")

    window.noTables = parts.Text(window, "GameFontHighlightSmall")
    window.noTables:SetPoint("TOPLEFT", MARGIN, TABLE_TOP - 8)
    window.noTables:SetText("No tables yet. Start one with New table, and guildmates can sit or watch.")
    window.noPlayers = parts.Text(window, "GameFontHighlightSmall")
    window.noPlayers:SetWidth(SIDE - 16)
    window.noPlayers:SetText("Guildmates with the addon show up here a few seconds after they log in.")

    window.chatRule = style.Divider(window, -300, MARGIN, listWidth)
    window.chatLabel = ns.ui.Label(window, "Guild Lobby", 0, 0, "GameFontNormalSmall")
    window.chatGrip = CreateFrame("Button", nil, window)
    window.chatGrip:SetHeight(9)
    window.chatGrip:SetFrameLevel(window:GetFrameLevel() + 5)
    window.chat = parts.ChatLog(window)
    window.chat:Fill(ns.chat.Lines("lobby"))
    window.chatInput = parts.ChatInput(window, function(text) return ns.chat.Send("lobby", text) end)
    window.chatInput:SetPoint("BOTTOMLEFT", MARGIN, MARGIN)

    -- Lobby options live behind a gear, like each game's.
    window.gear = style.IconButton(window, "gear", 22, 14)
    window.gear:SetPoint("TOPRIGHT", -34, -8)
    window.gear:HookScript("OnEnter", function(self) ns.ui.Tip(self, "Options", "Badges, sounds, notices and Flavor") end)
    window.gear:HookScript("OnLeave", function() GameTooltip:Hide() end)
    window.menu = parts.Menu(window, window.gear)
    window.menu:AddCheck("Ring-style player badges", ns.BadgeRings, ns.SetBadgeRings)
    window.menu:AddCheck("Game sounds", ns.SoundsOn, ns.SetSoundsOn)
    window.menu:AddDivider()
    ns.ui.Label(window.menu, "While the lobby is closed", 12, window.menu.y - 2, "GameFontNormalSmall")
    window.menu.y = window.menu.y - 20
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

    SetUpGrip()
    parts.Resizable(window, "lobby", { MIN_WIDTH, MIN_HEIGHT, MAX_WIDTH, MAX_HEIGHT }, Layout)
    window:HookScript("OnShow", function()
        ns.notices.Seen()
        ns.RequestRoster()
        Layout()
    end)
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
end

ns.Listen("LOADED", function()
    style.Init(ns.db)
    style.Apply()
end)
ns.Listen("LOGIN", function() style.Settle() end)
ns.Listen("PEERS", Refresh)
ns.Listen("ROSTER", Refresh)
ns.Listen("TABLES", Refresh)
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
