local _, ns = ...
local tricks, dealer = ns.tricks, ns.dealer

-- Spades for four. Everyone bids how many tricks they'll take, spades are
-- always trumps, and a side scores ten a trick for making its bid. Each
-- player's thirteen cards come privately from the dealer (the host's addon);
-- the shared state holds only the bids, the cards played and the scores.
-- When a hand ends, every player's addon shows the hand it was dealt, which
-- proves each card played was really held and every suit was followed.
local spades = {
    name = "Spades",
    icon = "game-spades",
    version = 1,
    seats = 4,
    minSeats = 2,
    modes = { { "solo", "Single" }, { "partners", "Teams" } },
    modeLabel = "Play as",
    tableRules = {
        { key = "jokers", label = "Jokers high", default = false, on = "Jokers high", off = "No jokers", house = true,
          help = "Two jokers join as the best spades. The 2 of clubs and 2 of diamonds come out." },
        { key = "deuce", label = "Deuce high", default = false, on = "Deuce high", off = "Ace high", house = true,
          help = "The 2 of spades beats the ace. With jokers in, it ranks just under them." },
        { key = "blind", label = "Blind nil", default = false, on = "Blind nil", off = "No blind nil", house = true,
          help = "Bid 0 before seeing your cards, for 200 either way. Cards stay face down until you bid." },
        { key = "least", label = "Minimum bid", short = "Min bid", default = "0", house = true,
          choices = { { "0", "None" }, { "2", "2" }, { "3", "3" }, { "4", "4" } },
          help = "Every bid except nil has to be at least this many tricks." },
        { key = "target", label = "Game to", short = "Game to", default = "500", house = true,
          choices = { { "300", "300" }, { "500", "500" }, { "1000", "1,000" } },
          help = "The points it takes to win." },
    },
}

local DEALER = 1
local HAND = 13
local SALT = dealer.SALT

local cache = {}

local function Rules(state)
    local key = (state.jokers and "j" or "") .. (state.deuce and "d" or "")
    cache[key] = cache[key] or tricks.Rules({ trump = "s", jokers = state.jokers, deuce = state.deuce })
    return cache[key]
end
spades.Rules = Rules

local function NextSeat(seat)
    return seat % 4 + 1
end

-- Partners sit across from each other: seats 1 and 3, seats 2 and 4.
function spades.Side(state, seat)
    return state.mode == "partners" and (seat - 1) % 2 + 1 or seat
end

function spades.Sides(state)
    return state.mode == "partners" and 2 or 4
end

function spades.Members(state, side)
    if state.mode == "partners" then return { side, side + 2 } end
    return { side }
end

function spades.ResultLine(state, result)
    if not result.winner then return nil end
    local mine, best = spades.Side(state, result.winner), nil
    for side = 1, spades.Sides(state) do
        if side ~= mine and (not best or state.scores[side] > best) then best = state.scores[side] end
    end
    return best and (state.scores[mine] .. " to " .. best) or nil
end

function spades.Partner(state, seat)
    return state.mode == "partners" and (seat + 1) % 4 + 1 or nil
end

local function HandKey(state)
    return state.key .. "-" .. state.hand
end
spades.HandKey = HandKey

