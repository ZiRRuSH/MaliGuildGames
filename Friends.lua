local _, ns = ...
local comm = ns.comm

-- Friends are your WoW friends list. You see each other's open tables,
-- guild or no guild. The game says who's online; the addon remembers which
-- friends it has seen with the addon, for the "Offline friends" list.
local friends = {}
ns.friends = friends

local HELLO_EVERY = 300
local REREAD = { 15, 45, 120 }
local REMEMBER = 40

local wow = {}
local fullNames = {}
local hidden = 0

-- In case the friends list gives only a first name, as UnitName does for us,
-- a friend's entry also answers to their full name, and takes it once they've
-- said hello with it.
local function Entry(name)
    if not name then return nil end
    local entry = wow[name:lower()]
    if entry then return entry end
    local first = name:match("^(%S+)%s")
    entry = first and wow[first:lower()]
    if entry and not entry.listed:find(" ", 1, true) then return entry end
end

local function LearnFullNames()
    for name in pairs(ns.peers) do
        local first = name:match("^(%S+)%s")
        local entry = first and wow[first:lower()]
        if entry and not entry.listed:find(" ", 1, true) and not ns.ConjuredAs(name) then
            fullNames[first:lower()] = name
        end
    end
    for key, full in pairs(fullNames) do
        if wow[key] then wow[key].name = full end
    end
end

local function Known()
    if ns.db then
        ns.db.knownFriends = ns.db.knownFriends or {}
        return ns.db.knownFriends
    end
    return {}
end

-- Players you've sat down with outside your guild, by full name, newest first: they
-- get a hello at login whether or not the friends list knows them.
local function Remembered()
    if not ns.db then return {} end
    ns.db.playedWith = ns.db.playedWith or {}
    return ns.db.playedWith
end

function friends.Remember(name)
    name = ns.CleanName(name)
    if not name or ns.IsMe(name) or ns.ConjuredAs(name) or not name:find(" ", 1, true) then return end
    local list = Remembered()
    for i = #list, 1, -1 do
        if list[i]:lower() == name:lower() then table.remove(list, i) end
    end
    table.insert(list, 1, name)
    while #list > REMEMBER do table.remove(list) end
end

local function ReadList()
    wipe(wow)
    hidden = 0
    local api = C_FriendList
    if not api or not api.GetNumFriends then
        return
    end
    for i = 1, api.GetNumFriends() or 0 do
        local info = api.GetFriendInfoByIndex(i)
        if info and ns.IsSecret(info.name) then hidden = hidden + 1 end
        local name = info and not ns.IsSecret(info.name) and ns.CleanName(info.name)
        if name then
            local online = info.connected
            if ns.IsSecret(online) then online = true end
            wow[name:lower()] = { name = name, listed = name, online = online and true or false }
        end
    end
    LearnFullNames()
end

local function PlayedWith(name)
    if not name then return false end
    for _, known in ipairs(Remembered()) do
        if known:lower() == name:lower() then return true end
    end
    return false
end

local function Around(name)
    return ns.net.Reachable(name, HELLO_EVERY * 2 + 60)
end

-- On your WoW friends list.
function friends.OnList(name)
    return Entry(name) ~= nil
end

-- A friend, or someone you've played with: you see each other's tables.
function friends.Is(name)
    local fake = ns.ConjuredAs(name)
    if fake then
        return fake ~= "guild"
    end
    return Entry(name) ~= nil or PlayedWith(name)
end

function friends.IsOnline(name)
    local fake = ns.ConjuredAs(name)
    if fake then
        return fake ~= "offline"
    end
    local entry = Entry(name)
    if entry then return entry.online end
    return PlayedWith(name) and Around(name)
end

