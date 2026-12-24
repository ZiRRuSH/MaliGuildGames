-- The board renderer, set up for the table window: a Hold'em table with a
-- guest, and the Invite panel (render its own root with "invite").
-- texlua tests/render-table.lua <addon dir> <out file> <room> [invite]
local addon, outPath, roomKey, part = arg[1], arg[2], arg[3] or "lounge", arg[4]
local source = io.open(addon .. "/tests/render-board.lua"):read("a")
local first = source:find("local a = Client%(\"Mali Gnosis\"%)")
local last = source:find("\nlocal rects = {}")
local setup = [==[
local a = Client("Mali Gnosis", { friends = { "Bo Stonefist" } })
local others = {}
for _, name in ipairs({ "Ithras Grimvalor", "Kesh Duskwind" }) do others[name] = Client(name) end
others["Bo Stonefist"] = Client("Bo Stonefist", { guild = false, friends = { "Mali Gnosis" } })
a:Login()
for _, client in pairs(others) do client:Login() end
Run(14)
a.ns.db.lobbyRoom = ROOM_KEY
a.ns.tables.Create("holdem", true, true)
Run(3)
others["Bo Stonefist"].ns.tables.Sit(a.ns.tables.Mine().id, 0)
Run(4)
local w = a.ns.tableWindow
w:SetSize(560, 540)
w.invitePanel:Show()
Run(1)
RENDER_ROOT = PART == "invite" and w.invitePanel or w
local H
]==]
source = source:sub(1, first - 1) .. setup .. source:sub(last)
arg = { addon, outPath, "tavern", "x", "x" }
ROOM_KEY, PART = roomKey, part
local chunk, err = load(source, "render-table")
if not chunk then error(err) end
chunk()
