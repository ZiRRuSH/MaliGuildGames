local _, ns = ...

-- Shuffleboard physics: a fixed-step slide every client runs the same way. The
-- playfield is 1000 long (x, from the thrower to the far end) by 200 across (y),
-- pucks have radius 14, and a gutter runs round it. Only square roots, and every
-- value is rounded to 1/256 after each step, so a throw comes out the same everywhere.
local physics = {}
ns.shufflephysics = physics

local L, W, R = 1000, 200, 14
local GUTTER, FRAME = 36, 22
local START = 50
local STEP, GRID = 1 / 240, 256
local DECEL, REST = 220, 3
local GUTTER_DECEL, SETTLE = 1400, 0.2
local PUCK_E = 0.85
local MIN_SPEED, MAX_SPEED = 300, 1000
local MAX_STEPS = 240 * 20
local PASSES = 6
local SLICE = 60

physics.L, physics.W, physics.R, physics.GUTTER, physics.FRAME = L, W, R, GUTTER, FRAME
physics.START, physics.STEP, physics.GRID = START, STEP, GRID
physics.MIN_SPEED, physics.MAX_SPEED, physics.DECEL = MIN_SPEED, MAX_SPEED, DECEL
physics.FOUL, physics.TWO, physics.THREE = 700, 830, 945

local function Q(v)
    return math.floor(v * GRID + 0.5) / GRID
end
physics.Q = Q

-- Power is measured against the aim: at 1 (100%) a puck stops on the spot it was
-- aimed at, on a table that runs neither fast nor slow, and the bar stops at TOP.
-- The hardest throw anyone can make is TOP of the longest aim, down to the far end.
physics.TOP = 1.1
function physics.Speed(power, distance)
    return math.sqrt(2 * DECEL * math.max(0, power) * math.max(0, distance))
end

function physics.Hardest()
    return physics.Speed(physics.TOP, L + 40 - START)
end

-- How hard a throw is, from 0 for an easy draw to 1 for the hardest there is.
function physics.Hardness(speed)
    local draw = physics.Speed(1, L - START)
    return math.max(0, math.min(1, (speed - draw * 0.9) / (physics.Hardest() - draw * 0.9)))
end

-- Each table plays a little differently: a touch fast or slow, and a slight
-- drift to one side. Both come from the game's seed, so every client agrees.
function physics.Quirks(key)
    local seed = 0
    key = tostring(key or "")
    for i = 1, #key do seed = (seed * 31 + key:byte(i)) % 2147483647 end
    if seed == 0 then seed = 1 end
    seed = (seed * 48271) % 2147483647
    local fast = seed % 61 - 30
    seed = (seed * 48271) % 2147483647
    local drift = seed % 71 - 35
    return { decel = DECEL * (1000 + fast) / 1000, drift = drift / 10 }
end

-- How far a puck slides from a speed on a table with these quirks.
function physics.Reach(speed, quirks)
    local decel = quirks and quirks.decel or DECEL
    return speed * speed / (2 * decel)
end

function physics.SpeedFor(distance, quirks)
    local decel = quirks and quirks.decel or DECEL
    return math.sqrt(math.max(0, 2 * decel * distance))
end

local function Normalize(x, y)
    local len = math.sqrt(x * x + y * y)
    if len == 0 then return 1, 0 end
    return x / len, y / len
end

-- Where a puck that went over an edge ends up: in the gutter on that side.
local LANES = {
    ["end"] = { "x", L + GUTTER / 2 }, near = { "x", -GUTTER / 2 },
    left = { "y", -GUTTER / 2 }, right = { "y", W + GUTTER / 2 },
}

local function Fall(b)
    if b.x > L then return "end" end
    if b.x < 0 then return "near" end
    if b.y < 0 then return "left" end
    if b.y > W then return "right" end
end

-- A throw ----------------------------------------------------------------------------
-- pucks: { id, seat, x, y, down }. throw: id, seat, y (across, where it leaves the
-- hand), dx, dy (a direction, any length, dx > 0) and speed. Returns every
-- puck's end, what happened, and positions every so many steps for playback.

