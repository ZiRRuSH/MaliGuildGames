local _, ns = ...
local spades, tricks = ns.games.spades, ns.tricks

-- Jester at Spades: counts the tricks his hand should take to bid, then
-- plays to make the bid and no more. He bids nil on a hand with nothing in
-- it, covers a partner's nil, and only ever looks at his own cards.
spades.botLevels = { { "easy", "Easy" }, { "normal", "Normal" }, { "hard", "Hard" } }
spades.botPace = 0.9
spades.botSpread = 0.7
spades.botSeats = 3
spades.fillSeats = true
spades.botNames = { "Jester", "Jinx", "Jangles" }

local SLIP = { easy = 0.25, normal = 0.06, hard = 0 }

local function Rank(rules, card)
    return rules:Rank(card)
end

-- How many of the cards that beat this one, in its own suit, are still out.
local function Higher(state, rules, hand, card)
    local mine, gone = {}, {}
    for _, c in ipairs(hand) do mine[c] = true end
    for _, play in ipairs(spades.Plays(state)) do gone[play.card] = true end
    local suit, rank, count = rules:Suit(card), rules:Rank(card), 0
    for _, c in ipairs(rules:Deck()) do
        if rules:Suit(c) == suit and rules:Rank(c) > rank and not mine[c] and not gone[c] then count = count + 1 end
    end
    return count
end

-- Tricks this hand should take, roughly.
function spades.Estimate(state, hand)
    local rules = spades.Rules(state)
    local bySuit = { c = {}, d = {}, h = {}, s = {} }
    for _, card in ipairs(hand) do table.insert(bySuit[rules:Suit(card)], card) end
    local count, trumps = 0, #bySuit.s
    for _, card in ipairs(bySuit.s) do
        local above = Higher(state, rules, hand, card)
        if above == 0 then
            count = count + 1
        elseif above == 1 and trumps >= 2 then
            count = count + 0.8
        elseif above == 2 and trumps >= 3 then
            count = count + 0.55
        elseif above == 3 and trumps >= 4 then
            count = count + 0.35
        end
    end
    count = count + math.max(0, trumps - 4) * 0.8
    local spare = trumps
    for _, suit in ipairs({ "c", "d", "h" }) do
        local cards, length = bySuit[suit], #bySuit[suit]
        for _, card in ipairs(cards) do
            local above = Higher(state, rules, hand, card)
            if above == 0 then
                count = count + (length <= 5 and 1 or 0.6)
            elseif above == 1 and length >= 2 and length <= 4 then
                count = count + 0.7
            elseif above == 2 and length == 3 then
                count = count + 0.3
            end
        end
        if spare >= 3 and length <= 1 then
            count = count + (length == 0 and 0.8 or 0.5)
            spare = spare - (length == 0 and 2 or 1)
        end
    end
    return count
end

local function NilHand(state, hand)
    local rules = spades.Rules(state)
    local trumps = 0
    for _, card in ipairs(hand) do
        if rules:IsTrump(card) then
            trumps = trumps + 1
            if rules:Rank(card) >= 10 then return false end
        elseif rules:Rank(card) >= 13 then
            return false
        end
    end
    return trumps <= 3
end

local function Bid(state, seat, level, hand)
    local estimate = spades.Estimate(state, hand)
    if level == "easy" then estimate = estimate + (math.random() * 2 - 1) end
    local partner = spades.Partner(state, seat)
    local partnerNil = partner and (state.bids[partner] == "n" or state.bids[partner] == "B")
    if estimate < 1.3 and not partnerNil and NilHand(state, hand) and level ~= "easy" then
        return "bn"
    end
    local bid = math.max(1, math.min(13, math.floor(estimate + 0.75)))
    return "b" .. math.max(bid, state.least)
end

-- Plays ----------------------------------------------------------------------------

