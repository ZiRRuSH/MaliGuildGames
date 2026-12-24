local _, ns = ...
local comm = ns.comm

-- Friends are your WoW friends list. You see each other's open tables,
-- guild or no guild. The game says who's online; the addon remembers which
-- friends it has seen with the addon, for the "Offline friends" list.
local friends = {}
ns.friends = friends

local HELLO_EVERY = 300

local wow = {}
local fullNames = {}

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

local function ReadList()
    wipe(wow)
    local api = C_FriendList
    if not api or not api.GetNumFriends then
        return
    end
    for i = 1, api.GetNumFriends() or 0 do
        local info = api.GetFriendInfoByIndex(i)
        local name = info and not ns.IsSecret(info.name) and ns.CleanName(info.name)
        if name then
            local online = info.connected
            if ns.IsSecret(online) then online = true end
            wow[name:lower()] = { name = name, listed = name, online = online and true or false }
        end
    end
    LearnFullNames()
end

function friends.Is(name)
    local fake = ns.ConjuredAs(name)
    if fake then
        return fake ~= "guild"
    end
    return Entry(name) ~= nil
end

function friends.IsOnline(name)
    local fake = ns.ConjuredAs(name)
    if fake then
        return fake ~= "offline"
    end
    local entry = Entry(name)
    return entry ~= nil and entry.online
end

-- Friends online now, with or without the addon.
function friends.Online()
    local list = {}
    for _, entry in pairs(wow) do
        if entry.online and not ns.IsMe(entry.name) then list[#list + 1] = entry.name end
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
end

local function Tick()
    friends.SayHello()
    C_Timer.After(HELLO_EVERY, Tick)
end

-- A WoW friend who comes online gets a hello; one who goes offline leaves your tables.
local events = CreateFrame("Frame")
events:RegisterEvent("FRIENDLIST_UPDATE")
events:SetScript("OnEvent", function()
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
end)

-- A friend heard with the addon is remembered, so they're listed while away.
ns.Listen("PEERS", function()
    LearnFullNames()
    local known = Known()
    for key, entry in pairs(wow) do
        if not known[key] and ns.peers[entry.name] and not ns.ConjuredAs(entry.name) then known[key] = true end
    end
end)

ns.Listen("LOGIN", function()
    if C_FriendList and C_FriendList.ShowFriends then
        C_FriendList.ShowFriends()
    end
    ReadList()
    C_Timer.After(6, Tick)
end)
