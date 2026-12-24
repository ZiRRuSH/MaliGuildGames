local _, ns = ...
local physics = ns.poolphysics

-- Pool for two: 8-ball and 9-ball. A move is a shot: where the cue ball goes
-- when it's in hand, the aim, the power and the spin. Every client runs the
-- same simulation from it, so only the shot travels.
local pool = {
    name = "Billiards",
    icon = "game-billiards",
    version = 4,
    seats = 2,
    modes = { { "eight", "8-Ball" }, { "nine", "9-Ball" } },
    defaultMode = "eight",
    modeLabel = "Type",
    tableRules = {
        { key = "race", label = "Race to", short = "Race to", default = "3", house = true,
          choices = { { "1", "1 rack" }, { "3", "3 racks" }, { "5", "5 racks" } },
          help = "The first player to win this many racks wins the game." },
        { key = "kitchen", label = "Behind the line", short = "Kitchen", default = false,
          on = "Scratch: behind the line", off = "Scratch: anywhere", house = true,
          help = "After a scratch, the cue ball goes behind the head string instead of anywhere." },
        { key = "callAll", modes = { eight = true }, label = "Call every shot", short = "Call shots", default = false,
          on = "Call every shot", off = "Call the 8", house = true,
          help = "Call a pocket for every shot: only a ball that drops in it counts, combos too. The 8 is always called." },
        { key = "threeFoul", modes = { nine = true }, label = "Three fouls", short = "3 fouls", default = true,
          on = "Three fouls lose", off = "No three-foul rule", house = true,
          help = "Three fouls in a row lose the rack. Your plate warns you on two." },
        { key = "guides", label = "Guide lines", short = "Guides", default = "full",
          choices = { { "full", "Full" }, { "aim", "Aim only" } },
          help = "Full shows where the hit ball and the cue ball go after contact. Aim only shows just the line to the first ball." },
        { key = "push", modes = { nine = true }, label = "Push-out", default = false,
          on = "Push-out", off = "No push-out", house = true,
          help = "On the shot after the break you may push out. Nothing has to be hit, and your opponent chooses who shoots next." },
        { key = "theirs", modes = { eight = true }, label = "Sinking an opponent's ball ends your turn", default = false,
          on = "Their ball ends your turn", house = true, impliedBy = "pub",
          help = "If one of your opponent's balls drops, your turn ends, even when one of yours went down too. It isn't a foul." },
        { key = "pub", modes = { eight = true }, label = "British pub rules (two shots)", default = false,
          on = "British pub rules", house = true,
          help = "Sinking your opponent's ball is a foul. A foul gives the other player two shots instead of ball in hand, and the cue ball stays where it stopped, or goes behind the line after a scratch." },
    },
}

local W, H, R = physics.W, physics.H, physics.R
local GRID = physics.GRID

function pool.Other(seat)
    return 3 - seat
end

-- The rack ---------------------------------------------------------------------------

-- A small generator every client seeds the same way, so the rack is the same everywhere.
local function Shuffler(text)
    local seed = 0
    for i = 1, #text do seed = (seed * 31 + text:byte(i)) % 2147483647 end
    if seed == 0 then seed = 1 end
    return function(n)
        seed = (seed * 48271) % 2147483647
        return seed % n + 1
    end
end

local function Shuffle(list, random)
    for i = #list, 2, -1 do
        local j = random(i)
        list[i], list[j] = list[j], list[i]
    end
    return list
end

