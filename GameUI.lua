local addonName, ns = ...
local style, parts, T = ns.style, ns.parts, ns.tables

-- Each game gets its own window, sized by its board and laid out by
-- FullWindow. Dragging the grip scales the board rather than rearranging it.
local MIN_SCALE, MAX_SCALE = 0.6, 2.5

local windows = {}
local lobbyAside = false

-- The gear menu is built from the options a game declares: a checkbox for
-- each on/off option, a dropdown for each choice.
-- The game's own options, then the sound ones together at the bottom. An option
-- with "look" shows only under that look; "divider" starts a new group.
local function OptionsMenu(window, gear, game)
    local menu = parts.Menu(window, gear)
    local function Add(option)
        local when = option.look and function() return ns.GameOption(game.id, "look") == option.look end
        if option.divider then menu:AddDivider() end
        local function Set(value)
            ns.SetGameOption(game.id, option.key, value)
            menu:Refresh()
        end
        if option.choices then
            menu:AddDropdown(option.label,
                function()
                    local list = {}
                    for _, choice in ipairs(option.choices) do
                        list[#list + 1] = { label = choice[2], value = choice[1] }
                    end
                    return list
                end,
                function() return ns.GameOption(game.id, option.key) end, Set, when)
        else
            menu:AddCheck(option.label, function() return ns.GameOption(game.id, option.key) end, Set, when)
        end
    end
    local BOTTOM = { voices = true, chatter = true }
    for _, option in ipairs(game.options) do
        if not BOTTOM[option.key] then Add(option) end
    end
    menu:AddDivider()
    for _, option in ipairs(game.options) do
        if BOTTOM[option.key] then Add(option) end
    end
    menu.sounds = menu:AddCheck("Game sounds", ns.SoundsOn, ns.SetSoundsOn)
    menu:AddButton("Flavor...", parts.OpenFlavor)
    menu:Finish()
    ns.Listen("SOUNDS", function() menu:Refresh() end)
    return menu
end
-- How to play: the game's own short rules, in a panel beside its window.
local function RulesPanel(window, game)
    local panel = CreateFrame("Frame", nil, window)
    panel:SetPoint("TOPLEFT", window, "TOPRIGHT", 4, 0)
    panel:SetPoint("BOTTOMLEFT", window, "BOTTOMRIGHT", 4, 0)
    panel:SetWidth(280)
    panel:EnableMouse(true)
    style.Panel(panel)
    panel:Hide()
    ns.ui.Label(panel, "How to play " .. game.name, 14, -14, "GameFontNormal")
    local scroll = CreateFrame("ScrollFrame", nil, panel)
    scroll:SetPoint("TOPLEFT", 14, -42)
    scroll:SetPoint("BOTTOMRIGHT", -14, 14)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(252, 10)
    scroll:SetScrollChild(content)
    local y = 0
    panel.buttons = {}
    for _, section in ipairs(game.rules) do
        local heading = parts.Text(content, "GameFontNormalSmall")
        heading:SetPoint("TOPLEFT", 0, -y)
        heading:SetText(section[1])
        local body = parts.Text(content, "GameFontHighlightSmall")
        body:SetPoint("TOPLEFT", 0, -y - 16)
        body:SetWidth(252)
        body:SetJustifyH("LEFT")
        body:SetText(section[2])
        y = y + 16 + math.max(14, body:GetStringHeight() or 14)
        local action = section.button
        if action then
            local button = ns.tablekit.Action(content, action.text, 180, 24, ns.tablekit.MALI)
            button:SetPoint("TOPLEFT", 0, -y - 8)
            button:SetScript("OnClick", action.run)
            button.note = parts.Text(content, "GameFontDisableSmall")
            button.note:SetPoint("TOPLEFT", 0, -y - 38)
            button.note:SetWidth(252)
            button.note:SetJustifyH("LEFT")
            function button.Paint()
                local wait = action.wait and action.wait()
                button:SetEnabled(not wait)
                button.note:SetText(wait or action.note or "")
            end
            panel.buttons[#panel.buttons + 1] = button
            y = y + 52
        end
        y = y + 14
    end
    local function Paint()
        for _, button in ipairs(panel.buttons) do button.Paint() end
    end
    panel:SetScript("OnShow", Paint)
    if #panel.buttons > 0 then
        ns.Listen("MATCH", function()
            if panel:IsShown() then Paint() end
        end)
    end
    content:SetHeight(y)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(self, delta)
        local range = math.max(0, y - self:GetHeight())
        self:SetVerticalScroll(math.max(0, math.min(range, self:GetVerticalScroll() - delta * 30)))
    end)
    style.Prime(panel)
    return panel
end

local current
local lastGame

local function Place(window, game)
    local saved = ns.charDB and ns.charDB.gamePoints and ns.charDB.gamePoints[game.id]
    window:ClearAllPoints()
    local tableWindow = ns.tableWindow
    if saved then
        window:SetPoint(saved[1], UIParent, saved[2], saved[3], saved[4])
    elseif tableWindow and tableWindow:IsShown() then
        window:SetPoint("TOPRIGHT", tableWindow, "TOPLEFT", -8, 0)
    else
        window:SetPoint("CENTER")
    end
end

-- Resign (or Leave) asks once: the first click turns it into a question for a
-- few seconds, and only a second click in that time goes through.
local CONFIRM = 3

local function PaintResign(window)
    local button = window.resign
    local verb = window.resignLeaves and "Leave" or "Resign"
    if button.asking and GetTime() >= button.asking then button.asking = nil end
    button:SetText(button.asking and ("Really " .. verb:lower() .. "?") or verb)
    button:SetWidth(button.asking and (window.resignLeaves and 104 or 112) or 76)
end

local function GameWindow(game)
    if windows[game.id] then
        return windows[game.id]
    end
    local window = parts.Window(addonName .. "Game" .. game.id, 300, 300, game.name)
    tinsert(UISpecialFrames, addonName .. "Game" .. game.id)
    window:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, relative, x, y = self:GetPoint()
        ns.charDB.gamePoints = ns.charDB.gamePoints or {}
        ns.charDB.gamePoints[game.id] = { point, relative, x, y }
    end)
    window.stage = CreateFrame("Frame", nil, window)
    window.board = game.Board(window.stage)

    -- Table chat, the same conversation as in the table window.
    window.chatPanel = CreateFrame("Frame", nil, window)
    window.chat = parts.ChatLog(window.chatPanel)
    window.chat:SetPoint("TOPLEFT", 8, -6)
    window.chat:SetPoint("BOTTOMRIGHT", -8, 6)
    window.chatInput = parts.ChatInput(window, function(text) return ns.chat.Send("table", text) end)

    window.watching = CreateFrame("Frame", nil, window)
    window.watching:SetSize(40, 22)
    window.watching:EnableMouse(true)
    window.watching.count = parts.Text(window.watching, "GameFontHighlightSmall")
    window.watching.count:SetPoint("RIGHT", 0, 0)
    window.watching.eye = parts.Icon(window.watching, "eye", 14)
    window.watching.eye:SetPoint("RIGHT", window.watching.count, "LEFT", -5, 0)
    window.watching:SetScript("OnEnter", function(self)
        if self.names and #self.names > 0 then
            ns.ui.Tip(self, "Watching", table.concat(self.names, "\n"))
        else
            ns.ui.Tip(self, "Watching", self.total == 1 and "1 person is watching." or (self.total .. " people are watching."))
        end
    end)
    window.watching:SetScript("OnLeave", function() GameTooltip:Hide() end)

    do
        window.gear = style.IconButton(window, "gear", 22, 14)
        window.gear:SetPoint("TOPRIGHT", -34, -8)
        window.watching:SetPoint("RIGHT", window.gear, "LEFT", -12, 0)
        if game.rules then
            window.help = style.IconButton(window, "help", 22, 14)
            window.help:SetPoint("RIGHT", window.gear, "LEFT", -6, 0)
            window.watching:SetPoint("RIGHT", window.help, "LEFT", -12, 0)
            window.rules = RulesPanel(window, game)
            window.help:SetScript("OnClick", function()
                window.rules:SetShown(not window.rules:IsShown())
                style.SetIconActive(window.help, window.rules:IsShown())
                window.help.pulse = nil
                window.help:SetAlpha(1)
                ns.db.seenRules = ns.db.seenRules or {}
                ns.db.seenRules[game.id] = true
            end)
            window.help:HookScript("OnEnter", function(self) ns.ui.Tip(self, "How to play", game.name .. " rules") end)
            window.help:HookScript("OnLeave", function() GameTooltip:Hide() end)
            -- The first time you play a game, the ? pulses so you know it's there.
            window:HookScript("OnShow", function()
                window.help.pulse = not (ns.db.seenRules and ns.db.seenRules[game.id])
            end)
            local clock = 0
            window.help:HookScript("OnUpdate", function(self, delta)
                if self.pulse then
                    clock = clock + delta
                    self:SetAlpha(0.45 + 0.55 * math.abs(math.cos(clock * 3)))
                end
            end)
        end
        window.menu = OptionsMenu(window, window.gear, game)
        window.gear:HookScript("OnEnter", function(self) ns.ui.Tip(self, "Options", game.name .. " options, sounds and Flavor") end)
        window.gear:HookScript("OnLeave", function() GameTooltip:Hide() end)
    end

    window.status = parts.Text(window, "GameFontHighlight")
    local kit = ns.tablekit
    window.resign = kit.Action(window, "Resign", 76, 24, kit.STOP)
    -- In a game that plays on without you, leaving a guild table is the way out.
    window.resign:SetScript("OnClick", function(self)
        if not (self.asking and GetTime() < self.asking) then
            self.asking = GetTime() + CONFIRM
            PaintResign(window)
            window.layout:PlaceActions()
            C_Timer.After(CONFIRM, function()
                PaintResign(window)
                window.layout:PlaceActions()
            end)
            return
        end
        self.asking = nil
        local t = T.Where(ns.player)
        if window.resignLeaves and t and not t.practice then
            T.Leave()
        else
            ns.match.Resign()
        end
    end)
    window.rematch = kit.Action(window, "Rematch", 84, 24, kit.GO)
    window.rematch:SetScript("OnClick", function() T.Start() end)
    window.rematch:SetMotionScriptsWhileDisabled(true)
    window.rematch:HookScript("OnEnter", function(self)
        if not self:IsEnabled() then
            ns.ui.Tip(self, "Rematch", "Waiting for the table to fill.")
        end
    end)
    window.rematch:HookScript("OnLeave", function() GameTooltip:Hide() end)
    window.offer = kit.Action(window, "Offer draw", 92, 24)
    window.offer:SetScript("OnClick", function() ns.match.OfferDraw() end)
    window.accept = kit.Action(window, "Accept draw", 100, 24, kit.GO)
    window.accept:SetScript("OnClick", function() ns.match.AnswerDraw(true) end)
    window.decline = kit.Action(window, "Decline", 76, 24)
    window.decline:SetScript("OnClick", function() ns.match.AnswerDraw(false) end)
    window.stop = kit.Action(window, "Stop watching", 112, 24, kit.STOP)
    window.stop:SetScript("OnClick", function() T.Leave() end)
    window.ask = kit.Action(window, "Ask for rematch", 124, 24, kit.MALI)
    window.ask:SetScript("OnClick", function() ns.match.AskRematch() end)
    local clock = 0
    window:HookScript("OnUpdate", function(self, delta)
        if not self.wanted then
            return
        end
        clock = clock + delta
        self.rematch:SetAlpha(0.55 + 0.45 * math.abs(math.sin(clock * 3)))
    end)

    local layout = ns.fullwindow.Arrange(window, MIN_SCALE, MAX_SCALE)
    window.layout = layout
    local naturalWidth, naturalHeight = layout:Natural()
    window:SetSize(naturalWidth, naturalHeight)
    local low, high = layout:Heights()
    parts.Resizable(window, "game-" .. game.id, {
        math.floor(naturalWidth * MIN_SCALE), low, math.floor(naturalWidth * MAX_SCALE), high,
    }, function(final) layout:Fit(final) end)
    window:HookScript("OnShow", function()
        layout:Fit(true)
        -- While the board is up, the table and the lobby step aside.
        if ns.tableWindow and ns.tableWindow:IsShown() then
            ns.tableWindow:Hide()
        end
        if ns.lobbyWindow and ns.lobbyWindow:IsShown() then
            ns.lobbyWindow:Hide()
            lobbyAside = true
        end
    end)
    window:HookScript("OnHide", function()
        local t = T.Where(ns.player)
        if t then
            ns.ShowTable(t)
        end
    end)
    window.chat:Fill(ns.chat.Lines("table"))
    Place(window, game)
    style.Prime(window)
    windows[game.id] = window
    return window
