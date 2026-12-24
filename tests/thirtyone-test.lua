-- 31 rules tests. Run from the addon folder: texlua tests/thirtyone-test.lua

local ROOT = (arg and arg[0] and arg[0]:match("^(.-)tests[/\\]")) or ""
local ns = { charDB = {} }
for _, file in ipairs({ "Games.lua", "games/Dealer.lua", "games/Tricks.lua", "games/ThirtyOne.lua",
    "games/ThirtyOneBot.lua" }) do
    assert(loadfile(ROOT .. file))("MaliGuildGames", ns)
end
local O, dealer = ns.games.thirtyone, ns.dealer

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
    Check(O.Legal(state, seat, move), "illegal for seat " .. tostring(seat) .. ": " .. tostring(move)
        .. " (phase " .. state.phase .. ", turn " .. tostring(state.turn) .. ")")
    O.Apply(state, seat, move)
end

local function Step(state, level)
    local seat = O.Turn(state)
    if O.Automatic(state, seat) then
        Play(state, seat, O.AutoMove(state, seat))
    else
        Play(state, seat, O.Bot(O.Load(O.Save(state)), seat, level))
    end
end

-- Deals with a deck we choose: three cards to each seat still in, from seat 1,
-- then the up card, then the deck.
local function Rig(state, cards)
    local next = O.Load(O.Save(state))
    next.hand = next.hand + 1
    local rest = {}
    local used = {}
    for i = 1, #cards, 2 do used[cards:sub(i, i + 1)] = true end
    for _, card in ipairs(ns.tricks.Rules({}):Deck()) do
        if not used[card] then rest[#rest + 1] = card end
    end
    dealer.Store("thirtyone")[O.HandKey(next)] = { cards = cards .. table.concat(rest), salts = dealer.Salts(5),
        at = time and time() or 0 }
    Play(state, 1, O.AutoMove(state, 1))
end

local function Settle(state)
    for _ = 1, 40 do
        if state.phase == "deal" or state.result then return end
        Step(state, "normal")
    end
    error("the round never settled")
end

Test("31: whole games end with one player left holding the pot, at every level", function()
    for _, level in ipairs({ "easy", "normal", "hard" }) do
        for round = 1, 4 do
            math.randomseed(round * 31)
            local state = O.New(4, 1, round, nil, nil, { lives = round % 2 == 0 and "4" or "3", ride = round ~= 3 })
            local start = state.lives * 4
            for _ = 1, 20000 do
                if state.result then break end
                Step(state, level)
                if state.phase == "deal" and state.last then
                    for seat = 1, 4 do Check(not state.cheat[seat], "an honest seat looked like a cheat") end
                end
            end
            Check(state.result, "a game never ended")
            local chips = 0
            for seat = 1, 4 do chips = chips + state.chips[seat] end
            Check(chips + state.pot == start, "chips went missing")
            Check(#O.InSeats(state) == 1 and O.InSeats(state)[1] == state.result.winner, "the winner isn't the last one in")
            Check(state.result.pot == state.pot, "the winner didn't take the pot")
        end
    end
end)

Test("31: a hand counts its best suit, aces 11, and three of a kind as 30½ when that's on", function()
    local plain, trips = O.New(4, 1, 1), O.New(4, 1, 1, nil, nil, { trips = true })
    Check(O.Total(plain, { "Ah", "Kh", "Th" }) == 31, "A K 10 of one suit isn't 31")
    Check(O.Total(plain, { "Ah", "Kc", "9h" }) == 20, "the best suit wasn't taken")
    Check(O.Total(plain, { "7s", "7h", "7d" }) == 7, "three of a kind counted with the rule off")
    Check(O.Total(trips, { "7s", "7h", "7d" }) == 30.5, "three of a kind didn't count 30½")
    Check(O.TotalText(30.5) == "30½", "30½ reads wrong")
end)

Test("31: nobody knocks before everyone's had a turn, and a knocker who's lowest pays two", function()
    math.randomseed(4)
    local state = O.New(4, 1, 2)
    -- Seat 2 (first to play) gets a poor hand and knocks after a round of turns.
    Rig(state, "AsKs9s" .. "2c3d4h" .. "AdKd9d" .. "AhKh9h" .. "5c")
    Check(state.turn == 2, "the dealer's left didn't start")
    Check(not O.Legal(state, 2, "n"), "a knock came before everyone had a turn")
    for _ = 1, 4 do
        local seat = state.turn
        local hand = O.Hand(state, seat)
        Play(state, seat, "k")
        local drawn = O.Hand(state, seat)
        Check(#drawn == 4, "a draw didn't add a card")
        -- Throw back the card just drawn, so the hands stay as dealt.
        Play(state, seat, "x" .. drawn[4])
        Check(#O.Hand(state, seat) == 3 and O.Hand(state, seat)[1] == hand[1], "the hand changed")
    end
    Check(O.Legal(state, 2, "n"), "no knock after a full round of turns")
    Play(state, 2, "n")
    for _ = 1, 3 do
        local seat = state.turn
        Play(state, seat, "k")
        Play(state, seat, "x" .. O.Hand(state, seat)[4])
    end
    Check(state.phase == "show", "the round didn't end when play came back to the knocker")
    Settle(state)
    Check(state.chips[2] == 1 and state.pot == 2 and state.last.lost[2] == 2, "the low knocker didn't pay two")
end)

Test("31: 31 shown makes everyone else pay a chip", function()
    local state = O.New(4, 1, 3)
    Rig(state, "2c3d4h" .. "AsKsTs" .. "AdKd2h" .. "AhKh3c" .. "5c")
    Check(O.Automatic(state, 2) and O.AutoMove(state, 2) == "w", "a dealt 31 didn't show itself")
    Play(state, 2, "w")
    Settle(state)
    Check(state.chips[2] == 3 and state.chips[1] == 2 and state.chips[3] == 2 and state.chips[4] == 2, "the others didn't pay")
end)

Test("31: you can't throw back the pile card you just took, and the deck card you draw is yours alone", function()
    local state = O.New(4, 1, 6)
    Rig(state, "2c3d4h" .. "AsKs9d" .. "AdKd2h" .. "AhKh3c" .. "Qs")
    Play(state, 2, "u")
    Check(not O.Legal(state, 2, "xQs"), "the pile card went straight back")
    Check(O.Legal(state, 2, "x9d"), "a held card couldn't be thrown")
    Play(state, 2, "x9d")
    Check(O.Total(state, O.Hand(state, 2)) == 31, "taking the queen didn't make 31")
    Play(state, 3, "k")
    local cards = O.Deal(state, 3)
    Check(#cards == 8, "the dealer's copy doesn't hold the drawn card")
    Check(O.Stage(state, 3) == "1" and O.Stage(state, 4) == "0", "the dealer wouldn't know to send the card")
end)

Test("31: a card thrown that was never held is caught when the hands are shown", function()
    local state = O.New(4, 1, 8)
    Rig(state, "2c3d4h" .. "AsKs9d" .. "AdKd2h" .. "AhKh3c" .. "5c")
    for _ = 1, 4 do
        local seat = state.turn
        Play(state, seat, "k")
        Play(state, seat, "x" .. O.Hand(state, seat)[4])
    end
    Play(state, 2, "k")
    -- Seat 2 throws a card seat 3 holds, keeping all four of its own.
    Play(state, 2, "x2h")
    Play(state, 3, "n")
    Settle(state)
    Check(state.cheat[2], "the thrown card wasn't caught")
    Check(state.last.totals[2] == 0, "the cheat's hand still counted")
end)

Test("31: with the free ride you play on at no chips; without it you're out", function()
    for _, ride in ipairs({ true, false }) do
        local state = O.New(4, 1, 9, nil, nil, { ride = ride })
        state.chips = { 1, 3, 3, 3 }
        Rig(state, "2c3d4h" .. "AsKsTs" .. "AdKd2h" .. "AhKh3c" .. "5c")
        Play(state, 2, "w")
        Settle(state)
        Check(state.chips[1] == 0 and state.out[1] == not ride, "the free ride was wrong with ride " .. tostring(ride))
        Check(state.out[3] == false, "a player with chips went out")
    end
end)

Test("31: empty seats sit out unless the host asks Jester to fill them", function()
    local two = { true, true, false, false }
    local state = O.New(4, 1, 5, two, nil, {})
    Check(not state.jester[3] and not state.jester[4] and state.out[3] and state.out[4], "empty seats were played")
    Check(O.Empty(state, 3) and not O.Empty(state, 2), "empty seats not told apart")
    for _ = 1, 4000 do
        if state.result then break end
        Step(state, "normal")
    end
    Check(state.result and (state.result.winner == 1 or state.result.winner == 2), "a two-player game didn't finish")
    local filled = O.New(4, 1, 5, two, nil, { jesters = true })
    Check(filled.jester[3] and filled.jester[4] and not filled.out[3], "Jester didn't fill the seats when asked")
    local saved = O.Load(O.Save(state))
    Check(saved and O.Empty(saved, 4) and saved.out[4], "an empty seat didn't survive saving")
end)

Test("31: a made-up deck or hand is refused at the end of a round", function()
    local state = O.New(4, 1, 10)
    Rig(state, "2c3d4h" .. "AsKsTs" .. "AdKd2h" .. "AhKh3c" .. "5c")
    Play(state, 2, "w")
    local move = O.AutoMove(state, 1)
    Check(move:sub(1, 1) == "z", "the dealer didn't show the deck")
    local swapped = "z" .. move:sub(4, 5) .. move:sub(2, 3) .. move:sub(6)
    Check(not O.Legal(state, 1, swapped), "a reordered deck was taken")
    Play(state, 1, move)
    local seat = state.turn
    local show = O.ShowMove(state, seat)
    Check(not O.Legal(state, seat, "r" .. show:sub(4, 7) .. show:sub(2, 3) .. show:sub(8)), "a made-up hand was taken")
end)

Test("31: cards that came by whisper count only if they match the lock in the deal", function()
    math.randomseed(2)
    local state = O.New(4, 1, 33)
    Step(state, "normal")
    local cards, salt = O.Deal(state, 2)
    dealer.Store("thirtyone")[O.HandKey(state)] = nil
    O.Receive(state.key, state.hand, 2, cards:sub(3) .. cards:sub(1, 2), salt)
    Check(O.Hole(state, 2) == nil, "a hand that doesn't match the lock was taken")
    O.Receive(state.key, state.hand, 2, cards, salt)
    Check(O.Hole(state, 2) == cards, "the real hand wasn't taken")
end)

Test("31: a game saves and loads to the same thing at every step", function()
    math.randomseed(12)
    local state = O.New(4, 3, 14, { true, true, nil, true }, nil, { lives = "4", trips = true, ride = false })
    for _ = 1, 3000 do
        local text = O.Save(state)
        local back = O.Load(text)
        Check(back and O.Save(back) == text, "a save didn't load back the same: " .. text)
        if state.result then break end
        Step(state, "normal")
    end
end)

print(string.format("\n%d passed, %d failed", passed, failed))
if failed > 0 then os.exit(1) end
