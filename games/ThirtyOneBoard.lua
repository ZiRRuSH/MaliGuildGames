local _, ns = ...
local cards, kit, ct = ns.cards, ns.tablekit, ns.cardtable
local thirtyone = ns.games.thirtyone

local CX, CY = ct.CX, ct.CY
local PLATES, PLATE_H = ct.PLATES, ct.PLATE_H
local GOLD, RED, MUTED = kit.GOLD, ct.RED, ct.MUTED
local CARD, CARD_GAP, HAND_Y = 70, 76, 561
local PILE_CARD, SHOW_CARD, SHOW_GAP = 86, 44, 48
local DECK_X, PILE_X, MIDDLE_Y = CX - 64, CX + 64, CY + 6
local POT_Y, CHIP, PIP = CY - 66, 22, 16

thirtyone.options = ct.Options("cardroom")

local SeatLabel, Positions, Named, CardText = ct.SeatLabel, ct.Positions, ct.Named, ct.CardText

local function TotalLine(state, hand)
    local total, suit = thirtyone.Total(state, hand)
    if total == 30.5 or not suit then return thirtyone.TotalText(total) end
    return total .. " " .. ct.SuitText(suit)
end

function thirtyone.Status(state, mine, t)
    if state.result then return nil end
    if state.phase == "deal" then return state.last and "Next round in a moment." or "Shuffling up." end
    if state.phase == "show" then return "Showing hands." end
    local actor = state.turn
    if actor == mine then
        if state.phase == "discard" then return "Throw one card onto the pile." end
        if state.knocker then
            return "Your last turn: " .. SeatLabel(t, state, state.knocker) .. " knocked. Take from the deck or the pile."
        end
        if state.turns >= #thirtyone.InSeats(state) then
            return "Your turn. Take from the deck or the pile, or knock."
        end
        return "Your turn. Take from the deck or the pile."
    end
    local knocked = state.knocker and (" " .. SeatLabel(t, state, state.knocker) .. " knocked.") or ""
    return SeatLabel(t, state, actor) .. " is thinking..." .. knocked
end

