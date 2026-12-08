local addonName, ns = ...
local style, parts, T = ns.style, ns.parts, ns.tables

-- Each game gets its own window, sized by its board. Dragging the grip
-- scales the board rather than rearranging it, so any game can use it.
local HEADER, FOOTER, SIDES = 48, 78, 28
local MIN_SCALE, MAX_SCALE = 0.6, 2.5
local CHAT_HEIGHT = 124

local windows = {}

-- The gear menu is built from the options a game declares: a checkbox for
-- each on/off option, a dropdown for each choice.
local function OptionsMenu(window, gear, game)
    local menu = parts.Menu(window, gear)
    for _, option in ipairs(game.options) do
        if option.choices then
            menu:AddDropdown(option.label,
                function()
                    local list = {}
                    for _, choice in ipairs(option.choices) do
                        list[#list + 1] = { label = choice[2], value = choice[1] }
                    end
                    return list
                end,
                function() return ns.GameOption(game.id, option.key) end,
                function(value) ns.SetGameOption(game.id, option.key, value) end)
        else
            menu:AddCheck(option.label,
                function() return ns.GameOption(game.id, option.key) end,
                function(on) ns.SetGameOption(game.id, option.key, on) end)
        end
    end
    menu:AddDivider()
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
    for _, section in ipairs(game.rules) do
        local heading = parts.Text(content, "GameFontNormalSmall")
        heading:SetPoint("TOPLEFT", 0, -y)
        heading:SetText(section[1])
        local body = parts.Text(content, "GameFontHighlightSmall")
        body:SetPoint("TOPLEFT", 0, -y - 16)
        body:SetWidth(252)
        body:SetJustifyH("LEFT")
        body:SetText(section[2])
        y = y + 16 + math.max(14, body:GetStringHeight() or 14) + 14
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

local function Fit(window, final)
    local board = window.board
    local width = window:GetWidth() - SIDES
    local height = window:GetHeight() - HEADER - FOOTER - window.chatSpace
    board:SetScale(math.max(0.1, math.min(width / board.width, height / board.height)))
    if final then
        style.Resnap()
    end
end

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
    window.chatSpace = CHAT_HEIGHT
    window.stage = CreateFrame("Frame", nil, window)
    window.stage:SetPoint("TOPLEFT", SIDES / 2, -HEADER)
    window.stage:SetPoint("BOTTOMRIGHT", -SIDES / 2, FOOTER + CHAT_HEIGHT)
    window.board = game.Board(window.stage)
    window.board:SetPoint("CENTER")

    -- Table chat, the same conversation as in the table window.
    window.chatPanel = CreateFrame("Frame", nil, window)
    window.chatPanel:SetPoint("BOTTOMLEFT", 14, FOOTER + 32)
    window.chatPanel:SetPoint("TOPRIGHT", window, "BOTTOMRIGHT", -14, FOOTER + CHAT_HEIGHT - 4)
    style.Panel(window.chatPanel, 0.4)
    window.chat = parts.ChatLog(window.chatPanel)
    window.chat:SetPoint("TOPLEFT", 8, -6)
    window.chat:SetPoint("BOTTOMRIGHT", -8, 6)
    window.chatInput = parts.ChatInput(window, function(text) return ns.chat.Send("table", text) end)
    window.chatInput:SetPoint("BOTTOMLEFT", 14, FOOTER + 2)
    window.chatInput:SetPoint("BOTTOMRIGHT", -14, FOOTER + 2)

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
    window.status:SetPoint("BOTTOMLEFT", 18, 44)
    window.status:SetPoint("RIGHT", window, "RIGHT", -18, 0)
    window.resign = parts.Button(window, "Resign", 90)
    window.resign:SetPoint("BOTTOMLEFT", 14, 12)
    window.resign:SetScript("OnClick", function() ns.match.Resign() end)
    window.rematch = parts.Button(window, "Rematch", 90)
    window.rematch:SetPoint("BOTTOMLEFT", 14, 12)
    style.SetButtonActive(window.rematch, true)
    window.rematch:SetScript("OnClick", function() T.Start() end)
    window.rematch:SetMotionScriptsWhileDisabled(true)
    window.rematch:HookScript("OnEnter", function(self)
        if not self:IsEnabled() then
            ns.ui.Tip(self, "Rematch", "Waiting for the table to fill.")
        end
    end)
    window.rematch:HookScript("OnLeave", function() GameTooltip:Hide() end)
    window.offer = parts.Button(window, "Offer draw", 100)
    window.offer:SetPoint("LEFT", window.resign, "RIGHT", 8, 0)
    window.offer:SetScript("OnClick", function() ns.match.OfferDraw() end)
    window.accept = parts.Button(window, "Accept draw", 110)
    window.accept:SetPoint("BOTTOMLEFT", 14, 12)
    style.SetButtonActive(window.accept, true)
    window.accept:SetScript("OnClick", function() ns.match.AnswerDraw(true) end)
    window.decline = parts.Button(window, "Decline", 90)
    window.decline:SetPoint("LEFT", window.accept, "RIGHT", 8, 0)
    window.decline:SetScript("OnClick", function() ns.match.AnswerDraw(false) end)
    window.stop = parts.Button(window, "Stop watching", 120)
    window.stop:SetPoint("BOTTOMLEFT", 14, 12)
    style.SetButtonDanger(window.stop, true)
    window.stop:SetScript("OnClick", function() T.Leave() end)
    window.ask = parts.Button(window, "Ask for rematch", 130)
    window.ask:SetPoint("BOTTOMLEFT", 14, 12)
    window.ask:SetScript("OnClick", function() ns.match.AskRematch() end)
    local clock = 0
    window:HookScript("OnUpdate", function(self, delta)
        if not self.wanted then
            return
        end
        clock = clock + delta
        self.rematch:SetAlpha(0.55 + 0.45 * math.abs(math.sin(clock * 3)))
    end)

    local naturalWidth = window.board.width + SIDES
    local naturalHeight = window.board.height + HEADER + FOOTER + CHAT_HEIGHT
    window:SetSize(naturalWidth, naturalHeight)
    window.heights = function(space)
        local fixed = HEADER + FOOTER + space
        return math.floor(window.board.height * MIN_SCALE + fixed), math.floor(window.board.height * MAX_SCALE + fixed)
    end
    local low, high = window.heights(CHAT_HEIGHT)
    parts.Resizable(window, "game-" .. game.id, {
        math.floor(naturalWidth * MIN_SCALE), low, math.floor(naturalWidth * MAX_SCALE), high,
    }, function(final) Fit(window, final) end)
    window:HookScript("OnShow", function()
        Fit(window, true)
        -- While the board is up, the table window steps aside.
        if ns.tableWindow and ns.tableWindow:IsShown() then
            ns.tableWindow:Hide()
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

-- Practice tables have nobody to talk to, so the chat folds away and the
-- window gives its height back.
local function SetChat(window, shown)
    local space = shown and CHAT_HEIGHT or 0
    if window.chatSpace == space then
        return
    end
    local change = space - window.chatSpace
    window.chatSpace = space
    window.chatPanel:SetShown(shown)
    window.chatInput:SetShown(shown)
    if not shown then
        window.chatInput:ClearFocus()
    end
    window.stage:SetPoint("BOTTOMRIGHT", -SIDES / 2, FOOTER + space)
    window.bounds[2], window.bounds[4] = window.heights(space)
    window:SetHeight(window:GetHeight() + change)
    window:ApplyBounds()
    Fit(window, true)
end

local function Names(t)
    local names = {}
    for index, seated in ipairs(t.seats) do
        if seated then
            names[#names + 1] = T.IsBot(seated) and T.BotName(t, index) or ns.FirstName(seated)
        elseif #t.seats == 2 then
            names[#names + 1] = "?"
        end
    end
    return table.concat(names, #names > 2 and ", " or " vs ")
end

local function Refresh()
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
    style.SetText(window.title, ns.GameLabel(game.id, t.mode) .. ": " .. Names(t) .. (watcher and "  |cff9d9d9d(watching)|r" or ""))
    SetChat(window, not t.practice)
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
    window.status:SetText(ns.MatchStatus(t, match, T.Mine() == t))
    local hosting = T.Mine() == t
    local playing = seat ~= nil and not match.result
    local offered = playing and match.drawOffer ~= nil
    window.resign:SetShown(playing and not offered)
    window.offer:SetShown(playing and not offered and game.drawOffers and true or false)
    window.offer:SetEnabled(not match.offered)
    window.offer:SetText(match.drawNote and "Declined" or (match.offered and "Draw offered" or "Offer draw"))
    window.accept:SetShown(offered)
    window.decline:SetShown(offered)
    if offered then
        window.status:SetText(match.drawOffer.from .. " offers a draw.")
    end
    -- The host always sees Rematch after a game; it waits, greyed out, for a full table.
    window.rematch:SetShown(hosting and match.result ~= nil)
    window.rematch:SetEnabled(T.Ready(t))
    window.wanted = hosting and match.wanted and T.Ready(t) or false
    if not window.wanted then
        window.rematch:SetAlpha(1)
    end
    window.ask:SetShown(not hosting and seat ~= nil and match.result ~= nil)
    window.ask:SetEnabled(not match.asked)
    window.ask:SetText(match.asked and "Asked" or "Ask for rematch")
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
ns.Listen("TABLES", Refresh)