local function Wins(state, rules, trick, seat, card)
    local plays = { unpack(trick) }
    plays[#plays + 1] = { seat = seat, card = card }
    return rules:Winner(plays) == seat
end

-- Lowest first; when ranks tie, a side card before a trump.
local function Order(rules, list, high)
    local sorted = { unpack(list) }
    table.sort(sorted, function(a, b)
        local ta, tb = rules:IsTrump(a), rules:IsTrump(b)
        if ta ~= tb then return not ta end
        local ra, rb = Rank(rules, a), Rank(rules, b)
        if high then return ra > rb end
        return ra < rb
    end)
    return sorted
end

local function Lowest(rules, list) return Order(rules, list)[1] end
local function Highest(rules, list)
    local sorted = { unpack(list) }
    table.sort(sorted, function(a, b) return Rank(rules, a) > Rank(rules, b) end)
    return sorted[1]
end

local function IsNil(bid) return bid == "n" or bid == "B" end

local function CardOf(trick, seat)
    for _, play in ipairs(trick) do
        if play.seat == seat then return play.card end
    end
end

-- What the side still needs from its own bids.
local function Need(state, seat)
    local side = spades.Side(state, seat)
    local contract, took = 0, 0
    for _, s in ipairs(spades.Members(state, side)) do
        if not IsNil(state.bids[s]) then
            contract = contract + (state.bids[s] or 0)
            took = took + state.taken[s]
        end
    end
    return contract - took
end

local function Lead(state, rules, hand, legal, need)
    if need <= 0 then return Lowest(rules, legal) end
    for _, card in ipairs(Order(rules, legal, true)) do
        if not rules:IsTrump(card) and Higher(state, rules, hand, card) == 0 then return card end
    end
    local counts = {}
    for _, card in ipairs(legal) do
        local suit = rules:Suit(card)
        counts[suit] = (counts[suit] or 0) + 1
    end
    local best, length = nil, -1
    for _, card in ipairs(Order(rules, legal)) do
        local suit = rules:Suit(card)
        if not rules:IsTrump(card) and counts[suit] > length then best, length = card, counts[suit] end
    end
    return best or Highest(rules, legal)
end

local function Play(state, seat, level, hand)
    local rules = spades.Rules(state)
    local trick = spades.Trick(state)
    local legal = rules:Playable(hand, trick, state.broken)
    if #legal <= 1 then return legal[1] and ("p" .. legal[1]) end
    if math.random() < (SLIP[level] or 0) then return "p" .. legal[math.random(#legal)] end
    local winners, losers = {}, {}
    for _, card in ipairs(legal) do
        if Wins(state, rules, trick, seat, card) then
            winners[#winners + 1] = card
        else
            losers[#losers + 1] = card
        end
    end
    local partner = spades.Partner(state, seat)
    local leader = #trick > 0 and rules:Winner(trick) or nil
    local last = #trick == 3
    local card
    if IsNil(state.bids[seat]) and state.taken[seat] == 0 then
        if #trick == 0 then
            card = Lowest(rules, legal)
        else
            card = #losers > 0 and Highest(rules, losers) or Highest(rules, legal)
        end
    elseif partner and IsNil(state.bids[partner]) and state.taken[partner] == 0 then
        if #trick == 0 then
            card = Highest(rules, legal)
        elseif leader == partner then
            card = #winners > 0 and Highest(rules, winners) or Lowest(rules, legal)
        else
            card = #losers > 0 and Lowest(rules, losers) or Lowest(rules, legal)
        end
    else
        local need = Need(state, seat)
        if #trick == 0 then
            card = Lead(state, rules, hand, legal, need)
        elseif need <= 0 then
            card = #losers > 0 and Highest(rules, losers) or Lowest(rules, winners)
        elseif partner and leader == partner and (last or Higher(state, rules, hand, CardOf(trick, partner)) == 0) then
            card = #losers > 0 and Lowest(rules, losers) or Lowest(rules, legal)
        elseif #winners > 0 then
            card = last and Lowest(rules, winners) or Highest(rules, winners)
        else
            card = Lowest(rules, legal)
        end
    end
    return "p" .. card
end

-- Jester's move for a seat, from that seat's own cards only.
function spades.Choose(state, seat, level)
    local hand = spades.Hand(state, seat)
    if state.phase == "bid" then
        if state.blind and not state.looked[seat] then return "l" end
        return hand and Bid(state, seat, level, hand)
    elseif state.phase == "play" then
        return hand and Play(state, seat, level, hand)
    elseif state.phase == "show" then
        return spades.ShowMove(state, seat)
    end
end

function spades.Bot(state, seat, level)
    return spades.Choose(state, seat, level or "normal")
end
