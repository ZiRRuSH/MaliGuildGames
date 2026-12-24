local _, ns = ...
local style, parts, cards, T = ns.style, ns.parts, ns.cards, ns.tables

-- The end of a game: a plaque over the board with the result and what to do
-- next. Whoever won gets confetti, light and a fanfare; a loss gets a quieter
-- version, and a draw or watching gets the plaque alone.
local finale = {}
ns.finale = finale

local MEDIA = style.MEDIA .. "result\\"
local SOUNDS = style.MEDIA .. "sounds\\result\\"
local DELAY, LENGTH = 1.5, 5
local PLAQUE_W, PLAQUE_H = 340, 170
local GLOW_W, GLOW_H, GLOW_INSET = 256, 160, 28
local GRAVITY = 700
local GOLD, SILVER = { 0.95, 0.77, 0.35 }, { 0.72, 0.75, 0.82 }
local WHITE = { 0.94, 0.93, 0.96 }
local COLORS = {
    { 0.95, 0.77, 0.35 }, { 0.89, 0.26, 0.62 }, { 0.47, 0.72, 1 }, { 0.49, 0.73, 0.37 },
    { 0.73, 0.51, 1 }, { 1, 0.5, 0.2 }, { 1, 1, 1 },
}
local MUTED = { { 0.46, 0.43, 0.55 }, { 0.38, 0.41, 0.5 }, { 0.55, 0.52, 0.59 }, { 0.35, 0.33, 0.43 } }

local random, sin, cos, exp, abs, max, min = math.random, math.sin, math.cos, math.exp, math.abs, math.max, math.min
local TAU = math.pi * 2

local function Uniform(a, b)
    return a + (b - a) * random()
end

local function Gauss(spread)
    return spread * math.sqrt(-2 * math.log(max(random(), 1e-6))) * cos(TAU * random())
end

-- Plaque ----------------------------------------------------------------------

local function Plaque(window)
    if window.plaque then return window.plaque end
    local kit = ns.tablekit
    local plaque = CreateFrame("Frame", nil, window)
    plaque:SetSize(PLAQUE_W, PLAQUE_H)
    plaque:SetPoint("CENTER", window.board, "CENTER", 0, 24)
    plaque:SetFrameLevel(window:GetFrameLevel() + 15)
    plaque:EnableMouse(true)
    plaque.edge = cards.Rounded(plaque, "round", 18, "BACKGROUND", 0, { 3, 3, 3, 3 })
    plaque.fill = cards.Rounded(plaque, "round", 16, "BACKGROUND", 1)
    plaque.fill:SetColor(0.08, 0.06, 0.11, 0.95)
    plaque.title = kit.Text(plaque, 38, true)
    plaque.title:SetPoint("TOP", 0, -24)
    plaque.line = kit.Text(plaque, 15, false, WHITE)
    plaque.line:SetPoint("TOP", 0, -78)
    plaque.left = kit.Action(plaque, "Rematch", 146, 32, kit.GO)
    plaque.left:SetMotionScriptsWhileDisabled(true)
    plaque.left:HookScript("OnEnter", function(self)
        if not self:IsEnabled() and self.why then ns.ui.Tip(self, self:GetText(), self.why) end
    end)
    plaque.left:HookScript("OnLeave", function() GameTooltip:Hide() end)
    plaque.right = kit.Action(plaque, "Close table", 146, 32, kit.STOP)
    plaque.close = style.CloseButton(plaque, function()
        plaque:Hide()
        window.finaleDismissed = window.finaleKey
    end)
    plaque:Hide()
    window.plaque = plaque
    return plaque
end

