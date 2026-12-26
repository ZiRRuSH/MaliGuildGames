local _, ns = ...
local pool = ns.games.billiards

-- At a guild table, a turn left for a minute and a half gets Jester's shot from your own addon.
pool.TurnClock = ns.cardnet.Clock(pool, function(state)
    return state.turn ~= nil
end, 90)
