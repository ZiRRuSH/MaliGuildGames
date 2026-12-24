local _, ns = ...
local comm, T = ns.comm, ns.tables

-- Runs the game at your current table. Moves go to everyone at the table,
-- tagged with it. Other players acknowledge each move; the host's copy is the
-- one everyone resyncs from when anything disagrees.
local M = {}
ns.match = M

-- Jester takes a human-feeling moment, so there's time to look at the board.
local BOT_DELAY, BOT_DELAY_SPREAD = 1.5, 1
local BOT_CONSIDERS = 1.2
local BOT_BUDGET = 0.012
local RESEND_AFTER = 3
local RESEND_TRIES = 5
local ACK_AGAIN = 2
local AUTO_DELAY = 0.6
local STATE_PART = 180
local STATE_PARTS_MAX = 8
local SYNC_WAIT = 5

local match
local lastSync = 0

local function Hash(text)
    local h = 0
    for i = 1, #text do
        h = (h * 31 + text:byte(i)) % 65536
    end
    return string.format("%04x", h)
end

local function Same(a, b)
    return a and b and a:lower() == b:lower()
end

function M.Current()
    return match
end

local function MyTable()
    return T.Where(ns.player)
end

function M.MySeat()
    local t = MyTable()
    return t and match and t.id == match.tableId and T.SeatOf(t, ns.player)
end

-- Whether you yourself have to act now: not a move your addon makes on its own,
-- like a deal, or one it makes for a Jester seat.
function M.MyMove()
    local seat, game = M.MySeat(), match and match.game
    if not seat or match.result then return false end
    local actor = game.Actor and game.Actor(match.state) or game.Turn(match.state)
    return actor == seat and not (game.Automatic and game.Automatic(match.state, seat))
end

local AutoCheck

local function Changed()
    ns.Notify("MATCH", match)
    if AutoCheck then AutoCheck() end
end

-- Any move ends an offer, and the answer to it.
local function ClearOffers()
    match.offered, match.drawOffer, match.drawNote, match.considering = nil, nil, nil, nil
end

local function Practice()
    local t = MyTable()
    return t and match and t.id == match.tableId and t.practice and t or nil
end

local function EndSound(result)
    local seat = M.MySeat()
    if result.winner and (seat == result.winner or seat == result.with) then
        ns.GameSound("win")
    elseif result.winner and not seat then
        ns.GameSound("win")
    else
        ns.GameSound("lose")
    end
end

-- Sounds for a move wait while the game shows it playing out (a billiards shot rolling).
local function Held(hold, play, tries)
    if hold and hold > 0 and C_Timer then
        C_Timer.After(hold, function()
            tries = (tries or 0) + 1
            if ns.GameBusy and ns.GameBusy() and tries < 30 then
                Held(0.1, play, tries)
            else
                play()
            end
        end)
    else
        play()
    end
end

local function Hold()
    return match.game.Hold and match.game.Hold(match.state) or 0
end

local function Finish(result, hold)
    match.result = result
    Held(hold, function() EndSound(result) end)
    if T.Mine() and T.Mine().id == match.tableId then
        T.GameOver()
    end
    Changed()
end

-- Draw offers: the offer stands until the next move. Accepting is announced
-- on the guild channel, like a resignation, so watchers see the result too.
local function Opponent(t)
    for _, seated in ipairs(t.seats) do
        if seated and not ns.IsMe(seated) then
            return seated
        end
    end
end

function M.OfferDraw()
    local t = MyTable()
    local seat = M.MySeat()
    if not match or match.result or not seat or not match.game.drawOffers or match.offered or match.drawOffer then
        return false
    end
    local opponent = Opponent(t)
    if not opponent then
        return false
    end
    match.offered = true
    if t.practice then
        local asked, seq = match, match.seq
        match.considering = true
        Changed()
        C_Timer.After(BOT_CONSIDERS, function()
            if match ~= asked or match.seq ~= seq or match.result or not match.considering then
                return
            end
            match.considering = nil
            local game = match.game
            local copy = game.Load(game.Save(match.state))
            if game.BotAcceptsDraw and game.BotAcceptsDraw(copy, 3 - seat, t.level) then
                ns.chat.Notice("table", "Jester accepts the draw.")
                Finish({ draw = true, reason = "agreement" })
            else
                match.drawNote = "Jester declines the draw."
                ns.chat.Notice("table", "Jester declines the draw.")
                Changed()
            end
        end)
        return true
    end
    ns.net.ToPlayer(opponent, "DRAWOFFER", { t.id, match.gameNumber, match.seq })
    ns.chat.Notice("table", "You offered a draw.")
    Changed()
    return true
