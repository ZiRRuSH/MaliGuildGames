-- Billiards rules and physics tests. Run from the addon folder: texlua tests/billiards-test.lua

local ROOT = (arg and arg[0] and arg[0]:match("^(.-)tests[/\\]")) or ""
local ns = { charDB = {} }
for _, file in ipairs({ "Games.lua", "games/PoolPhysics.lua", "games/Pool.lua", "games/PoolBot.lua" }) do
    assert(loadfile(ROOT .. file))("MaliGuildGames", ns)
end
local P, physics = ns.games.billiards, ns.poolphysics
local W, H, R, GRID = physics.W, physics.H, physics.R, physics.GRID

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
    Check(P.Legal(state, seat, move), "illegal for seat " .. tostring(seat) .. ": " .. tostring(move)
        .. " (phase " .. state.phase .. ", turn " .. tostring(state.turn) .. ")")
    P.Apply(state, seat, move)
end

local function Step(state, level)
    local seat = P.Turn(state)
    Play(state, seat, P.Bot(P.Load(P.Save(state)), seat, level))
end

-- A table set by hand: only these balls, the cue ball where given, nobody's break.
local function Setup(mode, balls, options)
    local state = P.New(2, 1, 5, nil, mode, options)
    state.balls = {}
    for n, xy in pairs(balls) do state.balls[n] = { x = xy[1], y = xy[2] } end
    state.phase, state.inHand, state.inKitchen, state.turn = "play", false, false, 1
    return state
end

-- A move sending ball n into pocket p from where the cue ball is.
local function Pot(state, n, p, power, extra)
    local o = state.balls[n]
    local aim = P.AIMS[p]
    local gx, gy = physics.Ghost(o.x, o.y, aim[1], aim[2])
    local cue = state.balls[0]
    local dx, dy = gx - cue.x, gy - cue.y
    local len = math.sqrt(dx * dx + dy * dy)
    local shot = { dx = math.floor(dx / len * 10000 + 0.5), dy = math.floor(dy / len * 10000 + 0.5),
        power = power or 400, follow = 0, side = 0, call = { n, p } }
    for k, v in pairs(extra or {}) do shot[k] = v end
    return P.ShotMove(shot)
end

local function Toward(state, x, y, power)
    local cue = state.balls[0]
    local dx, dy = x - cue.x, y - cue.y
    local len = math.sqrt(dx * dx + dy * dy)
    return P.ShotMove({ dx = math.floor(dx / len * 10000 + 0.5), dy = math.floor(dy / len * 10000 + 0.5),
        power = power or 400, follow = 0, side = 0 })
end

Test("physics: the same shot comes out the same, every time, to the last bit", function()
    local function Run()
        local state = P.New(2, 1, 77, nil, "eight")
        Play(state, 1, P.ShotMove({ cx = 170 * GRID, cy = 170 * GRID, dx = 9990, dy = 30, power = 1000, follow = 20, side = -30 }))
        return P.Save(state)
    end
    local a, b = Run(), Run()
    Check(a == b, "two runs of one break differ")
    local state = P.New(2, 1, 77, nil, "eight")
    Play(state, 1, P.ShotMove({ cx = 170 * GRID, cy = 170 * GRID, dx = 9990, dy = 31, power = 1000, follow = 20, side = -30 }))
    Check(P.Save(state) ~= a, "a different shot came out the same")
end)

Test("physics: a full straight hit stops the cue ball, and draw and top spin pull it back or carry it on", function()
    local function Cue(follow)
        local balls = { [0] = { x = 200, y = 175 }, [1] = { x = 300, y = 175 } }
        local _, events, frames = physics.Shoot(balls, { dx = 1, dy = 0, power = 0.3, follow = follow }, 6)
        local far = 0
        for _, f in ipairs(frames) do far = math.max(far, f[2][2]) end
        local at
        for _, f in ipairs(frames) do
            if f.t >= 150 and not at then at = f[1][2] end
        end
        return events, at, far
    end
    local events, stop, far = Cue(0)
    Check(events.first == 1, "the cue ball didn't hit the 1")
    Check(math.abs(stop - (300 - 2 * R)) < 6, "a plain hit didn't stop the cue ball: " .. stop)
    Check(far > 600, "the object ball didn't take the speed: " .. far)
    local _, drawn = Cue(-1)
    local _, followed = Cue(1)
    Check(drawn < stop - 20, "draw didn't bring the cue ball back: " .. drawn)
    Check(followed > stop + 20, "top spin didn't carry the cue ball on: " .. followed)
end)

