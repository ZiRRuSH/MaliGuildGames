local addonName, ns = ...
local style, parts, T = ns.style, ns.parts, ns.tables

local SIZE = 31
local DEFAULT_ANGLE = 200

local button

local function Place()
    local angle = math.rad(ns.charDB.minimapAngle or DEFAULT_ANGLE)
    local radius = Minimap:GetWidth() / 2 + 5
    button:ClearAllPoints()
    button:SetPoint("CENTER", Minimap, "CENTER", radius * math.cos(angle), radius * math.sin(angle))
end

local function FollowCursor()
    local x, y = GetCursorPosition()
    local scale = Minimap:GetEffectiveScale()
    local cx, cy = Minimap:GetCenter()
    ns.charDB.minimapAngle = math.deg(math.atan2(y / scale - cy, x / scale - cx)) % 360
    Place()
end

-- A waiting invite shows as a pulsing accent dot on the icon, and unread
-- lobby chat turns the cap gold. Both stay visible in button collectors.
local function Paint()
    local inviting = T.Incoming() ~= nil
    parts.Art(button.icon, style.MEDIA .. (ns.notices.Unread() and "minimap-alert" or "minimap"))
    local accent = parts.Legible(style.Color("accent"))
    button.dot:SetVertexColor(accent[1], accent[2], accent[3])
    button.dot:SetShown(inviting)
    button.pulse = inviting
end

local function Tooltip(self)
    local online, open = 0, 0
    for name in pairs(ns.peers) do
        if ns.IsOnline(name) and not ns.IsMe(name) then online = online + 1 end
    end
    for _, t in pairs(T.All()) do
        if t.state == "open" then open = open + 1 end
    end
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:SetText("Mali Guild Games")
    GameTooltip:AddLine(online .. " guildmates online with the addon, " .. open .. " open tables", 1, 1, 1)
    if T.Incoming() then
        GameTooltip:AddLine(T.Incoming().from .. " invited you to a table", 0.45, 0.87, 0.47)
    end
    if ns.notices.Unread() then
        GameTooltip:AddLine("New lobby chat", 1, 0.82, 0.3)
    end
    local here = T.Where(ns.player)
    local back = ns.match.Current() and "your game" or (here and "your table") or "the lobby"
    GameTooltip:AddLine("Left-click: lobby.  Right-click: " .. back .. ".  Drag to move.", 0.62, 0.62, 0.62)
    GameTooltip:Show()
end

local function Create()
    -- Named, with the stock tracking-border ring: button collectors such as
    -- EllesmereUI's look for named minimap children with that ring.
    button = CreateFrame("Button", addonName .. "MinimapButton", Minimap)
    button:SetSize(SIZE, SIZE)
    button:SetFrameLevel(Minimap:GetFrameLevel() + 8)
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:RegisterForDrag("LeftButton")
    button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    button.icon = button:CreateTexture(nil, "ARTWORK")
    button.icon:SetSize(20, 20)
    button.icon:SetPoint("CENTER")
    button.ring = button:CreateTexture(nil, "OVERLAY")
    button.ring:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    button.ring:SetSize(53, 53)
    button.ring:SetPoint("TOPLEFT")
    button.dot = button:CreateTexture(nil, "OVERLAY", nil, 2)
    button.dot:SetSize(9, 9)
    button.dot:SetPoint("CENTER", button.icon, "TOPRIGHT", -2, -2)
    parts.Art(button.dot, style.Icon("disc"))
    button:SetScript("OnClick", function(_, mouse) ns.MinimapClick(mouse) end)
    button:SetScript("OnDragStart", function(self) self:SetScript("OnUpdate", FollowCursor) end)
    button:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", self.Pulse) end)
    button:SetScript("OnEnter", Tooltip)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
    local clock = 0
    function button.Pulse(self, delta)
        if self.pulse then
            clock = clock + delta
            self.dot:SetAlpha(0.45 + 0.55 * math.abs(math.sin(clock * 3)))
        end
    end
    button:SetScript("OnUpdate", button.Pulse)
    parts.OnRepaint(Paint)
    Place()
    Paint()
    -- Always shown: earlier test builds could hide it, and that setting is retired.
    ns.charDB.minimapHidden = nil
end

-- Right-click takes you back to what you're doing: your game, else your
-- table, else it works like a left-click.
function ns.MinimapClick(mouse)
    if mouse == "RightButton" then
        local here = T.Where(ns.player)
        if ns.match.Current() and here then
            ns.ShowGame()
            if ns.GameWindow() then ns.ui.Front(ns.GameWindow()) end
            return
        elseif here then
            ns.ShowTable(here)
            return
        end
    end
    ns.ToggleLobby()
end

ns.Listen("LOGIN", function()
    if Minimap then
        Create()
    end
end)

ns.Listen("TABLES", function()
    if button then Paint() end
end)

ns.Listen("NOTICES", function()
    if button then Paint() end
end)

-- Addon compartment entry (the minimap's addon dropdown), named in the .toc.
function MaliGuildGames_OnCompartmentClick(_, mouse)
    ns.MinimapClick(mouse)
end
