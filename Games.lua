local _, ns = ...

ns.games = {}
ns.gameOrder = {}

-- A game is a set of pure rule functions plus a Board builder; the match
-- layer handles turns, syncing and saving for every game the same way.
function ns.RegisterGame(id, game)
    game.id = id
    game.version = game.version or 1
    game.options = game.options or {}
    ns.games[id] = game
    ns.gameOrder[#ns.gameOrder + 1] = id
end

-- Personal display options a game declares (hints, piece style...). They are
-- saved account-wide per game and never sent to anyone.
function ns.GameOption(gameId, key)
    local saved = ns.db and ns.db.gameOptions and ns.db.gameOptions[gameId]
    if saved and saved[key] ~= nil then
        return saved[key]
    end
    for _, option in ipairs(ns.games[gameId] and ns.games[gameId].options or {}) do
        if option.key == key then
            return option.default
        end
    end
end

function ns.SetGameOption(gameId, key, value)
    ns.db.gameOptions = ns.db.gameOptions or {}
    ns.db.gameOptions[gameId] = ns.db.gameOptions[gameId] or {}
    ns.db.gameOptions[gameId][key] = value
    ns.Notify("MATCH", ns.match and ns.match.Current())
end
