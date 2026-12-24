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

-- Games with more than one way to play list modes: { { key, label } ... }.
-- The host picks one per table and it travels with the table.
function ns.GameMode(gameId, mode)
    local game = ns.games[gameId]
    if not game or not game.modes then
        return nil
    end
    for _, entry in ipairs(game.modes) do
        if entry[1] == mode then
            return mode, entry[2]
        end
    end
    for _, entry in ipairs(game.modes) do
        if entry[1] == game.defaultMode then
            return entry[1], entry[2]
        end
    end
    return game.modes[1][1], game.modes[1][2]
end

function ns.KnowsMode(gameId, mode)
    local game = ns.games[gameId]
    if not game or not game.modes then
        return mode == nil
    end
    for _, entry in ipairs(game.modes) do
        if entry[1] == mode then return true end
    end
    return false
end

-- "Darts · Cricket", or just the game's name when it has no modes.
function ns.GameLabel(gameId, mode)
    local game = ns.games[gameId]
    if not game then
        return gameId
    end
    local _, label = ns.GameMode(gameId, mode)
    return label and (game.name .. " \194\183 " .. label) or game.name
end

-- Table rules the host sets for everyone (aim speed, a round limit...):
-- { { key, label, default, choices = { { value, label } ... } } }, or no choices
-- for an on/off rule. They travel with the table as "key=value" pairs, only
-- the ones that differ from the default, and reach the game's New.
local function Rule(game, key)
    for _, rule in ipairs(game and game.tableRules or {}) do
        if rule.key == key then return rule end
    end
end

local function Valid(rule, value)
    if rule.choices then
        for _, choice in ipairs(rule.choices) do
            if choice[1] == value then return true end
        end
        return false
    end
    return value == true or value == false
end

function ns.TableRules(gameId, text)
    local game = ns.games[gameId]
    local rules = {}
    for _, rule in ipairs(game and game.tableRules or {}) do
        rules[rule.key] = rule.default
    end
    for key, value in tostring(text or ""):gmatch("(%w+)=(%w+)") do
        local rule = Rule(game, key)
        if rule then
            if not rule.choices then value = value == "1" end
            if Valid(rule, value) then rules[key] = value end
        end
    end
    return rules
end

function ns.EncodeTableRules(gameId, rules)
    local game = ns.games[gameId]
    local parts = {}
    for _, rule in ipairs(game and game.tableRules or {}) do
        local value = rules and rules[rule.key]
        if value ~= nil and value ~= rule.default and Valid(rule, value) then
            parts[#parts + 1] = rule.key .. "=" .. (rule.choices and value or (value and "1" or "0"))
        end
    end
    return table.concat(parts, ",")
end

-- Whether a table rule means anything in a mode (a 9-ball rule at an 8-ball table doesn't).
function ns.RuleApplies(rule, mode)
    return not rule.modes or not mode or rule.modes[mode] == true
end

-- The rules that differ from the default, for the table and game windows: "Aim: Easy · No round limit".
function ns.TableRulesLabel(gameId, text, mode)
    local game = ns.games[gameId]
    local rules = ns.TableRules(gameId, text)
    local parts = {}
    for _, rule in ipairs(game and game.tableRules or {}) do
        local value = rules[rule.key]
        local covered = rule.impliedBy and rules[rule.impliedBy]
        if value ~= rule.default and ns.RuleApplies(rule, mode) and not covered then
            if rule.choices then
                for _, choice in ipairs(rule.choices) do
                    if choice[1] == value then parts[#parts + 1] = rule.short .. ": " .. choice[2] end
                end
            else
                parts[#parts + 1] = value and rule.on or rule.off
            end
        end
    end
    return #parts > 0 and table.concat(parts, " \194\183 ") or nil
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