-- The cards played this hand, in order: { seat, card }.
function spades.Plays(state)
    local list = {}
    for seat, card in state.history:gmatch("(%d)(%w%w)") do list[#list + 1] = { seat = tonumber(seat), card = card } end
    return list
end

-- The trick on the table: the last plays that don't yet make four.
function spades.Trick(state)
    local plays = spades.Plays(state)
    local trick = {}
    for i = #plays - (#plays % 4) + 1, #plays do trick[#trick + 1] = plays[i] end
    return trick
end

-- The four plays of the last finished trick, and who took it.
function spades.LastTrick(state)
    local plays = spades.Plays(state)
    local done = #plays - (#plays % 4)
    if done == 0 then return nil end
    local trick = { plays[done - 3], plays[done - 2], plays[done - 1], plays[done] }
    return trick, Rules(state):Winner(trick)
end

local function Played(state)
    local seen = {}
    for _, play in ipairs(spades.Plays(state)) do seen[play.card] = play.seat end
    return seen
end

-- Starting --------------------------------------------------------------------

function spades.New(_, first, seed, active, mode, rules)
    rules = rules or {}
    local state = {
        seats = 4, mode = mode == "partners" and "partners" or "solo", key = tostring(seed or 0),
        jokers = rules.jokers == true, deuce = rules.deuce == true, blind = rules.blind == true,
        least = tonumber(rules.least) or 0, target = tonumber(rules.target) or 500,
        hand = 0, first = first or 1, phase = "deal", history = "", broken = false,
        active = {}, jester = {}, bids = {}, looked = {}, taken = {}, locks = {}, revealed = {}, cheat = {},
        scores = {}, bags = {},
    }
    for seat = 1, 4 do
        if not active or active[seat] then
            state.active[#state.active + 1] = seat
        else
            state.jester[seat] = true
        end
        state.taken[seat] = 0
    end
    for side = 1, spades.Sides(state) do state.scores[side], state.bags[side] = 0, 0 end
    return state
end

local function StartHand(state)
    state.hand = state.hand + 1
    state.dealer = state.dealer and NextSeat(state.dealer) or state.first
    state.phase, state.turn = "bid", NextSeat(state.dealer)
    state.history, state.broken, state.last = "", false, nil
    for seat = 1, 4 do
        state.bids[seat], state.looked[seat], state.taken[seat] = nil, false, 0
        state.revealed[seat], state.cheat[seat], state.locks[seat] = nil, false, nil
    end
end

-- Whose move it is. A seat Jester plays at a guild table moves through the
-- dealer, since the dealer's addon is the one that knows its cards.
function spades.Turn(state)
    if state.result then return nil end
    if state.phase == "deal" then return DEALER end
    if state.jester[state.turn] then return DEALER end
    return state.turn
end

-- The seat actually acting, Jester or not.
function spades.Actor(state)
    if state.result or state.phase == "deal" then return nil end
    return state.turn
end

-- Checking a shown hand ---------------------------------------------------------

local function ValidHand(state, text)
    if type(text) ~= "string" or #text ~= HAND * 2 then return false end
    local inDeck, seen = {}, {}
    for _, card in ipairs(Rules(state):Deck()) do inDeck[card] = true end
    for _, card in ipairs(tricks.Split(text)) do
        if not inDeck[card] or seen[card] then return false end
        seen[card] = true
    end
    return true
end

-- Replays the hand to see whether this seat ever played a card it didn't
-- hold, failed to follow suit, or led spades before they were broken.
function spades.Honest(state, seat, hand)
    local rules = Rules(state)
    local left = {}
    for _, card in ipairs(tricks.Split(hand)) do left[#left + 1] = card end
    local broken = false
    local trick = {}
    for _, play in ipairs(spades.Plays(state)) do
        if play.seat == seat then
            if not rules:CanPlay(left, play.card, trick, broken) then return false end
            for i, card in ipairs(left) do
                if card == play.card then table.remove(left, i) break end
            end
        end
        if rules:IsTrump(play.card) then broken = true end
        trick[#trick + 1] = play
        if #trick == 4 then trick = {} end
    end
    return true
end

-- Scoring -----------------------------------------------------------------------

local function Score(state)
    local last = {}
    for side = 1, spades.Sides(state) do
        local contract, took, nilTricks, delta, cheated = 0, 0, 0, 0, false
        local nils = {}
        for _, seat in ipairs(spades.Members(state, side)) do
            local bid = state.bids[seat]
            if bid == "n" or bid == "B" then
                nils[#nils + 1] = seat
                nilTricks = nilTricks + state.taken[seat]
            else
                contract = contract + (bid or 0)
                took = took + state.taken[seat]
            end
            cheated = cheated or state.cheat[seat]
        end
        local over = 0
        if contract > 0 then
            if took >= contract and not cheated then
                delta = delta + 10 * contract
                over = took - contract
            else
                delta = delta - 10 * contract
            end
        else
            over = took
        end
        for _, seat in ipairs(nils) do
            local worth = state.bids[seat] == "B" and 200 or 100
            delta = delta + ((state.taken[seat] == 0 and not cheated) and worth or -worth)
        end
        local bags = cheated and 0 or (over + nilTricks)
        state.bags[side] = state.bags[side] + bags
        delta = delta + bags
        local penalty = false
        if state.bags[side] >= 10 then
            delta = delta - 100
            state.bags[side] = state.bags[side] - 10
            penalty = true
        end
        state.scores[side] = state.scores[side] + delta
        last[side] = { delta = delta, penalty = penalty }
    end
    state.last = last
    local best, top, tied = nil, -math.huge, false
    for side = 1, spades.Sides(state) do
        local score = state.scores[side]
        if score > top then
            best, top, tied = side, score, false
        elseif score == top then
            tied = true
        end
    end
    if top >= state.target and not tied then
        local members = spades.Members(state, best)
        state.result = { winner = members[1], with = members[2], reason = "target" }
    end
end

spades.Score = Score

-- Moves ---------------------------------------------------------------------------
-- The dealer: "d<locks>" deals a hand, with a lock on each seat's cards.
-- Players: "l" look at your cards (blind nil tables), "b<n>" bid n tricks,
-- "bn" nil, "bB" blind nil, "p<card>" play a card, "r<cards><salt>" show
-- the hand you were dealt once all thirteen tricks are in.
-- The dealer moves for a Jester seat as "j<seat><move>".

local function LegalFor(state, seat, move)
    local kind = move:sub(1, 1)
    if state.phase == "bid" then
        if move == "l" then return state.blind and not state.looked[seat] end
        if kind ~= "b" then return false end
        local what = move:sub(2)
        if what == "B" then return state.blind and not state.looked[seat] end
        if state.blind and not state.looked[seat] then return false end
        if what == "n" then return true end
        local n = tonumber(what)
        return n ~= nil and n == math.floor(n) and n >= math.max(1, state.least) and n <= HAND
            and what == tostring(n)
    elseif state.phase == "play" then
        if kind ~= "p" then return false end
        local card = move:sub(2)
        if #card ~= 2 or Played(state)[card] then return false end
        for _, c in ipairs(Rules(state):Deck()) do
            if c == card then return true end
        end
        return false
    elseif state.phase == "show" then
        if kind ~= "r" then return false end
        local hand, salt = move:sub(2, 1 + HAND * 2), move:sub(2 + HAND * 2)
        if not ValidHand(state, hand) then return false end
        local lock = state.locks[seat]
        if not lock then return salt == "" end
        return #salt == SALT and dealer.Lock(hand, salt, HandKey(state)) == lock
    end
    return false
end

function spades.Legal(state, seat, move)
    if spades.Turn(state) ~= seat or type(move) ~= "string" then return false end
    if state.phase == "deal" then
        local locks = move:match("^d([%x,]*)$")
        if not locks then return false end
        local count = 0
        for lock in (locks .. ","):gmatch("([^,]*),") do
            if lock ~= "" and #lock ~= 12 then return false end
            count = count + 1
        end
        return count == 4
    end
    if state.jester[state.turn] then
        local target, inner = move:match("^j(%d)(.+)$")
        return tonumber(target) == state.turn and LegalFor(state, state.turn, inner)
    end
    return LegalFor(state, seat, move)
end

local function ApplyFor(state, seat, move)
    local kind = move:sub(1, 1)
    if move == "l" then
        state.looked[seat] = true
        return
    end
    if kind == "b" then
        local what = move:sub(2)
        state.bids[seat] = (what == "n" or what == "B") and what or tonumber(what)
        state.action = { seat = seat, kind = "bid", bid = state.bids[seat] }
        state.turn = NextSeat(seat)
        if state.bids[state.turn] ~= nil then
            state.phase, state.turn = "play", NextSeat(state.dealer)
        end
        return
    end
    if kind == "p" then
        local card = move:sub(2)
        local rules = Rules(state)
        state.history = state.history .. seat .. card
        if rules:IsTrump(card) then state.broken = true end
        state.action = { seat = seat, kind = "play", card = card }
        local trick = spades.Trick(state)
        if #trick == 0 then
            local _, winner = spades.LastTrick(state)
            state.taken[winner] = state.taken[winner] + 1
            state.action.took = winner
            state.turn = winner
            if #spades.Plays(state) == HAND * 4 then
                state.phase, state.turn = "show", NextSeat(state.dealer)
            end
            return
        end
        state.turn = NextSeat(seat)
        return
    end
    if kind == "r" then
        local hand = move:sub(2, 1 + HAND * 2)
        state.revealed[seat] = hand
        state.cheat[seat] = not spades.Honest(state, seat, hand)
        state.action = { seat = seat, kind = "show", cheat = state.cheat[seat] }
        state.turn = NextSeat(seat)
        if state.revealed[state.turn] then
            state.phase, state.turn = "deal", nil
            Score(state)
        end
    end
end

function spades.Apply(state, seat, move)
    state.action = nil
    if move:sub(1, 1) == "d" then
        StartHand(state)
        local s = 0
        for lock in (move:sub(2) .. ","):gmatch("([^,]*),") do
            s = s + 1
            if lock ~= "" and s <= 4 then state.locks[s] = lock end
        end
        state.action = { kind = "deal" }
        return
    end
    if state.jester[state.turn] then
        local target, inner = move:match("^j(%d)(.+)$")
        return ApplyFor(state, tonumber(target), inner)
    end
    return ApplyFor(state, seat, move)
end

-- A player who leaves hands their seat to Jester and the game plays on.
function spades.Drop(state, seat)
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

function spades.Result(state)
    return state.result
end

-- At guild tables, resigning is leaving: Jester takes the seat and the game goes on.
spades.resignLeaves = true

-- At practice it ends the game, won by the best of the other sides.
function spades.ResignResult(state, seat)
    local mine, best = spades.Side(state, seat), nil
    for side = 1, spades.Sides(state) do
        if side ~= mine and (not best or state.scores[side] > state.scores[best]) then best = side end
    end
    local members = spades.Members(state, best)
    return { winner = members[1], with = members[2], resigned = seat }
end

-- The dealer's deck and the cards each seat holds ---------------------------------

function spades.DealerDeck(state)
    return dealer.Deck("spades", HandKey(state), function()
        return { cards = dealer.Shuffled(Rules(state):Deck()), salts = dealer.Salts(4) }
    end)
end

-- What the dealer sends one player: their thirteen cards and their salt.
function spades.Deal(state, seat)
    local deck = dealer.Store("spades")[HandKey(state)]
    if not deck or state.hand == 0 then return nil end
    return deck.cards:sub(seat * 26 - 25, seat * 26), deck.salts:sub(seat * SALT - SALT + 1, seat * SALT)
end

local function Received()
    return dealer.Store("spadesHole")
end

function spades.Receive(key, hand, seat, cards, salt)
    if type(cards) ~= "string" or not cards:match("^" .. ("%w"):rep(HAND * 2) .. "$") or type(salt) ~= "string"
        or #salt ~= SALT or not tonumber(seat) or not tonumber(hand) then
        return false
    end
    dealer.Keep(Received(), key .. "-" .. hand, { seat = tonumber(seat), cards = cards, salt = salt })
    return true
end

-- A seat's thirteen cards and salt, when this client knows them.
function spades.Hole(state, seat)
    local cards, salt = spades.Deal(state, seat)
    if cards then return cards, salt end
    local mine = Received()[HandKey(state)]
    if mine and mine.seat == seat and (not state.locks[seat]
        or dealer.Lock(mine.cards, mine.salt, HandKey(state)) == state.locks[seat]) then
        return mine.cards, mine.salt
    end
end

-- The cards a seat still holds, when this client knows them.
function spades.Hand(state, seat)
    local cards = spades.Hole(state, seat)
    if not cards then return nil end
    local played = Played(state)
    local left = {}
    for _, card in ipairs(tricks.Split(cards)) do
        if played[card] == nil then left[#left + 1] = card end
    end
    return left
end

-- Whether this seat should hold its cards now: dealt, and on a blind nil
-- table, looked at (a blind nil bid keeps them face down until bidding ends).
function spades.Owed(state, seat)
    if state.hand == 0 or state.phase == "deal" or state.result then return false end
    return not state.blind or state.looked[seat] or state.phase ~= "bid"
end

-- Automatic moves: the dealer deals and moves for Jester seats; every player
-- shows their hand once the tricks are in.
function spades.Automatic(state, seat)
    if state.result or spades.Turn(state) ~= seat then return false end
    return state.phase == "deal" or state.phase == "show" or state.jester[state.turn] == true
end

function spades.AutoWait(state)
    if state.phase == "deal" then return state.last and 4 or 1 end
    if state.phase == "show" then return 0.5 end
    if state.phase == "play" and #spades.Trick(state) == 0 and state.history ~= "" then
        return 1.6 + (state.hand + #state.history) % 4 * 0.15
    end
    return 1.1 + (state.hand + #state.history) % 5 * 0.15
end

function spades.ShowMove(state, seat)
    local cards, salt = spades.Hole(state, seat)
    return cards and ("r" .. cards .. (salt or "")) or nil
end

local function DealMove(state)
    local next = spades.Load(spades.Save(state))
    StartHand(next)
    spades.DealerDeck(next)
    local locks = {}
    for seat = 1, 4 do
        local cards, salt = spades.Deal(next, seat)
        locks[seat] = cards and dealer.Lock(cards, salt, HandKey(next)) or ""
    end
    return "d" .. table.concat(locks, ",")
end

function spades.AutoMove(state, seat)
    if state.phase == "deal" then
        return DealMove(state)
    end
    local actor = state.turn
    if state.jester[actor] then
        local move
        if state.phase == "show" then
            move = spades.ShowMove(state, actor)
        else
            move = spades.Choose(state, actor, "normal")
        end
        return move and ("j" .. actor .. move)
    end
    if state.phase == "show" then
        return spades.ShowMove(state, seat)
    end
end

-- Saving ------------------------------------------------------------------------
-- seats;mode;jokers;deuce;blind;least;target;key;hand;first;dealer;phase;turn;broken;
-- active;jester;bids;looked;taken;history;locks;revealed;cheat;scores;bags;last;result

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

local function Join(list, count, fn)
    local out = {}
    for i = 1, count do out[i] = fn(list[i]) end
    return table.concat(out, ",")
end

local function Fields(text)
    local list = {}
    for field in ((text or "") .. ","):gmatch("([^,]*),") do list[#list + 1] = field end
    return list
end

function spades.Save(state)
    local sides = spades.Sides(state)
    local last = "-"
    if state.last then
        last = Join(state.last, sides, function(entry) return entry.delta .. "." .. (entry.penalty and "1" or "0") end)
    end
    local result = "-"
    if state.result then
        result = state.result.abandoned and "a"
            or ("w" .. state.result.winner .. "." .. (state.result.with or 0) .. "." .. (state.result.reason or ""))
    end
    return table.concat({
        4, state.mode, state.jokers and 1 or 0, state.deuce and 1 or 0, state.blind and 1 or 0, state.least,
        state.target, state.key, state.hand, state.first, state.dealer or 0, state.phase, state.turn or 0,
        state.broken and 1 or 0, #state.active > 0 and table.concat(state.active, ",") or "-", Flags(state.jester),
        Join(state.bids, 4, function(bid) return bid ~= nil and tostring(bid) or "" end), Flags(state.looked),
        Join(state.taken, 4, tostring), state.history ~= "" and state.history or "-",
        Join(state.locks, 4, function(lock) return lock or "" end),
        Join(state.revealed, 4, function(hand) return hand or "" end), Flags(state.cheat),
        Join(state.scores, sides, tostring), Join(state.bags, sides, tostring), last, result,
    }, ";")
end

local PHASES = { deal = true, bid = true, play = true, show = true }

function spades.Load(text)
    if type(text) ~= "string" then return nil end
    local f = {}
    for field in (text .. ";"):gmatch("([^;]*);") do f[#f + 1] = field end
    if #f ~= 27 or f[1] ~= "4" or not PHASES[f[12]] or (f[2] ~= "solo" and f[2] ~= "partners") then return nil end
    local state = {
        seats = 4, mode = f[2], jokers = f[3] == "1", deuce = f[4] == "1", blind = f[5] == "1",
        least = tonumber(f[6]), target = tonumber(f[7]), key = f[8], hand = tonumber(f[9]), first = tonumber(f[10]),
        dealer = tonumber(f[11]), phase = f[12], turn = tonumber(f[13]), broken = f[14] == "1",
        active = {}, bids = {}, taken = {}, locks = {}, revealed = {}, scores = {}, bags = {},
        history = f[20] == "-" and "" or f[20],
    }
    if not state.least or not state.target or not state.hand or not state.first or not state.dealer
        or not state.turn then
        return nil
    end
    if state.dealer == 0 then state.dealer = nil end
    if state.turn == 0 then state.turn = nil end
    if f[15] ~= "-" then
        for seat in f[15]:gmatch("%d") do state.active[#state.active + 1] = tonumber(seat) end
    end
    state.jester, state.looked, state.cheat = ReadFlags(f[16]), ReadFlags(f[18]), ReadFlags(f[23])
    if not state.jester or not state.looked or not state.cheat then return nil end
    local bids, taken, locks, revealed = Fields(f[17]), Fields(f[19]), Fields(f[21]), Fields(f[22])
    if #bids ~= 4 or #taken ~= 4 or #locks ~= 4 or #revealed ~= 4 then return nil end
    for seat = 1, 4 do
        local bid = bids[seat]
        state.bids[seat] = (bid == "n" or bid == "B") and bid or tonumber(bid)
        state.taken[seat] = tonumber(taken[seat]) or 0
        state.locks[seat] = locks[seat] ~= "" and locks[seat] or nil
        state.revealed[seat] = revealed[seat] ~= "" and revealed[seat] or nil
    end
    local sides = spades.Sides(state)
    local scores, bags = Fields(f[24]), Fields(f[25])
    if #scores ~= sides or #bags ~= sides then return nil end
    for side = 1, sides do
        state.scores[side], state.bags[side] = tonumber(scores[side]), tonumber(bags[side])
        if not state.scores[side] or not state.bags[side] then return nil end
    end
    if f[26] ~= "-" then
        state.last = {}
        for side, entry in ipairs(Fields(f[26])) do
            local delta, penalty = entry:match("^(%-?%d+)%.([01])$")
            if not delta then return nil end
            state.last[side] = { delta = tonumber(delta), penalty = penalty == "1" }
        end
    end
    local winner, with, reason = f[27]:match("^w(%d)%.(%d)%.(%a*)$")
    if winner then
        state.result = { winner = tonumber(winner), with = tonumber(with) ~= 0 and tonumber(with) or nil,
            reason = reason ~= "" and reason or nil }
    elseif f[27] == "a" then
        state.result = { abandoned = true }
    end
    return state
end

spades.rules = {
    { "Bidding", "Each player bids how many tricks they'll take. Make your bid and it's worth 10 a trick; fall short and you lose 10 a trick. In Teams, the two bids across the table add up to one." },
    { "Playing", "Follow the suit that was led if you can. Spades are always trumps and beat everything else. You can't lead a spade until one has been played, unless spades are all you have." },
    { "Bidding 0", "Bid 0 (called nil) to take no tricks at all: 100 points if you manage it, minus 100 if you don't." },
    { "Bags", "Every trick over your bid is a bag, worth 1 point. Ten bags cost 100 points, so don't take too many." },
    { "Winning", "The first side to reach the target wins. If two sides tie at the top, play goes on." },
    { "House rules", "The host can turn these on. Jokers high: two jokers join as the best spades. Deuce high: the 2 of spades beats the ace. Blind nil: bid 0 before seeing your cards, for 200 either way. A minimum bid, and a game to 300 or 1,000." },
    { "Fair play", "When a hand ends, everyone's cards are shown and checked against the deal and the cards played. A side that played a card it didn't hold, or didn't follow suit, scores the hand as missed." },
}

ns.RegisterGame("spades", spades)
