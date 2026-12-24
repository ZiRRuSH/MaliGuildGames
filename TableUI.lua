local addonName, ns = ...
local style, parts, T, kit = ns.style, ns.parts, ns.tables, ns.tablekit

local MAX_SEATS = 8
local WIDTH, HEIGHT = 560, 540
local MIN_WIDTH, MIN_HEIGHT, MAX_WIDTH, MAX_HEIGHT = 480, 470, 1000, 1100

local tableWindow, newTable, invite
local shownId

-- Table window: the lobby's room with your table drawn large, its seats,
-- status, chat and table controls. The game itself has its own window (GameUI.lua).

local function SeatName(t, seat)
    local name = t.seats[seat]
    local match = ns.match.Current()
    if not name and match and match.tableId == t.id and match.state.jester and match.state.jester[seat] then
        return T.BotName(t, seat)
    elseif not name then
        return "Someone"
    elseif T.IsBot(name) then
        return T.BotName(t, seat)
    end
    return ns.IsMe(name) and "You" or ns.FirstName(name)
end

function ns.MatchStatus(t, match, hosting)
    local result = match.result
    local after = hosting and " Rematch when you're ready."
        or (" Waiting for " .. ns.FirstName(t.host) .. " to start a rematch.")
    if result then
        local reason = match.game.ResultReason and match.game.ResultReason(result)
        local text = ns.ResultText(t, result, after)
        return reason and (reason .. " " .. text) or text
    end
    local own = match.game.Status and match.game.Status(match.state, T.SeatOf(t, ns.player), t)
    if own then
        return own
    end
    local turn = match.game.Turn(match.state)
    local mover = turn and SeatName(t, turn)
    local note = match.game.Note and match.game.Note(match.state)
    note = note and (note .. " ") or ""
    if match.considering then
        note = "Jester is considering your draw offer. " .. note
    elseif match.drawNote then
        note = match.drawNote .. " " .. note
    end
    if mover == "You" then
        return note .. "Your turn." .. (match.game.turnHint and (" " .. match.game.turnHint) or "")
    end
    -- Watchers have no side of their own, so they're told whose move it is by color.
    if turn and not T.SeatOf(t, ns.player) then
        local side = match.game.SeatName and match.game.SeatName(match.state, turn)
        return note .. (mover or "Someone") .. " to move" .. (side and (" (" .. side .. ")") or "") .. "."
    end
    return note .. (mover or "Someone") .. " is thinking..."
end

function ns.ResultText(t, result, after)
    if result.abandoned then
        return "The game ended because a player left."
    elseif result.left then
        local winner = SeatName(t, result.winner)
        return "Your opponent left. " .. (winner == "You" and "You win!" or (winner .. " wins."))
    elseif result.draw then
        return "It's a draw!" .. after
    end
    local winner = SeatName(t, result.winner)
    local text = winner == "You" and "You win!" or (winner .. " wins.")
    if result.with then
        local partner = SeatName(t, result.with)
        if partner == "You" then winner, partner = partner, winner end
        text = winner .. " and " .. partner .. (winner == "You" and " win!" or " win.")
    end
    if result.resigned then
        local quitter = SeatName(t, result.resigned)
        text = (quitter == "You" and "You resigned. " or (quitter .. " resigned. ")) .. text
    end
    return text .. after
end

-- The end-of-game plaque: its headline, and whether the result is yours.
function ns.ResultHeadline(t, result)
    if result.draw then
        return "It's a draw", "draw"
    end
    local winner = SeatName(t, result.winner)
    local partner = result.with and SeatName(t, result.with)
    if partner == "You" then winner, partner = partner, winner end
    if winner == "You" then
        return partner and ("You and " .. partner .. " win!") or "You win!", "win"
    end
    local text = partner and (winner .. " and " .. partner .. " win") or (winner .. " wins")
    return text, T.SeatOf(t, ns.player) and "lose" or "watch"
end

-- The line under it: a resign or a walkout, else the game's own score or reason.
function ns.ResultLine(t, match)
    local result = match.result
    if result.resigned or result.left then
        local who = SeatName(t, result.resigned or result.left)
        local verb = result.resigned and " resigned" or " left"
        return who .. verb
    end
    local game = match.game
    local line = game.ResultLine and game.ResultLine(match.state, result)
    if not line and game.ResultReason then line = game.ResultReason(result) end
    return line and (line:gsub("%.$", "")) or nil
end

local function LevelName(game, level)
    for _, entry in ipairs(ns.games[game].botLevels or {}) do
        if entry[1] == level then
            return entry[2]
        end
    end
    return "Normal"
end

local function CurrentMatch(t)
    local match = ns.match.Current()
    if match and match.tableId == t.id and not (match.result and not T.Ready(t)) then
        return match
    end
end

local TOKEN = 30
local FLOOR_TOP, MARGIN, GAP = 41, 10, 8
local HEAD_H, BAR_H, CHAT_MIN = 48, 44, 110
local STRIP_H = 32
local INVITE_W, INVITE_ROW, INVITE_ROWS = 290, 38, 8
local GLASS = 0.55
-- The tallest table with its seats and names, in lobby units, so the scale fits it.
local STAGE_UNITS_H, STAGE_UNITS_W = 168, 236
local SHIFT = { darts = 26 }

local function Glass(parent, corner)
    local glass = CreateFrame("Frame", nil, parent)
    glass.fill = ns.cards.Rounded(glass, "round", corner or 12, "BACKGROUND", 0)
    glass.fill:SetColor(0, 0, 0, GLASS)
    return glass
end

-- Who's in a seat, as their token's caption says it.
local function Caption(t, index)
    local seated = t.seats[index]
    local match = ns.match.Current()
    if not seated then
        if match and match.tableId == t.id and match.state.jester and match.state.jester[index] then
            return T.BotName(t, index), T.BotName(t, index)
        end
        return nil
    elseif T.IsBot(seated) then
        return T.BotName(t, index), T.BotName(t, index)
    end
    return ns.IsMe(seated) and "You" or ns.FirstName(seated), seated
end

