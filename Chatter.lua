local _, ns = ...
local T = ns.tables

-- Jester chatter: at a practice table the Jesters talk now and then, in the
-- table's own chat and nowhere else. A remark on a big moment, a grumble when
-- they lose, a nudge when you've been thinking a while, and every so often a
-- line about what one of them is up to. Never a stream: the table keeps a
-- pause between lines, and every line in a pool comes round once before any
-- comes round again.
local chatter = {}
ns.chatter = chatter

local PAUSE, JITTER, BIG_GAP = 30, 12, 6
local CHANCE = { [0] = 0.12, 0.35, 0.65, 0.95 }
local REPLY, THOUGHT, IDLE_THOUGHT = 0.3, 0.2, 0.35
local THINK = 25
local POOLS = {
    good = { mine = "good", yours = "praise", theirs = "other" },
    bad = { mine = "oops", yours = "tease", theirs = "jab" },
}

local quietUntil, lastLine = {}, {}
local bags, drawn = {}, {}
local seed

-- Its own dice, so talk never uses up the random numbers a game shares.
local function Random(n)
    seed = seed or math.max(1, math.floor(GetTime() * 1000) % 2147483647)
    seed = (seed * 16807) % 2147483647
    local r = seed / 2147483647
    return n and math.min(n, math.floor(r * n) + 1) or r
end

-- A shuffled bag per pool: each line once, then a fresh shuffle that never
-- starts with the line just said.
function chatter.Draw(key, pool)
    if not pool or #pool == 0 then return nil end
    local bag = bags[key]
    if not bag or #bag == 0 then
        bag = {}
        for i = 1, #pool do bag[i] = i end
        for i = #bag, 2, -1 do
            local j = Random(i)
            bag[i], bag[j] = bag[j], bag[i]
        end
        if #bag > 1 and bag[#bag] == drawn[key] then bag[1], bag[#bag] = bag[#bag], bag[1] end
        bags[key] = bag
    end
    local index = table.remove(bag)
    drawn[key] = index
    return pool[index]
end
local Draw = chatter.Draw

local function Person(name)
    local people = ns.chatterLines.people
    return people[name] or people.Jester
end

local function Fill(text, me, name)
    return (text:gsub("{(%a+)}", { me = me, name = name or "", you = ns.FirstName(ns.player) }))
end

local function Here(t)
    local here = T.Where(ns.player)
    if here and t and here.id == t.id and here.practice and ns.GameOption(here.game, "chatter") then
        return here
    end
end

