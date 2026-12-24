-- Hearts rules tests. Run from the addon folder: texlua tests/hearts-test.lua

local ROOT = (arg and arg[0] and arg[0]:match("^(.-)tests[/\\]")) or ""
local ns = { charDB = {} }
for _, file in ipairs({ "Games.lua", "games/Dealer.lua", "games/Tricks.lua", "games/Hearts.lua", "games/HeartsBot.lua" }) do
    assert(loadfile(ROOT .. file))("MaliGuildGames", ns)
end
local H, tricks, dealer = ns.games.hearts, ns.tricks, ns.dealer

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
        .. " (phase " .. state.phase .. ", turn " .. tostring(state.turn) .. ")")
    H.Apply(state, seat, move)
end

local function Step(state, level)
    local seat = H.Turn(state)
    if H.Automatic(state, seat) then
        Play(state, seat, H.AutoMove(state, seat))
    else
        Play(state, seat, H.Bot(H.Load(H.Save(state)), seat, level))
    end
end

-- Deals with a deck we choose: seat 1 gets the first 13 cards, and so on.
local function Rig(state, cards)
    local next = H.Load(H.Save(state))
    next.hand = next.hand + 1
    dealer.Store("hearts")[H.HandKey(next)] = { cards = cards, salts = dealer.Salts(4), at = time and time() or 0 }
    Play(state, 1, H.AutoMove(state, 1))
end

local function Until(state, phase)
    for _ = 1, 400 do
        if state.phase == phase or state.result then return end
        Step(state, "normal")
    end
    error("never reached " .. phase)
end

-- Seat 1 all clubs, seat 2 all diamonds, seat 3 all hearts, seat 4 all spades.
local SUITED = ""
for _, suit in ipairs({ "c", "d", "h", "s" }) do
    for rank in ("23456789TJQKA"):gmatch(".") do SUITED = SUITED .. rank .. suit end
end

Test("hearts: whole games end with the lowest score winning, at every level, and nobody looks like a cheat", function()
    for _, level in ipairs({ "easy", "normal", "hard" }) do
        for round = 1, 3 do
            math.randomseed(round * 17)
            local state = H.New(4, 1, round)
            local hands = 0
            for _ = 1, 40000 do
                if state.result then break end
                local before = state.hand
                Step(state, level)
                if state.phase == "play" then
                    local any = false
                    for _, play in ipairs(H.Plays(state)) do any = any or play.card:sub(2, 2) == "h" end
                    Check(state.broken == any, "hearts broken doesn't match the cards played")
                end
                if state.phase == "deal" and state.last then
                    for seat = 1, 4 do Check(not state.cheat[seat], "an honest seat looked like a cheat") end
                end
                if state.hand ~= before then hands = hands + 1 end
            end
            Check(state.result, "a game never ended")
            local low = math.huge
            for seat = 1, 4 do low = math.min(low, state.scores[seat]) end
            Check(state.scores[state.result.winner] == low, "the winner isn't the lowest score")
        end
    end
end)

