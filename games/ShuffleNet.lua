local _, ns = ...
local shuffle = ns.games.shuffleboard

-- At a guild table, a throw left for a minute and a half gets Jester's throw from your own addon.
shuffle.TurnClock = ns.cardnet.Clock(shuffle, function(state)
    return state.turn ~= nil
end, 90)
