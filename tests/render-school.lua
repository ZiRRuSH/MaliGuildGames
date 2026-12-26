-- The board renderer, set up for the chess school: opens a lesson (or the daily puzzle),
-- plays its first steps and dumps the window.
-- texlua tests/render-school.lua <addon dir> <out file> <lesson id or "puzzle"> [steps to play] [width] [height]
-- DONE=n marks the first n lessons done first; PUZZLE="fen|moves|hint" shows that puzzle; BROWSE=n shows part n in the panel; TURN=1 leaves
-- it on Kibitz's move. WATCH=1 stops where an opening waits for a click after it's been played through. SURFACE and SET pick the board and pieces; ARROWS="e2-e4:move g1-g3-f3:defend" draws those arrows, MARKS="e4:move" highlights squares and FRAMES="f7:attack" outlines them. CLICKS="e7 e8" clicks those squares, and HOVER=1 puts the mouse on the promotion picker's first piece.
local addon, outPath, which, play = arg[1], arg[2], arg[3] or "fourmove", tonumber(arg[4] or "0")
local width, height = arg[5] or "1100", arg[6] or "820"
local source = io.open(addon .. "/tests/render-board.lua"):read("a")
local first = source:find("local a = Client%(\"Mali Gnosis\"%)")
local last = source:find("\nlocal rects = {}")
local setup = string.format("local WHICH, PLAY, WIDTH, HEIGHT = %q, %d, %q, %q\n", which, play, width, height) .. [==[
local a = Client("Mali Gnosis")
a:Login()
Run(3)
local school, lessons, teacher = a.ns.chessSchool, a.ns.chessLessons, a.ns.chessTeacher
a.ns.charDB.chessSchool = { done = {} }
if os.getenv("SURFACE") then a.ns.SetGameOption("chess", "surface", os.getenv("SURFACE")) end
if os.getenv("SET") then a.ns.SetGameOption("chess", "set", os.getenv("SET")) end
for index = 1, tonumber(os.getenv("DONE") or "0") do
    local lesson = lessons.list[index] or lessons.graduation
    a.ns.charDB.chessSchool.done[lesson.id] = true
end
if WHICH == "puzzle" then
    if os.getenv("PUZZLE") then teacher.Daily = function() return os.getenv("PUZZLE") end end
    school:OpenPuzzle(false)
else
    for index, lesson in ipairs(lessons.list) do
        if lesson.id == WHICH then school:Start(index) end
    end
    if WHICH == "graduation" then school:Start(#lessons.list + 1) end
end
for _ = 1, 400 do
    if school.ready or school.awaiting or school.wantsSquare or school.finished then break end
    Run(0.5)
end
if school.ready and os.getenv("WATCH") ~= "1" then
    school:Ready()
    Run(30)
end
for _ = 1, PLAY do
    local step = school:Step()
    local answer = teacher.Answer(school.state, step)
    if answer then
        local legal = a.ns.games.chess.LegalMoves(school.state)
        for _, m in ipairs(legal) do
            local uci = a.ns.games.chess.Uci(m)
            if #answer == 4 and uci:sub(1, 4) == answer and (#uci == 4 or uci:sub(5) == "q") then answer = uci break end
        end
        school:Play(answer)
    end
    Run(os.getenv("TURN") == "1" and 0.3 or 20)
end
local window = a.env.MaliGuildGamesChessSchool
if os.getenv("BROWSE") then school.browse = tonumber(os.getenv("BROWSE")) school:PaintPanel() end
window:SetSize(tonumber(WIDTH), tonumber(HEIGHT))
window.grip.scripts.OnMouseUp(window.grip)
Run(0.5)
local board = window.board
for name in (os.getenv("CLICKS") or ""):gmatch("[a-h][1-8]") do
    board:Click(a.ns.games.chess.Parse(name))
    Run(0.3)
end
if os.getenv("HOVER") then
    local button = board.picker.buttons[tonumber(os.getenv("HOVER"))]
    button.scripts.OnEnter(button)
end
if os.getenv("ARROWS") or os.getenv("MARKS") or os.getenv("FRAMES") then
    local function List(text, many)
        local list = {}
        for spec in (text or ""):gmatch("%S+") do
            local path, kind = spec:match("^([^:]+):(%a+)$")
            local squares = {}
            for name in path:gmatch("[a-h][1-8]") do squares[#squares + 1] = name end
            list[#list + 1] = { many and squares or squares[1], kind }
        end
        return list
    end
    board:Teach({ arrows = List(os.getenv("ARROWS"), true), squares = List(os.getenv("MARKS")),
        outlines = List(os.getenv("FRAMES")) })
end
local H = a.ns.games.chess
RENDER_ROOT = window
]==]
source = source:sub(1, first - 1) .. setup .. source:sub(last)
source = source:gsub("local addon, outPath, deck, felt, stop, seed, bots = arg%[1%], arg%[2%], arg%[3%], arg%[4%], arg%[5%], tonumber%(arg%[6%] or \"7\"%), tonumber%(arg%[7%] or \"5\"%)",
    "local addon, outPath, deck, felt, stop, seed, bots = arg[1], arg[2], \"x\", \"x\", \"x\", 7, 0")
local chunk, err = load(source, "render-school")
if not chunk then error(err) end
chunk()
