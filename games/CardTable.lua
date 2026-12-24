local _, ns = ...
local style, parts, cards, kit, T = ns.style, ns.parts, ns.cards, ns.tablekit, ns.tables

-- The four-seat card table Spades, Hearts and 31 share: the room and felt,
-- a nameplate for each seat, your hand along the bottom, the trick in the
-- middle, the score lower left and the log top left. Each game adds its own
-- controls and decides what goes on the plates.
local cardtable = {}
ns.cardtable = cardtable

local WIDTH, HEIGHT = 900, 612
local CX, CY = WIDTH / 2, 250
local TABLE_W, TABLE_H = 600, 400
local PLATE_W, PLATE_H = 150, 44
local HAND_CARD, HAND_GAP, HAND_X, HAND_Y, LIFT = 72, 35, CX, 558, 8
local TRICK_CARD = 84
local BACK_W, BACK_H = 24, 34
local SLIDE, HOLD, SWEEP = 0.2, 1.2, 0.35
local GOLD = kit.GOLD

-- Position 0 is you, at the bottom; then left, top and right, the way play
-- goes round. The side plates sit level at the table's widest point, just
-- clear of the rim.
local PLATES = { [0] = { CX, 472 }, { 76, CY }, { CX, 30 }, { WIDTH - 76, CY } }
local SPOTS = { [0] = { CX, CY + 72 }, { CX - 102, CY }, { CX, CY - 72 }, { CX + 102, CY } }
local LOG = { 10, 204, 4, 16 }
local BROKEN = {
    heart = { { 1, 0.42, 0.55 }, "Hearts are broken", "You can lead hearts now." },
    spade = { { 0.9, 0.9, 0.96 }, "Spades are broken", "You can lead spades now." },
}

cardtable.WIDTH, cardtable.HEIGHT, cardtable.CX, cardtable.CY = WIDTH, HEIGHT, CX, CY
cardtable.PLATES, cardtable.PLATE_W, cardtable.PLATE_H = PLATES, PLATE_W, PLATE_H
cardtable.SLIDE, cardtable.HOLD = SLIDE, HOLD
cardtable.RED = { 0.95, 0.42, 0.36 }
cardtable.GREEN = { 0.55, 0.9, 0.6 }
cardtable.MUTED = { 0.8, 0.78, 0.85 }

-- The room comes first; the table and the deck match it unless picked.
function cardtable.Options(room)
    return {
        { key = "room", label = "Room", default = room, choices = cards.RoomChoices() },
        { key = "table", label = "Table", default = "room", choices = cards.TableChoices() },
        { key = "deck", label = "Card deck", default = "room", choices = cards.DeckChoices(true) },
        { key = "actions", label = "Show Floating Combat Text", default = true },
        { key = "voices", label = "Character voices", default = true },
        { key = "chatter", label = "Jester chatter at practice", default = true },
    }
end

function cardtable.SeatLabel(t, state, seat, plain)
    local name = t and t.seats[seat]
    if state and state.jester[seat] then return T.BotName(t, seat) end
    if not name then return "Seat " .. seat end
    if T.IsBot(name) then return T.BotName(t, seat) end
    if ns.IsMe(name) and not plain then return "You" end
    return ns.FirstName(name)
end

-- Seat to position: yours at the bottom, the rest round to your left.
function cardtable.Positions(mine)
    local base, map = mine or 1, {}
    for seat = 1, 4 do map[seat] = (seat - base) % 4 end
    return map
end

function cardtable.Hex(color)
    return string.format("|cff%02x%02x%02x", math.floor(color[1] * 255 + 0.5), math.floor(color[2] * 255 + 0.5),
        math.floor(color[3] * 255 + 0.5))
end

function cardtable.Named(t, state, seat)
    return cardtable.Hex(kit.SeatColor(t, seat, state.jester[seat])) .. cardtable.SeatLabel(t, state, seat) .. "|r"
end

local RANKS = { T = "10", J = "J", Q = "Q", K = "K", A = "A" }

-- A card in a line of text: its rank and a little suit, red or white.
function cardtable.CardText(card)
    if card == "BJ" then return "Big Joker" end
    if card == "LJ" then return "Little Joker" end
    local suit = card:sub(2, 2)
    local tint = (suit == "h" or suit == "d") and "230:80:80" or "236:232:226"
    return (RANKS[card:sub(1, 1)] or card:sub(1, 1)) .. "|T" .. style.Icon("suit-" .. suit)
        .. ":11:11:0:0:64:64:0:64:0:64:" .. tint .. "|t"