-- 8-ball: the 8 in the middle, a solid and a stripe in the back corners.
-- 9-ball: a diamond with the 1 at the front and the 9 in the middle.
local function RackBalls(state)
    local random = Shuffler(state.key .. "#" .. state.rack)
    if state.mode == "nine" then
        local rest = Shuffle({ 2, 3, 4, 5, 6, 7, 8 }, random)
        local order = { 1, rest[1], rest[2], rest[3], 9, rest[4], rest[5], rest[6], rest[7] }
        return physics.Rack({ 1, 2, 3, 2, 1 }, order)
    end
    local solids = Shuffle({ 1, 2, 3, 4, 5, 6, 7 }, random)
    local stripes = Shuffle({ 9, 10, 11, 12, 13, 14, 15 }, random)
    local back = random(2) == 1
    local corners = back and { solids[1], stripes[1] } or { stripes[1], solids[1] }
    local mixed = Shuffle({ solids[2], solids[3], solids[4], solids[5], solids[6], solids[7],
        stripes[2], stripes[3], stripes[4], stripes[5], stripes[6], stripes[7] }, random)
    local order = {}
    local k = 0
    for i = 1, 15 do
        if i == 5 then
            order[i] = 8
        elseif i == 11 then
            order[i] = corners[1]
        elseif i == 15 then
            order[i] = corners[2]
        else
            k = k + 1
            order[i] = mixed[k]
        end
    end
    return physics.Rack({ 1, 2, 3, 4, 5 }, order)
end

-- A rack as it stands before the break, for the lobby's little table.
function pool.Racked(mode)
    return RackBalls({ mode = mode == "nine" and "nine" or "eight", key = "lobby", rack = 1 })
end

local function StartRack(state)
    state.rack = state.rack + 1
    state.breaker = state.breaker and pool.Other(state.breaker) or state.first
    state.turn = state.breaker
    state.phase, state.balls = "break", RackBalls(state)
    state.balls[0].down = 0
    state.inHand, state.inKitchen = true, true
    state.open, state.groups, state.fouls = true, {}, { 0, 0 }
    state.pushAvailable = false
    state.spare = 0
end

function pool.New(_, first, seed, _, mode, options)
    options = options or {}
    local eight = mode ~= "nine"
    local state = {
        seats = 2, mode = eight and "eight" or "nine", race = tonumber(options.race) or 3,
        kitchen = options.kitchen == true, callAll = options.callAll == true, threeFoul = options.threeFoul ~= false,
        push = options.push == true, guides = options.guides == "aim" and "aim" or "full",
        pub = eight and options.pub == true, theirs = eight and (options.theirs == true or options.pub == true),
        key = tostring(seed or 0), rack = 0, first = first or 1,
        wins = { 0, 0 }, spare = 0,
    }
    StartRack(state)
    return state
end

-- Groups ---------------------------------------------------------------------------

function pool.Group(n)
    if n == 8 then return "eight" end
    if n >= 1 and n <= 7 then return "solid" end
    if n >= 9 and n <= 15 then return "stripe" end
end

local function OnTable(state, n)
    local b = state.balls[n]
    return b and not b.down
end

function pool.Lowest(state)
    for n = 1, 15 do
        if OnTable(state, n) then return n end
    end
end

local function GroupsGone(state)
    for n = 1, 15 do
        if n ~= 8 and OnTable(state, n) then return false end
    end
    return true
end

-- Whether a seat has pocketed its whole group (8-ball). If every solid and
-- stripe went down while the table was open, both players are on the 8.
function pool.Cleared(state, seat)
    local group = state.groups[seat]
    if not group then return state.open and state.phase ~= "break" and GroupsGone(state) end
    for n = 1, 15 do
        if pool.Group(n) == group and OnTable(state, n) then return false end
    end
    return true
end

