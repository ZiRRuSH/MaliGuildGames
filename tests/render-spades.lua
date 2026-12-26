-- The board renderer, set up for Spades: plays a practice table to a moment
-- and dumps the whole game window.
-- texlua tests/render-spades.lua <addon dir> <out file> <deck> <moment> [seed] [width] [height]
-- <deck> picks that deck's room, which brings its own table and deck.
-- Moments: bid (your bid), play (your turn, mid-hand), trick (a finished trick),
-- scored (just after a hand). SPADES_MODE=partners, SPADES_RULES="jokers=1,blind=1".
-- CHAT=1 shows sample chat lines.
local source = io.open(arg[1] .. "/tests/render-board.lua"):read("a")
local first = source:find("local a = Client%(\"Mali Gnosis\"%)")
local last = source:find("\nlocal rects = {}")
local setup = [==[
local a = Client("Mali Gnosis")
a:Login()
Run(3)
math.randomseed(SEED)
if DECK ~= "default" then a.ns.SetGameOption("spades", "room", a.ns.cards.Deck(DECK).room) end
local mode = os.getenv("SPADES_MODE") or "solo"
a.ns.tables.CreatePractice("spades", "normal", mode, a.ns.TableRules("spades", os.getenv("SPADES_RULES") or ""))
Run(1)
local S = a.ns.games.spades
local window = a.env.MaliGuildGamesGamespades
local board = window.board
for _ = 1, 3000 do
    local match = a.ns.match.Current()
    local state = match.state
    if match.result then break end
    local mine = state.turn == 1 and (state.phase == "bid" or state.phase == "play")
    if STOP == "bid" and mine and state.phase == "bid" and state.hand >= 1 then break end
    if STOP == "play" and mine and state.phase == "play" and #S.Plays(state) >= 14 and #S.Trick(state) >= 2 then break end
    if STOP == "trick" and state.phase == "play" and #S.Plays(state) >= 20 and #S.Trick(state) == 0 then break end
    if STOP == "scored" and state.phase == "deal" and state.last then Run(2) break end
    if mine then
        local move = S.Choose(state, 1, "normal")
        if move then a.ns.match.Play(move) end
    end
    Run(0.3)
end
if os.getenv("CHAT") == "1" then
    for _, line in ipairs({ "|cffc79c6eIthras|r: who bid nil, be honest", "|cff9482c9Mali|r: me. pray for me",
        "|cffabd473Jester|r: Good luck.", "|cfffff569Cara|r: spades broken already lol" }) do
        window.chat:AddMessage(line)
    end
end
window:SetSize(tonumber(WIDTH), tonumber(HEIGHT))
window.grip.scripts.OnMouseUp(window.grip)
Run(0.1)
local H = S
RENDER_ROOT = window
]==]
source = source:sub(1, first - 1) .. setup .. source:sub(last)
source = source:gsub("local addon, outPath, deck, felt, stop, seed, bots = arg%[1%], arg%[2%], arg%[3%], arg%[4%], arg%[5%], tonumber%(arg%[6%] or \"7\"%), tonumber%(arg%[7%] or \"5\"%)",
    "local addon, outPath, deck, felt, stop, seed, bots = arg[1], arg[2], arg[3], \"x\", arg[4], tonumber(arg[5] or \"7\"), 0\nlocal WIDTH_ARG, HEIGHT_ARG = arg[6] or \"830\", arg[7] or \"840\"")
source = source:gsub("%:gsub%(\"OUT\"", ":gsub(\"WIDTH\", WIDTH_ARG):gsub(\"HEIGHT\", HEIGHT_ARG):gsub(\"OUT\"")
local chunk, err = load(source, "render-spades")
if not chunk then error(err) end
chunk()