function thirtyone.Board(parent)
    local board = ct.New(parent, thirtyone, { hand = 0 })
    local At, Layer = board.At, board.Layer
    local Text = kit.Text
    local middle, handLayer, flyLayer = Layer(5), board.handLayer, board.flyLayer

    -- The deck and the pile, in the middle; both glow when you can take from them.
    board.deck = {}
    for k = 3, 1, -1 do
        local back = cards.New(middle, PILE_CARD)
        At(back, DECK_X - k * 1.5, MIDDLE_Y - k * 1.5)
        board.deck[#board.deck + 1] = back
    end
    local top = board.deck[#board.deck]
    top:EnableMouse(true)
    top:SetScript("OnMouseUp", function()
        if board.drawing and board.canDeck then ns.match.Play("k") end
    end)
    board.under = cards.New(middle, PILE_CARD)
    At(board.under, PILE_X + 4, MIDDLE_Y - 4)
    board.pile = cards.New(middle, PILE_CARD)
    board.pile:SetFrameLevel(board.under:GetFrameLevel() + 1)
    At(board.pile, PILE_X, MIDDLE_Y)
    board.pile:EnableMouse(true)
    board.pile:SetScript("OnMouseUp", function()
        if board.drawing then ns.match.Play("u") end
    end)
    board.deckLabel = Text(middle, 11, false, { 0.86, 0.84, 0.9 })
    At(board.deckLabel, DECK_X - 2, MIDDLE_Y + 70)
    board.pileLabel = Text(middle, 11, false, { 0.86, 0.84, 0.9 })
    At(board.pileLabel, PILE_X, MIDDLE_Y + 70)
    board.pileLabel:SetText("Pile")

    -- The pot: a chip for every life lost, at the top of the felt.
    board.pot = {}
    board.potText = Text(middle, 13, true, GOLD)
    At(board.potText, CX, POT_Y - 26)

    -- Lives: a row of chips on each plate, the lost ones dark.
    for pos = 0, 3 do
        local plate = board.seats[pos].plate
        plate.pips = {}
        for k = 1, 4 do plate.pips[k] = cards.Pile(plate.top) end
        plate.cards = {}
        for k = 1, 3 do
            local card = cards.New(board.trickLayer, SHOW_CARD)
            card:SetFrameLevel(board.trickLayer:GetFrameLevel() + 5 + pos * 3 + k)
            card:Hide()
            plate.cards[k] = card
        end
    end

    -- Your cards: three, four while you choose one to throw.
    board.mine = {}
    for k = 1, 4 do
        local card = cards.New(handLayer, CARD)
        card:SetFrameLevel(handLayer:GetFrameLevel() + k)
        card:EnableMouse(true)
        card:SetScript("OnEnter", function(self)
            self.hover = true
            board:PlaceMine()
        end)
        card:SetScript("OnLeave", function(self)
            self.hover = false
            board:PlaceMine()
        end)
        card:SetScript("OnMouseUp", function(self)
            if self.live and self.code and board.state then
                local move = thirtyone.DiscardMove(board.state, board.seat, self.code)
                if move then ns.match.Play(move) end
            end
        end)
        card:Hide()
        board.mine[k] = card
    end

    function board:PlaceMine()
        local shown = {}
        for _, card in ipairs(self.mine) do
            if card:IsShown() then shown[#shown + 1] = card end
        end
        for k, card in ipairs(shown) do
            local lift = card.live and (card.hover and 8 or 3) or 0
            card.x, card.y = CX + (k - (#shown + 1) / 2) * CARD_GAP, HAND_Y - lift
            At(card, card.x, card.y)
        end
    end

    board.knock = kit.Button(flyLayer, "Knock", 104, 34, { 0.55, 0.38, 0.1 }, 15)
    At(board.knock, CX + 190, PLATES[0][2] + 2)
    board.knock:SetScript("OnClick", function() ns.match.Play("n") end)
    board.knock:Hide()

    -- A chip on its way into the pot, or the pot on its way to the winner.
    board.flying = {}
    local function Fly(index, x0, y0, x1, y1, delay)
        local chip = board.flying[index]
        if not chip then
            chip = cards.Pile(flyLayer)
            board.flying[index] = chip
        end
        chip:Set(1, cards.ChosenDeck("thirtyone"), CHIP, "row")
        chip:Show()
        board:Slide(chip, x0, y0, x1, y1, delay, 0.5, true)
    end

    function board:PaintPot(state, deck)
        local count = state.result and 0 or state.pot
        for k = 1, math.max(count, #self.pot) do
            local chip = self.pot[k]
            if not chip then
                chip = cards.Pile(middle)
                self.pot[k] = chip
            end
            if k <= count then
                local row, col = math.floor((k - 1) / 8), (k - 1) % 8 + 1
                local across = math.min(count - row * 8, 8)
                At(chip, CX + (col - (across + 1) / 2) * 25 - 6 + row * 12, POT_Y - row * 7)
                chip:Set(1, deck, CHIP, "row")
                chip:Show()
            else
                chip:Hide()
            end
        end
        self.potText:SetText(count > 0 and ("Pot " .. count) or "")
    end

    -- The hands shown at the end of a round, side by side under each player's plate.
    function board:PaintShown(state, map, deck)
        local hands = state.stock and thirtyone.Replay(state) or {}
        local showing = state.phase == "show" or (state.phase == "deal" and state.last ~= nil)
        for seat = 1, 4 do
            local pos = map[seat]
            local plate = self.seats[pos].plate
            local hand = showing and pos ~= 0 and hands[seat] or nil
            for k, card in ipairs(plate.cards) do
                local code = hand and hand[k]
                if code then
                    if card.code ~= code or card.deckKey ~= deck or not card:IsShown() then card:SetCard(code, deck) end
                    card.code = code
                    local lost = state.last and state.last.lost and state.last.lost[seat]
                    card:SetDim(lost and 0.35 or 0)
                    At(card, PLATES[pos][1] + (k - 2) * SHOW_GAP, PLATES[pos][2] + PLATE_H / 2 + 6 + SHOW_CARD * 0.7)
                    card:Show()
                else
                    card:Hide()
                    card.code = nil
                end
            end
        end
    end

    function board:Paint()
        local state = self.state
        if not state then return end
        local t = self.table
        local deck = kit.Dress(self, "thirtyone")
        local mine = self.seat
        local map = Positions(mine)
        local actor = thirtyone.Actor(state)
        local playing = state.hand > 0 and state.phase ~= "deal"
        local totals = state.last and state.last.totals or {}
        local settled = state.phase == "deal" and state.last

        for seat = 1, 4 do
            local pos = map[seat]
            local plate = self.seats[pos].plate
            plate:SetShown(not thirtyone.Empty(state, seat))
            plate:Fresh(state.phase)
            plate:SetPlayer(SeatLabel(t, state, seat, true), kit.SeatColor(t, seat, state.jester[seat]))
            local detail, tint = "", GOLD
            if state.out[seat] then
                detail, tint = "Out", MUTED
            elseif settled and totals[seat] then
                detail = thirtyone.TotalText(totals[seat])
                tint = state.last.lost[seat] and RED or GOLD
            elseif seat == mine and playing then
                local hand = thirtyone.Hand(state, seat)
                if hand and #hand == 3 then detail = TotalLine(state, hand) end
            end
            plate.detail:SetText(detail)
            plate.detail:SetTextColor(tint[1], tint[2], tint[3])
            plate:SetAlpha(state.out[seat] and 0.55 or 1)
            if state.knocker == seat and playing then
                plate:SetTag("Knocked", { 0.55, 0.38, 0.1 })
                plate.tag:ClearAllPoints()
                plate.tag:SetPoint("BOTTOMRIGHT", plate, "TOPRIGHT", -8, -8)
            else
                plate:SetTag(nil)
            end
            local step = state.lives > 3 and 15 or 17
            for k, pip in ipairs(plate.pips) do
                pip:SetShown(k <= state.lives)
                if k <= state.lives then
                    pip:ClearAllPoints()
                    pip:SetPoint("BOTTOMRIGHT", plate, "BOTTOMRIGHT", -14 - (state.lives - k) * step, 12)
                    pip:Set(1, deck, PIP, "row", k <= state.chips[seat] and 1 or 0.22)
                end
            end
            self:Dealer(plate, state, seat)
            local turn = actor == seat and not state.result and (state.phase == "turn" or state.phase == "discard")
            plate.turn:SetShown(turn)
            self.seats[pos].turn = turn
            self.seats[pos].seatIndex = seat
        end

        -- The middle: the deck, the pile, the pot.
        local stock = playing and thirtyone.StockLeft(state) or 0
        local pile = playing and thirtyone.Pile(state) or {}
        local myTurn = self.canPlay and mine and actor == mine
        self.drawing = myTurn and state.phase == "turn" and true or false
        self.canDeck = stock > 0
        for k, back in ipairs(self.deck) do
            local shown = stock >= #self.deck - k + 1
            if shown and (back.deckKey ~= deck or back.code ~= nil or not back:IsShown()) then back:SetCard(nil, deck) end
            back.code = nil
            back:SetShown(shown)
            back:SetHalo(nil)
        end
        if self.drawing and stock > 0 then self.deck[#self.deck]:SetHalo(GOLD) end
        self.deckLabel:SetText(playing and ("Deck · " .. stock) or "")
        local topCard, underCard = pile[#pile], pile[#pile - 1]
        for _, entry in ipairs({ { self.pile, topCard }, { self.under, underCard } }) do
            local card, code = entry[1], entry[2]
            if code then
                if card.code ~= code or card.deckKey ~= deck or not card:IsShown() then card:SetCard(code, deck) end
                card.code = code
                card:Show()
            else
                card:Hide()
                card.code = nil
            end
        end
        self.pile:SetHalo(self.drawing and topCard and GOLD or nil)
        self.pileLabel:SetShown(playing)
        self:PaintPot(state, deck)

        -- Your cards; at the end of a round, the hand you finished with.
        local hand = mine and playing and not state.out[mine] and thirtyone.Hand(state, mine) or {}
        if mine and settled and state.stock then hand = thirtyone.Replay(state)[mine] or {} end
        local discarding = myTurn and state.phase == "discard"
        local steps = thirtyone.Steps(state)
        local took = discarding and steps[#steps] and steps[#steps].kind == "u" and steps[#steps].card or nil
        for k, card in ipairs(self.mine) do
            local code = hand[k]
            if code then
                if card.code ~= code or card.deckKey ~= deck or not card:IsShown() then card:SetCard(code, deck) end
                card.code = code
                card.live = discarding and code ~= took or false
                card:SetDim(discarding and code == took and 0.45 or 0)
                card:Show()
            else
                card:Hide()
                card.code, card.live, card.hover = nil, false, false
            end
        end
        self:PlaceMine()

        self.knock:SetShown(self.drawing and state.knocker == nil)
        if self.drawing then self.knock:SetLive(thirtyone.Legal(state, mine, "n")) end
        self:PaintShown(state, map, deck)
    end

    function board:Update(state, mine, canPlay, result)
        local first = self:Bind(state)
        local t = self.table
        local map = Positions(mine)
        self.state = state

        local action = state.action
        if action and action ~= self.lastAction and not first then
            local pos = action.seat and map[action.seat]
            local who = action.seat and Named(t, state, action.seat)
            local you = action.seat == mine
            if action.kind == "pile" then
                self:Log(who .. " took " .. CardText(action.card) .. " from the pile")
            elseif action.kind == "deck" then
                self:Log(who .. " drew from the deck")
            elseif action.kind == "knock" and pos then
                self:Log(who .. " knocked")
                self:Moment(action.seat, "KNOCK KNOCK", "broken", "charge")
                ns.chatter.Moment(t, "knock", action.seat, 2)
            elseif (action.kind == "blitz" or (action.kind == "discard" and action.blitz)) and pos then
                self:Log(who .. (you and " have 31!" or " has 31!"))
                self:Moment(action.seat, "31!", "broken", "cheer")
                ns.chatter.Moment(t, "thirtyone", action.seat, 3)
            end
        end
        self.lastAction = action

        -- The end of a round: chips go from the losers' plates into the pot.
        local roundKey = state.key .. ":" .. state.hand
        if state.phase == "deal" and state.last and self.scored ~= roundKey and not first then
            self.scored = roundKey
            local delay, fly = ct.SLIDE, 0
            for seat = 1, 4 do
                local lost = state.last.lost[seat]
                if lost then
                    local pos = map[seat]
                    local text = "-" .. lost .. (lost == 1 and " chip" or " chips")
                    if state.out[seat] then text = "Out!" end
                    self:Float(pos, text, RED, true, delay)
                    for _ = 1, lost do
                        fly = fly + 1
                        Fly(fly, PLATES[pos][1], PLATES[pos][2], CX, POT_Y, delay + fly * 0.12)
                    end
                    local verb = seat == mine and { " are out", " pay " } or { " is out", " pays " }
                    self:Log(Named(t, state, seat) .. (state.out[seat] and verb[1] or (verb[2] .. (lost == 1 and "a chip" or "two")))
                        .. (state.last.totals[seat] and (" (" .. thirtyone.TotalText(state.last.totals[seat]) .. ")") or ""))
                    if not state.last.blitz then self:Say(seat, "sigh", true) end
                    if state.out[seat] and not state.result then ns.chatter.Moment(t, "out", seat, 2) end
                end
            end
            if fly > 0 then ns.GameSound("chips") end
            if state.result then
                local winner = state.result.winner
                local pos = map[winner]
                for k = 1, math.min(state.result.pot or 0, 8) do
                    Fly(fly + k, CX, POT_Y, PLATES[pos][1], PLATES[pos][2], delay + 0.8 + k * 0.08)
                end
                self:Float(pos, "+" .. (state.result.pot or 0), GOLD, true, delay + 0.8)
                self:Log(Named(t, state, winner) .. (winner == mine and " take the pot!" or " takes the pot!"))
                self:Say(winner, "cheer", true)
            end
        end
        if first and state.phase == "deal" and state.last then self.scored = roundKey end

        self.seat, self.canPlay, self.result = mine, canPlay, result
        self.matchKey = state.key
        self:Paint()
    end

    return board
end
