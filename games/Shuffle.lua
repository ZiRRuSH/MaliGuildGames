local _, ns = ...
local physics = ns.shufflephysics

-- Table shuffleboard for two. Each round both players throw four pucks in turn,
-- the one without the hammer first. Only the furthest puck's owner scores: a
-- point for each zone their pucks reach beyond the other player's best, and four
-- for a hanger over the far edge. A move is a throw: where it leaves the hand,
-- its direction and its speed. Every client slides the same simulation from it.
local shuffle = {
    name = "Shuffleboard",
    icon = "game-shuffleboard",
    version = 1,
    seats = 2,
    modes = { { "chill", "Chill Mode" }, { "clutch", "Clutch Mode" } },
    defaultMode = "chill",
    modeLabel = "Mode",
    tableRules = {
        { key = "race", label = "Race to", short = "Race to", default = "15",
          choices = { { "11", "11 points" }, { "15", "15 points" }, { "21", "21 points" } },
          help = "The first player to reach this many points wins the game." },
    },
}

local L, W, R = physics.L, physics.W, physics.R
local GRID = physics.GRID
local FOUL, TWO, THREE = physics.FOUL, physics.TWO, physics.THREE
local PUCKS = 4

function shuffle.Other(seat)
    return 3 - seat
end

function shuffle.New(_, first, seed, _, mode, options)
    options = options or {}
    first = first == 2 and 2 or 1
    local state = {
        seats = 2, mode = mode == "clutch" and "clutch" or "chill", race = tonumber(options.race) or 15,
        key = tostring(seed or 0), round = 1, hammer = 3 - first, turn = first,
        thrown = { 0, 0 }, scores = { 0, 0 }, pucks = {}, nextId = 1,
    }
    if state.race ~= 11 and state.race ~= 21 then state.race = 15 end
    state.quirks = physics.Quirks(state.key)
    return state
end

function shuffle.Turn(state)
    if state.result then return nil end
    return state.turn
end

-- Scoring --------------------------------------------------------------------------

-- What a puck resting here is worth: 4 hanging over the far edge, then 3, 2 or 1
-- once it's wholly past that zone's line, 0 short of the foul line.
function shuffle.Worth(x)
    if x > L then return 0 end
    if x > L - R then return 4 end
    local back = x - R
    if back >= THREE then return 3 end
    if back >= TWO then return 2 end
    if back >= FOUL then return 1 end
    return 0
end

function shuffle.Hanging(x)
    return x > L - R and x <= L
end

