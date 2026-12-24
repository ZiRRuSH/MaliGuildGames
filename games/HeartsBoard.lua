local _, ns = ...
local cards, kit, ct = ns.cards, ns.tablekit, ns.cardtable
local hearts = ns.games.hearts

local CX = ct.CX
local GOLD, RED, GREEN, MUTED = kit.GOLD, ct.RED, ct.GREEN, ct.MUTED
local SCORE_W = 176
local WAYS = { [1] = "left", [2] = "across", [3] = "right" }

hearts.options = ct.Options("terrace")

local SeatLabel, Positions, Named, CardText = ct.SeatLabel, ct.Positions, ct.Named, ct.CardText

local function Way(state)
    return WAYS[hearts.Direction(state)]
end

function hearts.Status(state, mine, t)
    if state.result then return nil end
    if state.phase == "deal" then
        if state.last and state.last.void then
            return SeatLabel(t, state, state.last.void) .. " passed cards they weren't dealt. Dealing again."
        end
        return state.last and "Next hand in a moment." or "Shuffling up."
    elseif state.phase == "start" then
        return "Cards passed."
    elseif state.phase == "show" then
        return "Showing hands."
    end
    local actor = state.turn
    if actor == mine then
        if state.phase == "pass" then
            return "Pick 3 cards to pass to " .. SeatLabel(t, state, hearts.PassTo(state, mine)) .. "."
        end
        if state.history == "" then return "Your lead: the 2 of clubs." end
        if #hearts.Trick(state) == 0 and not state.broken then return "Your lead. Hearts aren't broken yet." end
        return "Your turn."
    end
    return SeatLabel(t, state, actor) .. (state.phase == "pass" and " is passing..." or " is thinking...")
end

-- Whether a seat has taken the queen of spades this hand.
local function Queen(state)
    local plays = hearts.Plays(state)
    for i = 4, #plays, 4 do
        local trick = { plays[i - 3], plays[i - 2], plays[i - 1], plays[i] }
        for _, play in ipairs(trick) do
            if play.card == "Qs" then return hearts.Rules():Winner(trick) end
        end
    end
end

