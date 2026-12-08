local _, ns = ...

-- Texas Hold'em for 2 to 6 players. The shared state only ever holds what the
-- whole table may see: stacks, bets, the board and cards shown at showdown.
-- The deck lives with the dealer (the host's addon), which deals the board
-- with its own moves; each player's two cards never enter the shared state.
local holdem = {
    name = "Hold'em",
    icon = "game-holdem",
    version = 2,
    seats = 6,
    minSeats = 2,
    turnHint = "Fold, check or call, or raise.",
    modes = { { "cash", "Casual" }, { "tourney", "Tournament" } },
    tableRules = {
        { key = "chips", label = "Starting chips", short = "Chips", default = "1000",
          choices = { { "500", "500" }, { "1000", "1,000" }, { "2000", "2,000" }, { "5000", "5,000" } } },
        { key = "blinds", label = "Blinds", short = "Blinds", default = "10",
          choices = { { "5", "5 / 10" }, { "10", "10 / 20" }, { "25", "25 / 50" }, { "50", "50 / 100" } } },
        { key = "coach", label = "Odds coach", short = "Coach", default = "auto",
          choices = { { "auto", "Casual only" }, { "on", "Always" }, { "off", "Off" } } },
    },
}

local RANKS = "23456789TJQKA"
local SUITS = "cdhs"
local NAMES = { "Two", "Three", "Four", "Five", "Six", "Seven", "Eight", "Nine", "Ten", "Jack", "Queen", "King", "Ace" }
local PLURAL = { "Twos", "Threes", "Fours", "Fives", "Sixes", "Sevens", "Eights", "Nines", "Tens", "Jacks", "Queens",
    "Kings", "Aces" }
local LEVEL_HANDS = 10
local KEEP_DECKS = 2 * 24 * 3600
local DEALER = 1

holdem.RANKS, holdem.SUITS, holdem.LEVEL_HANDS = RANKS, SUITS, LEVEL_HANDS

-- Cards ------------------------------------------------------------------------

-- A card is two letters, rank then suit: "Ah", "Tc", "7s".
function holdem.Card(text)
    if type(text) ~= "string" or #text ~= 2 then return nil end
    local rank, suit = RANKS:find(text:sub(1, 1), 1, true), SUITS:find(text:sub(2, 2), 1, true)
    if not rank or not suit then return nil end
    return rank + 1, suit
end

function holdem.Split(text)
    local cards = {}
    for i = 1, #(text or ""), 2 do cards[#cards + 1] = text:sub(i, i + 1) end
    return cards
end

function holdem.Deck()
    local deck = {}
    for s = 1, 4 do
        for r = 1, 13 do deck[#deck + 1] = RANKS:sub(r, r) .. SUITS:sub(s, s) end
    end
    return deck
end

-- Hand ranking ----------------------------------------------------------------

local function StraightHigh(present)
    for high = 14, 5, -1 do
        local run = true
        for r = high, high - 4, -1 do
            if not present[r == 1 and 14 or r] then run = false break end
        end
        if run then return high end
    end
    if present[14] and present[2] and present[3] and present[4] and present[5] then return 5 end
end

local function Value(category, ranks)
    local v = category
    for i = 1, 5 do v = v * 15 + (ranks[i] or 0) end
    return v
end

-- The best five of up to seven cards: a number that compares hands (higher
-- wins, equal splits), the category 0 to 8, and the ranks that decide it.
function holdem.Best(cards)
    local counts, bySuit, present = {}, { {}, {}, {}, {} }, {}
    for _, card in ipairs(cards) do
        local r, s = holdem.Card(card)
        counts[r] = (counts[r] or 0) + 1
        present[r] = true
        table.insert(bySuit[s], r)
    end
    for s = 1, 4 do
        if #bySuit[s] >= 5 then
            local inSuit = {}
            for _, r in ipairs(bySuit[s]) do inSuit[r] = true end
            local high = StraightHigh(inSuit)
            if high then return Value(8, { high }), 8, { high } end
        end
    end
    local groups = {}
    for r = 14, 2, -1 do
        if counts[r] then groups[#groups + 1] = { rank = r, count = counts[r] } end
    end
    table.sort(groups, function(a, b)
        if a.count ~= b.count then return a.count > b.count end
        return a.rank > b.rank
    end)
    local function Kickers(skip, n)
        local list = {}
        for r = 14, 2, -1 do
            if counts[r] and not skip[r] then
                list[#list + 1] = r
                if #list == n then break end
            end
        end
        return list
    end
    if groups[1].count == 4 then
        local k = Kickers({ [groups[1].rank] = true }, 1)
        return Value(7, { groups[1].rank, k[1] }), 7, { groups[1].rank, k[1] }
    end
    if groups[1].count == 3 and groups[2] and groups[2].count >= 2 then
        return Value(6, { groups[1].rank, groups[2].rank }), 6, { groups[1].rank, groups[2].rank }
    end
    for s = 1, 4 do
        if #bySuit[s] >= 5 then
            local list = bySuit[s]
            table.sort(list, function(a, b) return a > b end)
            local top = { list[1], list[2], list[3], list[4], list[5] }
            return Value(5, top), 5, top
        end
    end
    local high = StraightHigh(present)
    if high then return Value(4, { high }), 4, { high } end
    if groups[1].count == 3 then
        local k = Kickers({ [groups[1].rank] = true }, 2)
        local ranks = { groups[1].rank, k[1], k[2] }
        return Value(3, ranks), 3, ranks
    end
    if groups[1].count == 2 and groups[2] and groups[2].count == 2 then
        local k = Kickers({ [groups[1].rank] = true, [groups[2].rank] = true }, 1)
        local ranks = { groups[1].rank, groups[2].rank, k[1] }
        return Value(2, ranks), 2, ranks
    end
    if groups[1].count == 2 then
        local k = Kickers({ [groups[1].rank] = true }, 3)
        local ranks = { groups[1].rank, k[1], k[2], k[3] }
        return Value(1, ranks), 1, ranks
    end
    local ranks = Kickers({}, 5)
    return Value(0, ranks), 0, ranks
end

-- "Pair of Aces", "Two pair, Kings and Sevens", "Flush, Queen high".
function holdem.HandName(category, ranks)
    local n, p = NAMES, PLURAL
    if category == 8 then
        return ranks[1] == 14 and "Royal flush" or ("Straight flush, " .. n[ranks[1] - 1] .. " high")
    elseif category == 7 then
        return "Four of a kind, " .. p[ranks[1] - 1]
    elseif category == 6 then
        return "Full house, " .. p[ranks[1] - 1] .. " over " .. p[ranks[2] - 1]
    elseif category == 5 then
        return "Flush, " .. n[ranks[1] - 1] .. " high"
    elseif category == 4 then
        return "Straight, " .. n[ranks[1] - 1] .. " high"
    elseif category == 3 then
        return "Three of a kind, " .. p[ranks[1] - 1]
    elseif category == 2 then
        return "Two pair, " .. p[ranks[1] - 1] .. " and " .. p[ranks[2] - 1]
    elseif category == 1 then
        return "Pair of " .. p[ranks[1] - 1]
    end
    return "High card, " .. n[ranks[1] - 1]
end

function holdem.Describe(cards)
    if #cards < 2 then return nil end
    local _, category, ranks = holdem.Best(cards)
    return holdem.HandName(category, ranks)
end

-- Seats -----------------------------------------------------------------------

local function Has(list, seat)
    for _, s in ipairs(list) do
        if s == seat then return true end
    end
    return false
end

-- The next seat round the table from this one that passes the test.
local function NextSeat(state, seat, test)
    for step = 1, state.seats do
        local s = (seat + step - 1) % state.seats + 1
        if Has(state.active, s) and (not test or test(s)) then return s end
    end
end

local function InHand(state)
    local list = {}
    for _, s in ipairs(state.active) do
        if state.inHand[s] then list[#list + 1] = s end
    end
    return list
end

local function CanAct(state, s)
    return state.inHand[s] and not state.allIn[s]
end

holdem.InHand = InHand

local function Put(state, seat, amount)
    amount = math.min(amount, state.stacks[seat])
    state.stacks[seat] = state.stacks[seat] - amount
    state.bet[seat] = state.bet[seat] + amount
    state.put[seat] = state.put[seat] + amount
    if state.stacks[seat] == 0 then state.allIn[seat] = true end
    return amount
end

-- Pots ------------------------------------------------------------------------

-- The main pot and side pots from what everyone has put in this hand. Folded
-- chips stay in, but only players still in the hand can win them.
function holdem.Pots(state)
    local levels, seen = {}, {}
    for _, s in ipairs(InHand(state)) do
        local level = state.put[s]
        if state.allIn[s] and level > 0 and not seen[level] then
            seen[level] = true
            levels[#levels + 1] = level
        end
    end
    local top = 0
    for s = 1, state.seats do top = math.max(top, state.put[s] or 0) end
    if not seen[top] then levels[#levels + 1] = top end
    table.sort(levels)
    local pots, floor = {}, 0
    for _, level in ipairs(levels) do
        local amount, eligible = 0, {}
        for s = 1, state.seats do
            local put = state.put[s] or 0
            amount = amount + math.max(0, math.min(put, level) - floor)
            if state.inHand[s] and put >= level then eligible[#eligible + 1] = s end
        end
        if amount > 0 then
            if #eligible == 0 and #pots > 0 then
                pots[#pots].amount = pots[#pots].amount + amount
            else
                pots[#pots + 1] = { amount = amount, eligible = eligible }
            end
        end
        floor = level
    end
    return pots
end

function holdem.PotTotal(state)
    local total = 0
    for s = 1, state.seats do total = total + (state.put[s] or 0) end
    return total
end

-- The hand's flow -------------------------------------------------------------

local STREETS = { pre = "flop", flop = "turn", turn = "river" }
local DEAL = { flop = 3, turn = 1, river = 1 }

local function ResetRound(state)
    for s = 1, state.seats do
        state.bet[s], state.acted[s], state.noRaise[s] = 0, false, false
    end
    state.cur, state.minRaise = 0, state.bb
end

local function EndHand(state)
    local busted = {}
    for _, s in ipairs(state.active) do
        if state.stacks[s] == 0 then busted[#busted + 1] = s end
    end
    for _, s in ipairs(busted) do
        for i, a in ipairs(state.active) do
            if a == s then table.remove(state.active, i) break end
        end
        state.out[#state.out + 1] = s
    end
    state.phase, state.deal, state.turn = "deal", 0, nil
    if #state.active == 1 then
        state.result = { winner = state.active[1], reason = "chips" }
    elseif #state.active == 0 then
        state.result = { abandoned = true }
    end
end

-- Pays out every pot to the best hand among the players who can win it.
local function Settle(state)
    local board = holdem.Split(state.board)
    local scores, names = {}, {}
    for _, s in ipairs(InHand(state)) do
        local cards = holdem.Split(state.shown[s] or "")
        for _, c in ipairs(board) do cards[#cards + 1] = c end
        local value, category, ranks = holdem.Best(cards)
        scores[s], names[s] = value, holdem.HandName(category, ranks)
    end
    local summary = { pots = {}, show = true }
    for _, pot in ipairs(holdem.Pots(state)) do
        local best, winners = -1, {}
        for _, s in ipairs(pot.eligible) do
            if scores[s] > best then
                best, winners = scores[s], { s }
            elseif scores[s] == best then
                winners[#winners + 1] = s
            end
        end
        -- Split evenly; any odd chip goes to the first winner left of the button.
        table.sort(winners, function(a, b)
            return (a - state.button - 1) % state.seats < (b - state.button - 1) % state.seats
        end)
        local share = math.floor(pot.amount / #winners)
        local odd = pot.amount - share * #winners
        for i, s in ipairs(winners) do
            state.stacks[s] = state.stacks[s] + share + (i <= odd and 1 or 0)
        end
        summary.pots[#summary.pots + 1] = { amount = pot.amount, winners = winners, name = names[winners[1]] }
    end
    state.last = summary
    EndHand(state)
end

local function Showdown(state)
    state.phase, state.deal = "show", 0
    state.turn = NextSeat(state, state.button, function(s) return state.inHand[s] and not state.shown[s] end)
end

local function Uncontested(state, winner)
    local total = holdem.PotTotal(state)
    state.stacks[winner] = state.stacks[winner] + total
    state.last = { pots = { { amount = total, winners = { winner } } }, show = false }
    EndHand(state)
end

local function CountActing(state)
    local n = 0
    for _, s in ipairs(state.active) do
        if CanAct(state, s) then n = n + 1 end
    end
    return n
end

local function RoundDone(state)
    local acting = 0
    for _, s in ipairs(state.active) do
        if CanAct(state, s) then
            acting = acting + 1
            if state.bet[s] < state.cur then return false end
        end
    end
    if acting <= 1 then return true end
    for _, s in ipairs(state.active) do
        if CanAct(state, s) and not state.acted[s] then return false end
    end
    return true
end

local function NextStreet(state)
    ResetRound(state)
    if state.phase == "river" then
        Showdown(state)
        return
    end
    state.phase = STREETS[state.phase]
    state.deal = DEAL[state.phase]
    state.turn = DEALER
end

-- After any action: end the hand, move to the next player, or close the round.
local function Advance(state, from)
    local left = InHand(state)
    if #left == 1 then
        Uncontested(state, left[1])
        return
    end
    if RoundDone(state) then
        NextStreet(state)
        return
    end
    state.turn = NextSeat(state, from, function(s)
        return CanAct(state, s) and (not state.acted[s] or state.bet[s] < state.cur)
    end)
end

local function BlindsFor(state)
    local level = math.floor((state.hand - 1) / LEVEL_HANDS)
    if state.mode ~= "tourney" then level = 0 end
    local sb = math.floor(state.baseBlind * 2 ^ level + 0.5)
    return sb, sb * 2
end

local function StartHand(state)
    state.hand = state.hand + 1
    state.sb, state.bb = BlindsFor(state)
    state.button = state.button and NextSeat(state, state.button) or
        (Has(state.active, state.first) and state.first or NextSeat(state, state.first))
    state.board, state.last, state.dealt = "", nil, {}
    for s = 1, state.seats do
        state.inHand[s], state.allIn[s], state.put[s], state.shown[s] = Has(state.active, s), false, 0, nil
    end
    ResetRound(state)
    local sbSeat, bbSeat
    if #state.active == 2 then
        sbSeat = state.button
        bbSeat = NextSeat(state, sbSeat)
    else
        sbSeat = NextSeat(state, state.button)
        bbSeat = NextSeat(state, sbSeat)
    end
    state.sbSeat, state.bbSeat = sbSeat, bbSeat
    local seat = state.button
    for _ = 1, #state.active do
        seat = NextSeat(state, seat)
        state.dealt[#state.dealt + 1] = seat
    end
    Put(state, sbSeat, state.sb)
    Put(state, bbSeat, state.bb)
    state.cur, state.minRaise = state.bb, state.bb
    state.phase, state.deal = "pre", 0
    state.turn = NextSeat(state, bbSeat, function(s) return CanAct(state, s) end)
    if not state.turn or RoundDone(state) then
        Advance(state, bbSeat)
    end
end

-- Moves -----------------------------------------------------------------------
-- Players: "f" fold, "k" check, "c" call, "r<to>" bet or raise to this round's
-- total, "s<cards><salt>" show at showdown. The dealer: "d<locks>" deal a hand,
-- "b<cards>" the board cards for the street.
--
-- Each player's two cards travel privately from the dealer, with a salt only
-- that player gets. The deal itself carries a lock for every seat: a hash of
-- the cards and the salt. Showing cards that don't match the lock isn't a
-- legal move, so nobody can show a hand they weren't dealt.

local SALT = 8
local CHARS = "abcdefghijklmnopqrstuvwxyz0123456789"

local function Lock(cards, salt, key)
    local text = cards .. ":" .. salt .. ":" .. key
    local a, b = 7, 11
    for i = 1, #text do
        local c = text:byte(i)
        a = (a * 131 + c) % 16777213
        b = (b * 257 + c * 7 + i) % 16777199
    end
    return string.format("%06x%06x", a, b)
end
holdem.Lock = Lock

local function ValidCards(state, text, count)
    if type(text) ~= "string" or #text ~= count * 2 then return false end
    local used = {}
    for _, c in ipairs(holdem.Split(state.board)) do used[c] = true end
    for s = 1, state.seats do
        for _, c in ipairs(holdem.Split(state.shown[s] or "")) do used[c] = true end
    end
    for _, c in ipairs(holdem.Split(text)) do
        if not holdem.Card(c) or used[c] then return false end
        used[c] = true
    end
    return true
end

function holdem.New(seatCount, first, seed, active, mode, rules)
    rules = rules or {}
    local chips = tonumber(rules.chips) or 1000
    local state = {
        seats = seatCount, active = {}, stacks = {}, inHand = {}, allIn = {}, bet = {}, put = {}, acted = {},
        noRaise = {}, shown = {}, out = {}, dealt = {}, board = "", hand = 0, phase = "deal", deal = 0,
        first = first or 1, mode = mode == "tourney" and "tourney" or "cash", baseBlind = tonumber(rules.blinds) or 10,
        key = tostring(seed or 0), cur = 0, minRaise = 0, sb = 0, bb = 0, locks = {},
    }
    for seat = 1, seatCount do
        if not active or active[seat] then
            state.active[#state.active + 1] = seat
            state.stacks[seat] = chips
        end
        state.bet[seat], state.put[seat] = 0, 0
    end
    state.sb, state.bb = BlindsFor({ hand = 1, mode = state.mode, baseBlind = state.baseBlind })
    return state
end

function holdem.Turn(state)
    if state.result then return nil end
    if state.phase == "deal" or state.deal > 0 then return DEALER end
    return state.turn
end

function holdem.ToCall(state, seat)
    return math.min(state.cur - state.bet[seat], state.stacks[seat])
end

-- The smallest and largest totals a player may bet or raise to this round, or nil.
function holdem.RaiseRange(state, seat)
    if state.noRaise[seat] or state.stacks[seat] + state.bet[seat] <= state.cur then return nil end
    local most = state.stacks[seat] + state.bet[seat]
    local least = math.min(state.cur + state.minRaise, most)
    if state.cur == 0 then least = math.min(state.bb, most) end
    return least, most
end

local BETTING = { pre = true, flop = true, turn = true, river = true }

local function HandKey(state)
    return state.key .. "-" .. state.hand
end

function holdem.Legal(state, seat, move)
    if holdem.Turn(state) ~= seat or type(move) ~= "string" then return false end
    if state.phase == "deal" then
        if move == "d" then return true end
        local locks = move:match("^d([%x,]+)$")
        if not locks then return false end
        local count = 0
        for _ in (locks .. ","):gmatch("([^,]*),") do count = count + 1 end
        return count == state.seats
    end
    if state.deal > 0 then
        return move:sub(1, 1) == "b" and ValidCards(state, move:sub(2), state.deal)
    end
    if state.phase == "show" then
        if move:sub(1, 1) ~= "s" or not ValidCards(state, move:sub(2, 5), 2) then return false end
        local lock = state.locks[seat]
        if not lock then return #move == 5 end
        local salt = move:sub(6)
        return #salt == SALT and Lock(move:sub(2, 5), salt, HandKey(state)) == lock
    end
    if not BETTING[state.phase] or not CanAct(state, seat) then return false end
    if move == "f" then return true end
    if move == "k" then return state.bet[seat] == state.cur end
    if move == "c" then return state.bet[seat] < state.cur end
    local to = tonumber(move:match("^r(%d+)$"))
    if not to then return false end
    local least, most = holdem.RaiseRange(state, seat)
    return least ~= nil and to >= least and to <= most
end

function holdem.Apply(state, seat, move)
    state.action = nil
    if move:sub(1, 1) == "d" then
        StartHand(state)
        state.locks = {}
        local s = 0
        for lock in (move:sub(2) .. ","):gmatch("([^,]*),") do
            s = s + 1
            if lock ~= "" and s <= state.seats then state.locks[s] = lock end
        end
        return
    end
    local kind = move:sub(1, 1)
    if kind == "b" then
        state.board = state.board .. move:sub(2)
        state.deal = 0
        if CountActing(state) <= 1 then
            NextStreet(state)
        else
            state.turn = NextSeat(state, state.button, function(s) return CanAct(state, s) end)
        end
        return
    end
    if kind == "s" then
        state.shown[seat] = move:sub(2, 5)
        local nextSeat = NextSeat(state, seat, function(s) return state.inHand[s] and not state.shown[s] end)
        if nextSeat then
            state.turn = nextSeat
        else
            Settle(state)
        end
        return
    end
    local street = state.phase
    if move == "f" then
        state.inHand[seat] = false
        state.action = { seat = seat, kind = "fold" }
    elseif move == "k" then
        state.action = { seat = seat, kind = "check" }
    elseif move == "c" then
        local amount = Put(state, seat, state.cur - state.bet[seat])
        state.action = { seat = seat, kind = state.allIn[seat] and "allin" or "call", amount = amount }
    else
        local to = tonumber(move:sub(2))
        local raise = to - state.cur
        local wasBet = state.cur == 0
        Put(state, seat, to - state.bet[seat])
        if raise >= state.minRaise or wasBet then
            state.minRaise = math.max(raise, state.minRaise)
            for s = 1, state.seats do
                if s ~= seat then state.acted[s], state.noRaise[s] = false, false end
            end
        else
            -- An all-in short of a full raise doesn't reopen the betting for
            -- anyone who has already acted: they may only call or fold.
            for s = 1, state.seats do
                if s ~= seat and state.acted[s] then state.noRaise[s], state.acted[s] = true, false end
            end
        end
        state.cur = math.max(state.cur, to)
        state.action = { seat = seat, kind = state.allIn[seat] and "allin" or (wasBet and "bet" or "raise"), amount = to }
    end
    state.action.street = street
    state.acted[seat] = true
    Advance(state, seat)
end

-- A player who leaves folds and is out; the game goes on while two remain.
function holdem.Drop(state, seat)
    if state.result or not Has(state.active, seat) then return state.result end
    local wasTurn = holdem.Turn(state) == seat and BETTING[state.phase] and state.deal == 0
    state.inHand[seat] = false
    for i, s in ipairs(state.active) do
        if s == seat then table.remove(state.active, i) break end
    end
    state.out[#state.out + 1] = seat
    if #state.active == 1 then
        local winner = state.active[1]
        state.stacks[winner] = state.stacks[winner] + holdem.PotTotal(state)
        state.result = { winner = winner, reason = "alone" }
        return state.result
    end
    if BETTING[state.phase] and state.deal == 0 then
        if wasTurn or #InHand(state) <= 1 or RoundDone(state) then Advance(state, seat) end
    elseif state.phase == "show" and state.turn == seat then
        Showdown(state)
        if not state.turn then Settle(state) end
    end
    return state.result
end

function holdem.Result(state)
    return state.result
end

local REASONS = { chips = "Won every chip at the table.", alone = "Everyone else left." }

function holdem.ResultReason(result)
    return result and REASONS[result.reason]
end

function holdem.SeatName(state, seat)
    if not Has(state.active, seat) then return "Out" end
    return string.format("%d chips", state.stacks[seat] or 0)
end

function holdem.Note(state)
    if state.result then return nil end
    if state.mode == "tourney" then
        return string.format("Blinds %d / %d", state.sb, state.bb)
    end
end

-- The dealer's deck ------------------------------------------------------------
-- Kept on the dealer's own character, one per hand, and never sent.

local function Decks()
    ns.charDB = ns.charDB or {}
    ns.charDB.holdem = ns.charDB.holdem or {}
    return ns.charDB.holdem
end

local function DeckKey(state)
    return HandKey(state)
end

local function Shuffled()
    local deck = holdem.Deck()
    for i = #deck, 2, -1 do
        local j = math.random(i)
        deck[i], deck[j] = deck[j], deck[i]
    end
    return table.concat(deck)
end

local function Salts()
    local out = {}
    for i = 1, holdem.seats * SALT do
        local c = math.random(#CHARS)
        out[i] = CHARS:sub(c, c)
    end
    return table.concat(out)
end

local function Prune(store)
    local now = time and time() or 0
    for k, entry in pairs(store) do
        if now - (entry.at or 0) > KEEP_DECKS then store[k] = nil end
    end
    return now
end

-- The dealer shuffles once per hand, as it deals; a /reload finds the same deck again.
function holdem.DealerDeck(state)
    local decks = Decks()
    local key = DeckKey(state)
    if not decks[key] then
        decks[key] = { cards = Shuffled(), salts = Salts(), at = Prune(decks) }
    end
    return decks[key].cards
end

local function DealtIndex(state, seat)
    for i, s in ipairs(state.dealt) do
        if s == seat then return i end
    end
end

-- Cards the dealer sent this player privately, kept on their own character.
local function Received()
    ns.charDB = ns.charDB or {}
    ns.charDB.holdemHole = ns.charDB.holdemHole or {}
    return ns.charDB.holdemHole
end

function holdem.Receive(key, hand, seat, cards, salt)
    if not cards or not cards:match("^%w%w%w%w$") or not salt or #salt ~= SALT or not tonumber(seat) then
        return false
    end
    local store = Received()
    store[key .. "-" .. hand] = { seat = tonumber(seat), cards = cards, salt = salt, at = Prune(store) }
    return true
end

-- What the dealer sends one player: their two cards and their salt.
function holdem.Deal(state, seat)
    local deck = Decks()[DeckKey(state)]
    local index = DealtIndex(state, seat)
    if not deck or not index then return nil end
    return deck.cards:sub(index * 4 - 3, index * 4), deck.salts and deck.salts:sub(index * SALT - SALT + 1, index * SALT)
end

-- A player's two cards and salt, when this client knows them.
function holdem.Hole(state, seat)
    local cards, salt = holdem.Deal(state, seat)
    if cards then return cards, salt end
    local mine = Received()[DeckKey(state)]
    if mine and mine.seat == seat and DealtIndex(state, seat) then return mine.cards, mine.salt end
end

-- The next board cards: burn one, then three for the flop, one each after.
local function BoardFrom(state)
    local deck = holdem.DealerDeck(state)
    local shown = #state.board / 2
    local burns = shown == 0 and 1 or (shown == 3 and 2 or 3)
    local start = #state.dealt * 2 + shown + burns
    return deck:sub(start * 2 + 1, (start + state.deal) * 2)
end
holdem.BoardFrom = BoardFrom

function holdem.Automatic(state, seat)
    if state.result or holdem.Turn(state) ~= seat then return false end
    return state.phase == "deal" or state.deal > 0 or state.phase == "show"
end

-- A finished hand stays on the table a moment before the next deal.
function holdem.AutoWait(state)
    if state.phase == "deal" and state.last then return state.last.show and 5 or 2.5 end
    if state.deal > 0 then return CountActing(state) <= 1 and 1.4 or 0.8 end
    return 0.9
end

-- The dealer deals the next hand with a lock on every seat's cards.
local function DealMove(state)
    local next = holdem.Load(holdem.Save(state))
    StartHand(next)
    holdem.DealerDeck(next)
    local locks = {}
    for s = 1, state.seats do
        local cards, salt = holdem.Deal(next, s)
        locks[s] = cards and Lock(cards, salt, HandKey(next)) or ""
    end
    return "d" .. table.concat(locks, ",")
end

function holdem.AutoMove(state, seat)
    if state.phase == "deal" then
        return DealMove(state)
    elseif state.deal > 0 then
        return "b" .. BoardFrom(state)
    elseif state.phase == "show" then
        local cards, salt = holdem.Hole(state, seat)
        return cards and ("s" .. cards .. (salt or "")) or nil
    end
end

-- Saving ----------------------------------------------------------------------
-- seats;active;stacks;first;mode;baseBlind;key;hand;button;phase;deal;turn;cur;minRaise;
-- sb;bb;sbSeat;bbSeat;inHand;allIn;bet;put;acted;noRaise;board;shown;dealt;out;last;result;locks

local function Flags(state, field)
    local out = {}
    for s = 1, state.seats do out[s] = state[field][s] and "1" or "0" end
    return table.concat(out)
end

local function Numbers(state, field)
    local out = {}
    for s = 1, state.seats do out[s] = tostring(state[field][s] or 0) end
    return table.concat(out, ",")
end

local function List(list)
    local out = {}
    for i, v in ipairs(list) do out[i] = tostring(v) end
    return #out > 0 and table.concat(out, ",") or "-"
end

local function SaveLast(last)
    if not last then return "-" end
    local pots = {}
    for i, pot in ipairs(last.pots) do
        pots[i] = pot.amount .. ":" .. table.concat(pot.winners, ".") .. ":" .. (pot.name or "")
    end
    return (last.show and "s" or "f") .. table.concat(pots, "/")
end

local function LoadLast(text)
    if text == "-" then return nil end
    local last = { show = text:sub(1, 1) == "s", pots = {} }
    for pot in (text:sub(2) .. "/"):gmatch("([^/]*)/") do
        local amount, winners, name = pot:match("^(%d+):([%d%.]+):(.*)$")
        if not amount then return nil end
        local list = {}
        for w in winners:gmatch("%d+") do list[#list + 1] = tonumber(w) end
        last.pots[#last.pots + 1] = { amount = tonumber(amount), winners = list, name = name ~= "" and name or nil }
    end
    return last
end

local function LockList(state)
    local out, any = {}, false
    for s = 1, state.seats do
        out[s] = state.locks and state.locks[s] or ""
        any = any or out[s] ~= ""
    end
    return any and table.concat(out, ",") or "-"
end

function holdem.Save(state)
    local shown = {}
    for s = 1, state.seats do shown[s] = state.shown[s] or "" end
    local result = "-"
    if state.result then
        result = state.result.winner and ("w" .. state.result.winner .. "," .. state.result.reason) or "a"
    end
    return table.concat({
        state.seats, List(state.active), Numbers(state, "stacks"), state.first, state.mode, state.baseBlind, state.key,
        state.hand, state.button or 0, state.phase, state.deal, state.turn or 0, state.cur, state.minRaise, state.sb,
        state.bb, state.sbSeat or 0, state.bbSeat or 0, Flags(state, "inHand"), Flags(state, "allIn"),
        Numbers(state, "bet"), Numbers(state, "put"), Flags(state, "acted"), Flags(state, "noRaise"),
        state.board ~= "" and state.board or "-", table.concat(shown, ","), List(state.dealt), List(state.out),
        SaveLast(state.last), result, LockList(state),
    }, ";")
end

local PHASES = { deal = true, pre = true, flop = true, turn = true, river = true, show = true }

function holdem.Load(text)
    if type(text) ~= "string" then return nil end
    local f = {}
    for field in (text .. ";"):gmatch("([^;]*);") do f[#f + 1] = field end
    local seats = tonumber(f[1])
    if (#f ~= 30 and #f ~= 31) or not seats or seats < 2 or seats > 6 or not PHASES[f[10]] then return nil end
    local state = {
        seats = seats, active = {}, stacks = {}, first = tonumber(f[4]), mode = f[5], baseBlind = tonumber(f[6]),
        key = f[7], hand = tonumber(f[8]), button = tonumber(f[9]), phase = f[10], deal = tonumber(f[11]),
        turn = tonumber(f[12]), cur = tonumber(f[13]), minRaise = tonumber(f[14]), sb = tonumber(f[15]),
        bb = tonumber(f[16]), sbSeat = tonumber(f[17]), bbSeat = tonumber(f[18]), inHand = {}, allIn = {}, bet = {},
        put = {}, acted = {}, noRaise = {}, shown = {}, board = f[25] == "-" and "" or f[25], dealt = {}, out = {},
        locks = {},
    }
    if f[31] and f[31] ~= "-" then
        local s = 0
        for lock in (f[31] .. ","):gmatch("([^,]*),") do
            s = s + 1
            if lock ~= "" and s <= seats then state.locks[s] = lock end
        end
    end
    if state.button == 0 then state.button = nil end
    if state.turn == 0 then state.turn = nil end
    if f[2] ~= "-" then
        for s in f[2]:gmatch("%d+") do state.active[#state.active + 1] = tonumber(s) end
    end
    local function ReadNumbers(text, field)
        local i = 0
        for v in (text .. ","):gmatch("([^,]*),") do
            i = i + 1
            state[field][i] = tonumber(v) or 0
        end
        return i == seats
    end
    local function ReadFlags(text, field)
        if #text ~= seats then return false end
        for i = 1, seats do state[field][i] = text:sub(i, i) == "1" end
        return true
    end
    if not (ReadNumbers(f[3], "stacks") and ReadFlags(f[19], "inHand") and ReadFlags(f[20], "allIn")
        and ReadNumbers(f[21], "bet") and ReadNumbers(f[22], "put") and ReadFlags(f[23], "acted")
        and ReadFlags(f[24], "noRaise")) then
        return nil
    end
    local i = 0
    for v in (f[26] .. ","):gmatch("([^,]*),") do
        i = i + 1
        state.shown[i] = v ~= "" and v or nil
    end
    if f[27] ~= "-" then
        for s in f[27]:gmatch("%d+") do state.dealt[#state.dealt + 1] = tonumber(s) end
    end
    if f[28] ~= "-" then
        for s in f[28]:gmatch("%d+") do state.out[#state.out + 1] = tonumber(s) end
    end
    state.last = LoadLast(f[29])
    local winner, reason = f[30]:match("^w(%d+),(%a+)$")
    if winner then
        state.result = { winner = tonumber(winner), reason = reason }
    elseif f[30] == "a" then
        state.result = { abandoned = true }
    end
    if not state.first or not state.hand or not state.deal or not state.cur then return nil end
    return state
end

holdem.rules = {
    { "Hands, best first", "Royal flush, straight flush, four of a kind, full house, flush, straight, three of a kind, two pair, pair, high card." },
    { "Casual or tournament", "In a casual game the blinds stay where they start, and the game goes on until one player has every chip. In a tournament the blinds double every " .. LEVEL_HANDS .. " hands, so the game always comes to an end." },
    { "Odds coach", "Shows your chance to win and whether a call is worth it. The host decides if the table allows it, and a bulb marks who's using it." },
}

ns.RegisterGame("holdem", holdem)
