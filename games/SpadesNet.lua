local _, ns = ...
local T = ns.tables
local spades = ns.games.spades

-- Spades at a guild table: each player's thirteen cards come from the dealer
-- by whisper, through CardNet. A turn left too long gets Jester's move from
-- your own addon, so three players aren't kept waiting on a fourth.
local TURN_LIMIT, WARN_AT, TICK_AT = 60, 15, 10

local clock = {}
local bidAfterLook

local function Playing()
    local match = ns.match.Current()
    local t = T.Where(ns.player)
    if not match or match.game ~= spades or not t or t.id ~= match.tableId or t.practice then return nil end
    return match, t
end

ns.cardnet.Register(spades, {
    Owed = spades.Owed,
    Deal = spades.Deal,
    Held = function(state, seat) return spades.Hole(state, seat) ~= nil end,
    Receive = spades.Receive,
})

local function Thinking(state)
    return (state.phase == "bid" or state.phase == "play") and not state.result and not state.jester[state.turn]
end

function spades.TurnClock()
    if not Playing() or not clock.start then return nil end
    return clock.start, TURN_LIMIT
end

local function Clock()
    local match = Playing()
    if not match then
        clock = {}
        return
    end
    local state = match.state
    local key = Thinking(state) and (match.gameNumber .. ":" .. match.seq .. ":" .. state.turn) or nil
    if key ~= clock.key then
        clock = { key = key, start = key and GetTime() or nil }
    end
end

ns.cardnet.Every(function()
    local match = Playing()
    if not match or not clock.start then return end
    local state, mine = match.state, ns.match.MySeat()
    if bidAfterLook and bidAfterLook == spades.HandKey(state) and state.phase == "bid" and state.turn == mine
        and spades.Hand(state, mine) then
        bidAfterLook = nil
        local move = spades.Choose(state, mine, "normal")
        if move then ns.match.Play(move) end
        return
    end
    if not mine or state.turn ~= mine or not Thinking(state) then return end
    local left = TURN_LIMIT - (GetTime() - clock.start)
    if left <= WARN_AT and not clock.warned then
        clock.warned = true
        ns.GameSound("turn")
    end
    if left <= TICK_AT and not clock.ticked then
        clock.ticked = true
        ns.GameSound("turn")
    end
    if left <= 0 and not clock.played then
        clock.played = true
        local move = spades.Choose(state, mine, "normal")
        -- At a Blind 0 table, looking and bidding go together: the bid follows
        -- as soon as the cards arrive.
        if move == "l" then
            if ns.match.Play(move) then bidAfterLook = spades.HandKey(state) end
        elseif move then
            ns.match.Play(move)
        end
    end
end)

ns.Listen("MATCH", Clock)
