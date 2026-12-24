-- Hold'em rules tests. Run from the addon folder: texlua tests/holdem-test.lua

local ROOT = (arg and arg[0] and arg[0]:match("^(.-)tests[/\\]")) or ""
local ns = { charDB = {} }
for _, file in ipairs({ "Games.lua", "games/Dealer.lua", "games/Holdem.lua", "games/HoldemCoach.lua", "games/HoldemBot.lua" }) do
    assert(loadfile(ROOT .. file))("MaliGuildGames", ns)
end
local H = ns.games.holdem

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
    Check(H.Legal(state, seat, move), "illegal for seat " .. tostring(seat) .. ": " .. tostring(move)
        .. " (phase " .. state.phase .. ", turn " .. tostring(H.Turn(state)) .. ")")
    H.Apply(state, seat, move)
end

-- Plays the dealer's and showdown moves until a player has to act.
local function Auto(state)
    while not state.result do
        local seat = H.Turn(state)
        if state.phase == "deal" or not H.Automatic(state, seat) then return end
        Play(state, seat, H.AutoMove(state, seat))
    end
end

local function Value(cards)
    return (H.Best(H.Split(cards)))
end

local function Name(cards)
    return H.Describe(H.Split(cards))
end

-- Deals a hand from a stacked deck: holes by seat, then the five board cards.
local key = 0
local function Deal(state, holes, board)
    Play(state, 1, "d")
    local used, order = {}, {}
    for _, seat in ipairs(state.dealt) do
        local cards = holes[seat]
        order[#order + 1] = cards
        for _, c in ipairs(H.Split(cards)) do used[c] = true end
    end
    local filler = {}
    for _, c in ipairs(H.Deck()) do
        if not used[c] and not board:find(c, 1, true) then filler[#filler + 1] = c end
    end
    local b = H.Split(board)
    local deck = table.concat(order) .. filler[1] .. b[1] .. b[2] .. b[3] .. filler[2] .. b[4] .. filler[3] .. b[5]
    for i = 4, #filler do deck = deck .. filler[i] end
    ns.charDB.holdem = ns.charDB.holdem or {}
    ns.charDB.holdem[state.key .. "-" .. state.hand] = { cards = deck, at = 0 }
end

local function Game(seats, chips, mode, blinds)
    key = key + 1
    local state = H.New(seats, 1, 7000 + key, nil, mode or "cash",
        { chips = tostring(chips or 1000), blinds = tostring(blinds or 10) })
    return state
end

Test("hand ranking: every category, best first", function()
    local hands = {
        "AhKhQhJhTh2c3d", "9s8s7s6s5s2h2d", "QcQdQhQs2c3d4h", "KcKdKh7s7d2c3h", "Ad9d7d4d2d3cKs",
        "Tc9d8h7s6c2d2h", "5c5d5hAs2c9d8h", "KcKdJsJh3c2d9s", "AcAd9s7h5c3d2h", "AcKd9s7h5c3d2h",
    }
    for i = 2, #hands do
        Check(Value(hands[i - 1]) > Value(hands[i]), hands[i - 1] .. " should beat " .. hands[i])
    end
    Check(Name(hands[1]) == "Royal flush", Name(hands[1]))
    Check(Name(hands[2]) == "Straight flush, Nine high", Name(hands[2]))
    Check(Name(hands[3]) == "Four of a kind, Queens", Name(hands[3]))
    Check(Name(hands[4]) == "Full house, Kings over Sevens", Name(hands[4]))
    Check(Name(hands[5]) == "Flush, Ace high", Name(hands[5]))
    Check(Name(hands[6]) == "Straight, Ten high", Name(hands[6]))
    Check(Name(hands[7]) == "Three of a kind, Fives", Name(hands[7]))
    Check(Name(hands[8]) == "Two pair, Kings and Jacks", Name(hands[8]))
    Check(Name(hands[9]) == "Pair of Aces", Name(hands[9]))
    Check(Name(hands[10]) == "High card, Ace", Name(hands[10]))
end)

Test("hand ranking: tie-breakers", function()
    Check(Name("Ac2d3h4s5c9dKs") == "Straight, Five high", "the wheel")
    Check(Value("6c2d3h4s5c9dKs") > Value("Ac2d3h4s5c9dKs"), "six high straight beats the wheel")
    Check(Value("AcAd9s7h5c3d2h") > Value("AcAd9s7h4c3d2h"), "third kicker decides")
    Check(Value("AcAdKsKh2c2dQh") == Value("AcAdKsKh3c3dQh"), "only the best five count")
    Check(Value("AcAdKsKh2c2dQh") > Value("AcAdKsKhJc2d3h"), "two pair kicker")
    Check(Value("KcKdKh7s7d7c2h") == Value("KcKdKh7s7dAc2h"), "two sets make the best full house")
    Check(Name("KcKdKh7s7d7c2h") == "Full house, Kings over Sevens", Name("KcKdKh7s7d7c2h"))
    Check(Value("Ah9h7h4h2h3hKs") > Value("Ah9h7h4h2hKcQs"), "the best five of six flush cards")
    Check(Value("QcQdQhQsAc3d4h") > Value("QcQdQhQsKc3d4h"), "quads kicker")
    Check(Value("2h3h4h5h6h7h8h") > Value("2h3h4h5h6h"), "the higher straight flush in seven suited cards")
    Check(Value("AsKsQsJsTs") == Value("AhKhQhJhTh"), "suits never break ties")
end)

Test("heads-up: the button posts the small blind and acts first, then last after the flop", function()
    local state = Game(2)
    Deal(state, { [1] = "AsAd", [2] = "KsKd" }, "2c7h9dJc3s")
    Check(state.button == 1 and state.sbSeat == 1 and state.bbSeat == 2, "blinds")
    Check(state.stacks[1] == 990 and state.stacks[2] == 980, "blinds posted")
    Check(H.Turn(state) == 1, "the small blind acts first preflop")
    Play(state, 1, "c")
    Check(H.Turn(state) == 2, "the big blind has an option")
    Play(state, 2, "k")
    Auto(state)
    Check(#state.board == 6 and H.Turn(state) == 2, "the big blind acts first after the flop")
end)

Test("three handed: blinds after the button, the first to act after the big blind, and the button moves", function()
    local state = Game(3)
    Deal(state, { [1] = "AsAd", [2] = "KsKd", [3] = "QsQd" }, "2c7h9dJc3s")
    Check(state.button == 1 and state.sbSeat == 2 and state.bbSeat == 3 and H.Turn(state) == 1, "positions")
    Play(state, 1, "f")
    Play(state, 2, "f")
    Check(state.phase == "deal" and state.stacks[3] == 1010 and not state.last.show, "the blinds go to the big blind")
    Play(state, 1, "d")
    Check(state.button == 2 and state.sbSeat == 3 and state.bbSeat == 1 and H.Turn(state) == 2, "the button moved")
end)

Test("raises: a full raise sets the next minimum, and bets after the flop start at the big blind", function()
    local state = Game(3)
    Deal(state, { [1] = "AsAd", [2] = "KsKd", [3] = "QsQd" }, "2c7h9dJc3s")
    Check(not H.Legal(state, 1, "r30"), "a raise to 30 is short")
    Check(H.Legal(state, 1, "r40"), "a raise to 40 is the minimum")
    Play(state, 1, "r70")
    Check(not H.Legal(state, 2, "r110") and H.Legal(state, 2, "r120"), "the next raise must be at least 50 more")
    Play(state, 2, "c")
    Play(state, 3, "c")
    Auto(state)
    Check(state.phase == "flop" and state.cur == 0, "a new round")
    Check(not H.Legal(state, 2, "r10") and H.Legal(state, 2, "r20") and H.Legal(state, 2, "k"), "bets start at 20")
    Check(not H.Legal(state, 2, "r931") and H.Legal(state, 2, "r930"), "no more than the stack")
end)

Test("a short all-in doesn't reopen the raising for players who already acted", function()
    local state = Game(3)
    state.stacks[2] = 160
    Deal(state, { [1] = "AsAd", [2] = "KsKd", [3] = "QsQd" }, "2c7h9dJc3s")
    Play(state, 1, "r100")
    Play(state, 2, "r160")
    Check(state.allIn[2], "seat 2 is all in")
    Check(H.Legal(state, 3, "r250"), "seat 3 hasn't acted, so may still raise")
    Play(state, 3, "c")
    Check(H.Turn(state) == 1, "back to the first raiser")
    Check(not H.Legal(state, 1, "r300") and H.Legal(state, 1, "c") and H.Legal(state, 1, "f"),
        "the first raiser may only call or fold")
    Play(state, 1, "c")
    Auto(state)
    Check(state.phase == "flop" and state.cur == 0, "the round closed")
end)

Test("the big blind gets an option when everyone just calls", function()
    local state = Game(3)
    Deal(state, { [1] = "AsAd", [2] = "KsKd", [3] = "QsQd" }, "2c7h9dJc3s")
    Play(state, 1, "c")
    Play(state, 2, "c")
    Check(H.Turn(state) == 3 and H.Legal(state, 3, "k") and H.Legal(state, 3, "r40"), "big blind's option")
    Play(state, 3, "r60")
    Check(H.Turn(state) == 1, "a raise from the big blind reopens the round")
end)

Test("side pots: each all-in only wins what it matched", function()
    local state = Game(3)
    state.stacks[1], state.stacks[2], state.stacks[3] = 100, 300, 1000
    Deal(state, { [1] = "AsAd", [2] = "KsKd", [3] = "QsQd" }, "2c7h9dJc3s")
    Play(state, 1, "r100")
    Play(state, 2, "r300")
    Play(state, 3, "c")
    local pots = H.Pots(state)
    Check(#pots == 2 and pots[1].amount == 300 and #pots[1].eligible == 3 and pots[2].amount == 400
        and #pots[2].eligible == 2, "main 300 for all three, side 400 for two")
    Auto(state)
    Check(state.phase == "deal" and state.last and state.last.show, "ran it out to a showdown")
    Check(state.stacks[1] == 300 and state.stacks[2] == 400 and state.stacks[3] == 700,
        "aces win the main pot, kings the side pot: " .. state.stacks[1] .. "/" .. state.stacks[2] .. "/" .. state.stacks[3])
    Check(state.last.pots[1].name == "Pair of Aces" and state.last.pots[2].winners[1] == 2, "the summary")
end)

Test("an uncalled bet comes back to the player who made it", function()
    local state = Game(3)
    state.stacks[2] = 100
    Deal(state, { [1] = "2c7d", [2] = "AsAd", [3] = "9c8d" }, "KhKsQdQcJh")
    Play(state, 1, "r300")
    Play(state, 2, "c")
    Play(state, 3, "f")
    Auto(state)
    Check(state.stacks[2] == 220 and state.stacks[1] == 900 and state.stacks[3] == 980,
        "aces win 220, the 200 nobody matched goes back: " .. state.stacks[1] .. "/" .. state.stacks[2])
end)

Test("a split pot gives the odd chip to the first winner left of the button", function()
    local state = Game(3, 1000, "cash", 5)
    Deal(state, { [1] = "As2d", [2] = "Ac3d", [3] = "7c8d" }, "KhKsQdQcJh")
    Play(state, 1, "r25")
    Play(state, 2, "c")
    Play(state, 3, "c")
    Auto(state)
    Play(state, 2, "k")
    Play(state, 3, "f")
    Play(state, 1, "k")
    Auto(state)
    for _ = 1, 2 do
        Play(state, 2, "k")
        Play(state, 1, "k")
        Auto(state)
    end
    Check(state.last.show and #state.last.pots[1].winners == 2, "two winners")
    Check(state.stacks[2] == 1013 and state.stacks[1] == 1012 and state.stacks[3] == 975,
        "75 splits 38 and 37: " .. state.stacks[1] .. "/" .. state.stacks[2])
end)

Test("a fold to one player ends the hand without a showdown", function()
    local state = Game(2)
    Deal(state, { [1] = "AsAd", [2] = "KsKd" }, "2c7h9dJc3s")
    Play(state, 1, "f")
    Check(state.phase == "deal" and state.stacks[2] == 1010 and state.stacks[1] == 990, "the big blind wins the small blind")
    Check(not state.last.show and state.board == "", "no cards shown")
end)

Test("when everyone is all in, the board runs out and the hand settles", function()
    local state = Game(2)
    Deal(state, { [1] = "AsAd", [2] = "KsKd" }, "2c7hKcJc3s")
    Play(state, 1, "r1000")
    Play(state, 2, "c")
    Auto(state)
    Check(state.result and state.result.winner == 2 and state.stacks[2] == 2000, "kings make a set and win it all")
    Check(#state.board == 10 and state.shown[1] == "AsAd" and state.shown[2] == "KsKd", "board and shown cards")
end)

Test("tournament blinds double every ten hands; a cash game's never move", function()
    local state = Game(2, 100000, "tourney")
    for hand = 1, 21 do
        Play(state, 1, "d")
        Check(state.sb == 10 * 2 ^ math.floor((hand - 1) / 10), "hand " .. hand .. " small blind " .. state.sb)
        Play(state, H.Turn(state), "f")
    end
    local cash = Game(2, 100000)
    for _ = 1, 12 do
        Play(cash, 1, "d")
        Play(cash, H.Turn(cash), "f")
    end
    Check(cash.sb == 10 and cash.bb == 20, "cash blinds")
end)

Test("busted players are out, and the last with chips wins", function()
    local state = Game(3)
    state.stacks[3] = 20
    Deal(state, { [1] = "AsAd", [2] = "KsKd", [3] = "QsQd" }, "2c7h9dJc3s")
    Check(state.allIn[3], "the big blind is all in for the blind")
    Play(state, 1, "c")
    Play(state, 2, "f")
    Auto(state)
    Check(#state.active == 2 and state.out[1] == 3, "seat 3 is out")
    Play(state, 1, "d")
    Check(#state.dealt == 2, "two players dealt in")
end)

Test("each seat's cards are locked at the deal, and only those cards can be shown", function()
    local gns = { charDB = {} }
    for _, file in ipairs({ "Games.lua", "games/Dealer.lua", "games/Holdem.lua" }) do
        assert(loadfile(ROOT .. file))("MaliGuildGames", gns)
    end
    local G = gns.games.holdem
    math.randomseed(5)
    local host = Game(3)
    local guest = G.Load(H.Save(host))
    local deal = H.AutoMove(host, 1)
    Check(deal:match("^d[%x,]+$"), "the deal carries no locks: " .. deal)
    Play(host, 1, deal)
    Check(G.Legal(guest, 1, deal), "the guest won't take the deal")
    G.Apply(guest, 1, deal)
    for _, seat in ipairs(host.dealt) do
        Check(host.locks[seat] and #host.locks[seat] == 12, "seat " .. seat .. " has no lock")
    end
    -- The dealer sends seat 2 its cards; the guest keeps them for this hand.
    local cards, salt = H.Deal(host, 2)
    Check(G.Receive(guest.key, guest.hand, 2, cards, salt), "the guest didn't keep its cards")
    Check(G.Hole(guest, 2) == cards and select(2, G.Hole(guest, 2)) == salt, "the guest can't find its cards")
    Check(G.Hole(guest, 3) == nil, "the guest can see another seat's cards")
    -- Play to the showdown with everyone checking and calling.
    local function Step(state, seat, move)
        Play(state, seat, move)
        G.Apply(guest, seat, move)
    end
    while host.phase ~= "show" and not host.result do
        local seat = H.Turn(host)
        if H.Automatic(host, seat) and host.phase ~= "show" then
            Step(host, seat, H.AutoMove(host, seat))
        else
            Step(host, seat, H.Legal(host, seat, "c") and "c" or "k")
        end
    end
    Check(host.phase == "show", "never reached a showdown")
    local seat = H.Turn(host)
    local real, realSalt = H.Hole(host, seat)
    local other
    for _, c in ipairs(H.Deck()) do
        if not (real .. host.board):find(c, 1, true) then
            if not other then other = c elseif #other == 2 then other = other .. c break end
        end
    end
    Check(not H.Legal(host, seat, "s" .. other .. realSalt), "a hand that wasn't dealt could be shown")
    Check(not H.Legal(host, seat, "s" .. real .. "zzzzzzzz"), "the wrong salt was accepted")
    Check(not H.Legal(host, seat, "s" .. real), "cards with no salt were accepted at a locked table")
    Check(H.Legal(host, seat, "s" .. real .. realSalt) and G.Legal(guest, seat, "s" .. real .. realSalt),
        "the real cards weren't accepted everywhere")
    Check(H.Load(H.Save(host)).locks[seat] == host.locks[seat], "the locks don't survive a save")
end)

Test("save and load keep every detail of a hand in progress", function()
    local state = Game(4)
    state.stacks[4] = 50
    Deal(state, { [1] = "AsAd", [2] = "KsKd", [3] = "QsQd", [4] = "JsJd" }, "2c7h9dJc3s")
    Play(state, H.Turn(state), "r50")
    Play(state, H.Turn(state), "c")
    local copy = H.Load(H.Save(state))
    Check(copy and H.Save(copy) == H.Save(state), "the save round-trips")
    Check(H.Hole(copy, 2) == "KsKd", "the dealer still finds the cards after a reload")
    while not state.result and state.phase ~= "deal" do
        local seat = H.Turn(state)
        if H.Automatic(state, seat) then
            Play(state, seat, H.AutoMove(state, seat))
        else
            Play(state, seat, H.Legal(state, seat, "c") and "c" or "k")
        end
        Check(H.Save(H.Load(H.Save(state))) == H.Save(state), "round-trip at " .. state.phase)
    end
    Check(H.Load("nonsense") == nil and H.Load("2;1,2") == nil, "bad saves")
end)

Test("a player who leaves folds; the hand goes on, and the last left wins", function()
    local state = Game(3)
    Deal(state, { [1] = "AsAd", [2] = "KsKd", [3] = "QsQd" }, "2c7h9dJc3s")
    Check(H.Turn(state) == 1, "seat 1 to act")
    H.Drop(state, 1)
    Check(H.Turn(state) == 2 and not state.result, "the turn moves on")
    H.Drop(state, 3)
    Check(state.result and state.result.winner == 2 and state.stacks[2] == 1020, "the last player takes the blinds")
end)

Test("the dealer's deck: every card once, holes and board from the same shuffle", function()
    local state = Game(6)
    Play(state, 1, H.AutoMove(state, 1))
    local seen = {}
    Check(#state.dealt == 6, "six dealt in")
    for _, seat in ipairs(state.dealt) do
        local hole = H.Hole(state, seat)
        Check(hole and #hole == 4, "seat " .. seat .. " has no cards")
        for _, c in ipairs(H.Split(hole)) do
            Check(not seen[c], "dealt twice: " .. c)
            seen[c] = true
        end
    end
    while state.phase ~= "deal" do
        local seat = H.Turn(state)
        if H.Automatic(state, seat) then
            Play(state, seat, H.AutoMove(state, seat))
        else
            Play(state, seat, H.Legal(state, seat, "k") and "k" or "c")
        end
    end
    for _, c in ipairs(H.Split(state.board)) do
        Check(not seen[c], "board card also dealt: " .. c)
        seen[c] = true
    end
    Check(#state.board == 10 and state.last.show, "a full hand to showdown")
end)

Test("Jester plays whole games at every level and personality without a bad move", function()
    for _, level in ipairs({ "easy", "normal", "hard" }) do
        math.randomseed(#level)
        local state = Game(6, 500, "tourney")
        local moves = 0
        while not state.result and moves < 6000 do
            local seat = H.Turn(state)
            local move
            if H.Automatic(state, seat) then
                move = H.AutoMove(state, seat)
            else
                local copy = H.Load(H.Save(state))
                local routine = coroutine.create(H.Bot)
                local ok, result
                repeat
                    ok, result = coroutine.resume(routine, copy, seat, level, coroutine.yield)
                    Check(ok, tostring(result))
                until coroutine.status(routine) == "dead"
                move = result
            end
            Play(state, seat, move)
            moves = moves + 1
        end
        Check(state.result, level .. " game didn't finish in " .. moves .. " moves")
    end
end)

-- The odds coach --------------------------------------------------------------

local C = H.coach

local function Near(value, target, within, label)
    Check(math.abs(value - target) <= within, string.format("%s: %.3f, expected about %.3f", label, value, target))
end

Test("coach: known chances come out right", function()
    math.randomseed(3)
    Near(C.Run({ "As", "Ah" }, {}, { 0 }, 0, 30, true).win, 0.852, 0.025, "aces against one hand")
    Near(C.Run({ "7h", "2c" }, {}, { 0 }, 0, 30, true).win, 0.346, 0.025, "seven-two against one hand")
    Near(C.Run({ "As", "Ah" }, {}, { 0, 0, 0, 0, 0 }, 0, 30, true).win, 0.49, 0.04, "aces against five hands")
end)

Test("coach: draws, outs and the chance to hit them", function()
    local r = C.Run({ "Js", "Ts" }, { "2s", "6c", "Ks" }, { 0 }, 0, 40, true)
    Check(r.draw == "Flush draw" and r.outs == 9, "flush draw: " .. tostring(r.draw) .. " " .. tostring(r.outs))
    Near(r.hit, 0.35, 0.005, "nine outs from the flop")
    Check(r.by == "by the river", "from the flop it's by the river")
    r = C.Run({ "Js", "Ts" }, { "2s", "6c", "Ks", "3d" }, { 0 }, 0, 40, true)
    Near(r.hit, 9 / 46, 0.001, "nine outs from the turn")
    r = C.Run({ "9h", "8c" }, { "7d", "6s", "2c" }, { 0 }, 0, 40, true)
    Check(r.draw == "Straight draw" and r.outs == 8, "open straight draw: " .. tostring(r.draw) .. " " .. tostring(r.outs))
    r = C.Run({ "9h", "8c" }, { "Td", "6s", "2c" }, { 0 }, 0, 40, true)
    Check(r.draw == "Gutshot" and r.outs == 4, "gutshot: " .. tostring(r.draw) .. " " .. tostring(r.outs))
    r = C.Run({ "9s", "8s" }, { "7s", "6d", "2s" }, { 0 }, 0, 40, true)
    Check(r.draw == "Flush + straight" and r.outs == 15, "both draws: " .. tostring(r.draw) .. " " .. tostring(r.outs))
    -- A pair improves only with its own rank; the board pairing helps everyone.
    r = C.Run({ "8h", "8c" }, { "Kd", "7s", "2c" }, { 0 }, 0, 40, true)
    Check(r.draw == nil and r.outs == 2, "pocket eights: " .. tostring(r.draw) .. " " .. tostring(r.outs))
    -- Four of a suit on the board is no draw of yours.
    r = C.Run({ "Ah", "Kd" }, { "2s", "6s", "9s", "Ts" }, { 0 }, 0, 40, true)
    Check(r.draw == nil, "a board flush counted as my draw")
    r = C.Run({ "Ah", "Kd" }, { "2s", "6c", "9h", "Ts", "Qd" }, { 0 }, 0, 40, true)
    Check(r.outs == nil and r.draw == nil, "outs on the river")
end)

Test("coach: betting narrows what a player is taken to hold", function()
    Check(C.Top("As", "Ah") == 6 / 1326 and C.Top("3d", "2c") == 1, "the top of the list is wrong")
    Check(C.Top("Ks", "Qs") < C.Top("Kd", "Qc"), "suited isn't above offsuit")
    math.randomseed(9)
    local any = C.Run({ "Js", "Ts" }, { "2s", "6c", "Ks" }, { 0 }, 30, 80, true).win
    local raised = C.Run({ "Js", "Ts" }, { "2s", "6c", "Ks" }, { 2 }, 30, 80, true).win
    Check(raised < any - 0.05, string.format("a raise didn't count: %.3f against %.3f", raised, any))
    local read = C.Run({ "Js", "Ts" }, { "2s", "6c", "Ks" }, { 1 }, 30, 80, true)
    Check(read.narrowed and not C.Run({ "Js", "Ts" }, { "2s", "6c", "Ks" }, { 0 }, 30, 80, true).narrowed,
        "narrowed isn't marked")
end)

Test("coach: on the river against one player every hand is counted", function()
    local a = C.Run({ "Ah", "Kh" }, { "Ad", "7c", "2s", "9h", "4d" }, { 0 }, 50, 100, true)
    local b = C.Run({ "Ah", "Kh" }, { "Ad", "7c", "2s", "9h", "4d" }, { 0 }, 50, 100, true)
    Check(a.exact and a.win == b.win, "the river count isn't exact")
    -- By hand: of the 990 hands left, beaten only by sets, two pair, AK chops and a few more.
    local unseen, wins, total = {}, 0, 0
    local seen = { Ah = true, Kh = true, Ad = true, ["7c"] = true, ["2s"] = true, ["9h"] = true, ["4d"] = true }
    for _, c in ipairs(H.Deck()) do if not seen[c] then unseen[#unseen + 1] = c end end
    local mine = H.Best({ "Ah", "Kh", "Ad", "7c", "2s", "9h", "4d" })
    for i = 1, #unseen - 1 do
        for j = i + 1, #unseen do
            local theirs = H.Best({ unseen[i], unseen[j], "Ad", "7c", "2s", "9h", "4d" })
            total = total + 1
            wins = wins + (mine > theirs and 1 or (mine == theirs and 0.5 or 0))
        end
    end
    Near(a.win, wins / total, 1e-9, "exact river")
end)

Test("coach: a word on the price", function()
    math.randomseed(5)
    Check(C.Run({ "7h", "2c" }, {}, { 0, 0, 0, 0, 0 }, 20, 30, true).verdict == "pricey", "seven-two called")
    local r = C.Run({ "Js", "Ts" }, { "2s", "6c", "Ks" }, { 1 }, 30, 80, true)
    Check(r.verdict == "call", "the flush draw isn't a good call: " .. tostring(r.verdict))
    Near(r.need, 30 / 110, 1e-9, "the price of the call")
    Check(C.Run({ "As", "Ah" }, {}, { 0 }, 10, 30, true).verdict == "raise", "aces aren't a raise")
    Check(C.Run({ "As", "Ah" }, {}, { 0 }, 10, 30, false).verdict == "call", "a raise was offered where none is allowed")
    Check(C.Run({ "As", "Ah" }, { "2c", "7d", "Js" }, { 0 }, 0, 40, true).verdict == "bet", "aces with nothing to call")
    Check(C.Run({ "7h", "2c" }, { "Ac", "Kd", "Js" }, { 0 }, 0, 40, true).verdict == nil, "a weak hand was told to bet")
end)

Test("coach: the work is spread over many frames", function()
    local job = C.New({ "As", "Kd" }, {}, { 0 }, 0, 30, true)
    Check(not C.Step(job, 200), "a whole job ran in one frame")
    Check(job.runs == 100, "one frame ran " .. job.runs .. " hands")
    local frames = 1
    while not C.Step(job, 200) do frames = frames + 1 end
    Check(frames >= 20 and frames <= 40, frames .. " frames")
    local five = C.New({ "As", "Kd" }, {}, { 0, 0, 0, 0, 0 }, 0, 30, true)
    Check(five.trials == 1000, "five players should take fewer hands each")
end)

Test("coach: the host's rule, by mode", function()
    Check(C.Allowed({ rules = "", mode = "cash" }), "off in a casual game")
    Check(not C.Allowed({ rules = "", mode = "tourney" }), "on in a tournament")
    Check(C.Allowed({ rules = "coach=on", mode = "tourney" }), "always didn't win")
    Check(not C.Allowed({ rules = "coach=off", mode = "cash" }), "off didn't win")
    Check(ns.EncodeTableRules("holdem", { coach = "auto" }) == "", "the default rule travels")
    Check(ns.TableRulesLabel("holdem", "coach=on") == "Coach: Always", "label: " .. tostring(ns.TableRulesLabel("holdem", "coach=on")))
end)

print(string.format("\n%d passed, %d failed", passed, failed))
