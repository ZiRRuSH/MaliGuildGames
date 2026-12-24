local _, ns = ...
local pool, physics = ns.games.billiards, ns.poolphysics

-- Jester at pool: for every ball he may hit and every pocket, he finds the
-- ghost ball, drops shots with a ball in the way or too thin a cut, and runs
-- the best few through the same simulation everyone uses. He takes the one
-- that pockets a ball fairly and, on Hard, leaves him another shot. With
-- nothing on, he plays a soft, safe hit.
pool.botLevels = { { "easy", "Easy" }, { "normal", "Normal" }, { "hard", "Hard" } }
pool.botPace = 1.6
pool.botSpread = 0.8
pool.botSeats = 1

local W, H, R, GRID = physics.W, physics.H, physics.R, physics.GRID
local TRIES = { easy = 2, normal = 4, hard = 7 }
local WOBBLE = { easy = 0.035, normal = 0.012, hard = 0.004 }
local BREAK = { easy = 0.8, normal = 0.95, hard = 1 }

-- Where to send a ball for each pocket: just inside its mouth.
local AIMS = { { 2, 2 }, { W / 2, -3 }, { W - 2, 2 }, { 2, H - 2 }, { W / 2, H + 3 }, { W - 2, H - 2 } }
pool.AIMS = AIMS

local function Length(x, y)
    return math.sqrt(x * x + y * y)
end

-- Whether a ball rolling from a to b would touch any ball but those skipped.
local function Clear(balls, ax, ay, bx, by, skip1, skip2)
    local ex, ey = bx - ax, by - ay
    local len2 = ex * ex + ey * ey
    if len2 == 0 then return true end
    for n, b in pairs(balls) do
        if n ~= skip1 and n ~= skip2 and not b.down then
            local t = ((b.x - ax) * ex + (b.y - ay) * ey) / len2
            if t > 0 and t < 1 then
                local px, py = ax + ex * t - b.x, ay + ey * t - b.y
                if px * px + py * py < 4 * R * R * 0.98 then return false end
            end
        end
    end
    return true
end

-- Every shot worth a look from the cue ball at (cx, cy), best first.
function pool.Options(state, seat, balls, cx, cy)
    local list = {}
    for _, n in ipairs(pool.Targets(state, seat)) do
        local o = balls[n]
        for p, aim in ipairs(AIMS) do
            local gx, gy = physics.Ghost(o.x, o.y, aim[1], aim[2])
            if gx > R and gx < W - R and gy > R and gy < H - R then
                local ax, ay = gx - cx, gy - cy
                local bx, by = aim[1] - o.x, aim[2] - o.y
                local la, lb = Length(ax, ay), Length(bx, by)
                local cut = la > 0 and lb > 0 and (ax * bx + ay * by) / (la * lb) or 0
                if cut > 0.25 and Clear(balls, cx, cy, gx, gy, 0, n) and Clear(balls, o.x, o.y, aim[1], aim[2], n, 0) then
                    list[#list + 1] = { ball = n, pocket = p, gx = gx, gy = gy, score = cut * cut / (1 + (la + lb) / 600),
                        reach = la + lb * 1.3 }
                end
            end
        end
    end
    table.sort(list, function(a, b) return a.score > b.score end)
    return list
end

local function Direction(dx, dy)
    local len = Length(dx, dy)
    if len == 0 then return 10000, 0 end
    return math.floor(dx / len * 10000 + 0.5), math.floor(dy / len * 10000 + 0.5)
end

local function Wobble(dx, dy, amount)
    if amount <= 0 then return dx, dy end
    local a = (math.random() * 2 - 1) * amount
    local c, s = math.cos(a), math.sin(a)
    return dx * c - dy * s, dx * s + dy * c
end

