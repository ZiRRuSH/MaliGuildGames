local _, ns = ...
local thirtyone = ns.games.thirtyone

-- 31 at a guild table: your three cards from the dealer by whisper, and each
-- card you draw from the deck the same way.
ns.cardnet.Register(thirtyone, {
    Owed = thirtyone.Owed,
    Deal = thirtyone.Deal,
    Held = thirtyone.Held,
    Receive = thirtyone.Receive,
    Stage = thirtyone.Stage,
})

thirtyone.TurnClock = ns.cardnet.Clock(thirtyone, function(state)
    return (state.phase == "turn" or state.phase == "discard") and not state.jester[state.turn]
end)
