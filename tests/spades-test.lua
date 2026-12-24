-- Spades rules tests. Run from the addon folder: texlua tests/spades-test.lua

local ROOT = (arg and arg[0] and arg[0]:match("^(.-)tests[/\\]")) or ""
local ns = { charDB = {} }
for _, file in ipairs({ "Games.lua", "games/Dealer.lua", "games/Tricks.lua", "games/Spades.lua", "games/SpadesBot.lua" }) do
    assert(loadfile(ROOT .. file))("MaliGuildGames", ns)
end
local S, tricks, dealer = ns.games.spades, ns.tricks, ns.dealer

local passed, failed = 0, 0
local function Test(name, fn)
    local ok, err = pcall(fn)
    if ok then
        passed = passed + 1
        print("ok    " .. name)
    else
        failed = failed + 1
        print("FAIL  " .. name .. "\n      " .. tostring(err))
    end
end

local function Check(condition, message)
    if not condition then error(message, 2) end
end

local function Play(state, seat, move)
    Check(S.Legal(state, seat, move), "illegal for seat " .. tostring(seat) .. ": " .. tostring(move)
        .. " (phase " .. state.phase .. ", turn " .. tostring(state.turn) .. ")")
    S.Apply(state, seat, move)
end

-- Deals with a deck we choose: seat 1 gets the first 13 cards, and so on.
local function Rig(state, cards)
    local next = S.Load(S.Save(state))
    next.hand = next.hand + 1
    dealer.Store("spades")[S.HandKey(next)] = { cards = cards, salts = dealer.Salts(4), at = time and time() or 0 }
    Play(state, 1, S.AutoMove(state, 1))
end

-- Whoever is to move does what Jester would; the dealer deals and shows.
local function Step(state, level)
    local seat = S.Turn(state)
    if S.Automatic(state, seat) then
        Play(state, seat, S.AutoMove(state, seat))
    else
        Play(state, seat, S.Bot(S.Load(S.Save(state)), seat, level))
    end
end

local function Game(mode, rules, level, active)
    local state = S.New(4, 1, math.random(1, 1e6), active, mode, rules)
    for _ = 1, 20000 do
        if state.result then return state end
        Step(state, level)
    end
    error("the game never ended")
end

Test("tricks: trumps beat the led suit, and the best of the led suit wins otherwise", function()
    local rules = tricks.Rules({ trump = "s" })
    local function P(...)
        local list = {}
        for i, card in ipairs({ ... }) do list[i] = { seat = i, card = card } end
        return list
    end
    Check(rules:Winner(P("Kh", "Ah", "2h", "Qh")) == 2, "the ace of the led suit should win")
    Check(rules:Winner(P("Kh", "Ah", "2s", "Qh")) == 3, "a trump should win")
    Check(rules:Winner(P("Kh", "Ad", "3c", "Qh")) == 1, "an off-suit ace shouldn't win")
    Check(rules:Winner(P("Kh", "3s", "As", "Qh")) == 3, "the higher trump should win")
end)

Test("tricks: follow suit when you can, and no leading spades until they're broken", function()
    local rules = tricks.Rules({ trump = "s" })
    local hand = { "Ah", "3h", "Kd", "2s" }
    local led = { { seat = 1, card = "9h" } }
    Check(rules:CanPlay(hand, "3h", led, false) and not rules:CanPlay(hand, "Kd", led, false), "must follow hearts")
    Check(not rules:CanPlay(hand, "2s", led, false), "trumped while holding hearts")
    Check(rules:CanPlay({ "Kd", "2s" }, "2s", led, false), "couldn't trump when out of hearts")
    Check(not rules:CanPlay(hand, "2s", {}, false) and rules:CanPlay(hand, "2s", {}, true), "the broken rule")
    Check(rules:CanPlay({ "2s", "9s" }, "2s", {}, false), "couldn't lead spades with nothing else")
    Check(not rules:CanPlay(hand, "Qc", {}, true), "played a card it doesn't hold")
end)

