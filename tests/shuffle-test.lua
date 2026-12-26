-- Shuffleboard rules and physics tests. Run from the addon folder: texlua tests/shuffle-test.lua

local ROOT = (arg and arg[0] and arg[0]:match("^(.-)tests[/\\]")) or ""
local ns = { charDB = {} }
for _, file in ipairs({ "Games.lua", "games/ShufflePhysics.lua", "games/Shuffle.lua", "games/ShuffleBot.lua" }) do
    assert(loadfile(ROOT .. file))("MaliGuildGames", ns)
end
local S, physics = ns.games.shuffleboard, ns.shufflephysics
local L, W, R, START = physics.L, physics.W, physics.R, physics.START
local FLAT = { decel = physics.DECEL, drift = 0 }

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
        .. " (turn " .. tostring(state.turn) .. ")")
    S.Apply(state, seat, move)
end

local function Slide(pucks, throw, quirks)
    throw.id, throw.seat = throw.id or 99, throw.seat or 1
    return physics.Throw(pucks, throw, quirks or FLAT)
end

local function Find(list, id)
    for _, p in ipairs(list) do
        if p.id == id then return p end
    end
end

local function Dump(list)
    local out = {}
    for _, p in ipairs(list) do out[#out + 1] = p.id .. ":" .. p.x .. "," .. p.y .. "," .. tostring(p.down) end
    return table.concat(out, " ")
end

-- A table with only these pucks on it, this seat to throw.
local function Setup(pucks, seat, thrown)
    local state = S.New(2, 1, "test")
    state.quirks = FLAT
    state.pucks = {}
    for i, p in ipairs(pucks) do state.pucks[i] = { id = i, seat = p[1], x = p[2], y = p[3] } end
    state.nextId = #pucks + 1
    state.turn = seat or 1
    state.thrown = thrown or { 0, 0 }
    return state
end

local function Straight(y, speed)
    return S.ThrowMove({ y = y, dx = 10000, dy = 0, speed = speed })
end

Test("physics: the same throw comes out the same, every time, to the last bit", function()
    local pucks = { { id = 1, seat = 1, x = 900, y = 90 }, { id = 2, seat = 2, x = 960, y = 120 }, { id = 3, seat = 2, x = 760, y = 40 } }
    local quirks = physics.Quirks("abc")
    local first = Dump((Slide(pucks, { y = 100, dx = 9990, dy = 120, speed = 760 }, quirks)))
    for _ = 1, 5 do
        Check(Dump((Slide(pucks, { y = 100, dx = 9990, dy = 120, speed = 760 }, quirks))) == first, "a throw came out differently")
    end
end)

Test("physics: a puck slides as far as its speed says, and the table's speed and drift shift it", function()
    for _, dist in ipairs({ 650, 800, 910 }) do
        local out = Slide({}, { y = 100, dx = 1, dy = 0, speed = physics.SpeedFor(dist) })
        local p = out[1]
        Check(math.abs(p.x - (START + dist)) < 3, ("aimed %d, slid %.1f"):format(dist, p.x - START))
        Check(p.y == 100, "a straight throw on a flat table drifted")
    end
    local slow = { decel = physics.DECEL * 1.03, drift = 3 }
    local p = Slide({}, { y = 100, dx = 1, dy = 0, speed = physics.SpeedFor(900) }, slow)[1]
    Check(p.x < START + 900 - 20, "a slow table didn't shorten the slide: " .. p.x)
    Check(p.y > 100 + 3, "the drift didn't move it: " .. p.y)
    local sway = slow.drift / (2 * slow.decel) * (p.x - START)
    Check(math.abs((p.y - 100) - sway) < 1.5, ("drift sway %.2f, expected about %.2f"):format(p.y - 100, sway))
end)

Test("physics: 100% power stops on the aim, and the hardest throw is 110% of the longest aim", function()
    for _, dist in ipairs({ 700, 905, 940 }) do
        local p = Slide({}, { y = 100, dx = 1, dy = 0, speed = physics.Speed(1, dist) })[1]
        Check(math.abs(p.x - (START + dist)) < 3, ("100%% of %d slid %.1f"):format(dist, p.x - START))
    end
    Check(math.abs(physics.Hardest() - physics.Speed(physics.TOP, L + 40 - START)) < 1e-9, "the hardest throw")
    Check(physics.Hardness(physics.Speed(1, 900)) < 0.6 and physics.Hardness(physics.Hardest()) == 1, "hardness")
    Check(S.Wander(physics.Speed(1, 900)) == 0, "a draw wandered")
    Check(math.abs(S.Wander(physics.Hardest()) - 1) < 1e-9, "the hardest throw should wander a degree")
end)

Test("physics: the table quirks come from the game's seed and stay small", function()
    local a, b = physics.Quirks("seed-1"), physics.Quirks("seed-1")
    Check(a.decel == b.decel and a.drift == b.drift, "the same seed gave different tables")
    local spread = {}
    for i = 1, 200 do
        local q = physics.Quirks("k" .. i)
        Check(q.decel >= physics.DECEL * 0.969 and q.decel <= physics.DECEL * 1.031, "decel out of range: " .. q.decel)
        Check(math.abs(q.drift) <= 3.5, "drift out of range: " .. q.drift)
        spread[q.drift > 0 and "right" or "left"] = true
    end
    Check(spread.right and spread.left, "tables only ever drift one way")
end)

Test("physics: too hard drops it into the end gutter, too wide into a side one", function()
    local out, events = Slide({}, { y = 100, dx = 1, dy = 0, speed = 900 })
    Check(out[1].down == "end", "a slam stayed on: " .. Dump(out))
    Check(out[1].x == L + physics.GUTTER / 2, "it didn't settle in the gutter: " .. out[1].x)
    Check(#events.drops == 1 and events.drops[1][3] == "end", "no drop event")
    out = Slide({}, { y = 100, dx = 10000, dy = 2500, speed = 640 })
    Check(out[1].down == "right", "a wide throw stayed on: " .. Dump(out))
    out = Slide({}, { y = 100, dx = 10000, dy = -2500, speed = 640 })
    Check(out[1].down == "left", "a wide throw stayed on: " .. Dump(out))
end)

Test("physics: a full hit stops the thrower and sends the other puck on, hard enough off the end", function()
    local target = { id = 1, seat = 2, x = 800, y = 100 }
    local contact = 150
    local speed = math.sqrt(contact * contact + 2 * physics.DECEL * (800 - 2 * R - START))
    local out, events = Slide({ target }, { y = 100, dx = 1, dy = 0, speed = speed })
    local hit, mine = Find(out, 1), Find(out, 99)
    Check(#events.hits >= 1, "no hit")
    Check(math.abs(mine.x - (800 - 2 * R)) < 12, "the thrower didn't stop near the hit: " .. mine.x)
    Check(hit.x > 830 and hit.x < 900, "the hit puck went the wrong way: " .. hit.x)
    out = Slide({ target }, { y = 100, dx = 1, dy = 0, speed = 760 })
    Check(Find(out, 1).down == "end", "a hard hit didn't knock it off: " .. Dump(out))
    Check(not Find(out, 99).down, "the thrower followed it off: " .. Dump(out))
end)

Test("physics: a puck in the gutter is out of the way", function()
    local pucks = { { id = 1, seat = 2, x = 500, y = physics.W + physics.GUTTER / 2, down = "right" } }
    local out = Slide(pucks, { y = W - R, dx = 1, dy = 0, speed = physics.SpeedFor(600) })
    Check(math.abs(Find(out, 99).x - (START + 600)) < 3, "a gutter puck got in the way")
end)

Test("scoring: zones count once a puck is wholly past the line, a hanger is 4", function()
    Check(S.Worth(700 + R - 0.5) == 0, "short of the foul line scored")
    Check(S.Worth(700 + R) == 1, "the 1 zone")
    Check(S.Worth(physics.TWO + R - 1) == 1, "on the 2 line counted as 2")
    Check(S.Worth(physics.TWO + R) == 2, "the 2 zone")
    Check(S.Worth(physics.THREE + R) == 3, "the 3 zone")
    Check(S.Worth(L - R + 0.5) == 4 and S.Worth(L) == 4, "a hanger")
    Check(S.Worth(L + 0.5) == 0, "off the end scored")
end)

Test("scoring: only the furthest puck's owner scores, each puck past the other's best", function()
    local leader, points = S.Count({
        { id = 1, seat = 1, x = 970, y = 50 }, { id = 2, seat = 1, x = 860, y = 90 }, { id = 3, seat = 1, x = 760, y = 120 },
        { id = 4, seat = 2, x = 850, y = 150 }, { id = 5, seat = 2, x = 990, y = 20, down = "end" },
    })
    Check(leader == 1 and points == 3 + 2, "got " .. tostring(leader) .. " " .. points)
    leader, points = S.Count({ { id = 1, seat = 2, x = 995, y = 50 }, { id = 2, seat = 1, x = 980, y = 90 } })
    Check(leader == 2 and points == 4, "a hanger: " .. tostring(leader) .. " " .. points)
    leader, points = S.Count({})
    Check(leader == nil and points == 0, "an empty table scored")
end)

Test("rules: short of the foul line comes off after every throw", function()
    local state = Setup({ { 2, 900, 60 } }, 1)
    Play(state, 1, Straight(100, physics.SpeedFor(500)))
    Check(#state.pucks == 1, "the short puck stayed: " .. Dump(state.pucks))
    Check(#state.action.dead == 1, "no dead puck in the action")
    Check(state.turn == 2, "the turn didn't pass")
end)

Test("rules: knocking the other player's puck off is named", function()
    local state = Setup({ { 2, 800, 100 } }, 1)
    Play(state, 1, Straight(100, 760))
    Check(state.action.knocked[1] == 1, "no knock-off recorded")
    Check(#state.pucks == 1 and state.pucks[1].id == 2, "the knocked puck stayed on the table: " .. Dump(state.pucks))
    Check(state.action.dead[1] == 1, "the knocked puck wasn't taken off once the throw stopped")
    Check(S.Shout(state.action) == "Knocked off!", "no shout: " .. tostring(S.Shout(state.action)))
    state = Setup({}, 1)
    Play(state, 1, Straight(100, physics.SpeedFor(L - START - 7)))
    Check(#state.action.hangers == 1 and S.Shout(state.action) == "Hanger!", "no hanger: " .. Dump(state.pucks))
end)

Test("rules: the round ends after eight throws; the scorer throws first next round, no score keeps the hammer", function()
    local state = S.New(2, 1, "round")
    state.quirks = FLAT
    Check(state.turn == 1 and state.hammer == 2, "player 1 should throw first without the hammer")
    local order = {}
    local seat = 1
    for i = 1, 8 do
        order[i] = state.turn
        seat = state.turn
        local speed = seat == 1 and physics.SpeedFor(915) or physics.SpeedFor(500)
        Play(state, seat, Straight(30 + i * 18, speed))
    end
    Check(table.concat(order) == "12121212", "the order was " .. table.concat(order))
    Check(state.round == 2 and state.scores[1] >= 4 and state.scores[2] == 0, "scores " .. state.scores[1] .. "-" .. state.scores[2])
    Check(state.hammer == 2 and state.turn == 1, "the scorer should throw first again")
    Check(state.action.score.scorer == 1, "no round score in the action")
    for i = 1, 8 do
        seat = state.turn
        Play(state, seat, Straight(30 + i * 18, physics.SpeedFor(500)))
    end
    Check(state.round == 3 and state.hammer == 2 and state.turn == 1, "no score should keep the hammer")
end)

Test("rules: the first to the race wins", function()
    local state = S.New(2, 2, "race", nil, "chill", { race = "11" })
    state.quirks = FLAT
    state.scores = { 9, 8 }
    Check(state.turn == 2, "seat 2 was meant to start")
    for i = 1, 8 do
        local seat = state.turn
        local speed = seat == 1 and physics.SpeedFor(915) or physics.SpeedFor(500)
        Play(state, seat, Straight(30 + i * 18, speed))
    end
    local result = S.Result(state)
    Check(result and result.winner == 1, "nobody won")
    Check(S.Turn(state) == nil, "the game went on")
    Check(S.ResultLine(state, result):match("^%d+ to 8$"), "result line " .. S.ResultLine(state, result))
end)

Test("moves: bad throws are refused", function()
    local state = Setup({}, 1)
    Check(not S.Legal(state, 2, Straight(100, 600)), "out of turn")
    Check(not S.Legal(state, 1, "t1/2/3"), "too few fields")
    Check(not S.Legal(state, 1, "t25600/0/0/600"), "no forward")
    Check(not S.Legal(state, 1, "t25600/1000/5000/600"), "too steep")
    Check(not S.Legal(state, 1, "t25600/10000/0/1200"), "too fast")
    Check(not S.Legal(state, 1, "t100/10000/0/600"), "off the side")
    Check(not S.Legal(state, 1, "t25600/10000/0/600x"), "junk")
    Check(S.Legal(state, 1, "t25600/10000/0/600"), "a fine throw was refused")
end)

Test("whole games finish at every level and in both modes, and save and load the same at every step", function()
    math.randomseed(7)
    for _, mode in ipairs({ "chill", "clutch" }) do
        for _, level in ipairs({ "easy", "normal", "hard" }) do
            local state = S.New(2, 1, "game-" .. mode .. level, nil, mode, { race = "11" })
            local throws = 0
            while S.Turn(state) and throws < 400 do
                local seat = S.Turn(state)
                local move = S.Bot(S.Load(S.Save(state)), seat, level)
                Play(state, seat, move)
                local text = S.Save(state)
                Check(S.Save(S.Load(text)) == text, "save/load changed the game: " .. text)
                throws = throws + 1
            end
            local result = S.Result(state)
            Check(result and result.winner, mode .. "/" .. level .. " didn't finish in " .. throws .. " throws")
            print(("      %s %s: %d-%d in %d rounds"):format(mode, level, state.scores[1], state.scores[2], state.round))
        end
    end
end)

Test("Jester's draws: a hard Jester scores on an empty table, an easy one scatters", function()
    math.randomseed(11)
    local function Rate(level)
        local scored = 0
        for i = 1, 40 do
            local state = Setup({}, 1)
            state.key = "draw" .. i
            state.quirks = physics.Quirks(state.key)
            state.round = 3
            Play(state, 1, S.Choose(state, 1, level))
            local p = state.pucks[1]
            if p and not p.down and S.Worth(p.x) >= 2 then scored = scored + 1 end
        end
        return scored / 40
    end
    local hard, easy = Rate("hard"), Rate("easy")
    print(("      2 or better: hard %.0f%%, easy %.0f%%"):format(hard * 100, easy * 100))
    Check(hard >= 0.7, "hard Jester missed too often")
    Check(easy < hard, "easy Jester was as good as hard")
end)

Test("Jester knocks a scoring puck off when he can", function()
    math.randomseed(3)
    local knocked = 0
    for i = 1, 20 do
        local state = Setup({ { 2, 975, 100 } }, 1, { 3, 4 })
        state.round = 3
        Play(state, 1, S.Choose(state, 1, "hard"))
        local leader = S.Count(state.pucks)
        if state.action.score and state.action.score.scorer == 1 then knocked = knocked + 1 end
        if not state.action.score and leader == 1 then knocked = knocked + 1 end
    end
    print("      won the round " .. knocked .. " of 20")
    Check(knocked >= 12, "he couldn't take the round from a puck in the 3")
end)

print(("\n%d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