end

function M.AnswerDraw(accept)
    local offer = match and match.drawOffer
    local t = MyTable()
    if not offer or match.result or not t then
        return false
    end
    match.drawOffer = nil
    if accept then
        ns.net.ToTable(t, "DRAW", { t.id, match.gameNumber, match.seq })
        Finish({ draw = true, reason = "agreement" })
    else
        ns.net.ToPlayer(offer.from, "DRAWNO", { t.id, match.gameNumber })
        ns.chat.Notice("table", "You declined the draw.")
        Changed()
    end
    return true
end

comm.On("DRAWOFFER", function(sender, _, _, id, gameNumber, seq)
    local t = MyTable()
    if not t or t.id ~= id or not match or match.result or tonumber(gameNumber) ~= match.gameNumber
        or tonumber(seq) ~= match.seq or not T.SeatOf(t, sender) or not M.MySeat() then
        return
    end
    match.drawOffer = { from = sender }
    ns.chat.Notice("table", sender .. " offers a draw.")
    Changed()
end)

comm.On("DRAWNO", function(sender, _, _, id, gameNumber)
    if match and match.offered and match.tableId == id and tonumber(gameNumber) == match.gameNumber then
        match.drawNote = ns.FirstName(sender) .. " declines the draw."
        ns.chat.Notice("table", sender .. " declined the draw.")
        Changed()
    end
end)

comm.On("DRAW", function(sender, _, _, id, gameNumber, seq)
    local t = MyTable()
    if not t or t.id ~= id or not match or match.result
        or tonumber(gameNumber) ~= match.gameNumber or tonumber(seq) ~= match.seq or not T.SeatOf(t, sender) then
        return
    end
    -- A player only ends the game this way after the other side offered.
    if M.MySeat() and not match.offered then
        return
    end
    Finish({ draw = true, reason = "agreement" })
end)

-- A guest can't start a rematch, but can ask the host for one.
function M.AskRematch()
    local t = MyTable()
    if not match or not match.result or match.asked or not t or T.Mine() == t then
        return false
    end
    match.asked = true
    ns.net.ToPlayer(t.host, "REMATCH", { t.id, match.gameNumber })
    ns.chat.Notice("table", "You asked " .. ns.FirstName(t.host) .. " for a rematch.")
    Changed()
    return true
end

comm.On("REMATCH", function(sender, _, _, id, gameNumber)
    local t = T.Mine()
    if not t or t.id ~= id or not match or match.tableId ~= id or tonumber(gameNumber) ~= match.gameNumber
        or not match.result or not T.SeatOf(t, sender) then
        return
    end
    match.wanted = true
    ns.chat.Notice("table", sender .. " would like a rematch.")
    Changed()
end)

-- Every client derives the same seed from the table and game number, so a
-- shuffled deck or a dart's wobble comes out the same everywhere unsent.
local function Seed(id, gameNumber)
    local h = 0
    for i = 1, #id do
        h = (h * 31 + id:byte(i)) % 2147483629
    end
    return (h * 131 + gameNumber) % 2147483629 + 1
end

function M.Begin(t, gameNumber, first)
    local game = ns.games[t.game]
    local active = {}
    for seat, seated in ipairs(t.seats) do
        active[seat] = seated and true or nil
    end
    match = {
        tableId = t.id, game = game, gameNumber = gameNumber, first = first,
        state = game.New(#t.seats, first, Seed(t.id, gameNumber), active, t.mode,
            ns.TableRules(t.game, t.rules)), seq = 0,
    }
    Changed()
    M.BotCheck()
end

function M.Load(t, gameNumber, seq, first, saved, result, archived)
    local game = ns.games[t.game]
    local state
    if archived and game.Restore then
        state = game.Restore(saved)
    else
        state = game.Load(saved)
    end
    if not state then
        return false
    end
    match = {
        tableId = t.id, game = game, gameNumber = gameNumber, first = first,
        state = state, seq = seq,
    }
    match.result = game.Result(state) or result
    Changed()
    M.BotCheck()
    return true
end

