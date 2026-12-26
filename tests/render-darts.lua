-- The board renderer, set up for darts: plays a practice game to a few darts in
-- and dumps the board the same way.
-- texlua tests/render-darts.lua <addon dir> <out file> <room> <mode> <darts thrown> [seed] [players]
-- DART_STYLE, DART_COLORS and DART_BOARD set those options; RING=1 stops just after your last dart, ring showing.
-- GLOW=<0..1> holds a dark board's lights at that level.
-- WINDOW=<w>x<h> (and CHAT=1) draw the whole window instead of just the board.
local source = io.open(arg[1] .. "/tests/render-board.lua"):read("a")
local first = source:find("local a = Client%(\"Mali Gnosis\"%)")
local last = source:find("\nlocal rects = {}")
local setup = [==[
local a = Client("Mali Gnosis")
a:Login()
Run(3)
math.randomseed(SEED)
if DECK ~= "default" then a.ns.SetGameOption("darts", "room", DECK) end
for key, name in pairs({ dartStyle = "DART_STYLE", dartColors = "DART_COLORS", board = "DART_BOARD" }) do
    if os.getenv(name) then a.ns.SetGameOption("darts", key, os.getenv(name)) end
end
local ring = os.getenv("RING") == "1"
a.ns.tables.CreatePractice("darts", "easy", FELT, nil, BOTS)
local board = a.env.MaliGuildGamesGamedarts.board
local H = a.ns.games.darts
local want = tonumber(STOP)
local thrown = 0
for _ = 1, 4000 do
    local match = a.ns.match.Current()
    if match.result or thrown >= want then break end
    if board.canPlay and board.aim then
        board:Click()
        Run(0.2 + math.random() * 0.5)
        if board.aim and board.aim.phase == "y" then
            board:Click()
            thrown = thrown + 1
        end
    end
    if ring and thrown >= want then break end
    Run(0.25)
end
Run(ring and 0.1 or 0.5)
-- GLOW=<0..1> holds a dark board's lights at that level, for stills of them.
local glow = tonumber(os.getenv("GLOW") or "")
if glow and board.glow then
    local c = board.glow.color
    board.backlight:SetVertexColor(c[1], c[2], c[3], glow)
    board.lights:SetVertexColor(1, 1, 1, glow)
end
-- WINDOW=1500x900 draws the whole game window at that size; CHAT=1 shows the
-- chat with a few sample lines, which a practice table would fold away.
local size = os.getenv("WINDOW")
if size then
    local window = a.env.MaliGuildGamesGamedarts
    local w, h = size:match("(%d+)x(%d+)")
    if os.getenv("CHAT") == "1" then
        for _, line in ipairs({ "|cffc79c6eIthras|r: ooh that double 16 was filthy", "|cff9482c9Mali|r: lucky wobble lol",
            "|cffabd473Jester|r: Nice darts!", "|cfffff569Cara|r: rematch after this?" }) do
            window.chat:AddMessage(line)
        end
    end
    window:SetSize(tonumber(w), tonumber(h))
    window.grip.scripts.OnMouseUp(window.grip)
    RENDER_ROOT = window
end
]==]
source = source:sub(1, first - 1) .. setup .. source:sub(last)
local chunk, err = load(source, "render-darts")
if not chunk then error(err) end
chunk()
