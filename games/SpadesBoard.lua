local _, ns = ...
local cards, kit, ct = ns.cards, ns.tablekit, ns.cardtable
local spades = ns.games.spades

local CX = ct.CX
local GOLD, DARK = kit.GOLD, kit.DARK
local RED, GREEN = ct.RED, ct.GREEN
local BAGGED = { 1, 0.62, 0.3 }
local NIL = { 0.85, 0.6, 1 }
local SCORE_W = 184

spades.options = ct.Options("tavern")

local SeatLabel, Positions, Named, CardText = ct.SeatLabel, ct.Positions, ct.Named, ct.CardText

local function IsNil(bid)
    return bid == "n" or bid == "B"
end

local function BidText(bid)
    if bid == "n" then return "0" end
    if bid == "B" then return "0 blind" end
    return tostring(bid)
end

-- The status line under the board.
function spades.Status(state, mine, t)
    if state.result then return nil end
    if state.phase == "deal" then
        return state.last and "Next hand in a moment." or "Shuffling up."
    elseif state.phase == "show" then
        return "Showing hands."
    end
    local actor = state.turn
    if actor == mine then
        if state.phase == "bid" then
            if state.blind and not state.looked[mine] then return "Your bid. Click your cards to see them, or bid Blind 0." end
            return "Your bid. How many tricks will you take?"
        end
        if #spades.Trick(state) == 0 and not state.broken then return "Your lead. Spades aren't broken yet." end
        return "Your turn."
    end
    return SeatLabel(t, state, actor) .. (state.phase == "bid" and " is bidding..." or " is thinking...")
end