-- People you could bring to your table: guildmates and friends online with the addon, not seated anywhere.
local function Candidates(t)
    local list = {}
    for name in pairs(ns.peers) do
        if not ns.IsMe(name) and ns.IsOnline(name) and (ns.IsGuildmate(name) or ns.friends.Is(name))
            and not T.SeatOf(t, name) then
            local status = T.StatusOf(name)
            if status ~= "seated" and status ~= "playing" then list[#list + 1] = name end
        end
    end
    table.sort(list, function(a, b) return a:lower() < b:lower() end)
    return list
end

local RefreshInvite

local function RefreshStage(t)
    local stage = tableWindow.stage
    local supported = T.Supported(t)
    local kind = supported and ns.lobbyRoom.Kind(t.game) or "other"
    for key, mini in pairs(tableWindow.minis) do mini:SetShown(key == kind) end
    local mini = tableWindow.minis[kind]
    if not mini then
        mini = ns.lobbyRoom.Build(kind, stage)
        mini:SetFrameLevel(stage:GetFrameLevel() + 1)
        mini.spots = nil
        tableWindow.minis[kind] = mini
    end
    local scale = tableWindow.stageScale or 1.6
    mini:SetScale(scale)
    mini:ClearAllPoints()
    mini:SetPoint("CENTER", stage, "CENTER", 0, SHIFT[kind] or 0)
    mini:Show()
    mini:Paint(t)
    local count = #t.seats
    local here, role = T.Where(ns.player)
    for index, seat in ipairs(tableWindow.seats) do
        if index <= count then
            local caption, name = Caption(t, index)
            seat.index, seat.player = index, name
            local x, y = mini:SeatAt(index, count)
            seat:ClearAllPoints()
            seat:SetPoint("CENTER", mini, "CENTER", x * scale, y * scale)
            seat.avatar:SetPlayer(name)
            local crowned = name ~= nil and t.seats[index] == t.host
            seat.crown:SetShown(crowned)
            seat.name:SetText(caption or "")
            seat.name:ClearAllPoints()
            if y > 0 and crowned then
                -- Above the token the crown takes the left, so the host's name starts after it.
                seat.name:SetPoint("BOTTOMLEFT", seat, "TOP", 4, 3)
            elseif y > 0 then
                seat.name:SetPoint("BOTTOM", seat, "TOP", 0, 3)
            else
                seat.name:SetPoint("TOP", seat, "BOTTOM", 0, -3)
            end
            seat.canSit = not name and role == "watch" and here == t and t.open and t.state ~= "playing"
            seat.canInvite = not name and T.CanInvite() ~= nil
            seat:Show()
        else
            seat:Hide()
        end
    end
end

local function RefreshStrip(t, hosting)
    local strip = tableWindow.strip
    local first = hosting and T.Suggestions()[1] or nil
    strip:SetShown(first ~= nil and T.CanInvite() ~= nil)
    if not strip:IsShown() then return end
    strip.name = first.name
    local more = #T.Suggestions() - 1
    strip.text:SetText(ns.FirstName(first.from) .. " suggests inviting " .. first.name
        .. (more > 0 and ("  |cff9d9d9d(" .. more .. " more)|r") or ""))
end

local function RefreshTable()
    if not tableWindow or not tableWindow:IsShown() then
        return
    end
    local t = shownId and T.Get(shownId)
    local here, role = T.Where(ns.player)
    if not t or here ~= t then
        tableWindow:Hide()
        return
    end
    local hosting = T.Mine() == t
    local match = CurrentMatch(t)
    style.SetText(tableWindow.title, T.Name(t))
    local game = ns.games[t.game]
    parts.Art(tableWindow.icon, style.Icon(game and game.icon or "table"))
    if t.practice then
        tableWindow.subtitle:SetText(ns.GameLabel(t.game, t.mode) .. "  |cff9d9d9dAgainst the computer, "
            .. LevelName(t.game, t.level) .. "|r")
    else
        tableWindow.subtitle:SetText(ns.GameLabel(t.game, t.mode) .. "  |cff9d9d9d"
            .. (t.open and "Open table" or "Private table")
            .. (t.hostInvites and ", only " .. (hosting and "you invite" or (ns.FirstName(t.host) .. " invites")) or "")
            .. "|r")
    end
    tableWindow.watchers:SetText(t.watcherCount == 1 and "1 watching" or (t.watcherCount .. " watching"))
    tableWindow.watchers:SetShown(t.watch and not t.practice)
    tableWindow.eye:SetShown(t.watch and not t.practice)
    if match then
        tableWindow.status:SetText(ns.MatchStatus(t, match, hosting))
    elseif t.state == "playing" then
        tableWindow.status:SetText("Catching up on the game...")
    elseif T.IsFull(t) then
        tableWindow.status:SetText(hosting and "Everyone's seated. Start when you're ready."
            or "Everyone's seated. Waiting for " .. ns.FirstName(t.host) .. " to start.")
    elseif T.Ready(t) then
        tableWindow.status:SetText(hosting and "Enough players to start. Start now, or wait for more to sit."
            or "Waiting for " .. ns.FirstName(t.host) .. " to start. More players can still sit.")
    else
        tableWindow.status:SetText(hosting and "Waiting for players. Invite someone, or wait for them to sit."
            or "Waiting for more players.")
    end
    RefreshStage(t)
    RefreshStrip(t, hosting)
    local bar = tableWindow.bar
    tableWindow.start:SetShown(hosting and t.state ~= "playing")
    tableWindow.start:SetEnabled(T.Ready(t))
    tableWindow.start:SetText((t.gameNumber or 0) > 0 and "Rematch" or "Start")
    tableWindow.show:SetShown(match ~= nil and not ns.GameShown())
    -- After a game the host sees Rematch and Show game together, side by side.
    tableWindow.show:ClearAllPoints()
    if tableWindow.start:IsShown() then
        tableWindow.show:SetPoint("LEFT", tableWindow.start, "RIGHT", 6, 0)
    else
        tableWindow.show:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 8, 8)
    end
    local can = T.CanInvite()
    tableWindow.invite:SetShown(can ~= nil)
    tableWindow.invite:SetText(can == "suggest" and "Suggest invite" or "Invite")
    tableWindow.invite:ClearAllPoints()
    local after = (tableWindow.show:IsShown() and tableWindow.show) or (tableWindow.start:IsShown() and tableWindow.start)
    if after then
        tableWindow.invite:SetPoint("LEFT", after, "RIGHT", 6, 0)
    else
        tableWindow.invite:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 8, 8)
    end
    if not can then tableWindow.invitePanel:Hide() end
    if hosting then
        tableWindow.leave:SetText("Close table")
    else
        tableWindow.leave:SetText(role == "watch" and "Stop watching" or "Leave seat")
    end
    RefreshInvite()
