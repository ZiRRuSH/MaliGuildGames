-- Runs the mock client, plays a Hold'em practice table to a chosen moment and
-- dumps every visible region of the board with its resolved rectangle.
-- texlua tests/render-board.lua <addon dir> <out file> <deck> <table> <moment> [seed] [jesters] [log]
-- <deck> picks that deck's room, which brings its own table and deck; <table> is a room's
-- deck key or a plain felt, for another table in that room ("default" for neither).
local addon, outPath, deck, felt, stop, seed, bots = arg[1], arg[2], arg[3], arg[4], arg[5], tonumber(arg[6] or "7"), tonumber(arg[7] or "5")
local lettering = arg[8] or "serif"
local source = io.open(addon .. "/tests/comm-test.lua"):read("a")
local cut = source:find('\nTest%("registers a prefix')
source = source:sub(1, cut)
source = source:gsub('local ROOT = %b()%s*or ""', 'local ROOT = "' .. addon .. '/"')
local tail = [==[
local LAYERS = { BACKGROUND = 1, BORDER = 2, ARTWORK = 3, OVERLAY = 4, HIGHLIGHT = 5 }
local order = 0
frameMethods.CreateTexture = function(self, _, layer, _, sub)
    local t = NewFrame(self.client, "Texture", self)
    t.layer, t.sub = layer or "ARTWORK", sub or 0
    order = order + 1
    t.order = order
    return t
end
frameMethods.CreateFontString = function(self, _, layer, template)
    local t = NewFrame(self.client, "FontString", self)
    t.layer, t.template = layer or "OVERLAY", template
    if template then t.font = "Fonts\\FRIZQT__.TTF" end
    order = order + 1
    t.order = order
    return t
end
frameMethods.SetDrawLayer = function(self, layer, sub) self.layer, self.sub = layer, sub or 0 end
frameMethods.SetBlendMode = function(self, mode) self.blend = mode end
frameMethods.SetWordWrap = function(self, on) self.wrap = on end
frameMethods.GetStringWidth = function(self)
    local plain = (self.text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", "  ")
    return #plain * (self.fontHeight or 12) * 0.55
end
frameMethods.SetRotation = function(self, angle) self.rotation = angle end
frameMethods.GetTexCoord = function(self)
    local c = self.coords or { 0, 1, 0, 1 }
    if #c == 8 then return table.unpack(c) end
    return c[1], c[3], c[1], c[4], c[2], c[3], c[2], c[4]
end
frameMethods.SetFont = function(self, file, height, flags)
    self.font, self.fontHeight, self.fontFlags = file, height, flags
    return true
end

local a = Client("Mali Gnosis")
a:Login()
Run(3)
math.randomseed(SEED)
a.ns.tables.CreatePractice("holdem", "normal", "cash", { chips = "1000", blinds = "10" }, BOTS)
if DECK ~= "default" then a.ns.SetGameOption("holdem", "room", a.ns.cards.Deck(DECK).room) end
if FELT ~= "default" then a.ns.SetGameOption("holdem", "table", FELT) end
a.ns.SetGameOption("holdem", "log", LETTERING == "log")
local board = a.env.MaliGuildGamesGameholdem.board
local H = a.ns.games.holdem
for _ = 1, 4000 do
    local match = a.ns.match.Current()
    local state = match.state
    if STOP == "turn" and state.phase == "flop" and state.deal == 0 and a:Visible(board.fold) and state.cur > 0 then break end
    if STOP == "turnfold" and state.phase == "turn" and state.deal == 0 and a:Visible(board.fold) then break end
    if STOP == "wait" and state.phase == "flop" and state.deal == 0 and a:Visible(board.preChecks[1]) then
        local folded = false
        for s = 1, state.seats do if not state.inHand[s] then folded = true end end
        if folded and state.cur > 0 then break end
    end
    if STOP == "show" and state.phase == "deal" and state.last and state.last.show and #state.last.pots > 0 then
        Run(0.3) break
    end
    if a:Visible(board.fold) then
        if STOP ~= "show" or math.random() < 0.9 then board.call:Click() else board.fold:Click() end
    end
    Run(0.25)
end
Run(1.2)
if os.getenv("WINDOW") then
    local window = a.env.MaliGuildGamesGameholdem
    local w, h = os.getenv("WINDOW"):match("(%d+)x(%d+)")
    window:SetSize(tonumber(w), tonumber(h))
    window.grip.scripts.OnMouseUp(window.grip)
    if os.getenv("CHAT") == "1" then
        for _, line in ipairs({ "|cfff58cbaJinx|r: gl hf", "|cff40c7ebJangles|r: that was a sneaky move",
            "|cff9482c9Mali|r: brb, grabbing a snack", "|cffabd473Jester|r: Nice hand!", "|cfff58cbaJinx|r: I swear I had it",
            "|cff9482c9Mali|r: sure you did lol" }) do
            window.chat:AddMessage(line)
        end
    end
    RENDER_ROOT = window
end

local rects = {}
local top = RENDER_ROOT or board
-- Sizes and offsets are in each frame's own scale; the dump is in the top frame's.
local function Scale(f)
    if not f or f == top then return 1 end
    if f.kind == "Texture" or f.kind == "FontString" then return Scale(f.parent) end
    return (f.scale or 1) * Scale(f.parent)
end
local function Rect(f)
    if f == top then return 0, 0, top.w, top.h end
    if rects[f] then return table.unpack(rects[f]) end
    local parent = f.parent
    local L, R, T, B, CXp, CYp
    local k = Scale(f)
    local w, h = f.w and f.w * k, f.h and f.h * k
    for _, p in ipairs(f.points or {}) do
        local point, rel, relPoint, x, y = p[1], parent, nil, 0, 0
        if point == "ALL" then
            rel = p[2] or parent
            local l, t, r, b = Rect(rel)
            L, T, R, B = l, t, r, b
        else
            if type(p[2]) == "table" then
                rel, relPoint, x, y = p[2], p[3] or point, p[4] or 0, p[5] or 0
            elseif type(p[2]) == "string" then
                relPoint, x, y = p[2], p[3] or 0, p[4] or 0
            else
                relPoint, x, y = point, p[2] or 0, p[3] or 0
            end
            local l, t, r, b = Rect(rel)
            local ax = relPoint:find("LEFT") and l or (relPoint:find("RIGHT") and r or (l + r) / 2)
            local ay = relPoint:find("TOP") and t or (relPoint:find("BOTTOM") and b or (t + b) / 2)
            ax, ay = ax + x * k, ay - y * k
            if point:find("LEFT") then L = ax elseif point:find("RIGHT") then R = ax else CXp = ax end
            if point:find("TOP") then T = ay elseif point:find("BOTTOM") then B = ay else CYp = ay end
        end
    end
    w = w or 0
    h = h or 0
    if L and R then w = R - L elseif L then R = L + w elseif R then L = R - w elseif CXp then L, R = CXp - w / 2, CXp + w / 2 else L, R = 0, w end
    if T and B then h = B - T elseif T then B = T + h elseif B then T = B - h elseif CYp then T, B = CYp - h / 2, CYp + h / 2 else T, B = 0, h end
    rects[f] = { L, T, R, B }
    return L, T, R, B
end

local function Under(f)
    local node = f
    while node do
        if node == top then return true end
        node = node.parent
    end
end
local function Alpha(f)
    local alpha, node = 1, f
    while node do
        if node.kind ~= "Button" and node.kind ~= "CheckButton" and node.kind ~= "Slider" then
            alpha = alpha * (node.alpha or 1)
        end
        node = node.parent
    end
    return alpha
end
local function Level(f)
    if f.kind == "Texture" or f.kind == "FontString" then return Level(f.parent) end
    return f:GetFrameLevel()
end
local out = io.open(OUT, "w")
for _, f in ipairs(a.frames) do
    if (f.kind == "Texture" or f.kind == "FontString") and Under(f) and a:Visible(f) then
        local l, t, r, b = Rect(f)
        local fields = { f.kind, l, t, r, b, Level(f), LAYERS[f.layer] or 3, f.sub or 0, f.order or 0, Alpha(f) }
        local k = Scale(f)
        if f.kind == "Texture" then
            local c = f.coords or { 0, 1, 0, 1 }
            local col = f.color
            local v = f.vertex or { 1, 1, 1, 1 }
            fields[#fields + 1] = type(f.texture) == "string" and f.texture or ""
            fields[#fields + 1] = table.concat(c, ",")
            fields[#fields + 1] = col and table.concat({ col[1], col[2], col[3], col[4] or 1 }, ",") or ""
            fields[#fields + 1] = table.concat({ v[1] or 1, v[2] or 1, v[3] or 1, v[4] or 1 }, ",")
            fields[#fields + 1] = f.blend or ""
            fields[#fields + 1] = f.rotation or 0
            fields[#fields + 1] = f.masks and f.masks[1] and f.masks[1].texture or ""
        else
            local tc = f.textColor or { 1, 1, 1 }
            fields[#fields + 1] = (f.text or ""):gsub("|", "\1")
            fields[#fields + 1] = (f.fontHeight or 12) * k
            fields[#fields + 1] = f.template or ""
            fields[#fields + 1] = f.justifyH or "LEFT"
            fields[#fields + 1] = table.concat({ tc[1], tc[2], tc[3] }, ",")
            fields[#fields + 1] = f.w and (f.wrap == false and 2 or 1) or 0
            fields[#fields + 1] = f.points and f.points[1] and tostring(f.points[1][1]) or "CENTER"
            fields[#fields + 1] = f.font or ""
            fields[#fields + 1] = f.fontFlags or ""
        end
        for i, v in ipairs(fields) do fields[i] = tostring(v) end
        out:write(table.concat(fields, "|"), "\n")
    end
end
for _, f in ipairs(a.frames) do
    if (f.kind == "Button") and Under(f) and a:Visible(f) and type(f.text) == "string" and f.text ~= "" then
        local l, t, r, b = Rect(f)
        out:write(table.concat({ "FontString", l, t, r, b, Level(f) + 1, 4, 7, 99999, f.enabled == false and 0.5 or 1,
            f.text, 12, "GameFontHighlight", "CENTER", "1,1,1", 1, "CENTER", "", "" }, "|"), "\n")
    end
end
for _, f in ipairs(a.frames) do
    if f.kind == "ScrollingMessageFrame" and Under(f) and a:Visible(f) and f.lines then
        local l, t, r, b = Rect(f.box or f)
        local y = b - 16
        for i = #f.lines, 1, -1 do
            if y < t then break end
            out:write(table.concat({ "FontString", l, y, r, y + 15, Level(f) + 1, 4, 7, 99999, 1,
                (f.lines[i]:gsub("|", "\1")), 12, "ChatFontNormal", "LEFT", "1,1,1", 1, "LEFT", "", "" }, "|"), "\n")
            y = y - 16
        end
    end
end
out:write("BOARD|", top.w, "|", RENDER_HEIGHT or top.h, "\n")
local match = a.ns.match.Current()
if match then out:write("STATE|", H.Save(match.state), "\n") end
out:close()
]==]
tail = tail:gsub("SEED", tostring(seed)):gsub("BOTS", tostring(bots)):gsub("DECK", '"' .. deck .. '"')
    :gsub("FELT", '"' .. felt .. '"'):gsub("LETTERING", '"' .. lettering .. '"'):gsub("STOP", '"' .. stop .. '"'):gsub("OUT", '"' .. outPath .. '"')
local chunk, err = load(source .. tail, "render")
if not chunk then error(err) end
chunk()
