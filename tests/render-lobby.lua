-- The board renderer, set up for the lobby: a room of guild and friends' tables.
-- texlua tests/render-lobby.lua <addon dir> <out file> <view: room or list> <guild: 1 or 0>
local addon, outPath, view, guild = arg[1], arg[2], arg[3] or "room", arg[4] ~= "0"
local source = io.open(addon .. "/tests/render-board.lua"):read("a")
local first = source:find("local a = Client%(\"Mali Gnosis\"%)")
local last = source:find("\nlocal rects = {}")
local setup = [==[
local friendly = { guild = false, friends = { "Mali Gnosis" } }
local a = Client("Mali Gnosis", { guild = LOBBY_GUILD, friends = { "Bo Stonefist", "Vera Quill" } })
local others = {}
for _, name in ipairs({ "Thalia Brightwater", "Borin Ashforge", "Kesh Duskwind", "Ithras Grimvalor" }) do
    others[name] = Client(name, { guild = LOBBY_GUILD })
end
for _, name in ipairs({ "Bo Stonefist", "Vera Quill" }) do others[name] = Client(name, friendly) end
a:Login()
for _, client in pairs(others) do client:Login() end
Run(14)

a.ns.tables.Create("holdem", true, true)
others["Thalia Brightwater"].ns.tables.Create("billiards", true, true, "eight")
others["Vera Quill"].ns.tables.Create("darts", true, true)
others["Borin Ashforge"].ns.tables.Create("spades", true, true)
others["Kesh Duskwind"].ns.tables.Create("chess", true, true)
others["Ithras Grimvalor"].ns.tables.Create("hearts", false, true)
Run(4)
others["Bo Stonefist"].ns.tables.Sit(a.ns.tables.Mine().id, 0)
Run(4)
a.ns.db.lobbyView = LOBBY_VIEW
a.ns.db.hideWelcome = true
if os.getenv("MORE") then
    a.ns.debugCommands.conjure("")
    Run(1)
end
if os.getenv("CHATH") then a.ns.charDB.lobbyChat = tonumber(os.getenv("CHATH")) end
a.ns.ToggleLobby()
a.ns.lobbyWindow:SetSize(900, tonumber(os.getenv("LOBBY_H") or "660"))
Run(2)
if a.ns.tableWindow then a.ns.tableWindow:Hide() end
RENDER_ROOT = os.getenv("WELCOME") == "1" and a.ns.welcomeWindow or a.ns.lobbyWindow
local H
]==]
source = source:sub(1, first - 1) .. setup .. source:sub(last)
arg = { addon, outPath, "tavern", "x", "x" }
LOBBY_VIEW = view
if not guild then LOBBY_GUILD = false end
local chunk, err = load(source, "render-lobby")
if not chunk then error(err) end
chunk()
