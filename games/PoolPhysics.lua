local _, ns = ...

-- Pool physics: a fixed-step simulation every client runs the same way. The
-- playing surface is 700 by 350 with y down, and balls have radius 10. Only
-- square roots, no trigonometry, and every value is rounded to 1/256 after
-- each step, so a shot comes out the same on every machine.
local physics = {}
ns.poolphysics = physics

local W, H, R = 700, 350, 10
local STEP = 1 / 240
local GRID = 256
local ROLL, DRAG, REST = 46, 0.16, 4
local BALL_E, CUSHION_E = 0.94, 0.8
local MIN_SPEED, MAX_SPEED = 150, 2000
local MAX_STEPS = 240 * 30
local PASSES = 8

physics.W, physics.H, physics.R, physics.STEP, physics.GRID = W, H, R, STEP, GRID
physics.HEAD = { W / 4, H / 2 }
physics.FOOT = { W * 3 / 4, H / 2 }

local function Q(v)
    return math.floor(v * GRID + 0.5) / GRID
end
physics.Q = Q

-- Six pockets: where a ball drops. The cushions run between them, with their
-- ends angled into each mouth: about two balls wide at the corners and two and
-- a quarter at the sides.
local CORNER, SIDE = 29, 22
physics.CORNER, physics.SIDE = CORNER, SIDE
physics.POCKETS = {
    { -5, -5, 21 }, { W / 2, -12, 18 }, { W + 5, -5, 21 },
    { -5, H + 5, 21 }, { W / 2, H + 12, 18 }, { W + 5, H + 5, 21 },
}
local POCKETS = physics.POCKETS

-- The first six are the rails, end to end; the rest are the jaws angled into
-- the pockets. RAIL_POCKETS says which two pockets sit at each rail's ends.
physics.RAILS = 6
physics.RAIL_POCKETS = { { 1, 2 }, { 2, 3 }, { 4, 5 }, { 5, 6 }, { 1, 4 }, { 3, 6 } }
local CUSHIONS = {
    { CORNER, 0, W / 2 - SIDE, 0 }, { W / 2 + SIDE, 0, W - CORNER, 0 },
    { CORNER, H, W / 2 - SIDE, H }, { W / 2 + SIDE, H, W - CORNER, H },
    { 0, CORNER, 0, H - CORNER }, { W, CORNER, W, H - CORNER },
    { CORNER, 0, CORNER - 12, -12 }, { 0, CORNER, -12, CORNER - 12 },
    { W - CORNER, 0, W - CORNER + 12, -12 }, { W, CORNER, W + 12, CORNER - 12 },
    { CORNER, H, CORNER - 12, H + 12 }, { 0, H - CORNER, -12, H - CORNER + 12 },
    { W - CORNER, H, W - CORNER + 12, H + 12 }, { W, H - CORNER, W + 12, H - CORNER + 12 },
    { W / 2 - SIDE, 0, W / 2 - SIDE + 5, -14 }, { W / 2 + SIDE, 0, W / 2 + SIDE - 5, -14 },
    { W / 2 - SIDE, H, W / 2 - SIDE + 5, H + 14 }, { W / 2 + SIDE, H, W / 2 + SIDE - 5, H + 14 },
}

-- Racks -------------------------------------------------------------------------
-- rows: how many balls in each row from the apex at the foot spot, and the
-- ball numbers in order, row by row.

local ROW_X = R * 2 * 0.8661 + 0.05

function physics.Rack(rows, order)
    local balls = { [0] = { x = physics.HEAD[1], y = physics.HEAD[2] } }
    local k = 0
    for row, count in ipairs(rows) do
        for i = 0, count - 1 do
            k = k + 1
            local n = order[k]
            if n then
                balls[n] = { x = Q(physics.FOOT[1] + (row - 1) * ROW_X),
                    y = Q(physics.FOOT[2] + (i - (count - 1) / 2) * (R * 2 + 0.05)) }
            end
        end
    end
    return balls
end

