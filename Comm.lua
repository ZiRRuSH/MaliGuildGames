local _, ns = ...

local comm = {}
ns.comm = comm

comm.PREFIX = "MaliGG"
comm.PROTOCOL = 3

-- Mirrors the server's documented per-prefix bucket so we never trip it.
local BUCKET_MAX = 10
local REFILL_PER_SECOND = 1
local LOCKDOWN_PAUSE = 5
local MAX_WAIT = 120
local QUEUE_LIMIT = 60
local CHAT_LIMIT = 8
local MAX_LENGTH = 255
comm.MAX_LENGTH = MAX_LENGTH

local SUCCESS, GENERAL_ERROR = 0, 9
local THROTTLED = { [3] = true, [8] = true }
local LOCKDOWN = 11
local OFFLINE = 12

local resultNames = { [0] = "Success" }
do
    local names = {
        "InvalidPrefix", "InvalidMessage", "AddonMessageThrottle", "InvalidChatType",
        "NotInGroup", "TargetRequired", "InvalidChannel", "ChannelThrottle", "GeneralError",
        "NotInGuild", "AddOnMessageLockdown", "TargetOffline",
    }
    for code, name in ipairs(names) do
        resultNames[code] = name
    end
    if Enum and Enum.SendAddonMessageResult then
        for name, code in pairs(Enum.SendAddonMessageResult) do
            resultNames[code] = name
        end
    end
end

function comm.ResultName(code)
    return resultNames[code] or ("result " .. tostring(code))
end

function comm.Log() end

local function IsSecret(value)
    return issecretvalue ~= nil and issecretvalue(value)
end

local function Normalize(result)
    if result == nil or result == true then
        return SUCCESS
    elseif result == false then
        return GENERAL_ERROR
    end
    return result
end

local function Attempt(send, text, chatType, target)
    local ok, result = pcall(send, comm.PREFIX, text, chatType, target)
    if not ok then
        return GENERAL_ERROR, result
    end
    return Normalize(result)
end

-- Player-written text goes through the logged send, so Blizzard can review
-- reports of it like normal chat. If the client refuses it, the plain send is used.
local loggedWorks = true

local function RawSend(text, chatType, target, logged)
    local send = C_ChatInfo.SendAddonMessageLogged
    if logged and loggedWorks and send then
        local code, err = Attempt(send, text, chatType, target)
        if code ~= GENERAL_ERROR then
            return code, err
        end
        loggedWorks = false
        comm.Log("Logged addon messages failed (" .. tostring(err) .. "); using plain ones for chat")
    end
    return Attempt(C_ChatInfo.SendAddonMessage, text, chatType, target)
end

function comm.LoggedWorks()
    return loggedWorks and C_ChatInfo.SendAddonMessageLogged ~= nil
end