end

function cardtable.SuitText(suit, size)
    local tint = (suit == "h" or suit == "d") and "230:80:80" or "236:232:226"
    size = size or 11
    return "|T" .. style.Icon("suit-" .. suit) .. ":" .. size .. ":" .. size .. ":0:0:64:64:0:64:0:64:" .. tint .. "|t"
end

-- options:
--   backs     the others' plates show a card back with how many they hold
--   hand      how many cards your hand can hold (13)
--   trick     a trick of four in the middle
--   score     { width, columns = { { "Hand", right edge }, ... } } for the panel lower left
function cardtable.New(parent, game, options)
    local gameId = game.id
    local board = CreateFrame("Frame", nil, parent)
    board:SetSize(WIDTH, HEIGHT)
    board.width, board.height = WIDTH, HEIGHT
    style.Panel(board, 0.7)

    local At, Layer = kit.Placing(board)
    board.At, board.Layer = At, Layer
    local Text, Panel = kit.Text, kit.Panel

    board.room = cards.Room(board, WIDTH - 2, HEIGHT - 2)
    board.room:SetPoint("CENTER")
    board.room:SetFrameLevel(board:GetFrameLevel())
    board.felt = cards.Table(board, TABLE_W, TABLE_H)
    At(board.felt, CX, CY)
    -- Light from under the table instead of the room's wall lamps.
    board.room:Focus({ lamps = false, oval = { CX - 1, CY - 1, TABLE_W + 300, TABLE_H + 300, 0.35, "room-oval-cards" } })
    local trickLayer, plateLayer, handLayer, flyLayer = Layer(4), Layer(6), Layer(7), Layer(10)
    board.trickLayer, board.plateLayer, board.handLayer, board.flyLayer = trickLayer, plateLayer, handLayer, flyLayer

    -- A flash of light across the felt for a big moment.
    board.flash = trickLayer:CreateTexture(nil, "BACKGROUND")
    parts.Art(board.flash, style.MEDIA .. "cards\\room-glow")
    board.flash:SetBlendMode("ADD")
    board.flash:SetSize(TABLE_W * 0.8, TABLE_H * 0.8)
    At(board.flash, CX, CY)
    board.flash:Hide()

    board.trick = {}
    if options.trick then
        for pos = 0, 3 do
            local card = cards.New(trickLayer, TRICK_CARD)
            card:SetFrameLevel(trickLayer:GetFrameLevel() + pos + 1)
            At(card, SPOTS[pos][1], SPOTS[pos][2])
            board.trick[pos] = card
        end
    end

    board.seats = {}
    for pos = 0, 3 do
        local seat = { pos = pos }
        local plate = kit.Plate(plateLayer, PLATE_W, PLATE_H)
        At(plate, PLATES[pos][1], PLATES[pos][2])
        plate.name:SetWidth(PLATE_W - 84)
        plate.detail:SetWidth(PLATE_W - 80)
        seat.plate = plate
        if pos ~= 0 and options.backs then
            plate.back = plate.top:CreateTexture(nil, "ARTWORK", nil, 1)
            plate.back:SetSize(BACK_W, BACK_H)
            plate.back:SetPoint("RIGHT", plate, "RIGHT", -10, 0)
            plate.back:SetTexCoord(unpack(cards.BACK_COORDS))
            plate.back:SetVertexColor(0.62, 0.62, 0.62, 1)
            plate.count = Text(plate.top, 14, true, { 1, 0.98, 0.94 })
            plate.count:SetPoint("CENTER", plate.back, "CENTER", 0, 0)
        end
        board.seats[pos] = seat
    end

    -- Once hearts or spades are broken, a cracked suit sits in your own plate,
    -- where the other plates show how many cards they hold.
    local own = board.seats[0].plate
    board.broken = CreateFrame("Frame", nil, own.top)
    board.broken:SetSize(22, 22)
    board.broken:SetPoint("CENTER", own, "RIGHT", -22, 0)
    board.broken.icon = board.broken:CreateTexture(nil, "OVERLAY")
    board.broken.icon:SetAllPoints()
    board.broken:EnableMouse(true)
    board.broken:SetScript("OnEnter", function(self) ns.ui.Tip(self, self.title, self.text) end)
    board.broken:SetScript("OnLeave", function() GameTooltip:Hide() end)
    board.broken:Hide()

    function board:ShowBroken(suit)
        local look = BROKEN[suit]
        self.broken:SetShown(look ~= nil)
        if look then
            parts.Art(self.broken.icon, style.Icon(suit .. "-broken"))
            self.broken.icon:SetVertexColor(look[1][1], look[1][2], look[1][3], 1)
            self.broken.title, self.broken.text = look[2], look[3]
        end
    end

    -- How many cards a player still holds: one card back with the number on it.
    function board:Held(plate, count, deck)
        plate.back:SetShown(count > 0)
        plate.count:SetShown(count > 0)
        if count > 0 then
            if plate.backDeck ~= deck then
                plate.backDeck = deck
                parts.Art(plate.back, style.MEDIA .. "cards\\back-" .. deck)
                plate.back:SetTexCoord(unpack(cards.BACK_COORDS))
            end
            plate.count:SetText(tostring(count))
        end
    end

    -- Your hand, along the bottom: cards you can play rise under the mouse.
    board.hand = {}
    for k = 1, options.hand or 13 do
        local card = cards.New(handLayer, HAND_CARD)
        card:SetFrameLevel(handLayer:GetFrameLevel() + k)
        card:EnableMouse(true)
        card:SetScript("OnEnter", function(self)
            self.hover = true
            board:PlaceHand()
        end)
        card:SetScript("OnLeave", function(self)
            self.hover = false
            board:PlaceHand()
        end)
        card:SetScript("OnMouseUp", function(self)
            if board.CardClicked then board:CardClicked(self) end
        end)
        board.hand[k] = card
    end
    board.handGap, board.handY, board.handLift = HAND_GAP, HAND_Y, LIFT

    -- The score, lower left: a row a player or a side, the columns the game asks for.
    local panel = options.score
    if panel then
        local width = panel.width
        local score = CreateFrame("Frame", nil, plateLayer)
        score:SetSize(width, 120)
        At(score, 12, 488, "TOPLEFT")
        Panel(score, 12)
        score.title = Text(score, 11, false, { 0.8, 0.78, 0.85 })
        cards.CapTop(score.title, "TOPLEFT", 12, 10)
        score.heads = {}
        for i, head in ipairs(panel.columns) do
            local text = Text(score, 9, false, { 0.6, 0.58, 0.66 })
            cards.CapTop(text, "TOPRIGHT", head[2] - width, 25)
            text:SetText(head[1])
            score.heads[i] = text
        end
        score.rule = score:CreateTexture(nil, "ARTWORK")
        score.rule:SetPoint("TOPLEFT", 10, -37)
        score.rule:SetPoint("TOPRIGHT", -10, -37)
        score.rule:SetHeight(1)
        score.rule:SetColorTexture(kit.EDGE[1], kit.EDGE[2], kit.EDGE[3], 1)
        score.rows = {}
        local looks = panel.looks or {}
        for i = 1, 4 do
            local row = { cells = {} }
            local y = 43 + (i - 1) * 19
            row.name = Text(score, 12, false)
            cards.CapTop(row.name, "TOPLEFT", 12, y)
            row.name:SetWidth(54)
            row.name:SetJustifyH("LEFT")
            row.name:SetWordWrap(false)
            for c, head in ipairs(panel.columns) do
                local look = looks[c] or { 12, false, GOLD, 0 }
                local cell = Text(score, look[1], look[2], look[3])
                cards.CapTop(cell, "TOPRIGHT", head[2] - width, y + look[4])
                row.cells[c] = cell
            end
            score.rows[i] = row
        end
        board.score = score

        function board:ScoreRows(count, title)
            score:SetHeight(44 + count * 19)
            score.title:SetText(title)
            for i, row in ipairs(score.rows) do
                local shown = i <= count
                row.name:SetShown(shown)
                for _, cell in ipairs(row.cells) do cell:SetShown(shown) end
            end
        end
    end

    -- The last few things that happened, top left, straight on the room as in Hold'em.
    local log = CreateFrame("Frame", nil, plateLayer)
    log:SetSize(LOG[2], LOG[3] * LOG[4] + 14)
    log.lines = {}
    for i = 1, LOG[3] do
        local line = kit.LogLines(log, 11, { 0.9, 0.88, 0.92 })
        line:SetPoint("TOPLEFT", 10, -7 - (i - 1) * LOG[4])
        line:SetWidth(LOG[2] - 16)
        log.lines[i] = line
    end
    log.history = {}
    log:Hide()
    board.log = log

    -- The score takes the room's lower left corner, just above the chat, when
    -- the room reaches far enough past the table for it; otherwise it sits
    -- beside your hand. below: how far the room shows under the board. The log
    -- goes to the top left corner the same way.
    local reachAt = panel and (panel.width + 24) or 208
    function board:Reach(left, below, top)
        if left >= reachAt then
            if self.score then At(self.score, 12 - left, HEIGHT + below - 12, "BOTTOMLEFT") end
            At(self.log, 12 - left, 12 - (top or 0), "TOPLEFT")
        else
            if self.score then At(self.score, 12, 488, "TOPLEFT") end
            At(self.log, LOG[1], LOG[1], "TOPLEFT")
        end
    end
    board:Reach(0, 0, 0)

    board.floatKit = kit.Floats(flyLayer, board)
    board.slides = {}
    board.speaker = ns.voices.Speaker(gameId)

    local function Now()
        return GetTime()
    end

    function board:Float(pos, text, color, big, delay)
        if not ns.GameOption(gameId, "actions") then return end
        local x, y = PLATES[pos][1], PLATES[pos][2] - PLATE_H / 2 - 12
        if pos == 2 then y = PLATES[pos][2] + PLATE_H / 2 + 22 end
        if pos == 0 then x, y = HAND_X, HAND_Y - 70 end
        self.floatKit:Add(pos, text, color, big, x, y, Now() + (delay or 0))
    end

    function board:Say(seat, voice, pause)
        local state = self.state
        if self.table and state then self.speaker:Say(self.table, seat, voice, pause, state.jester[seat]) end
    end

    function board:PaintLog()
        local history = self.log.history
        kit.PaintLog(self.log, history, LOG[2] - 16)
        self.log:SetShown(#history > 0)
    end

    function board:Log(text)
        local history = self.log.history
        history[#history + 1] = text
        while #history > LOG[3] do table.remove(history, 1) end
        self:PaintLog()
    end

    -- Where a card leaves from: your hand, or the player's plate.
    function board:Origin(pos, code)
        if pos == 0 then
            for _, card in ipairs(self.hand) do
                if card.code == code and card.x then return card.x, card.y end
            end
            return HAND_X, HAND_Y
        end
        return PLATES[pos][1], PLATES[pos][2]
    end

    function board:Slide(card, x0, y0, x1, y1, delay, duration, fade)
        self.slides[card] = { x0 = x0, y0 = y0, x1 = x1, y1 = y1, start = Now() + (delay or 0),
            duration = duration or SLIDE, fade = fade }
        At(card, x0, y0)
        card:SetAlpha(1)
    end

    function board:PlaceHand()
        local count = 0
        for _, card in ipairs(self.hand) do
            if card:IsShown() then count = count + 1 end
        end
        local span = (count - 1) * self.handGap
        local k = 0
        for _, card in ipairs(self.hand) do
            if card:IsShown() then
                k = k + 1
                local lift = (card.live and card.hover) and self.handLift or (card.live and 3 or 0)
                if card.picked then lift = 14 end
                card.x, card.y = HAND_X - span / 2 + (k - 1) * self.handGap, self.handY - lift
                At(card, card.x, card.y)
            end
        end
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
        for card, slide in pairs(self.slides) do
            local t = (now - slide.start) / slide.duration
            if t >= 1 then
                self.slides[card] = nil
                if slide.fade then
                    card:Hide()
                    card:SetAlpha(1)
                else
                    At(card, slide.x1, slide.y1)
                end
            elseif t >= 0 then
                local e = cards.Ease(t)
                At(card, slide.x0 + (slide.x1 - slide.x0) * e, slide.y0 + (slide.y1 - slide.y0) * e)
                if slide.fade then card:SetAlpha(1 - t * 0.8) end
            end
        end
        if self.flashAt then
            local t = (now - self.flashAt) / 0.9
            if t >= 1 then
                self.flashAt = nil
                self.flash:Hide()
            else
                self.flash:SetAlpha(t < 0.15 and t / 0.15 * 0.8 or 0.8 * (1 - (t - 0.15) / 0.85))
            end
        end
        if self.sweepAt and now >= self.sweepAt then
            self.sweepAt = nil
            self:Sweep()
        end
        self.floatKit:Step(now, elapsed)
        local pulse = 0.55 + 0.45 * math.abs(math.sin(now * 3))
        local start, limit
        if game.TurnClock then start, limit = game.TurnClock() end
        for _, seat in pairs(self.seats) do
            if seat.turn then seat.plate.turn:SetAlpha(pulse) end
            seat.plate:SetClock(seat.turn and start and math.max(0, limit - (now - start)) or nil, limit)
        end
    end)

    -- A big moment: a flash over the felt, words, a chime and a shout.
    function board:Moment(seat, words, sound, voice)
        local _, look = cards.Chosen(gameId)
        local trim = cards.Deck(look).trim
        self.flash:SetVertexColor(trim[1], trim[2], trim[3], 1)
        self.flash:SetAlpha(0)
        self.flash:Show()
        self.flashAt = Now()
        if ns.GameOption(gameId, "actions") then
            self.floatKit:Add("moment", words, GOLD, true, CX, CY - 8, Now() + SLIDE)
        end
        if sound then ns.GameSound(sound) end
        if seat and voice then self:Say(seat, voice, false) end
    end

    -- A finished trick goes to whoever took it.
    function board:Sweep()
        local winner = self.sweepTo
        if not winner then return end
        local x, y = PLATES[winner][1], PLATES[winner][2]
        for pos, card in pairs(self.trick) do
            if card:IsShown() then self:Slide(card, SPOTS[pos][1], SPOTS[pos][2], x, y, 0, SWEEP, true) end
        end
        self.sweepTo = nil
        self.showing = nil
    end

    -- The trick in the middle; the last one stays a moment before it goes.
    function board:PaintTrick(trick, map, deck)
        if #trick > 0 then
            self.sweepAt, self.sweepTo, self.showing = nil, nil, nil
            local shown = {}
            for _, play in ipairs(trick) do
                local pos = map[play.seat]
                shown[pos] = true
                local card = self.trick[pos]
                if card.code ~= play.card or card.deckKey ~= deck or not card:IsShown() then
                    card:SetCard(play.card, deck)
                    if not self.slides[card] then At(card, SPOTS[pos][1], SPOTS[pos][2]) end
                end
                card:SetHalo(nil)
            end
            for pos, card in pairs(self.trick) do
                if not shown[pos] then
                    card:Hide()
                    self.slides[card] = nil
                end
            end
        elseif not self.showing then
            for _, card in pairs(self.trick) do
                if not self.slides[card] then card:Hide() end
            end
        end
    end

    -- A card played: it slides in from its player, and the fourth card holds
    -- the trick a moment, the winner's card ringed, before it's swept away.
    function board:CardPlayed(pos, card, took, lastTrick, map, deck)
        local shown = self.trick[pos]
        shown:SetCard(card, deck)
        shown:SetHalo(nil)
        local x0, y0 = self:Origin(pos, card)
        self:Slide(shown, x0, y0, SPOTS[pos][1], SPOTS[pos][2])
        if took then
            self.showing = true
            for _, play in ipairs(lastTrick) do
                local other = self.trick[map[play.seat]]
                if other ~= shown then
                    other:SetCard(play.card, deck)
                    At(other, SPOTS[map[play.seat]][1], SPOTS[map[play.seat]][2])
                end
                other:SetHalo(play.seat == took and GOLD or nil)
            end
            self.sweepTo = map[took]
            self.sweepAt = GetTime() + SLIDE + HOLD
        end
    end

    -- Opening a new game: nothing left over from the last one.
    function board:Fresh()
        self.slides, self.sweepAt, self.sweepTo, self.showing = {}, nil, nil, nil
        self.floatKit:Clear()
        for _, card in pairs(self.trick) do card:Hide() end
        self.log.history = {}
        self:PaintLog()
        self:Settle()
    end

    -- The crown marks the dealer, as in Hold'em, until the game ends.
    function board:Dealer(plate, state, seat)
        plate.crown:SetShown(state.hand > 0 and state.dealer == seat and not state.result or false)
    end

    -- Picks up the table for this match; a new game clears the board first.
    function board:Bind(state)
        local match = ns.match.Current()
        self.table = match and T.Get(match.tableId)
        local first = self.state == nil or self.matchKey ~= state.key
        if first then self:Fresh() end
        return first
    end

    parts.OnRepaint(function() board:Paint() end)
    return board
end
