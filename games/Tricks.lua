local _, ns = ...

-- The rules every trick-taking game shares: follow the suit that was led if
-- you can, and the best trump, or else the best card of the led suit, takes
-- the trick. A game describes its deck and trumps once and gets the rest.
local tricks = {}
ns.tricks = tricks

local RANKS = "23456789TJQKA"
local SUITS = "cdhs"
tricks.SUITS = SUITS

function tricks.Split(text)
    local list = {}
    for i = 1, #(text or ""), 2 do list[#list + 1] = text:sub(i, i + 1) end
    return list
end

-- options: trump (a suit letter, or nil for none), jokers (two jokers in as the
-- best trumps, the two of clubs and of diamonds out), deuce (the two of trumps
-- just under the jokers).
function tricks.Rules(options)
    options = options or {}
    local rules = { trump = options.trump, jokers = options.jokers and true or false, deuce = options.deuce and true or false }

    function rules:Suit(card)
        if card == "BJ" or card == "LJ" then return self.trump end
        return card:sub(2, 2)
    end

    function rules:Rank(card)
        if card == "BJ" then return 18 end
        if card == "LJ" then return 17 end
        local rank = RANKS:find(card:sub(1, 1), 1, true) + 1
        if rank == 2 and self.deuce and card:sub(2, 2) == self.trump then return 16 end
        return rank
    end

    function rules:Deck()
        local deck = {}
        for s = 1, 4 do
            local suit = SUITS:sub(s, s)
            for r = 1, 13 do
                local card = RANKS:sub(r, r) .. suit
                if not (self.jokers and (card == "2c" or card == "2d")) then deck[#deck + 1] = card end
            end
        end
        if self.jokers then
            deck[#deck + 1] = "LJ"
            deck[#deck + 1] = "BJ"
        end
        return deck
    end

    function rules:IsTrump(card)
        return self.trump ~= nil and self:Suit(card) == self.trump
    end

    -- Which play in a trick takes it: plays are { seat, card } in the order played.
    function rules:Winner(plays)
        local led = plays[1] and self:Suit(plays[1].card)
        local best
        for _, play in ipairs(plays) do
            local card = play.card
            if not best then
                best = play
            else
                local trump, bestTrump = self:IsTrump(card), self:IsTrump(best.card)
                if trump and not bestTrump then
                    best = play
                elseif trump == bestTrump and self:Suit(card) == self:Suit(best.card)
                    and self:Rank(card) > self:Rank(best.card) then
                    best = play
                elseif not trump and not bestTrump and self:Suit(card) == led and self:Suit(best.card) ~= led then
                    best = play
                end
            end
        end
        return best and best.seat
    end

    function rules:HasSuit(hand, suit)
        for _, card in ipairs(hand) do
            if self:Suit(card) == suit then return true end
        end
        return false
    end

    function rules:OnlyTrumps(hand)
        for _, card in ipairs(hand) do
            if not self:IsTrump(card) then return false end
        end
        return #hand > 0
    end

    -- Whether a card may be played from this hand. plays: the trick so far;
    -- broken: whether trumps may be led yet.
    function rules:CanPlay(hand, card, plays, broken)
        local held = false
        for _, c in ipairs(hand) do
            if c == card then held = true break end
        end
        if not held then return false end
        if #plays == 0 then
            return broken or not self:IsTrump(card) or self:OnlyTrumps(hand)
        end
        local led = self:Suit(plays[1].card)
        return self:Suit(card) == led or not self:HasSuit(hand, led)
    end

    function rules:Playable(hand, plays, broken)
        local list = {}
        for _, card in ipairs(hand) do
            if self:CanPlay(hand, card, plays, broken) then list[#list + 1] = card end
        end
        return list
    end

    -- A hand in the order a player would hold it: suits apart, trumps on the right,
    -- each suit low to high.
    local ORDER = { c = 2, d = 1, h = 3, s = 4 }
    function rules:Sort(hand)
        local sorted = { unpack(hand) }
        table.sort(sorted, function(a, b)
            local sa, sb = self:Suit(a), self:Suit(b)
            local oa = sa == self.trump and 9 or ORDER[sa]
            local ob = sb == self.trump and 9 or ORDER[sb]
            if oa ~= ob then return oa < ob end
            return self:Rank(a) < self:Rank(b)
        end)
        return sorted
    end

    return rules
end