-- A free-text tail may contain colons; receivers rejoin everything after the fields.
local function Encode(kind, fields, tail)
    local parts = { comm.PROTOCOL, kind }
    for i = 1, #(fields or {}) do
        local value = tostring(fields[i])
        assert(not value:find(":", 1, true), "message field contains a colon")
        parts[#parts + 1] = value
    end
    if tail then
        parts[#parts + 1] = tail
    end
    local text = table.concat(parts, ":")
    assert(#text <= MAX_LENGTH, "addon message too long")
    return text
end

local function Split(text)
    local parts = {}
    for piece in (text .. ":"):gmatch("([^:]*):") do
        parts[#parts + 1] = piece
    end
    return parts
end

local function Exempt(chatType)
    return chatType == "WHISPER" and not IsInInstance()
end

local tokens, refilledAt, pausedUntil = BUCKET_MAX, nil, 0
local queue = {}

local function Refill(now)
    if refilledAt then
        tokens = math.min(BUCKET_MAX, tokens + (now - refilledAt) * REFILL_PER_SECOND)
    end
    refilledAt = now
end

local driver = CreateFrame("Frame")
driver:Hide()

local function Finish(item, code, err)
    if item.done then
        item.done(code, err)
    end
end

-- The next message that can go now: the first in line, or, while guild
-- messages wait for the bucket, the first whisper behind them (whispers
-- aren't limited outside instances, and acks shouldn't wait on chat).
local function NextIndex()
    if tokens >= 1 or Exempt(queue[1].chatType) then
        return 1
    end
    for index = 2, #queue do
        if Exempt(queue[index].chatType) then
            return index
        end
    end
end

local function Drain()
    local now = GetTime()
    Refill(now)
    for index = #queue, 1, -1 do
        local item = queue[index]
        if now - item.queuedAt > MAX_WAIT then
            table.remove(queue, index)
            comm.Log("Gave up on " .. item.kind .. " after waiting " .. MAX_WAIT .. " s")
            Finish(item, LOCKDOWN, "timed out in queue")
        end
    end
    while queue[1] do
        if now < pausedUntil then
            return
        end
        local index = NextIndex()
        if not index then
            return
        end
        local item = queue[index]
        local exempt = Exempt(item.chatType)
        local code, err = RawSend(item.text, item.chatType, item.target, item.logged)
        if THROTTLED[code] then
            tokens = 0
            comm.Log("Server throttled " .. item.kind .. "; holding the queue")
            return
        elseif code == LOCKDOWN then
            pausedUntil = now + LOCKDOWN_PAUSE
            comm.Log("Addon messages are locked down; retrying in " .. LOCKDOWN_PAUSE .. " s")
            return
        end
        table.remove(queue, index)
        if not exempt then
            tokens = tokens - 1
        end
        if item.chatType == "WHISPER" and item.target then
            comm.whispered[item.target:lower()] = now
        end
        comm.Log(string.format("Sent %s via %s%s: %s", item.kind, item.chatType,
            item.target and (" to " .. item.target) or "", comm.ResultName(code)))
        if code == OFFLINE and item.target and comm.Gone then
            comm.Gone(item.target)
        end
        Finish(item, code, err)
    end
    driver:Hide()
end
driver:SetScript("OnUpdate", Drain)

-- Chat is "low": game messages queue ahead of it, so a burst of chatter can
-- never hold up a move, and only a few chat lines may wait at once.
function comm.Send(kind, chatType, target, fields, done, options)
    if chatType == "WHISPER" and ns.ConjuredAs and ns.ConjuredAs(target) then
        return false
    end
    local low = options and options.low
    local waitingChat = 0
    for _, item in ipairs(queue) do
        if item.low then waitingChat = waitingChat + 1 end
    end
    if #queue >= QUEUE_LIMIT or (low and waitingChat >= CHAT_LIMIT) then
        if done then
            done(GENERAL_ERROR, "queue full")
        end
        return false
    end
    local item = {
        kind = kind,
        text = Encode(kind, fields, options and options.tail),
        logged = options and options.logged,
        low = low,
        chatType = chatType,
        target = target,
        done = done,
        queuedAt = GetTime(),
    }
    local position = #queue + 1
    if not low then
        for index, waiting in ipairs(queue) do
            if waiting.low then
                position = index
                break
            end
        end
    end
    table.insert(queue, position, item)
    driver:Show()
    Drain()
    return true
end

-- Skips the queue on purpose, for measuring the real server limits.
function comm.SendRaw(kind, chatType, target, fields)
    Refill(GetTime())
    if not Exempt(chatType) then
        tokens = math.max(0, tokens - 1)
    end
    return RawSend(Encode(kind, fields), chatType, target)
end

function comm.Status()
    Refill(GetTime())
    return {
        tokens = math.floor(tokens),
        max = BUCKET_MAX,
        queued = #queue,
        oldest = queue[1] and math.floor(GetTime() - queue[1].queuedAt) or 0,
        paused = GetTime() < pausedUntil,
        registered = comm.registered,
    }
end

local handlers = {}
-- When each player was last whispered, so the game's "no player named" line
-- for one of ours can be kept out of chat.
comm.whispered = {}
-- When each guildmate was last heard from, so a stale roster can't drop someone mid-game.
comm.heard = {}

function comm.HeardRecently(name, seconds)
    local at = name and comm.heard[name:lower()]
    return at ~= nil and GetTime() - at < seconds
end

function comm.On(kind, handler)
    handlers[kind] = handler
end

local listener = CreateFrame("Frame")
listener:RegisterEvent("CHAT_MSG_ADDON")
listener:RegisterEvent("CHAT_MSG_ADDON_LOGGED")
listener:SetScript("OnEvent", function(_, _, prefix, text, channel, sender)
    if IsSecret(prefix) or IsSecret(text) or IsSecret(sender) then
        return
    end
    if prefix ~= comm.PREFIX or type(text) ~= "string" then
        return
    end
    sender = ns.CleanName(sender)
    if not sender or ns.IsMe(sender) then
        return
    end
    local parts = Split(text)
    local protocol, kind = tonumber(parts[1]), parts[2]
    if not protocol or not kind then
        return
    end
    -- Presence still works across versions, so players can be told to update.
    if protocol ~= comm.PROTOCOL and kind ~= "HELLO" and kind ~= "HERE" then
        comm.Log("Ignored " .. kind .. " from " .. sender .. " (protocol " .. protocol .. ")")
        return
    end
    if comm.Allow and not comm.Allow(sender, kind, channel) then
        comm.Log("Ignored " .. kind .. " from " .. sender .. ": not at a table with you")
        return
    end
    comm.heard[sender:lower()] = GetTime()
    if comm.Heard then
        comm.Heard(sender, channel, kind)
    end
    local handler = handlers[kind]
    if handler then
        local ok, err = pcall(handler, sender, channel, protocol, select(3, unpack(parts)))
        if not ok then
            comm.Failed(kind, sender, err)
        end
    end
end)

-- A message that trips an error is logged and reported once, and the next one still gets through.
comm.errors = {}

function comm.Failed(kind, sender, err)
    local line = kind .. " from " .. sender .. ": " .. tostring(err)
    table.insert(comm.errors, 1, line)
    comm.errors[6] = nil
    comm.Log("Error handling " .. line)
    if not comm.reported then
        comm.reported = true
        if ns.Print then
            ns.Print("Something went wrong handling a message. /mgg debug report has the details.")
        end
    end
    geterrorhandler()(err)
end

do
    local ok, result = pcall(C_ChatInfo.RegisterAddonMessagePrefix, comm.PREFIX)
    comm.registered = ok and (result == true or result == 0 or result == nil)
end
