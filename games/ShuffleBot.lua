local _, ns = ...
local shuffle, physics = ns.games.shuffleboard, ns.shufflephysics

-- Jester at shuffleboard: he weighs a few draws into the scoring zones and a hit
-- on each of the other player's pucks, slides each one through the same
-- simulation everyone uses on the table as he reads it, and takes the best.
-- Then his hand strays by however much his level allows, and the harder he
-- throws, the more it strays, as it does for everyone.
shuffle.botLevels = { { "easy", "Easy" }, { "normal", "Normal" }, { "hard", "Hard" } }
shuffle.botPace = 1.4
shuffle.botSpread = 0.6

local L, W, R = physics.L, physics.W, physics.R
local START = physics.START
-- angle in degrees and speed as a fraction, as one spread of his hand; read:
-- how much of the table's quirks he has worked out.
local HAND = {
    easy = { angle = 2, speed = 0.05, read = 0 },
    normal = { angle = 0.7, speed = 0.018, read = 0.6 },
    hard = { angle = 0.25, speed = 0.006, read = 1 },
}
local DRAWS = { 972, 905, 860, 760 }
local LANES = { 0.5, 0.3, 0.7, 0.18, 0.82 }

local function Gauss()
    return (math.random() + math.random() + math.random() + math.random() - 2) * 1.7
end

-- How hard throws wander, for every thrower alike: nothing for a draw down the
-- table, then up to about a degree for the hardest throw there is, as one spread.
function shuffle.Wander(speed)
    local draw = physics.Speed(1, L - START)
    return math.max(0, speed - draw) / math.max(1, physics.Hardest() - draw)
end

-- A direction turned by some degrees, as whole numbers for a move.
function shuffle.Turned(dx, dy, degrees)
    local a = math.rad(degrees)
    local c, s = math.cos(a), math.sin(a)
    local x, y = dx * c - dy * s, dx * s + dy * c
    if x <= 0 then return 10000, 0 end
    if math.abs(y) > 1.9 * x then y = (y < 0 and -1.9 or 1.9) * x end
    local len = math.sqrt(x * x + y * y)
    return math.floor(x / len * 10000 + 0.5), math.floor(y / len * 10000 + 0.5)
end

-- He learns how the table runs as the game goes on: nothing on the first throw,
-- all he ever will by the fourth.
local function Read(state, level)
    local real = state.quirks or physics.Quirks(state.key)
    local seen = (state.round - 1) * 8 + state.thrown[1] + state.thrown[2]
    local read = HAND[level].read * math.min(1, seen / 3)
    local decel = physics.DECEL
    return { decel = decel + (real.decel - decel) * read, drift = real.drift * read }
end

-- Whether a straight run from (ax, ay) to (bx, by) passes clear of every puck but skip.
local function Clear(pucks, ax, ay, bx, by, skip)
    local ex, ey = bx - ax, by - ay
    local len2 = ex * ex + ey * ey
    if len2 == 0 then return true end
    for _, p in ipairs(pucks) do
        if not p.down and p.id ~= skip then
            local t = ((p.x - ax) * ex + (p.y - ay) * ey) / len2
            if t > 0 and t < 1.05 then
                local px, py = ax + ex * t - p.x, ay + ey * t - p.y
                if px * px + py * py < 4 * R * R * 1.1 then return false end
            end
        end
    end
    return true
end

-- A throw from across at y0 that ends at (tx, ty) on the table as he reads it:
-- the speed for the distance, aimed off by the drift he expects.
local function Aimed(y0, tx, ty, quirks, extra)
    local dx, dy = tx - START, ty - y0
    local dist = math.sqrt(dx * dx + dy * dy)
    local speed = physics.SpeedFor(dist, quirks) + (extra or 0)
    local sway = quirks.drift / (2 * quirks.decel) * dist
    return { y = y0, dx = tx - START, dy = ty - y0 - sway, speed = speed }
end

-- How good the pucks look for seat once a throw has settled: the round's score
-- as it would stand, weighed more as the round runs out.
local function Value(state, seat, pucks, last)
    local leader, points = shuffle.Count(pucks)
    local value = 0
    if leader == seat then value = points elseif leader then value = -points end
    if not last then
        for _, p in ipairs(pucks) do
            if not p.down and p.x - R >= physics.FOUL then
                local worth = shuffle.Worth(p.x)
                value = value + (p.seat == seat and 0.15 or -0.15) * worth
            end
        end
    end
    return value