function M.Saved()
    if not match then
        return nil
    end
    -- Games with an Archive keep their whole history (a chess move list) across /reload.
    local game = match.game
    return {
        gameNumber = match.gameNumber, seq = match.seq, first = match.first,
        save = game.Archive and game.Archive(match.state) or game.Save(match.state),
        archived = game.Archive ~= nil, resigned = match.result and match.result.resigned,
        agreed = match.result and match.result.reason == "agreement",
    }
end

local function OtherPlayers(t)
    local others = {}
    for _, seated in ipairs(t.seats) do
        if seated and not ns.IsMe(seated) then
            others[seated:lower()] = seated
        end
    end
    return others
end

-- The retry clock starts once the move has actually gone out, not while it waits in the queue.
local function SendMove(fields, sent)
    ns.net.ToTable(MyTable(), "MOVE", fields, sent)
end

local RequestSync

-- A guest whose move never got through asks for the host's copy, and keeps
-- asking now and then until one arrives (it replaces this match) or a couple
-- of minutes pass.
local function SyncUntilLoaded(t, tries)
    local current, id = match, t.id
    lastSync = 0
    RequestSync(t)
    tries = (tries or 0) + 1
    if tries >= 20 then return end
    C_Timer.After(SYNC_WAIT + 1, function()
        local now = MyTable()
        if match == current and not match.result and now and now.id == id then SyncUntilLoaded(now, tries) end
    end)
end

-- Each of your moves is resent until every other player has it. A newer move
-- doesn't replace an older one still missing somewhere: a player who got the
-- newer one first sets it aside and takes it again after the older arrives.
local function Waiting(pending)
    for i, other in ipairs(match.pending or {}) do
        if other == pending then return i end
    end
end

local function Done(pending)
    local i = Waiting(pending)
    if i then table.remove(match.pending, i) end
end

local function ScheduleResend(pending)
    C_Timer.After(RESEND_AFTER, function()
        if not match or not Waiting(pending) then
            return
        end
        if next(pending.need) == nil then
            Done(pending)
            return
        end
        pending.tries = pending.tries + 1
        if pending.tries > RESEND_TRIES then
            Done(pending)
            -- The host's copy decides: the host pushes it out, a guest asks for it.
            local t = MyTable()
            if T.Mine() == t then
                for name in pairs(pending.need) do
                    M.SendState(pending.need[name])
                end
            else
                SyncUntilLoaded(t)
            end
            if not match.warned then
                match.warned = true
                ns.Print("Your last move had trouble getting through, so the game is being resynced.")
            end
            return
        end
        SendMove(pending.fields, function() ScheduleResend(pending) end)
    end)
end

function M.Play(move)
    local t = MyTable()
    local seat = M.MySeat()
    if not match or match.result or not seat or not match.game.Legal(match.state, seat, move) then
        return false
    end
    match.game.Apply(match.state, seat, move)
    match.seq = match.seq + 1
    ClearOffers()
    if not t.practice then
        local fields = { match.tableId, match.gameNumber, match.seq, seat, move, Hash(match.game.Save(match.state)) }
        local pending = { seq = match.seq, need = OtherPlayers(t), fields = fields, tries = 0 }
        match.pending = match.pending or {}
        table.insert(match.pending, pending)
        SendMove(fields, function() ScheduleResend(pending) end)
    end
    Changed()
    local result = match.game.Result(match.state)
    if result then
        Finish(result, Hold())
    else
        if not match.game.quietMoves then ns.GameSound("drop") end
        M.BotCheck()
    end
    return true
end

-- Jester thinks in a coroutine on a copy of the game, a few milliseconds per
-- frame, so a deep search never freezes the screen.
local thinker = CreateFrame("Frame")
thinker:Hide()

local Now = debugprofilestop and function() return debugprofilestop() / 1000 end or os.clock

-- The Jester whose turn it is, when a practice table has more than one.
local function BotSeat(t)
    local turn = match.game.Turn(match.state)
    if turn and T.IsBot(t.seats[turn]) then
        return turn
    end
end

local function BotMove(job, move)
    if match ~= job.match or match.seq ~= job.seq or match.result then
        return
    end
    match.thinking = nil
    if not move or not match.game.Legal(match.state, job.seat, move) then
        ns.Print("Jester couldn't find a move and resigns.")
        if match.game.Drop then
            local result = match.game.Drop(match.state, job.seat)
            if result then Finish(result) else Changed() M.BotCheck() end
            return
        end
        Finish({ winner = 3 - job.seat, resigned = job.seat })
        return
    end
    match.game.Apply(match.state, job.seat, move)
    match.seq = match.seq + 1
    ClearOffers()
    Changed()
    local result = match.game.Result(match.state)
    local hold = Hold()
    if result then
        Finish(result, hold)
        return
    elseif not ns.GameShown() then
        Held(hold, function() ns.GameSound("turn") end)
    elseif not match.game.quietMoves then
        ns.GameSound("move")
    end
    -- In some games a turn takes several moves.
    M.BotCheck()
