local _, ns = ...
local comm, T = ns.comm, ns.tables

local chat = {}
ns.chat = chat

chat.MAX_BYTES = 200
local HISTORY = 200

local history = { lobby = {}, table = {} }
local tableId

function chat.Lines(scope)
    return history[scope]
end

-- Keeps literal pipes but drops anything that would act as a UI escape code.
local function Clean(text)
    text = tostring(text or ""):gsub("%c", " ")
    text = text:gsub("||", "\1"):gsub("|", ""):gsub("\1", "||")
    text = text:match("^%s*(.-)%s*$")
    if #text > chat.MAX_BYTES then
        text = text:sub(1, chat.MAX_BYTES):gsub("[\192-\255][\128-\191]*$", "")
    end
    return text
end

local function Ignored(name)
    if not (C_FriendList and C_FriendList.IsIgnored) then
        return false
    end
    local ok, ignored = pcall(C_FriendList.IsIgnored, name)
    if not ok or ns.IsSecret(ignored) then return false end
    return ignored and true or false
end

chat.Ignored = Ignored

local function ColorName(name)
    local r, g, b = ns.ClassColor(name)
    return string.format("|cff%02x%02x%02x%s|r", math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5),
        math.floor(b * 255 + 0.5), name)
end

local function Add(scope, line)
    local lines = history[scope]
    lines[#lines + 1] = line
    if #lines > HISTORY then
        table.remove(lines, 1)
    end
    ns.Notify("CHAT", scope, line)
end

local function Say(scope, name, text)
    Add(scope, ColorName(name) .. ": " .. text)
end

local function Notice(scope, text)
    Add(scope, "|cff9d9d9d" .. text .. "|r")
end

function chat.Notice(scope, text)
    Notice(scope, text)
end

local function CurrentTable()
    local t = T.Where(ns.player)
    return t and t.id
end

function chat.Send(scope, text)
    text = Clean(text)
    if text == "" or not ns.CanMessage() then
        return false
    end
    local function Sent(code)
        if code ~= 0 then
            Notice(scope, "Your message didn't go out (" .. comm.ResultName(code) .. ").")
        end
    end
    local options = { logged = true, tail = text, low = true }
    if scope == "table" then
        local t = T.Where(ns.player)
        if not t then
            return false
        end
        ns.net.ToTable(t, "TCHAT", { t.id, ns.net.NewId() }, Sent, options)
    else
        ns.net.ToGuild("CHAT", { ns.net.NewId() }, Sent, options)
    end
    Say(scope, ns.player, text)
    return true
end

local function Join(...)
    return table.concat({ ... }, ":")
end

comm.On("CHAT", function(sender, _, _, messageId, ...)
    if Ignored(sender) or not ns.net.FirstTime(sender, "c" .. tostring(messageId)) then
        return
    end
    local text = Clean(Join(...))
    if text ~= "" then
        Say("lobby", sender, text)
        ns.Notify("LOBBYCHAT", sender, ColorName(sender) .. ": " .. text)
    end
end)

comm.On("TCHAT", function(sender, _, _, id, messageId, ...)
    if Ignored(sender) or id ~= CurrentTable() or not ns.net.FirstTime(sender, "t" .. tostring(messageId)) then
        return
    end
    local text = Clean(Join(...))
    if text ~= "" then
        Say("table", sender, text)
    end
end)

-- Table chat belongs to one sitting; it starts fresh at each new table.
ns.Listen("TABLES", function()
    local id = CurrentTable()
    if id ~= tableId then
        tableId = id
        wipe(history.table)
        ns.Notify("CHAT", "table")
    end
end)