Test("hearts: a pass masked with your salt reads back only with that salt", function()
    local mask = H.Mask("QsAhKh", "abcdefgh", "k-1")
    Check(mask and #mask == 6 and mask:match("^%x+$"), "the mask isn't six hex digits")
    Check(not mask:find("Qs") and not mask:find("Ah"), "the mask shows the cards")
    Check(H.Unmask(mask, "abcdefgh", "k-1") == "QsAhKh", "the mask doesn't read back")
    Check(H.Unmask(mask, "abcdefgi", "k-1") ~= "QsAhKh", "another salt reads it")
end)

Test("hearts: passes go left, right, across, then stay, and the cards arrive where they should", function()
    math.randomseed(3)
    local state = H.New(4, 1, 7)
    local seen = {}
    for hand = 1, 4 do
        Rig(state, SUITED)
        seen[hand] = state.phase
        if state.phase == "pass" then
            for _ = 1, 4 do
                local seat = state.turn
                local move = H.PassMove(state, seat, table.concat(tricks.Split(H.Hole(state, seat)), "", 1, 3))
                Play(state, seat, move)
            end
            Check(state.phase == "start", "passing didn't end")
            for seat = 1, 4 do
                local hand_ = H.Hand(state, seat)
                Check(#hand_ == 13, "seat " .. seat .. " has " .. #hand_ .. " cards after the pass")
                local from = H.PassFrom(state, seat)
                local suit = ("cdhs"):sub(from, from)
                local got = 0
                for _, card in ipairs(hand_) do
                    if card:sub(2, 2) == suit and from ~= seat then got = got + 1 end
                end
                Check(got == 3, "seat " .. seat .. " didn't get three from seat " .. from)
            end
        end
        Check(H.Direction(state) == ({ 1, 3, 2, 0 })[hand], "hand " .. hand .. " passes the wrong way")
        Until(state, "play")
        local hand2c = H.Hand(state, state.starter)
        local has = false
        for _, card in ipairs(hand2c) do has = has or card == "2c" end
        Check(has, "the leader doesn't hold the two of clubs")
        Check(not H.Legal(state, state.turn, "p3c") and H.Legal(state, state.turn, "p2c"), "the two of clubs doesn't have to lead")
        Until(state, "deal")
    end
    Check(seen[4] == "start", "the fourth hand still passed")
end)

Test("hearts: no points on the first trick, and no leading hearts until they break", function()
    local trick = { { seat = 1, card = "2c" } }
    Check(not H.CanPlay({ "Qs", "3d" }, "Qs", trick, false, 1, false), "the queen went on the first trick")
    Check(H.CanPlay({ "Qs", "3d" }, "3d", trick, false, 1, false), "a clean card was refused on the first trick")
    Check(H.CanPlay({ "Qs", "4h" }, "Qs", trick, false, 1, false), "a hand of only points couldn't play on the first trick")
    Check(H.CanPlay({ "Qs", "3d" }, "Qs", trick, false, 1, true), "points on trick one, as a house rule, were refused")
    Check(not H.CanPlay({ "5h", "3d" }, "5h", {}, false, 8, false), "a heart was led before hearts broke")
    Check(H.CanPlay({ "5h", "3d" }, "5h", {}, true, 8, false), "a heart couldn't be led once broken")
    Check(H.CanPlay({ "5h", "9h" }, "5h", {}, false, 8, false), "a hand of only hearts couldn't lead")
    Check(not H.CanPlay({ "5h", "3c" }, "5h", { { seat = 2, card = "9c" } }, true, 9, false), "a club was led and a heart came instead")
end)

Test("hearts: shooting the moon gives the others 26, or takes 26 off as a house rule", function()
    for _, moon in ipairs({ "add", "take" }) do
        local state = H.New(4, 1, 5, nil, nil, { moon = moon })
        state.hand = 3
        state.dealer = 2
        state.phase, state.history = "show", ""
        -- Seat 1 takes every trick: it leads the ace of each suit in turn.
        local order = { "c", "d", "h", "s" }
        local ranks = "AKQJT98765432"
        local deck = {}
        for _, suit in ipairs(order) do
            for i = 1, 13 do deck[#deck + 1] = ranks:sub(i, i) .. suit end
        end
        local history = {}
        for t = 0, 12 do
            history[#history + 1] = "1" .. deck[t + 1]
            history[#history + 1] = "2" .. deck[13 + t + 1]
            history[#history + 1] = "3" .. deck[26 + t + 1]
            history[#history + 1] = "4" .. deck[39 + t + 1]
        end
        state.history = table.concat(history)
        H.Score(state)
        -- With mixed suits each trick goes to the club leader: seat 1 takes everything.
        if moon == "add" then
            Check(state.last.moon == 1 and state.last.delta[1] == 0 and state.last.delta[2] == 26, "the moon didn't give the others 26")
        else
            Check(state.last.moon == 1 and state.last.delta[1] == -26 and state.last.delta[2] == 0, "the moon didn't take 26 off")
        end
    end
end)

Test("hearts: the jack of diamonds takes 10 off as a house rule, and a tie for lowest plays on", function()
    local state = H.New(4, 1, 5, nil, nil, { jack = true, target = "50" })
    Check(H.Points(state, "Jd") == -10 and H.Points(state, "Qs") == 13 and H.Points(state, "7h") == 1, "card points are wrong")
    state.scores = { 30, 30, 60, 40 }
    H.Score(state)
    Check(not state.result, "a tie for lowest ended the game")
    state.scores = { 20, 30, 60, 40 }
    state.history = ""
    H.Score(state)
    Check(state.result and state.result.winner == 1, "the lowest score didn't win")
end)

Test("hearts: playing off-suit is caught when the hands are shown, and a made-up hand is refused", function()
    local cheated
    for round = 1, 20 do
        math.randomseed(round)
        local state = H.New(4, 1, round)
        Until(state, "play")
        for _ = 1, 200 do
            if state.phase ~= "play" or cheated then break end
            local seat = H.Turn(state)
            local trick = H.Trick(state)
            if seat == 2 and #trick > 0 then
                local hand = H.Hand(state, 2)
                local led = trick[1].card:sub(2, 2)
                local follows, other = false, nil
                for _, card in ipairs(hand) do
                    if card:sub(2, 2) == led then follows = true else other = other or card end
                end
                if follows and other then
                    Play(state, 2, "p" .. other)
                    cheated = state
                    break
                end
            end
            Step(state, "normal")
        end
    end
    local state = cheated
    Check(state, "never found a hand to cheat in")
    local cards, salt = H.Hole(state, 2)
    Until(state, "show")
    for _ = 1, 50 do
        if state.phase ~= "show" then break end
        local seat = H.Turn(state)
        if seat == 2 then
            local swapped = cards:sub(3) .. cards:sub(1, 2)
            Check(not H.Legal(state, 2, "r" .. swapped .. salt), "a made-up hand was taken")
        end
        Step(state, "normal")
    end
    Check(state.cheat[2], "the off-suit play wasn't caught")
    Check(state.last.delta[2] == 26, "the cheat didn't take 26")
end)

Test("hearts: a pass of cards you were never dealt calls the hand off, and the passer takes 26", function()
    math.randomseed(21)
    local state = H.New(4, 1, 4)
    Rig(state, SUITED)
    local seat = state.turn
    local _, salt = H.Hole(state, seat)
    local foreign = seat == 1 and "AdKdQd" or "AcKcQc"
    Play(state, seat, "x" .. H.Mask(foreign, salt, H.HandKey(state)))
    Until(state, "start")
    local move = H.AutoMove(state, 1)
    Check(move and move:sub(1, 2) == "v" .. seat, "the dealer didn't call the hand off: " .. tostring(move))
    local honest = "v" .. (seat % 4 + 1) .. SUITED:sub(1, 26) .. "abcdefgh"
    Check(not H.Legal(state, 1, honest), "the dealer could call off a hand over an honest pass")
    Play(state, 1, move)
    Check(state.phase == "deal" and state.cheat[seat] and state.scores[seat] == 26, "the bad pass wasn't charged")
    Step(state, "normal")
    Check(state.hand == 2 and state.phase == "pass", "the next hand didn't deal")
end)

Test("hearts: a pass of cards you weren't dealt still shows up when the hands are checked", function()
    local state = H.New(4, 1, 2)
    state.hand, state.dealer, state.phase, state.history = 1, 4, "play", ""
    local salts = { "aaaaaaaa", "bbbbbbbb", "cccccccc", "dddddddd" }
    local shown = {}
    for seat = 1, 4 do
        shown[seat] = { cards = SUITED:sub(seat * 26 - 25, seat * 26), salt = salts[seat] }
        state.passes[seat] = H.Mask(shown[seat].cards:sub(1, 6), salts[seat], H.HandKey(state))
    end
    Check(H.Honest(state, 2, shown), "an honest pass looked like a cheat")
    state.passes[2] = H.Mask("2c3c4c", salts[2], H.HandKey(state))
    Check(not H.Honest(state, 2, shown), "passing seat 1's cards wasn't caught at the end")
end)

Test("hearts: cards that came by whisper count only if they match the lock in the deal", function()
    math.randomseed(2)
    local state = H.New(4, 1, 33)
    Step(state, "normal")
    local cards, salt = H.Deal(state, 2)
    local key = H.HandKey(state)
    dealer.Store("hearts")[key] = nil
    H.Receive(state.key, state.hand, 2, cards:sub(3) .. cards:sub(1, 2), salt)
    Check(H.Hole(state, 2) == nil, "a hand that doesn't match the lock was taken")
    H.Receive(state.key, state.hand, 2, cards, salt)
    Check(H.Hole(state, 2) == cards, "the real hand wasn't taken")
end)

Test("hearts: a game saves and loads to the same thing at every step", function()
    math.randomseed(5)
    local state = H.New(4, 2, 12, nil, nil, { jack = true, moon = "take", target = "50", early = true })
    for _ = 1, 400 do
        local text = H.Save(state)
        local back = H.Load(text)
        Check(back and H.Save(back) == text, "a save didn't load back the same: " .. text)
        if state.result then break end
        Step(state, "normal")
    end
end)

print(string.format("\n%d passed, %d failed", passed, failed))
if failed > 0 then os.exit(1) end
