local _, ns = ...

-- Word of what happens in the lobby while its window is closed: a line in
-- the main chat window, a gold minimap button and, if wanted, a soft sound.

local notices = {}
ns.notices = notices

local QUIET_AFTER_LOGIN = 30
local SOUND_GAP = 30
local TAG = "|cffb898ee"
local DEFAULTS = { chat = true, tables = true, glow = true, sound = false }

local unread = false
local loginAt
local soundAt
local announced = {}

function notices.On(key)
    local saved = ns.charDB and ns.charDB.notices
    local value = saved and saved[key]
    if value == nil then
        return DEFAULTS[key]
    end
    return value
end

function notices.Set(key, on)
    ns.charDB.notices = ns.charDB.notices or {}
    ns.charDB.notices[key] = on and true or false
    ns.Notify("NOTICES")
end

function notices.Unread()
    return unread and notices.On("glow")
end

local function LobbyOpen()
    return ns.lobbyWindow ~= nil and ns.lobbyWindow:IsShown()
end

local function Chime()
    if not notices.On("sound") then
        return
    end
    local now = GetTime()
    if soundAt and now - soundAt < SOUND_GAP then
        return
    end
    soundAt = now
    ns.NoticeSound()
end

local function Article(word)
    return word:match("^[AEIOUaeiou]") and "an" or "a"
end

ns.Listen("LOGIN", function()
    loginAt = GetTime()
end)

ns.Listen("LOBBYCHAT", function(sender, line)
    if ns.IsMe(sender) or LobbyOpen() then
        return
    end
    if notices.On("chat") then
        print(TAG .. "Tavern Lobby >|r " .. line)
    end
    if not unread then
        unread = true
        ns.Notify("NOTICES")
    end
    Chime()
end)

ns.Listen("TABLEOPENED", function(t)
    if not t or announced[t.id] or t.practice or not t.open or t.state ~= "open" then
        return
    end
    announced[t.id] = true
    if not loginAt or GetTime() - loginAt < QUIET_AFTER_LOGIN then
        return
    end
    if ns.IsMe(t.host) or ns.chat.Ignored(t.host) or LobbyOpen() or ns.tables.SeatOf(t, ns.player) then
        return
    end
    if notices.On("tables") then
        local info = ns.games[t.game]
        local game = info and info.name or t.gameName or t.game
        local _, mode = ns.GameMode(t.game, t.mode)
        print(TAG .. "Tavern >|r " .. ns.FirstName(t.host) .. " opened " .. Article(game) .. " " .. game .. " table"
            .. (mode and (" (" .. mode .. ")") or "") .. ".")
    end
    Chime()
end)

function notices.Seen()
    if unread then
        unread = false
        ns.Notify("NOTICES")
    end
end