-- Whether a ball could sit here: on the cloth and clear of every other ball.
function physics.Free(balls, x, y, skip)
    if x < R or x > W - R or y < R or y > H - R then return false end
    for n, b in pairs(balls) do
        if n ~= skip and not b.down then
            local dx, dy = b.x - x, b.y - y
            if dx * dx + dy * dy < 4 * R * R then return false end
        end
    end
    return true
end

-- A ball put back on the foot spot, or as near behind it as it fits.
function physics.Spot(balls, n)
    local x = physics.FOOT[1]
    while not physics.Free(balls, x, physics.FOOT[2], n) and x < W - R do x = x + 1 end
    balls[n] = { x = Q(x), y = physics.FOOT[2] }
end

-- Where the cue ball has to touch a ball to send it towards a point.
function physics.Ghost(ox, oy, tx, ty)
    local ux, uy = ox - tx, oy - ty
    local len = math.sqrt(ux * ux + uy * uy)
    if len == 0 then return ox, oy end
    return ox + ux / len * 2 * R, oy + uy / len * 2 * R
end

-- The first ball a shot from (x, y) along (dx, dy) would hit, and where.
function physics.FirstHit(balls, x, y, dx, dy, skip)
    local len = math.sqrt(dx * dx + dy * dy)
    if len == 0 then return nil end
    dx, dy = dx / len, dy / len
    local best, bestT
    for n, b in pairs(balls) do
        if n ~= skip and not b.down then
            local ox, oy = b.x - x, b.y - y
            local along = ox * dx + oy * dy
            if along > 0 then
                local off2 = ox * ox + oy * oy - along * along
                if off2 < 4 * R * R then
                    local t = along - math.sqrt(4 * R * R - off2)
                    if not bestT or t < bestT then best, bestT = n, t end
                end
            end
        end
    end
    if not best then return nil end
    return best, x + dx * bestT, y + dy * bestT
end

-- A shot --------------------------------------------------------------------------
-- shot: dx, dy (a direction, any length), power 0..1, follow -1..1 (draw to
-- top), side -1..1 (left to right). Returns every ball's end, what happened,
-- and, when every is given, positions every that many steps for playback.

local function Normalize(x, y)
    local len = math.sqrt(x * x + y * y)
    if len == 0 then return 1, 0 end
    return x / len, y / len
end

local function Segment(b, s)
    local ax, ay = s[1], s[2]
    local ex, ey = s[3] - ax, s[4] - ay
    local t = ((b.x - ax) * ex + (b.y - ay) * ey) / (ex * ex + ey * ey)
    if t < 0 then t = 0 elseif t > 1 then t = 1 end
    local nx, ny = b.x - ax - ex * t, b.y - ay - ey * t
    return nx, ny, nx * nx + ny * ny
end

-- pause, when given, is called every so many steps, so a caller running this in
-- a coroutine (Jester thinking) can hand the frame back; the result is the same.
local SLICE = 60