-- The balls a seat may hit first.
function pool.Targets(state, seat)
    local list = {}
    if state.mode == "nine" then
        local low = pool.Lowest(state)
        if low then list[1] = low end
        return list
    end
    local group = state.groups[seat]
    local cleared = pool.Cleared(state, seat)
    for n = 1, 15 do
        if OnTable(state, n) then
            local g = pool.Group(n)
            if state.phase == "break" or (state.open and not cleared and g ~= "eight")
                or (not state.open and not cleared and g == group) or (cleared and g == "eight") then
                list[#list + 1] = n
            end
        end
    end
    return list
end

-- Turns -------------------------------------------------------------------------------

function pool.Turn(state)
    if state.result then return nil end
    return state.turn
end

-- Shots -------------------------------------------------------------------------------
-- "s<cx>/<cy>/<dx>/<dy>/<power>/<follow>/<side>/<call>/<push>": cx and cy (the
-- cue ball's spot, in 1/256ths) only when it's in hand; dx and dy a direction;
-- power 0..1000; follow and side -100..100; call "<ball>.<pocket>" or empty
-- (the ball matters only for the 8: any other call is for the pocket);
-- push "1" for a push-out. In 9-ball after a push-out the other player answers
-- "a" to shoot from there or "g" to give the shot back.

local function Int(text, low, high)
    if type(text) ~= "string" or not text:match("^%-?%d+$") then return nil end
    local n = tonumber(text)
    if n < low or n > high then return nil end
    return n
end

function pool.ParseShot(move)
    if type(move) ~= "string" or move:sub(1, 1) ~= "s" then return nil end
    local f = {}
    for field in (move:sub(2) .. "/"):gmatch("([^/]*)/") do f[#f + 1] = field end
    if #f ~= 9 then return nil end
    local shot = {
        dx = Int(f[3], -10000, 10000), dy = Int(f[4], -10000, 10000), power = Int(f[5], 0, 1000),
        follow = Int(f[6], -100, 100), side = Int(f[7], -100, 100), push = f[9] == "1",
    }
    if not shot.dx or not shot.dy or not shot.power or not shot.follow or not shot.side
        or (shot.dx == 0 and shot.dy == 0) or (f[9] ~= "" and f[9] ~= "1") then
        return nil
    end
    if f[1] ~= "" or f[2] ~= "" then
        shot.cx, shot.cy = Int(f[1], 0, W * GRID), Int(f[2], 0, H * GRID)
        if not shot.cx or not shot.cy then return nil end
    end
    if f[8] ~= "" then
        local ball, pocket = f[8]:match("^(%d+)%.(%d)$")
        ball, pocket = tonumber(ball), tonumber(pocket)
        if not ball or ball < 1 or ball > 15 or pocket < 1 or pocket > 6 then return nil end
        shot.call = { ball, pocket }
    end
    return shot
end

function pool.ShotMove(shot)
    local cx = shot.cx and tostring(shot.cx) or ""
    local cy = shot.cy and tostring(shot.cy) or ""
    local call = shot.call and (shot.call[1] .. "." .. shot.call[2]) or ""
    return "s" .. table.concat({ cx, cy, shot.dx, shot.dy, shot.power, shot.follow or 0, shot.side or 0, call,
        shot.push and "1" or "" }, "/")
end

-- Whether the cue ball may go here when it's in hand.
function pool.Placeable(state, x, y)
    if state.inKitchen and x > physics.HEAD[1] then return false end
    return physics.Free(state.balls, x, y, 0)
end

function pool.Legal(state, seat, move)
    if pool.Turn(state) ~= seat or type(move) ~= "string" then return false end
    if state.phase == "choose" then return move == "a" or move == "g" end
    local shot = pool.ParseShot(move)
    if not shot then return false end
    if state.inHand then
        if not shot.cx then return false end
        if not pool.Placeable(state, shot.cx / GRID, shot.cy / GRID) then return false end
    elseif shot.cx then
        return false
    end
    if shot.push and not (state.mode == "nine" and state.pushAvailable) then return false end
    return true
end

-- Judging a shot ------------------------------------------------------------------------
-- What a shot means under the rules, from the balls before and after it. The
-- answer: foul (a reason, or nil), keep (the shooter goes again), wins (the
-- rack's winner, if it ended), spot (balls to put back on the foot spot),
-- group (the shooter's new group, 8-ball).

local function Pocketed(events)
    local list, pockets = {}, {}
    for _, p in ipairs(events.pockets) do
        list[#list + 1] = p[2]
        pockets[p[2]] = p[3]
    end
    return list, pockets
end

function pool.Judge(state, seat, shot, events)
    local other = pool.Other(seat)
    local down, pocketOf = Pocketed(events)
    local scratch = pocketOf[0] ~= nil
    local objects = {}
    for _, n in ipairs(down) do
        if n ~= 0 then objects[#objects + 1] = n end
    end
    local railed = next(events.rails) ~= nil or #objects > 0
    local first = events.first
    local verdict = { spot = {} }
    local breaking = state.phase == "break"

    local function Foul(reason)
        verdict.foul = verdict.foul or reason
    end

    if scratch then Foul("scratch") end
    if not first then
        if not shot.push then Foul("missed") end
    elseif not shot.push and (not breaking or state.mode == "nine") then
        local allowed = {}
        for _, n in ipairs(pool.Targets(state, seat)) do allowed[n] = true end
        if not allowed[first] then
            Foul("wrong ball")
            verdict.hit, verdict.lowest = first, state.mode == "nine" and pool.Lowest(state) or nil
        end
        if not railed and not breaking then Foul("no rail") end
    end

    if state.mode == "nine" then
        local nine = pocketOf[9] ~= nil
        if nine and not verdict.foul and not shot.push then
            verdict.wins = seat
        elseif nine then
            verdict.spot[#verdict.spot + 1] = 9
        end
        if not verdict.wins then
            if shot.push and not verdict.foul then
                verdict.pushed = true
            elseif not verdict.foul and #objects > 0 then
                verdict.keep = true
            end
            if verdict.foul and state.threeFoul and state.fouls[seat] + 1 >= 3 then verdict.wins = other end
        end
        return verdict
    end

    -- 8-ball
    local eightDown = pocketOf[8] ~= nil
    local cleared = pool.Cleared(state, seat)
    if eightDown then
        if breaking then
            verdict.spot[#verdict.spot + 1] = 8
        else
            local called = shot.call and shot.call[1] == 8 and shot.call[2] == pocketOf[8]
            verdict.wins = (cleared and not verdict.foul and called) and seat or other
            return verdict
        end
    end
    local counted = {}
    local theirs = false
    for _, n in ipairs(objects) do
        if n ~= 8 then counted[#counted + 1] = n end
        if not state.open and n ~= 8 and pool.Group(n) ~= state.groups[seat] then theirs = true end
    end
    -- House rules about the other player's balls: a foul in a pub, the end of the turn otherwise.
    if theirs and state.pub and not breaking then Foul("their ball") end
    if verdict.foul then return verdict end
    if breaking then
        verdict.keep = #counted > 0
        return verdict
    end
    local made = counted
    if state.callAll then
        -- A call names a pocket: any ball that drops in it counts, however it
        -- got there, so a combo or a kiss into the called pocket is good.
        made = {}
        local pocket = shot.call and shot.call[2]
        for _, n in ipairs(counted) do
            if pocket and pocketOf[n] == pocket then made[#made + 1] = n end
        end
    end
    if state.open then
        if made[1] then
            verdict.group = pool.Group(made[1])
            verdict.keep = true
        end
    else
        for _, n in ipairs(made) do
            if pool.Group(n) == state.groups[seat] then verdict.keep = true end
        end
        if theirs and state.theirs and verdict.keep then
            verdict.keep, verdict.theirs = false, true
        end
    end
    return verdict
end

-- Applying -----------------------------------------------------------------------------

local function Copy(balls)
    local out = {}
    for n, b in pairs(balls) do out[n] = { x = b.x, y = b.y, down = b.down } end
    return out
end
pool.Copy = Copy

function pool.Apply(state, seat, move)
    state.action = nil
    if move == "a" or move == "g" then
        if move == "g" then state.turn = pool.Other(seat) end
        state.phase = "play"
        state.action = { kind = move == "a" and "accept" or "giveback", seat = seat }
        return
    end
    local shot = pool.ParseShot(move)
    local balls = Copy(state.balls)
    if state.inHand then balls[0] = { x = shot.cx / GRID, y = shot.cy / GRID } end
    local before = Copy(balls)
    local out, events, frames = physics.Shoot(balls, {
        dx = shot.dx, dy = shot.dy, power = shot.power / 1000, follow = shot.follow / 100, side = shot.side / 100,
    }, 4)
    local verdict = pool.Judge(state, seat, shot, events)
    local wasBreak = state.phase == "break"
    state.balls = out
    for _, n in ipairs(verdict.spot) do physics.Spot(state.balls, n) end
    state.action = { kind = "shot", seat = seat, before = before, frames = frames, events = events, verdict = verdict,
        shot = shot, breakShot = wasBreak }
    if verdict.group and state.open then
        state.open = false
        state.groups[seat] = verdict.group
        state.groups[pool.Other(seat)] = verdict.group == "solid" and "stripe" or "solid"
    end
    if verdict.wins then
        state.wins[verdict.wins] = state.wins[verdict.wins] + 1
        state.action.rackWinner = verdict.wins
        if state.wins[verdict.wins] >= state.race then
            state.result = { winner = verdict.wins, reason = "race" }
            return
        end
        StartRack(state)
        return
    end
    state.fouls[seat] = verdict.foul and state.fouls[seat] + 1 or 0
    state.phase = verdict.pushed and "choose" or "play"
    state.pushAvailable = wasBreak and state.mode == "nine" and state.push
    state.inHand, state.inKitchen = false, false
    if verdict.pushed then
        state.turn, state.spare = pool.Other(seat), 0
    elseif verdict.foul and state.pub then
        -- Two shots: the cue ball stays where it stopped, unless it went down.
        state.turn, state.spare = pool.Other(seat), 1
        if verdict.foul == "scratch" then
            state.inHand, state.inKitchen = true, true
            state.balls[0] = state.balls[0] or { x = 0, y = 0 }
            state.balls[0].down = 0
        end
    elseif verdict.foul then
        state.turn, state.spare = pool.Other(seat), 0
        state.inHand = true
        state.inKitchen = state.kitchen and verdict.foul == "scratch"
        state.balls[0] = state.balls[0] or { x = 0, y = 0 }
        state.balls[0].down = 0
    elseif not verdict.keep and (state.spare or 0) > 0 then
        state.spare = 0
        state.action.spareUsed = true
    elseif not verdict.keep then
        state.turn, state.spare = pool.Other(seat), 0
    end
end

-- Jester waits for the last shot to finish rolling before he takes his.
-- How long the last shot takes to play out, so the match holds its sounds
-- and the result until the balls stop. The cue makes its own sound.
function pool.Hold(state)
    local frames = state.action and state.action.frames
    return frames and #frames * 4 / 240 + 0.45 or 0
end
pool.quietMoves = true

-- Jester's cue lines up on the board for the last moment before he shoots.
pool.previewTime = 0.6

function pool.Preview(state, seat, move)
    if pool.onPreview then pool.onPreview(state, seat, move) end
end

-- Whether a ball that dropped counts for the shooter: in 8-ball only their
-- own group (any ball while the table was open), the 8 only when it wins, and
-- with every shot called only a ball in the called pocket.
local function Counts(state, action, n, pocket)
    if state.mode ~= "eight" then return true end
    if n == 8 then return action.rackWinner == action.seat end
    if state.callAll and not (action.shot.call and action.shot.call[2] == pocket) then return false end
    if action.verdict.group or state.open then return true end
    return pool.Group(n) == state.groups[action.seat]
end

-- The shot worth a shout, read from what it recorded: a kick (the cue ball
-- off a rail first), a combo (a ball sunk by another object ball) or a bank
-- (the ball sent off one or two rails and across to a pocket on neither of
-- them). The jaws at a pocket's mouth never count as a rail, and nor does
-- running down a rail into the pocket at its end. Only shots that keep the
-- table or win the rack count, so a foul never gets one, and only a ball that
-- counts for the shooter: knocking in the other player's ball is no combo.
function pool.Shout(action, state)
    local events, verdict = action.events, action.verdict
    if verdict.pushed or action.breakShot then return nil end
    if not verdict.keep and action.rackWinner ~= action.seat then return nil end
    local made, pocketOf = {}, {}
    for _, p in ipairs(events.pockets) do
        if p[2] ~= 0 and Counts(state, action, p[2], p[3]) then made[p[2]], pocketOf[p[2]] = p[1], p[3] end
    end
    local contact, byCue, byBall = nil, {}, {}
    for _, h in ipairs(events.hits) do
        local a, b = h[2], h[3]
        if a == 0 or b == 0 then
            contact = contact or h[1]
            byCue[a == 0 and b or a] = byCue[a == 0 and b or a] or h[1]
        else
            byBall[a] = byBall[a] or h[1]
            byBall[b] = byBall[b] or h[1]
        end
    end
    if not contact or not next(made) then return nil end
    local rails, railPockets = physics.RAILS, physics.RAIL_POCKETS
    for _, c in ipairs(events.cushions) do
        if c[2] == 0 and c[1] < contact and c[4] and c[4] <= rails then return "Kick shot!" end
    end
    for n, step in pairs(made) do
        if byBall[n] and byBall[n] < step and not (byCue[n] and byCue[n] < step) then return "Combo!" end
    end
    local first = events.first
    if first and made[first] then
        local pocket = pocketOf[first]
        local touched, across = 0, false
        for _, c in ipairs(events.cushions) do
            if c[2] == first and c[1] > contact and c[1] < made[first] and c[4] and c[4] <= rails then
                touched = touched + 1
                local ends = railPockets[c[4]]
                if ends[1] ~= pocket and ends[2] ~= pocket then across = true end
            end
        end
        if across and touched <= 2 then return "Bank shot!" end
    end
    return nil
end

-- Jester waits for the last shot to stop rolling, then takes his time:
-- longer when he has the cue ball to place.
function pool.BotWait(state)
    local frames = state.action and state.action.frames
    return (frames and #frames * 4 / 240 or 0) + (pool.botPace or 1.6) + (state.inHand and 0.5 or 0)
end

function pool.Result(state)
    return state.result
end

function pool.ResultReason(result)
    return nil
end

function pool.ResultLine(state, result)
    if not result.winner then return nil end
    local won, lost = state.wins[result.winner], state.wins[3 - result.winner]
    return won .. (won == 1 and " rack" or " racks") .. " to " .. lost
end

-- Saving --------------------------------------------------------------------------------
-- 4;mode;race;kitchen;callAll;threeFoul;push;key;rack;first;breaker;turn;phase;open;
-- inHand;inKitchen;pushAvailable;groups;fouls;wins;balls;result;guides;theirs;pub;spare

local GROUP_CODE = { solid = "s", stripe = "t" }
local CODE_GROUP = { s = "solid", t = "stripe" }

local function Bit(v)
    return v and "1" or "0"
end

function pool.Save(state)
    local balls = {}
    for n = 0, 15 do
        local b = state.balls[n]
        if not b then
            balls[n + 1] = "-"
        elseif b.down then
            balls[n + 1] = "d" .. b.down
        else
            balls[n + 1] = string.format("%d_%d", math.floor(b.x * GRID + 0.5), math.floor(b.y * GRID + 0.5))
        end
    end
    local result = "-"
    if state.result then
        result = state.result.abandoned and "a" or ("w" .. state.result.winner .. "." .. (state.result.reason or ""))
    end
    return table.concat({
        4, state.mode, state.race, Bit(state.kitchen), Bit(state.callAll), Bit(state.threeFoul), Bit(state.push),
        state.key, state.rack, state.first, state.breaker, state.turn, state.phase, Bit(state.open),
        Bit(state.inHand), Bit(state.inKitchen), Bit(state.pushAvailable),
        (GROUP_CODE[state.groups[1]] or "-") .. (GROUP_CODE[state.groups[2]] or "-"),
        state.fouls[1] .. "," .. state.fouls[2], state.wins[1] .. "," .. state.wins[2], table.concat(balls, ","), result, state.guides,
        Bit(state.theirs), Bit(state.pub), state.spare or 0,
    }, ";")
end

local PHASES = { ["break"] = true, play = true, choose = true }

function pool.Load(text)
    if type(text) ~= "string" then return nil end
    local f = {}
    for field in (text .. ";"):gmatch("([^;]*);") do f[#f + 1] = field end
    if #f ~= 26 or f[1] ~= "4" or (f[23] ~= "full" and f[23] ~= "aim") or (f[2] ~= "eight" and f[2] ~= "nine") or not PHASES[f[13]] then return nil end
    local state = {
        seats = 2, mode = f[2], race = tonumber(f[3]), kitchen = f[4] == "1", callAll = f[5] == "1",
        threeFoul = f[6] == "1", push = f[7] == "1", key = f[8], rack = tonumber(f[9]), first = tonumber(f[10]),
        breaker = tonumber(f[11]), turn = tonumber(f[12]), phase = f[13], open = f[14] == "1", inHand = f[15] == "1",
        inKitchen = f[16] == "1", pushAvailable = f[17] == "1", guides = f[23], groups = {}, balls = {},
        theirs = f[24] == "1", pub = f[25] == "1", spare = tonumber(f[26]),
    }
    if state.spare ~= 0 and state.spare ~= 1 then return nil end
    for _, key in ipairs({ "race", "rack", "first", "breaker", "turn" }) do
        if not state[key] then return nil end
    end
    if #f[18] ~= 2 then return nil end
    state.groups[1], state.groups[2] = CODE_GROUP[f[18]:sub(1, 1)], CODE_GROUP[f[18]:sub(2, 2)]
    local f1, f2 = f[19]:match("^(%d+),(%d+)$")
    local w1, w2 = f[20]:match("^(%d+),(%d+)$")
    if not f1 or not w1 then return nil end
    state.fouls, state.wins = { tonumber(f1), tonumber(f2) }, { tonumber(w1), tonumber(w2) }
    local n = 0
    for entry in (f[21] .. ","):gmatch("([^,]*),") do
        if entry ~= "-" then
            local down = entry:match("^d(%d)$")
            local x, y = entry:match("^(%d+)_(%d+)$")
            if down then
                state.balls[n] = { x = 0, y = 0, down = tonumber(down) }
            elseif x then
                state.balls[n] = { x = tonumber(x) / GRID, y = tonumber(y) / GRID }
            else
                return nil
            end
        end
        n = n + 1
    end
    if n ~= 16 then return nil end
    local winner, reason = f[22]:match("^w(%d)%.(%a*)$")
    if winner then
        state.result = { winner = tonumber(winner), reason = reason ~= "" and reason or nil }
    elseif f[22] == "a" then
        state.result = { abandoned = true }
    end
    return state
end

pool.rules = {
    { "Shooting", "Move the mouse to aim: the dotted line shows where the cue ball goes, and a ghost ball where it meets the first ball. With the table's guide lines on Full you also see where both balls go after contact; on Aim only, just the line and the ghost ball. Hold the mouse button and pull back for power, then let go. The spin dial in the corner puts top, draw or side on the cue ball." },
    { "Ball in hand", "After a foul, your opponent places the cue ball anywhere before shooting. The break is always from behind the line on the left." },
    { "Fouls", "Scratching (the cue ball in a pocket), missing every ball, hitting the wrong ball first, or no ball reaching a cushion after contact." },
    { "8-Ball", "The table is open until someone pockets a ball. Then you have solids (1 to 7) or stripes (9 to 15). Pocket all of yours, then the 8 in the pocket you call: click the pocket before you shoot. The 8 early, in the wrong pocket, or with a foul loses the rack." },
    { "9-Ball", "Always hit the lowest ball on the table first. Pocket any ball to keep shooting, and whoever pockets the 9 on a fair shot wins the rack, even on the break." },
    { "Winning", "Racks alternate breaks. The first to win the race wins the game." },
    { "House rules", "The host can set the race, the cue ball behind the line after a scratch, calling every shot in 8-ball, and the three-foul rule and push-out in 9-ball. In 8-ball, sinking an opponent's ball can end your turn, and British pub rules make it a foul and give two shots for every foul." },
}

ns.RegisterGame("billiards", pool)
