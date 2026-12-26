-- The board renderer, set up for the New table dialog: picks a game and can
-- leave its game list open.
-- texlua tests/render-newtable.lua <addon dir> <out file> <game> <open: 0 or 1> [house]
local addon, outPath, game, open, tab = arg[1], arg[2], arg[3] or "billiards", arg[4] == "1", arg[5]
local source = io.open(addon .. "/tests/render-board.lua"):read("a")
local first = source:find("local a = Client%(\"Mali Gnosis\"%)")
local last = source:find("\nlocal rects = {}")
local setup = [==[
local a = Client("Mali Gnosis")
a:Login()
Run(3)
a.ns.db.lobbyRoom = "lounge"
a.ns.ShowNewTable()
Run(0.2)
local dialog = a.env.MaliGuildGamesNewTable
local function Pick(label)
    for _, f in ipairs(a.frames) do
        if f.kind == "FontString" and f.text == label and a:Visible(f) and f.parent.star then
            f.parent:Click()
            return
        end
    end
end
dialog.game:Click()
Pick(GAME_NAME)
Run(0.1)
if HOUSE then
    dialog.houseTab:Click()
    Run(0.1)
end
if OPEN_LIST then dialog.game:Click() end
-- The game sets a scroll frame's content in place; the fake UI leaves it unanchored.
for _, f in ipairs(a.frames) do
    if f.content and f.scroll and f.rows then
        f.content:ClearAllPoints()
        f.content:SetPoint("TOPLEFT", f.scroll, "TOPLEFT", 0, 0)
    end
end
RENDER_ROOT, RENDER_HEIGHT = dialog, OPEN_LIST and 460 or nil
local H
]==]
source = source:sub(1, first - 1) .. setup .. source:sub(last)
arg = { addon, outPath, "tavern", "x", "x" }
GAME_NAME, OPEN_LIST = ({ billiards = "Billiards", chess = "Chess", darts = "Darts", holdem = "Hold'em", spades = "Spades",
    hearts = "Hearts", thirtyone = "31", shuffleboard = "Shuffleboard" })[game], open
HOUSE = tab == "house"
local chunk, err = load(source, "render-newtable")
if not chunk then error(err) end
chunk()