function physics.Shoot(balls, shot, every, pause)
    local live = {}
    for n, b in pairs(balls) do
        if not b.down then live[#live + 1] = { n = n, x = b.x, y = b.y, vx = 0, vy = 0 } end
    end
    table.sort(live, function(a, b) return a.n < b.n end)
    local cue = live[1]
    local events = { rails = {}, pockets = {}, hits = {}, cushions = {} }
    local frames = every and {} or nil
    local function Frame(step)
        local f = { t = step }
        for _, b in ipairs(live) do f[#f + 1] = { b.n, b.x, b.y, b.down } end
        frames[#frames + 1] = f
    end
    if not cue or cue.n ~= 0 then return balls, events, frames end

    local dx, dy = Normalize(shot.dx, shot.dy)
    local power = math.max(0, math.min(1, shot.power or 0))
    local speed = MIN_SPEED + (MAX_SPEED - MIN_SPEED) * power
    cue.vx, cue.vy = Q(dx * speed), Q(dy * speed)
    local follow, side = shot.follow or 0, shot.side or 0
    local spun = false
    if frames then Frame(0) end

    local step = 0
    while step < MAX_STEPS do
        step = step + 1
        if pause and step % SLICE == 0 then pause() end
        local moving = false
        for _, b in ipairs(live) do
            if not b.down and (b.vx ~= 0 or b.vy ~= 0) then
                moving = true
                b.x, b.y = Q(b.x + b.vx * STEP), Q(b.y + b.vy * STEP)
                local s = math.sqrt(b.vx * b.vx + b.vy * b.vy)
                local slow = s - ROLL * STEP - s * DRAG * STEP
                if slow <= REST then
                    b.vx, b.vy = 0, 0
                else
                    b.vx, b.vy = Q(b.vx * slow / s), Q(b.vy * slow / s)
                end
            end
        end
        -- Balls against balls, in passes until nothing still presses in, so a
        -- hit runs through a packed rack the way it does on a real table.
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
                                -- Back to the moment they touched, so the hit goes where it was aimed.
                                local rvx, rvy = b.vx - a.vx, b.vy - a.vy
                                local v2 = rvx * rvx + rvy * rvy
                                local back = 0
                                if v2 > 0 then
                                    local pv = nx * rvx + ny * rvy
                                    local disc = pv * pv - v2 * (d2 - 4 * R * R)
                                    back = math.min(STEP, math.max(0, (pv + math.sqrt(disc)) / v2))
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
                                    local impulse = closing * (1 + BALL_E) / 2
                                    local cueSpeed = (a == cue or b == cue) and math.sqrt(cue.vx * cue.vx + cue.vy * cue.vy)
                                    a.vx, a.vy = Q(a.vx - impulse * nx), Q(a.vy - impulse * ny)
                                    b.vx, b.vy = Q(b.vx + impulse * nx), Q(b.vy + impulse * ny)
                                    a.x, a.y = Q(ax + a.vx * back), Q(ay + a.vy * back)
                                    b.x, b.y = Q(bx + b.vx * back), Q(by + b.vy * back)
                                    events.hits[#events.hits + 1] = { step, a.n, b.n, closing }
                                    if cueSpeed and not events.first then events.first = a == cue and b.n or a.n end
                                    -- Top or draw carries the cue ball on or pulls it back
                                    -- along the line it came in on, once.
                                    if cueSpeed and not spun and follow ~= 0 then
                                        spun = true
                                        local extra = follow * cueSpeed * 0.55
                                        cue.vx, cue.vy = Q(cue.vx + dx * extra), Q(cue.vy + dy * extra)
                                    end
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
        for _, b in ipairs(live) do
            if not b.down then
                for p, pocket in ipairs(POCKETS) do
                    local px, py = b.x - pocket[1], b.y - pocket[2]
                    if px * px + py * py < pocket[3] * pocket[3] then
                        b.down, b.vx, b.vy = p, 0, 0
                        events.pockets[#events.pockets + 1] = { step, b.n, p }
                        break
                    end
                end
            end
            if not b.down then
                for which, s in ipairs(CUSHIONS) do
                    local nx, ny, d2 = Segment(b, s)
                    if d2 < R * R and d2 > 0 then
                        local d = math.sqrt(d2)
                        nx, ny = nx / d, ny / d
                        local into = b.vx * nx + b.vy * ny
                        b.x, b.y = Q(b.x + nx * (R - d)), Q(b.y + ny * (R - d))
                        if into < 0 then
                            local tx, ty = -ny, nx
                            local along = b.vx * tx + b.vy * ty
                            if b == cue and side ~= 0 then
                                along = along + side * -into * 0.45
                                side = side * 0.4
                            end
                            b.vx = Q(tx * along * 0.96 - nx * into * CUSHION_E)
                            b.vy = Q(ty * along * 0.96 - ny * into * CUSHION_E)
                            events.cushions[#events.cushions + 1] = { step, b.n, -into, which }
                            if events.first then events.rails[b.n] = true end
                        end
                    end
                end
            end
        end
        if frames and step % every == 0 then Frame(step) end
        if not moving then break end
    end
    if frames and frames[#frames].t ~= step then Frame(step) end
    local out = {}
    for _, b in ipairs(live) do out[b.n] = { x = b.x, y = b.y, down = b.down } end
    for n, b in pairs(balls) do
        if b.down then out[n] = { x = b.x, y = b.y, down = b.down } end
    end
    events.steps = step
    return out, events, frames
end