local function Jesters(t)
    local list = {}
    for seat = 1, #t.seats do
        if T.IsBot(t.seats[seat]) then list[#list + 1] = T.BotName(t, seat) end
    end
    return list
end

local function Others(names, but, also)
    local list = {}
    for _, name in ipairs(names) do
        if name ~= but and name ~= also then list[#list + 1] = name end
    end
    return list
end

-- Each Jester talks in the colour of their own nameplate.
local function Color(t, who)
    for seat = 1, #t.seats do
        if T.IsBot(t.seats[seat]) and T.BotName(t, seat) == who then return ns.tablekit.SeatColor(t, seat) end
    end
end

local function Post(t, who, text, thought, delay)
    C_Timer.After(delay, function()
        if not Here(t) then return end
        if thought then
            ns.chat.Notice("table", text)
        else
            ns.chat.Pretend("table", who, text, Color(t, who))
        end
    end)
end

local function Hush(t, delay)
    local now = GetTime()
    lastLine[t.id] = now + delay
    quietUntil[t.id] = now + delay + PAUSE + (Random() * 2 - 1) * JITTER
end

-- A line, and now and then another Jester answering it.
local function Speak(t, jesters, who, text, delay)
    Post(t, who, text, false, delay)
    Hush(t, delay)
    local others = Others(jesters, who)
    if #others == 0 or Random() > REPLY then return end
    local answer = others[Random(#others)]
    local line = Draw(answer .. ":reply", Person(answer).reply)
    if line then Post(t, answer, Fill(line, answer, who), false, delay + 2.5 + Random() * 1.5) end
end

-- A thought is grey, with the Jester's name in their colour.
local function Think(t, who, delay)
    local line = Draw(who .. ":thought", Person(who).thought)
    if not line then return end
    Post(t, who, Fill(line, ns.chat.ColorName(who, Color(t, who)) .. "|cff9d9d9d"), true, delay)
    Hush(t, delay)
end
chatter.Think = Think

local function Say(t, jesters, who, pool, about, delay)
    local line = Draw(who .. ":" .. pool, Person(who)[pool])
    if line then Speak(t, jesters, who, Fill(line, who, about), delay) end
end

-- Whether the table is ready for a line: a big moment can break the pause,
-- anything else waits it out, and smaller moments are let by less often.
local function Ready(t, size)
    if not Here(t) then return nil end
    local jesters = Jesters(t)
    if #jesters == 0 then return nil end
    local now = GetTime()
    if size < 3 and now < (quietUntil[t.id] or 0) then return nil end
    if lastLine[t.id] and now < lastLine[t.id] + BIG_GAP then return nil end
    if Random() > CHANCE[math.min(size, 3)] then return nil end
    return jesters
end

-- A game's own moment: kind names its lines in ns.chatterLines.moments, seat is
-- who it happened to, size how big it is (0 to 3).
function chatter.Moment(t, kind, seat, size)
    size = size or 1
    local jesters = Ready(t, size)
    local subject = jesters and seat and t.seats[seat]
    if not subject then return end
    local bot = T.IsBot(subject) and T.BotName(t, seat) or nil
    local who, side
    if bot then
        local others = Others(jesters, bot)
        if #others > 0 and Random() < 0.45 then
            who, side = others[Random(#others)], "theirs"
        else
            who, side = bot, "mine"
        end
    elseif ns.IsMe(subject) then
        who, side = jesters[Random(#jesters)], "yours"
    else
        return
    end
    local delay = 0.9 + Random() * 0.6
    if size < 2 and Random() < THOUGHT then return Think(t, who, delay) end
    local moment = ns.chatterLines.moments[kind]
    local line = moment and moment[side] and Random() < 0.6 and Draw(kind .. ":" .. side, moment[side])
    if not line then
        local pool = POOLS[moment and moment.bad and "bad" or "good"][side]
        line = Draw(who .. ":" .. pool, Person(who)[pool])
    end
    if line then Speak(t, jesters, who, Fill(line, who, bot or ns.FirstName(subject)), delay) end
end

-- A game starting, ending, or just moving along.
local function Start(t)
    local jesters = Ready(t, 3)
    if jesters then Say(t, jesters, jesters[Random(#jesters)], "start", nil, 0) end
end

local function Ambient(t)
    local jesters = Ready(t, 0)
    if not jesters then return end
    local who = jesters[Random(#jesters)]
    if Random() < IDLE_THOUGHT then return Think(t, who, 1) end
    Say(t, jesters, who, "idle", nil, 1)
end

local function Ended(t, result)
    if result.abandoned or result.resigned then return end
    local jesters = Ready(t, 3)
    if not jesters then return end
    local function Bot(seat)
        local name = seat and t.seats[seat]
        return name and T.IsBot(name) and T.BotName(t, seat) or nil
    end
    local function Mine(seat)
        local name = seat and t.seats[seat]
        return name and ns.IsMe(name)
    end
    local winner, with, delay = result.winner, result.with, 1.6
    if not winner then
        return Say(t, jesters, jesters[Random(#jesters)], "draw", nil, delay)
    end
    if Mine(winner) or Mine(with) then
        local partner = Bot(Mine(winner) and with or winner)
        if partner then return Say(t, jesters, partner, "teamwin", nil, delay) end
        return Say(t, jesters, jesters[Random(#jesters)], "youwin", nil, delay)
    end
    local champ = Bot(winner)
    if not champ then return end
    local others = Others(jesters, champ, Bot(with))
    if #others > 0 and Random() < 0.4 then
        return Say(t, jesters, others[Random(#others)], "otherwin", champ, delay)
    end
    Say(t, jesters, champ, "win", nil, delay)
end

local seen = {}

ns.Listen("MATCH", function()
    local match = ns.match.Current()
    local t = match and T.Get(match.tableId)
    if not t or not t.practice then return end
    local mark = seen[t.id]
    if not mark or mark.game ~= match.gameNumber then
        seen[t.id] = { game = match.gameNumber, seq = match.seq, ended = match.result ~= nil, calm = GetTime() + 4 }
        -- A moment's wait, for the seats to settle and the hellos to be said.
        if not match.result and match.seq <= 1 then C_Timer.After(2, function() Start(t) end) end
        return
    end
    if match.result and not mark.ended then
        mark.ended = true
        Ended(t, match.result)
    elseif match.seq > mark.seq and not match.result and GetTime() > mark.calm then
        Ambient(t)
    end
    mark.seq = match.seq
end)

-- A long think on your own turn gets a nudge, once a turn.
local clock = CreateFrame("Frame")
local waited, turn, since, nudged = 0, nil, 0, nil
clock:SetScript("OnUpdate", function(_, elapsed)
    waited = waited + elapsed
    if waited < 1 then return end
    waited = 0
    local match = ns.match.Current()
    local t = match and T.Get(match.tableId)
    if not t or not t.practice or not ns.match.MyMove() then
        turn = nil
        return
    end
    local key = t.id .. ":" .. match.gameNumber .. ":" .. match.seq
    if key ~= turn then
        turn, since = key, GetTime()
    elseif nudged ~= key and GetTime() - since >= THINK then
        local jesters = Ready(t, 2)
        if jesters then
            nudged = key
            Say(t, jesters, jesters[Random(#jesters)], "think", nil, 0)
        end
    end
end)
clock:Hide()

ns.Listen("TABLES", function()
    local t = T.Where(ns.player)
    clock:SetShown(t ~= nil and t.practice and true or false)
end)
