-- The board renderer, set up for shuffleboard: plays a practice table to a moment
-- and dumps the board.
-- texlua tests/render-shuffle.lua <addon dir> <out file> <deck> <mode> <moment> [seed]
-- Moments: aim (your throw, aim set, pucks on the table), slide (a throw partway down
-- the table), score (a round's end, its pucks lit), preview (Jester stepping up),
-- swing (Clutch Mode, the needle on its way back; PHASE=up|down NEEDLE=<n> holds the
-- needle there), start (the first throw).
-- WINDOW=<w>x<h> draws the whole window; ROOM=<room>, PUCKS=<set> as the gear menu; SETTLE=<s> lets
-- the last throw's words fade before an aim; THROWS=<n> how many throws come first.
local source = io.open(arg[1] .. "/tests/render-board.lua"):read("a")
local first = source:find("local a = Client%(\"Mali Gnosis\"%)")
local last = source:find("\nlocal rects = {}")
local setup = [==[
local a = Client("Mali Gnosis")
a:Login()
Run(3)
math.randomseed(SEED)
if DECK ~= "default" then a.ns.SetGameOption("shuffleboard", "deck", DECK) end
if os.getenv("ROOM") then a.ns.SetGameOption("shuffleboard", "room", os.getenv("ROOM")) end
if os.getenv("PUCKS") then a.ns.SetGameOption("shuffleboard", "pucks", os.getenv("PUCKS")) end
local mode = FELT ~= "default" and FELT or "chill"
a.ns.tables.CreatePractice("shuffleboard", "normal", mode, a.ns.TableRules("shuffleboard", os.getenv("RULES") or ""), 1)
Run(1)
local S = a.ns.games.shuffleboard
local P = a.ns.shufflephysics
local board = a.env.MaliGuildGamesGameshuffleboard.board
local AIMS = { { 975, 120, 1 }, { 955, 70, 1 }, { 905, 104, 1 }, { 990, 84, 1 } }
local throws = 0
local want = tonumber(os.getenv("THROWS") or "") or (STOP == "score" and 7 or 4)
for _ = 1, 4000 do
    local match = a.ns.match.Current()
    local state = match.state
    if match.result then break end
    local mine = S.Turn(state) == 1 and not board.play
    if mine then
        local aim = AIMS[(throws % #AIMS) + 1]
        board:SetLane(throws % 2 == 0 and 100 or 76)
        board:AimAt(aim[1], aim[2])
        board:SetPower(aim[3])
        if STOP == "start" and throws == 0 then break end
        if STOP == "aim" and throws * 2 >= want then
            Run(tonumber(os.getenv("SETTLE") or "0"))
            board:AimAt(968, 132)
            board:SetPower(1)
            break
        end
        if STOP == "swing" and throws * 2 >= want then
            board:AimAt(968, 132)
            if os.getenv("PHASE") then
                local phase, needle = os.getenv("PHASE"), tonumber(os.getenv("NEEDLE") or "0.5")
                board.swing = { phase = phase, needle = needle, start = math.huge, from = 1.04,
                    power = phase == "down" and 1.04 or nil }
                board.power.shadeAlpha = phase == "down" and 1 or 0
                board.power.shade:SetAlpha(board.power.shadeAlpha)
                board.power.shade:SetShown(phase == "down")
                board:PaintPower()
                break
            end
            board:SwingClick()
            Run(1.4)
            board:SwingClick()
            Run(0.45)
            break
        end
        if state.mode == "clutch" then
            board.swing = { phase = "down", power = aim[3], needle = 0.01, start = 0, from = aim[3] }
            board:EndSwing(0.01)
        else
            board:Fire(aim[3])
        end
        throws = throws + 1
        if STOP == "slide" and throws * 2 > want then Run(1.2) break end
        if STOP == "score" and state.thrown[1] == 4 and state.thrown[2] == 4 then break end
    elseif STOP == "preview" and S.Turn(state) == 2 and throws * 2 >= want and not board.play then
        board:Preview(2, S.Choose(state, 2, "normal"))
        Run(0.7)
        break
    end
    if STOP == "score" and board.play and board.play.action.score then
        Run(board.play.slide + 0.9)
        break
    end
    Run(0.3)
end
local size = os.getenv("WINDOW")
if size then
    local window = a.env.MaliGuildGamesGameshuffleboard
    local w, h = size:match("(%d+)x(%d+)")
    window:SetSize(tonumber(w), tonumber(h))
    window.grip.scripts.OnMouseUp(window.grip)
    RENDER_ROOT = window
end
local H = S
]==]
source = source:sub(1, first - 1) .. setup .. source:sub(last)
local chunk, err = load(source, "render-shuffle")
if not chunk then error(err) end
chunk()
