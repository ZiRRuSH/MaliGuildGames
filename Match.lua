local _, ns = ...
local comm, T = ns.comm, ns.tables

-- Runs the game at your current table. Moves go out on the guild channel,
-- tagged with the table, so players and watchers all receive them. Other
-- players acknowledge each move; the host's copy is the one everyone
-- resyncs from when anything disagrees.
local M = {}
ns.match = M

-- Jester takes a human-feeling moment, so there's time to look at the board.
local BOT_DELAY, BOT_DELAY_SPREAD = 1.5, 1
local BOT_CONSIDERS = 1.2
local BOT_BUDGET = 0.012
local RESEND_AFTER = 3
local RESEND_TRIES = 5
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

local function Changed()
    ns.Notify("MATCH", match)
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
    if result.winner and seat == result.winner then
        ns.GameSound("win")
    elseif result.winner and not seat then
        ns.GameSound("win")
    else
        ns.GameSound("lose")
    end
end

local function Finish(result)
    match.result = result
    match.pending = nil
    EndSound(result)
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
    comm.Send("DRAWOFFER", "WHISPER", opponent, { t.id, match.gameNumber, match.seq })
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
        comm.Send("DRAW", "GUILD", nil, { t.id, match.gameNumber, match.seq })
        comm.Send("DRAW", "WHISPER", offer.from, { t.id, match.gameNumber, match.seq })
        Finish({ draw = true, reason = "agreement" })
    else
        comm.Send("DRAWNO", "WHISPER", offer.from, { t.id, match.gameNumber })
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
    comm.Send("REMATCH", "WHISPER", t.host, { t.id, match.gameNumber })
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