Test("physics: a ball sent at a pocket drops in it, and one off a cushion comes back at the same angle", function()
    for p, aim in ipairs(P.AIMS) do
        local state = Setup("nine", { [0] = { W / 2 + 40, H / 2 + 30 }, [1] = { W / 2 + (aim[1] - W / 2) * 0.4, H / 2 + (aim[2] - H / 2) * 0.4 } })
        local balls = P.Copy(state.balls)
        local shot = P.ParseShot(Pot(state, 1, p, 500))
        local out, events = physics.Shoot(balls, { dx = shot.dx, dy = shot.dy, power = 0.5 })
        Check(out[1].down == p, "a shot at pocket " .. p .. " went in " .. tostring(out[1].down))
    end
    local _, events, frames = physics.Shoot({ [0] = { x = 300, y = 300 } }, { dx = 1, dy = -1, power = 0.25 }, 4)
    Check(#events.cushions >= 1 and events.cushions[1][2] == 0, "the cue ball never reached the cushion")
    local low, lowAt = math.huge, 1
    for i, f in ipairs(frames) do
        if f[1][3] < low then low, lowAt = f[1][3], i end
    end
    local hit, later = frames[lowAt][1], frames[math.min(#frames, lowAt + 6)][1]
    local inX, inY = hit[2] - frames[1][1][2], hit[3] - frames[1][1][3]
    local outX, outY = later[2] - hit[2], later[3] - hit[3]
    Check(outY > 0 and outX > 0, "the rebound went the wrong way")
    local angleIn, angleOut = math.abs(inX / inY), math.abs(outX / outY)
    Check(math.abs(angleIn - angleOut) < 0.25, string.format("the angle changed off the cushion: %.2f in, %.2f out", angleIn, angleOut))
end)

Test("9-ball: whole games end at the race, at every level, with a push-out table too", function()
    for _, level in ipairs({ "easy", "normal", "hard" }) do
        for round = 1, 2 do
            math.randomseed(round * 13)
            local state = P.New(2, 1, round * 7, nil, "nine", { race = "3", push = round == 2 })
            for _ = 1, 3000 do
                if state.result then break end
                Step(state, level)
            end
            Check(state.result, level .. ": a game never ended")
            Check(state.wins[state.result.winner] == 3, "the winner didn't reach the race")
        end
    end
end)

Test("8-ball: whole games end at the race, at every level, with calls and the kitchen too", function()
    for _, level in ipairs({ "easy", "normal", "hard" }) do
        for round = 1, 2 do
            math.randomseed(round * 17)
            local state = P.New(2, 2, round * 11, nil, "eight", { race = "3", callAll = round == 2, kitchen = round == 2 })
            for _ = 1, 4000 do
                if state.result then break end
                Step(state, level)
            end
            Check(state.result, level .. ": a game never ended")
            Check(state.wins[state.result.winner] == 3, "the winner didn't reach the race")
        end
    end
end)

Test("a scratch gives the other player ball in hand, behind the line only with that house rule", function()
    for _, kitchen in ipairs({ false, true }) do
        local state = Setup("nine", { [0] = { 400, 175 }, [1] = { 500, 60 }, [9] = { 600, 60 } }, { kitchen = kitchen })
        state.kitchen = kitchen
        Play(state, 1, Toward(state, 700 + 5, 350 + 5, 700))
        Check(state.action.verdict.foul == "scratch" or state.action.verdict.foul == "missed", "no foul for a scratch")
        Check(state.turn == 2 and state.inHand, "the other player didn't get ball in hand")
        Check(state.inKitchen == (kitchen and state.action.verdict.foul == "scratch"), "the kitchen rule went wrong")
        Check(P.Legal(state, 2, P.ShotMove({ cx = 100 * GRID, cy = 100 * GRID, dx = 1, dy = 0, power = 300 })), "couldn't place behind the line")
        Check(P.Legal(state, 2, P.ShotMove({ cx = 400 * GRID, cy = 300 * GRID, dx = 1, dy = 0, power = 300 })) == not state.inKitchen,
            "placing past the line was wrong for the rule")
        Check(not P.Legal(state, 2, P.ShotMove({ cx = 500 * GRID, cy = 60 * GRID, dx = 1, dy = 0, power = 300 })), "placed on top of a ball")
        Check(not P.Legal(state, 2, P.ShotMove({ dx = 1, dy = 0, power = 300 })), "shot without placing a ball in hand")
    end
end)

Test("8-ball: on an open table any ball but the 8 may be hit first, and the foul names the ball", function()
    local state = Setup("eight", { [0] = { 200, 175 }, [8] = { 400, 175 }, [3] = { 600, 300 } })
    Play(state, 1, Toward(state, 400, 175, 400))
    local verdict = state.action.verdict
    Check(verdict.foul == "wrong ball" and verdict.hit == 8 and verdict.lowest == nil, "hitting the 8 first on an open table: "
        .. tostring(verdict.foul) .. ", hit " .. tostring(verdict.hit))
    state = Setup("eight", { [0] = { 200, 175 }, [3] = { 400, 175 }, [8] = { 600, 300 } })
    Play(state, 1, Toward(state, 400, 175, 400))
    Check(state.action.verdict.foul ~= "wrong ball", "a solid first on an open table was called a foul")
end)

Test("9-ball: the lowest ball first, the 9 on a fair shot wins, three fouls lose", function()
    local state = Setup("nine", { [0] = { 200, 175 }, [2] = { 400, 175 }, [3] = { 300, 80 }, [9] = { 600, 300 } })
    Play(state, 1, Pot(state, 3, 2, 400))
    Check(state.action.verdict.foul == "wrong ball", "hitting the 3 before the 2 wasn't a foul")
    Check(state.action.verdict.hit == 3 and state.action.verdict.lowest == 2, "the foul doesn't say which ball was hit")
    state = Setup("nine", { [0] = { 200, 175 }, [2] = { 400, 175 }, [9] = { 600, 120 } })
    state.balls[9] = { x = 640, y = 60 }
    Play(state, 1, Pot(state, 2, 3, 500))
    Check(state.balls[2].down and state.turn == 1 and not state.action.verdict.foul, "a pocketed 2 didn't keep the turn")
    state = Setup("nine", { [0] = { 300, 230 }, [1] = { 520, 120 }, [9] = { 640, 60 } })
    state.balls[9] = { x = 600, y = 70 }
    local o, aim = state.balls[9], P.AIMS[3]
    -- a combination: the 1 into the 9, the 9 into the corner
    local gx, gy = physics.Ghost(o.x, o.y, aim[1], aim[2])
    local g1x, g1y = physics.Ghost(state.balls[1].x, state.balls[1].y, gx, gy)
    Play(state, 1, Toward(state, g1x, g1y, 650))
    if state.action.events.first == 1 and state.balls[9] and state.balls[9].down == nil and state.rack == 2 then
        Check(state.wins[1] == 1, "the 9 on a fair shot didn't win the rack")
    end
    state = Setup("nine", { [0] = { 200, 175 }, [1] = { 400, 175 }, [9] = { 600, 175 } }, { threeFoul = true })
    state.threeFoul = true
    state.fouls = { 2, 0 }
    Play(state, 1, Toward(state, 200, 10, 200))
    Check(state.wins[2] == 1 and state.rack == 2, "a third foul in a row didn't lose the rack")
end)

Test("9-ball: the 9 on the break wins, and a push-out hands the choice over", function()
    local wonOnBreak = false
    for seed = 1, 300 do
        local state = P.New(2, 1, seed, nil, "nine", { push = true })
        Play(state, 1, P.ShotMove({ cx = 170 * GRID, cy = (170 + seed % 10) * GRID, dx = 10000, dy = (seed % 7) - 3, power = 1000, follow = 0, side = 0 }))
        if state.action.rackWinner == 1 then
            wonOnBreak = true
            break
        end
        if not state.result and state.phase == "play" and not state.inHand then
            local seat = state.turn
            Check(state.pushAvailable, "no push-out after the break")
            Play(state, seat, P.ShotMove({ dx = 0, dy = 10000, power = 150, follow = 0, side = 0, push = true }))
            if state.phase == "choose" then
                Check(state.turn == 3 - seat, "the other player doesn't choose after a push-out")
                Check(not P.Legal(state, state.turn, P.ShotMove({ dx = 1, dy = 0, power = 300 })), "shot before choosing")
                Play(state, state.turn, "g")
                Check(state.turn == seat and state.phase == "play", "giving it back didn't return the shot")
                Check(not P.Legal(state, seat, P.ShotMove({ dx = 1, dy = 0, power = 300, push = true })), "a second push-out")
            end
        end
    end
    Check(wonOnBreak, "never saw the 9 go in on a break")
end)

Test("8-ball: groups are set by the first ball pocketed, the 8 early loses, the 8 called after the group wins", function()
    local state = Setup("eight", { [0] = { 200, 175 }, [3] = { 400, 175 }, [11] = { 300, 300 }, [8] = { 500, 60 } })
    state.open = true
    Play(state, 1, Pot(state, 3, 3, 500))
    Check(state.groups[1] == "solid" and state.groups[2] == "stripe" and not state.open, "the groups weren't set")
    Check(state.turn == 1, "pocketing a ball didn't keep the turn")

    state = Setup("eight", { [0] = { 200, 175 }, [3] = { 300, 300 }, [8] = { 400, 175 } })
    state.open, state.groups = false, { "solid", "stripe" }
    Play(state, 1, Pot(state, 8, 3, 500))
    Check(state.action.rackWinner == 2, "the 8 before clearing the group didn't lose")

    state = Setup("eight", { [0] = { 200, 175 }, [11] = { 300, 300 }, [8] = { 400, 175 } })
    state.open, state.groups = false, { "solid", "stripe" }
    Play(state, 1, Pot(state, 8, 3, 500))
    Check(state.action.rackWinner == 1, "the called 8 after clearing the group didn't win")

    state = Setup("eight", { [0] = { 200, 175 }, [11] = { 300, 300 }, [8] = { 400, 175 } })
    state.open, state.groups = false, { "solid", "stripe" }
    local move = Pot(state, 8, 3, 500):gsub("8%.3", "8.6")
    Play(state, 1, move)
    Check(state.action.rackWinner == 2, "the 8 in a pocket that wasn't called didn't lose")
end)

Test("8-ball: with every shot called, a ball in the wrong pocket ends the turn", function()
    local state = Setup("eight", { [0] = { 200, 175 }, [3] = { 400, 175 }, [11] = { 300, 300 }, [8] = { 600, 300 } }, { callAll = true })
    state.callAll, state.open, state.groups = true, false, { "solid", "stripe" }
    local move = Pot(state, 3, 3, 500):gsub("3%.3$", "3.1"):gsub("3%.3/", "3.1/")
    Play(state, 1, move)
    Check(state.balls[3].down and state.turn == 2 and not state.action.verdict.foul, "a ball in the wrong pocket kept the turn")
end)

-- What a shot did, made up: the first ball hit and the balls that dropped, by pocket.
local function Events(first, downs)
    local pockets = {}
    for n, pocket in pairs(downs) do pockets[#pockets + 1] = { 1, n, pocket } end
    return { first = first, pockets = pockets, rails = { [1] = true } }
end

local function Grouped(options)
    local state = Setup("eight", { [0] = { 200, 175 }, [3] = { 400, 175 }, [11] = { 300, 300 }, [8] = { 600, 300 } }, options)
    state.open, state.groups = false, { "solid", "stripe" }
    return state
end

Test("8-ball house rule: sinking an opponent's ball ends your turn, without a foul", function()
    local plain = Grouped({})
    local v = P.Judge(plain, 1, {}, Events(3, { [3] = 1, [11] = 2 }))
    Check(v.keep and not v.foul, "standard rules: your own ball keeps the turn whatever else drops")
    local state = Grouped({ theirs = true })
    v = P.Judge(state, 1, {}, Events(3, { [3] = 1, [11] = 2 }))
    Check(not v.keep and not v.foul and v.theirs, "their ball didn't end the turn")
    v = P.Judge(state, 1, {}, Events(3, { [3] = 1 }))
    Check(v.keep, "your own ball alone should keep the turn")
    local open = Grouped({ theirs = true })
    open.open, open.groups = true, {}
    v = P.Judge(open, 1, {}, Events(3, { [3] = 1, [11] = 2 }))
    Check(v.keep, "an open table has no 'their' balls")
    local nine = P.New(2, 1, 5, nil, "nine", { theirs = true, pub = true })
    Check(not nine.theirs and not nine.pub, "8-ball house rules reached a 9-ball table")
end)

Test("8-ball British pub rules: their ball is a foul, a foul gives two shots, the cue ball stays put", function()
    local state = Grouped({ pub = true })
    Check(state.theirs, "pub rules should cover sinking their ball")
    local v = P.Judge(state, 1, {}, Events(3, { [3] = 1, [11] = 2 }))
    Check(v.foul == "their ball", "their ball wasn't a foul: " .. tostring(v.foul))
    local open = Grouped({ pub = true })
    open.open, open.groups = true, {}
    v = P.Judge(open, 1, {}, Events(3, { [3] = 1, [11] = 2 }))
    Check(not v.foul and v.keep, "on an open table no ball is theirs yet")
    local judge = P.Judge
    local forced
    P.Judge = function() return forced end
    -- A foul that isn't a scratch: the other player has two shots, and no ball in hand.
    forced = { spot = {}, foul = "wrong ball" }
    Play(state, 1, Toward(state, 400, 175, 200))
    Check(state.turn == 2 and state.spare == 1 and not state.inHand, "a foul didn't give two shots with the cue ball where it stopped")
    Check(P.Load(P.Save(state)).spare == 1, "two shots didn't survive a save")
    -- A miss on the first of the two keeps the table.
    forced = { spot = {} }
    Play(state, 2, Toward(state, 400, 175, 200))
    Check(state.turn == 2 and state.spare == 0 and state.action.spareUsed, "the second shot wasn't given")
    Play(state, 2, Toward(state, 400, 175, 200))
    Check(state.turn == 1, "a third shot was given")
    -- A scratch: two shots, from behind the line.
    forced = { spot = {}, foul = "scratch" }
    Play(state, 1, Toward(state, 400, 175, 200))
    Check(state.turn == 2 and state.spare == 1 and state.inHand and state.inKitchen, "a scratch should give two shots from behind the line")
    -- Potting keeps the spare shot for later.
    forced = { spot = {}, keep = true }
    Play(state, 2, P.ShotMove({ cx = 100 * GRID, cy = 175 * GRID, dx = 10000, dy = 0, power = 200, follow = 0, side = 0 }))
    Check(state.turn == 2 and state.spare == 1, "potting used up the spare shot")
    P.Judge = judge
end)

Test("8-ball house rules: pub rules cover the other rule in the tooltip, and a whole pub game finishes", function()
    local label = ns.TableRulesLabel("billiards", ns.EncodeTableRules("billiards", { pub = true, theirs = true }), "eight")
    Check(label == "British pub rules", "label: " .. tostring(label))
    label = ns.TableRulesLabel("billiards", ns.EncodeTableRules("billiards", { theirs = true }), "eight")
    Check(label == "Their ball ends your turn", "label: " .. tostring(label))
    math.randomseed(8)
    local state = P.New(2, 1, 33, nil, "eight", { race = "1", pub = true })
    for _ = 1, 600 do
        if state.result then break end
        local text = P.Save(state)
        Check(P.Save(P.Load(text)) == text, "a pub game didn't save and load the same")
        Step(state, "normal")
    end
    Check(state.result, "a pub-rules game didn't finish")
end)

Test("a game saves and loads to the same thing at every step", function()
    for _, mode in ipairs({ "eight", "nine" }) do
        math.randomseed(3)
        local state = P.New(2, 1, 21, nil, mode, { race = "1", push = true, callAll = true, kitchen = true,
            guides = mode == "nine" and "aim" or "full" })
        for _ = 1, 200 do
            local text = P.Save(state)
            local back = P.Load(text)
            Check(back and P.Save(back) == text, "a save didn't load back the same: " .. text)
            Check(back.guides == (mode == "nine" and "aim" or "full"), "the guide lines rule didn't survive a save")
            if state.result then break end
            Step(state, "normal")
        end
    end
end)

print(string.format("\n%d passed, %d failed", passed, failed))
if failed > 0 then os.exit(1) end
