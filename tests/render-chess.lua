-- The board renderer, set up for chess: plays a practice game a few moves in and
-- dumps the whole game window.
-- texlua tests/render-chess.lua <addon dir> <out file> <room> <moves> [seed] [width] [height]
-- CHESS_LOOK, CHESS_SET and CHESS_SURFACE set those options; FEN sets up that position in place of
-- playing, never in check, and MOVES="e2e4 e7e5 ..." plays that game instead; SAY="a;b" adds lines
-- in the last speaker's voice; CHAT=1 shows sample chat lines,
-- DRAW=1 a draw offer, and ASK=1 Resign asking to be sure.
local source = io.open(arg[1] .. "/tests/render-board.lua"):read("a")
local first = source:find("local a = Client%(\"Mali Gnosis\"%)")
local last = source:find("\nlocal rects = {}")
local setup = [==[
local a = Client("Mali Gnosis")
a:Login()
Run(3)
math.randomseed(SEED)
if DECK ~= "default" then a.ns.SetGameOption("chess", "room", DECK) end
for key, name in pairs({ look = "CHESS_LOOK", set = "CHESS_SET", surface = "CHESS_SURFACE" }) do
    if os.getenv(name) then a.ns.SetGameOption("chess", key, os.getenv(name)) end
end
a.ns.tables.CreatePractice("chess", "easy")
Run(1)
local chess = a.ns.games.chess
local want = tonumber(STOP)
if os.getenv("MOVES") then
    a.ns.match.Current().state = chess.Restore("1 " .. os.getenv("MOVES"))
    a.ns.Notify("MATCH")
    want = 0
elseif os.getenv("FEN") then
    local state = chess.Lesson(os.getenv("FEN"))
    state.inCheck = false
    a.ns.match.Current().state = state
    a.ns.Notify("MATCH")
    want = 0
end
for _ = 1, (os.getenv("FEN") or os.getenv("MOVES")) and 0 or 400 do
    local match = a.ns.match.Current()
    if match.result or #match.state.sans >= want then break end
    if chess.SideOf(match.state, 1) == match.state.side then
        local moves = chess.LegalMoves(match.state)
        a.ns.match.Play(chess.Uci(moves[math.random(#moves)]))
    end
    Run(0.5)
end
Run(1)
local window = a.env.MaliGuildGamesGamechess
if os.getenv("CHAT") == "1" then
    for _, line in ipairs({ "|cffc79c6eIthras|r: queen's gambit again? bold", "|cff9482c9Mali|r: it's the only opening I know lol",
        "|cffabd473Jester|r: Your move.", "|cfffff569Cara|r: watch the bishop on g5" }) do
        window.chat:AddMessage(line)
    end
end
if os.getenv("SAY") then
    local lines = window.chat.lines or {}
    local prefix = tostring(lines[#lines] or ""):match("^(.-: )") or "Jester: "
    for text in os.getenv("SAY"):gmatch("[^;]+") do window.chat:AddMessage(prefix .. text) end
end
window:SetSize(tonumber(WIDTH), tonumber(HEIGHT))
window.grip.scripts.OnMouseUp(window.grip)
Run(1)
local board = window.board
local H = chess
if os.getenv("DRAW") == "1" then
    a.ns.match.Current().drawOffer = { from = "Jester" }
    a.ns.Notify("MATCH")
    Run(0.2)
end
if os.getenv("ASK") == "1" then
    window.resign:Click()
    Run(0.2)
end
RENDER_ROOT = window
]==]
source = source:sub(1, first - 1) .. setup .. source:sub(last)
source = source:gsub("local addon, outPath, deck, felt, stop, seed, bots = arg%[1%], arg%[2%], arg%[3%], arg%[4%], arg%[5%], tonumber%(arg%[6%] or \"7\"%), tonumber%(arg%[7%] or \"5\"%)",
    "local addon, outPath, deck, felt, stop, seed, bots = arg[1], arg[2], arg[3], \"x\", arg[4], tonumber(arg[5] or \"7\"), 0\nlocal WIDTH_ARG, HEIGHT_ARG = arg[6] or \"1500\", arg[7] or \"900\"")
source = source:gsub("%:gsub%(\"OUT\"", ":gsub(\"WIDTH\", WIDTH_ARG):gsub(\"HEIGHT\", HEIGHT_ARG):gsub(\"OUT\"")
local chunk, err = load(source, "render-chess")
if not chunk then error(err) end
chunk()