end
ns.RefreshTable = RefreshTable

-- The room fills the window; the table takes what's left between the header
-- and the buttons, scaled to fit, and the chat keeps at least its minimum.
local function Layout()
    local width, height = tableWindow:GetWidth(), tableWindow:GetHeight()
    tableWindow.floor:Resize(width - 2, height - FLOOR_TOP - 1)
    local inner = width - MARGIN * 2
    local top = -FLOOR_TOP - MARGIN
    tableWindow.head:ClearAllPoints()
    tableWindow.head:SetPoint("TOPLEFT", MARGIN, top)
    tableWindow.head:SetSize(inner, HEAD_H)
    local free = height - FLOOR_TOP - MARGIN - HEAD_H - GAP * 3 - BAR_H - MARGIN
    local stageH = math.max(180, math.min(free - CHAT_MIN, 340))
    local stageTop = top - HEAD_H - GAP
    tableWindow.stage:ClearAllPoints()
    tableWindow.stage:SetPoint("TOPLEFT", MARGIN, stageTop)
    tableWindow.stage:SetSize(inner, stageH)
    tableWindow.stageScale = math.max(1.1, math.min(stageH / STAGE_UNITS_H, inner / STAGE_UNITS_W, 2.4))
    tableWindow.bar:ClearAllPoints()
    tableWindow.bar:SetPoint("TOPLEFT", MARGIN, stageTop - stageH - GAP)
    tableWindow.bar:SetSize(inner, BAR_H)
    tableWindow.chatPanel:ClearAllPoints()
    tableWindow.chatPanel:SetPoint("TOPLEFT", MARGIN, stageTop - stageH - GAP - BAR_H - GAP)
    tableWindow.chatPanel:SetPoint("BOTTOMRIGHT", -MARGIN, MARGIN)
    RefreshTable()
end

local function Place()
    local saved = ns.charDB and ns.charDB.tablePoint
    tableWindow:ClearAllPoints()
    if saved then
        tableWindow:SetPoint(saved[1], UIParent, saved[2], saved[3], saved[4])
    elseif ns.lobbyWindow and ns.lobbyWindow:IsShown() then
        tableWindow:SetPoint("TOPLEFT", ns.lobbyWindow, "TOPRIGHT", 8, 0)
    else
        tableWindow:SetPoint("CENTER")
    end
end

local function SeatTip(seat)
    if seat.player then
        ns.ui.Tip(seat, seat.player)
    elseif seat.canInvite then
        ns.ui.Tip(seat, "Open seat", "Click to invite someone.")
    elseif seat.canSit then
        ns.ui.Tip(seat, "Open seat", "Click to sit here.")
    else
        ns.ui.Tip(seat, "Open seat")
    end
end

local function CreateSeat(stage)
    local seat = CreateFrame("Button", nil, stage)
    seat:SetSize(TOKEN, TOKEN)
    seat:SetFrameLevel(stage:GetFrameLevel() + 6)
    seat.avatar = parts.Avatar(seat, TOKEN)
    seat.avatar:SetPoint("CENTER")
    seat.plus = seat.avatar.plus
    seat.crown = seat.avatar:CreateTexture(nil, "OVERLAY", nil, 7)
    ns.cards.WearCrown(seat.crown, seat.avatar, TOKEN)
    seat.name = parts.Text(seat, "GameFontHighlightSmall")
    seat.name:SetJustifyH("CENTER")
    seat:SetScript("OnClick", function(self)
        if self.player then return end
        local t = shownId and T.Get(shownId)
        if self.canInvite then
            tableWindow.invitePanel:SetShown(not tableWindow.invitePanel:IsShown())
            RefreshInvite()
        elseif self.canSit and t then
            T.Sit(t.id, self.index)
        end
    end)
    seat:SetScript("OnEnter", function(self)
        if not self.player then parts.LightSeat(self, true) end
        SeatTip(self)
    end)
    seat:SetScript("OnLeave", function(self)
        parts.LightSeat(self, false)
        GameTooltip:Hide()
    end)
    return seat
end

-- The Invite panel: guildmates and friends who could sit, and a name box for anyone else.
local function InviteName(name)
    if not name or name == "" then return end
    if T.Invite(name) then
        local t = shownId and T.Get(shownId)
        tableWindow.invited[(t and t.id or "") .. ":" .. name:lower()] = true
    end
    RefreshInvite()
end

local LIST_TOP, ROWS_TOP, BOX_H = 50, 30, 96

