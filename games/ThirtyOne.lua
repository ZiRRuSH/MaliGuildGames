local _, ns = ...
local tricks, dealer = ns.tricks, ns.dealer

-- 31. Everyone holds three cards and wants the most in one suit: aces 11,
-- picture cards 10. On your turn take the top of the deck or the pile and
-- throw one back, or knock: everyone else gets one more turn, then the lowest
-- hand pays a chip into the pot (the knocker pays two). Hit 31 exactly and
-- everyone else pays at once. Your chips are your lives; the last player with
-- any takes the pot. Play chips only.
--
-- The dealer locks each hand and the order of the deck in the deal, and
-- whispers each player their cards, the ones drawn from the deck included.
-- Everything is shown and checked at the end of each round.
local thirtyone = {
    name = "31",
    icon = "game-31",
    version = 2,
    seats = 4,
    minSeats = 2,
    tableRules = {
        { key = "jesters", label = "Fill empty seats with Jester", default = false, on = "Jester fills empty seats" },
        { key = "lives", label = "Chips each", short = "Chips", default = "3", house = true,
          choices = { { "3", "3" }, { "4", "4" } },
          help = "How many chips everyone starts with. Each one is a life." },
        { key = "ride", label = "Free ride", default = true, on = "Free ride", off = "No free ride", house = true,
          help = "Out of chips, you play on for free until you lose once more." },
        { key = "trips", label = "Three of a kind", short = "Trips", default = false, on = "Trips are 30½",
          off = "No trips", house = true,
          help = "Three cards of the same rank count as 30½, whatever the suits." },
    },
}

local DEALER = 1
local SALT = dealer.SALT
local DECK = tricks.Rules({}):Deck()

local function HandKey(state)
    return state.key .. "-" .. state.hand
end
thirtyone.HandKey = HandKey