end

local RELEASE = { 0.5, 0.3, 0.7, 0.12, 0.88 }

-- The first place across the near end with a clear run to (tx, ty), or nil.
local function Lane(pucks, tx, ty, skip, prefer)
    if prefer and prefer >= R and prefer <= W - R and Clear(pucks, START, prefer, tx, ty, skip) then return prefer end
    for _, f in ipairs(RELEASE) do
        local y0 = W * f
        local slope = math.abs(ty - y0) / (tx - START)
        if slope < 0.25 and Clear(pucks, START, y0, tx, ty, skip) then return y0 end
    end
end

local function Candidates(state, seat, quirks)
    local list = {}
    local pucks = state.pucks
    local theirBest = 0
    for _, p in ipairs(pucks) do
        if not p.down and p.seat ~= seat and p.x > theirBest then theirBest = p.x end
    end
    local draws = { 975, 966, 905, 860, 760 }
    if theirBest > 0 and theirBest + 2 * R < 990 then draws[#draws + 1] = theirBest + R + 4 end
    for _, x in ipairs(draws) do
        for _, lane in ipairs(LANES) do
            local ty = W * lane
            local y0 = Lane(pucks, x, ty, nil, ty)
            if y0 then list[#list + 1] = Aimed(y0, x, ty, quirks) end
        end
    end
    for _, p in ipairs(pucks) do
        if not p.down and p.seat ~= seat then
            local y0 = Lane(pucks, p.x, p.y, p.id, p.y) or p.y
            y0 = math.max(R, math.min(W - R, y0))
            local dist = p.x - START - 2 * R
            for _, push in ipairs({ L - p.x + 30, L - p.x + 220 }) do
                local contact = physics.SpeedFor(push, quirks) / 0.925
                local speed = math.sqrt(contact * contact + 2 * quirks.decel * dist)
                local sway = quirks.drift / (2 * quirks.decel) * dist * 0.5
                list[#list + 1] = { y = y0, dx = p.x - START, dy = p.y - y0 - sway, speed = speed }
            end
        end
    end
    return list
end

-- Jester throws no harder than anyone can.
local function Throwable(throw)
    local y = math.max(R, math.min(W - R, throw.y))
    local speed = math.max(physics.MIN_SPEED, math.min(physics.Hardest(), throw.speed))
    return y, speed
end

function shuffle.Choose(state, seat, level, yield)
    level = HAND[level] and level or "normal"
    local hand = HAND[level]
    local quirks = Read(state, level)
    local last = state.thrown[seat] == 3 and state.thrown[3 - seat] == 4
    local best, bestValue
    for _, throw in ipairs(Candidates(state, seat, quirks)) do
        local y, speed = Throwable(throw)
        local out = physics.Throw(state.pucks, { id = state.nextId, seat = seat, y = y, dx = throw.dx, dy = throw.dy,
            speed = speed }, quirks)
        local kept = {}
        for _, p in ipairs(out) do
            if p.down or p.x - R >= physics.FOUL then kept[#kept + 1] = p end
        end
        local value = Value(state, seat, kept, last) - (speed > 760 and 0.2 or 0)
        if not bestValue or value > bestValue then best, bestValue = throw, value end
        if yield then yield() end
    end
    best = best or Aimed(W / 2, 960, W / 2, quirks)
    local y, speed = Throwable(best)
    local stray = hand.angle * Gauss() + shuffle.Wander(speed) * Gauss()
    if level == "easy" and math.random() < 0.25 then stray = stray + Gauss() * 1.5 end
    speed = speed * (1 + hand.speed * Gauss())
    speed = math.max(physics.MIN_SPEED, math.min(physics.Hardest(), speed))
    local dx, dy = shuffle.Turned(best.dx, best.dy, stray)
    return shuffle.ThrowMove({ y = y, dx = dx, dy = dy, speed = speed })
end

function shuffle.Bot(state, seat, level, yield)
    return shuffle.Choose(state, seat, level or "normal", yield)
end
