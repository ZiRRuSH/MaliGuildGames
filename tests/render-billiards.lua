-- The board renderer, set up for billiards: plays a practice table to a moment
-- and dumps the board.
-- texlua tests/render-billiards.lua <addon dir> <out file> <deck> <mode> <moment> [seed]
-- Moments: behind (placing the cue ball behind the line), break (placed behind the line, cue drawn back), aim (your shot, guides
-- showing), roll (a shot partway through), next (the next-ball glow), place (ball in hand).
-- RULES="race=5,callAll=1" sets table rules; WINDOW=<w>x<h> draws the whole window.
-- ROOM=<room> picks the room (its table comes with it unless <deck> names one;
-- "room" matches it), BALLS=<set> the ball set. Moments also: preview (Jester
-- lining up), headline (a shout over the table).
local source = io.open(arg[1] .. "/tests/render-board.lua"):read("a")
local first = source:find("local a = Client%(\"Mali Gnosis\"%)")
local last = source:find("\nlocal rects = {}")
local setup = [==[
local a = Client("Mali Gnosis")
a:Login()
Run(3)
math.randomseed(SEED)
if DECK ~= "default" then a.ns.SetGameOption("billiards", "deck", DECK) end
if os.getenv("ROOM") then a.ns.SetGameOption("billiards", "room", os.getenv("ROOM")) end
if os.getenv("BALLS") then a.ns.SetGameOption("billiards", "balls", os.getenv("BALLS")) end
a.ns.tables.CreatePractice("billiards", "normal", FELT, a.ns.TableRules("billiards", os.getenv("RULES") or ""), 1)
Run(1)
local S = a.ns.games.billiards
local P = a.ns.poolphysics
local board = a.env.MaliGuildGamesGamebilliards.board
local function Best(state)
    local cue = state.balls[0]
    local best
    for _, option in ipairs(S.Options(state, 1, state.balls, cue.x, cue.y)) do
        if not best or option.score > best.score then best = option end
    end
    return best
end
local shots = 0
for _ = 1, 3000 do
    local match = a.ns.match.Current()
    local state = match.state
    if match.result then break end
    local mine = S.Turn(state) == 1 and not board.play
    if mine and state.phase == "break" then
        if STOP == "behind" then board.hover = { P.HEAD[1] - 60, P.HEAD[2] + 30 } board:PaintAim() Run(0.3) break end
        board:Place(P.HEAD[1] - 20, P.HEAD[2] + 40)
        board:AimAt(P.FOOT[1] - 50, P.FOOT[2])
        if STOP == "break" then board.pull = 70 board:PaintAim() break end
        board:Fire(0.95)
        shots = shots + 1
    elseif mine and state.phase == "choose" then
        a.ns.match.Play("a")
    elseif mine then
        if state.inHand then
            if STOP == "place" then
                board.hover = { 420, 220 }
                board:PaintAim()
                break
            end
            local x, y = 300, 175
            for k = 0, 40 do
                if S.Placeable(state, x + k * 7, y - k * 3) then x, y = x + k * 7, y - k * 3 break end
            end
            board:Place(x, y)
        end
        local best = state.inHand and nil or Best(state)
        if best and shots >= 2 then
            board:AimAt(best.gx, best.gy)
            if board:NeedsCall() then board:CallPocket(best.pocket) end
            if STOP == "aim" then board.pull = 45 board:PaintAim() break end
            if STOP == "next" then board:ShowNext() Run(0.5) break end
            if STOP == "preview" then
                local cue = state.balls[0]
                local dx, dy = best.gx - cue.x, best.gy - cue.y
                local d = math.sqrt(dx * dx + dy * dy)
                board:Preview(2, S.ShotMove({ dx = math.floor(dx / d * 10000), dy = math.floor(dy / d * 10000), power = 600 }))
                Run(0.7)
                break
            end
            if STOP == "headline" then
                board:Headline(1, "Bank shot!", { 1, 0.82, 0.3 })
                Run(0.6)
                break
            end
            board:Fire(0.6)
            if STOP == "roll" then Run(0.55) break end
        elseif best then
            board:AimAt(best.gx, best.gy)
            if board:NeedsCall() then board:CallPocket(best.pocket) end
            board:Fire(0.6)
        else
            board:AimAt(350, 175)
            if board:NeedsCall() then board:CallPocket(1) end
            board:Fire(0.5)
        end
        shots = shots + 1
    end
    Run(0.4)
end
local size = os.getenv("WINDOW")
if size then
    local window = a.env.MaliGuildGamesGamebilliards
    local w, h = size:match("(%d+)x(%d+)")
    window:SetSize(tonumber(w), tonumber(h))
    window.grip.scripts.OnMouseUp(window.grip)
    RENDER_ROOT = window
end
local H = S
if os.getenv("WAIT") and board:NeedsCall() then
    board.callPocket, board.pull = nil, 0
    board:Release(0.55)
    board.hoverPocket = tonumber(os.getenv("WAIT"))
    board:PaintAim()
end
if os.getenv("SPIN") then
    local side, follow = os.getenv("SPIN"):match("([%-%d.]+),([%-%d.]+)")
    board.spin = { tonumber(side), tonumber(follow) }
    board:PaintSpin()
end
]==]
source = source:sub(1, first - 1) .. setup .. source:sub(last)
local chunk, err = load(source, "render-billiards")
if not chunk then error(err) end
chunk()
