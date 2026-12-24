local addonName, ns = ...
local style, parts = ns.style, ns.parts

local W, H = 460, 406
local ROW, TEXT_X = 34, 50
local TIPS = {
    { "gear", "The gear on the lobby and every game lets you customize it. "
        .. "Games start in different rooms, so find what you like!", 2 },
    { "help", "The ? explains the rules of the game." },
    { "seat", "Click a + seat to join a game, or New table to host or practice solo." },
    { "minimap", "Click the minimap button or type /mgg to open the lobby." },
    { "chat", "Lobby chat is its own chat for guildmates with the addon, not guild chat. "
        .. "Table chat only reaches the people at your table.", 2 },
}
local NOTE = "All chat is still logged by Blizzard. Please be respectful and follow Blizzard's Code of Conduct, "
    .. "and report any abuse or misuse to Blizzard."

local welcome, shown

local function Create()
    local kit = ns.tablekit
    welcome = parts.Window(addonName .. "Welcome", W, H, "Welcome to " .. ns.TITLE .. "!")
    tinsert(UISpecialFrames, addonName .. "Welcome")
    ns.welcomeWindow = welcome
    local base = welcome:GetFrameLevel()
    welcome.floor = ns.cards.Room(welcome, W - 2, H - 42)
    welcome.floor:SetPoint("TOPLEFT", 1, -41)
    welcome.floor:SetFrameLevel(base + 1)
    welcome.floor.flat = true

    local pane = CreateFrame("Frame", nil, welcome)
    pane:SetFrameLevel(base + 3)
    pane:SetPoint("TOPLEFT", 16, -56)
    pane:SetPoint("BOTTOMRIGHT", -16, 62)
    pane.fill = ns.cards.Rounded(pane, "round", 12, "BACKGROUND", 0)
    pane.fill:SetColor(0, 0, 0, 0.55)
    ns.ui.Label(pane, "A few tips to get you started:", 14, -12, "GameFontNormal")

    local y = -40
    for _, tip in ipairs(TIPS) do
        if tip[1] == "seat" then
            local seat = parts.Avatar(pane, 30)
            seat:SetFrameLevel(pane:GetFrameLevel() + 1)
            seat:SetPoint("CENTER", pane, "TOPLEFT", 26, y - 7)
            seat:SetPlayer(nil)
        elseif tip[1] == "minimap" then
            local icon = pane:CreateTexture(nil, "ARTWORK")
            icon:SetSize(24, 24)
            icon:SetPoint("CENTER", pane, "TOPLEFT", 26, y - 7)
            parts.Art(icon, style.MEDIA .. "minimap")
        else
            local icon = parts.Icon(pane, tip[1], 20, "accent")
            icon:SetPoint("CENTER", pane, "TOPLEFT", 26, y - 7)
        end
        local text = ns.ui.Label(pane, tip[2], TEXT_X, y)
        if tip[3] then
            text:SetWidth(W - 32 - TEXT_X - 12)
            text:SetJustifyH("LEFT")
            text:SetWordWrap(true)
        end
        y = y - ROW - ((tip[3] or 1) - 1) * 14
    end
    local note = ns.ui.Label(pane, NOTE, TEXT_X, y + 6)
    note:SetWidth(W - 32 - TEXT_X - 12)
    note:SetJustifyH("LEFT")
    note:SetWordWrap(true)
    note:SetTextColor(1, 0.82, 0)

    local footer = CreateFrame("Frame", nil, welcome)
    footer:SetFrameLevel(base + 3)
    footer:SetPoint("BOTTOMLEFT", 16, 16)
    footer:SetPoint("BOTTOMRIGHT", -16, 16)
    footer:SetHeight(34)
    welcome.never = CreateFrame("CheckButton", nil, footer, "UICheckButtonTemplate")
    welcome.never:SetPoint("LEFT", -4, 0)
    style.Check(welcome.never)
    local label = ns.ui.Label(footer, "Don't show this again", 30, 0)
    label:ClearAllPoints()
    label:SetPoint("LEFT", welcome.never, "RIGHT", 2, 0)
    welcome.go = kit.Action(footer, "Let's play!", 116, 28, kit.GO)
    welcome.go:SetPoint("RIGHT", 0, 0)
    welcome.go:SetScript("OnClick", function() welcome:Hide() end)
    -- However it closes (button, X or Escape), the box decides whether it comes back.
    welcome:HookScript("OnHide", function() ns.db.hideWelcome = welcome.never:GetChecked() and true or nil end)
end

-- Once a session, the first time the lobby opens, until the box is ticked;
-- /mgg welcome brings it back any time.
function ns.ShowWelcome(force)
    if not force and (shown or ns.db.hideWelcome) then return end
    shown = true
    if not welcome then Create() end
    welcome.floor:Apply(ns.LobbyRoomKey())
    welcome.never:SetChecked(ns.db.hideWelcome and true or false)
    welcome:Show()
end