-- A side's hand so far: tricks taken against the bid, "1 / 6", green once
-- made and orange past it; a nil shows its tricks, red once broken.
local function Progress(state, seats)
    local bid, took, nils, broken, any = 0, 0, {}, false, false
    for _, seat in ipairs(seats) do
        local b = state.bids[seat]
        any = any or b ~= nil
        if IsNil(b) then
            nils[#nils + 1] = BidText(b)
            broken = broken or state.taken[seat] > 0
        elseif b then
            bid = bid + b
            took = took + state.taken[seat]
        end
    end
    if state.hand == 0 or not any then return "", GOLD end
    if bid == 0 then
        local taken = 0
        for _, seat in ipairs(seats) do taken = taken + state.taken[seat] end
        return taken .. " / " .. nils[1], broken and RED or NIL
    end
    local text = took .. " / " .. bid .. (#nils > 0 and " +0" or "")
    if broken then return text, RED end
    return text, took > bid and BAGGED or (took == bid and GREEN or GOLD)
end

function spades.Board(parent)
    local board = ct.New(parent, spades, {
        backs = true, trick = true,
        score = { width = SCORE_W, columns = { { "Hand", 98 }, { "Score", 138 }, { "Bags", 172 } },
            looks = { { 12, false, GOLD, 0 }, { 13, true, { 0.96, 0.94, 0.9 }, -1 }, { 11, false, { 0.6, 0.58, 0.66 }, 1 } } },
    })
    local At = board.At
    local Text, Panel = kit.Text, kit.Panel

    function board:CardClicked(card)
        if self.hidden and self.canLook then
            ns.match.Play("l")
        elseif card.live and card.code then
            ns.match.Play("p" .. card.code)
        end
    end

    -- Your bid: a small box over your plate with 0 to 13 in two rows, Jester's
    -- pick in green. It shows on your turn to bid and goes once you pick.
    local CHIP, CHIP_GAP = 30, 4
    local bids = CreateFrame("Frame", nil, board.flyLayer)
    bids:SetSize(7 * CHIP + 6 * CHIP_GAP + 20, 116)
    At(bids, CX, ct.PLATES[0][2] - ct.PLATE_H / 2 - 8, "BOTTOM")
    Panel(bids, 12)
    bids.title = Text(bids, 13, false, GOLD)
    cards.CapTop(bids.title, "TOP", 0, 9)
    bids.title:SetText("How many tricks?")
    bids.note = Text(bids, 10, false, { 0.78, 0.76, 0.84 })
    cards.CapTop(bids.note, "TOP", 0, 97)
    bids.point = bids:CreateTexture(nil, "BACKGROUND")
    bids.point:SetSize(12, 6)
    bids.point:SetPoint("TOP", bids, "BOTTOM", 0, 0)
    bids.point:SetColorTexture(DARK[1], DARK[2], DARK[3], 0.92)
    board.bids = bids
    bids.buttons = {}
    for i = 0, 13 do
        local button = kit.Button(bids, tostring(i), CHIP, 28, { 0.2, 0.17, 0.26 }, 13)
        button:SetPoint("TOPLEFT", 10 + (i % 7) * (CHIP + CHIP_GAP), -28 - math.floor(i / 7) * 32)
        button.move = i == 0 and "bn" or ("b" .. i)
        button:SetScript("OnClick", function(self) ns.match.Play(self.move) end)
        bids.buttons[i] = button
    end
    bids.blind = kit.Button(bids, "Blind 0", 58, 18, { 0.45, 0.2, 0.5 }, 10)
    bids.blind:SetPoint("TOPRIGHT", -6, -5)
    bids.blind:SetScript("OnClick", function() ns.match.Play("bB") end)

    function board:Broken(seat)
        self:Moment(seat, "SPADES BROKEN!", "broken", "charge")
        ns.chatter.Moment(self.table, "broke_spades", seat, 1)
    end

    function board:PaintScore(state, t)
        local partners = state.mode == "partners"
        local rows = partners and 2 or 4
        local mine = self.mine
        self:ScoreRows(rows, (partners and "Teams" or "Single") .. " to " .. state.target)
        for i = 1, rows do
            local row = self.score.rows[i]
            local members = spades.Members(state, i)
            local name
            if partners then
                local ours = mine and spades.Side(state, mine) == i
                name = mine and (ours and "Us" or "Them") or ("Team " .. i)
            else
                name = SeatLabel(t, state, members[1])
            end
            local color = kit.SeatColor(t, members[1], state.jester[members[1]])
            if partners and mine and spades.Side(state, mine) == i then
                color = kit.SeatColor(t, mine, state.jester[mine])
            end
            row.name:SetText(name)
            row.name:SetTextColor(color[1], color[2], color[3])
            local text, tint = Progress(state, members)
            row.cells[1]:SetText(text ~= "" and text or "-")
            row.cells[1]:SetTextColor(tint[1], tint[2], tint[3])
            row.cells[2]:SetText(tostring(state.scores[i]))
            row.cells[3]:SetText(tostring(state.bags[i]))
        end
    end

    function board:Paint()
        local state = self.state
        if not state then return end
        local t = self.table
        local deck = kit.Dress(self, "spades")
        local mine = self.mine
        local map = Positions(mine)
        local rules = spades.Rules(state)

        -- Plates, the dealer's mark, bids and tricks taken.
        local actor = spades.Actor(state)
        for seat = 1, 4 do
            local pos = map[seat]
            local plate = self.seats[pos].plate
            local bid = state.bids[seat]
            plate:Fresh(tostring(bid))
            plate:SetPlayer(SeatLabel(t, state, seat, true), kit.SeatColor(t, seat, state.jester[seat]))
            local detail, tint = Progress(state, { seat })
            if detail == "" and state.phase == "bid" and seat == actor then detail, tint = "Bidding", GOLD end
            plate.detail:SetText(detail)
            plate.detail:SetTextColor(tint[1], tint[2], tint[3])
            plate:SetTag(nil)
            self:Dealer(plate, state, seat)
            local turn = actor == seat and not state.result and (state.phase == "bid" or state.phase == "play")
            plate.turn:SetShown(turn)
            self.seats[pos].turn = turn
            self.seats[pos].seatIndex = seat
        end

        -- The others' cards, face down.
        local playedBy = { 0, 0, 0, 0 }
        for _, play in ipairs(spades.Plays(state)) do playedBy[play.seat] = playedBy[play.seat] + 1 end
        for seat = 1, 4 do
            local pos = map[seat]
            if pos ~= 0 then
                local held = (state.hand > 0 and state.phase ~= "deal" and state.phase ~= "show") and (13 - playedBy[seat]) or 0
                self:Held(self.seats[pos].plate, held, deck)
            end
        end

        -- Your hand: face down until you look, on a blind nil table.
        local hand = mine and spades.Hand(state, mine) or {}
        local hidden = mine and state.blind and state.phase == "bid" and not state.looked[mine]
        self.hidden = hidden and true or false
        local myTurn = self.canPlay and mine and actor == mine and state.phase == "play"
        local trick = spades.Trick(state)
        local live = {}
        if myTurn then
            for _, card in ipairs(rules:Playable(hand, trick, state.broken)) do live[card] = true end
        end
        local sorted = rules:Sort(hand)
        if state.phase == "deal" or state.phase == "show" then sorted = {} end
        for k, card in ipairs(self.hand) do
            local code = sorted[k]
            if code then
                if hidden then
                    if card.code ~= nil or card.deckKey ~= deck or not card:IsShown() then card:SetCard(nil, deck) end
                elseif card.code ~= code or card.deckKey ~= deck or not card:IsShown() then
                    card:SetCard(code, deck)
                end
                card.code = not hidden and code or nil
                card.live = live[code] and true or false
                card:SetDim(myTurn and not card.live and 0.45 or 0)
                card:Show()
            else
                card:Hide()
                card.code, card.live, card.hover = nil, false, false
            end
        end
        self:PlaceHand()

        self:PaintTrick(trick, map, deck)
        self:ShowBroken(state.phase == "play" and state.broken and "spade" or nil)
        self:PaintScore(state, t)
    end

    function board:Update(state, mine, canPlay, result)
        local first = self:Bind(state)
        local t = self.table
        local map = Positions(mine)
        local deck = cards.ChosenDeck("spades")
        self.state = state

        local action = state.action
        if action and action ~= self.lastAction and not first then
            local pos = action.seat and map[action.seat]
            if action.kind == "bid" and pos then
                local bid = action.bid
                self:Log(Named(t, state, action.seat) .. " bid " .. BidText(bid))
                self:Float(pos, SeatLabel(t, state, action.seat) .. " bid " .. BidText(bid),
                    IsNil(bid) and NIL or { 0.95, 0.94, 0.92 })
            elseif action.kind == "play" and pos then
                if state.broken and not self.wasBroken then
                    self:Broken(action.seat)
                    self:Log(Named(t, state, action.seat) .. " broke spades")
                end
                local took = action.took
                local lastTrick = took and spades.LastTrick(state)
                if took then
                    local winning
                    for _, play in ipairs(lastTrick) do
                        if play.seat == took then winning = play.card end
                    end
                    local tally = Progress(state, { took })
                    self:Log(Named(t, state, took) .. " took it with " .. CardText(winning)
                        .. (tally ~= "" and (" (" .. tally:gsub(" ", "") .. ")") or ""))
                end
                if took and IsNil(state.bids[took]) and state.taken[took] == 1 then
                    self:Say(took, "sigh", false)
                    ns.chatter.Moment(t, "nil_bust", took, 2)
                end
                self:CardPlayed(pos, action.card, took, lastTrick, map, deck)
            elseif action.kind == "show" and action.cheat and pos then
                self:Float(pos, SeatLabel(t, state, action.seat) .. "'s hand didn't match", RED, true)
            end
        end
        self.lastAction = action
        self.wasBroken = state.broken

        -- The end of a hand: each side's points rise from its players.
        local handKey = state.key .. ":" .. state.hand
        if state.phase == "deal" and state.last and self.scored ~= handKey and not first then
            self.scored = handKey
            local delay = ct.SLIDE + ct.HOLD
            local voice
            for side, entry in ipairs(state.last) do
                local text = (entry.delta >= 0 and "+" or "") .. entry.delta
                if entry.penalty then text = text .. " (bags)" end
                for _, seat in ipairs(spades.Members(state, side)) do
                    self:Float(map[seat], text, entry.delta >= 0 and GOLD or RED, true, delay)
                end
            end
            if state.result then
                voice = { state.result.winner, "cheer" }
            else
                for seat = 1, 4 do
                    if IsNil(state.bids[seat]) and state.taken[seat] == 0 and not voice then voice = { seat, "thank" } end
                end
                for side, entry in ipairs(state.last) do
                    if entry.delta < 0 and not voice then voice = { spades.Members(state, side)[1], "sigh" } end
                end
            end
            if voice then self:Say(voice[1], voice[2], true) end
            if not state.result then
                for seat = 1, 4 do
                    if IsNil(state.bids[seat]) and state.taken[seat] == 0 then
                        ns.chatter.Moment(t, "nil_made", seat, 2)
                    end
                end
                for side, entry in ipairs(state.last) do
                    if entry.delta < 0 then
                        local members = spades.Members(state, side)
                        local who = members[1]
                        for _, seat in ipairs(members) do
                            if seat == mine then who = seat end
                        end
                        ns.chatter.Moment(t, "set", who, 2)
                    end
                end
            end
            local side = mine and spades.Side(state, mine)
            local entry = side and state.last[side]
            local summary = "Hand " .. state.hand .. " over"
            if entry then
                local who = state.mode == "partners" and "us" or "you"
                summary = summary .. ", " .. who .. " " .. (entry.delta >= 0 and "+" or "") .. entry.delta
            end
            self:Log(summary)
        end
        if first and state.phase == "deal" and state.last then self.scored = handKey end

        -- Bidding controls.
        local actor = spades.Actor(state)
        local bidding = canPlay and mine and state.phase == "bid" and actor == mine
        local blindChoice = bidding and state.blind and not state.looked[mine]
        self.canLook = blindChoice and true or false
        self.bids:SetShown(bidding and true or false)
        self.bids.blind:SetShown(blindChoice and true or false)
        self.bids.title:SetText(blindChoice and "Your bid" or "How many tricks?")
        self.bids.note:SetText(blindChoice and "Click your cards to see them, or Blind 0 for 200"
            or "0 = no tricks (+/-100) · green = Jester's pick")
        if bidding then
            local pick = not blindChoice and spades.Choose(state, mine, "normal") or nil
            for i, button in pairs(self.bids.buttons) do
                button.fillColor = button.move == pick and { 0.16, 0.4, 0.23 }
                    or (i == 0 and { 0.45, 0.2, 0.5 } or { 0.2, 0.17, 0.26 })
                button:SetLive(spades.Legal(state, mine, button.move))
            end
        end

        self.state, self.mine, self.canPlay, self.result = state, mine, canPlay, result
        self.matchKey = state.key
        self:Paint()
    end

    return board
end
