local _, ns = ...
local tricks, dealer = ns.tricks, ns.dealer

-- Hearts for four. Every heart taken costs a point and the queen of spades
-- thirteen; the lowest score when someone reaches the target wins. Cards come
-- privately from the dealer, as in Spades. Passed cards go out masked with the
-- passer's own salt, which only the passer and the dealer know: the dealer
-- reads them and hands the three on to their new owner. Every salt is shown
-- when the hand ends, so everyone can check every pass and every card played.
local hearts = {
    name = "Hearts",
    icon = "game-hearts",
    version = 1,
    seats = 4,
    minSeats = 2,
    tableRules = {
        { key = "early", label = "Points on the first trick", short = "First trick", default = false,
          on = "Points on trick one", off = "Clean first trick", house = true,
          help = "Hearts and the queen of spades can be thrown on the very first trick." },
        { key = "jack", label = "Jack of diamonds", short = "Jack -10", default = false, on = "Jack is -10",
          off = "No jack", house = true,
          help = "Whoever takes the jack of diamonds knocks 10 off their score." },
        { key = "moon", label = "Shooting the moon", short = "Moon", default = "add", house = true,
          choices = { { "add", "Others +26" }, { "take", "You -26" } },
          help = "Take every heart and the queen and you shoot the moon: everyone else gets 26, or you take 26 off." },
        { key = "target", label = "Game to", short = "Game to", default = "100", house = true,
          choices = { { "50", "50" }, { "100", "100" } },
          help = "The game ends when someone reaches this. Lowest score wins." },
    },
}

local DEALER = 1
local HAND = 13
local SALT = dealer.SALT
local PASS = { 1, 3, 2, 0 }
local SUITS = "cdhs"
local RANKS = "23456789TJQKA"

local rules = tricks.Rules({})
hearts.Rules = function() return rules end

local function NextSeat(seat)
    return seat % 4 + 1
end

local function HandKey(state)
    return state.key .. "-" .. state.hand
end
hearts.HandKey = HandKey

-- How far this hand's cards go: 1 left, 3 right, 2 across, 0 they stay.
function hearts.Direction(state)
    return PASS[(state.hand - 1) % 4 + 1]
end

function hearts.PassTo(state, seat)
    return (seat - 1 + hearts.Direction(state)) % 4 + 1
end

function hearts.PassFrom(state, seat)
    return (seat - 1 - hearts.Direction(state)) % 4 + 1
end