function physics.Throw(pucks, throw, quirks, every, pause)
    quirks = quirks or { decel = DECEL, drift = 0 }
    local live, out = {}, {}
    for _, p in ipairs(pucks) do
        if p.down then
            out[#out + 1] = { id = p.id, seat = p.seat, x = p.x, y = p.y, down = p.down }
        else
            live[#live + 1] = { id = p.id, seat = p.seat, x = p.x, y = p.y, vx = 0, vy = 0 }
        end
    end
    local dx, dy = Normalize(throw.dx, throw.dy)
    local speed = math.max(MIN_SPEED, math.min(MAX_SPEED, throw.speed or MIN_SPEED))
    local thrown = { id = throw.id, seat = throw.seat, x = START, y = Q(throw.y), vx = Q(dx * speed), vy = Q(dy * speed) }
    live[#live + 1] = thrown
    table.sort(live, function(a, b) return a.id < b.id end)
    local events = { hits = {}, drops = {} }
    local frames = every and {} or nil
    local function Frame(step)
        local f = { t = step }
        for _, b in ipairs(live) do f[#f + 1] = { b.id, b.x, b.y, b.down } end
        frames[#frames + 1] = f
    end
    if frames then Frame(0) end
    local decel, drift = quirks.decel, Q(quirks.drift * STEP)
    local step = 0
    while step < MAX_STEPS do
        step = step + 1
        if pause and step % SLICE == 0 then pause() end
        local moving = false
        for _, b in ipairs(live) do
            if b.vx ~= 0 or b.vy ~= 0 then
                moving = true
                b.x, b.y = Q(b.x + b.vx * STEP), Q(b.y + b.vy * STEP)
                local s = math.sqrt(b.vx * b.vx + b.vy * b.vy)
                local slow = s - (b.down and GUTTER_DECEL or decel) * STEP
                if slow <= REST then
                    b.vx, b.vy = 0, 0
                else
                    b.vx, b.vy = Q(b.vx * slow / s), Q(b.vy * slow / s)
                    if not b.down then b.vy = Q(b.vy + drift) end
                end
            end
            -- A puck in a gutter settles into the middle of it.
            if b.down then
                local lane = LANES[b.down]
                local at = b[lane[1]]
                if at ~= lane[2] then
                    local nudge = (lane[2] - at) * SETTLE
                    b[lane[1]] = math.abs(nudge) < 0.02 and lane[2] or Q(at + nudge)
                    moving = true
                end
            end
        end
        -- Pucks against pucks, in passes until nothing still presses in.
        for _ = 1, PASSES do
            local any = false
            for i = 1, #live do
                local a = live[i]
                if not a.down then
                    for j = i + 1, #live do
                        local b = live[j]
                        if not b.down then
                            local nx, ny = b.x - a.x, b.y - a.y
                            local d2 = nx * nx + ny * ny
                            if d2 < 4 * R * R and d2 > 0 then
                                local rvx, rvy = b.vx - a.vx, b.vy - a.vy
                                local v2 = rvx * rvx + rvy * rvy
                                local back = 0
                                if v2 > 0 then
                                    local pv = nx * rvx + ny * rvy
                                    local disc = pv * pv - v2 * (d2 - 4 * R * R)
                                    back = math.min(STEP, math.max(0, (pv + math.sqrt(math.max(0, disc))) / v2))
                                end
                                local ax, ay = a.x - a.vx * back, a.y - a.vy * back
                                local bx, by = b.x - b.vx * back, b.y - b.vy * back
                                nx, ny = bx - ax, by - ay
                                local d = math.sqrt(nx * nx + ny * ny)
                                if d == 0 then d, nx, ny = 1, 1, 0 end
                                nx, ny = nx / d, ny / d
                                local closing = (a.vx - b.vx) * nx + (a.vy - b.vy) * ny
                                if closing > 0.01 then
                                    any = true
                                    local impulse = closing * (1 + PUCK_E) / 2
                                    a.vx, a.vy = Q(a.vx - impulse * nx), Q(a.vy - impulse * ny)
                                    b.vx, b.vy = Q(b.vx + impulse * nx), Q(b.vy + impulse * ny)
                                    a.x, a.y = Q(ax + a.vx * back), Q(ay + a.vy * back)
                                    b.x, b.y = Q(bx + b.vx * back), Q(by + b.vy * back)
                                    events.hits[#events.hits + 1] = { step, a.id, b.id, closing }
                                    moving = true
                                end
                                local sx, sy = b.x - a.x, b.y - a.y
                                local sd = math.sqrt(sx * sx + sy * sy)
                                if sd < 2 * R and sd > 0 then
                                    local push = (2 * R - sd) / 2
                                    a.x, a.y = Q(a.x - sx / sd * push), Q(a.y - sy / sd * push)
                                    b.x, b.y = Q(b.x + sx / sd * push), Q(b.y + sy / sd * push)
                                end
                            end
                        end
                    end
                end
            end
            if not any then break end
        end
        -- Over an edge: into the gutter, where it slides along and settles.
        for _, b in ipairs(live) do
            if not b.down then
                local where = Fall(b)
                if where then
                    b.down = where
                    events.drops[#events.drops + 1] = { step, b.id, where }
                    if LANES[where][1] == "x" then b.vx = 0 else b.vy = 0 end
                end
            else
                if b.down == "end" or b.down == "near" then
                    b.y = math.max(-GUTTER / 2, math.min(W + GUTTER / 2, b.y))
                else
                    b.x = math.max(-GUTTER / 2, math.min(L + GUTTER / 2, b.x))
                end
            end
        end
        if frames and step % every == 0 then Frame(step) end
        if not moving then break end
    end
    if frames and frames[#frames].t ~= step then Frame(step) end
    for _, b in ipairs(live) do out[#out + 1] = { id = b.id, seat = b.seat, x = b.x, y = b.y, down = b.down } end
    table.sort(out, function(a, b) return a.id < b.id end)
    events.steps = step
    return out, events, frames
end

-- Where a throw from across at y heading along (dx, dy) would first touch a puck.
function physics.FirstHit(pucks, y, dx, dy)
    dx, dy = Normalize(dx, dy)
    local best, bestT
    for _, p in ipairs(pucks) do
        if not p.down then
            local ox, oy = p.x - START, p.y - y
            local along = ox * dx + oy * dy
            if along > 0 then
                local off2 = ox * ox + oy * oy - along * along
                if off2 < 4 * R * R then
                    local t = along - math.sqrt(4 * R * R - off2)
                    if not bestT or t < bestT then best, bestT = p, t end
                end
            end
        end
    end
    return best, bestT
end
