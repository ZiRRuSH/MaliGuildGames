local addonName, ns = ...
local style, parts, T = ns.style, ns.parts, ns.tables

local MAX_SEATS = 8
local SEAT_HEIGHT = 28
local SEATS_TOP = -72
local WIDTH, MAX_WIDTH, MAX_HEIGHT = 380, 640, 900
local CHAT_MIN = 90
local BELOW_CHAT = 78

local tableWindow, newTable, invite
local shownId

-- Table window: the room, with seats, status, chat and table controls.
-- The game itself has its own window (GameUI.lua).

local function SeatName(t, seat)
    local name = t.seats[seat]
    if not name then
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
    if result.resigned then
        local quitter = SeatName(t, result.resigned)
        text = (quitter == "You" and "You resigned. " or (quitter .. " resigned. ")) .. text
    end
    return text .. after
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
    local seatsBottom = SEATS_TOP - #t.seats * SEAT_HEIGHT
    tableWindow.watchers:SetPoint("TOPLEFT", 38, seatsBottom - 6)
    tableWindow:SetMinHeight(-seatsBottom + 70 + CHAT_MIN + BELOW_CHAT)
    style.SetText(tableWindow.title, T.Name(t))
    if t.practice then
        tableWindow.subtitle:SetText(ns.GameLabel(t.game, t.mode) .. "  |cff9d9d9dAgainst the computer, "
            .. LevelName(t.game, t.level) .. "|r")
    else
        tableWindow.subtitle:SetText(ns.GameLabel(t.game, t.mode) .. "  |cff9d9d9d"
            .. (t.open and "Open table" or "Private table")
            .. (t.watch and ", watchers welcome" or "") .. "|r")
    end
    for index, row in ipairs(tableWindow.seats) do
        local seated = t.seats[index]
        if index <= #t.seats then
            row.avatar:SetPlayer(seated or nil)
            if seated then
                style.SetText(row.name, T.IsBot(seated) and #t.seats > 2
                    and (T.BotName(t, index) .. " (computer)") or seated)
                row.name:SetTextColor(0.9, 0.88, 0.84)
            else
                row.name:SetText("Empty seat")
                row.name:SetTextColor(0.62, 0.62, 0.62)
            end
            row.crown:SetShown(seated and seated == t.host or false)
            row:Show()
        else
            row:Hide()
        end
    end
    tableWindow.watchers:SetText(t.watcherCount == 1 and "1 watching" or (t.watcherCount .. " watching"))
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
        tableWindow.status:SetText(hosting and "Waiting for players. Invite guildmates from the Players list in the lobby."
            or "Waiting for more players.")
    end
    tableWindow.start:SetShown(hosting and t.state ~= "playing")
    tableWindow.start:SetEnabled(T.Ready(t))
    tableWindow.start:SetText((t.gameNumber or 0) > 0 and "Rematch" or "Start")
    tableWindow.show:SetShown(match ~= nil and not ns.GameShown())
    -- After a game the host sees Rematch and Show game together, side by side.
    tableWindow.show:ClearAllPoints()
    if tableWindow.start:IsShown() then
        tableWindow.show:SetPoint("LEFT", tableWindow.start, "RIGHT", 6, 0)
    else
        tableWindow.show:SetPoint("BOTTOMLEFT", 14, 14)
    end
    if hosting then
        tableWindow.leave:SetText("Close table")
    else
        tableWindow.leave:SetText(role == "watch" and "Stop watching" or "Leave seat")
    end
end
ns.RefreshTable = RefreshTable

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