function M.Begin(t, gameNumber, first)
    local game = ns.games[t.game]
    match = {
        tableId = t.id, game = game, gameNumber = gameNumber, first = first,
        state = game.New(#t.seats, first), seq = 0,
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

local function SendMove(fields)
    comm.Send("MOVE", "GUILD", nil, fields)
end

local RequestSync

local function ScheduleResend(pending)
    C_Timer.After(RESEND_AFTER, function()
        if not match or match.pending ~= pending then
            return
        end
        if next(pending.need) == nil then
            match.pending = nil
            return
        end
        pending.tries = pending.tries + 1
        if pending.tries > RESEND_TRIES then
            match.pending = nil
            -- The host's copy decides: the host pushes it out, a guest asks for it.
            local t = MyTable()
            if T.Mine() == t then
                for name in pairs(pending.need) do
                    M.SendState(pending.need[name])
                end
            else
                lastSync = 0
                RequestSync(t)
            end
            ns.Print("Your last move had trouble getting through, so the game is being resynced.")
            return
        end
        SendMove(pending.fields)
        ScheduleResend(pending)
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
        SendMove(fields)
        match.pending = { seq = match.seq, need = OtherPlayers(t), fields = fields, tries = 0 }
        ScheduleResend(match.pending)
    end
    Changed()
    local result = match.game.Result(match.state)
    if result then
        Finish(result)
    else
        ns.GameSound("drop")
        M.BotCheck()
    end
    return true
end

-- Jester thinks in a coroutine on a copy of the game, a few milliseconds per
-- frame, so a deep search never freezes the screen.
local thinker = CreateFrame("Frame")
thinker:Hide()

local Now = debugprofilestop and function() return debugprofilestop() / 1000 end or os.clock

local function BotSeat(t)
    for seat, name in ipairs(t.seats) do
        if T.IsBot(name) then
            return seat
        end
    end
end

local function BotMove(job, move)
    if match ~= job.match or match.seq ~= job.seq or match.result then
        return
    end
    match.thinking = nil
    if not move or not match.game.Legal(match.state, job.seat, move) then
        ns.Print("Jester couldn't find a move and resigns.")
        Finish({ winner = 3 - job.seat, resigned = job.seat })
        return
    end
    match.game.Apply(match.state, job.seat, move)
    match.seq = match.seq + 1
    ClearOffers()
    Changed()
    local result = match.game.Result(match.state)
    if result then
        Finish(result)
    elseif not ns.GameShown() then
        ns.GameSound("turn")
    else
        ns.GameSound("move")
    end
end

thinker:SetScript("OnUpdate", function(self)
    local job = self.job
    if not job or match ~= job.match or match.seq ~= job.seq or match.result then
        self.job = nil
        self:Hide()
        return
    end
    if job.routine then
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
    -- Jester answers a draw offer before it moves.
    if not job.routine and GetTime() >= job.readyAt and not match.considering then
        self.job = nil
        self:Hide()
        BotMove(job, job.move)
    end
end)

function M.BotCheck()
    local t = Practice()
    if not t or match.result then
        return
    end
    local seat = BotSeat(t)
    if not seat or match.game.Turn(match.state) ~= seat then
        return
    end
    local game = match.game
    -- Jester only needs the position, not the move list behind it.
    local copy = game.Load(game.Save(match.state))
    match.thinking = true
    thinker.job = {
        match = match, seq = match.seq, seat = seat, level = t.level, copy = copy,
        routine = coroutine.create(game.Bot), readyAt = GetTime() + BOT_DELAY + math.random() * BOT_DELAY_SPREAD,
    }
    thinker:Show()
end

function RequestSync(t)
    if not t or T.Mine() == t or GetTime() - lastSync < SYNC_WAIT then
        return
    end
    lastSync = GetTime()
    comm.Send("SYNC", "WHISPER", t.host, { t.id })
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

function M.SendState(name)
    local t = T.Mine()
    if not t or not match or match.tableId ~= t.id then
        return
    end
    comm.Send("STATE", "WHISPER", name, { t.id, match.gameNumber, match.seq, match.first, EndCode(match.result) },
        nil, { tail = match.game.Save(match.state) })
end

-- Leaving mid-game forfeits, whichever of the resign or the seat change arrives first.
function M.PlayerLeft(seat)
    if match and not match.result then
        Finish({ winner = 3 - seat, left = seat })
    end
end

function M.Resign()
    local seat = M.MySeat()
    if not match or match.result or not seat then
        return
    end
    if Practice() then
        Finish({ winner = 3 - seat, resigned = seat })
        return
    end
    local fields = { match.tableId, match.gameNumber, seat }
    comm.Send("RESIGN", "GUILD", nil, fields)
    -- A whispered copy to each player, since a lost guild message would leave them waiting.
    for _, name in pairs(OtherPlayers(MyTable())) do
        comm.Send("RESIGN", "WHISPER", name, fields)
    end
    Finish({ winner = 3 - seat, resigned = seat })
end

comm.On("MOVE", function(sender, channel, _, id, gameNumber, seq, seat, move, hash)
    local t = MyTable()
    if channel ~= "GUILD" or not t or t.id ~= id then
        return
    end
    gameNumber, seq, seat = tonumber(gameNumber), tonumber(seq), tonumber(seat)
    if not match or match.tableId ~= id or gameNumber ~= match.gameNumber then
        RequestSync(t)
        return
    end
    if not seat or not Same(t.seats[seat], sender) then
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
            comm.Send("MACK", "WHISPER", sender, { id, gameNumber, seq })
        end
        return
    elseif seq > match.seq + 1 or not match.game.Legal(match.state, seat, move) then
        RequestSync(t)
        return
    end
    match.game.Apply(match.state, seat, move)
    match.seq = seq
    ClearOffers()
    if mine then
        comm.Send("MACK", "WHISPER", sender, { id, gameNumber, seq })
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
    if result then
        Finish(result)
    elseif mine and match.game.Turn(match.state) == mine and not ns.GameShown() then
        ns.GameSound("turn")
    else
        ns.GameSound("move")
    end
end)

comm.On("MACK", function(sender, _, _, id, gameNumber, seq)
    local pending = match and match.pending
    if pending and match.tableId == id and tonumber(gameNumber) == match.gameNumber
        and tonumber(seq) == pending.seq then
        pending.need[sender:lower()] = nil
        if next(pending.need) == nil then
            match.pending = nil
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

comm.On("STATE", function(sender, _, _, id, gameNumber, seq, first, ending, ...)
    local saved = table.concat({ ... }, ":")
    if not ApplyState(sender, id, gameNumber, seq, first, ending, saved) then
        early = { at = GetTime(), args = { sender, id, gameNumber, seq, first, ending, saved } }
    end
end)

comm.On("RESIGN", function(sender, channel, _, id, gameNumber, seat)
    local t = MyTable()
    seat = tonumber(seat)
    if not t or t.id ~= id or not match or match.result
        or tonumber(gameNumber) ~= match.gameNumber or not seat or not Same(t.seats[seat], sender) then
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
    if match and t and not match.result and t.state ~= "playing" and T.IsFull(t)
        and (t.gameNumber or 0) == match.gameNumber and T.Mine() ~= t then
        RequestSync(t)
    end
    if match and t and not match.result and t.state ~= "playing" then
        local seated = 0
        for _, name in ipairs(t.seats) do
            if name then seated = seated + 1 end
        end
        if seated < #t.seats then
            Finish({ abandoned = true })
        end
    end
end)