-- Friends online now, with or without the addon.
function friends.Online()
    local list = {}
    local seen = {}
    for _, entry in pairs(wow) do
        if entry.online and not ns.IsMe(entry.name) then
            list[#list + 1] = entry.name
            seen[entry.name:lower()] = true
        end
    end
    for _, name in ipairs(Remembered()) do
        if not seen[name:lower()] and not Entry(name) and Around(name) then list[#list + 1] = name end
    end
    table.sort(list, function(a, b) return a:lower() < b:lower() end)
    return list
end

-- Friends who aren't on, of those seen with the addon before.
function friends.Offline()
    local list = {}
    local known = Known()
    for key, entry in pairs(wow) do
        if not entry.online and known[key] then list[#list + 1] = entry.name end
    end
    for name in pairs(ns.peers) do
        if ns.ConjuredAs(name) == "offline" then list[#list + 1] = name end
    end
    table.sort(list, function(a, b) return a:lower() < b:lower() end)
    return list
end

local function Hello(name)
    if not ns.IsMe(name) and not ns.net.GuildReaches(name) then
        ns.HelloTo(name)
    end
end

function friends.SayHello()
    if ns.IsTrial() then
        return
    end
    for _, entry in pairs(wow) do
        if entry.online then Hello(entry.name) end
    end
    for _, name in ipairs(Remembered()) do
        if not ns.net.Reachable(name, HELLO_EVERY * 2) then Hello(name) end
    end
end

local function Tick()
    friends.SayHello()
    C_Timer.After(HELLO_EVERY, Tick)
end

-- A WoW friend who comes online gets a hello; one who goes offline leaves your tables.
local function Update()
    local before = {}
    for key, entry in pairs(wow) do before[key] = entry.online end
    ReadList()
    for key, entry in pairs(wow) do
        if entry.online and not before[key] then
            Hello(entry.name)
        elseif not entry.online and before[key] then
            ns.Notify("GONE", entry.name)
        end
    end
    ns.Notify("FRIENDS")
end

local events = CreateFrame("Frame")
events:RegisterEvent("FRIENDLIST_UPDATE")
events:SetScript("OnEvent", Update)

-- A friend heard with the addon is remembered, so they're listed while away.
ns.Listen("PEERS", function()
    LearnFullNames()
    local known = Known()
    for key, entry in pairs(wow) do
        if not known[key] and ns.peers[entry.name] and not ns.ConjuredAs(entry.name) then known[key] = true end
    end
end)

-- Everyone at a table when its game starts is remembered.
ns.Listen("START", function(t)
    for _, name in ipairs(t and t.seats or {}) do
        if name and not ns.tables.IsBot(name) and not ns.net.GuildReaches(name) then friends.Remember(name) end
    end
end)

-- The list can still be loading at login, so it's read again a few times after.
ns.Listen("LOGIN", function()
    if C_FriendList and C_FriendList.ShowFriends then
        C_FriendList.ShowFriends()
    end
    ReadList()
    C_Timer.After(6, Tick)
    for _, delay in ipairs(REREAD) do
        C_Timer.After(delay, function()
            if C_FriendList and C_FriendList.ShowFriends then C_FriendList.ShowFriends() end
            Update()
        end)
    end
end)

-- /mgg debug friends: what the friends list gives the addon, and who has answered.
local function Ago(name)
    local at = ns.comm.heard[name:lower()]
    if not at then return "no answer yet" end
    local s = math.floor(GetTime() - at)
    return "answered " .. (s < 60 and (s .. "s") or (math.floor(s / 60) .. "m")) .. " ago"
end

ns.debugCommands.friends = function()
    local Print = ns.Print
    if not C_FriendList or not C_FriendList.GetNumFriends then
        Print("The game gives no friends list to addons.")
    else
        local total, online = 0, 0
        for _, entry in pairs(wow) do
            total = total + 1
            if entry.online then online = online + 1 end
        end
        Print(("Friends list: %d (%d online)%s"):format(total, online, hidden > 0 and (", " .. hidden .. " hidden") or ""))
        local shown = 0
        for _, entry in pairs(wow) do
            if entry.online and shown < 8 then
                shown = shown + 1
                local name = entry.listed ~= entry.name and (entry.listed .. " = " .. entry.name) or entry.name
                Print("  " .. name .. ": " .. Ago(entry.name))
            end
        end
    end
    local list = Remembered()
    if #list > 0 then
        local names = {}
        for i = 1, math.min(5, #list) do names[i] = list[i] .. " (" .. Ago(list[i]) .. ")" end
        Print("Played with: " .. table.concat(names, ", ") .. (#list > 5 and (" and " .. (#list - 5) .. " more") or ""))
    end
end
