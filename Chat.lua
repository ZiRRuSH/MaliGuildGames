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
    return ok and ignored or false
end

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
    local kind, fields = "CHAT", {}
    if scope == "table" then
        local id = CurrentTable()
        if not id then
            return false
        end
        kind, fields = "TCHAT", { id }
    end
    comm.Send(kind, "GUILD", nil, fields, function(code)
        if code ~= 0 then
            Notice(scope, "Your message didn't go out (" .. comm.ResultName(code) .. ").")
        end
    end, { logged = true, tail = text, low = true })
    Say(scope, ns.player, text)
    return true
end

local function Join(...)
    return table.concat({ ... }, ":")
end

comm.On("CHAT", function(sender, channel, _, ...)
    if channel ~= "GUILD" or Ignored(sender) then
        return
    end
    local text = Clean(Join(...))
    if text ~= "" then
        Say("lobby", sender, text)
    end
end)

comm.On("TCHAT", function(sender, channel, _, id, ...)
    if channel ~= "GUILD" or Ignored(sender) or id ~= CurrentTable() then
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
