local _, ns = ...
local comm, T = ns.comm, ns.tables

-- Private cards at a guild table, for any card game. The dealer (the host's
-- addon, see Dealer.lua) whispers each player only their own cards, with a
-- salt nobody else gets. Watchers and the guild channel never see a card
-- before it's played.
local cardnet = {}
ns.cardnet = cardnet

local ASK_EVERY = 3

-- Sending ----------------------------------------------------------------------
-- A game hands over what only it knows:
--   Owed(state, seat)   this seat should hold its cards now
--   Wants(state, seat)  optional: still worth asking for them (a folded hand isn't)
--   Deal(state, seat)   the dealer's copy: cards, salt
--   Held(state, seat)   this client already has the seat's cards
--   Receive(key, hand, seat, cards, salt)   keep cards that came by whisper
--   Stage(state, seat)  optional: changes when the dealer owes the seat more
--                       (cards passed to it, a card drawn)

local specs = {}
local sent = {}
local lastAsk, askingFor = 0, nil

function cardnet.Register(game, spec)
    specs[game] = spec
end

local function Playing()
    local match = ns.match.Current()
    local t = T.Where(ns.player)
    local spec = match and specs[match.game]
    if not spec or not t or t.id ~= match.tableId or t.practice then return nil end
    return match, t, spec
end

local function Send(t, state, spec, seat)
    local name = t.seats[seat]
    local cards, salt = spec.Deal(state, seat)
    if not name or not cards or not salt or ns.IsMe(name) or T.IsBot(name) then return false end
    ns.net.ToPlayer(name, "HOLE", { t.id, state.key, state.hand, seat, cards, salt })
    return true
end

-- The dealer hands each player their cards as soon as they're owed.
local function DealOut()
    local match, t, spec = Playing()
    if not match or T.Mine() ~= t or match.result then return end
    local state = match.state
    for seat = 1, #t.seats do
        local key = state.key .. "-" .. state.hand .. "-" .. seat .. (spec.Stage and ("-" .. spec.Stage(state, seat)) or "")
        if not sent[key] and spec.Owed(state, seat) and Send(t, state, spec, seat) then sent[key] = true end
    end
end

-- A player whose cards haven't come asks the dealer again, now and then.
local function Ask()
    local match, t, spec = Playing()
    if not match or T.Mine() == t or match.result then return end
    local state, mine = match.state, ns.match.MySeat()
    if not mine or not spec.Owed(state, mine) or spec.Held(state, mine) then return end
    if spec.Wants and not spec.Wants(state, mine) then return end
    -- The dealer's cards get the first chance to arrive before anyone asks.
    local now = GetTime()
    local hand = state.key .. "-" .. state.hand
    if askingFor ~= hand then
        askingFor, lastAsk = hand, now
    end
    if now - lastAsk >= ASK_EVERY then
        lastAsk = now
        ns.net.ToPlayer(t.host, "HOLEREQ", { t.id, state.key, state.hand })
    end
end

comm.On("HOLE", function(sender, _, _, id, key, hand, seat, cards, salt)
    local match = ns.match.Current()
    local t = T.Where(ns.player)
    local spec = match and specs[match.game]
    if not spec or not t or t.id ~= id or not ns.IsMe(t.seats[tonumber(seat) or 0] or "") then return end
    if sender:lower() ~= t.host:lower() then
        ns.Log("HOLE from " .. sender .. " ignored: not the dealer")
        return
    end
    if spec.Receive(key, tonumber(hand), tonumber(seat), cards, salt) then
        ns.Notify("MATCH", ns.match.Current())
        ns.match.Nudge()
    end
end)

comm.On("HOLEREQ", function(sender, _, _, id, key, hand)
    local match, t, spec = Playing()
    if not match or T.Mine() ~= t or t.id ~= id then return end
    local state = match.state
    local seat = T.SeatOf(t, sender)
    if seat and state.key == key and state.hand == tonumber(hand) and spec.Owed(state, seat) then
        Send(t, state, spec, seat)
    end
end)

-- One shared clock, five times a second, running only while you're at a guild
-- table: card games hang their own checks (a turn clock, say) on it.
local ticks = { Ask }
local ticker = CreateFrame("Frame")
ticker:Hide()
local elapsed = 0
ticker:SetScript("OnUpdate", function(_, delta)
    elapsed = elapsed + (delta or 0)
    if elapsed < 0.2 then return end
    elapsed = 0
    for _, tick in ipairs(ticks) do tick() end
end)

function cardnet.Every(tick)
    ticks[#ticks + 1] = tick
end

function cardnet.Awake()
    return ticker:IsShown()
end

local function Running()
    local t = T.Where(ns.player)
    ticker:SetShown(t ~= nil and not t.practice)
end

ns.Listen("TABLES", Running)
ns.Listen("MATCH", function()
    Running()
    DealOut()
    Ask()
end)

-- A turn left too long gets Jester's move from your own addon, so the rest of
-- the table isn't kept waiting. thinking(state): someone (not Jester) is on
-- the clock. limit: the seconds a turn gets. The clock waits for the board to
-- settle (a shot still rolling on your screen isn't your time), warns at WARN_AT
-- and ticks again at TICK_AT. Returns the game's TurnClock.
local TURN_LIMIT, WARN_AT, TICK_AT = 60, 15, 10

function cardnet.Clock(game, thinking, limit)
    limit = limit or TURN_LIMIT
    local clock = {}
    local function Settled()
        local board = ns.GameBoardFor and ns.GameBoardFor(game.id)
        return not (board and board.Busy and board:Busy())
    end
    local function Mine()
        local match = ns.match.Current()
        local t = T.Where(ns.player)
        if not match or match.game ~= game or not t or t.id ~= match.tableId or t.practice then return nil end
        return match
    end
    ns.Listen("MATCH", function()
        local match = Mine()
        local state = match and match.state
        local key = state and not state.result and thinking(state)
            and (match.gameNumber .. ":" .. match.seq .. ":" .. state.turn) or nil
        if key ~= clock.key then clock = { key = key, seen = GetTime() } end
    end)
    cardnet.Every(function()
        local match = Mine()
        if not match or not clock.key or clock.played then return end
        if not clock.start then
            if GetTime() - clock.seen < 0.25 or not Settled() then return end
            clock.start = GetTime()
        end
        local state, mine = match.state, ns.match.MySeat()
        if not mine or state.turn ~= mine or not thinking(state) then return end
        local left = limit - (GetTime() - clock.start)
        if left <= WARN_AT and not clock.warned then
            clock.warned = true
            ns.GameSound("turn")
            ns.Notify("TURNCLOCK", game, left)
        end
        if left <= TICK_AT and not clock.ticked then
            clock.ticked = true
            ns.GameSound("turn")
        end
        if left <= 0 then
            local move = game.Choose(state, mine, "normal")
            if move and ns.match.Play(move) then clock.played = true end
        end
    end)
    return function()
        if not Mine() or not clock.start then return nil end
        return clock.start, limit
    end
end
