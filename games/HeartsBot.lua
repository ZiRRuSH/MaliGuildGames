local _, ns = ...
local hearts = ns.games.hearts

-- Jester at Hearts: passes the queen of spades and the cards that would catch
-- it, plus high hearts, or empties a short suit. In play he ducks under the
-- winning card when he can, and when he can't follow he unloads the queen,
-- then high spades, then hearts. He only ever looks at his own cards.
hearts.botLevels = { { "easy", "Easy" }, { "normal", "Normal" }, { "hard", "Hard" } }
hearts.botPace = 0.9
hearts.botSpread = 0.7
hearts.botSeats = 3
hearts.fillSeats = true
hearts.botNames = { "Jester", "Jinx", "Jangles" }

local SLIP = { easy = 0.25, normal = 0.05, hard = 0 }
local rules = hearts.Rules()

local function Rank(card)
    return rules:Rank(card)
end

local function Suit(card)
    return card:sub(2, 2)
end

local function Count(hand, suit)
    local n = 0
    for _, card in ipairs(hand) do
        if Suit(card) == suit then n = n + 1 end
    end
    return n
end

local function Has(hand, card)
    for _, c in ipairs(hand) do
        if c == card then return true end
    end
    return false
end

-- How much a card wants to go in the pass.
local function Danger(hand, card)
    local suit, rank = Suit(card), Rank(card)
    local spades = Count(hand, "s")
    if card == "Qs" then return spades >= 5 and 20 or 100 end
    if suit == "s" and rank > 12 then return (spades >= 5 or not Has(hand, "Qs") and spades >= 4) and 15 or 90 end
    if suit == "h" then return rank >= 11 and 50 + rank or rank end
    if suit ~= "s" and Count(hand, suit) <= 2 then return 40 + rank end
    return rank
end

local function PassCards(hand)
    local sorted = { unpack(hand) }
    table.sort(sorted, function(a, b)
        local da, db = Danger(hand, a), Danger(hand, b)
        if da ~= db then return da > db end
        return a < b
    end)
    return sorted[1] .. sorted[2] .. sorted[3]
end

local function Lowest(cards)
    local best
    for _, card in ipairs(cards) do
        if not best or Rank(card) < Rank(best) then best = card end
    end
    return best
end

local function Highest(cards)
    local best
    for _, card in ipairs(cards) do
        if not best or Rank(card) > Rank(best) then best = card end
    end
    return best
end

local function Gone(state)
    local gone = {}
    for _, play in ipairs(hearts.Plays(state)) do gone[play.card] = true end
    return gone
end

local function TrickPoints(state, trick)
    local total = 0
    for _, play in ipairs(trick) do total = total + hearts.Points(state, play.card) end
    return total
end

local function Lead(state, hand, legal)
    local gone = Gone(state)
    local queenOut = not gone.Qs and not Has(hand, "Qs")
    local pick = {}
    for _, card in ipairs(legal) do
        local risky = Suit(card) == "h" or card == "Qs" or (Suit(card) == "s" and Rank(card) > 12 and queenOut)
        if not risky then pick[#pick + 1] = card end
    end
    -- Low spades flush out the queen while it's still out there.
    if queenOut then
        local spades = {}
        for _, card in ipairs(pick) do
            if Suit(card) == "s" then spades[#spades + 1] = card end
        end
        if #spades > 0 then return Lowest(spades) end
    end
    if #pick > 0 then return Lowest(pick) end
    return Lowest(legal)
end

local function Follow(state, hand, legal, trick)
    local led = Suit(trick[1].card)
    local winner = trick[1].card
    for _, play in ipairs(trick) do
        if Suit(play.card) == led and Rank(play.card) > Rank(winner) then winner = play.card end
    end
    local following = Suit(legal[1]) == led
    if not following then
        if Has(legal, "Qs") then return "Qs" end
        if not Gone(state).Qs then
            for _, card in ipairs({ "As", "Ks" }) do
                if Has(legal, card) then return card end
            end
        end
        local reds = {}
        for _, card in ipairs(legal) do
            if Suit(card) == "h" then reds[#reds + 1] = card end
        end
        if #reds > 0 then return Highest(reds) end
        return Highest(legal)
    end
    if led == "s" and Has(legal, "Qs") and Rank(winner) > Rank("Qs") then return "Qs" end
    local under = {}
    for _, card in ipairs(legal) do
        if Rank(card) < Rank(winner) and card ~= "Qs" then under[#under + 1] = card end
    end
    if #under > 0 then return Highest(under) end
    local safe = {}
    for _, card in ipairs(legal) do
        if card ~= "Qs" then safe[#safe + 1] = card end
    end
    if #trick == 3 and TrickPoints(state, trick) <= 0 and #safe > 0 then return Highest(safe) end
    return #safe > 0 and Lowest(safe) or legal[1]
end

local function Play(state, seat, level, hand)
    local legal = hearts.Playable(state, hand)
    if #legal <= 1 then return legal[1] and ("p" .. legal[1]) end
    if math.random() < (SLIP[level] or 0) then return "p" .. legal[math.random(#legal)] end
    local trick = hearts.Trick(state)
    if #trick == 0 then return "p" .. Lead(state, hand, legal) end
    return "p" .. Follow(state, hand, legal, trick)
end

function hearts.Choose(state, seat, level)
    if state.phase == "pass" then
        if state.passes[seat] then return nil end
        local hand = hearts.Hand(state, seat)
        return hand and hearts.PassMove(state, seat, PassCards(hand))
    elseif state.phase == "play" then
        local hand = hearts.Hand(state, seat)
        return hand and Play(state, seat, level or "normal", hand)
    elseif state.phase == "show" then
        return hearts.ShowMove(state, seat)
    end
end

hearts.PassCards = PassCards

function hearts.Bot(state, seat, level)
    return hearts.Choose(state, seat, level or "normal")
end