local function InSeats(state)
    local list = {}
    for seat = 1, 4 do
        if not state.out[seat] then list[#list + 1] = seat end
    end
    return list
end
thirtyone.InSeats = InSeats

local function NextIn(state, seat)
    for i = 1, 4 do
        local s = (seat + i - 1) % 4 + 1
        if not state.out[s] then return s end
    end
    return seat
end

local VALUE = { A = 11, K = 10, Q = 10, J = 10, T = 10 }

function thirtyone.Value(card)
    local rank = card:sub(1, 1)
    return VALUE[rank] or tonumber(rank)
end

-- A hand's worth: the best suit's total, or 30.5 for three of a kind when that's on.
function thirtyone.Total(state, hand)
    local sums = {}
    for _, card in ipairs(hand) do
        local suit = card:sub(2, 2)
        sums[suit] = (sums[suit] or 0) + thirtyone.Value(card)
    end
    local best, suit = 0, nil
    for s, sum in pairs(sums) do
        if sum > best or (sum == best and s < (suit or "z")) then best, suit = sum, s end
    end
    if state.trips and #hand == 3 and hand[1]:sub(1, 1) == hand[2]:sub(1, 1) and hand[2]:sub(1, 1) == hand[3]:sub(1, 1)
        and best < 30.5 then
        return 30.5
    end
    return best, suit
end

function thirtyone.TotalText(total)
    if total == 30.5 then return "30½" end
    return tostring(total)
end

-- The round so far: { seat, kind, card } with kind "k" (from the deck),
-- "u" (from the pile), "x" (a discard), "n" (a knock), "w" (31 shown).
function thirtyone.Steps(state)
    local list = {}
    for seat, kind, card in state.history:gmatch("(%d)(%a)(%w*)%.") do
        list[#list + 1] = { seat = tonumber(seat), kind = kind, card = card ~= "" and card or nil }
    end
    return list
end

-- The pile, bottom to top.
function thirtyone.Pile(state)
    local pile = { state.up }
    for _, step in ipairs(thirtyone.Steps(state)) do
        if step.kind == "u" then
            pile[#pile] = nil
        elseif step.kind == "x" then
            pile[#pile + 1] = step.card
        end
    end
    return pile
end

function thirtyone.Drawn(state)
    local count = 0
    for _ in state.history:gmatch("%dk%.") do count = count + 1 end
    return count
end

function thirtyone.StockLeft(state)
    return state.stockSize - thirtyone.Drawn(state)
end

-- A seat nobody sat in and Jester doesn't play.
function thirtyone.Empty(state, seat)
    if state.jester[seat] then return false end
    for _, s in ipairs(state.active) do
        if s == seat then return false end
    end
    return true
end

-- Starting --------------------------------------------------------------------

function thirtyone.New(_, first, seed, active, _, options)
    options = options or {}
    local lives = tonumber(options.lives) or 3
    local state = {
        seats = 4, key = tostring(seed or 0), lives = lives, ride = options.ride ~= false, trips = options.trips == true,
        hand = 0, first = first or 1, phase = "deal", history = "", pot = 0, turns = 0,
        active = {}, jester = {}, chips = {}, out = {}, locks = {}, revealed = {}, cheat = {},
    }
    -- An empty seat is Jester's if the host asked for that; otherwise it sits out the whole game.
    for seat = 1, 4 do
        state.chips[seat], state.out[seat] = lives, false
        if not active or active[seat] then
            state.active[#state.active + 1] = seat
        elseif options.jesters then
            state.jester[seat] = true
        else
            state.chips[seat], state.out[seat] = 0, true
        end
    end
    return state
end

local function StartRound(state)
    state.hand = state.hand + 1
    state.dealer = state.dealer and NextIn(state, state.dealer) or (state.out[state.first] and NextIn(state, state.first)
        or state.first)
    state.phase, state.turn = "turn", NextIn(state, state.dealer)
    state.history, state.turns, state.knocker, state.blitz, state.last, state.taken = "", 0, nil, nil, nil, nil
    state.stock = nil
    for seat = 1, 4 do state.locks[seat], state.revealed[seat], state.cheat[seat] = nil, nil, false end
end

function thirtyone.Turn(state)
    if state.result then return nil end
    if state.phase == "deal" then return DEALER end
    if state.phase == "show" and not state.stock then return DEALER end
    if state.jester[state.turn] then return DEALER end
    return state.turn
end

function thirtyone.Actor(state)
    if state.result or state.phase == "deal" or (state.phase == "show" and not state.stock) then return nil end
    return state.turn
end

-- Checking --------------------------------------------------------------------

local function ValidCards(text, count)
    if type(text) ~= "string" or #text ~= count * 2 then return false end
    local known = {}
    for _, card in ipairs(DECK) do known[card] = true end
    for _, card in ipairs(tricks.Split(text)) do
        if not known[card] then return false end
    end
    return true
end

-- Every seat's hand at the end, replayed from what was shown: nil for a seat
-- that threw a card it didn't have.
local function Replay(state)
    local hands, stock, pile, next = {}, tricks.Split(state.stock or ""), { state.up }, 1
    for seat = 1, 4 do
        if state.revealed[seat] then hands[seat] = tricks.Split(state.revealed[seat]:sub(1, 6)) end
    end
    for _, step in ipairs(thirtyone.Steps(state)) do
        local hand = hands[step.seat]
        if step.kind == "k" then
            local card = stock[next]
            next = next + 1
            if hand then hand[#hand + 1] = card end
        elseif step.kind == "u" then
            local card = table.remove(pile)
            if hand then hand[#hand + 1] = card end
        elseif step.kind == "x" then
            pile[#pile + 1] = step.card
            if hand then
                local found
                for i, card in ipairs(hand) do
                    if card == step.card then found = i break end
                end
                if found then table.remove(hand, found) else hands[step.seat] = false end
            end
        end
    end
    return hands
end
thirtyone.Replay = Replay

-- Settling a round ----------------------------------------------------------------

local function Lose(state, seat, count, lost)
    for _ = 1, count do
        if state.out[seat] then return end
        if state.chips[seat] > 0 then
            state.chips[seat] = state.chips[seat] - 1
            state.pot = state.pot + 1
            lost[seat] = (lost[seat] or 0) + 1
            if state.chips[seat] == 0 and not state.ride then state.out[seat] = true end
        else
            state.out[seat] = true
            lost[seat] = (lost[seat] or 0) + 1
        end
    end
end

local function Settle(state)
    local hands = Replay(state)
    local totals = {}
    for _, seat in ipairs(InSeats(state)) do
        local hand = hands[seat]
        if not hand or #hand ~= 3 then
            state.cheat[seat] = true
            totals[seat] = 0
        else
            totals[seat] = thirtyone.Total(state, hand)
        end
    end
    local blitz = state.blitz
    if blitz and (state.cheat[blitz] or totals[blitz] ~= 31) then
        state.cheat[blitz], totals[blitz], blitz = true, 0, nil
    end
    local before = {}
    for seat = 1, 4 do before[seat] = state.out[seat] end
    local lost = {}
    if blitz then
        for _, seat in ipairs(InSeats(state)) do
            if seat ~= blitz then Lose(state, seat, 1, lost) end
        end
    else
        local low = math.huge
        for _, total in pairs(totals) do low = math.min(low, total) end
        for seat, total in pairs(totals) do
            if total == low then Lose(state, seat, seat == state.knocker and 2 or 1, lost) end
        end
    end
    -- Nobody goes out if it would leave no one: they stay in on nothing.
    if #InSeats(state) == 0 then
        for seat = 1, 4 do
            if state.out[seat] and not before[seat] then state.out[seat] = false end
        end
    end
    state.last = { lost = lost, totals = totals, blitz = blitz, knocker = state.knocker }
    local left = InSeats(state)
    if #left == 1 then
        state.result = { winner = left[1], reason = "last", pot = state.pot }
    end
end

-- Moves ---------------------------------------------------------------------------
-- The dealer: "d<lock1>,<lock2>,<lock3>,<lock4>,<deck lock>,<up card>" deals;
-- "z<deck><salt>" shows the deck order when the round ends.
-- Players: "k" take from the deck, "u" take from the pile, "x<card>" throw a
-- card ("x<card>w" with 31 in hand), "n" knock, "w" show 31 as dealt,
-- "r<cards><salt>" show the three you were dealt.
-- The dealer moves for a Jester seat as "j<seat><move>".

local function Took(state)
    local steps = thirtyone.Steps(state)
    local last = steps[#steps]
    return last and last.kind == "u" and last.card or nil
end

local function LegalFor(state, seat, move)
    if state.phase == "turn" then
        if move == "k" then return thirtyone.StockLeft(state) > 0 end
        if move == "u" then return #thirtyone.Pile(state) > 0 end
        if move == "n" then return state.knocker == nil and state.turns >= #InSeats(state) end
        if move == "w" then return true end
        return false
    elseif state.phase == "discard" then
        local card, blitz = move:match("^x(%w%w)(w?)$")
        if not card or not ValidCards(card, 1) then return false end
        for _, c in ipairs(thirtyone.Pile(state)) do
            if c == card then return false end
        end
        return card ~= Took(state)
    elseif state.phase == "show" then
        local cards, salt = move:match("^r(%w%w%w%w%w%w)(%w+)$")
        if not cards or not ValidCards(cards, 3) or #salt ~= SALT or not state.locks[seat] then return false end
        return dealer.Lock(cards, salt, HandKey(state)) == state.locks[seat]
    end
    return false
end

function thirtyone.Legal(state, seat, move)
    if thirtyone.Turn(state) ~= seat or type(move) ~= "string" then return false end
    if state.phase == "deal" then
        local fields = {}
        for field in (move:sub(2) .. ","):gmatch("([^,]*),") do fields[#fields + 1] = field end
        if move:sub(1, 1) ~= "d" or #fields ~= 6 or not ValidCards(fields[6], 1) or #fields[5] ~= 12 then return false end
        for s = 1, 4 do
            if #fields[s] ~= (state.out[s] and 0 or 12) then return false end
        end
        return true
    end
    if state.phase == "show" and not state.stock then
        local stock, salt = move:match("^z(%w*)(%w%w%w%w%w%w%w%w)$")
        if not stock or not ValidCards(stock, state.stockSize) then return false end
        return dealer.Lock(stock, salt, HandKey(state)) == state.stockLock
    end
    if state.jester[state.turn] then
        local target, inner = move:match("^j(%d)(.+)$")
        return tonumber(target) == state.turn and LegalFor(state, state.turn, inner)
    end
    return LegalFor(state, seat, move)
end

local function Step(state, seat, kind, card)
    state.history = state.history .. seat .. kind .. (card or "") .. "."
end

local function Advance(state, seat)
    state.turns = state.turns + 1
    local next = NextIn(state, seat)
    if next == state.knocker then
        state.phase, state.turn = "show", nil
    else
        state.phase, state.turn = "turn", next
    end
end

-- The next seat still to show its cards, going round from the dealer's left.
local function NextToShow(state)
    local seat = state.dealer
    for _ = 1, 4 do
        seat = NextIn(state, seat)
        if not state.revealed[seat] then return seat end
    end
end

local function ApplyFor(state, seat, move)
    local kind = move:sub(1, 1)
    if kind == "k" then
        Step(state, seat, "k")
        state.phase = "discard"
        state.action = { seat = seat, kind = "deck" }
    elseif kind == "u" then
        local pile = thirtyone.Pile(state)
        Step(state, seat, "u", pile[#pile])
        state.phase = "discard"
        state.action = { seat = seat, kind = "pile", card = pile[#pile] }
    elseif kind == "x" then
        local card, blitz = move:match("^x(%w%w)(w?)$")
        Step(state, seat, "x", card)
        state.action = { seat = seat, kind = "discard", card = card }
        if blitz == "w" then
            state.blitz, state.phase, state.turn = seat, "show", nil
            state.action.blitz = true
        else
            Advance(state, seat)
        end
    elseif kind == "n" then
        Step(state, seat, "n")
        state.knocker = seat
        state.action = { seat = seat, kind = "knock" }
        Advance(state, seat)
    elseif kind == "w" then
        Step(state, seat, "w")
        state.blitz, state.phase, state.turn = seat, "show", nil
        state.action = { seat = seat, kind = "blitz" }
    elseif kind == "r" then
        state.revealed[seat] = move:sub(2)
        state.action = { seat = seat, kind = "show" }
        state.turn = NextToShow(state)
        if not state.turn then
            Settle(state)
            state.phase = "deal"
        end
    end
end

function thirtyone.Apply(state, seat, move)
    state.action = nil
    local kind = move:sub(1, 1)
    if kind == "d" and state.phase == "deal" then
        StartRound(state)
        local fields = {}
        for field in (move:sub(2) .. ","):gmatch("([^,]*),") do fields[#fields + 1] = field end
        for s = 1, 4 do state.locks[s] = fields[s] ~= "" and fields[s] or nil end
        state.stockLock, state.up = fields[5], fields[6]
        state.stockSize = 52 - 3 * #InSeats(state) - 1
        state.action = { kind = "deal" }
        return
    end
    if kind == "z" and state.phase == "show" and not state.stock then
        state.stock = move:sub(2, 1 + state.stockSize * 2)
        state.turn = NextToShow(state)
        state.action = { kind = "stock" }
        return
    end
    if state.jester[state.turn] then
        local target, inner = move:match("^j(%d)(.+)$")
        return ApplyFor(state, tonumber(target), inner)
    end
    return ApplyFor(state, seat, move)
end

function thirtyone.Drop(state, seat)
    if state.result then return state.result end
    for i, s in ipairs(state.active) do
        if s == seat then
            table.remove(state.active, i)
            state.jester[seat] = true
            break
        end
    end
    return state.result
end

function thirtyone.Result(state)
    return state.result
end

function thirtyone.ResultLine(state, result)
    return result.reason == "last" and "Last one with chips" or nil
end

thirtyone.resignLeaves = true

function thirtyone.ResignResult(state, seat)
    local best
    for _, s in ipairs(InSeats(state)) do
        if s ~= seat and (not best or state.chips[s] > state.chips[best]) then best = s end
    end
    return { winner = best or (seat % 4 + 1), resigned = seat }
end

-- The dealer's deck and the cards each seat holds ---------------------------------

function thirtyone.DealerDeck(state)
    return dealer.Deck("thirtyone", HandKey(state), function()
        return { cards = dealer.Shuffled(DECK), salts = dealer.Salts(5) }
    end)
end

-- The dealer's split of its deck: each seat's three, the up card, the rest.
local function Split(state, deck)
    local hands, at = {}, 1
    for seat = 1, 4 do
        if not state.out[seat] then
            hands[seat] = deck.cards:sub(at, at + 5)
            at = at + 6
        end
    end
    return hands, deck.cards:sub(at, at + 1), deck.cards:sub(at + 2)
end

local function Own(state)
    local deck = dealer.Store("thirtyone")[HandKey(state)]
    if not deck or state.hand == 0 then return nil end
    return deck
end

-- The deck cards a seat has drawn this round, in order, from the dealer's copy.
local function DrawnBy(state, stock, seat)
    local out, next = {}, 1
    for _, step in ipairs(thirtyone.Steps(state)) do
        if step.kind == "k" then
            if step.seat == seat then out[#out + 1] = stock:sub(next * 2 - 1, next * 2) end
            next = next + 1
        end
    end
    return table.concat(out)
end

local function DrawCount(state, seat)
    local count = 0
    for _, step in ipairs(thirtyone.Steps(state)) do
        if step.kind == "k" and step.seat == seat then count = count + 1 end
    end
    return count
end

-- What the dealer sends a player: their three, then every card they've drawn.
function thirtyone.Deal(state, seat)
    local deck = Own(state)
    if not deck or state.out[seat] then return nil end
    local hands, _, stock = Split(state, deck)
    if not hands[seat] then return nil end
    return hands[seat] .. DrawnBy(state, stock, seat), deck.salts:sub(seat * SALT - SALT + 1, seat * SALT)
end

function thirtyone.Stage(state, seat)
    return tostring(DrawCount(state, seat))
end

local function Received()
    return dealer.Store("thirtyoneHole")
end

function thirtyone.Receive(key, hand, seat, cards, salt)
    if type(cards) ~= "string" or #cards < 6 or #cards % 2 ~= 0 or not cards:match("^%w+$") or type(salt) ~= "string"
        or #salt ~= SALT or not tonumber(seat) or not tonumber(hand) then
        return false
    end
    local entry = Received()[key .. "-" .. hand]
    if entry and entry.seat == tonumber(seat) and #entry.cards > #cards then return true end
    dealer.Keep(Received(), key .. "-" .. hand, { seat = tonumber(seat), cards = cards, salt = salt })
    return true
end

-- A seat's cards from the dealer (three dealt, then those drawn) and salt.
function thirtyone.Hole(state, seat)
    local cards, salt = thirtyone.Deal(state, seat)
    if cards then return cards, salt end
    local mine = Received()[HandKey(state)]
    if not mine or mine.seat ~= seat then return nil end
    if state.locks[seat] and dealer.Lock(mine.cards:sub(1, 6), mine.salt, HandKey(state)) ~= state.locks[seat] then
        return nil
    end
    return mine.cards, mine.salt
end

function thirtyone.Held(state, seat)
    local cards = thirtyone.Hole(state, seat)
    return cards ~= nil and #cards >= 6 + DrawCount(state, seat) * 2
end

-- The cards a seat holds now, when this client knows them.
function thirtyone.Hand(state, seat)
    local cards = thirtyone.Hole(state, seat)
    if not cards then return nil end
    local hand = tricks.Split(cards:sub(1, 6))
    local drawn, next = tricks.Split(cards:sub(7)), 1
    local pile = { state.up }
    for _, step in ipairs(thirtyone.Steps(state)) do
        if step.kind == "u" then
            local card = table.remove(pile)
            if step.seat == seat then hand[#hand + 1] = card end
        elseif step.kind == "x" then
            pile[#pile + 1] = step.card
            if step.seat == seat then
                for i, card in ipairs(hand) do
                    if card == step.card then table.remove(hand, i) break end
                end
            end
        elseif step.kind == "k" and step.seat == seat then
            local card = drawn[next]
            if not card then return nil end
            next = next + 1
            hand[#hand + 1] = card
        end
    end
    return hand
end

function thirtyone.Owed(state, seat)
    return state.hand > 0 and state.phase ~= "deal" and not state.result and not state.out[seat]
end

-- The dealer deals, shows the deck and moves for Jester seats; everyone shows
-- their cards when the round ends, and 31 shows itself.
function thirtyone.Automatic(state, seat)
    if state.result or thirtyone.Turn(state) ~= seat then return false end
    if state.phase == "deal" or state.phase == "show" or state.jester[state.turn] then return true end
    if state.phase == "turn" then
        local hand = thirtyone.Hand(state, seat)
        return hand ~= nil and thirtyone.Total(state, hand) == 31
    end
    return false
end

function thirtyone.AutoWait(state)
    if state.phase == "deal" then return state.last and 4 or 1 end
    if state.phase == "show" then return state.stock and 0.5 or 0.8 end
    return 1.1 + (state.hand + #state.history) % 5 * 0.15
end

function thirtyone.ShowMove(state, seat)
    local cards, salt = thirtyone.Hole(state, seat)
    return cards and ("r" .. cards:sub(1, 6) .. salt) or nil
end

local function DealMove(state)
    local next = thirtyone.Load(thirtyone.Save(state))
    StartRound(next)
    local deck = thirtyone.DealerDeck(next)
    local hands, up, stock = Split(next, deck)
    local fields = {}
    for seat = 1, 4 do
        fields[seat] = hands[seat] and dealer.Lock(hands[seat], deck.salts:sub(seat * SALT - SALT + 1, seat * SALT),
            HandKey(next)) or ""
    end
    local stockSalt = deck.salts:sub(4 * SALT + 1, 5 * SALT)
    fields[5] = dealer.Lock(stock, stockSalt, HandKey(next))
    fields[6] = up
    return "d" .. table.concat(fields, ",")
end

local function StockMove(state)
    local deck = Own(state)
    if not deck then return nil end
    local _, _, stock = Split(state, deck)
    return "z" .. stock .. deck.salts:sub(4 * SALT + 1, 5 * SALT)
end

function thirtyone.AutoMove(state, seat)
    if state.phase == "deal" then return DealMove(state) end
    if state.phase == "show" and not state.stock then return StockMove(state) end
    local actor = state.turn
    if state.jester[actor] then
        local move = state.phase == "show" and thirtyone.ShowMove(state, actor) or thirtyone.Choose(state, actor, "normal")
        return move and ("j" .. actor .. move)
    end
    if state.phase == "show" then return thirtyone.ShowMove(state, seat) end
    if state.phase == "turn" then return "w" end
end

-- Saving ------------------------------------------------------------------------
-- 4;lives;ride;trips;key;hand;first;dealer;phase;turn;turns;knocker;blitz;pot;active;
-- jester;chips;out;locks;stockLock;stockSize;up;stock;revealed;cheat;history;last;result

local function Flags(list)
    local out = {}
    for seat = 1, 4 do out[seat] = list[seat] and "1" or "0" end
    return table.concat(out)
end

local function ReadFlags(text)
    if type(text) ~= "string" or #text ~= 4 or text:find("[^01]") then return nil end
    local list = {}
    for seat = 1, 4 do list[seat] = text:sub(seat, seat) == "1" end
    return list
end

local function Join(list, fn)
    local out = {}
    for i = 1, 4 do out[i] = fn(list[i]) end
    return table.concat(out, ",")
end

local function Fields(text)
    local list = {}
    for field in ((text or "") .. ","):gmatch("([^,]*),") do list[#list + 1] = field end
    return list
end

local function Text(value)
    return value ~= nil and tostring(value) or ""
end

function thirtyone.Save(state)
    local last = "-"
    if state.last then
        last = Join(state.last.lost, function(n) return tostring(n or 0) end) .. ","
            .. Join(state.last.totals, function(n) return n and string.format("%d", n * 2) or "" end) .. ","
            .. (state.last.blitz or 0) .. "," .. (state.last.knocker or 0)
    end
    local result = "-"
    if state.result then
        result = state.result.abandoned and "a"
            or ("w" .. state.result.winner .. "." .. (state.result.pot or 0) .. "." .. (state.result.reason or ""))
    end
    return table.concat({
        4, state.lives, state.ride and 1 or 0, state.trips and 1 or 0, state.key, state.hand, state.first,
        state.dealer or 0, state.phase, state.turn or 0, state.turns, state.knocker or 0, state.blitz or 0, state.pot,
        #state.active > 0 and table.concat(state.active, ",") or "-", Flags(state.jester), Join(state.chips, tostring),
        Flags(state.out), Join(state.locks, Text), state.stockLock or "", state.stockSize or 0, state.up or "",
        state.stock or "", Join(state.revealed, Text), Flags(state.cheat), state.history ~= "" and state.history or "-",
        last, result,
    }, ";")
end

local PHASES = { deal = true, turn = true, discard = true, show = true }

function thirtyone.Load(text)
    if type(text) ~= "string" then return nil end
    local f = {}
    for field in (text .. ";"):gmatch("([^;]*);") do f[#f + 1] = field end
    if #f ~= 28 or f[1] ~= "4" or not PHASES[f[9]] then return nil end
    local state = {
        seats = 4, lives = tonumber(f[2]), ride = f[3] == "1", trips = f[4] == "1", key = f[5], hand = tonumber(f[6]),
        first = tonumber(f[7]), dealer = tonumber(f[8]), phase = f[9], turn = tonumber(f[10]),
        turns = tonumber(f[11]), knocker = tonumber(f[12]), blitz = tonumber(f[13]), pot = tonumber(f[14]),
        active = {}, chips = {}, locks = {}, revealed = {},
        stockLock = f[20] ~= "" and f[20] or nil, stockSize = tonumber(f[21]), up = f[22] ~= "" and f[22] or nil,
        stock = f[23] ~= "" and f[23] or nil, history = f[26] == "-" and "" or f[26],
    }
    for _, key in ipairs({ "lives", "hand", "first", "dealer", "turn", "turns", "knocker", "blitz", "pot", "stockSize" }) do
        if not state[key] then return nil end
    end
    for _, key in ipairs({ "dealer", "turn", "knocker", "blitz" }) do
        if state[key] == 0 then state[key] = nil end
    end
    if f[15] ~= "-" then
        for seat in f[15]:gmatch("%d") do state.active[#state.active + 1] = tonumber(seat) end
    end
    state.jester, state.out, state.cheat = ReadFlags(f[16]), ReadFlags(f[18]), ReadFlags(f[25])
    if not state.jester or not state.out or not state.cheat then return nil end
    local chips, locks, revealed = Fields(f[17]), Fields(f[19]), Fields(f[24])
    if #chips ~= 4 or #locks ~= 4 or #revealed ~= 4 then return nil end
    for seat = 1, 4 do
        state.chips[seat] = tonumber(chips[seat])
        if not state.chips[seat] then return nil end
        state.locks[seat] = locks[seat] ~= "" and locks[seat] or nil
        state.revealed[seat] = revealed[seat] ~= "" and revealed[seat] or nil
    end
    if f[27] ~= "-" then
        local list = Fields(f[27])
        if #list ~= 10 then return nil end
        state.last = { lost = {}, totals = {} }
        for seat = 1, 4 do
            local lost = tonumber(list[seat])
            state.last.lost[seat] = lost ~= 0 and lost or nil
            local doubled = tonumber(list[4 + seat])
            if doubled then state.last.totals[seat] = doubled % 2 == 0 and math.floor(doubled / 2) or doubled / 2 end
        end
        state.last.blitz = tonumber(list[9]) ~= 0 and tonumber(list[9]) or nil
        state.last.knocker = tonumber(list[10]) ~= 0 and tonumber(list[10]) or nil
    end
    local winner, pot, reason = f[28]:match("^w(%d)%.(%d+)%.(%a*)$")
    if winner then
        state.result = { winner = tonumber(winner), pot = tonumber(pot), reason = reason ~= "" and reason or nil }
    elseif f[28] == "a" then
        state.result = { abandoned = true }
    end
    return state
end

thirtyone.rules = {
    { "The idea", "Get as close to 31 as you can in one suit. Aces count 11, kings, queens, jacks and tens 10, the rest their number. Only your best suit counts." },
    { "Your turn", "Take the top card of the deck or the pile, then throw one card onto the pile. You always hold three." },
    { "Knocking", "Happy with your hand? Knock instead of taking a card. Everyone else gets one more turn, then all hands are shown. Nobody can knock until everyone has had a turn." },
    { "Chips", "The lowest hand pays a chip into the pot. If the knocker is lowest, they pay two. Hit 31 exactly and you show it at once: everyone else pays a chip." },
    { "Winning", "Run out of chips and you're out. The last player with a chip left takes the pot. Play chips only, nothing real." },
    { "House rules", "The host can set 4 chips each, turn off the free ride (one more round at zero chips), or count three of a kind as 30½." },
    { "Fair play", "When a round ends, every hand and the order of the deck are shown and checked against the deal. A hand that doesn't add up counts as 0." },
}

ns.RegisterGame("thirtyone", thirtyone)