function RefreshInvite()
    local panel = tableWindow and tableWindow.invitePanel
    if not panel or not panel:IsShown() then return end
    local t = shownId and T.Get(shownId)
    local can = T.CanInvite()
    if not t or not can then
        panel:Hide()
        return
    end
    local suggest = can == "suggest"
    panel.title:SetText(suggest and "Suggest an invite" or "Invite to your table")
    local list = Candidates(t)
    for index, row in ipairs(panel.rows) do
        local name = list[index]
        row.player = name
        if name then
            row.avatar:SetPlayer(name)
            style.SetText(row.name, name)
            local status = T.StatusOf(name)
            row.status:SetText(status == "watching" and "Watching" or (status == "away" and "Away") or "In lobby")
            local done = tableWindow.invited[t.id .. ":" .. name:lower()]
            row.button:SetText(done and (suggest and "Asked" or "Invited") or (suggest and "Suggest" or "Invite"))
            row.button:SetEnabled(not done)
            row:Show()
        else
            row:Hide()
        end
    end
    local shown = math.min(#list, #panel.rows)
    panel.empty:SetShown(#list == 0)
    local listH = ROWS_TOP + math.max(1, shown) * INVITE_ROW + 8
    panel.list:SetHeight(listH)
    panel.byName:ClearAllPoints()
    panel.byName:SetPoint("TOPLEFT", panel.list, "BOTTOMLEFT", 0, -10)
    panel.send:SetText(suggest and "Suggest" or "Invite")
    if suggest then
        panel.note:SetText("Only " .. ns.FirstName(t.host) .. " invites here. Yours go to them as suggestions.")
    elseif t.hostInvites then
        panel.note:SetText("Only you invite here. Guests can suggest names.")
    else
        panel.note:SetText("Anyone seated can invite.")
    end
    local height = LIST_TOP + listH + 10 + BOX_H + 12
    panel:SetHeight(height)
    panel.floor:Resize(INVITE_W - 2, height - 42)
end

-- The Invite panel: a small window in the same room, with the people you could
-- bring on one pane of glass and a box for anyone else on another.
local function CreateInvitePanel()
    local panel = CreateFrame("Frame", nil, tableWindow)
    tableWindow.invitePanel = panel
    panel:SetSize(INVITE_W, 300)
    panel:SetPoint("TOPLEFT", tableWindow, "TOPRIGHT", 8, -60)
    panel:EnableMouse(true)
    panel:Hide()
    ns.ui.Skin(panel)
    local base = panel:GetFrameLevel()
    style.Divider(panel, -40)
    panel.title = ns.ui.Label(panel, "Invite to your table", 14, -13, "GameFontNormal")
    panel.close = style.CloseButton(panel, function() panel:Hide() end)
    panel.floor = ns.cards.Room(panel, INVITE_W - 2, 258)
    panel.floor:SetPoint("TOPLEFT", 1, -41)
    panel.floor:SetFrameLevel(base + 1)
    panel.floor.flat = true
    panel.floor:Apply(ns.LobbyRoomKey())

    local list = Glass(panel)
    list:SetFrameLevel(base + 3)
    list:SetPoint("TOPLEFT", 10, -LIST_TOP)
    list:SetWidth(INVITE_W - 20)
    panel.list = list
    ns.ui.Label(list, "ONLINE, NOT SEATED", 12, -10, "GameFontDisableSmall")
    panel.empty = parts.Text(list, "GameFontDisableSmall")
    panel.empty:SetPoint("TOPLEFT", 12, -ROWS_TOP - 8)
    panel.empty:SetText("Nobody free right now.")
    panel.rows = {}
    for index = 1, INVITE_ROWS do
        local row = CreateFrame("Frame", nil, list)
        row:SetSize(INVITE_W - 44, INVITE_ROW - 4)
        row:SetPoint("TOPLEFT", 12, -ROWS_TOP - (index - 1) * INVITE_ROW)
        row.avatar = parts.Avatar(row, 28)
        row.avatar:SetPoint("LEFT", 0, 0)
        row.name = parts.Text(row, "GameFontHighlightSmall")
        row.name:SetPoint("TOPLEFT", row, "TOPLEFT", 38, -3)
        row.name:SetWidth(INVITE_W - 44 - 38 - 74)
        row.name:SetWordWrap(false)
        row.status = parts.Text(row, "GameFontHighlightSmall")
        style.Font(row.status, 10)
        row.status:SetPoint("TOPLEFT", row, "TOPLEFT", 38, -18)
        row.status:SetTextColor(0.62, 0.62, 0.62)
        row.button = kit.Action(row, "Invite", 68, 24, kit.MALI)
        row.button:SetPoint("RIGHT", 0, 0)
        row.button:SetScript("OnClick", function() InviteName(row.player) end)
        panel.rows[index] = row
    end

    local box = Glass(panel)
    box:SetFrameLevel(base + 3)
    box:SetPoint("TOPLEFT", list, "BOTTOMLEFT", 0, -10)
    box:SetSize(INVITE_W - 20, BOX_H)
    panel.byName = box
    ns.ui.Label(box, "ANYONE ELSE, BY NAME", 12, -10, "GameFontDisableSmall")
    panel.box = CreateFrame("EditBox", nil, box)
    panel.box:SetFontObject(ChatFontNormal)
    panel.box:SetSize(INVITE_W - 20 - 24 - 74, 24)
    panel.box:SetPoint("TOPLEFT", 12, -28)
    panel.box:SetAutoFocus(false)
    panel.box:SetMaxLetters(48)
    style.EditBox(panel.box, "Character name")
    local function SendBox()
        local name = ns.CleanName(panel.box:GetText() or "")
        if name then
            panel.box:SetText("")
            InviteName(name)
        end
    end
    panel.box:SetScript("OnEnterPressed", SendBox)
    panel.box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    panel.send = kit.Action(box, "Invite", 68, 24, kit.MALI)
    panel.send:SetPoint("LEFT", panel.box, "RIGHT", 6, 0)
    panel.send:SetScript("OnClick", SendBox)
    panel.note = parts.Text(box, "GameFontDisableSmall")
    panel.note:SetPoint("TOPLEFT", 12, -62)
    panel.note:SetWidth(INVITE_W - 44)
    panel:HookScript("OnShow", RefreshInvite)
    panel:HookScript("OnHide", function() panel.box:ClearFocus() end)
end

local function CreateTableWindow()
    tableWindow = parts.Window(addonName .. "Table", WIDTH, HEIGHT, "Table")
    ns.tableWindow = tableWindow
    tinsert(UISpecialFrames, addonName .. "Table")
    tableWindow:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, relative, x, y = self:GetPoint()
        ns.charDB.tablePoint = { point, relative, x, y }
    end)
    tableWindow.minis, tableWindow.invited = {}, {}
    local base = tableWindow:GetFrameLevel()

    -- The lobby's room, evenly lit, filling the window below the title.
    tableWindow.floor = ns.cards.Room(tableWindow, WIDTH - 2, HEIGHT - FLOOR_TOP - 1)
    tableWindow.floor:SetPoint("TOPLEFT", 1, -FLOOR_TOP)
    tableWindow.floor:SetFrameLevel(base + 1)
    tableWindow.floor.flat = true
    tableWindow.floor:Apply(ns.LobbyRoomKey())

    -- The header: the game and its kind of table, who's watching, and where things stand.
    local head = Glass(tableWindow)
    head:SetFrameLevel(base + 3)
    tableWindow.head = head
    tableWindow.icon = head:CreateTexture(nil, "ARTWORK")
    tableWindow.icon:SetSize(18, 18)
    tableWindow.icon:SetPoint("TOPLEFT", 10, -7)
    tableWindow.icon:SetVertexColor(0.95, 0.91, 0.83)
    tableWindow.subtitle = parts.Text(head, "GameFontHighlightSmall")
    tableWindow.subtitle:SetPoint("LEFT", tableWindow.icon, "RIGHT", 8, 0)
    tableWindow.watchers = parts.Text(head, "GameFontHighlightSmall")
    tableWindow.watchers:SetPoint("TOPRIGHT", -12, -10)
    tableWindow.eye = parts.Icon(head, "eye", 14)
    tableWindow.eye:SetPoint("RIGHT", tableWindow.watchers, "LEFT", -6, 0)
    tableWindow.status = parts.Text(head, "GameFontHighlightSmall")
    tableWindow.status:SetPoint("TOPLEFT", 12, -29)
    tableWindow.status:SetPoint("RIGHT", head, "RIGHT", -12, 0)
    tableWindow.status:SetJustifyV("TOP")
    tableWindow.status:SetTextColor(0.45, 0.87, 0.47)

    -- The table itself, drawn as in the lobby, with a token for every seat.
    local stage = CreateFrame("Frame", nil, tableWindow)
    stage:SetFrameLevel(base + 3)
    tableWindow.stage = stage
    tableWindow.seats = {}
    for index = 1, MAX_SEATS do tableWindow.seats[index] = CreateSeat(stage) end

    -- A guest's suggestion, for the host to act on.
    local strip = Glass(stage, 10)
    strip:SetFrameLevel(stage:GetFrameLevel() + 8)
    strip:SetHeight(STRIP_H)
    strip:SetPoint("BOTTOMLEFT", 0, 0)
    strip:SetPoint("BOTTOMRIGHT", 0, 0)
    strip.text = parts.Text(strip, "GameFontHighlightSmall")
    strip.text:SetPoint("LEFT", 12, 0)
    strip.dismiss = kit.Action(strip, "Dismiss", 76, 22)
    strip.dismiss:SetPoint("RIGHT", -6, 0)
    strip.dismiss:SetScript("OnClick", function() T.DismissSuggestion(strip.name) end)
    strip.invite = kit.Action(strip, "Invite", 70, 22, kit.MALI)
    strip.invite:SetPoint("RIGHT", strip.dismiss, "LEFT", -6, 0)
    strip.invite:SetScript("OnClick", function() InviteName(strip.name) end)
    strip:Hide()
    tableWindow.strip = strip

    local bar = Glass(tableWindow)
    bar:SetFrameLevel(base + 3)
    tableWindow.bar = bar
    tableWindow.start = kit.Action(bar, "Start", 96, 28, kit.GO)
    tableWindow.start:SetPoint("BOTTOMLEFT", 8, 8)
    tableWindow.start:SetScript("OnClick", function() T.Start() end)
    tableWindow.show = kit.Action(bar, "Show game", 104, 28, kit.MALI)
    tableWindow.show:SetPoint("BOTTOMLEFT", 8, 8)
    tableWindow.show:SetScript("OnClick", function() ns.ShowGame() end)
    tableWindow.invite = kit.Action(bar, "Invite", 110, 28, kit.MALI)
    tableWindow.invite:SetScript("OnClick", function()
        tableWindow.invitePanel:SetShown(not tableWindow.invitePanel:IsShown())
        RefreshInvite()
    end)
    tableWindow.leave = kit.Action(bar, "Leave seat", 116, 28, kit.STOP)
    tableWindow.leave:SetPoint("BOTTOMRIGHT", -8, 8)
    tableWindow.leave:SetScript("OnClick", function()
        T.Leave()
        tableWindow:Hide()
    end)

    local chat = Glass(tableWindow)
    chat:SetFrameLevel(base + 3)
    tableWindow.chatPanel = chat
    tableWindow.chat = parts.ChatLog(chat)
    tableWindow.chat:SetPoint("TOPLEFT", 12, -8)
    tableWindow.chat:SetPoint("BOTTOMRIGHT", -12, 12 + 24 + 6)
    tableWindow.chatInput = parts.ChatInput(chat, function(text) return ns.chat.Send("table", text) end)
    tableWindow.chatInput:SetPoint("BOTTOMLEFT", 10, 10)
    tableWindow.chatInput:SetPoint("BOTTOMRIGHT", -10, 10)

    CreateInvitePanel()
    parts.Resizable(tableWindow, "table", { MIN_WIDTH, MIN_HEIGHT, MAX_WIDTH, MAX_HEIGHT }, Layout)
    tableWindow:HookScript("OnShow", Layout)
    tableWindow:HookScript("OnHide", function() tableWindow.invitePanel:Hide() end)
    style.Prime(tableWindow)
    Layout()
end

function ns.ShowTable(t)
    if not tableWindow then
        CreateTableWindow()
    end
    shownId = t.id
    -- The game window stands in for the table while it's open.
    if ns.GameShown() then
        ns.ui.Front(ns.GameWindow())
        return
    end
    if not tableWindow:IsShown() then
        Place()
    end
    tableWindow:Show()
    ns.ui.Front(tableWindow)
    RefreshTable()
end

-- Back to wherever you are: your game if one is on, otherwise your table.
function ns.BackToTable()
    local here = T.Where(ns.player)
    if not here then
        return false
    end
    if ns.match.Current() then
        ns.ShowGame()
        if ns.GameWindow() then ns.ui.Front(ns.GameWindow()) end
    else
        ns.ShowTable(here)
    end
    return true
end

-- New table dialog

local GAME_GROUPS = {
    { "Card games", { "holdem", "spades", "hearts", "thirtyone" } },
    { "Board games", { "chess" } },
    { "Pub games", { "darts", "billiards", "shuffleboard" } },
}

local choice = { game = "chess", open = true, watch = true, hostInvites = false, practice = false, level = "normal",
    modes = {}, rules = {}, bots = 3 }
-- The window in the lobby's room: the game on one pane of glass, then either
-- the table's options or its house rules on another, each as tall as it needs.
local NEW_W = 320
local PANE_W = NEW_W - 32
local GAME_TOP, GAME_H, TABS_GAP, PANE_GAP = -52, 66, 12, 10
local CHECK_ROW, RULE_ROW, COMPUTER_ROW = 30, 32, 36
local HELP_W = PANE_W - 62
local FOOTER = 14 + 28 + 16

local function Levels()
    return ns.games[choice.game].botLevels
end

-- A game's rules for the Table tab, or its house rules for the other one;
-- with a mode, only the rules that apply to it.
local function RulesOf(gameId, house, mode)
    local list = {}
    for _, rule in ipairs(ns.games[gameId].tableRules or {}) do
        if (rule.house or false) == house and (not mode or ns.RuleApplies(rule, mode)) then list[#list + 1] = rule end
    end
    return list
end

-- How tall a wrapped description is: what the game measures, or a guess from
-- its length if the font isn't ready to measure.
local function HelpHeight(text)
    local ok, height = pcall(text.GetStringHeight, text)
    local lines = math.max(1, math.ceil(#(text:GetText() or "") * 5.6 / HELP_W))
    return math.max(ok and type(height) == "number" and height or 0, lines * 12)
end

local function SetHeight(height)
    newTable:SetHeight(height)
    newTable.floor:Resize(NEW_W - 2, height - 42)
end

local function UpdatePractice()
    local canPractice = Levels() ~= nil
    if not canPractice then
        choice.practice = false
    end
    newTable.practice:SetChecked(choice.practice)
    newTable.practice:SetEnabled(canPractice)
    newTable.practiceLabel:SetAlpha(canPractice and 1 or 0.45)
    for _, key in ipairs({ "open", "watch", "hostInvites" }) do
        newTable[key]:SetEnabled(not choice.practice)
        newTable[key .. "Label"]:SetAlpha(choice.practice and 0.45 or 1)
    end
    newTable.computer:SetShown(choice.practice)
    newTable.computerLabel:SetShown(choice.practice)
    newTable.computer:Update()
    local many = (ns.games[choice.game].botSeats or 1) > 1 and not ns.games[choice.game].fillSeats
    newTable.bots:SetShown(choice.practice and many)
    newTable.bots:Update()
    local hasModes = ns.games[choice.game].modes ~= nil
    newTable.mode:SetShown(hasModes)
    newTable.modeLabel:SetShown(hasModes)
    newTable.modeLabel:SetText(ns.games[choice.game].modeLabel or "Mode")
    newTable.mode:Update()
    local mode = hasModes and ns.GameMode(choice.game, choice.modes[choice.game]) or nil
    local rules = RulesOf(choice.game, false, mode)
    local house = RulesOf(choice.game, true, mode)
    local tabs = #house > 0
    if not tabs then newTable.tab = "table" end
    local onHouse = newTable.tab == "house"
    newTable.tabs:SetShown(tabs)
    newTable.tableTab:SetFill(onHouse and kit.PLAIN or kit.MALI)
    newTable.houseTab:SetFill(onHouse and kit.MALI or kit.PLAIN)
    local top = GAME_TOP - GAME_H - TABS_GAP - (tabs and (26 + PANE_GAP) or 0)
    -- The Table tab: the checks, the computer when practising, then the game's table rules.
    local rulesTop = 4 * CHECK_ROW + 14 + (choice.practice and COMPUTER_ROW or 0)
    for game, panel in pairs(newTable.rulePanels) do
        panel:SetShown(game == choice.game)
        panel:ClearAllPoints()
        panel:SetPoint("TOPLEFT", 0, -rulesTop)
        if game == choice.game then panel:Refresh(mode) end
    end
    local body = newTable.body
    body:ClearAllPoints()
    body:SetPoint("TOPLEFT", 16, top)
    body:SetHeight(rulesTop + #rules * RULE_ROW + 8)
    body:SetShown(not onHouse)
    local houseHeight = 0
    for game, panel in pairs(newTable.housePanels) do
        panel:SetShown(onHouse and game == choice.game)
        if game == choice.game then houseHeight = panel:Refresh(mode) end
    end
    newTable.house:ClearAllPoints()
    newTable.house:SetPoint("TOPLEFT", 16, top)
    newTable.house:SetHeight(houseHeight + 12)
    newTable.house:SetShown(onHouse)
    SetHeight(-top + (onHouse and newTable.house or body):GetHeight() + FOOTER)
end

-- The table rules a game offers (aim speed, a round limit...), one row each.
-- House rules get a description under each, and take the height it needs.
local function RulePanel(parent, gameId, house)
    local panel = CreateFrame("Frame", nil, parent)
    panel:SetPoint("TOPLEFT", 0, house and -12 or 0)
    panel:SetSize(PANE_W, 1)
    panel.rows = {}
    choice.rules[gameId] = choice.rules[gameId] or ns.TableRules(gameId)
    local picked = choice.rules[gameId]
    for index, rule in ipairs(RulesOf(gameId, house)) do
        local line = CreateFrame("Frame", nil, panel)
        line:SetSize(PANE_W, RULE_ROW)
        local row
        if rule.choices then
            ns.ui.Label(line, rule.label, 14, -6, "GameFontNormalSmall")
            row = ns.ui.Dropdown(line, 120, function()
                    local list = {}
                    for _, entry in ipairs(rule.choices) do
                        list[#list + 1] = { label = entry[2], value = entry[1] }
                    end
                    return list
                end,
                function() return picked[rule.key] end,
                function(value) picked[rule.key] = value end)
            row:SetPoint("TOPLEFT", 110, 0)
        else
            row = CreateFrame("CheckButton", nil, line, "UICheckButtonTemplate")
            row:SetPoint("TOPLEFT", 10, 4)
            row:SetScript("OnClick", function(self)
                picked[rule.key] = self:GetChecked() and true or false
                panel:Refresh(panel.mode)
            end)
            style.Check(row)
            row.label = ns.ui.Label(line, rule.label, 44, -5)
        end
        if house and rule.help then
            line.help = ns.ui.Label(line, rule.help, 44, rule.choices and -32 or -26, "GameFontDisableSmall")
            line.help:SetWidth(HELP_W)
            line.help:SetJustifyH("LEFT")
        end
        row.rule, row.line = rule, line
        panel.rows[index] = row
    end
    -- Only the rules for the chosen mode show, one under another, each as tall
    -- as its description. A rule another one already covers shows ticked and
    -- greyed while that one is on. Answers the height used.
    function panel:Refresh(mode)
        self.mode = mode
        local y = 0
        for _, row in ipairs(self.rows) do
            local on = not mode or ns.RuleApplies(row.rule, mode)
            row.line:SetShown(on)
            if on then
                local line = row.line
                local height = RULE_ROW
                if line.help then
                    height = (row.rule.choices and 32 or 26) + HelpHeight(line.help) + 10
                end
                line:SetHeight(height)
                line:ClearAllPoints()
                line:SetPoint("TOPLEFT", 0, -y)
                y = y + height
                if row.rule.choices then
                    row:Update()
                else
                    local covered = row.rule.impliedBy and picked[row.rule.impliedBy]
                    row:SetChecked(covered or picked[row.rule.key])
                    row:SetEnabled(not covered)
                    row.label:SetAlpha(covered and 0.45 or 1)
                end
            end
        end
        return y
    end
    return panel
end

local function Check(parent, label, index, key)
    local y = -10 - (index - 1) * CHECK_ROW
    local check = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    check:SetPoint("TOPLEFT", 10, y)
    check:SetScript("OnClick", function(self)
        choice[key] = self:GetChecked() and true or false
        UpdatePractice()
    end)
    style.Check(check)
    local text = ns.ui.Label(parent, label, 44, y - 9)
    check:SetChecked(choice[key])
    return check, text
end

local function CreateNewTable()
    newTable = parts.Window(addonName .. "NewTable", NEW_W, 300, "New table")
    tinsert(UISpecialFrames, addonName .. "NewTable")
    local base = newTable:GetFrameLevel()
    newTable.floor = ns.cards.Room(newTable, NEW_W - 2, 258)
    newTable.floor:SetPoint("TOPLEFT", 1, -41)
    newTable.floor:SetFrameLevel(base + 1)
    newTable.floor.flat = true
    newTable.floor:Apply(ns.LobbyRoomKey())

    local pick = Glass(newTable)
    pick:SetFrameLevel(base + 3)
    pick:SetPoint("TOPLEFT", 16, GAME_TOP)
    pick:SetSize(PANE_W, GAME_H)
    ns.ui.Label(pick, "Game", 12, -8, "GameFontNormalSmall")
    -- Every game under its kind, each with its icon.
    local entries = function()
        local list, placed = {}, {}
        local function Section(title, games)
            local rows = {}
            for _, game in ipairs(games) do
                if ns.games[game] and not placed[game] then rows[#rows + 1] = game end
            end
            if #rows == 0 then return end
            table.sort(rows, function(a, b) return ns.games[a].name < ns.games[b].name end)
            list[#list + 1] = { label = title, header = true }
            for _, game in ipairs(rows) do
                placed[game] = true
                list[#list + 1] = { label = ns.games[game].name, value = game, icon = style.Icon(ns.games[game].icon) }
            end
        end
        for _, group in ipairs(GAME_GROUPS) do Section(group[1], group[2]) end
        Section("More games", ns.gameOrder)
        return list
    end
    newTable.game = ns.ui.Dropdown(pick, 150, entries,
        function() return choice.game end,
        function(value)
            choice.game = value
            UpdatePractice()
        end)
    newTable.game:SetPoint("TOPLEFT", 12, -26)
    -- Every game shows at once, headings and all, with no scrolling.
    newTable.game.maxHeight = 330
    newTable.modeLabel = ns.ui.Label(pick, "Mode", 174, -8, "GameFontNormalSmall")
    newTable.mode = ns.ui.Dropdown(pick, PANE_W - 186, function()
            local list = {}
            for _, entry in ipairs(ns.games[choice.game].modes or {}) do
                list[#list + 1] = { label = entry[2], value = entry[1] }
            end
            return list
        end,
        function() return (ns.GameMode(choice.game, choice.modes[choice.game])) end,
        function(value)
            choice.modes[choice.game] = value
            UpdatePractice()
        end)
    newTable.mode:SetPoint("TOPLEFT", 174, -26)

    -- Games with house rules get two tabs: the table itself, and its house rules.
    newTable.tab = "table"
    newTable.tabs = CreateFrame("Frame", nil, newTable)
    newTable.tabs:SetFrameLevel(base + 3)
    newTable.tabs:SetPoint("TOPLEFT", 16, GAME_TOP - GAME_H - TABS_GAP)
    newTable.tabs:SetSize(PANE_W, 26)
    newTable.tableTab = kit.Action(newTable.tabs, "Table", 90, 26)
    newTable.tableTab:SetPoint("TOPLEFT", 0, 0)
    newTable.houseTab = kit.Action(newTable.tabs, "House rules", 110, 26)
    newTable.houseTab:SetPoint("LEFT", newTable.tableTab, "RIGHT", 6, 0)
    newTable.tableTab:SetScript("OnClick", function()
        newTable.tab = "table"
        UpdatePractice()
    end)
    newTable.houseTab:SetScript("OnClick", function()
        newTable.tab = "house"
        UpdatePractice()
    end)

    local body = Glass(newTable)
    body:SetFrameLevel(base + 3)
    body:SetWidth(PANE_W)
    newTable.body = body
    local house = Glass(newTable)
    house:SetFrameLevel(base + 3)
    house:SetWidth(PANE_W)
    newTable.house = house
    newTable.rulePanels, newTable.housePanels = {}, {}
    for _, game in ipairs(ns.gameOrder) do
        if ns.games[game].tableRules then
            newTable.rulePanels[game] = RulePanel(body, game, false)
            if #RulesOf(game, true) > 0 then newTable.housePanels[game] = RulePanel(house, game, true) end
        end
    end
    newTable.open, newTable.openLabel = Check(body, "Open to everyone (otherwise invite only)", 1, "open")
    newTable.watch, newTable.watchLabel = Check(body, "Allow watchers", 2, "watch")
    newTable.hostInvites, newTable.hostInvitesLabel = Check(body, "Only I invite (guests can suggest)", 3, "hostInvites")
    newTable.practice, newTable.practiceLabel = Check(body, "Practice against the computer", 4, "practice")
    local computerY = -(4 * CHECK_ROW + 14)
    newTable.computerLabel = ns.ui.Label(body, "Computer", 44, computerY - 6, "GameFontNormalSmall")
    newTable.computer = ns.ui.Dropdown(body, 84, function()
            local list = {}
            for _, entry in ipairs(Levels() or {}) do
                list[#list + 1] = { label = entry[2], value = entry[1] }
            end
            return list
        end,
        function() return choice.level end,
        function(value) choice.level = value end)
    newTable.computer:SetPoint("TOPLEFT", 106, computerY)
    newTable.bots = ns.ui.Dropdown(body, 92, function()
            local list = {}
            for count = 1, ns.games[choice.game].botSeats or 1 do
                list[#list + 1] = { label = count == 1 and "1 Jester" or (count .. " Jesters"), value = count }
            end
            return list
        end,
        function() return math.min(choice.bots, ns.games[choice.game].botSeats or 1) end,
        function(value) choice.bots = value end)
    newTable.bots:SetPoint("TOPLEFT", 196, computerY)

    local create = kit.Action(newTable, "Create", 100, 28, kit.GO)
    create:SetPoint("BOTTOMRIGHT", -124, 16)
    create:SetFrameLevel(base + 4)
    create:SetScript("OnClick", function()
        local made
        if choice.practice then
            made = T.CreatePractice(choice.game, choice.level, choice.modes[choice.game], choice.rules[choice.game],
                choice.bots)
        else
            made = T.Create(choice.game, choice.open, choice.watch, choice.modes[choice.game], choice.rules[choice.game],
                choice.hostInvites)
        end
        if made then
            newTable:Hide()
        end
    end)
    local cancel = kit.Action(newTable, "Cancel", 100, 28)
    cancel:SetPoint("BOTTOMRIGHT", -16, 16)
    cancel:SetFrameLevel(base + 4)
    cancel:SetScript("OnClick", function() newTable:Hide() end)
    newTable:HookScript("OnShow", function()
        newTable.floor:Apply(ns.LobbyRoomKey())
        newTable.game:Update()
        newTable.open:SetChecked(choice.open)
        newTable.watch:SetChecked(choice.watch)
        newTable.hostInvites:SetChecked(choice.hostInvites)
        UpdatePractice()
    end)
    style.Prime(newTable)
end

function ns.ShowNewTable()
    if ns.BackToTable() then
        return
    end
    if not newTable then
        CreateNewTable()
    end
    newTable:Show()
    ns.ui.Front(newTable)
end

-- Invite panel

local function UpdateInvite()
    if not invite then
        return
    end
    local current = T.Incoming()
    invite.current = current
    if not current then
        invite:Hide()
        return
    end
    local t = T.Get(current.id)
    invite.text:SetText(current.from .. " invites you to a game of " .. ns.GameLabel(current.game, t and t.mode) .. ".")
    invite:Show()
end

local function CreateInvite()
    invite = CreateFrame("Frame", nil, UIParent)
    invite:SetSize(320, 124)
    invite:SetPoint("TOP", 0, -140)
    invite:SetFrameStrata("DIALOG")
    invite:SetMovable(true)
    invite:SetClampedToScreen(true)
    invite:EnableMouse(true)
    invite:RegisterForDrag("LeftButton")
    invite:SetScript("OnDragStart", invite.StartMoving)
    invite:SetScript("OnDragStop", invite.StopMovingOrSizing)
    invite:Hide()
    style.ScaleWindow(invite)
    ns.ui.Skin(invite)
    invite:HookScript("OnShow", function(self) ns.ui.Front(self) end)
    local icon = parts.Icon(invite, "table", 16, "accent")
    icon:SetPoint("TOPLEFT", 16, -13)
    ns.ui.Label(invite, "Table invite", 38, -14, "GameFontNormal")
    invite.text = parts.Text(invite, "GameFontHighlight")
    invite.text:SetPoint("TOPLEFT", 16, -38)
    invite.text:SetWidth(288)
    invite.timer = parts.Text(invite, "GameFontHighlightSmall")
    invite.timer:SetPoint("TOPLEFT", 16, -70)
    invite.timer:SetTextColor(0.62, 0.62, 0.62)
    local accept = kit.Action(invite, "Accept", 90, 26, kit.GO)
    accept:SetPoint("BOTTOMRIGHT", -112, 12)
    accept:SetScript("OnClick", T.AcceptInvite)
    local decline = kit.Action(invite, "Decline", 90, 26, kit.STOP)
    decline:SetPoint("BOTTOMRIGHT", -16, 12)
    decline:SetScript("OnClick", T.DeclineInvite)
    local elapsed = 0
    invite:SetScript("OnUpdate", function(self, delta)
        elapsed = elapsed + delta
        if elapsed < 0.25 or not self.current then
            return
        end
        elapsed = 0
        local left = math.max(0, math.ceil(self.current.expires - GetTime()))
        self.timer:SetText("Expires in " .. left .. " s")
    end)
    style.Prime(invite)
end

ns.Listen("INVITE", function()
    if not invite then
        CreateInvite()
    end
    UpdateInvite()
    if PlaySound and SOUNDKIT and SOUNDKIT.READY_CHECK then
        PlaySound(SOUNDKIT.READY_CHECK)
    end
end)

ns.Listen("TABLES", function()
    UpdateInvite()
    RefreshTable()
end)

ns.Listen("MATCH", function() RefreshTable() end)
ns.Listen("PEERS", function() RefreshTable() end)
ns.Listen("FRIENDS", function() RefreshTable() end)
ns.Listen("LOBBYROOM", function()
    if tableWindow then
        tableWindow.floor:Apply(ns.LobbyRoomKey())
        tableWindow.invitePanel.floor:Apply(ns.LobbyRoomKey())
    end
end)

ns.Listen("CHAT", function(scope, line)
    if scope ~= "table" or not tableWindow then
        return
    end
    if line then
        tableWindow.chat:AddMessage(line)
    else
        tableWindow.chat:Fill(ns.chat.Lines("table"))
    end
end)

ns.Listen("SEATED", function(t)
    if t then
        ns.ShowTable(t)
    end
end)

ns.Listen("START", function(t)
    if T.Where(ns.player) == t then
        ns.ShowTable(t)
    end
end)
