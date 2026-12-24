local _, ns = ...
local thirtyone = ns.games.thirtyone

-- Jester at 31: builds his best suit, takes the pile card when it helps him
-- more than a blind draw would on average, and knocks once his hand is good
-- enough that someone else is likely lower. He only looks at his own cards.
thirtyone.botLevels = { { "easy", "Easy" }, { "normal", "Normal" }, { "hard", "Hard" } }
thirtyone.botPace = 1
thirtyone.botSpread = 0.8
thirtyone.botSeats = 3
thirtyone.fillSeats = true
thirtyone.botNames = { "Jester", "Jinx", "Jangles" }

local KNOCK = { easy = 23, normal = 26, hard = 27 }
local SLIP = { easy = 0.2, normal = 0.04, hard = 0 }

-- The best three of these, and the card to throw for them.
local function Keep(state, cards, keep)
    local best, throw = -1, nil
    for i, card in ipairs(cards) do
        if card ~= keep then
            local rest = {}
            for j, other in ipairs(cards) do
                if j ~= i then rest[#rest + 1] = other end
            end
            local total = thirtyone.Total(state, rest)
            if total > best or (total == best and thirtyone.Value(card) < thirtyone.Value(throw)) then
                best, throw = total, card
            end
        end
    end
    return best, throw
end

local function Draw(state, seat, level, hand)
    local total = thirtyone.Total(state, hand)
    if total == 31 then return "w" end
    local canKnock = state.knocker == nil and state.turns >= #thirtyone.InSeats(state)
    local stock = thirtyone.StockLeft(state)
    local threshold = KNOCK[level] or KNOCK.normal
    if canKnock and (total >= threshold or (stock == 0 and total >= threshold - 4)) then return "n" end
    local pile = thirtyone.Pile(state)
    local top = pile[#pile]
    if top then
        local with = { unpack(hand) }
        with[#with + 1] = top
        local better = Keep(state, with, top)
        if better >= total + 4 or stock == 0 or (better > total and better >= threshold) then return "u" end
    end
    if stock > 0 then return "k" end
    return "u"
end

local function Discard(state, seat, level, hand)
    local steps = thirtyone.Steps(state)
    local took = steps[#steps] and steps[#steps].kind == "u" and steps[#steps].card or nil
    local best, throw = Keep(state, hand, took)
    if math.random() < (SLIP[level] or 0) then
        local choices = {}
        for _, card in ipairs(hand) do
            if card ~= took then choices[#choices + 1] = card end
        end
        throw = choices[math.random(#choices)]
        local rest = {}
        for _, card in ipairs(hand) do
            if card ~= throw then rest[#rest + 1] = card end
        end
        best = thirtyone.Total(state, rest)
    end
    return "x" .. throw .. (best == 31 and "w" or "")
end

function thirtyone.Choose(state, seat, level)
    level = level or "normal"
    if state.phase == "show" then return thirtyone.ShowMove(state, seat) end
    local hand = thirtyone.Hand(state, seat)
    if not hand then return nil end
    if state.phase == "turn" then return Draw(state, seat, level, hand) end
    if state.phase == "discard" then return Discard(state, seat, level, hand) end
end

-- The move a player's discard click makes: the card, and 31 if that's what's left.
function thirtyone.DiscardMove(state, seat, card)
    local hand = thirtyone.Hand(state, seat)
    if not hand then return nil end
    local rest = {}
    for _, c in ipairs(hand) do
        if c ~= card then rest[#rest + 1] = c end
    end
    return "x" .. card .. (#rest == 3 and thirtyone.Total(state, rest) == 31 and "w" or "")
end

function thirtyone.Bot(state, seat, level)
    return thirtyone.Choose(state, seat, level or "normal")
end