function hearts.Plays(state)
    local list = {}
    for seat, card in state.history:gmatch("(%d)(%w%w)") do list[#list + 1] = { seat = tonumber(seat), card = card } end
    return list
end

function hearts.Trick(state)
    local plays = hearts.Plays(state)
    local trick = {}
    for i = #plays - (#plays % 4) + 1, #plays do trick[#trick + 1] = plays[i] end
    return trick
end

function hearts.LastTrick(state)
    local plays = hearts.Plays(state)
    local done = #plays - (#plays % 4)
    if done == 0 then return nil end
    local trick = { plays[done - 3], plays[done - 2], plays[done - 1], plays[done] }
    return trick, rules:Winner(trick)
end

local function Played(state)
    local seen = {}
    for _, play in ipairs(hearts.Plays(state)) do seen[play.card] = play.seat end
    return seen
end

-- What a card costs whoever takes it.
function hearts.Points(state, card)
    if card:sub(2, 2) == "h" then return 1 end
    if card == "Qs" then return 13 end
    if card == "Jd" and state.jack then return -10 end
    return 0
end

local function IsPoints(card)
    return card:sub(2, 2) == "h" or card == "Qs"
end

-- Whether a card may be played from this hand. count: cards already played
-- this hand; early: points allowed on the first trick.
function hearts.CanPlay(hand, card, trick, broken, count, early)
    local held = false
    for _, c in ipairs(hand) do
        if c == card then held = true break end
    end
    if not held then return false end
    if count == 0 then return card == "2c" end
    if #trick == 0 then
        if card:sub(2, 2) ~= "h" or broken then return true end
        for _, c in ipairs(hand) do
            if c:sub(2, 2) ~= "h" then return false end
        end
        return true
    end
    local led = trick[1].card:sub(2, 2)
    if card:sub(2, 2) == led then return true end
    if rules:HasSuit(hand, led) then return false end
    if early or count >= 4 or not IsPoints(card) then return true end
    for _, c in ipairs(hand) do
        if not IsPoints(c) then return false end
    end
    return true
end

function hearts.Playable(state, hand)
    local trick, count = hearts.Trick(state), #hearts.Plays(state)
    local list = {}
    for _, card in ipairs(hand) do
        if hearts.CanPlay(hand, card, trick, state.broken, count, state.early) then list[#list + 1] = card end
    end
    return list
end

-- Masked passes -----------------------------------------------------------------

local function Index(card)
    local r, s = RANKS:find(card:sub(1, 1), 1, true), SUITS:find(card:sub(2, 2), 1, true)
    if not r or not s then return nil end
    return (s - 1) * 13 + r - 1
end

local function CardAt(index)
    local s, r = math.floor(index / 13) + 1, index % 13 + 1
    return RANKS:sub(r, r) .. SUITS:sub(s, s)
end

local function Stream(salt, key, i)
    return tonumber(dealer.Lock(salt, "pass" .. i, key):sub(1, 4), 16) % 52
end

function hearts.Mask(cards, salt, key)
    local out = {}
    for i, card in ipairs(tricks.Split(cards)) do
        local index = Index(card)
        if not index then return nil end
        out[i] = string.format("%02x", (index + Stream(salt, key, i)) % 52)
    end
    return table.concat(out)
end

function hearts.Unmask(mask, salt, key)
    if type(mask) ~= "string" or #mask ~= 6 or type(salt) ~= "string" then return nil end
    local out = {}
    for i = 1, 3 do
        local value = tonumber(mask:sub(i * 2 - 1, i * 2), 16)
        if not value or value >= 52 then return nil end
        out[i] = CardAt((value - Stream(salt, key, i)) % 52)
    end
    return table.concat(out)
end

-- Starting --------------------------------------------------------------------

function hearts.New(_, first, seed, active, _, options)
    options = options or {}
    local state = {
        seats = 4, key = tostring(seed or 0), early = options.early == true, jack = options.jack == true,
        moon = options.moon == "take" and "take" or "add", target = tonumber(options.target) or 100,
        hand = 0, first = first or 1, phase = "deal", history = "", broken = false,
        active = {}, jester = {}, passes = {}, locks = {}, revealed = {}, cheat = {}, points = {}, scores = {},
    }
    for seat = 1, 4 do
        if not active or active[seat] then
            state.active[#state.active + 1] = seat
        else
            state.jester[seat] = true
        end
        state.points[seat], state.scores[seat] = 0, 0
    end
    return state
end

local function StartHand(state)
    state.hand = state.hand + 1
    state.dealer = state.dealer and NextSeat(state.dealer) or state.first
    state.history, state.broken, state.last, state.starter = "", false, nil, nil
    for seat = 1, 4 do
        state.passes[seat], state.locks[seat], state.revealed[seat], state.cheat[seat] = nil, nil, nil, false
        state.points[seat] = 0
    end
    if hearts.Direction(state) == 0 then
        state.phase, state.turn = "start", nil
    else
        state.phase, state.turn = "pass", NextSeat(state.dealer)
    end
end

function hearts.Turn(state)
    if state.result then return nil end
    if state.phase == "deal" or state.phase == "start" then return DEALER end
    if state.jester[state.turn] then return DEALER end
    return state.turn
end

function hearts.Actor(state)
    if state.result or state.phase == "deal" or state.phase == "start" then return nil end
    return state.turn
end

-- Checking shown hands ------------------------------------------------------------

local function ValidHand(text)
    if type(text) ~= "string" or #text ~= HAND * 2 then return false end
    local seen = {}
    for _, card in ipairs(tricks.Split(text)) do
        if not Index(card) or seen[card] then return false end
        seen[card] = true
    end
    return true
end

local function Without(list, cards)
    local out, gone = {}, {}
    for _, card in ipairs(tricks.Split(cards)) do gone[card] = true end
    for _, card in ipairs(list) do
        if not gone[card] then out[#out + 1] = card end
    end
    return out
end

-- Whether a seat's pass is three different cards from the thirteen it was dealt.
local function FairPass(state, seat, cards, salt)
    local out = hearts.Unmask(state.passes[seat], salt, HandKey(state))
    if not out then return nil end
    local held, seen = {}, {}
    for _, card in ipairs(tricks.Split(cards)) do held[card] = true end
    for _, card in ipairs(tricks.Split(out)) do
        if not held[card] or seen[card] then return nil end
        seen[card] = true
    end
    return out
end

-- A seat's thirteen after the pass, from shown hands and salts: nil when its
-- own pass wasn't three of its own cards.
local function AfterPass(state, seat, shown)
    local dealt = tricks.Split(shown[seat].cards)
    if hearts.Direction(state) == 0 then return dealt end
    local out = FairPass(state, seat, shown[seat].cards, shown[seat].salt)
    local from = hearts.PassFrom(state, seat)
    local got = shown[from] and hearts.Unmask(state.passes[from], shown[from].salt, HandKey(state))
    if not out or not got then return nil end
    local hand = Without(dealt, out)
    for _, card in ipairs(tricks.Split(got)) do hand[#hand + 1] = card end
    return hand
end

-- Replays the hand for one seat: every card played was held, suits were
-- followed, hearts weren't led early, and the first trick stayed clean.
function hearts.Honest(state, seat, shown)
    local hand = AfterPass(state, seat, shown)
    if not hand then return false end
    local broken, trick, count = false, {}, 0
    for _, play in ipairs(hearts.Plays(state)) do
        if play.seat == seat then
            if not hearts.CanPlay(hand, play.card, trick, broken, count, state.early) then return false end
            for i, card in ipairs(hand) do
                if card == play.card then table.remove(hand, i) break end
            end
        end
        if play.card:sub(2, 2) == "h" then broken = true end
        trick[#trick + 1] = play
        count = count + 1
        if #trick == 4 then trick = {} end
    end
    return true
end

-- Scoring -----------------------------------------------------------------------

local function Taken(state)
    local taken = { {}, {}, {}, {} }
    local plays = hearts.Plays(state)
    for i = 4, #plays, 4 do
        local trick = { plays[i - 3], plays[i - 2], plays[i - 1], plays[i] }
        local winner = rules:Winner(trick)
        for _, play in ipairs(trick) do table.insert(taken[winner], play.card) end
    end
    return taken
end

local function Score(state)
    local taken = Taken(state)
    local delta, moon = {}, nil
    for seat = 1, 4 do
        local count, queen, total = 0, false, 0
        for _, card in ipairs(taken[seat]) do
            total = total + hearts.Points(state, card)
            if card:sub(2, 2) == "h" then count = count + 1 end
            if card == "Qs" then queen = true end
        end
        if state.cheat[seat] then
            total = 26
        elseif count == 13 and queen then
            moon = seat
        end
        delta[seat] = total
    end
    if moon then
        local jack = delta[moon] - 26
        for seat = 1, 4 do
            if seat == moon then
                delta[seat] = state.moon == "take" and (jack - 26) or jack
            elseif state.moon ~= "take" then
                delta[seat] = delta[seat] + 26
            end
        end
    end
    for seat = 1, 4 do state.scores[seat] = state.scores[seat] + delta[seat] end
    state.last = { delta = delta, moon = moon }
    hearts.Ending(state)
end
hearts.Score = Score

-- Someone at the target ends the game, unless the lowest score is shared.
function hearts.Ending(state)
    local top, low, best, tied = -math.huge, math.huge, nil, false
    for seat = 1, 4 do
        local score = state.scores[seat]
        top = math.max(top, score)
        if score < low then
            low, best, tied = score, seat, false
        elseif score == low then
            tied = true
        end
    end
    if top >= state.target and not tied then
        state.result = { winner = best, reason = "target" }
    end
end

-- Moves ---------------------------------------------------------------------------
-- The dealer: "d<locks>" deals, "s<seat>" names who holds the two of clubs,
-- "v<seat><cards><salt>" calls off a hand where a seat passed cards it wasn't
-- dealt, showing that seat's deal so everyone can see it.
-- Players: "x<mask>" pass three cards, masked; "p<card>" play a card;
-- "r<cards><salt>" show the hand you were dealt once the tricks are in.
-- The dealer moves for a Jester seat as "j<seat><move>".

local function LegalFor(state, seat, move)
    local kind = move:sub(1, 1)
    if state.phase == "pass" then
        if not move:match("^x%x%x%x%x%x%x$") then return false end
        for i = 2, 6, 2 do
            if tonumber(move:sub(i, i + 1), 16) >= 52 then return false end
        end
        return true
    elseif state.phase == "play" then
        if kind ~= "p" then return false end
        local card = move:sub(2)
        if #card ~= 2 or not Index(card) or Played(state)[card] then return false end
        if state.history == "" then return card == "2c" end
        return true
    elseif state.phase == "show" then
        if kind ~= "r" then return false end
        local hand, salt = move:sub(2, 1 + HAND * 2), move:sub(2 + HAND * 2)
        if not ValidHand(hand) or #salt ~= SALT then return false end
        local lock = state.locks[seat]
        return lock ~= nil and dealer.Lock(hand, salt, HandKey(state)) == lock
    end
    return false
end

function hearts.Legal(state, seat, move)
    if hearts.Turn(state) ~= seat or type(move) ~= "string" then return false end
    if state.phase == "deal" then
        local locks = move:match("^d([%x,]*)$")
        if not locks then return false end
        local count = 0
        for lock in (locks .. ","):gmatch("([^,]*),") do
            if #lock ~= 12 then return false end
            count = count + 1
        end
        return count == 4
    end
    if state.phase == "start" then
        local who = tonumber(move:match("^s(%d)$"))
        if who then return who >= 1 and who <= 4 end
        local seat_, cards, salt = move:match("^v(%d)(%w+)(%w%w%w%w%w%w%w%w)$")
        seat_ = tonumber(seat_)
        if not seat_ or seat_ < 1 or seat_ > 4 or not state.passes[seat_] or not ValidHand(cards)
            or dealer.Lock(cards, salt, HandKey(state)) ~= state.locks[seat_] then
            return false
        end
        return FairPass(state, seat_, cards, salt) == nil
    end
    if state.jester[state.turn] then
        local target, inner = move:match("^j(%d)(.+)$")
        return tonumber(target) == state.turn and LegalFor(state, state.turn, inner)
    end
    return LegalFor(state, seat, move)
end

local function Shown(state)
    local shown = {}
    for seat = 1, 4 do
        local text = state.revealed[seat]
        if text then shown[seat] = { cards = text:sub(1, HAND * 2), salt = text:sub(HAND * 2 + 1) } end
    end
    return shown
end

local function ApplyFor(state, seat, move)
    local kind = move:sub(1, 1)
    if kind == "x" then
        state.passes[seat] = move:sub(2)
        state.action = { seat = seat, kind = "pass" }
        state.turn = NextSeat(seat)
        if state.passes[state.turn] then state.phase, state.turn = "start", nil end
        return
    end
    if kind == "p" then
        local card = move:sub(2)
        state.history = state.history .. seat .. card
        if card:sub(2, 2) == "h" and not state.broken then
            state.broken = true
            state.action = { seat = seat, kind = "play", card = card, broke = true }
        else
            state.action = { seat = seat, kind = "play", card = card }
        end
        if #hearts.Trick(state) == 0 then
            local trick, winner = hearts.LastTrick(state)
            for _, play in ipairs(trick) do
                state.points[winner] = state.points[winner] + hearts.Points(state, play.card)
            end
            state.action.took = winner
            state.turn = winner
            if #hearts.Plays(state) == 52 then
                state.phase, state.turn = "show", NextSeat(state.dealer)
            end
            return
        end
        state.turn = NextSeat(seat)
        return
    end
    if kind == "r" then
        state.revealed[seat] = move:sub(2)
        state.action = { seat = seat, kind = "show" }
        state.turn = NextSeat(seat)
        if state.revealed[state.turn] then
            local shown = Shown(state)
            for s = 1, 4 do state.cheat[s] = not hearts.Honest(state, s, shown) end
            state.phase, state.turn = "deal", nil
            Score(state)
        end
    end
end

function hearts.Apply(state, seat, move)
    state.action = nil
    local kind = move:sub(1, 1)
    if kind == "d" and state.phase == "deal" then
        StartHand(state)
        local s = 0
        for lock in (move:sub(2) .. ","):gmatch("([^,]*),") do
            s = s + 1
            if s <= 4 then state.locks[s] = lock end
        end
        state.action = { kind = "deal", pass = hearts.Direction(state) }
        return
    end
    if kind == "v" and state.phase == "start" then
        local bad = tonumber(move:sub(2, 2))
        local delta = { 0, 0, 0, 0 }
        delta[bad] = 26
        state.scores[bad] = state.scores[bad] + 26
        state.cheat[bad] = true
        state.last = { delta = delta, void = bad }
        state.phase, state.turn = "deal", nil
        hearts.Ending(state)
        state.action = { kind = "void", seat = bad }
        return
    end
    if kind == "s" and state.phase == "start" then
        state.starter = tonumber(move:sub(2))
        state.phase, state.turn = "play", state.starter
        state.action = { kind = "start", seat = state.starter }
        return
    end
    if state.jester[state.turn] then
        local target, inner = move:match("^j(%d)(.+)$")
        return ApplyFor(state, tonumber(target), inner)
    end
    return ApplyFor(state, seat, move)
end

function hearts.Drop(state, seat)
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

function hearts.Result(state)
    return state.result
end

hearts.resignLeaves = true

-- Low wins: the winner's points against the score that ended the game.
function hearts.ResultLine(state, result)
    if not result.winner then return nil end
    local high = 0
    for seat = 1, 4 do high = math.max(high, state.scores[seat]) end
    return state.scores[result.winner] .. " points to " .. high
end

function hearts.ResignResult(state, seat)
    local best
    for s = 1, 4 do
        if s ~= seat and (not best or state.scores[s] < state.scores[best]) then best = s end
    end
    return { winner = best, resigned = seat }
end

-- The dealer's deck and the cards each seat holds ---------------------------------

function hearts.DealerDeck(state)
    return dealer.Deck("hearts", HandKey(state), function()
        return { cards = dealer.Shuffled(rules:Deck()), salts = dealer.Salts(4) }
    end)
end

local function Dealt(state, seat)
    local deck = dealer.Store("hearts")[HandKey(state)]
    if not deck or state.hand == 0 then return nil end
    return deck.cards:sub(seat * 26 - 25, seat * 26), deck.salts:sub(seat * SALT - SALT + 1, seat * SALT)
end

local function PassesIn(state)
    if hearts.Direction(state) == 0 then return false end
    return state.phase ~= "deal" and state.phase ~= "pass"
end

-- The three cards coming to a seat, read by the dealer from the passer's mask.
local function Incoming(state, seat)
    local from = hearts.PassFrom(state, seat)
    local _, salt = Dealt(state, from)
    return salt and hearts.Unmask(state.passes[from], salt, HandKey(state))
end

-- What the dealer sends a player: their thirteen, then the three passed to
-- them once every pass is in.
function hearts.Deal(state, seat)
    local cards, salt = Dealt(state, seat)
    if not cards then return nil end
    if PassesIn(state) then
        local got = Incoming(state, seat)
        if not got then return nil end
        cards = cards .. got
    end
    return cards, salt
end

function hearts.Stage(state)
    return PassesIn(state) and "in" or "dealt"
end

local function Received()
    return dealer.Store("heartsHole")
end

function hearts.Receive(key, hand, seat, cards, salt)
    if type(cards) ~= "string" or (#cards ~= HAND * 2 and #cards ~= HAND * 2 + 6) or not cards:match("^%w+$")
        or type(salt) ~= "string" or #salt ~= SALT or not tonumber(seat) or not tonumber(hand) then
        return false
    end
    local entry = Received()[key .. "-" .. hand]
    if entry and entry.seat == tonumber(seat) and #entry.cards > #cards then return true end
    dealer.Keep(Received(), key .. "-" .. hand, { seat = tonumber(seat), cards = cards, salt = salt })
    return true
end

-- A seat's dealt thirteen, salt and the three passed to it (once known), when
-- this client knows them.
function hearts.Hole(state, seat)
    local cards, salt = Dealt(state, seat)
    if cards then return cards, salt, PassesIn(state) and Incoming(state, seat) or nil end
    local mine = Received()[HandKey(state)]
    if not mine or mine.seat ~= seat then return nil end
    local dealt = mine.cards:sub(1, HAND * 2)
    if state.locks[seat] and dealer.Lock(dealt, mine.salt, HandKey(state)) ~= state.locks[seat] then return nil end
    local got = #mine.cards > HAND * 2 and mine.cards:sub(HAND * 2 + 1) or nil
    return dealt, mine.salt, got
end

function hearts.Held(state, seat)
    local cards, _, got = hearts.Hole(state, seat)
    return cards ~= nil and (got ~= nil or not PassesIn(state))
end

-- The cards a seat holds now, when this client knows them.
function hearts.Hand(state, seat)
    local cards, salt, got = hearts.Hole(state, seat)
    if not cards then return nil end
    local hand = tricks.Split(cards)
    local passing = hearts.Direction(state) ~= 0
    if passing and state.passes[seat] then
        local out = hearts.Unmask(state.passes[seat], salt, HandKey(state))
        if out then hand = Without(hand, out) end
    end
    if PassesIn(state) then
        if not got then return nil end
        for _, card in ipairs(tricks.Split(got)) do hand[#hand + 1] = card end
    end
    local played = Played(state)
    local left = {}
    for _, card in ipairs(hand) do
        if played[card] == nil then left[#left + 1] = card end
    end
    return left
end

-- The three cards a seat passed, when this client knows its salt.
function hearts.Passed(state, seat)
    local _, salt = hearts.Hole(state, seat)
    return salt and state.passes[seat] and hearts.Unmask(state.passes[seat], salt, HandKey(state))
end

function hearts.PassMove(state, seat, cards)
    local _, salt = hearts.Hole(state, seat)
    local mask = salt and hearts.Mask(cards, salt, HandKey(state))
    return mask and ("x" .. mask)
end

function hearts.Owed(state, seat)
    return state.hand > 0 and state.phase ~= "deal" and not state.result
end

-- The dealer deals, names the leader and moves for Jester seats; every player
-- shows their hand once the tricks are in.
function hearts.Automatic(state, seat)
    if state.result or hearts.Turn(state) ~= seat then return false end
    return state.phase == "deal" or state.phase == "start" or state.phase == "show" or state.jester[state.turn] == true
end

function hearts.AutoWait(state)
    if state.phase == "deal" then return state.last and 4 or 1 end
    if state.phase == "start" then return 0.6 end
    if state.phase == "show" then return 0.5 end
    if state.phase == "play" and #hearts.Trick(state) == 0 and state.history ~= "" then
        return 1.6 + (state.hand + #state.history) % 4 * 0.15
    end
    return 1.1 + (state.hand + #state.history) % 5 * 0.15
end

function hearts.ShowMove(state, seat)
    local cards, salt = hearts.Hole(state, seat)
    return cards and ("r" .. cards .. salt) or nil
end

local function DealMove(state)
    local next = hearts.Load(hearts.Save(state))
    StartHand(next)
    hearts.DealerDeck(next)
    local locks = {}
    for seat = 1, 4 do
        local cards, salt = Dealt(next, seat)
        locks[seat] = dealer.Lock(cards, salt, HandKey(next))
    end
    return "d" .. table.concat(locks, ",")
end

-- Who leads: whoever holds the two of clubs now. A pass of cards the passer
-- wasn't dealt calls the hand off instead.
local function StartMove(state)
    if hearts.Direction(state) ~= 0 then
        for seat = 1, 4 do
            local cards, salt = Dealt(state, seat)
            if cards and not FairPass(state, seat, cards, salt) then return "v" .. seat .. cards .. salt end
        end
    end
    for seat = 1, 4 do
        local hand = hearts.Hand(state, seat)
        for _, card in ipairs(hand or {}) do
            if card == "2c" then return "s" .. seat end
        end
    end
end

function hearts.AutoMove(state, seat)
    if state.phase == "deal" then return DealMove(state) end
    if state.phase == "start" then return StartMove(state) end
    local actor = state.turn
    if state.jester[actor] then
        local move = state.phase == "show" and hearts.ShowMove(state, actor) or hearts.Choose(state, actor, "normal")
        return move and ("j" .. actor .. move)
    end
    if state.phase == "show" then return hearts.ShowMove(state, seat) end
end

-- Saving ------------------------------------------------------------------------
-- 4;early;jack;moon;target;key;hand;first;dealer;phase;turn;broken;starter;active;
-- jester;passes;locks;revealed;cheat;points;scores;history;last;result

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

function hearts.Save(state)
    local last = "-"
    if state.last then
        last = Join(state.last.delta, tostring) .. "," .. (state.last.moon or 0) .. "," .. (state.last.void or 0)
    end
    local result = "-"
    if state.result then
        result = state.result.abandoned and "a" or ("w" .. state.result.winner .. "." .. (state.result.reason or ""))
    end
    return table.concat({
        4, state.early and 1 or 0, state.jack and 1 or 0, state.moon, state.target, state.key, state.hand,
        state.first, state.dealer or 0, state.phase, state.turn or 0, state.broken and 1 or 0, state.starter or 0,
        #state.active > 0 and table.concat(state.active, ",") or "-", Flags(state.jester),
        Join(state.passes, Text), Join(state.locks, Text), Join(state.revealed, Text), Flags(state.cheat),
        Join(state.points, tostring), Join(state.scores, tostring), state.history ~= "" and state.history or "-",
        last, result,
    }, ";")
end

local PHASES = { deal = true, pass = true, start = true, play = true, show = true }

function hearts.Load(text)
    if type(text) ~= "string" then return nil end
    local f = {}
    for field in (text .. ";"):gmatch("([^;]*);") do f[#f + 1] = field end
    if #f ~= 24 or f[1] ~= "4" or not PHASES[f[10]] or (f[4] ~= "add" and f[4] ~= "take") then return nil end
    local state = {
        seats = 4, early = f[2] == "1", jack = f[3] == "1", moon = f[4], target = tonumber(f[5]), key = f[6],
        hand = tonumber(f[7]), first = tonumber(f[8]), dealer = tonumber(f[9]), phase = f[10],
        turn = tonumber(f[11]), broken = f[12] == "1", starter = tonumber(f[13]),
        active = {}, passes = {}, locks = {}, revealed = {}, points = {}, scores = {},
        history = f[22] == "-" and "" or f[22],
    }
    if not state.target or not state.hand or not state.first or not state.dealer or not state.turn
        or not state.starter then
        return nil
    end
    if state.dealer == 0 then state.dealer = nil end
    if state.turn == 0 then state.turn = nil end
    if state.starter == 0 then state.starter = nil end
    if f[14] ~= "-" then
        for seat in f[14]:gmatch("%d") do state.active[#state.active + 1] = tonumber(seat) end
    end
    state.jester, state.cheat = ReadFlags(f[15]), ReadFlags(f[19])
    if not state.jester or not state.cheat then return nil end
    local passes, locks, revealed = Fields(f[16]), Fields(f[17]), Fields(f[18])
    local points, scores = Fields(f[20]), Fields(f[21])
    if #passes ~= 4 or #locks ~= 4 or #revealed ~= 4 or #points ~= 4 or #scores ~= 4 then return nil end
    for seat = 1, 4 do
        state.passes[seat] = passes[seat] ~= "" and passes[seat] or nil
        state.locks[seat] = locks[seat] ~= "" and locks[seat] or nil
        state.revealed[seat] = revealed[seat] ~= "" and revealed[seat] or nil
        state.points[seat], state.scores[seat] = tonumber(points[seat]), tonumber(scores[seat])
        if not state.points[seat] or not state.scores[seat] then return nil end
    end
    if f[23] ~= "-" then
        local list = Fields(f[23])
        if #list ~= 6 then return nil end
        state.last = { delta = {} }
        for seat = 1, 4 do
            state.last.delta[seat] = tonumber(list[seat])
            if not state.last.delta[seat] then return nil end
        end
        local moon = tonumber(list[5])
        state.last.moon = moon ~= 0 and moon or nil
        local void = tonumber(list[6])
        state.last.void = void ~= 0 and void or nil
    end
    local winner, reason = f[24]:match("^w(%d)%.(%a*)$")
    if winner then
        state.result = { winner = tonumber(winner), reason = reason ~= "" and reason or nil }
    elseif f[24] == "a" then
        state.result = { abandoned = true }
    end
    return state
end

hearts.rules = {
    { "The idea", "Don't take hearts. Each heart you take is a point, and the queen of spades is 13. Lowest score wins." },
    { "Passing", "Before each hand you pass three cards: left, then right, then across, then a hand with no passing." },
    { "Playing", "Whoever holds the 2 of clubs leads it. Follow suit if you can. You can't lead a heart until one has been played, unless hearts are all you have. No points on the first trick." },
    { "Shooting the moon", "Take all 13 hearts and the queen and everyone else gets 26 instead of you." },
    { "Winning", "When someone reaches 100, the lowest score wins. If two tie for lowest, play goes on." },
    { "House rules", "The host can turn these on: points allowed on the first trick, the jack of diamonds at -10, shooting the moon as -26 for you, and a game to 50." },
    { "Fair play", "When a hand ends, everyone's cards and passes are shown and checked. A player who played a card they didn't hold, or didn't follow suit, takes 26 for the hand." },
}

ns.RegisterGame("hearts", hearts)