local function CreateTableWindow()
    tableWindow = parts.Window(addonName .. "Table", WIDTH, 380, "Table")
    ns.tableWindow = tableWindow
    tinsert(UISpecialFrames, addonName .. "Table")
    tableWindow:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, relative, x, y = self:GetPoint()
        ns.charDB.tablePoint = { point, relative, x, y }
    end)
    tableWindow.subtitle = parts.Text(tableWindow, "GameFontHighlightSmall")
    tableWindow.subtitle:SetPoint("TOPLEFT", 18, -50)
    tableWindow.seats = {}
    for index = 1, MAX_SEATS do
        local row = CreateFrame("Frame", nil, tableWindow)
        row:SetSize(300, SEAT_HEIGHT)
        row:SetPoint("TOPLEFT", 18, SEATS_TOP - (index - 1) * SEAT_HEIGHT)
        row.avatar = parts.Avatar(row, 24)
        row.avatar:SetPoint("LEFT", 0, 0)
        row.name = parts.Text(row, "GameFontHighlight")
        row.name:SetPoint("LEFT", 30, 0)
        row.crown = parts.Icon(row, "crown", 13, "accent")
        row.crown:SetPoint("LEFT", row.name, "RIGHT", 6, 1)
        tableWindow.seats[index] = row
    end
    tableWindow.watchers = parts.Text(tableWindow, "GameFontHighlightSmall")
    tableWindow.eye = parts.Icon(tableWindow, "eye", 14)
    tableWindow.eye:SetPoint("RIGHT", tableWindow.watchers, "LEFT", -6, 0)
    tableWindow.status = parts.Text(tableWindow, "GameFontHighlightSmall")
    tableWindow.status:SetPoint("TOPLEFT", tableWindow.watchers, "BOTTOMLEFT", -20, -10)
    tableWindow.status:SetPoint("RIGHT", tableWindow, "RIGHT", -18, 0)
    tableWindow.status:SetJustifyV("TOP")

    local chat = CreateFrame("Frame", nil, tableWindow)
    chat:SetPoint("TOPLEFT", tableWindow.status, "BOTTOMLEFT", -4, -12)
    chat:SetPoint("BOTTOMRIGHT", -14, BELOW_CHAT)
    style.Panel(chat, 0.4)
    tableWindow.chat = parts.ChatLog(chat)
    tableWindow.chat:SetPoint("TOPLEFT", 8, -6)
    tableWindow.chat:SetPoint("BOTTOMRIGHT", -8, 6)
    tableWindow.chatInput = parts.ChatInput(tableWindow, function(text) return ns.chat.Send("table", text) end)
    tableWindow.chatInput:SetPoint("BOTTOMLEFT", 14, 46)
    tableWindow.chatInput:SetPoint("BOTTOMRIGHT", -14, 46)

    tableWindow.start = parts.Button(tableWindow, "Start", 90)
    tableWindow.start:SetPoint("BOTTOMLEFT", 14, 14)
    style.SetButtonActive(tableWindow.start, true)
    tableWindow.start:SetScript("OnClick", function() T.Start() end)
    tableWindow.show = parts.Button(tableWindow, "Show game", 90)
    tableWindow.show:SetPoint("BOTTOMLEFT", 14, 14)
    tableWindow.show:SetScript("OnClick", function() ns.ShowGame() end)
    tableWindow.leave = parts.Button(tableWindow, "Leave seat", 110)
    tableWindow.leave:SetPoint("BOTTOMRIGHT", -22, 14)
    style.SetButtonDanger(tableWindow.leave, true)
    tableWindow.leave:SetScript("OnClick", function()
        T.Leave()
        tableWindow:Hide()
    end)
    parts.Resizable(tableWindow, "table", { 340, 320, MAX_WIDTH, MAX_HEIGHT }, function() end)
    tableWindow:HookScript("OnShow", RefreshTable)
    style.Prime(tableWindow)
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
    RefreshTable()
end

-- New table dialog

local GAME_GROUPS = {
    { "Board games", { "checkers", "chess", "four", "kablammo" } },
    { "Card games", { "holdem" } },
    { "Dice and darts", { "darts", "greedle" } },
}
local DEFAULT_FAVORITES = { holdem = true, chess = true, darts = true }

-- Favorite games sit at the top of the New table list, for every character.
function ns.FavoriteGames()
    return (ns.db and ns.db.favoriteGames) or DEFAULT_FAVORITES
end

function ns.SetFavoriteGame(game, on)
    if not ns.db then return end
    if not ns.db.favoriteGames then
        ns.db.favoriteGames = {}
        for key in pairs(DEFAULT_FAVORITES) do ns.db.favoriteGames[key] = true end
    end
    ns.db.favoriteGames[game] = on and true or nil
end

local choice = { game = "four", open = true, watch = true, practice = false, level = "normal", modes = {}, rules = {},
    bots = 3 }
local NEW_TABLE_HEIGHT, RULES_TOP, RULE_ROW = 290, -224, 32

