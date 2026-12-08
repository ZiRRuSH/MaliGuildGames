local _, ns = ...
local style, parts, cards, T = ns.style, ns.parts, ns.cards, ns.tables
local holdem = ns.games.holdem
local coach = holdem.coach

local WIDTH, HEIGHT = 800, 612
local CX, CY = WIDTH / 2, 278
local TABLE_W, TABLE_H = 732, 430
local FELT_X, FELT_Y = TABLE_W * cards.RAIL_INNER[1], TABLE_H * cards.RAIL_INNER[2]
local PLATE_W, PLATE_H = 158, 44
local BOARD_CARD, HAND_CARD, SHOW_CARD = 72, 92, 54
local RAIL_CHIP, BET_CHIP, POT_CHIP = 18, 19, 28
local FLIP, FLIGHT = 0.28, 0.42
local RISE, HOLD, FADE, WIN_HOLD = 6, 0.9, 0.5, 1.6
local LOG_LINES = 4
local SLIDER = 1000
local COACH_BUDGET = 200
local VOICE_GAP, VOICE_LINE = 3, 1.3
local GOLD = { 0.95, 0.78, 0.35 }
local DARK = { 0.055, 0.043, 0.07 }
local EDGE = { 0.27, 0.235, 0.35 }

-- Where everything sits, measured from the board's top left. Position 0 is
-- the bottom of the table (you), then round to the left as the deal goes.
local PLATES = { [0] = { CX, 562 }, { CX - 313, CY + 174 }, { CX - 313, CY - 174 }, { CX, 57 },
    { CX + 313, CY - 174 }, { CX + 313, CY + 174 } }
local ANGLES = { [0] = 90, 150, 210, 250, 330, 30 }
local BETS = { [0] = { 0, 76 }, { -148, 85 }, { -148, -88 }, { 0, -103 }, { 148, -88 }, { 148, 85 } }
local LAYOUTS = { [2] = { 0, 3 }, [3] = { 0, 2, 4 }, [4] = { 0, 1, 3, 5 }, [5] = { 0, 1, 2, 4, 5 },
    [6] = { 0, 1, 2, 3, 4, 5 } }
local POT_PANEL = { 12, 485, 206, 122 }
local POT_PILE = { POT_PANEL[1] + 16, POT_PANEL[2] + POT_PANEL[4] - 22 }
local BETTING = { pre = true, flop = true, turn = true, river = true }
local STREETS = { pre = "Preflop", flop = "Flop", turn = "Turn", river = "River", show = "Showdown" }
local JESTER_COLORS = { { 0.67, 0.83, 0.45 }, { 0.96, 0.55, 0.73 }, { 0.25, 0.78, 0.92 }, { 1, 0.49, 0.04 },
    { 1, 0.82, 0 } }
local DOES = {
    fold = { "fold", "folds", { 0.66, 0.64, 0.7 } },
    check = { "check", "checks", { 0.95, 0.94, 0.92 } },
    call = { "call %s", "calls %s", { 0.55, 0.9, 0.6 } },
    bet = { "bet %s", "bets %s", GOLD },
    raise = { "raise to %s", "raises to %s", GOLD },
    allin = { "go all in, %s", "goes all in, %s", { 1, 0.55, 0.2 } },
}

holdem.options = {
    { key = "deck", label = "Card deck", default = "frost", choices = cards.DeckChoices() },
    { key = "felt", label = "Table surface", default = "deck", choices = ns.FeltChoices() },
    { key = "room", label = "Room", default = "deck", choices = cards.RoomChoices() },
    { key = "actions", label = "Show Floating Combat Text", default = true },
    { key = "handName", label = "Name my hand under my cards", default = true },
    { key = "coach", label = "Use odds coach", default = true },
    { key = "voices", label = "Character voices", default = true },
}

local function Thousands(n)
    local text = tostring(math.floor(n or 0))
    while true do
        local changed
        text, changed = text:gsub("^(%d+)(%d%d%d)", "%1,%2")
        if changed == 0 then return text end
    end
end

local function Has(list, seat)
    for _, s in ipairs(list or {}) do
        if s == seat then return true end
    end
    return false
end

-- A seat's name at the table: yours, a guildmate's, or one of the Jesters.
local function SeatLabel(t, seat, plain)
    local name = t and t.seats[seat]
    if not name then return "Seat " .. seat end
    if T.IsBot(name) then return T.BotName(t, seat) end
    if ns.IsMe(name) and not plain then return "You" end
    return ns.FirstName(name)
end

