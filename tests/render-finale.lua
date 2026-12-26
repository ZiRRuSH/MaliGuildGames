-- The board renderer, set up for the end of a game: Ithras resigns a chess game
-- to Mali, and the window is dumped a moment into the result.
-- texlua tests/render-finale.lua <addon dir> <out file> <seconds after the plaque> [lose]
local addon, outPath, after, lose = arg[1], arg[2], tonumber(arg[3] or "1"), arg[4] == "lose"
local source = io.open(addon .. "/tests/render-board.lua"):read("a")
local first = source:find("local a = Client%(\"Mali Gnosis\"%)")
local last = source:find("\nlocal rects = {}")
local setup = [==[
local a = Client("Mali Gnosis")
local b = Client("Ithras Grimvalor")
a:Login()
b:Login()
Run(8)
a.ns.tables.Create("chess", true, true)
Run(3)
b.ns.tables.Sit(a.ns.tables.Mine().id, 0)
Run(3)
a.ns.tables.Start()
Run(3)
local winner, loser = a, b
if LOSE then winner, loser = b, a end
math.randomseed(7)
for i, move in ipairs({ "e2e4", "e7e5", "g1f3", "b8c6", "f1c4", "g8f6" }) do
    local client = i % 2 == 1 and a or b
    client.ns.match.Play(move)
    Run(1)
end
local window = a.env.MaliGuildGamesGamechess
window:SetSize(1000, 900)
window.grip.scripts.OnMouseUp(window.grip)
if LOSE then a.ns.match.Resign() else b.ns.match.Resign() end
Run(1.5 + AFTER)
RENDER_ROOT = window
local H = a.ns.games.chess
]==]
setup = setup:gsub("AFTER", tostring(after)):gsub("LOSE", tostring(lose))
source = source:sub(1, first - 1) .. setup .. source:sub(last)
arg = { addon, outPath, "x", "x", "x" }
local chunk, err = load(source, "render-finale")
if not chunk then error(err) end
chunk()