-- Who leads the round as the pucks lie: the owner of the furthest puck, the
-- points they'd score, and which pucks count. Nobody when the table is empty.
function shuffle.Count(pucks)
    local best = { 0, 0 }
    local live = {}
    for _, p in ipairs(pucks) do
        if not p.down then
            live[#live + 1] = p
            if p.x > best[p.seat] then best[p.seat] = p.x end
        end
    end
    if #live == 0 then return nil, 0, {} end
    local leader = best[1] > best[2] and 1 or (best[2] > best[1] and 2 or nil)
    if not leader then return nil, 0, {} end
    local points, counted = 0, {}
    for _, p in ipairs(live) do
        if p.seat == leader and p.x > best[3 - leader] then
            local worth = shuffle.Worth(p.x)
            if worth > 0 then
                points = points + worth
                counted[#counted + 1] = { id = p.id, worth = worth }
            end
        end
    end
    return leader, points, counted
end

-- Throws ---------------------------------------------------------------------------
-- "t<y>/<dx>/<dy>/<speed>": y across the near end where the puck leaves the hand,
-- in 1/256ths; dx and dy a direction (dx forward); speed in table units a second.

local function Int(text, low, high)
    if type(text) ~= "string" or not text:match("^%-?%d+$") then return nil end
    local n = tonumber(text)
    if n < low or n > high then return nil end
    return n
end

function shuffle.ParseThrow(move)
    if type(move) ~= "string" or move:sub(1, 1) ~= "t" then return nil end
    local f = {}
    for field in (move:sub(2) .. "/"):gmatch("([^/]*)/") do f[#f + 1] = field end
    if #f ~= 4 then return nil end
    local throw = { y = Int(f[1], R * GRID, (W - R) * GRID), dx = Int(f[2], 1, 10000), dy = Int(f[3], -10000, 10000),
        speed = Int(f[4], physics.MIN_SPEED, physics.MAX_SPEED) }
    if not throw.y or not throw.dx or not throw.dy or not throw.speed then return nil end
    -- Forward, and no more than about 60 degrees off straight.
    if throw.dx * 2 < math.abs(throw.dy) then return nil end
    return throw
end

function shuffle.ThrowMove(throw)
    return "t" .. table.concat({ math.floor(throw.y * GRID + 0.5), throw.dx, throw.dy,
        math.floor(throw.speed + 0.5) }, "/")
end

function shuffle.Legal(state, seat, move)
    if shuffle.Turn(state) ~= seat or state.thrown[seat] >= PUCKS then return false end
    return shuffle.ParseThrow(move) ~= nil
end

local function Copy(pucks)
    local out = {}
    for i, p in ipairs(pucks) do out[i] = { id = p.id, seat = p.seat, x = p.x, y = p.y, down = p.down } end
    return out
end
shuffle.Copy = Copy

local function Find(pucks, id)
    for _, p in ipairs(pucks) do
        if p.id == id then return p end
    end
end

function shuffle.Apply(state, seat, move)
    local throw = shuffle.ParseThrow(move)
    local before = Copy(state.pucks)
    local id = state.nextId
    state.nextId = id + 1
    local out, events, frames = physics.Throw(state.pucks, {
        id = id, seat = seat, y = throw.y / GRID, dx = throw.dx, dy = throw.dy, speed = throw.speed,
    }, state.quirks, 4)
    -- Anything out of play comes off the table: in a gutter, or not wholly past
    -- the foul line.
    local kept, dead = {}, {}
    for _, p in ipairs(out) do
        if p.down or p.x - R < FOUL then
            dead[#dead + 1] = p.id
        else
            kept[#kept + 1] = p
        end
    end
    local knocked, off, hangers = {}, nil, {}
    for _, drop in ipairs(events.drops) do
        local p = Find(before, drop[2])
        if p and p.seat ~= seat then knocked[#knocked + 1] = drop[2] end
        if drop[2] == id then off = drop[3] end
    end
    for _, p in ipairs(kept) do
        local was = Find(before, p.id)
        if not p.down and shuffle.Hanging(p.x) and not (was and not was.down and shuffle.Hanging(was.x)) then
            hangers[#hangers + 1] = p.id
        end
    end
    state.pucks = kept
    state.thrown[seat] = state.thrown[seat] + 1
    local action = {
        kind = "throw", seat = seat, id = id, throw = throw, before = before, frames = frames, events = events,
        dead = dead, knocked = knocked, off = off, hangers = hangers, round = state.round,
    }
    state.action = action
    if state.thrown[1] >= PUCKS and state.thrown[2] >= PUCKS then
        local scorer, points, counted = shuffle.Count(state.pucks)
        action.score = { scorer = scorer, points = points, counted = counted }
        if scorer then
            state.scores[scorer] = state.scores[scorer] + points
            if state.scores[scorer] >= state.race then
                state.result = { winner = scorer, reason = "race" }
                return
            end
            state.hammer = 3 - scorer
        end
        state.round = state.round + 1
        state.thrown = { 0, 0 }
        state.pucks = {}
        state.turn = 3 - state.hammer
        return
    end
    local other = 3 - seat
    state.turn = state.thrown[other] < PUCKS and other or seat
end

-- The board needs this long to show the last throw: its slide, then a beat for
-- the round's score.
function shuffle.Hold(state)
    local action = state.action
    local frames = action and action.frames
    if not frames then return 0 end
    return #frames * 4 * physics.STEP + 0.5 + (action.score and 1.6 or 0)
end
shuffle.quietMoves = true

-- Jester steps up to the line for a moment before he throws.
shuffle.previewTime = 0.9

function shuffle.Preview(state, seat, move)
    if shuffle.onPreview then shuffle.onPreview(state, seat, move) end
end

-- The throw worth a shout: a hanger, or the other player's pucks knocked off.
function shuffle.Shout(action)
    if #action.hangers > 0 then return "Hanger!" end
    local n = #action.knocked
    if n >= 3 then return "Triple knock-off!" end
    if n == 2 then return "Double knock-off!" end
    if n == 1 then return "Knocked off!" end
    return nil
end

function shuffle.BotWait(state)
    return shuffle.Hold(state) + (shuffle.botPace or 1.4)
end

function shuffle.Result(state)
    return state.result
end

function shuffle.ResultReason()
    return nil
end

function shuffle.ResultLine(state, result)
    if not result.winner then return nil end
    return state.scores[result.winner] .. " to " .. state.scores[3 - result.winner]
end

-- Saving ---------------------------------------------------------------------------
-- 1;mode;race;key;round;hammer;turn;thrown;scores;nextId;pucks;result
-- pucks: id.seat.x.y.down, x and y in 1/256ths.

local DOWN_CODE = { ["end"] = "e", near = "n", left = "l", right = "r" }
local CODE_DOWN = { e = "end", n = "near", l = "left", r = "right" }

function shuffle.Save(state)
    local pucks = {}
    for i, p in ipairs(state.pucks) do
        pucks[i] = table.concat({ p.id, p.seat, math.floor(p.x * GRID + 0.5), math.floor(p.y * GRID + 0.5),
            DOWN_CODE[p.down] or "" }, ".")
    end
    local result = "-"
    if state.result then
        result = state.result.abandoned and "a" or ("w" .. tostring(state.result.winner) .. "." .. (state.result.reason or ""))
    end
    return table.concat({
        1, state.mode, state.race, state.key, state.round, state.hammer, state.turn,
        state.thrown[1] .. "," .. state.thrown[2], state.scores[1] .. "," .. state.scores[2], state.nextId,
        table.concat(pucks, ","), result,
    }, ";")
end

function shuffle.Load(text)
    if type(text) ~= "string" then return nil end
    local f = {}
    for field in (text .. ";"):gmatch("([^;]*);") do f[#f + 1] = field end
    if #f ~= 12 or f[1] ~= "1" or (f[2] ~= "chill" and f[2] ~= "clutch") then return nil end
    local state = {
        seats = 2, mode = f[2], race = tonumber(f[3]), key = f[4], round = tonumber(f[5]), hammer = tonumber(f[6]),
        turn = tonumber(f[7]), nextId = tonumber(f[10]), pucks = {},
    }
    for _, key in ipairs({ "race", "round", "hammer", "turn", "nextId" }) do
        if not state[key] then return nil end
    end
    local t1, t2 = f[8]:match("^(%d+),(%d+)$")
    local s1, s2 = f[9]:match("^(%d+),(%d+)$")
    if not t1 or not s1 then return nil end
    state.thrown, state.scores = { tonumber(t1), tonumber(t2) }, { tonumber(s1), tonumber(s2) }
    if f[11] ~= "" then
        for entry in (f[11] .. ","):gmatch("([^,]*),") do
            local id, seat, x, y, down = entry:match("^(%d+)%.([12])%.(%-?%d+)%.(%-?%d+)%.(%a?)$")
            if not id then return nil end
            if down ~= "" and not CODE_DOWN[down] then return nil end
            state.pucks[#state.pucks + 1] = { id = tonumber(id), seat = tonumber(seat), x = tonumber(x) / GRID,
                y = tonumber(y) / GRID, down = CODE_DOWN[down] }
        end
    end
    local winner, reason = f[12]:match("^w(%d)%.(%a*)$")
    if winner then
        state.result = { winner = tonumber(winner), reason = reason ~= "" and reason or nil }
    elseif f[12] == "a" then
        state.result = { abandoned = true }
    end
    state.quirks = physics.Quirks(state.key)
    return state
end

shuffle.rules = {
    { "The goal", "Slide your pucks to the far end of the table and leave them furthest down it. Each round you and your opponent throw four pucks each, taking turns." },
    { "Scoring", "When all eight are thrown, only the player with the furthest puck scores: a point for each of their pucks past the other player's best, by the zone it rests in. Past the 1, 2 or 3 line counts only once the puck is wholly over it. A puck hanging over the far edge is a hanger, worth 4." },
    { "Off the table", "A puck that slides off the end or a side drops into the gutter and is out for the round. Once a throw stops, those come off the table, along with any puck short of the foul line (the 1 line). Knock your opponent's pucks off to take their points away." },
    { "The hammer", "The player with the hammer throws last in the round, a big advantage. Whoever scores throws first in the next round, so the hammer goes to the other player; if nobody scores, it stays. The crown on a plate marks who throws first this round, and the other plate says Hammer." },
    { "Power", "Power is measured against your aim: at 100% the puck stops on the spot you aimed at, on a table that runs true. Less stops it short, more sends it past. To knock a puck off, aim at it, or past it down the table, and give it more than 100%. The hardest throws wander a little." },
    { "Throwing (Chill Mode)", "Move the mouse over the table or the map to aim, and click to hold that aim; click again to aim somewhere else, or right-click to let it go. Hold Shift to aim finely. Click the near end of the table to move your puck across. Set the power on the bar (or with the mouse wheel), then Throw. After each throw the aim follows the mouse again." },
    { "Throwing (Clutch Mode)", "Aim the same way, then click Throw to start the needle. Click Power! to set the power as it climbs: the gold tick is 100%, and the bar goes on to 110%. Then click Release! as it comes back to the mark, where colours light up: the pale middle keeps the throw true, green stays close, yellow drifts, and red, or missing the colours, sends it as far off line as it goes. Harder throws bring the needle back faster." },
    { "Reading the table", "Every table plays a little differently: a touch fast or slow, and some drift to one side. Watch your first throws and adjust." },
}

ns.RegisterGame("shuffleboard", shuffle)