local function SeatColor(t, seat)
    local name = t and t.seats[seat]
    if name and T.IsBot(name) then return JESTER_COLORS[(seat - 2) % #JESTER_COLORS + 1] end
    return { ns.ClassColor(name) }
end

-- The five cards that make the best hand out of up to seven.
local function BestFive(list)
    if #list <= 5 then return list end
    local best, value = nil, -1
    local n = #list
    for a = 1, n - 4 do
        for b = a + 1, n - 3 do
            for c = b + 1, n - 2 do
                for d = c + 1, n - 1 do
                    for e = d + 1, n do
                        local five = { list[a], list[b], list[c], list[d], list[e] }
                        local v = holdem.Best(five)
                        if v > value then best, value = five, v end
                    end
                end
            end
        end
    end
    return best
end

-- Who won the hand and with what, in one line. A player or a split who took
-- several pots is named once; pots are named only when they went different ways.
local function Outcome(state, t)
    local last = state.last
    if not last or not last.pots[1] then return "" end
    if not last.show then return "Everyone else folded." end
    local groups, order = {}, {}
    for i, pot in ipairs(last.pots) do
        local key = table.concat(pot.winners, ",")
        if not groups[key] then
            groups[key] = { pot = pot, pots = {} }
            order[#order + 1] = key
        end
        table.insert(groups[key].pots, i)
    end
    local lines = {}
    for _, key in ipairs(order) do
        local group, pot = groups[key], groups[key].pot
        local names = {}
        for k, s in ipairs(pot.winners) do
            local name = SeatLabel(t, s)
            names[k] = (k > 1 and name == "You") and "you" or name
        end
        local which = ""
        if #order > 1 then
            local main = group.pots[1] == 1
            local sides = #group.pots - (main and 1 or 0)
            local side = sides > 1 and "side pots" or "side pot"
            which = main and (sides > 0 and ("the main and " .. side) or "the main pot") or ("the " .. side)
        end
        local with = " with " .. (pot.name or ""):gsub("^%u", string.lower)
        if #names > 1 then
            lines[#lines + 1] = table.concat(names, " and ") .. " split " .. (which ~= "" and which or "the pot") .. with
        else
            local verb = names[1] == "You" and " win" or " wins"
            lines[#lines + 1] = names[1] .. verb .. (which ~= "" and (" " .. which) or "") .. with
        end
    end
    return table.concat(lines, ".  ") .. "."
end

-- The status line under the board.
function holdem.Status(state, mine, t)
    if state.result then return nil end
    local blinds = state.mode == "tourney" and string.format(" Blinds %d / %d.", state.sb, state.bb) or ""
    if state.phase == "deal" then
        return (state.last and "Next hand in a moment." or "Shuffling up.") .. blinds
    elseif state.deal > 0 then
        return "Dealing the " .. state.phase .. "." .. blinds
    elseif state.phase == "show" then
        return "Showdown." .. blinds
    end
    if not state.turn then return nil end
    if state.turn == mine then
        local toCall = holdem.ToCall(state, mine)
        return (toCall > 0 and ("Your turn. " .. Thousands(toCall) .. " to call.") or "Your turn.") .. blinds
    end
    return SeatLabel(t, state.turn) .. " is thinking..." .. blinds
end

-- The pots as they stand, leaving out this round's bets still in front of players.
local function Collected(state)
    local put = {}
    for s = 1, state.seats do put[s] = (state.put[s] or 0) - (state.bet[s] or 0) end
    return holdem.Pots({ seats = state.seats, active = state.active, inHand = state.inHand, allIn = state.allIn, put = put })
end

local function Positions(state, mine)
    local layout = LAYOUTS[state.seats] or LAYOUTS[6]
    local base, map = mine or 1, {}
    for s = 1, state.seats do map[s] = layout[(s - base) % state.seats + 1] end
    return map
end

local function ClusterSpot(pos)
    local a = math.rad(ANGLES[pos])
    return CX + math.cos(a) * (FELT_X - 34), CY + math.sin(a) * (FELT_Y - 36)
end

-- Cards shown at the end sit between a nameplate and the table: under the top
-- seats, over the bottom ones, lined up with the outer edge at the sides.
local function ShowSpot(pos, k)
    local px, py = PLATES[pos][1], PLATES[pos][2]
    local x = px + (k - 1.5) * (SHOW_CARD + 4)
    if pos ~= 3 then
        local edge = PLATE_W / 2 - SHOW_CARD - 4
        x = x + (pos <= 2 and -edge or edge)
    end
    local reach = PLATE_H / 2 + 6 + SHOW_CARD * 180 / 256
    return x, (pos >= 2 and pos <= 4) and py + reach or py - reach
end

local function BetSpot(pos)
    return CX + BETS[pos][1], CY + BETS[pos][2]
end

-- Where a player's floating words start: over their bet. A win starts there
-- too, since the bets are in the pot by then, a little lower under the top seat.
local function FloatSpot(pos, win)
    local x, y = BetSpot(pos)
    if win then
        return x, y + (pos == 3 and 13 or 8)
    elseif pos == 3 then
        return x, y + 34
    end
    return x, y - (pos == 0 and 10 or 16)
end

function holdem.Board(parent)
    local board = CreateFrame("Frame", nil, parent)
    board:SetSize(WIDTH, HEIGHT)
    board.width, board.height = WIDTH, HEIGHT
    style.Panel(board, 0.7)

    local function At(frame, x, y, point)
        frame:ClearAllPoints()
        frame:SetPoint(point or "CENTER", board, "TOPLEFT", x, -y)
    end

    local function Layer(level)
        local frame = CreateFrame("Frame", nil, board)
        frame:SetAllPoints()
        frame:SetFrameLevel(board:GetFrameLevel() + level)
        return frame
    end

    local function Text(parent, size, outline, color)
        local text = cards.Text(parent, size, outline)
        if color then text:SetTextColor(color[1], color[2], color[3]) end
        return text
    end

    local function Panel(frame, corner)
        frame.fill = cards.Rounded(frame, "round", corner, "BACKGROUND", 0)
        frame.fill:SetColor(DARK[1], DARK[2], DARK[3], 0.92)
        frame.edge = cards.Rounded(frame, "round-edge", corner, "BORDER", 0)
        frame.edge:SetColor(EDGE[1], EDGE[2], EDGE[3], 1)
    end

    local function Pill(parent, w, h, size)
        local pill = CreateFrame("Frame", nil, parent)
        pill:SetSize(w, h)
        pill.fill = cards.Rounded(pill, "round", math.floor(h / 2), "ARTWORK", 0)
        pill.text = Text(pill, size, false, { 1, 0.96, 0.94 })
        pill.text:SetPoint("CENTER", 0, 0)
        return pill
    end

    board.room = cards.Room(board, WIDTH - 2, HEIGHT - 2)
    board.room:SetPoint("CENTER")
    board.room:SetFrameLevel(board:GetFrameLevel())
    board.felt = cards.Table(board, TABLE_W, TABLE_H)
    At(board.felt, CX, CY)
    local chipLayer, cardLayer, plateLayer, handLayer, flyLayer = Layer(2), Layer(4), Layer(6), Layer(8), Layer(12)

    board.outcome = Text(cardLayer, 14, true, { 0.98, 0.94, 0.84 })
    board.outcome:SetJustifyH("CENTER")
    board.outcome:SetWordWrap(false)
    At(board.outcome, CX, CY - BOARD_CARD * 180 / 128 / 2 - 8, "BOTTOM")

    board.community = {}
    for i = 1, 5 do
        local card = cards.New(cardLayer, BOARD_CARD)
        At(card, CX + (i - 3) * 78, CY)
        board.community[i] = card
    end

    -- The last few things that happened, top left, when the log is on.
    board.log = CreateFrame("Frame", nil, plateLayer)
    board.log:SetSize(250, LOG_LINES * 13)
    At(board.log, 14, 10, "TOPLEFT")
    board.log.lines = {}
    for i = 1, LOG_LINES do
        local line = Text(board.log, 11, false, { 0.86, 0.84, 0.9 })
        line:SetPoint("TOPLEFT", 0, -(i - 1) * 13)
        line:SetWidth(250)
        line:SetJustifyH("LEFT")
        line:SetWordWrap(false)
        board.log.lines[i] = line
    end
    board.history = {}

    -- Seats: a nameplate, chips at the rail, a bet on the felt, cards shown at the end.
    board.seats = {}
    for pos = 0, 5 do
        local seat = { pos = pos }
        local plate = CreateFrame("Frame", nil, plateLayer)
        plate:SetSize(PLATE_W, PLATE_H)
        At(plate, PLATES[pos][1], PLATES[pos][2])
        Panel(plate, 10)
        plate.turn = CreateFrame("Frame", nil, plate)
        plate.turn:SetPoint("TOPLEFT", -5, 5)
        plate.turn:SetPoint("BOTTOMRIGHT", 5, -5)
        plate.turn.ring = cards.Rounded(plate.turn, "round-glow", 13, "OVERLAY", 0)
        plate.turn.ring:SetColor(GOLD[1], GOLD[2], GOLD[3], 1)
        plate.ring = plate:CreateTexture(nil, "ARTWORK", nil, 0)
        plate.ring:SetSize(30, 30)
        plate.ring:SetPoint("LEFT", 7, 0)
        parts.Art(plate.ring, style.MEDIA .. "cards\\dot")
        plate.disc = plate:CreateTexture(nil, "ARTWORK", nil, 1)
        plate.disc:SetSize(25, 25)
        plate.disc:SetPoint("CENTER", plate.ring, "CENTER", 0, 0)
        parts.Art(plate.disc, style.MEDIA .. "cards\\dot")
        plate.disc:SetVertexColor(DARK[1], DARK[2], DARK[3], 1)
        plate.letter = Text(plate, 14, false)
        plate.letter:SetPoint("CENTER", plate.ring, "CENTER", 0, 0)
        plate.name = Text(plate, 13, false, { 0.94, 0.92, 0.88 })
        cards.CapTop(plate.name, "TOPLEFT", 45, 10)
        plate.name:SetWidth(PLATE_W - 76)
        plate.name:SetJustifyH("LEFT")
        plate.name:SetWordWrap(false)
        plate.chips = Text(plate, 12, false, GOLD)
        cards.CapTop(plate.chips, "TOPLEFT", 45, 25)
        plate.chips:SetWidth(PLATE_W - 104)
        plate.chips:SetJustifyH("LEFT")
        plate.chips:SetWordWrap(false)
        plate.held = {}
        for k = 1, 2 do
            local back = plate:CreateTexture(nil, "ARTWORK", nil, 2 + k)
            back:SetSize(13, 18)
            back:SetPoint("RIGHT", plate, "RIGHT", -16 + (k - 1) * 8, (k == 1 and 1 or -1))
            back:SetTexCoord(unpack(cards.BACK_COORDS))
            plate.held[k] = back
        end
        -- Above the turn outline, which would otherwise cut across them.
        plate.top = CreateFrame("Frame", nil, plate)
        plate.top:SetAllPoints()
        plate.top:SetFrameLevel(plate.turn:GetFrameLevel() + 1)
        -- The dealer wears the crown, perched on their ring.
        plate.crown = plate.top:CreateTexture(nil, "OVERLAY", nil, 2)
        plate.crown:SetSize(22, 22)
        plate.crown:SetPoint("CENTER", plate.ring, "TOPLEFT", 10, 4)
        parts.Art(plate.crown, style.MEDIA .. "cards\\crown")
        -- A bulb on the other side of the ring: this player has the odds coach on.
        plate.bulb = {}
        for i, part in ipairs({ { "dot", 17 }, { "dot", 14 }, { "bulb", 12 }, { "bulb-base", 12 } }) do
            local tex = plate.top:CreateTexture(nil, "OVERLAY", nil, 2 + i)
            tex:SetSize(part[2], part[2])
            tex:SetPoint("CENTER", plate.ring, "BOTTOMRIGHT", -3, 4)
            parts.Art(tex, style.MEDIA .. "cards\\" .. part[1])
            plate.bulb[i] = tex
        end
        plate.bulb[1]:SetVertexColor(EDGE[1], EDGE[2], EDGE[3], 1)
        plate.bulb[2]:SetVertexColor(DARK[1], DARK[2], DARK[3], 1)
        plate.tag = Pill(plate.top, 50, 17, 10)
        plate.tag:SetPoint("BOTTOMRIGHT", plate, "BOTTOMRIGHT", -7, 6)
        plate.blind = Pill(plate.top, 28, 16, 9)
        plate.blind:SetPoint("TOPRIGHT", plate, "TOPRIGHT", -8, 9)
        -- Time left to act at a guild table, draining along the bottom.
        plate.clock = plate.top:CreateTexture(nil, "OVERLAY", nil, 1)
        plate.clock:SetPoint("BOTTOMLEFT", plate, "BOTTOMLEFT", 10, 3)
        plate.clock:SetHeight(3)
        plate.clock:Hide()
        seat.plate = plate

        seat.stack = cards.Pile(chipLayer)
        if pos ~= 0 then
            At(seat.stack, ClusterSpot(pos))
        else
            At(seat.stack, CX, CY + FELT_Y - 30)
        end
        seat.bet = cards.Pile(chipLayer)
        At(seat.bet, BetSpot(pos))
        seat.betText = Text(chipLayer, 14, true, { 1, 0.98, 0.94 })
        seat.betText:SetJustifyH("CENTER")
        local bx, by = BetSpot(pos)
        At(seat.betText, bx, by + 17)

        seat.shown = {}
        for k = 1, 2 do
            local card = cards.New(handLayer, SHOW_CARD)
            At(card, ShowSpot(pos, k))
            seat.shown[k] = card
        end
        board.seats[pos] = seat
    end

    -- Your own two cards, fanned over the rail at the bottom.
    board.hand = {}
    for k = 1, 2 do
        local card = cards.New(handLayer, HAND_CARD)
        card:SetFrameLevel(handLayer:GetFrameLevel() + k)
        At(card, CX + (k == 1 and -30 or 30), 452 + (k == 1 and 4 or -2))
        board.hand[k] = card
    end
    board.handName = Text(plateLayer, 13, true, { 0.88, 0.86, 0.92 })
    board.handName:SetJustifyH("CENTER")
    board.handName:SetWidth(196)
    board.handName:SetWordWrap(false)
    At(board.handName, CX, PLATES[0][2] + PLATE_H / 2 + 9, "TOP")

    -- The pot, lower left.
    local pot = CreateFrame("Frame", nil, plateLayer)
    pot:SetSize(POT_PANEL[3], POT_PANEL[4])
    At(pot, POT_PANEL[1], POT_PANEL[2], "TOPLEFT")
    Panel(pot, 12)
    pot.blinds = Text(pot, 12, false, { 0.8, 0.78, 0.85 })
    cards.CapTop(pot.blinds, "TOPLEFT", 12, 11)
    pot.hand = Text(pot, 11, false, { 0.6, 0.58, 0.66 })
    cards.CapTop(pot.hand, "TOPRIGHT", -12, 12)
    pot.rule = pot:CreateTexture(nil, "ARTWORK")
    pot.rule:SetPoint("TOPLEFT", 10, -29)
    pot.rule:SetPoint("TOPRIGHT", -10, -29)
    pot.rule:SetHeight(1)
    pot.rule:SetColorTexture(EDGE[1], EDGE[2], EDGE[3], 1)
    pot.infoLabel = Text(pot, 11, false, { 0.6, 0.58, 0.66 })
    cards.CapTop(pot.infoLabel, "TOPLEFT", 12, 39)
    pot.info = Text(pot, 15, true, { 0.9, 0.88, 0.92 })
    cards.CapTop(pot.info, "TOPLEFT", 12, 54)
    pot.mainLabel = Text(pot, 11, false, { 0.78, 0.76, 0.84 })
    cards.CapTop(pot.mainLabel, "TOPRIGHT", -12, 39)
    pot.main = Text(pot, 24, true, GOLD)
    cards.CapTop(pot.main, "TOPRIGHT", -12, 54)
    pot.sideLabel = Text(pot, 11, false, { 0.6, 0.58, 0.66 })
    cards.CapTop(pot.sideLabel, "TOPRIGHT", -12, 83)
    pot.side = Text(pot, 15, true, { 0.86, 0.75, 0.47 })
    cards.CapTop(pot.side, "TOPRIGHT", -12, 97)
    pot.side:SetWidth(POT_PANEL[3] - 110)
    pot.side:SetJustifyH("RIGHT")
    pot.side:SetWordWrap(false)
    board.pot = pot
    board.potPile = cards.Pile(handLayer)
    At(board.potPile, POT_PILE[1], POT_PILE[2], "BOTTOMLEFT")

    -- Your controls, lower right: sizes, the slider and amount, then the buttons.
    local controls = CreateFrame("Frame", nil, plateLayer)
    controls:SetSize(290, 62)
    At(controls, WIDTH - 10, HEIGHT - 6, "BOTTOMRIGHT")
    board.controls = controls

    -- The odds coach, just above your buttons on your turn, with the sums on hover.
    local strip = CreateFrame("Frame", nil, plateLayer)
    strip:SetSize(290, 24)
    strip:SetPoint("BOTTOMRIGHT", controls, "TOPRIGHT", 0, 6)
    Panel(strip, 9)
    strip.fill:SetColor(DARK[1], DARK[2], DARK[3], 0.8)
    strip.text = Text(strip, 12, false)
    strip.text:SetPoint("CENTER", -8, 0)
    strip.icon = strip:CreateTexture(nil, "OVERLAY")
    strip.icon:SetSize(13, 13)
    strip.icon:SetPoint("LEFT", strip.text, "RIGHT", 5, 0)
    strip:EnableMouse(true)
    strip:Hide()
    board.coachStrip = strip
    local tip = CreateFrame("Frame", nil, flyLayer)
    tip:SetFrameStrata("TOOLTIP")
    tip:SetWidth(290)
    tip:SetPoint("BOTTOMRIGHT", strip, "TOPRIGHT", 0, 6)
    Panel(tip, 9)
    tip.fill:SetColor(DARK[1], DARK[2], DARK[3], 0.96)
    tip.lines = {}
    for i = 1, 6 do
        local line = Text(tip, i == 1 and 13 or 11, false, { 0.86, 0.82, 0.94 })
        cards.CapTop(line, "TOPLEFT", 12, i == 1 and 10 or (13 + (i - 1) * 17))
        tip.lines[i] = line
    end
    tip:Hide()
    board.coachTip = tip
    strip:SetScript("OnEnter", function() board:PaintCoachTip(true) end)
    strip:SetScript("OnLeave", function() tip:Hide() end)

    -- A button you can feel: shaded, edged and shadowed, it lights up under the
    -- mouse and sinks a little when pressed.
    local function Button(label, w, h, fill, size)
        local button = CreateFrame("Button", nil, controls)
        button:SetSize(w, h)
        button.fillColor = fill
        button.shadow = cards.Rounded(button, "button-shadow", 12, "BACKGROUND", -8, { 6, 4, 6, 9 })
        button.shadow:SetColor(0, 0, 0, 0.75)
        button.glow = cards.Rounded(button, "button-shadow", 12, "BACKGROUND", -7, { 7, 7, 7, 7 })
        button.fill = cards.Rounded(button, "button", 8, "BACKGROUND", 0)
        button.edge = cards.Rounded(button, "round-edge", 8, "BORDER", 0)
        button.label = Text(button, size, false, { 1, 0.98, 0.95 })
        button.label:SetPoint("CENTER", 0, 0)
        button.label:SetText(label)
        button.small = Text(button, 10, false, { 1, 0.95, 0.88 })
        button.small:Hide()

        function button:Refresh()
            local c, live = self.fillColor, self:IsEnabled()
            local r, g, b = c[1], c[2], c[3]
            if not live then
                local grey = (r + g + b) / 3 * 0.7 + 0.06
                r, g, b = grey, grey, grey
            elseif self.pressed then
                r, g, b = r * 0.78, g * 0.78, b * 0.78
            elseif self.hover then
                r, g, b = math.min(1, r * 1.22 + 0.04), math.min(1, g * 1.22 + 0.04), math.min(1, b * 1.22 + 0.04)
            end
            self.fill:SetColor(r, g, b, 1)
            self.edge:SetColor(math.min(1, r * 1.7 + 0.18), math.min(1, g * 1.7 + 0.16), math.min(1, b * 1.7 + 0.14),
                live and 0.95 or 0.5)
            self.glow:SetColor(math.min(1, c[1] * 2 + 0.2), math.min(1, c[2] * 2 + 0.2), math.min(1, c[3] * 2 + 0.2),
                (live and self.hover) and 0.5 or 0)
            local sink = self.pressed and live and -1 or 0
            if self.small:IsShown() then
                cards.CapTop(self.small, "TOP", 0, 5 - sink)
                cards.CapTop(self.label, "TOP", 0, 15 - sink)
            else
                self.label:ClearAllPoints()
                self.label:SetPoint("CENTER", 0, sink)
            end
            self.label:SetAlpha(live and 1 or 0.6)
            self.small:SetAlpha(live and 1 or 0.6)
        end

        button:SetScript("OnEnter", function(self) self.hover = true self:Refresh() end)
        button:SetScript("OnLeave", function(self) self.hover, self.pressed = false, false self:Refresh() end)
        button:SetScript("OnMouseDown", function(self) self.pressed = true self:Refresh() end)
        button:SetScript("OnMouseUp", function(self) self.pressed = false self:Refresh() end)

        -- A word alone, or a small word over a big amount: "Raise to" over 196.
        function button:SetLabel(word, amount)
            if amount then
                self.small:SetText(word)
                self.small:Show()
                self.label:SetText(amount)
            else
                self.small:Hide()
                self.label:SetText(word)
            end
            self:Refresh()
        end

        function button:SetLive(on)
            self:SetEnabled(on and true or false)
            self:Refresh()
        end

        button:Refresh()
        return button
    end

    board.fold = Button("Fold", 76, 32, { 0.45, 0.15, 0.15 }, 15)
    board.fold:SetPoint("BOTTOMLEFT", 0, 0)
    board.call = Button("Call", 98, 32, { 0.16, 0.4, 0.23 }, 15)
    board.call:SetPoint("LEFT", board.fold, "RIGHT", 6, 0)
    board.raise = Button("Raise", 104, 32, { 0.55, 0.38, 0.1 }, 15)
    board.raise:SetPoint("LEFT", board.call, "RIGHT", 6, 0)
    board.presets = {}
    for i, preset in ipairs({ { "half", "½ Pot", 48 }, { "pot", "Pot", 40 }, { "all", "All in", 50 } }) do
        local button = Button(preset[2], preset[3], 22, { 0.2, 0.17, 0.26 }, 11)
        if i == 1 then
            button:SetPoint("TOPLEFT", 0, 0)
        else
            button:SetPoint("LEFT", board.presets[i - 1], "RIGHT", 5, 0)
        end
        button.choice = preset[1]
        board.presets[i] = button
    end
    board.slider = CreateFrame("Slider", nil, controls)
    board.slider:SetOrientation("HORIZONTAL")
    board.slider:SetSize(70, 18)
    board.slider:SetPoint("TOPLEFT", 156, -2)
    board.slider:SetThumbTexture(style.MEDIA .. "cards\\knob")
    board.slider:SetValueStep(1)
    if board.slider.SetObeyStepOnDrag then board.slider:SetObeyStepOnDrag(true) end
    board.slider:EnableMouse(true)
    local thumb = board.slider:GetThumbTexture()
    if thumb then
        thumb:SetSize(16, 16)
        thumb:SetVertexColor(GOLD[1], GOLD[2], GOLD[3], 1)
    end
    board.slider.track = board.slider:CreateTexture(nil, "BACKGROUND")
    board.slider.track:SetPoint("LEFT", 0, 0)
    board.slider.track:SetPoint("RIGHT", 0, 0)
    board.slider.track:SetHeight(6)
    board.slider.track:SetColorTexture(0.24, 0.2, 0.28, 1)
    board.slider.fill = board.slider:CreateTexture(nil, "BORDER")
    board.slider.fill:SetPoint("LEFT", board.slider.track, "LEFT", 0, 0)
    board.slider.fill:SetHeight(6)
    board.slider.fill:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 1)
    board.amount = CreateFrame("EditBox", nil, controls)
    board.amount:SetSize(58, 22)
    board.amount:SetPoint("TOPRIGHT", 0, 0)
    board.amount:SetAutoFocus(false)
    board.amount:SetNumeric(true)
    board.amount:SetMaxLetters(7)
    board.amount:SetJustifyH("CENTER")
    board.amount:SetTextInsets(4, 4, 0, 0)
    cards.Letter(board.amount, 13, false)
    board.amount:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
    Panel(board.amount, 7)

    board.preChecks = {}
    for i, entry in ipairs({ { "checkfold", "Check / Fold" }, { "check", "Check" }, { "call", "Call any" } }) do
        local check = CreateFrame("CheckButton", nil, controls, "UICheckButtonTemplate")
        check:SetSize(22, 22)
        check:SetPoint("BOTTOMLEFT", ({ 0, 108, 182 })[i], 4)
        check.label = Text(controls, 12, false, { 0.9, 0.88, 0.84 })
        check.label:SetPoint("LEFT", check, "RIGHT", 3, 0)
        check.label:SetText(entry[2])
        check.choice = entry[1]
        check:SetScript("OnClick", function(self)
            board.preAction = self:GetChecked() and self.choice or nil
            board:Paint()
        end)
        style.Check(check)
        board.preChecks[i] = check
    end

    board.flights, board.flips, board.floats = {}, {}, {}
    board.aggro = {}
    board.betShown = {}

    local function Now()
        return GetTime()
    end

    -- Moves --------------------------------------------------------------------

    local function MyTurn()
        local state, mine = board.state, board.mine
        return state and mine and board.canPlay and BETTING[state.phase] and state.deal == 0 and state.turn == mine
            and not state.result and true or false
    end

    local function Range()
        return holdem.RaiseRange(board.state, board.mine)
    end

    local function Snap(value)
        local least, most = Range()
        if not least then return nil end
        local unit = math.max(1, board.state.sb or 1)
        value = math.floor((value or least) / unit + 0.5) * unit
        return math.max(least, math.min(most, value))
    end

    function board:SetRaise(value)
        self.raiseTo = Snap(value)
        self:Paint()
    end

    local function Act(move)
        if MyTurn() then
            board.preAction = nil
            ns.match.Play(move)
        end
    end

    board.fold:SetScript("OnClick", function() Act("f") end)
    board.call:SetScript("OnClick", function()
        local state = board.state
        Act(state.bet[board.mine] < state.cur and "c" or "k")
    end)
    board.raise:SetScript("OnClick", function()
        if board.raiseTo then Act("r" .. board.raiseTo) end
    end)
    for _, button in ipairs(board.presets) do
        button:SetScript("OnClick", function(self)
            local state = board.state
            local least, most = Range()
            if not least then return end
            local toCall = holdem.ToCall(state, board.mine)
            local pot = holdem.PotTotal(state) + toCall
            local target = self.choice == "all" and most
                or (state.cur + (self.choice == "half" and math.floor(pot / 2) or pot))
            board.raiseTo = math.max(least, math.min(most, target))
            board:Paint()
        end)
    end
    -- The slider runs on a curve: the first half covers the small bets you make
    -- most, the rest sweeps up to all in. A mouse wheel steps a big blind at a
    -- time, or a small blind with Shift held.
    local function FromSlider(value)
        local least, most = Range()
        if not least then return nil end
        return least + (most - least) * (value / SLIDER) ^ 2
    end
    function board:SliderValue(amount)
        local least, most = Range()
        if not least or most <= least then return SLIDER end
        return math.sqrt(math.max(0, (amount - least) / (most - least))) * SLIDER
    end
    local function Wheel(_, delta)
        local state = board.state
        if not state or not board.raiseTo then return end
        local shift = IsShiftKeyDown and IsShiftKeyDown()
        board:SetRaise(board.raiseTo + delta * (shift and state.sb or state.bb))
    end
    board.slider:SetMinMaxValues(0, SLIDER)
    board.slider:EnableMouseWheel(true)
    board.slider:SetScript("OnMouseWheel", Wheel)
    board.amount:EnableMouseWheel(true)
    board.amount:SetScript("OnMouseWheel", Wheel)
    board.slider:SetScript("OnValueChanged", function(_, value)
        if board.painting then return end
        board.raiseTo = Snap(FromSlider(value))
        board.painting = true
        board.amount:SetText(board.raiseTo and tostring(board.raiseTo) or "")
        board:Paint()
        board.painting = false
    end)
    local function TypedAmount(self)
        local value = tonumber(self:GetText() or "")
        if value then board:SetRaise(value) else board:Paint() end
    end
    board.amount:SetScript("OnEnterPressed", function(self)
        TypedAmount(self)
        self:ClearFocus()
    end)
    board.amount:SetScript("OnEscapePressed", function(self) self:ClearFocus() board:Paint() end)
    board.amount:SetScript("OnEditFocusLost", TypedAmount)

    -- Animation ----------------------------------------------------------------

    local pilePool = {}
    local function Fly(amount, x0, y0, x1, y1, delay, kind, size)
        local pile
        for _, spare in ipairs(pilePool) do
            if not spare.busy then pile = spare break end
        end
        if not pile then
            pile = cards.Pile(flyLayer)
            pilePool[#pilePool + 1] = pile
        end
        pile.busy = true
        pile:Set(amount, ns.GameOption("holdem", "deck"), size or BET_CHIP, "row")
        pile:SetShown(not delay or delay <= 0)
        At(pile, x0, y0)
        board.flights[#board.flights + 1] = { pile = pile, amount = amount, x0 = x0, y0 = y0, x1 = x1, y1 = y1,
            start = Now() + (delay or 0), kind = kind }
    end

    local function Flip(card, delay)
        card:Squeeze(1, true)
        board.flips[card] = Now() + (delay or 0)
    end

    -- Floating words over the table: what a player just did, or what they won.
    local floatPool = {}
    local function Float(pos, text, color, big, delay)
        if not ns.GameOption("holdem", "actions") then return end
        local entry
        for _, spare in ipairs(floatPool) do
            if not spare.busy then entry = spare break end
        end
        if not entry then
            entry = { glide = cards.Glide(flyLayer), plain = cards.Text(flyLayer, 18, true) }
            entry.plain:SetJustifyH("CENTER")
            entry.glide:Hide()
            entry.plain:Hide()
            floatPool[#floatPool + 1] = entry
        end
        -- Letter pictures glide between pixels; a name the sheets can't spell
        -- falls back to ordinary text.
        local size = big and 24 or 18
        if entry.glide:SetText(text, size) then
            entry.text = entry.glide
            entry.plain:Hide()
        else
            entry.text = entry.plain
            entry.glide:Hide()
            cards.Letter(entry.plain, size, true)
            entry.plain:SetText(text)
        end
        local start = Now() + (delay or 0)
        -- A player's newer move replaces their last one; a win pushes it up instead.
        for i = #board.floats, 1, -1 do
            local other = board.floats[i]
            if other.pos == pos then
                if big or other.big then
                    other.lift = other.lift + (big and 28 or 22)
                else
                    other.text:Hide()
                    other.busy = false
                    table.remove(board.floats, i)
                end
            end
        end
        entry.busy, entry.pos, entry.start, entry.lift, entry.lifted, entry.big = true, pos, start, 0, 0, big
        entry.hold = big and WIN_HOLD or HOLD
        entry.text:SetTextColor(color[1], color[2], color[3])
        entry.text:SetAlpha(0)
        local x, y = FloatSpot(pos, big)
        entry.x, entry.y = x, y
        At(entry.text, entry.x, entry.y)
        entry.text:Show()
        board.floats[#board.floats + 1] = entry
    end

    -- A line in a player's own voice, for the big moments, one at a time. An
    -- all-in waits its turn or is skipped; the end of a hand always gets heard,
    -- just after any line still playing.
    local function Voice(t, seat, emote, important)
        if not ns.GameOption("holdem", "voices") or not holdem.SeatVoice then return end
        local race, sex = holdem.SeatVoice(t, seat)
        -- A steal laughs or blows a raspberry by turns, without touching the
        -- shared random numbers the rest of the game draws on.
        if emote == "steal" then
            board.steals = (board.steals or 0) + 1
            emote = (board.steals + seat) % 2 == 0 and "laugh" or "rasp"
        end
        if not race or not ns.VoiceKit(emote, race, sex) then return end
        local now = Now()
        local wait = board.voiceAt and (board.voiceAt + (important and VOICE_LINE or VOICE_GAP) - now) or 0
        if wait > 0 and not important then return end
        board.voiceAt, board.lastVoice = now + math.max(0, wait), emote
        if wait > 0 then
            C_Timer.After(wait, function() ns.PlayVoice(emote, race, sex) end)
        else
            ns.PlayVoice(emote, race, sex)
        end
    end

    local function Hex(color)
        return string.format("|cff%02x%02x%02x", math.floor(color[1] * 255 + 0.5), math.floor(color[2] * 255 + 0.5),
            math.floor(color[3] * 255 + 0.5))
    end

    function board:PaintLog()
        local count = #self.history
        for i, line in ipairs(self.log.lines) do
            local entry = self.history[count - LOG_LINES + i]
            line:SetText(entry or "")
            line:SetAlpha(0.45 + 0.55 * i / LOG_LINES)
        end
    end

    local function Log(text)
        local history = board.history
        history[#history + 1] = text
        while #history > LOG_LINES do table.remove(history, 1) end
        board:PaintLog()
    end

    -- The pot pile shows what has landed: chips still flying in aren't there
    -- yet, and winnings that haven't left yet still are.
    local function PotShown(target)
        local now = Now()
        for _, flight in ipairs(board.flights) do
            if flight.kind == "in" then
                target = target - flight.amount
            elseif flight.kind == "out" and now < flight.start then
                target = target + flight.amount
            end
        end
        return math.max(0, target)
    end

    -- Every line on the table is drawn again just after it opens, in case the
    -- game wasn't ready to draw our font the first time.
    local function Settle()
        if board:IsShown() then cards.Redraw(board) end
    end
    function board:Settle()
        C_Timer.After(0.1, Settle)
        C_Timer.After(1, Settle)
    end
    board:SetScript("OnShow", function(self) self:Settle() end)

    board:SetScript("OnUpdate", function(self, elapsed)
        local now = Now()
        local landed = false
        for i = #self.flights, 1, -1 do
            local flight = self.flights[i]
            local t = (now - flight.start) / FLIGHT
            if t >= 0 then
                flight.pile:Show()
                local e = cards.Ease(t)
                At(flight.pile, flight.x0 + (flight.x1 - flight.x0) * e, flight.y0 + (flight.y1 - flight.y0) * e)
            end
            if t >= 1 then
                flight.pile:Hide()
                flight.pile.busy = false
                table.remove(self.flights, i)
                landed = true
            elseif flight.kind == "out" and t >= 0 and not flight.left then
                flight.left = true
                landed = true
            end
        end
        for card, start in pairs(self.flips) do
            local t = (now - start) / FLIP
            if t >= 1 then
                self.flips[card] = nil
                card:Squeeze(1)
            elseif t >= 0 then
                card:Squeeze(math.abs(1 - 2 * t), t < 0.5)
            end
        end
        for i = #self.floats, 1, -1 do
            local entry = self.floats[i]
            local t = now - entry.start
            if t >= entry.hold + FADE then
                entry.text:Hide()
                entry.busy = false
                table.remove(self.floats, i)
            elseif t >= 0 then
                entry.lifted = entry.lifted + (entry.lift - entry.lifted) * math.min(1, (elapsed or 0.016) * 10)
                At(entry.text, entry.x, entry.y - t * RISE - entry.lifted)
                entry.text:SetAlpha(t < entry.hold and 1 or 1 - (t - entry.hold) / FADE)
            end
        end
        if landed then self:PaintPot() end
        local job = self.coachJob
        if job and self.coachOn and not coach.Done(job) and coach.Step(job, COACH_BUDGET) then self:PaintCoach() end
        local pulse = 0.55 + 0.45 * math.abs(math.sin(now * 3))
        for _, seat in pairs(self.seats) do
            if seat.turn then seat.plate.turn:SetAlpha(pulse) end
            local start, limit
            if holdem.TurnClock then start, limit = holdem.TurnClock() end
            local clock = seat.plate.clock
            if seat.turn and start then
                local left = math.max(0, limit - (now - start))
                clock:SetWidth(math.max(1, (PLATE_W - 20) * left / limit))
                if left <= 10 then
                    clock:SetColorTexture(0.92, 0.3, 0.26, 0.95)
                else
                    clock:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.85)
                end
                clock:Show()
            else
                clock:Hide()
            end
        end
        if self.preAt and now >= self.preAt then
            self.preAt = nil
            local state, mine = self.state, self.mine
            if MyTurn() and self.preAction then
                local toCall = holdem.ToCall(state, mine)
                local kind, move = self.preAction, nil
                if kind == "checkfold" then
                    move = toCall == 0 and "k" or "f"
                elseif kind == "check" then
                    move = toCall == 0 and "k" or nil
                elseif kind == "call" then
                    move = toCall == 0 and "k" or "c"
                end
                self.preAction = nil
                if move then ns.match.Play(move) else self:Paint() end
            end
        end
    end)

    -- Drawing -----------------------------------------------------------------

    function board:PaintPot()
        local state = self.state
        if not state then return end
        local target = 0
        if state.phase ~= "deal" then
            for _, p in ipairs(Collected(state)) do target = target + p.amount end
        end
        self.potPile:Set(PotShown(target), ns.GameOption("holdem", "deck"), POT_CHIP, "left")
    end

    local function ShowCard(card, code, deck, delay)
        if card.code ~= code or card.deckKey ~= deck or not card:IsShown() then
            local fresh = card.code ~= code
            card:SetCard(code, deck)
            if fresh and board.animate then Flip(card, delay) end
        end
    end

    -- The coach's read of your hand, once its sums are done.
    local COACH_WORDS = {
        raise = { "Well ahead", GOLD, "arrow-up" },
        bet = { "Well ahead", GOLD, "arrow-up" },
        call = { "Good call", { 0.45, 0.86, 0.55 }, "tick" },
        pricey = { "Pricey call", { 0.55, 0.52, 0.62 } },
    }
    local LAVENDER, DIMMED, WHITE = { 0.8, 0.75, 0.9 }, { 0.55, 0.52, 0.62 }, { 1, 1, 1 }

    local function Percent(value, exact)
        return (exact and "" or "~") .. math.floor(value * 100 + 0.5) .. "%"
    end

    function board:PaintCoach()
        local strip, job = self.coachStrip, self.coachJob
        if not self.coachOn or not job or not coach.Done(job) then
            strip:Hide()
            self.coachTip:Hide()
            return
        end
        local read = coach.Read(job)
        self.coachRead = read
        local sep = Hex(DIMMED) .. "  ·  |r"
        local bits = {}
        if read.draw then bits[#bits + 1] = Hex(LAVENDER) .. read.draw .. "|r" end
        bits[#bits + 1] = Hex(LAVENDER) .. "Win|r " .. Hex(WHITE) .. Percent(read.win, read.exact) .. "|r"
        local words = read.verdict and COACH_WORDS[read.verdict]
        if words then bits[#bits + 1] = Hex(words[2]) .. words[1] .. "|r" end
        strip.text:SetText(table.concat(bits, sep))
        -- A line too long for the strip drops a size rather than spill past its edges.
        local room = strip:GetWidth() - 20 - (words and words[3] and 18 or 0)
        cards.Letter(strip.text, 12, false)
        if (strip.text:GetStringWidth() or 0) > room then cards.Letter(strip.text, 11, false) end
        if words and words[3] then
            parts.Art(strip.icon, style.MEDIA .. "cards\\" .. words[3])
            strip.icon:SetVertexColor(words[2][1], words[2][2], words[2][3], 1)
            strip.icon:Show()
            strip.text:SetPoint("CENTER", -9, 0)
        else
            strip.icon:Hide()
            strip.text:SetPoint("CENTER", 0, 0)
        end
        strip:Show()
        if self.coachTip:IsShown() then self:PaintCoachTip(true) end
    end

    function board:PaintCoachTip(show)
        local tip, read, job = self.coachTip, self.coachRead, self.coachJob
        if not show or not read or not job or not self.coachStrip:IsShown() then
            tip:Hide()
            return
        end
        local lines = {}
        local versus = read.narrowed and " vs hands that bet like this" or " vs any hand"
        local white, lav, dim = Hex(WHITE), Hex(LAVENDER), Hex(DIMMED)
        if job.toCall > 0 then
            lines[1] = white .. "Call " .. Thousands(job.toCall) .. " to win " .. Thousands(job.pot + job.toCall) .. "|r"
            lines[2] = lav .. "Pays off if you win over |r" .. white .. Percent(read.need, true) .. "|r"
        else
            lines[1] = white .. "Nothing to call|r"
        end
        lines[#lines + 1] = lav .. "You win " .. (read.exact and "" or "about ") .. "|r" .. white
            .. Percent(read.win, true) .. "|r" .. dim .. versus .. "|r"
        if read.outs and read.outs > 0 then
            lines[#lines + 1] = white .. read.outs .. (read.outs == 1 and " out" or " outs") .. "|r" .. dim .. " · |r"
                .. white .. Percent(read.hit, true) .. "|r" .. dim .. " " .. read.by .. "|r"
        end
        if read.verdict == "raise" or read.verdict == "bet" then
            lines[#lines + 1] = Hex(GOLD) .. "Well ahead of what they likely hold|r"
            lines[#lines + 1] = dim .. "Bet size is up to you: bigger bets get called less|r"
        end
        for i, line in ipairs(tip.lines) do
            line:SetText(lines[i] or "")
            line:SetShown(lines[i] ~= nil)
        end
        tip:SetHeight(14 + #lines * 17)
        tip:Show()
    end

    function board:Paint()
        local state = self.state
        if not state then return end
        local t = self.table
        local deck = ns.GameOption("holdem", "deck")
        local mine = self.mine
        local map = Positions(state, mine)
        local over = state.phase == "deal"
        local roomKey = ns.GameOption("holdem", "room")
        if roomKey == "deck" then roomKey = cards.Deck(deck).room end
        local open = roomKey ~= "plain" and self.felt.mask ~= nil
        if not open then roomKey = nil end
        if self.roomKey ~= (roomKey or "") then
            self.roomKey = roomKey or ""
            self.room:Apply(roomKey)
        end
        if self.maliFill then self.maliFill:SetShown(not open) end
        self.felt:Apply(deck, ns.GameOption("holdem", "felt"), open)

        -- At the end of a shown hand, the five cards that won light up.
        local winners, lit = {}, nil
        if over and state.last then
            for _, p in ipairs(state.last.pots) do
                for _, s in ipairs(p.winners) do winners[s] = true end
            end
            local top = state.last.pots[1] and state.last.pots[1].winners[1]
            if state.last.show and top and state.shown[top] then
                local all = holdem.Split(state.shown[top])
                for _, c in ipairs(holdem.Split(state.board)) do all[#all + 1] = c end
                lit = {}
                for _, c in ipairs(BestFive(all)) do lit[c] = true end
            end
        end

        local allowed = coach.Allowed(t, state)
        local mineCoached = ns.GameOption("holdem", "coach") and true or false
        local colors = cards.Deck(deck)
        local used = {}
        for s = 1, state.seats do
            local pos = map[s]
            local seat = self.seats[pos]
            used[pos] = true
            seat.seatIndex = s
            local plate = seat.plate
            plate:Show()
            local active = Has(state.active, s)
            local playing = active and not over and state.hand > 0
            local inHand = playing and state.inHand[s]
            local folded = playing and not state.inHand[s]
            local label = SeatLabel(t, s, true)
            local color = SeatColor(t, s)
            plate.ring:SetVertexColor(color[1], color[2], color[3], 1)
            local initial = ns.Initial(label)
            plate.letter:SetText(initial)
            cards.CenterLetter(plate.letter, plate.ring, initial)
            plate.letter:SetTextColor(color[1], color[2], color[3])
            -- A plate that fades or comes back gets its words drawn afresh: the
            -- game can drop a line of text and not redraw it while it stays the same.
            local look = (active and "a" or "o") .. (folded and "f" or "") .. (inHand and state.allIn[s] and "i" or "")
            if plate.look ~= look then
                plate.look = look
                plate.name:SetText("")
                plate.chips:SetText("")
            end
            plate.name:SetText(label)
            local coached = allowed and active and (s == mine and mineCoached
                or (s ~= mine and holdem.CoachFlag ~= nil and holdem.CoachFlag(t, s))) or false
            for _, part in ipairs(plate.bulb) do part:SetShown(coached) end
            if coached then
                plate.bulb[3]:SetVertexColor(colors.trim[1], colors.trim[2], colors.trim[3], 1)
                plate.bulb[4]:SetVertexColor(colors.steel[1], colors.steel[2], colors.steel[3], 1)
            end
            plate:SetAlpha(not active and 0.35 or (folded and 0.5 or 1))
            if not active then
                plate.chips:SetText("Out")
                plate.chips:SetTextColor(0.6, 0.6, 0.6)
            else
                plate.chips:SetText(Thousands(state.stacks[s]))
                plate.chips:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
            end
            local tag = folded and "Folded" or (inHand and state.allIn[s] and "All in") or nil
            plate.tag:SetShown(tag ~= nil)
            if tag then
                plate.tag.text:SetText(tag)
                if folded then
                    plate.tag.fill:SetColor(0.47, 0.16, 0.16, 0.95)
                else
                    plate.tag.fill:SetColor(0.6, 0.42, 0.1, 0.95)
                end
            end
            local holding = inHand and s ~= mine and not state.shown[s] and not state.allIn[s]
            for _, back in ipairs(plate.held) do
                parts.Art(back, style.MEDIA .. "cards\\back-" .. deck)
                back:SetShown(holding)
            end
            seat.turn = playing and BETTING[state.phase] and state.deal == 0 and state.turn == s and not state.result
            plate.turn:SetShown(seat.turn or (over and winners[s]) or false)
            if not seat.turn then plate.turn:SetAlpha(1) end
            plate.crown:SetShown(state.hand > 0 and active and state.button == s or false)
            local blind = playing and (s == state.bbSeat and "BB" or (s == state.sbSeat and "SB")) or nil
            plate.blind:SetShown(blind ~= nil)
            if blind then
                plate.blind.text:SetText(blind)
                if blind == "SB" then
                    plate.blind.fill:SetColor(0.2, 0.35, 0.63, 1)
                else
                    plate.blind.fill:SetColor(0.63, 0.24, 0.2, 1)
                end
            end
            if pos ~= 0 or s ~= mine then
                seat.stack:SetShown(active)
                if active then seat.stack:Set(state.stacks[s], deck, RAIL_CHIP, "cluster", folded and 0.45 or 1) end
            else
                seat.stack:Hide()
            end
            local bet = (not over) and state.bet[s] or 0
            seat.bet:SetShown(bet > 0)
            seat.betText:SetShown(bet > 0)
            if bet > 0 then
                seat.bet:Set(bet, deck, BET_CHIP, "row")
                seat.betText:SetText(Thousands(bet))
            end
            local cardsShown = state.shown[s] and (state.phase == "show" or (over and state.last and state.last.show))
            local codes = cardsShown and holdem.Split(state.shown[s]) or {}
            for k, card in ipairs(seat.shown) do
                local code = s ~= mine and pos ~= 0 and codes[k] or nil
                if code then
                    ShowCard(card, code, deck, (k - 1) * 0.1)
                    card:SetHalo(lit and lit[code] and winners[s] and GOLD or nil)
                else
                    card:Hide()
                    card.code = nil
                end
            end
        end
        for pos, seat in pairs(self.seats) do
            if not used[pos] then
                seat.plate:Hide()
                seat.stack:Hide()
                seat.bet:Hide()
                seat.betText:Hide()
                for _, card in ipairs(seat.shown) do card:Hide() end
                seat.turn = nil
            end
        end


        -- The board cards.
        local dealt = holdem.Split(state.board)
        for i, card in ipairs(self.community) do
            local code = dealt[i]
            if code then
                ShowCard(card, code, deck, (i - (self.boardBefore or 0) - 1) * 0.12)
                card:SetHalo(lit and lit[code] and GOLD or nil)
                card:SetDim((lit and not lit[code]) and 0.5 or 0)
            else
                card:Hide()
                card.code = nil
            end
        end
        self.outcome:SetText(over and state.last and not state.result and Outcome(state, t) or "")

        -- Your cards: from the deck while it's yours to know, or as shown.
        local myCards
        if mine and Has(state.dealt, mine) and state.hand > 0 then
            local hole = holdem.Hole(state, mine)
            myCards = hole and holdem.Split(hole)
        elseif not mine then
            local bottom
            for s = 1, state.seats do
                if map[s] == 0 then bottom = s end
            end
            if bottom and state.shown[bottom] then myCards = holdem.Split(state.shown[bottom]) end
        end
        local folded = mine and state.hand > 0 and not state.inHand[mine]
        for k, card in ipairs(self.hand) do
            local code = myCards and myCards[k]
            if code then
                ShowCard(card, code, deck, (k - 1) * 0.12)
                card:SetDim(folded and 0.5 or 0)
                card:SetHalo(mine and winners[mine] and lit and lit[code] and GOLD or nil)
                card:SetTilt(k == 1 and 0.1 or -0.08)
            else
                card:Hide()
                card.code = nil
            end
        end
        if myCards and #myCards == 2 and ns.GameOption("holdem", "handName") then
            local all = { myCards[1], myCards[2] }
            for _, c in ipairs(dealt) do all[#all + 1] = c end
            self.handName:SetText(holdem.Describe(all) or "")
            self.handName:SetAlpha(folded and 0.5 or 1)
        else
            self.handName:SetText("")
        end

        -- The pot: everything in the middle, bets in front of players included.
        local pot = self.pot
        local hand = math.max(1, state.hand)
        pot.blinds:SetText(string.format("Blinds %s / %s", Thousands(state.sb), Thousands(state.bb)))
        local street = STREETS[state.phase]
        pot.hand:SetText(state.hand > 0 and ("Hand " .. state.hand .. (street and not over and (" · " .. street) or ""))
            or "")
        local sides = {}
        if over and state.last then
            local total = 0
            for i, p in ipairs(state.last.pots) do
                total = total + p.amount
                if i > 1 then sides[#sides + 1] = Thousands(p.amount) end
            end
            pot.mainLabel:SetText("Last pot")
            pot.main:SetText(Thousands(total))
        else
            local pots = Collected(state)
            for i = 2, #pots do sides[#sides + 1] = Thousands(pots[i].amount) end
            pot.mainLabel:SetText("Pot")
            pot.main:SetText(Thousands(holdem.PotTotal(state)))
        end
        pot.sideLabel:SetText(#sides > 1 and "Side pots" or (#sides == 1 and "Side pot" or ""))
        pot.side:SetText(table.concat(sides, "  "))
        -- Left of the pot: the blinds to come in a tournament, or how you're doing in a casual game.
        if state.mode == "tourney" then
            local level = math.floor((hand - 1) / holdem.LEVEL_HANDS)
            local sb = math.floor(state.baseBlind * 2 ^ (level + 1) + 0.5)
            local left = holdem.LEVEL_HANDS - (hand - 1) % holdem.LEVEL_HANDS
            pot.infoLabel:SetText(left == 1 and "Next blinds, next hand" or ("Next blinds in " .. left .. " hands"))
            pot.info:SetText(Thousands(sb) .. " / " .. Thousands(sb * 2))
            pot.info:SetTextColor(0.9, 0.88, 0.92)
        elseif mine then
            local total = 0
            for s = 1, state.seats do total = total + (state.stacks[s] or 0) + (over and 0 or (state.put[s] or 0)) end
            local now = (state.stacks[mine] or 0) + (over and 0 or (state.put[mine] or 0))
            local net = now - math.floor(total / state.seats + 0.5)
            pot.infoLabel:SetText("This session")
            if net > 0 then
                pot.info:SetText("+" .. Thousands(net))
                pot.info:SetTextColor(0.5, 0.88, 0.55)
            elseif net < 0 then
                pot.info:SetText("−" .. Thousands(-net))
                pot.info:SetTextColor(0.95, 0.45, 0.42)
            else
                pot.info:SetText("Even")
                pot.info:SetTextColor(0.8, 0.78, 0.84)
            end
        else
            pot.infoLabel:SetText("")
            pot.info:SetText("")
        end
        self:PaintPot()

        -- Your controls.
        local myTurn = MyTurn()
        local waiting = not myTurn and mine and BETTING[state.phase] and not over and state.inHand[mine]
            and not state.allIn[mine] and not state.result
        self.fold:SetShown(myTurn)
        self.call:SetShown(myTurn)
        self.raise:SetShown(myTurn)
        local least, most
        if myTurn then
            least, most = Range()
            local toCall = holdem.ToCall(state, mine)
            local allIn = toCall > 0 and toCall >= state.stacks[mine]
            if toCall == 0 then
                self.call:SetLabel("Check")
            else
                self.call:SetLabel(allIn and "All in" or "Call", Thousands(toCall))
            end
            if least then
                if not self.raiseTo or self.raiseTo < least or self.raiseTo > most then self.raiseTo = least end
                local word = self.raiseTo == most and "All in" or (state.cur == 0 and "Bet" or "Raise to")
                self.raise:SetLabel(word, Thousands(self.raiseTo))
                self.raise:SetLive(true)
            else
                self.raiseTo = nil
                self.raise:SetLabel("Raise")
                self.raise:SetLive(false)
            end
        end
        local coachOn = myTurn and myCards and #myCards == 2 and mineCoached and allowed and true or false
        self.coachOn = coachOn
        if coachOn then
            local levels = {}
            for s = 1, state.seats do
                if s ~= mine and state.inHand[s] then levels[#levels + 1] = self.aggro[s] or 0 end
            end
            local toCall, total = holdem.ToCall(state, mine), holdem.PotTotal(state)
            local key = table.concat({ self.handKey or "", state.phase, state.board, myCards[1], myCards[2], toCall,
                total, least and 1 or 0, table.concat(levels, ",") }, ":")
            if key ~= self.coachKey then
                self.coachKey = key
                self.coachRead = nil
                self.coachJob = coach.New(myCards, dealt, levels, toCall, total, least ~= nil)
            end
        end
        self:PaintCoach()
        local sizing = myTurn and least ~= nil
        for _, button in ipairs(self.presets) do button:SetShown(sizing) end
        self.slider:SetShown(sizing)
        self.amount:SetShown(sizing)
        if sizing then
            local wasPainting = self.painting
            self.painting = true
            local value = self:SliderValue(self.raiseTo)
            self.slider:SetValue(value)
            self.slider.fill:SetWidth(math.max(1, value / SLIDER * 70))
            if not self.amount:HasFocus() then self.amount:SetText(tostring(self.raiseTo)) end
            self.painting = wasPainting
        end
        for _, check in ipairs(self.preChecks) do
            check:SetShown(waiting or false)
            check.label:SetShown(waiting or false)
            check:SetChecked(self.preAction == check.choice)
        end
        self.controls:SetShown(myTurn or waiting or false)
    end

    -- Updates -------------------------------------------------------------------

    function board:Update(state, mine, canPlay, result)
        local match = ns.match.Current()
        self.table = match and ns.tables.Get(match.tableId)
        local t = self.table
        local now = Now()
        local handKey = state.key .. ":" .. state.hand
        local first = self.state == nil or self.matchKey ~= state.key
        self.animate = not first
        local newHand = not first and handKey ~= self.handKey
        local map = Positions(state, mine)
        local over = state.phase == "deal"

        if first then
            self.flights, self.flips, self.betShown = {}, {}, {}
            for _, pile in ipairs(pilePool) do
                pile:Hide()
                pile.busy = false
            end
            for _, entry in ipairs(self.floats) do
                entry.text:Hide()
                entry.busy = false
            end
            self.floats = {}
        end
        if newHand or first or state.phase ~= self.phase then
            self.preAction = nil
        end
        if first then self:Settle() end
        if newHand or first then
            self.aggro = {}
            self.handPlayers = {}
            for _, s in ipairs(state.active) do self.handPlayers[#self.handPlayers + 1] = s end
        end
        if newHand and state.hand > 0 then
            Log("|cff8a8494— Hand " .. state.hand .. " —|r")
            self.loggedStreet = nil
        end
        self.boardBefore = (not newHand and self.boardCount) or 0
        if first then self.boardBefore = #state.board / 2 end

        -- What each player just did, floating up from their spot.
        local action = state.action
        -- The coach reads a bet or a raise as a sign of a stronger hand.
        if action and action ~= self.lastAction and not first then
            local kind = action.kind
            if kind == "allin" then Voice(t, action.seat, "charge") end
            if kind == "bet" or kind == "raise" or (kind == "allin" and (action.amount or 0) > (self.lastCur or 0)) then
                local before = self.aggro[action.seat] or 0
                self.aggro[action.seat] = before > 0 and 3 or (kind == "bet" and 1 or 2)
            end
        end
        if action and action ~= self.lastAction and not first and map[action.seat] then
            local words = DOES[action.kind]
            if words then
                local name = SeatLabel(t, action.seat)
                local verb = (name == "You" and words[1] or words[2]):format(Thousands(action.amount))
                Float(map[action.seat], name .. " " .. verb, words[3])
                -- The first move on each street says which street it is.
                local street = ""
                if action.street ~= self.loggedStreet then
                    self.loggedStreet = action.street
                    street = "|cff8a8494" .. (STREETS[action.street] or "") .. " · |r"
                end
                Log(street .. Hex(SeatColor(t, action.seat)) .. name .. "|r " .. verb)
            end
        end
        self.lastAction = action

        -- Bets swept into the pot.
        if not first then
            local swept = false
            for s = 1, state.seats do
                local before = self.betShown[s] or 0
                local after = (not over and not newHand) and state.bet[s] or 0
                if before > 0 and after < before and map[s] then
                    local x, y = BetSpot(map[s])
                    Fly(before, x, y, POT_PILE[1] + 36, POT_PILE[2] - 12, 0, "in")
                    swept = true
                end
            end
            -- The winnings go out to the winners once the last bets are in.
            if over and state.last and self.settled ~= handKey then
                local delay = swept and FLIGHT + 0.2 or 0.15
                local pots = state.last.pots
                local totals, won, order, hands = {}, {}, {}, {}
                for i, p in ipairs(pots) do
                    local share = math.floor(p.amount / #p.winners)
                    for _, s in ipairs(p.winners) do
                        local pos = map[s]
                        if pos then
                            local x, y
                            if s == mine then
                                x, y = PLATES[0][1], PLATES[0][2] - 24
                            else
                                x, y = ClusterSpot(pos)
                            end
                            Fly(share, POT_PILE[1] + 36, POT_PILE[2] - 12, x, y, delay, "out", POT_CHIP)
                            if not totals[s] then
                                order[#order + 1] = s
                                totals[s], won[s], hands[s] = 0, {}, p.name
                            end
                            totals[s] = totals[s] + share
                            won[s][#won[s] + 1] = i
                        end
                    end
                end
                -- One line per winner, however many pots they took; the pots get
                -- named only when they went to different players.
                for _, s in ipairs(order) do
                    local name = SeatLabel(t, s)
                    local line = name .. (name == "You" and " win " or " wins ") .. Thousands(totals[s])
                    Float(map[s], line, GOLD, true, delay)
                    local which = ""
                    if #won[s] < #pots then
                        local main = won[s][1] == 1
                        local sides = #won[s] - (main and 1 or 0)
                        local side = sides > 1 and "side pots" or "side pot"
                        which = " (" .. (main and (sides > 0 and ("main and " .. side) or "main pot") or side) .. ")"
                    end
                    local with = state.last.show and hands[s] and (" with " .. hands[s]:gsub("^%u", string.lower)) or ""
                    Log(Hex(GOLD) .. line .. which .. with .. "|r")
                end
                -- One voice per hand: the champion's cheer, a knocked-out
                -- player's sigh, the winner's thanks after a showdown, or a
                -- laugh or a raspberry for a pot stolen with a bet. A pot of
                -- only the blinds goes by quietly.
                if not first then
                    local champion = state.result and state.result.winner
                    local busted
                    for _, s in ipairs(self.handPlayers or {}) do
                        if s ~= champion and (state.stacks[s] or 0) == 0 and not busted then busted = s end
                    end
                    if champion then
                        Voice(t, champion, "cheer", true)
                    elseif busted then
                        Voice(t, busted, "sigh", true)
                    elseif order[1] and state.last.show then
                        Voice(t, order[1], "thank", true)
                    elseif order[1] and next(self.aggro) ~= nil then
                        Voice(t, order[1], "steal", true)
                    end
                end
            end
        end
        if over and state.last then self.settled = handKey end
        for s = 1, state.seats do
            self.betShown[s] = (not over) and state.bet[s] or 0
        end

        -- Pre-actions answer for you a moment after your turn comes round.
        local myTurn = canPlay and mine and BETTING[state.phase] and state.deal == 0 and state.turn == mine
        local turnKey = myTurn and (handKey .. ":" .. state.phase .. ":" .. state.cur) or nil
        if turnKey ~= self.turnKey then
            self.raiseTo = nil
            if turnKey and self.preAction then self.preAt = now + 0.35 end
        end
        self.turnKey = turnKey

        self.state, self.mine, self.canPlay, self.result = state, mine, canPlay, result
        self.handKey, self.matchKey, self.phase = handKey, state.key, state.phase
        self.boardCount = #state.board / 2
        self.lastCur = state.cur
        self:Paint()
        self:PaintLog()
        self.animate = true
    end

    parts.OnRepaint(function()
        board:Paint()
        board:PaintLog()
    end)
    return board
end