local function Buttons(plaque, t, match)
    local kit = ns.tablekit
    local left, right = plaque.left, plaque.right
    local seat = T.SeatOf(t, ns.player)
    left.why = nil
    if T.Mine() == t then
        left:SetText("Rematch")
        left:SetFill(kit.GO)
        left:SetEnabled(T.Ready(t))
        left.why = "Waiting for the table to fill."
        left:SetScript("OnClick", function() T.Start() end)
        right:SetText("Close table")
    elseif seat then
        left:SetText(match.asked and "Asked" or "Ask for rematch")
        left:SetFill(kit.MALI)
        left:SetEnabled(not match.asked)
        left:SetScript("OnClick", function() ns.match.AskRematch() end)
        right:SetText("Leave table")
    else
        right:SetText("Stop watching")
    end
    right:SetScript("OnClick", function() T.Leave() end)
    left:SetShown(seat ~= nil)
    left:ClearAllPoints()
    right:ClearAllPoints()
    if seat then
        left:SetPoint("BOTTOMRIGHT", plaque, "BOTTOM", -5, 20)
        right:SetPoint("BOTTOMLEFT", plaque, "BOTTOM", 5, 20)
    else
        right:SetPoint("BOTTOM", plaque, "BOTTOM", 0, 20)
    end
end

-- Effects ---------------------------------------------------------------------

local function Effects(window)
    if window.fx then return window.fx end
    local fx = CreateFrame("Frame", nil, window)
    fx:SetAllPoints(window.stage)
    fx:SetFrameLevel(window:GetFrameLevel() + 14)
    if fx.SetClipsChildren then fx:SetClipsChildren(true) end
    fx.dim = fx:CreateTexture(nil, "BACKGROUND")
    parts.Art(fx.dim, MEDIA .. "dim")
    fx.dim:SetPoint("TOPLEFT")
    fx.dim:SetPoint("BOTTOMRIGHT", window.layout.glass, "TOPRIGHT", 16, 0)
    fx.rays = fx:CreateTexture(nil, "BORDER")
    parts.Art(fx.rays, MEDIA .. "rays")
    fx.rays:SetBlendMode("ADD")
    fx.glow = fx:CreateTexture(nil, "BORDER", nil, 1)
    parts.Art(fx.glow, MEDIA .. "glow")
    fx.glow:SetBlendMode("ADD")
    fx.glow:SetPoint("CENTER", Plaque(window), "CENTER")
    fx.glow:SetSize(PLAQUE_W * GLOW_W / (GLOW_W - 2 * GLOW_INSET),
        PLAQUE_H * GLOW_H / (GLOW_H - 2 * GLOW_INSET))
    fx.pieces, fx.sparkles = {}, {}
    fx:Hide()
    window.fx = fx
    return fx
end

local function Piece(fx, i)
    local piece = fx.pieces[i]
    if not piece then
        piece = fx:CreateTexture(nil, "ARTWORK")
        parts.Art(piece, MEDIA .. "piece")
        fx.pieces[i] = piece
    end
    return piece
end

local function Sparkle(fx, i)
    local star = fx.sparkles[i]
    if not star then
        star = fx:CreateTexture(nil, "OVERLAY")
        parts.Art(star, MEDIA .. "star")
        star:SetBlendMode("ADD")
        fx.sparkles[i] = star
    end
    return star
end

