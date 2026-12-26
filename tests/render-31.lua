-- The board renderer, set up for 31: plays a practice table to a moment and
-- dumps the whole game window.
-- texlua tests/render-31.lua <addon dir> <out file> <deck> <moment> [seed] [width] [height]
-- <deck> picks that deck's room, which brings its own table and deck.
-- Moments: turn (your turn to draw), discard (four cards, throw one), knocked
-- (someone knocked), settled (hands shown, chips paid). RULES="lives=4,trips=1".
-- CHAT=1 shows sample chat lines.
local source = io.open(arg[1] .. "/tests/render-board.lua"):read("a")
local first = source:find("local a = Client%(\"Mali Gnosis\"%)")
local last = source:find("\nlocal rects = {}")
local setup = [==[
local a = Client("Mali Gnosis")
a:Login()
Run(3)
math.randomseed(SEED)
if DECK ~= "default" then a.ns.SetGameOption("thirtyone", "room", a.ns.cards.Deck(DECK).room) end
a.ns.tables.CreatePractice("thirtyone", "normal", nil, a.ns.TableRules("thirtyone", os.getenv("RULES") or ""))
Run(1)
local S = a.ns.games.thirtyone
local window = a.env.MaliGuildGamesGamethirtyone
local board = window.board
for _ = 1, 3000 do
    local match = a.ns.match.Current()
    local state = match.state
    if match.result then break end
    local mine = S.Turn(state) == 1 and (state.phase == "turn" or state.phase == "discard") and state.turn == 1
    if STOP == "turn" and mine and state.phase == "turn" and state.hand >= 2 and state.turns >= 4 then break end
    if STOP == "discard" and mine and state.phase == "discard" and state.hand >= 2 then break end
    if STOP == "knocked" and state.knocker and state.knocker ~= 1 and mine then break end
    if STOP == "settled" and state.phase == "deal" and state.last and state.pot >= 3 then Run(2) break end
    if mine then
        local move = S.Choose(state, 1, "normal")
        if move == "n" and STOP ~= "settled" and STOP ~= "knocked" and S.StockLeft(state) > 0 then move = "k" end
        if move then a.ns.match.Play(move) end
    end
    Run(0.3)
end
if os.getenv("CHAT") == "1" then
    for _, line in ipairs({ "|cff3fc7ebJangles|r: one chip left, be gentle", "|cff9482c9Mali|r: no promises" }) do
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
local chunk, err = load(source, "render-31")
if not chunk then error(err) end
chunk()