function hearts.Board(parent)
    local board = ct.New(parent, hearts, {
        backs = true, trick = true,
        score = { width = SCORE_W, columns = { { "Hand", 114 }, { "Score", 162 } },
            looks = { { 12, false, GOLD, 0 }, { 13, true, { 0.96, 0.94, 0.9 }, -1 } } },
    })
    local At = board.At
    local Text, Panel = kit.Text, kit.Panel

    -- Passing: a box over your plate, and the cards you pick rise.
    local pass = CreateFrame("Frame", nil, board.flyLayer)
    pass:SetSize(250, 74)
    At(pass, CX, ct.PLATES[0][2] - ct.PLATE_H / 2 - 8, "BOTTOM")
    Panel(pass, 12)
    pass.title = Text(pass, 13, false, GOLD)
    cards.CapTop(pass.title, "TOP", 0, 9)
    pass.go = kit.Button(pass, "Pass left", 120, 30, { 0.16, 0.4, 0.23 }, 14)
    pass.go:SetPoint("BOTTOM", 0, 10)
    pass.go:SetScript("OnClick", function() board:Pass() end)
    pass.count = Text(pass, 10, false, { 0.78, 0.76, 0.84 })
    pass.count:SetPoint("BOTTOMRIGHT", -12, 20)
    pass:Hide()
    board.pass = pass
    board.picked = {}

    local function Picked()
        local list = {}
        for _, card in ipairs(board.hand) do
            if card:IsShown() and card.code and board.picked[card.code] then list[#list + 1] = card.code end
        end
        return list
    end

    function board:Pass()
        local list = Picked()
        if #list ~= 3 or not self.mine then return end
        local move = hearts.PassMove(self.state, self.mine, table.concat(list))
        if move and ns.match.Play(move) then self.picked = {} end
    end

    function board:CardClicked(card)
        if not card.live or not card.code then return end
        if self.passing then
            if self.picked[card.code] then
                self.picked[card.code] = nil
            elseif #Picked() < 3 then
                self.picked[card.code] = true
            end
            self:Paint()
        else
            ns.match.Play("p" .. card.code)
        end
    end

    function board:PaintScore(state, t)
        self:ScoreRows(4, "Hearts to " .. state.target)
        local queen = Queen(state)
        for seat = 1, 4 do
            local row = self.score.rows[seat]
            local color = kit.SeatColor(t, seat, state.jester[seat])
            row.name:SetText(SeatLabel(t, state, seat))
            row.name:SetTextColor(color[1], color[2], color[3])
            local playing = state.phase == "play" or state.phase == "show"
            row.cells[1]:SetText(playing and tostring(state.points[seat]) or "-")
            local tint = playing and queen == seat and RED or GOLD
            row.cells[1]:SetTextColor(tint[1], tint[2], tint[3])
            row.cells[2]:SetText(tostring(state.scores[seat]))
        end
    end

    function board:Paint()
        local state = self.state
        if not state then return end
        local t = self.table
        local deck = kit.Dress(self, "hearts")
        local mine = self.mine
        local map = Positions(mine)
        local actor = hearts.Actor(state)
        local queen = Queen(state)

        for seat = 1, 4 do
            local pos = map[seat]
            local plate = self.seats[pos].plate
            plate:Fresh(state.phase)
            plate:SetPlayer(SeatLabel(t, state, seat, true), kit.SeatColor(t, seat, state.jester[seat]))
            local detail, tint = "", GOLD
            if state.phase == "pass" then
                if state.passes[seat] then
                    detail, tint = "Passed", GREEN
                elseif seat == actor then
                    detail, tint = (seat == mine and ("Pass " .. Way(state)) or "Passing..."), seat == mine and GOLD or MUTED
                end
            elseif state.phase == "play" or state.phase == "show" then
                local points = state.points[seat]
                detail = points .. " pts" .. (queen == seat and ("  Q" .. ct.SuitText("s")) or "")
                tint = queen == seat and RED or (points == 0 and MUTED or GOLD)
            end
            plate.detail:SetText(detail)
            plate.detail:SetTextColor(tint[1], tint[2], tint[3])
            plate:SetTag(nil)
            self:Dealer(plate, state, seat)
            local turn = actor == seat and not state.result and (state.phase == "pass" or state.phase == "play")
            plate.turn:SetShown(turn)
            self.seats[pos].turn = turn
            self.seats[pos].seatIndex = seat
        end

        local playedBy = { 0, 0, 0, 0 }
        for _, play in ipairs(hearts.Plays(state)) do playedBy[play.seat] = playedBy[play.seat] + 1 end
        for seat = 1, 4 do
            local pos = map[seat]
            if pos ~= 0 then
                local held = (state.hand > 0 and state.phase ~= "deal" and state.phase ~= "show") and (13 - playedBy[seat]) or 0
                self:Held(self.seats[pos].plate, held, deck)
            end
        end

        -- Your hand: on your pass, every card can be picked; in play, the ones you may play.
        local hand = mine and hearts.Hand(state, mine) or {}
        local passing = self.canPlay and mine and actor == mine and state.phase == "pass" and not state.passes[mine]
        self.passing = passing and true or false
        local myTurn = self.canPlay and mine and actor == mine and state.phase == "play"
        local live = {}
        if passing then
            for _, card in ipairs(hand) do live[card] = true end
        elseif myTurn then
            for _, card in ipairs(hearts.Playable(state, hand)) do live[card] = true end
        else
            self.picked = {}
        end
        local sorted = hearts.Rules():Sort(hand)
        if state.phase == "deal" or state.phase == "show" then sorted = {} end
        for k, card in ipairs(self.hand) do
            local code = sorted[k]
            if code then
                if card.code ~= code or card.deckKey ~= deck or not card:IsShown() then card:SetCard(code, deck) end
                card.code = code
                card.live = live[code] and true or false
                card.picked = passing and self.picked[code] or nil
                card:SetHalo(card.picked and GOLD or nil)
                card:SetDim(myTurn and not card.live and 0.45 or 0)
                card:Show()
            else
                card:Hide()
                card.code, card.live, card.hover, card.picked = nil, false, false, nil
                card:SetHalo(nil)
            end
        end
        self:PlaceHand()

        if passing then
            local way = Way(state)
            self.pass.title:SetText("Pass 3 cards " .. way .. ", to " .. SeatLabel(t, state, hearts.PassTo(state, mine)))
            self.pass.go:SetLabel("Pass " .. way)
            local count = #Picked()
            self.pass.count:SetText(count .. " / 3")
            self.pass.go:SetLive(count == 3)
        end
        self.pass:SetShown(passing and true or false)

        self:PaintTrick(hearts.Trick(state), map, deck)
        self:ShowBroken(state.phase == "play" and state.broken and "heart" or nil)
        self:PaintScore(state, t)
    end

    function board:Update(state, mine, canPlay, result)
        local first = self:Bind(state)
        local t = self.table
        local map = Positions(mine)
        local deck = cards.ChosenDeck("hearts")
        self.state = state
        if first then self.picked = {} end

        local action = state.action
        if action and action ~= self.lastAction and not first then
            local pos = action.seat and map[action.seat]
            if action.kind == "deal" and action.pass ~= nil then
                self:Log("Hand " .. state.hand .. ": " .. (WAYS[action.pass] and ("pass " .. WAYS[action.pass]) or "no passing"))
            elseif action.kind == "play" and pos then
                if action.broke then
                    self:Moment(action.seat, "HEARTS BROKEN!", "broken", "charge")
                    ns.chatter.Moment(t, "broke_hearts", action.seat, 1)
                    self:Log(Named(t, state, action.seat) .. " broke hearts")
                end
                local took = action.took
                local lastTrick = took and hearts.LastTrick(state)
                if took then
                    local winning, points, queen = nil, 0, false
                    for _, play in ipairs(lastTrick) do
                        if play.seat == took then winning = play.card end
                        points = points + hearts.Points(state, play.card)
                        queen = queen or play.card == "Qs"
                    end
                    if queen then
                        self:Log(Named(t, state, took) .. " took " .. CardText("Qs") .. " (+" .. points .. ")")
                        self:Say(took, "sigh", false)
                        ns.chatter.Moment(t, "queen", took, 2)
                    else
                        self:Log(Named(t, state, took) .. " took it with " .. CardText(winning)
                            .. (points ~= 0 and (" (" .. (points > 0 and "+" or "") .. points .. ")") or ""))
                    end
                end
                self:CardPlayed(pos, action.card, took, lastTrick, map, deck)
            elseif action.kind == "void" and pos then
                self:Float(pos, SeatLabel(t, state, action.seat) .. "'s pass didn't match", RED, true)
                self:Log(Named(t, state, action.seat) .. " passed cards they weren't dealt (+26)")
            end
        end
        self.lastAction = action

        -- The end of a hand: each player's points rise from their plate.
        local handKey = state.key .. ":" .. state.hand
        if state.phase == "deal" and state.last and not state.last.void and self.scored ~= handKey and not first then
            self.scored = handKey
            local delay = ct.SLIDE + ct.HOLD
            for seat = 1, 4 do
                local delta = state.last.delta[seat]
                self:Float(map[seat], (delta > 0 and "+" or "") .. delta, delta > 0 and RED or GOLD, true, delay)
            end
            local moon = state.last.moon
            if moon then
                self:Moment(moon, "SHOT THE MOON!", "broken", "cheer")
                ns.chatter.Moment(t, "moon", moon, 3)
                self:Log(Named(t, state, moon) .. " shot the moon!")
            elseif state.result then
                self:Say(state.result.winner, "cheer", true)
            end
            local summary = "Hand " .. state.hand .. " over"
            if mine then
                local delta = state.last.delta[mine]
                summary = summary .. ", you " .. (delta > 0 and "+" or "") .. delta
            end
            self:Log(summary)
        end
        if first and state.phase == "deal" and state.last then self.scored = handKey end

        self.state, self.mine, self.canPlay, self.result = state, mine, canPlay, result
        self.matchKey = state.key
        self:Paint()
    end

    return board
end