end

thinker:SetScript("OnUpdate", function(self)
    local job = self.job
    if not job or match ~= job.match or match.seq ~= job.seq or match.result then
        self.job = nil
        self:Hide()
        return
    end
    -- Jester thinks only once the board has finished showing the last move.
    local showing = ns.GameBusy and ns.GameBusy()
    if job.routine and not showing then
        local stop = Now() + BOT_BUDGET
        repeat
            local ok, move = coroutine.resume(job.routine, job.copy, job.seat, job.level, coroutine.yield)
            if not ok then
                job.routine = nil
                geterrorhandler()(move)
            elseif coroutine.status(job.routine) == "dead" then
                job.routine, job.move = nil, move
            end
        until not job.routine or Now() > stop
    end
    -- A game can show Jester getting ready a moment before his move goes out.
    local game = match.game
    if not job.routine and job.move and game.Preview and not job.previewed
        and GetTime() >= job.readyAt - (game.previewTime or 0) then
        job.previewed = true
        game.Preview(match.state, job.seat, job.move)
    end
    -- Jester answers a draw offer before it moves.
    if not job.routine and GetTime() >= job.readyAt and not match.considering then
        self.job = nil
        self:Hide()
        BotMove(job, job.move)
    end
end)

-- Some games make moves on a player's behalf, like showing cards or dealing
-- the next hand. They go out after a short pause the game can set, if
-- nothing changed.
function AutoCheck()
    local seat = M.MySeat()
    local game = match and match.game
    if not seat or match.result or not game.AutoMove or not game.Automatic(match.state, seat) then
        return
    end
    local current, seq = match, match.seq
    C_Timer.After(game.AutoWait and game.AutoWait(match.state, seat) or AUTO_DELAY, function()
        if match == current and match.seq == seq and not match.result and game.Automatic(match.state, seat) then
            local move = game.AutoMove(match.state, seat)
            if move then M.Play(move) end
        end
    end)
end

-- Something a game was waiting on arrived (a hidden card, say), so its
-- automatic move may be ready now.
function M.Nudge()
    if match and AutoCheck then AutoCheck() end
end

function M.BotCheck()
    local t = Practice()
    if not t or match.result then
        return
    end
    local seat = BotSeat(t)
    if not seat then
        return
    end
    local game = match.game
    -- Jester only needs the position, not the move list behind it.
    local copy = game.Load(game.Save(match.state))
    match.thinking = true
    thinker.job = {
        match = match, seq = match.seq, seat = seat, level = t.level, copy = copy,
        routine = coroutine.create(game.Bot),
        readyAt = GetTime() + (game.BotWait and game.BotWait(match.state) or game.botPace or BOT_DELAY)
            + math.random() * (game.botSpread or BOT_DELAY_SPREAD),
    }
    thinker:Show()
end

function RequestSync(t)
    if not t or T.Mine() == t or GetTime() - lastSync < SYNC_WAIT then
        return
    end
    lastSync = GetTime()
    ns.net.ToPlayer(t.host, "SYNC", { t.id })
end

-- How a game ended, when the position alone can't say: "r2" seat 2 resigned,
-- "l1" seat 1 left, "d" a draw by agreement, "a" abandoned, "0" still going.
-- Older versions sent a bare seat number for a resignation, still understood here.
local function EndCode(result)
    if not result then return "0" end
    if result.resigned then return "r" .. result.resigned end
    if result.left then return "l" .. result.left end
    if result.reason == "agreement" then return "d" end
    if result.abandoned then return "a" end
    return "0"
end

local function FromEndCode(code)
    local kind, seat = tostring(code or ""):match("^(%a?)(%d*)$")
    seat = tonumber(seat)
    if (kind == "r" or kind == "") and seat and seat > 0 then
        return { winner = 3 - seat, resigned = seat }
    elseif kind == "l" and seat then
        return { winner = 3 - seat, left = seat }
    elseif kind == "d" then
        return { draw = true, reason = "agreement" }
    elseif kind == "a" then
        return { abandoned = true }
    end