Test("tricks: jokers and deuce high", function()
    local plain = tricks.Rules({ trump = "s" })
    Check(#plain:Deck() == 52, "plain deck")
    local jokers = tricks.Rules({ trump = "s", jokers = true, deuce = true })
    local deck = jokers:Deck()
    local has = {}
    for _, card in ipairs(deck) do has[card] = true end
    Check(#deck == 52 and has.BJ and has.LJ and not has["2c"] and not has["2d"], "the joker deck")
    Check(jokers:Suit("BJ") == "s" and jokers:IsTrump("LJ"), "jokers aren't spades")
    Check(jokers:Rank("BJ") > jokers:Rank("LJ") and jokers:Rank("LJ") > jokers:Rank("2s")
        and jokers:Rank("2s") > jokers:Rank("As"), "the order Big Joker, Little Joker, deuce, ace")
    local deuce = tricks.Rules({ trump = "s", deuce = true })
    Check(deuce:Rank("2s") > deuce:Rank("As") and deuce:Rank("2h") < deuce:Rank("3h"), "deuce high is spades only")
    local sorted = plain:Sort({ "2s", "Ah", "3d", "Kc", "4h" })
    Check(table.concat(sorted) == "3dKc4hAh2s", "a hand sorts suits apart, spades last: " .. table.concat(sorted))
end)

Test("bidding: in turn from the dealer's left, then the dealer's left leads", function()
    local state = S.New(4, 2, 7)
    Play(state, 1, S.AutoMove(state, 1))
    Check(state.dealer == 2 and state.phase == "bid" and state.turn == 3, "first bid isn't left of the dealer")
    Check(not S.Legal(state, 3, "b0") and not S.Legal(state, 3, "b14") and not S.Legal(state, 3, "b03"), "odd bids allowed")
    Play(state, 3, "b3")
    Play(state, 4, "bn")
    Play(state, 1, "b4")
    Check(S.Turn(state) == 2 and not S.Legal(state, 3, "b2"), "out of turn")
    Play(state, 2, "b2")
    Check(state.phase == "play" and state.turn == 3, "play didn't start left of the dealer")
    Check(state.bids[4] == "n" and state.bids[1] == 4, "bids not kept")
end)

Test("minimum bid and blind nil", function()
    local state = S.New(4, 1, 7, nil, "solo", { least = "3", blind = true })
    Play(state, 1, S.AutoMove(state, 1))
    Check(not S.Legal(state, 2, "b3"), "bid before looking at a blind nil table")
    Check(S.Legal(state, 2, "bB") and S.Legal(state, 2, "l"), "no blind nil or look")
    Check(not S.Owed(state, 2), "cards owed before looking")
    Play(state, 2, "l")
    Check(S.Owed(state, 2) and not S.Legal(state, 2, "bB"), "blind nil after looking")
    Check(not S.Legal(state, 2, "b2") and S.Legal(state, 2, "b3") and S.Legal(state, 2, "bn"), "the minimum")
    Play(state, 2, "bn")
    Play(state, 3, "bB")
    Check(state.bids[3] == "B" and not S.Owed(state, 3), "blind nil showed the cards during bidding")
    Play(state, 4, "l")
    Play(state, 4, "b5")
    Play(state, 1, "l")
    Play(state, 1, "b3")
    Check(state.phase == "play" and S.Owed(state, 3), "the blind bidder never gets the cards")
end)

Test("scoring: bids, sets, bags, nil and blind nil", function()
    local state = S.New(4, 1, 7)
    state.bids = { 4, 4, "n", "B" }
    state.taken = { 5, 3, 0, 1 }
    S.Score(state)
    Check(state.scores[1] == 41 and state.bags[1] == 1, "made bid with a bag: " .. state.scores[1])
    Check(state.scores[2] == -40, "set: " .. state.scores[2])
    Check(state.scores[3] == 100, "nil made: " .. state.scores[3])
    Check(state.scores[4] == -199 and state.bags[4] == 1, "blind nil failed, its trick a bag: " .. state.scores[4])
    state.bags[1] = 8
    state.bids = { 3, 4, 3, 3 }
    state.taken = { 6, 4, 2, 1 }
    S.Score(state)
    Check(state.bags[1] == 1 and state.scores[1] == 41 + 30 + 3 - 100 and state.last[1].penalty,
        "ten bags didn't cost 100: " .. state.scores[1])
end)

Test("scoring: partners add their bids, and a nil partner's tricks are only bags", function()
    local state = S.New(4, 1, 7, nil, "partners")
    state.bids = { 4, "n", 3, 5 }
    state.taken = { 5, 1, 3, 4 }
    S.Score(state)
    Check(state.scores[1] == 71 and state.bags[1] == 1, "side 1 made 7 with a bag: " .. state.scores[1])
    Check(state.scores[2] == -149, "nil failed and partner set, with the nil's trick a bag: " .. state.scores[2])
    Check(state.bags[2] == 1, "the nil's trick isn't a bag")
end)

Test("the game ends at the target, and a tie at the top plays on", function()
    local state = S.New(4, 1, 7, nil, "partners", { target = "300" })
    state.scores = { 250, 200 }
    state.bids, state.taken = { 5, 3, 1, 3 }, { 5, 3, 2, 3 }
    S.Score(state)
    Check(state.result and state.result.winner == 1 and state.result.with == 3, "side 1 should win at 311")
    local tie = S.New(4, 1, 7, nil, "solo", { target = "300" })
    tie.scores = { 270, 270, 0, 0 }
    tie.bids, tie.taken = { 3, 3, 4, 3 }, { 3, 3, 4, 3 }
    S.Score(tie)
    Check(not tie.result, "a tie at 300 ended the game")
end)

Test("a whole hand: tricks, shown hands checked against the locks, and the score", function()
    local state = S.New(4, 4, 99)
    local deck = {}
    for _, card in ipairs(tricks.Rules({ trump = "s" }):Deck()) do deck[#deck + 1] = card end
    Rig(state, table.concat(deck))
    for seat = 1, 4 do Check(#S.Hand(state, seat) == 13, "seat " .. seat .. " wasn't dealt 13") end
    while state.phase ~= "deal" do Step(state, "hard") end
    local total = 0
    for seat = 1, 4 do
        total = total + state.taken[seat]
        Check(state.revealed[seat] and not state.cheat[seat], "seat " .. seat .. " wasn't shown or looked like a cheat")
    end
    Check(total == 13 and state.last, "13 tricks and a score")
end)

Test("shown hands: a card never dealt, a renege and an early spade are all caught", function()
    local cards = "2c3c4c5c6c7c8c9cTcJcQcKcAc" .. "2d3d4d5d6d7d8d9dTdJdQdKdAd"
        .. "2h3h4h5h6h7h8h9hThJhQhKhAh" .. "2s3s4s5s6s7s8s9sTsJsQsKsAs"
    local state = S.New(4, 4, 5)
    Rig(state, cards)
    for seat = 1, 4 do Play(state, seat, "b3") end
    state.history = "12d"
    Check(not S.Honest(state, 1, cards:sub(1, 26)), "a diamond from a hand of clubs")
    state.history = "12c23d"
    local swapped = "4c" .. cards:sub(29, 52)
    Check(not S.Honest(state, 2, swapped), "a renege went unseen")
    state.history = "42s"
    Check(S.Honest(state, 4, cards:sub(79, 104)), "leading spades from a hand of only spades is fine")
    local mixed = "2s3s4s5s6s7s8s9sTsJsQsKsAh"
    Check(not S.Honest(state, 4, mixed), "an early spade lead went unseen")
end)

Test("shown hands must match the lock: a made-up hand isn't a legal move", function()
    local state = S.New(4, 1, 11)
    Play(state, 1, S.AutoMove(state, 1))
    while state.phase ~= "show" do Step(state, "normal") end
    local seat = state.turn
    local cards, salt = S.Hole(state, seat)
    Check(S.Legal(state, seat, "r" .. cards .. salt), "the real hand was refused")
    local other = S.Hole(state, seat % 4 + 1)
    Check(not S.Legal(state, seat, "r" .. other .. salt), "someone else's hand was accepted")
    Check(not S.Legal(state, seat, "r" .. cards .. "zzzzzzzz"), "a wrong salt was accepted")
end)

Test("a Jester seat moves through the dealer, and a player who leaves becomes one", function()
    local state = S.New(4, 1, 3, { true, true, nil, true })
    Check(state.jester[3] and #state.active == 3, "the empty seat isn't Jester's")
    Play(state, 1, S.AutoMove(state, 1))
    Play(state, 2, "b2")
    Check(S.Turn(state) == 1 and S.Automatic(state, 1), "Jester's bid isn't the dealer's to make")
    Check(not S.Legal(state, 1, "b3") and not S.Legal(state, 1, "j4b3"), "the dealer bid as itself or the wrong seat")
    local move = S.AutoMove(state, 1)
    Check(move:match("^j3b"), "not a bid for seat 3: " .. tostring(move))
    Play(state, 1, move)
    Check(state.turn == 4 and S.Turn(state) == 4, "seat 4 should bid now")
    S.Drop(state, 4)
    Check(state.jester[4] and S.Turn(state) == 1 and not state.result, "the leaver's seat didn't pass to Jester")
end)

Test("save and load keep every detail, and nonsense is refused", function()
    local state = S.New(4, 2, 21, nil, "partners", { jokers = true, deuce = true, blind = true, least = "2", target = "1000" })
    Play(state, 1, S.AutoMove(state, 1))
    for _ = 1, 30 do Step(state, "normal") end
    local copy = S.Load(S.Save(state))
    Check(copy and S.Save(copy) == S.Save(state), "the save changed on the way back")
    Check(copy.jokers and copy.deuce and copy.blind and copy.least == 2 and copy.target == 1000, "rules lost")
    while state.phase ~= "deal" do Step(state, "normal") end
    copy = S.Load(S.Save(state))
    Check(copy and S.Save(copy) == S.Save(state) and copy.last, "the score lost on the way back")
    Check(not S.Load("nonsense") and not S.Load(S.Save(state):gsub("^4", "5")), "nonsense loaded")
end)

Test("Jester: a weak hand bids nil, a strong one bids high", function()
    local state = S.New(4, 4, 7)
    local strong = "AsKsQsJsAhKhAdKdAc" .. "2c3c4c5c"
    local weak = "2h3h4h5h6h2d3d4d5d6d2s3s7c"
    local used, rest = {}, {}
    for _, card in ipairs(tricks.Split(strong .. weak)) do used[card] = true end
    for _, card in ipairs(tricks.Rules({ trump = "s" }):Deck()) do
        if not used[card] then rest[#rest + 1] = card end
    end
    Rig(state, strong .. weak .. table.concat(rest))
    local bid = S.Choose(state, 1, "hard")
    Check(tonumber(bid:sub(2)) and tonumber(bid:sub(2)) >= 8, "a strong hand bid " .. bid)
    Play(state, 1, bid)
    Check(S.Choose(state, 2, "hard") == "bn", "a weak hand didn't bid nil: " .. tostring(S.Choose(state, 2, "hard")))
end)

Test("Jester plays whole games in every mode and house rule without a bad move", function()
    math.randomseed(17)
    local games = {
        { "solo", {}, "easy" }, { "solo", {}, "hard" }, { "partners", {}, "normal" },
        { "partners", { jokers = true, deuce = true }, "hard" }, { "solo", { blind = true, least = "3" }, "normal" },
        { "partners", { target = "300" }, "easy" },
    }
    for _, g in ipairs(games) do
        local state = Game(g[1], g[2], g[3])
        Check(state.result.winner, "no winner")
        for seat = 1, 4 do Check(not state.cheat[seat], "Jester looked like a cheat") end
    end
end)

Test("Jester makes most of his bids and many of his nils", function()
    math.randomseed(5)
    local made, bids, nilMade, nils = 0, 0, 0, 0
    for _ = 1, 6 do
        local state = S.New(4, 1, math.random(1, 1e6))
        for _ = 1, 8 do
            Play(state, 1, S.AutoMove(state, 1))
            while state.phase ~= "deal" do Step(state, "hard") end
            for seat = 1, 4 do
                if state.bids[seat] == "n" then
                    nils = nils + 1
                    if state.taken[seat] == 0 then nilMade = nilMade + 1 end
                else
                    bids = bids + 1
                    if state.taken[seat] >= state.bids[seat] then made = made + 1 end
                end
            end
            if state.result then break end
        end
    end
    Check(made / bids >= 0.55, string.format("made only %d of %d bids", made, bids))
    Check(nils == 0 or nilMade / nils >= 0.35, string.format("made only %d of %d nils", nilMade, nils))
end)

print(string.format("\n%d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
