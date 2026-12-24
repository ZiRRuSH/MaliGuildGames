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

-- A name in its class colour, or in the color given (a Jester's own).
local function ColorName(name, color)
    local r, g, b
    if color then
        r, g, b = color[1], color[2], color[3]
    else
        r, g, b = ns.ClassColor(name)
    end
    return string.format("|cff%02x%02x%02x%s|r", math.floor(r * 255 + 0.5), math.floor(g * 255 + 0.5),
        math.floor(b * 255 + 0.5), name)
end
chat.ColorName = ColorName

local function Add(scope, line)
    local lines = history[scope]
    lines[#lines + 1] = line
    if #lines > HISTORY then
        table.remove(lines, 1)
    end
    ns.Notify("CHAT", scope, line)
end

local function Say(scope, name, text, color)
    Add(scope, ColorName(name, color) .. ": " .. text)
end

local function Notice(scope, text)
    Add(scope, "|cff9d9d9d" .. text .. "|r")
end

function chat.Notice(scope, text)
    Notice(scope, text)
end

-- Testing only: the people at your table chat for a while, in your own log
-- and nowhere else, to see how the chat looks once it fills and scrolls.
local FILLER = {
    "gl hf", "that was a sneaky move", "brb, grabbing a snack", "ok I see what you did there", "lol",
    "no way that just happened", "rematch after this one?", "nice",
    "I swear I had a plan three moves ago, and then the plan had other plans, and now here we are",
    "who taught you to play like that", "one more and then I really have to go turn in some quests",
}
local LONG = "Honest question for the table: does anyone actually plan these out, or are we all just playing "
    .. "the prettiest card and acting like it was the plan all along? Asking for a friend. The friend is me."

function chat.Fill(names, count, scope)
    if scope == "table" then Notice("table", names[#names] .. " joined the table.") end
    for i = 1, count do
        local text = i % 9 == 0 and LONG or FILLER[(i - 1) % #FILLER + 1]
        Say(scope, names[(i - 1) % #names + 1], text)
    end
end

-- A line from a made-up player or a Jester, in your own log and nowhere else.
function chat.Pretend(scope, name, text, color)
    Say(scope, name, text, color)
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
        -- Table chat goes only to the people at the table; at a practice table
        -- there's no one, so it stays on your screen.
        if not t.practice then
            ns.net.ToSeated(t, "TCHAT", { t.id, ns.net.NewId() }, Sent, options)
        end
    else
        ns.net.ToGuild("CHAT", { ns.net.NewId() }, Sent, options)
        if ns.PretendGuild() then ns.PretendReply() end
    end
    Say(scope, ns.player, text)
    return true
end

-- A lobby line from someone else, however it arrived.
function chat.Hear(sender, text)
    Say("lobby", sender, text)
    ns.Notify("LOBBYCHAT", sender, ColorName(sender) .. ": " .. text)
end

local function Join(...)
    return table.concat({ ... }, ":")
end

comm.On("CHAT", function(sender, channel, _, messageId, ...)
    if Ignored(sender) or (channel ~= "GUILD" and not ns.IsGuildmate(sender))
        or not ns.net.FirstTime(sender, "c" .. tostring(messageId)) then
        return
    end
    local text = Clean(Join(...))
    if text ~= "" then
        chat.Hear(sender, text)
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