end

-- A saved game too long for one message goes in numbered parts. Anything
-- that fits stays one STATE, which older versions understand.
function M.SendState(name)
    local t = T.Mine()
    if not t or not match or match.tableId ~= t.id then
        return
    end
    local fields = { t.id, match.gameNumber, match.seq, match.first, EndCode(match.result) }
    local saved = match.game.Save(match.state)
    local whole = #table.concat({ comm.PROTOCOL, "STATE", unpack(fields) }, ":") + 1 + #saved
    if whole <= comm.MAX_LENGTH then
        ns.net.ToPlayer(name, "STATE", fields, nil, { tail = saved })
        return
    end
    local total = math.ceil(#saved / STATE_PART)
    for part = 1, total do
        local piece = { unpack(fields) }
        piece[#piece + 1] = part
        piece[#piece + 1] = total
        ns.net.ToPlayer(name, "STATEP", piece, nil, { tail = saved:sub((part - 1) * STATE_PART + 1, part * STATE_PART) })
    end
end

-- Leaving mid-game forfeits, whichever of the resign or the seat change arrives first.
local function BotTurnCheck()
    if M.BotCheck then M.BotCheck() end
end

-- Returns true when this ends the game. Games with Drop carry on without
-- the player while enough remain; the rest end as a forfeit.
local function Drop(seat)
    local result = match.game.Drop(match.state, seat)
    if result then
        Finish(result)
        return true
    end
    BotTurnCheck()
    Changed()
    return false
end

function M.PlayerLeft(seat)
    if not match or match.result then
        return false
    end
    if match.game.Drop then
        return Drop(seat)
    end
    Finish({ winner = 3 - seat, left = seat })
    return true
end

function M.Resign()
    local seat = M.MySeat()
    if not match or match.result or not seat then
        return
    end
    -- At practice, a game that plays on without a player still ends when you resign.
    if Practice() and match.game.ResignResult then
        Finish(match.game.ResignResult(match.state, seat))
        return
    end
    if not Practice() then
        local fields = { match.tableId, match.gameNumber, seat }
        ns.net.ToTable(MyTable(), "RESIGN", fields)
    end
    if match.game.Drop then
        Drop(seat)
        return
    end
    Finish({ winner = 3 - seat, resigned = seat })
end

-- Moves arrive by the guild channel and by whisper; the second copy is only acknowledged.
local function Ack(sender, id, gameNumber, seq)
    local key = sender:lower() .. "#" .. seq
    match.acked = match.acked or {}
    if match.acked[key] and GetTime() - match.acked[key] < ACK_AGAIN then
        return
    end
    match.acked[key] = GetTime()
    ns.net.ToPlayer(sender, "MACK", { id, gameNumber, seq })
end

comm.On("MOVE", function(sender, _, _, id, gameNumber, seq, seat, move, hash)
    local t = MyTable()
    if not t or t.id ~= id then
        return
    end
    gameNumber, seq, seat = tonumber(gameNumber), tonumber(seq), tonumber(seat)
    if not match or match.tableId ~= id or gameNumber ~= match.gameNumber then
        ns.Log("MOVE from " .. sender .. " is for another game; asking for the table's state")
        RequestSync(t)
        return
    end
    if not seat or not Same(t.seats[seat], sender) then
        ns.Log("MOVE from " .. sender .. " ignored: not seated at seat " .. tostring(seat))
        return
    end
    -- The game is over here; whoever is still moving missed the ending.
    if match.result then
        if T.Mine() == t then
            M.SendState(sender)
        end
        return
    end
    local mine = M.MySeat()
    if seq <= match.seq then
        if mine then
            Ack(sender, id, gameNumber, seq)
        end
        return
    elseif seq > match.seq + 1 or not match.game.Legal(match.state, seat, move) then
        ns.Log("MOVE " .. seq .. " from " .. sender .. " doesn't follow move " .. match.seq .. "; resyncing")
        RequestSync(t)
        return
    end
    match.game.Apply(match.state, seat, move)
    match.seq = seq
    ClearOffers()
    if mine then
        Ack(sender, id, gameNumber, seq)
    end
    if Hash(match.game.Save(match.state)) ~= hash then
        if T.Mine() == t then
            M.SendState(sender)
        else
            RequestSync(t)
        end
    end
    Changed()
    local result = match.game.Result(match.state)
    local hold = Hold()
    if result then
        Finish(result, hold)
    elseif mine and M.MyMove() and not ns.GameShown() then
        Held(hold, function() ns.GameSound("turn") end)
    elseif not match.game.quietMoves then
        ns.GameSound("move")
    end
end)

comm.On("MACK", function(sender, _, _, id, gameNumber, seq)
    if not match or match.tableId ~= id or tonumber(gameNumber) ~= match.gameNumber then return end
    for _, pending in ipairs(match.pending or {}) do
        if tonumber(seq) == pending.seq then
            pending.need[sender:lower()] = nil
            if next(pending.need) == nil then Done(pending) end
            return
        end
    end
end)

comm.On("SYNC", function(sender, _, _, id)
    local t = T.Mine()
    if t and t.id == id then
        M.SendState(sender)
    end
end)

-- A state can arrive just before the table snapshot it belongs to; it's
-- held for a moment and applied once the table is known.
local early

local function ApplyState(sender, id, gameNumber, seq, first, ending, saved)
    local t = MyTable()
    if not t or t.id ~= id or not Same(t.host, sender) then
        return false
    end
    M.Load(t, tonumber(gameNumber), tonumber(seq), tonumber(first), saved, FromEndCode(ending))
    return true
end

local function ReceivedState(sender, id, gameNumber, seq, first, ending, saved)
    if not ApplyState(sender, id, gameNumber, seq, first, ending, saved) then
        early = { at = GetTime(), args = { sender, id, gameNumber, seq, first, ending, saved } }
    end
end

comm.On("STATE", function(sender, _, _, id, gameNumber, seq, first, ending, ...)
    ReceivedState(sender, id, gameNumber, seq, first, ending, table.concat({ ... }, ":"))
end)

local parts = {}

comm.On("STATEP", function(sender, _, _, id, gameNumber, seq, first, ending, part, total, ...)
    part, total = tonumber(part), tonumber(total)
    if not part or not total or part < 1 or part > total or total > STATE_PARTS_MAX then
        return
    end
    local key = sender:lower() .. "#" .. tostring(id) .. "#" .. tostring(gameNumber) .. "#" .. tostring(seq)
    local pending = parts[key]
    if not pending or pending.total ~= total then
        pending = { total = total, pieces = {}, count = 0 }
        parts[key] = pending
        C_Timer.After(SYNC_WAIT * 2, function() parts[key] = nil end)
    end
    if not pending.pieces[part] then
        pending.pieces[part] = table.concat({ ... }, ":")
        pending.count = pending.count + 1
    end
    if pending.count == total then
        parts[key] = nil
        ReceivedState(sender, id, gameNumber, seq, first, ending, table.concat(pending.pieces))
    end
end)

comm.On("RESIGN", function(sender, channel, _, id, gameNumber, seat)
    local t = MyTable()
    seat = tonumber(seat)
    if not t or t.id ~= id or not match or match.result
        or tonumber(gameNumber) ~= match.gameNumber or not seat or not Same(t.seats[seat], sender) then
        return
    end
    if match.game.Drop then
        Drop(seat)
        return
    end
    Finish({ winner = 3 - seat, resigned = seat })
end)

ns.Listen("TABLES", function()
    if early then
        local held = early
        early = nil
        if GetTime() - held.at < SYNC_WAIT and ApplyState(unpack(held.args)) then
            return
        elseif GetTime() - held.at < SYNC_WAIT then
            early = held
        end
    end
    local t = MyTable()
    if match and (not t or t.id ~= match.tableId) then
        match = nil
        Changed()
        return
    end
    if t and t.state == "playing" and (not match or match.gameNumber < (t.gameNumber or 0)) then
        RequestSync(t)
    end
    -- The host says this game is over but we never saw how: ask.
    if match and t and not match.result and t.state ~= "playing" and T.Ready(t)
        and (t.gameNumber or 0) == match.gameNumber and T.Mine() ~= t then
        RequestSync(t)
    end
    -- Someone left a game that plays on: drop them here too.
    if match and t and not match.result and t.state == "playing" and match.game.Drop then
        for _, seat in ipairs({ unpack(match.state.active or {}) }) do
            if not t.seats[seat] and not match.result then
                Drop(seat)
            end
        end
    end
    if match and t and not match.result and t.state ~= "playing" and not T.Ready(t) then
        Finish({ abandoned = true })
    end
end)