end

local function Names(t, state)
    local names = {}
    for index, seated in ipairs(t.seats) do
        if seated then
            names[#names + 1] = T.IsBot(seated) and T.BotName(t, index) or ns.FirstName(seated)
        elseif state and state.jester and state.jester[index] then
            names[#names + 1] = T.BotName(t, index)
        elseif #t.seats == 2 then
            names[#names + 1] = "?"
        end
    end
    return table.concat(names, #names > 2 and ", " or " vs ")
end

-- The lobby comes back once you've left the table, if a game put it away.
local function ReturnLobby()
    if lobbyAside and not T.Where(ns.player) then
        lobbyAside = false
        if ns.lobbyWindow and not ns.lobbyWindow:IsShown() then ns.ToggleLobby() end
    end
end

local function Refresh()
    ReturnLobby()
    local match = ns.match.Current()
    local t = match and T.Get(match.tableId)
    -- A finished game whose table has lost a player is over for good: back to the table.
    if not match or not t or T.Where(ns.player) ~= t or (match.result and not T.Ready(t)) then
        if current then current:Hide() end
        current = nil
        return
    end
    local window = GameWindow(match.game)
    if current and current ~= window then
        current:Hide()
    end
    current = window
    local seat = T.SeatOf(t, ns.player)
    local game = match.game
    local canPlay = seat ~= nil and not match.result and game.Turn(match.state) == seat
    local _, role = T.Where(ns.player)
    local watcher = role == "watch"
    style.SetText(window.title, ns.GameLabel(game.id, t.mode) .. ": " .. Names(t, match.state) .. (watcher and "  |cff9d9d9d(watching)|r" or ""))
    window.watching:SetShown(t.watch and true or false)
    window.watching.total = t.watcherCount or 0
    window.watching.count:SetText(tostring(window.watching.total))
    window.watching.eye:SetAlpha(window.watching.total > 0 and 1 or 0.45)
    window.watching.count:SetAlpha(window.watching.total > 0 and 1 or 0.45)
    window.watching.names = nil
    if T.Mine() == t then
        window.watching.names = {}
        for _, name in pairs(t.watchers) do
            table.insert(window.watching.names, name)
        end
        table.sort(window.watching.names)
    end
    window.stop:SetShown(watcher)
    window.board:Update(match.state, seat, canPlay, match.result)
    -- While the board is still showing the last move, the game isn't over yet on screen.
    local showing = match.result and game.Hold and window.board:Busy()
    local result = not showing and match.result or nil
    if not showing then window.status:SetText(ns.MatchStatus(t, match, T.Mine() == t)) end
    local hosting = T.Mine() == t
    local playing = seat ~= nil and not match.result
    local offered = playing and match.drawOffer ~= nil
    -- Out of a game that plays on without you, the way out is to leave the table.
    local out = playing and game.Out and game.Out(match.state, seat)
    window.resign:SetShown(playing and not offered)
    window.resignLeaves = (game.resignLeaves or out) and not t.practice
    if not window.resign:IsShown() then window.resign.asking = nil end
    PaintResign(window)
    window.offer:SetShown(playing and not offered and game.drawOffers and true or false)
    window.offer:SetEnabled(not match.offered)
    window.offer:SetText(match.drawNote and "Declined" or (match.offered and "Draw offered" or "Offer draw"))
    window.accept:SetShown(offered)
    window.decline:SetShown(offered)
    if offered then
        window.status:SetText(match.drawOffer.from .. " offers a draw.")
    end
    -- The host always sees Rematch after a game; it waits, greyed out, for a full table.
    window.rematch:SetShown(hosting and result ~= nil)
    window.rematch:SetEnabled(T.Ready(t))
    window.wanted = hosting and match.wanted and T.Ready(t) or false
    if not window.wanted then
        window.rematch:SetAlpha(1)
    end
    window.ask:SetShown(not hosting and seat ~= nil and result ~= nil)
    window.ask:SetEnabled(not match.asked)
    window.ask:SetText(match.asked and "Asked" or "Ask for rematch")
    window.layout:PlaceActions()
    ns.finale.Refresh(window, t, match, showing)
    -- A new game opens the window; closing it keeps it closed for that game.
    local key = match.tableId .. ":" .. match.gameNumber
    if key ~= lastGame then
        lastGame = key
        window:Show()
    end
end

function ns.GameWindow()
    return current
end

function ns.GameBoardFor(gameId)
    local window = windows[gameId]
    return window and window.board
end

function ns.GameShown()
    return current ~= nil and current:IsShown()
end

function ns.ShowGame()
    Refresh()
    if current then
        current:Show()
        ns.RefreshTable()
    end
end

ns.Listen("CHAT", function(scope, line)
    if scope ~= "table" then
        return
    end
    for _, window in pairs(windows) do
        if line then
            window.chat:AddMessage(line)
        else
            window.chat:Fill(ns.chat.Lines("table"))
        end
    end
end)

ns.Listen("MATCH", Refresh)
ns.RefreshGame = Refresh

-- Whether the game on screen is still playing out its last move.
function ns.GameBusy()
    local match = ns.match.Current()
    return current and match and match.game.Hold and current:IsShown() and current.board:Busy() or false
end
ns.Listen("TABLES", Refresh)
