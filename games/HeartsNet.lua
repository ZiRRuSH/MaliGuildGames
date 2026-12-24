local _, ns = ...
local hearts = ns.games.hearts

-- Hearts at a guild table: thirteen cards from the dealer by whisper, then the
-- three passed to you once every pass is in.
ns.cardnet.Register(hearts, {
    Owed = hearts.Owed,
    Deal = hearts.Deal,
    Held = hearts.Held,
    Receive = hearts.Receive,
    Stage = hearts.Stage,
})

hearts.TurnClock = ns.cardnet.Clock(hearts, function(state)
    return (state.phase == "pass" or state.phase == "play") and not state.jester[state.turn]
end)