-- A popper fires from a corner of the plaque, up and out; rain drifts down from
-- above the window. Positions are from the plaque's centre, y downwards.
local function Launch(fx, piece, kind, delay, k)
    local p = piece.motion or {}
    piece.motion = p
    p.delay = delay
    if kind == "left" or kind == "right" then
        local side = kind == "left" and -1 or 1
        p.x = side * (PLAQUE_W / 2 - 14) + Uniform(-10, 10)
        p.y = -PLAQUE_H / 2 + Uniform(-4, 6)
        p.vx = side * Uniform(120, 1000) * k
        p.vy = -Uniform(420, 1100) * k
        p.life = Uniform(3.6, 4.8)
    else
        p.x = Uniform(10 - fx.width / 2, fx.width / 2 - 10)
        p.y = -fx.height * 0.42 - Uniform(10, 160) * k
        p.vx, p.vy = Gauss(40) * k, Uniform(40, 160) * k
        p.life = Uniform(5.2, 6)
    end
    p.w, p.h = Uniform(6, 9) * k, Uniform(10, 15) * k
    p.angle, p.spin = Uniform(0, TAU), Uniform(-6, 6)
    p.flipRate, p.flip = Uniform(1.2, 2.6), Uniform(0, TAU)
    p.swayRate, p.sway, p.swayAmp = Uniform(0.6, 1.2), Uniform(0, TAU), Uniform(8, 22) * k
    p.drag = Uniform(3, 5.6)
    p.gravity = GRAVITY * k
    local palette = fx.win and COLORS or MUTED
    p.color = palette[random(#palette)]
    if not fx.win then
        p.vy = Uniform(10, 50) * k
        p.drag = Uniform(6.5, 9)
        p.spin = p.spin * 0.5
        p.flipRate = p.flipRate * 0.6
    end
    piece:SetSize(p.w, p.h)
    piece:Hide()
end

local function Stop(fx)
    if not fx then return end
    fx:SetScript("OnUpdate", nil)
    for _, piece in ipairs(fx.pieces) do piece:Hide() end
    for _, star in ipairs(fx.sparkles) do star:Hide() end
    fx.count, fx.stars = 0, 0
    fx:Hide()
end

local function Step(fx)
    local t = GetTime() - fx.start
    if t > LENGTH then
        Stop(fx)
        return
    end
    local swell = min(1, t / 0.25) * (0.55 + 0.45 * exp(-t / 0.9)) * min(1, (LENGTH - t) / 0.8)
    local tilt = cards.CanTilt()
    if fx.win then
        local size = fx.raySize * (1 + 0.04 * sin(t * 2))
        fx.rays:SetSize(size, size)
        if tilt then fx.rays:SetRotation(t * 0.157) end
        fx.rays:SetVertexColor(GOLD[1], GOLD[2], GOLD[3], 0.55 * swell)
        fx.glow:SetVertexColor(GOLD[1], GOLD[2], GOLD[3], 0.9 * (0.35 + 0.65 * (0.5 + 0.5 * sin(t * 4.2))) * swell)
    else
        fx.dim:SetVertexColor(1, 1, 1, 0.32 * swell)
        fx.glow:SetVertexColor(SILVER[1], SILVER[2], SILVER[3], 0.45 * (0.4 + 0.6 * (0.5 + 0.5 * sin(t * 2.2))) * swell)
    end
    for i = 1, fx.count do
        local piece = fx.pieces[i]
        local p = piece.motion
        local age = t - p.delay
        if age < 0 or age > p.life then
            piece:Hide()
        else
            local decay = exp(-p.drag * age)
            local terminal = p.gravity / p.drag
            local x = p.x + p.vx * (1 - decay) / p.drag + p.swayAmp * sin(TAU * p.swayRate * age + p.sway) * min(1, age / 0.6)
            local y = p.y + (p.vy - terminal) * (1 - decay) / p.drag + terminal * age
            local face = cos(TAU * p.flipRate * age + p.flip)
            local fade = max(0, min(1, (p.life - age) / 0.6, (LENGTH - t) / 0.6))
            local shade = face >= 0 and 1 or 0.72
            piece:SetPoint("CENTER", fx.plaque, "CENTER", x, -y)
            piece:SetSize(p.w, max(1.2, p.h * abs(face)))
            piece:SetVertexColor(p.color[1] * shade, p.color[2] * shade, p.color[3] * shade, fade)
            if tilt then piece:SetRotation(p.angle + p.spin * age) end
            piece:Show()
        end
    end
    local tail = min(1, (LENGTH - t) / 0.8)
    for i = 1, fx.stars do
        local star = fx.sparkles[i]
        local age = (t - star.born) % 1.6
        if t > 0.1 and age < 0.45 then
            local k = sin(math.pi * age / 0.45)
            star:SetSize(star.size * k, star.size * k)
            star:SetVertexColor(1, 0.97, 0.9, k * tail)
            star:Show()
        else
            star:Hide()
        end
    end
end

local function Burst(window, outcome)
    local fx = Effects(window)
    local plaque = Plaque(window)
    fx.plaque = plaque
    fx.width, fx.height = window:GetWidth(), window:GetHeight()
    local k = max(0.6, fx.height / 818)
    fx.win = outcome == "win"
    fx.start = GetTime()
    fx.count, fx.stars = 0, 0
    local function Add(kind, delay)
        fx.count = fx.count + 1
        Launch(fx, Piece(fx, fx.count), kind, delay, k)
    end
    if fx.win then
        for _ = 1, 85 do Add("left", Uniform(0, 0.1)) Add("right", Uniform(0, 0.1)) end
        for _ = 1, 25 do Add("left", Uniform(0.6, 0.75)) Add("right", Uniform(0.6, 0.75)) end
        for _ = 1, 100 do Add("rain", Uniform(0.05, 1.2)) end
        for i = 1, 26 do
            local star = Sparkle(fx, i)
            local angle, reach = Uniform(0, TAU), Uniform(1, 1.9)
            star:ClearAllPoints()
            star:SetPoint("CENTER", plaque, "CENTER", cos(angle) * PLAQUE_W / 2 * reach,
                -sin(angle) * PLAQUE_H / 2 * reach * 1.3)
            star.born, star.size = Uniform(0.15, 4.2), Uniform(9, 18) * 2.6 * k
            star:Hide()
        end
        fx.stars = 26
        fx.raySize = min(fx.width, fx.height) * 1.05
        fx.rays:ClearAllPoints()
        fx.rays:SetPoint("CENTER", plaque, "CENTER")
    else
        for _ = 1, 26 do Add("rain", Uniform(0.2, 2.2)) end
    end
    for i = fx.count + 1, #fx.pieces do fx.pieces[i]:Hide() end
    fx.rays:SetShown(fx.win)
    fx.dim:SetShown(not fx.win)
    fx.rays:SetVertexColor(1, 1, 1, 0)
    fx.dim:SetVertexColor(1, 1, 1, 0)
    fx.glow:SetVertexColor(1, 1, 1, 0)
    fx.glow:Show()
    fx:SetScript("OnUpdate", Step)
    fx:Show()
end

-- Brass for one side, drums and flute for the other.
local function Fanfare(outcome)
    if not ns.SoundsOn() or not PlaySoundFile then return end
    local horde = UnitFactionGroup and UnitFactionGroup("player") == "Horde"
    pcall(PlaySoundFile, SOUNDS .. outcome .. (horde and "-drums.ogg" or "-brass.ogg"), "SFX")
end

-- Showing it ------------------------------------------------------------------

local function Fill(window, t, match)
    local plaque = Plaque(window)
    local headline, outcome = ns.ResultHeadline(t, match.result)
    plaque.title:SetText(headline)
    local color = outcome == "win" and GOLD or WHITE
    plaque.title:SetTextColor(color[1], color[2], color[3])
    plaque.line:SetText(ns.ResultLine(t, match) or "")
    local edge = outcome == "win" and GOLD or SILVER
    plaque.edge:SetColor(edge[1], edge[2], edge[3], 1)
    Buttons(plaque, t, match)
    plaque:SetShown(window.finaleDismissed ~= window.finaleKey)
    return outcome
end

function finale.Clear(window)
    window.finaleKey, window.finaleShown = nil, nil
    if window.plaque then window.plaque:Hide() end
    Stop(window.fx)
end

local function Reveal(window, key)
    local match = ns.match.Current()
    local t = match and T.Get(match.tableId)
    if not (t and match.result) or window.finaleKey ~= key or window.finaleShown then return end
    window.finaleShown = true
    local outcome = Fill(window, t, match)
    if not window:IsShown() then return end
    if outcome == "win" or outcome == "lose" then
        Burst(window, outcome)
        Fanfare(outcome)
    end
end

-- Called with each refresh of a game window. While the board still plays out a
-- move (the last shot, or a replay of it) the plaque waits out of the way.
function finale.Refresh(window, t, match, held)
    local result = match.result
    if not result or result.abandoned then
        if window.finaleKey then finale.Clear(window) end
        return
    end
    local key = match.tableId .. ":" .. match.gameNumber
    if window.finaleKey == key then
        if window.finaleShown then
            if held then
                window.plaque:Hide()
            else
                Fill(window, t, match)
            end
        end
        return
    end
    if held then return end
    finale.Clear(window)
    window.finaleKey = key
    window.finaleDismissed = nil
    if not window.finaleHooked then
        window.finaleHooked = true
        window:HookScript("OnHide", function() Stop(window.fx) end)
    end
    C_Timer.After(DELAY, function() Reveal(window, key) end)
end