-- Where to put the cue ball in hand: straight behind the best ghost ball.
local function Place(state, seat)
    local balls = pool.Copy(state.balls)
    balls[0] = nil
    if state.phase == "break" then
        return physics.HEAD[1] - math.random(0, 12), physics.HEAD[2] + math.random(-40, 40)
    end
    local probe = pool.Options(state, seat, balls, physics.HEAD[1], physics.HEAD[2])
    for _, option in ipairs(pool.Options(state, seat, balls, W / 2, H / 2)) do probe[#probe + 1] = option end
    for _, option in ipairs(probe) do
        local o = balls[option.ball]
        local ux, uy = option.gx - o.x, option.gy - o.y
        local len = Length(ux, uy)
        for back = 70, 20, -10 do
            local x, y = physics.Q(option.gx + ux / len * back), physics.Q(option.gy + uy / len * back)
            if pool.Placeable(state, x, y) then return x, y end
        end
    end
    for x = 40, state.inKitchen and physics.HEAD[1] or W - 40, 20 do
        for y = 40, H - 40, 20 do
            if pool.Placeable(state, x, y) then return x, y end
        end
    end
    return physics.HEAD[1], physics.HEAD[2]
end

-- How good a position is: how many clean shots the shooter would have from it.
local function Leave(state, seat, balls)
    local cue = balls[0]
    if not cue or cue.down then return 0 end
    local copy = {}
    for key, value in pairs(state) do copy[key] = value end
    copy.balls, copy.phase = balls, "play"
    return math.min(#pool.Options(copy, seat, balls, cue.x, cue.y), 4)
end

local function Try(state, seat, cx, cy, option, power, follow, pause)
    local balls = pool.Copy(state.balls)
    balls[0] = { x = cx, y = cy }
    local dx, dy = Direction(option.gx - cx, option.gy - cy)
    local shot = { dx = dx, dy = dy, power = math.floor(power * 1000 + 0.5), follow = follow, side = 0,
        call = { option.ball, option.pocket } }
    local out, events = physics.Shoot(balls, { dx = dx, dy = dy, power = power, follow = follow / 100, side = 0 }, nil, pause)
    local verdict = pool.Judge(state, seat, shot, events)
    local value
    if verdict.wins == seat then
        value = 1000
    elseif verdict.wins then
        value = -1000
    elseif verdict.foul then
        value = -100
    elseif verdict.keep then
        value = 100 + Leave(state, seat, out) * 10
    else
        value = 0
    end
    return value, shot
end

function pool.Choose(state, seat, level, yield)
    level = level or "normal"
    yield = yield or function() end
    local placing = state.inHand
    local cx, cy
    if placing then
        cx, cy = Place(state, seat)
    else
        cx, cy = state.balls[0].x, state.balls[0].y
    end
    if state.phase == "choose" then
        local options = pool.Options(state, seat, state.balls, cx, cy)
        return (options[1] and options[1].score > 0.3) and "a" or "g"
    end

    local shot
    if state.phase == "break" then
        local tx, ty = physics.FOOT[1], physics.FOOT[2] + (math.random() - 0.5) * 3
        local dx, dy = Direction(tx - cx, ty - cy)
        shot = { dx = dx, dy = dy, power = math.floor((BREAK[level] or 0.95) * 1000), follow = 0, side = 0 }
    else
        local options = pool.Options(state, seat, state.balls, cx, cy)
        local best, bestValue
        for i = 1, math.min(#options, TRIES[level] or 4) do
            local option = options[i]
            local power = math.max(0.15, math.min(0.85, 0.16 + option.reach / 1300))
            local follow = level == "hard" and 15 or 0
            local value, candidate = Try(state, seat, cx, cy, option, power, follow, yield)
            if not bestValue or value > bestValue then best, bestValue = candidate, value end
            yield()
        end
        if not best or bestValue < 0 then
            -- Nothing on: hit a ball he may hit, full and soft, and hope.
            for _, n in ipairs(pool.Targets(state, seat)) do
                local o = state.balls[n]
                local dx, dy = Direction(o.x - cx, o.y - cy)
                local candidate = { dx = dx, dy = dy, power = 300, follow = 0, side = 0 }
                if pool.Group(n) == "eight" then candidate.call = { 8, 1 } end
                best = candidate
                if Clear(state.balls, cx, cy, o.x, o.y, 0, n) then break end
            end
        end
        shot = best or { dx = 10000, dy = 0, power = 300, follow = 0, side = 0 }
        local wx, wy = Wobble(shot.dx, shot.dy, WOBBLE[level] or 0.012)
        shot.dx, shot.dy = Direction(wx, wy)
    end
    if placing then
        shot.cx, shot.cy = math.floor(cx * GRID + 0.5), math.floor(cy * GRID + 0.5)
    end
    return pool.ShotMove(shot)
end

function pool.Bot(state, seat, level, yield)
    return pool.Choose(state, seat, level or "normal", yield)
end