local function Levels()
    return ns.games[choice.game].botLevels
end

local function UpdatePractice()
    local canPractice = Levels() ~= nil
    local only = ns.games[choice.game].practiceOnly
    if not canPractice then
        choice.practice = false
    elseif only then
        choice.practice = true
    end
    newTable.practice:SetChecked(choice.practice)
    newTable.practice:SetEnabled(canPractice and not only)
    newTable.practiceLabel:SetAlpha(canPractice and not only and 1 or 0.45)
    newTable.open:SetEnabled(not choice.practice)
    newTable.watch:SetEnabled(not choice.practice)
    newTable.openLabel:SetAlpha(choice.practice and 0.45 or 1)
    newTable.watchLabel:SetAlpha(choice.practice and 0.45 or 1)
    newTable.computer:SetShown(choice.practice)
    newTable.computerLabel:SetShown(choice.practice)
    newTable.computer:Update()
    local many = (ns.games[choice.game].botSeats or 1) > 1
    newTable.bots:SetShown(choice.practice and many)
    newTable.bots:Update()
    local hasModes = ns.games[choice.game].modes ~= nil
    newTable.mode:SetShown(hasModes)
    newTable.modeLabel:SetShown(hasModes)
    newTable.mode:Update()
    local rules = ns.games[choice.game].tableRules or {}
    for game, panel in pairs(newTable.rulePanels) do
        panel:SetShown(game == choice.game)
        if game == choice.game then panel:Refresh() end
    end
    newTable:SetHeight(NEW_TABLE_HEIGHT + #rules * RULE_ROW)
end

-- The table rules a game offers (aim speed, a round limit...), one row each.
local function RulePanel(parent, gameId)
    local panel = CreateFrame("Frame", nil, parent)
    panel:SetPoint("TOPLEFT", 0, RULES_TOP)
    panel:SetSize(300, 1)
    panel.rows = {}
    choice.rules[gameId] = choice.rules[gameId] or ns.TableRules(gameId)
    local picked = choice.rules[gameId]
    for index, rule in ipairs(ns.games[gameId].tableRules) do
        local y = -(index - 1) * RULE_ROW
        local row
        if rule.choices then
            ns.ui.Label(panel, rule.label, 18, y - 6, "GameFontNormalSmall")
            row = ns.ui.Dropdown(panel, 120, function()
                    local list = {}
                    for _, entry in ipairs(rule.choices) do
                        list[#list + 1] = { label = entry[2], value = entry[1] }
                    end
                    return list
                end,
                function() return picked[rule.key] end,
                function(value) picked[rule.key] = value end)
            row:SetPoint("TOPLEFT", 110, y)
        else
            row = CreateFrame("CheckButton", nil, panel, "UICheckButtonTemplate")
            row:SetPoint("TOPLEFT", 14, y + 4)
            row:SetScript("OnClick", function(self) picked[rule.key] = self:GetChecked() and true or false end)
            style.Check(row)
            ns.ui.Label(panel, rule.label, 48, y - 5)
        end
        row.rule = rule
        panel.rows[index] = row
    end
    function panel:Refresh()
        for _, row in ipairs(self.rows) do
            if row.rule.choices then
                row:Update()
            else
                row:SetChecked(picked[row.rule.key])
            end
        end
    end
    return panel
end

local function Check(parent, label, y, key)
    local check = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    check:SetPoint("TOPLEFT", 14, y)
    check:SetScript("OnClick", function(self)
        choice[key] = self:GetChecked() and true or false
        UpdatePractice()
    end)
    style.Check(check)
    local text = ns.ui.Label(parent, label, 48, y - 9)
    check:SetChecked(choice[key])
    return check, text
end

local function CreateNewTable()
    newTable = parts.Window(addonName .. "NewTable", 300, 290, "New table")
    tinsert(UISpecialFrames, addonName .. "NewTable")
    ns.ui.Label(newTable, "Game", 18, -52, "GameFontNormalSmall")
    local entries = function()
        local favorites = ns.FavoriteGames()
        local function Entry(game)
            return { label = ns.games[game].name, value = game,
                star = { on = favorites[game] or false, toggle = function() ns.SetFavoriteGame(game, not favorites[game]) end } }
        end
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
                list[#list + 1] = Entry(game)
            end
        end
        local starred = {}
        for _, game in ipairs(ns.gameOrder) do
            if favorites[game] then starred[#starred + 1] = game end
        end
        Section("Favorites", starred)
        for _, group in ipairs(GAME_GROUPS) do Section(group[1], group[2]) end
        Section("More games", ns.gameOrder)
        return list
    end
    newTable.game = ns.ui.Dropdown(newTable, 150, entries,
        function() return choice.game end,
        function(value)
            choice.game = value
            UpdatePractice()
        end)
    newTable.game:SetPoint("TOPLEFT", 18, -70)
    newTable.modeLabel = ns.ui.Label(newTable, "Mode", 176, -52, "GameFontNormalSmall")
    newTable.mode = ns.ui.Dropdown(newTable, 106, function()
            local list = {}
            for _, entry in ipairs(ns.games[choice.game].modes or {}) do
                list[#list + 1] = { label = entry[2], value = entry[1] }
            end
            return list
        end,
        function() return (ns.GameMode(choice.game, choice.modes[choice.game])) end,
        function(value) choice.modes[choice.game] = value end)
    newTable.mode:SetPoint("TOPLEFT", 176, -70)
    newTable.rulePanels = {}
    for _, game in ipairs(ns.gameOrder) do
        if ns.games[game].tableRules then
            newTable.rulePanels[game] = RulePanel(newTable, game)
        end
    end
    newTable.open, newTable.openLabel = Check(newTable, "Open to everyone (otherwise invite only)", -104, "open")
    newTable.watch, newTable.watchLabel = Check(newTable, "Allow watchers", -132, "watch")
    newTable.practice, newTable.practiceLabel = Check(newTable, "Practice against the computer", -160, "practice")
    newTable.computerLabel = ns.ui.Label(newTable, "Computer", 48, -194, "GameFontNormalSmall")
    newTable.computer = ns.ui.Dropdown(newTable, 84, function()
            local list = {}
            for _, entry in ipairs(Levels() or {}) do
                list[#list + 1] = { label = entry[2], value = entry[1] }
            end
            return list
        end,
        function() return choice.level end,
        function(value) choice.level = value end)
    newTable.computer:SetPoint("TOPLEFT", 110, -188)
    newTable.bots = ns.ui.Dropdown(newTable, 96, function()
            local list = {}
            for count = 1, ns.games[choice.game].botSeats or 1 do
                list[#list + 1] = { label = count == 1 and "1 Jester" or (count .. " Jesters"), value = count }
            end
            return list
        end,
        function() return math.min(choice.bots, ns.games[choice.game].botSeats or 1) end,
        function(value) choice.bots = value end)
    newTable.bots:SetPoint("TOPLEFT", 198, -188)
    local create = parts.Button(newTable, "Create", 100)
    create:SetPoint("BOTTOMRIGHT", -122, 14)
    style.SetButtonActive(create, true)
    create:SetScript("OnClick", function()
        local made
        if choice.practice or ns.games[choice.game].practiceOnly then
            made = T.CreatePractice(choice.game, choice.level, choice.modes[choice.game], choice.rules[choice.game],
                choice.bots)
        else
            made = T.Create(choice.game, choice.open, choice.watch, choice.modes[choice.game], choice.rules[choice.game])
        end
        if made then
            newTable:Hide()
        end
    end)
    local cancel = parts.Button(newTable, "Cancel", 100)
    cancel:SetPoint("BOTTOMRIGHT", -14, 14)
    cancel:SetScript("OnClick", function() newTable:Hide() end)
    newTable:HookScript("OnShow", function()
        newTable.game:Update()
        newTable.open:SetChecked(choice.open)
        newTable.watch:SetChecked(choice.watch)
        UpdatePractice()
    end)
    style.Prime(newTable)
end

function ns.ShowNewTable()
    if not newTable then
        CreateNewTable()
    end
    newTable:Show()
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
    local accept = parts.Button(invite, "Accept", 90)
    accept:SetPoint("BOTTOMRIGHT", -112, 12)
    style.SetButtonActive(accept, true)
    accept:SetScript("OnClick", T.AcceptInvite)
    local decline = parts.Button(invite, "Decline", 90)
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
