local _, ns = ...

-- The dealer's side of private cards, for any card game: a shuffled deck and
-- a salt per seat, kept on the dealer's own character, and a lock that ties a
-- seat's cards to its salt. Whatever a player later shows or plays can be
-- checked against the lock in the public deal.
local dealer = {}
ns.dealer = dealer

local SALT = 8
local CHARS = "abcdefghijklmnopqrstuvwxyz0123456789"
local KEEP = 2 * 24 * 3600
dealer.SALT = SALT

function dealer.Lock(cards, salt, key)
    local text = cards .. ":" .. salt .. ":" .. key
    local a, b = 7, 11
    for i = 1, #text do
        local c = text:byte(i)
        a = (a * 131 + c) % 16777213
        b = (b * 257 + c * 7 + i) % 16777199
    end
    return string.format("%06x%06x", a, b)
end

function dealer.Salts(count)
    local out = {}
    for i = 1, count * SALT do
        local c = math.random(#CHARS)
        out[i] = CHARS:sub(c, c)
    end
    return table.concat(out)
end

function dealer.Shuffled(deck)
    deck = { unpack(deck) }
    for i = #deck, 2, -1 do
        local j = math.random(i)
        deck[i], deck[j] = deck[j], deck[i]
    end
    return table.concat(deck)
end

-- Kept on the character, so a /reload finds the same deck and the same cards.
-- Anything older than two days goes.
function dealer.Store(name)
    ns.charDB = ns.charDB or {}
    ns.charDB[name] = ns.charDB[name] or {}
    return ns.charDB[name]
end

function dealer.Keep(store, key, entry)
    local now = time and time() or 0
    for k, old in pairs(store) do
        if now - (old.at or 0) > KEEP then store[k] = nil end
    end
    entry.at = now
    store[key] = entry
    return entry
end

-- The dealer's deck for one hand, made the first time it's asked for.
function dealer.Deck(name, key, make)
    local store = dealer.Store(name)
    return store[key] or dealer.Keep(store, key, make())
end
