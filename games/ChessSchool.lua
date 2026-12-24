local addonName, ns = ...
local style, parts, cards, kit = ns.style, ns.parts, ns.cards, ns.tablekit
local chess = ns.games.chess
local teacher, lessons = ns.chessTeacher, ns.chessLessons

-- Grandmaster Kibitz's chess school, and the daily puzzle. One window: the normal chess room
-- and board, the school's panel where the captured-piece trays usually sit, Kibitz on the top
-- plaque, you on the bottom one, and Kibitz talking in the chat under the board.
local school = {}
ns.chessSchool = school

local KIBITZ = { 0.98, 0.8, 0.42 }
local TITLE_INK = { 0.84, 0.74, 1 }
local ROW_INK, DONE_INK, LOCKED_INK = { 1, 1, 1 }, { 0.84, 0.81, 0.9 }, { 0.47, 0.44, 0.54 }
-- What to do now, in the panel and in the chat: a sky blue apart from Kibitz's gold name and his white words.
local TASK_INK = { 0.55, 0.85, 1 }
local GREEN = { 0.43, 0.86, 0.47 }
local ROW_H, MAX_ROWS = 19, 13
local BADGES = { "pawn", "knight", "bishop", "rook" }
local GRADUATION = #lessons.list + 1
local LESSONS = GRADUATION

local layout = chess.layout
local PANEL_TOP, PANEL_BOTTOM = 86, 498
-- The panel is the tray art cut in nine: corners of 32 texels hold the whole frame (up to 30
-- texels deep on some boards) and only the plain field between them stretches.
local CORNER = 32 / 256
-- Inside the frame, from the tray art on every board: its field starts 28 texels in at the
-- sides, 26 at the top and 31 at the bottom.
local INNER = { left = 29, top = 108, right = 148, bottom = 472 }
school.inner = INNER
local X0, X1 = INNER.left + 2, INNER.right - 2
-- Where things sit, top to bottom; a puzzle has no step line and stacks its buttons.
local Y = { title = 119, header = 137, rule = 148, rows = 152, task = 416, step = 432, buttons = 446,
    puzzleTask = 410, puzzleHint = 422, puzzleAgain = 446 }
local BUTTON_H = 20

-- Progress, kept per character ------------------------------------------------------------

local function Progress()
    ns.charDB.chessSchool = ns.charDB.chessSchool or { done = {} }
    return ns.charDB.chessSchool
end

local function Lesson(index)
    return index == GRADUATION and lessons.graduation or lessons.list[index]
end

function school.Done(index)
    return Progress().done[Lesson(index).id] == true
end

function school.Unlocked(index)
    return index == 1 or school.Done(index - 1)
end

function school.DoneCount()
    local count = 0
    for index = 1, LESSONS do
        if school.Done(index) then count = count + 1 end
    end
    return count, LESSONS
end

-- The first lesson not done yet, or graduation once all are.
function school.Current()
    for index = 1, LESSONS do
        if not school.Done(index) then return index end
    end
    return GRADUATION
end

-- Your badge: the piece for the part you're on, a queen once you've graduated.
function school.Badge()
    if school.Done(GRADUATION) then return "queen" end
    local lesson = Lesson(school.Current())
    return BADGES[math.min(4, lesson.part)]
end

local function PuzzleRecord()
    ns.charDB.chessPuzzle = ns.charDB.chessPuzzle or {}
    return ns.charDB.chessPuzzle
end

function school.SolvedToday()
    return PuzzleRecord().last == teacher.Today()
end

-- Days in a row with the daily puzzle solved, still alive if yesterday's was.
function school.Streak()
    local record, today = PuzzleRecord(), teacher.Today()
    if record.last == today or record.last == today - 1 then return record.streak or 0 end
    return 0
end

local function Solved()
    local record, today = PuzzleRecord(), teacher.Today()
    if record.last == today then return end
    record.streak = record.last == today - 1 and (record.streak or 0) + 1 or 1
    record.last = today
    ns.Notify("CHESSSCHOOL")
end

-- Text ------------------------------------------------------------------------------------

local function Inter(parent, size, medium, color)
    local text = parent:CreateFontString(nil, "OVERLAY")
    local file = style.MEDIA .. (medium and "Inter-Medium.ttf" or "Inter-Regular.ttf")
    style.OwnFont(text, file, size, "")
    if not text:SetFont(file, size, "") then text:SetFontObject(GameFontHighlightSmall) end
    text:SetShadowColor(0, 0, 0, 0.6)
    text:SetShadowOffset(1, -1)
    text:SetWordWrap(false)
    if color then text:SetTextColor(color[1], color[2], color[3]) end
    return text
end

local function Words(line)
    return ns.chat.ColorName("Grandmaster Kibitz", KIBITZ) .. ": " .. line
end

-- The panel ---------------------------------------------------------------------------------

local function Panel(window, board)
    local panel = CreateFrame("Frame", nil, board)
    panel:SetAllPoints(board)
    panel:SetFrameLevel(board:GetFrameLevel() + 7)
    local function At(region, x, y, point)
        region:ClearAllPoints()
        region:SetPoint(point or "CENTER", board, "TOPLEFT", x, -y)
    end
    local function Box(region, x0, y0, x1, y1)
        region:ClearAllPoints()
        region:SetPoint("TOPLEFT", board, "TOPLEFT", x0, -y0)
        region:SetPoint("BOTTOMRIGHT", board, "TOPLEFT", x1, -y1)
    end
    panel.At, panel.Box = At, Box

    -- The tray's frame, stretched by its middle so its corners keep their shape.
    panel.back = {}
    local l, t, r, b = layout.sideX - 6, PANEL_TOP, layout.sideX + layout.sideW + 6, PANEL_BOTTOM
    -- At the trays' own scale: 154 px for the art's 256 texels across, 108 for its 128 down.
    local cx, cy = CORNER * 256 * 154 / 256, CORNER * 256 * 108 / 128
    local xs, ys = { l, l + cx, r - cx, r }, { t, t + cy, b - cy, b }
    local us, vs = { 0, CORNER, 1 - CORNER, 1 }, { 0.25, 0.25 + CORNER, 0.75 - CORNER, 0.75 }
    for i = 1, 3 do
        for j = 1, 3 do
            local piece = panel:CreateTexture(nil, "BACKGROUND")
            Box(piece, xs[j], ys[i], xs[j + 1], ys[i + 1])
            piece.coords = { us[j], us[j + 1], vs[i], vs[i + 1] }
            panel.back[#panel.back + 1] = piece
        end
    end

    panel.title = kit.Text(panel, 13, false, TITLE_INK)
    At(panel.title, (X0 + X1) / 2, Y.title)
    panel.header = Inter(panel, 8, true, { 0.93, 0.9, 0.97 })
    At(panel.header, (X0 + X1) / 2, Y.header)
    local function Arrow(x, step)
        local button = CreateFrame("Button", nil, panel)
        button:SetSize(12, 14)
        button:SetPoint("CENTER", board, "TOPLEFT", x + 6, -Y.header)
        button.back = button:CreateTexture(nil, "BACKGROUND")
        button.back:SetAllPoints()
        button.back:SetColorTexture(0.2, 0.17, 0.26, 0.95)
        button.icon = button:CreateTexture(nil, "ARTWORK")
        button.icon:SetSize(9, 9)
        button.icon:SetPoint("CENTER")
        parts.Art(button.icon, style.Icon("chevron-right"))
        if step < 0 then button.icon:SetTexCoord(1, 0, 0, 1) end
        button:SetScript("OnClick", function() school:Browse(step) end)
        button:SetScript("OnEnter", function(self) self.back:SetColorTexture(0.32, 0.25, 0.45, 0.95) end)
        button:SetScript("OnLeave", function(self) self.back:SetColorTexture(0.2, 0.17, 0.26, 0.95) end)
        return button
    end
    panel.left, panel.right = Arrow(X0, -1), Arrow(X1 - 12, 1)
    panel.rule = panel:CreateTexture(nil, "ARTWORK")
    Box(panel.rule, X0 + 2, Y.rule, X1 - 2, Y.rule + 1)
    panel.rule:SetColorTexture(0.59, 0.47, 0.82, 0.8)

    panel.rows = {}
    for index = 1, MAX_ROWS do
        local y = Y.rows + (index - 1) * ROW_H
        local row = CreateFrame("Button", nil, panel)
        row:SetPoint("TOPLEFT", board, "TOPLEFT", X0, -y)
        row:SetSize(X1 - X0, ROW_H - 2)
        row.back = row:CreateTexture(nil, "BACKGROUND")
        row.back:SetAllPoints()
        row.back:SetColorTexture(0.38, 0.27, 0.59, 1)
        row.back:Hide()
        row.number = Inter(row, 10, true)
        row.number:SetPoint("CENTER", row, "LEFT", 10, 0)
        row.check = row:CreateTexture(nil, "ARTWORK")
        row.check:SetSize(11, 11)
        row.check:SetPoint("CENTER", row, "LEFT", 10, 0)
        parts.Art(row.check, style.Icon("check"))
        row.check:SetVertexColor(GREEN[1], GREEN[2], GREEN[3])
        row.name = Inter(row, 10, false)
        row.name:SetPoint("LEFT", row, "LEFT", 20, 0)
        row.name:SetJustifyH("LEFT")
        row:SetScript("OnClick", function(self)
            if self.lesson and self.open then school:Start(self.lesson) end
        end)
        row:SetScript("OnEnter", function(self)
            if self.open and not self.current then
                self.back:SetColorTexture(1, 1, 1, 0.08)
                self.back:Show()
            elseif self.lesson and not self.open then
                ns.ui.Tip(self, Lesson(self.lesson).name, "Finish " .. Lesson(self.lesson - 1).name .. " first.")
            end
        end)
        row:SetScript("OnLeave", function(self)
            GameTooltip:Hide()
            school:PaintPanel()
        end)
        panel.rows[index] = row
    end

    panel.task = Inter(panel, 10, true, TASK_INK)
    At(panel.task, X0 + 3, Y.task, "LEFT")
    panel.step = Inter(panel, 10, true, TITLE_INK)
    At(panel.step, X0 + 3, Y.step, "LEFT")
    panel.dots = {}
    for index = 1, 12 do
        local dot = panel:CreateTexture(nil, "ARTWORK")
        dot:SetSize(5, 5)
        parts.Art(dot, style.Icon("disc"))
        panel.dots[index] = dot
    end
    panel.hint = kit.Action(panel, "Hint", 48, BUTTON_H, kit.MALI)
    panel.hint:SetScript("OnClick", function() school:Hint() end)
    panel.restart = kit.Action(panel, "Restart", X1 - X0 - 54, BUTTON_H)
    panel.restart:SetScript("OnClick", function() school:Restart() end)
    panel.again = kit.Action(panel, "Hit me again", X1 - X0, BUTTON_H, kit.MALI)
    panel.again:SetScript("OnClick", function() school:OpenPuzzle(true) end)

    -- The plaques: Kibitz's medal and yours, where a player's turn light sits, and the names
    -- centred in the room beside them.
    local function Plaque(y)
        local plaque = { y = y }
        plaque.halo = panel:CreateTexture(nil, "BORDER")
        plaque.halo:SetSize(34, 34)
        At(plaque.halo, layout.sideX + 18, y + 22)
        plaque.halo:SetBlendMode("ADD")
        plaque.medal = panel:CreateTexture(nil, "ARTWORK")
        plaque.medal:SetSize(28, 28)
        At(plaque.medal, layout.sideX + 18, y + 22)
        plaque.title = kit.Text(panel, 9, false, TITLE_INK)
        plaque.name = kit.Text(panel, 16, false)
        plaque.name:SetWordWrap(false)
        plaque.name:SetWidth(X1 - X0 - 26)
        return plaque
    end
    panel.plaques = { top = Plaque(layout.plaques.top), bottom = Plaque(layout.plaques.bottom) }
    local middle = (layout.sideX + 36 + layout.sideX + layout.sideW - 4) / 2
    local top, bottom = panel.plaques.top, panel.plaques.bottom
    top.medal:SetSize(40, 40)
    top.title:SetText("GRANDMASTER")
    At(top.title, middle, top.y + 12)
    top.name:SetText("Kibitz")
    top.name:SetTextColor(KIBITZ[1], KIBITZ[2], KIBITZ[3])
    At(top.name, middle, top.y + 29)
    parts.Art(top.medal, style.MEDIA .. "chess\\school\\medal-kibitz")
    bottom.title:Hide()
    At(bottom.name, middle, bottom.y + 23)
    panel:SetScript("OnUpdate", function()
        local pulse = 0.3 + 0.2 * math.abs(math.sin(GetTime() * 2.5))
        for place, plaque in pairs(panel.plaques) do
            local turning = board.plaques[place].turning and school.awaiting ~= nil
            plaque.halo:SetShown(turning and true or false)
            plaque.halo:SetAlpha(pulse)
        end
    end)
    return panel
end

-- The window ----------------------------------------------------------------------------------

local MODERN_OPTIONS = { room = true, surface = true, set = true }

local function Build()
    local window = parts.Window(addonName .. "ChessSchool", 300, 300, "Chess School")
    tinsert(UISpecialFrames, addonName .. "ChessSchool")
    window.stage = CreateFrame("Frame", nil, window)
    window.board = chess.Board(window.stage)
    window.board.school = school
    window.chatPanel = CreateFrame("Frame", nil, window)
    window.chat = parts.ChatLog(window.chatPanel)
    window.chat:SetPoint("TOPLEFT", 8, -6)
    window.chat:SetPoint("BOTTOMRIGHT", -8, 6)
    window.status = parts.Text(window, "GameFontHighlight")
    window.actionKeys = {}

    -- The room, board and pieces, the same choices as a game's.
    window.gear = style.IconButton(window, "gear", 22, 14)
    window.gear:SetPoint("TOPRIGHT", -34, -8)
    window.menu = parts.Menu(window, window.gear)
    for _, option in ipairs(chess.options) do
        if MODERN_OPTIONS[option.key] then
            window.menu:AddDropdown(option.label, function()
                local list = {}
                for _, choice in ipairs(option.choices) do list[#list + 1] = { label = choice[2], value = choice[1] } end
                return list
            end, function() return ns.GameOption("chess", option.key) end, function(value)
                ns.SetGameOption("chess", option.key, value)
                window.menu:Refresh()
            end)
        end
    end
    window.menu:Finish()
    window.gear:HookScript("OnEnter", function(self) ns.ui.Tip(self, "Options", "Room, board and pieces") end)
    window.gear:HookScript("OnLeave", function() GameTooltip:Hide() end)

    window.layout = ns.fullwindow.Arrange(window, 0.6, 2.5)
    local naturalWidth, naturalHeight = window.layout:Natural()
    window:SetSize(naturalWidth, naturalHeight)
    local low, high = window.layout:Heights()
    parts.Resizable(window, "chess-school", { math.floor(naturalWidth * 0.6), low, math.floor(naturalWidth * 2.5), high },
        function(final) window.layout:Fit(final) end)
    window:HookScript("OnShow", function() window.layout:Fit(true) end)
    window:HookScript("OnHide", function() school:Stop() end)
    window.panel = Panel(window, window.board)
    window.layout:PlaceActions()
    style.Prime(window)
    return window
end

local window

local function Window()
    window = window or Build()
    return window
end

ns.Listen("MATCH", function()
    if window and window:IsShown() and window.board.state then
        window.board:Paint()
        school:PaintPanel()
    end
end)

-- Talking -----------------------------------------------------------------------------------

-- Kibitz's lines and actions, one after another, with a moment to read each line.
local queue, readyAt = {}, 0

local function Pace(line)
    return math.min(5.5, 1.2 + #line * 0.036)
end

-- The last line of every step: exactly what to do now, in the instruction colour.
local function Hex(v) return math.floor(v * 255 + 0.5) end
local INK_CODE = string.format("|cff%02x%02x%02x", Hex(TASK_INK[1]), Hex(TASK_INK[2]), Hex(TASK_INK[3]))
school.inkCode = INK_CODE
local function TurnLine(text)
    return INK_CODE .. text .. "|r"
end

local talker = CreateFrame("Frame")
talker:Hide()

-- An action with a wait holds the queue that long first, so a move Kibitz answers has
-- finished sliding before his answer starts.
local function Next()
    while #queue > 0 and GetTime() >= readyAt do
        local item = queue[1]
        if item.run and item.wait and not item.waited then
            item.waited = true
            readyAt = GetTime() + item.wait
        else
            table.remove(queue, 1)
            if item.line then
                window.chat:AddMessage(Words(item.line))
                readyAt = GetTime() + Pace(item.line)
            elseif item.turn then
                window.chat:AddMessage(TurnLine(item.turn))
                readyAt = GetTime() + Pace(item.turn)
            else
                item.run()
            end
        end
    end
    talker:SetShown(#queue > 0)
end
talker:SetScript("OnUpdate", Next)

function school:Say(lines)
    if type(lines) == "string" then lines = { lines } end
    for _, line in ipairs(lines or {}) do queue[#queue + 1] = { line = line } end
    talker:Show()
end

function school:Then(run, wait)
    queue[#queue + 1] = { run = run, wait = wait }
    talker:Show()
end

-- An instruction, in its own colour.
function school:Instruct(text)
    if text then
        queue[#queue + 1] = { turn = text }
        talker:Show()
    end
end

-- What the step wants you to do, said last.
function school:SayTurn()
    local step = self:Step()
    self:Instruct(step and step.turn)
end

-- Everything still waiting is said and done at once, when you've already moved.
function school:Hurry()
    readyAt = 0
    while #queue > 0 do
        local item = table.remove(queue, 1)
        if item.line then
            window.chat:AddMessage(Words(item.line))
        elseif item.turn then
            window.chat:AddMessage(TurnLine(item.turn))
        else
            item.run()
        end
    end
    talker:Hide()
end

local function Notice(text)
    window.chat:AddMessage("|cff9d9d9d" .. text .. "|r")
end

-- Thinking ----------------------------------------------------------------------------------

local thinker = CreateFrame("Frame")
thinker:Hide()
local BUDGET = 0.008
local Now = debugprofilestop and function() return debugprofilestop() / 1000 end or os.clock

thinker:SetScript("OnUpdate", function(self)
    local job = self.job
    if not job or job.token ~= school.token then
        self.job = nil
        self:Hide()
        return
    end
    local stop = Now() + BUDGET
    while job.routine do
        local ok, move = coroutine.resume(job.routine, job.copy, nil, job.level, coroutine.yield)
        if not ok then
            geterrorhandler()(move)
            job.routine = nil
        elseif coroutine.status(job.routine) == "dead" then
            job.routine, job.move = nil, move
        end
        if Now() > stop then break end
    end
    if not job.routine and GetTime() >= job.readyAt then
        self.job = nil
        self:Hide()
        if job.move then job.done(job.move) end
    end
end)

-- Kibitz finds a move with the engine, a beat later so it looks like thought.
function school:Think(level, done)
    window.status:SetText("Kibitz is thinking...")
    thinker.job = { token = self.token, routine = coroutine.create(chess.Bot), copy = chess.Lesson(chess.Fen(self.state)),
        level = level, done = done, readyAt = GetTime() + 0.9 }
    thinker:Show()
end

-- Lessons -----------------------------------------------------------------------------------

local function Present(canPlay)
    local self = school
    self.awaiting = canPlay or nil
    window.board:Update(self.state, self.side == "w" and 1 or 2, canPlay and true or false, self.shownResult)
end

-- A move on the board, written down and shown.
local function Move(uci, stay)
    local self = school
    local m, san = chess.LessonMove(self.state, uci, stay)
    self.shownResult = self.state.result
    Present(false)
    return m, san
end

function school:Step()
    return self.steps and self.steps[self.stepIndex]
end

function school:PaintTitle()
    local title
    if self.mode == "puzzle" then
        title = self.extra and "Daily Puzzle: one more" or "Daily Puzzle"
    else
        title = "Chess School: " .. Lesson(self.lessonIndex).title
    end
    style.SetText(window.title, title)
end

-- The step's piece, picked up for you so its moves show.
local function Pick()
    local name = school.state and teacher.Pick(school:Step(), school.state)
    if name then window.board:Pick(name) end
end

-- Waits for your move, or your tap, with the step's marks on the board.
function school:Await()
    local step = self:Step()
    self.snapshot = teacher.Snapshot(self.state)
    self.misses, self.hinted = 0, false
    self.wantsSquare = step.kind == "square"
    window.board:Teach(teacher.Teach(step, self.state))
    Present(not self.wantsSquare)
    if not self.wantsSquare then Pick() end
    window.status:SetText(step.task or "")
    self:PaintPanel()
    self:SayTurn()
end

-- A step that sets up a new position mid-lesson says its lead first and gives you a moment on
-- the old board, cleared of marks, before it changes.
function school:StartStep(index)
    self.token = (self.token or 0) + 1
    self.stepIndex, self.finished = index, false
    local step = self:Step()
    if index > 1 and step.lead then
        window.board:Teach(nil)
        Present(false)
        self:PaintPanel()
        self:Say(step.lead)
        local token = self.token
        return self:Then(function() if self.token == token then self:SetUp(step) end end, 0.6)
    end
    self:SetUp(step)
end

function school:SetUp(step)
    self.state = teacher.Position(step, self.state)
    self.shownResult = nil
    self.side = step.side or self.state.side
    self.moveCount = 0
    window.board:Teach(nil)
    Present(false)
    self:PaintPanel()
    self:Say(step.say)
    if step.pre then
        self:Then(function()
            local words = teacher.Words(self.state, step.pre)
            local _, san = Move(step.pre)
            self:Say(san .. ": " .. words .. ".")
        end, 0.6)
    end
    local token = self.token
    self:Then(function() if self.token == token then self:Await() end end)
end

-- The chat starts clean when you come in fresh or switch between the puzzle and the school.
local function Fresh(mode, clear)
    local shown = window and window:IsShown()
    Window():Show()
    if clear or not shown or school.mode ~= mode then window.chat:Clear() end
end

-- Kibitz plays a lesson's line through on the board while you watch, a move every couple of
-- seconds, with a line before each segment; then after().
local WATCH_PACE = 1.8
local function Watch(lines, after)
    local self = school
    local token, segments = self.token, teacher.Line(Lesson(self.lessonIndex))
    local function Play(s, i)
        if self.token ~= token then return end
        local segment = segments[s]
        if not segment then
            self.watching = nil
            self:PaintPanel()
            return after()
        end
        if i == 0 then
            self:Say(lines[s])
            return self:Then(function()
                if self.token ~= token then return end
                self.state, self.side, self.shownResult = chess.Lesson(segment.fen), segment.side, nil
                window.board:Teach(nil)
                Present(false)
                self:Then(function() Play(s, 1) end, WATCH_PACE)
            end, 0.4)
        end
        local uci = segment.moves[i]
        if not uci then return Play(s + 1, 0) end
        Move(uci)
        self:Then(function() Play(s, i + 1) end, WATCH_PACE)
    end
    self.watching = true
    window.status:SetText("Watch the line")
    self:PaintPanel()
    Play(1, 0)
end

function school:Start(index)
    self:Stop()
    Fresh("lesson", true)
    self.mode, self.lessonIndex, self.browse = "lesson", index, nil
    self.stepIndex, self.finished = 1, false
    local lesson = Lesson(index)
    self.steps = teacher.Steps(lesson)
    self.state = nil
    self:PaintTitle()
    Notice(lesson.title)
    self:Say(lesson.intro)
    if lesson.watch then
        -- The line's first position goes up at once, so the last lesson's board doesn't linger
        -- through the introduction.
        local first = teacher.Line(lesson)[1]
        self.state, self.side, self.shownResult = chess.Lesson(first.fen), first.side, nil
        window.board:Teach(nil)
        Present(false)
        self:PaintPanel()
        -- The line stays on the board until you click it to start learning.
        return Watch(lesson.watch, function()
            self:Say("That's the whole line.")
            self:Instruct("Click the board when you're ready to learn it.")
            self:Then(function()
                self.ready = true
                window.status:SetText("Click the board to start")
                self:PaintPanel()
            end)
        end)
    end
    self:StartStep(1)
end

function school:Ready()
    self.ready = nil
    self:Hurry()
    self:StartStep(1)
end

-- Opens the school where you left off.
function school.Open()
    school:Start(school.Current())
end

-- The chess help offers the school, except in the middle of your own game against a person.
local function AfterYourGame()
    local match, seat = ns.match.Current(), ns.match.MySeat()
    if not match or not seat or match.result or match.game ~= chess then return nil end
    local t = ns.tables.Get(match.tableId)
    for _, seated in ipairs(t and t.seats or {}) do
        if seated and not ns.IsMe(seated) and not ns.tables.IsBot(seated) then
            return "It'll be here after your game."
        end
    end
end

table.insert(chess.rules, 1, { "New to chess?",
    "Grandmaster Kibitz teaches it from the first move, at your own pace: how the pieces move, playing well, openings and checkmates.",
    button = { text = "Open the Chess School", run = school.Open, note = "Picks up where you left off.", wait = AfterYourGame } })

-- The daily puzzle, or with extra, one more from the spare set.
function school:OpenPuzzle(extra)
    self:Stop()
    Fresh("puzzle")
    local text
    if extra then
        local list = ns.chessPuzzles.extra
        text = list[math.random(#list)]
    else
        text = teacher.Daily(teacher.Today())
    end
    self.mode, self.extra, self.browse = "puzzle", extra and true or false, nil
    self.puzzle = teacher.Puzzle(text)
    self.steps = teacher.PuzzleSteps(self.puzzle)
    self.state = nil
    self:PaintTitle()
    local side = self.puzzle.fen:match(" ([wb]) ") == "w" and "White" or "Black"
    Notice(extra and "One more puzzle" or "Today's puzzle")
    local n = self.puzzle.n
    self:Say(side .. " to move, and there's a mate in " .. teacher.NUMBERS[n] .. "." .. (n > 1 and " Only one first move works." or ""))
    self:StartStep(1)
end

function school.OpenDaily()
    school:OpenPuzzle(false)
end

function school:Stop()
    self.token = (self.token or 0) + 1
    queue, readyAt = {}, 0
    talker:Hide()
    thinker.job = nil
    thinker:Hide()
    self.awaiting, self.wantsSquare, self.ready, self.watching = nil, false, nil, nil
end

-- The step is done: on to the next, or the lesson is.
function school:Advance()
    local token = self.token
    self:Then(function()
        if self.token ~= token then return end
        if self.stepIndex < #self.steps then
            self:StartStep(self.stepIndex + 1)
        else
            self:Finish()
        end
    end, 0.4)
end

function school:Finish()
    self.finished, self.awaiting = true, nil
    window.board:Teach(nil)
    Present(false)
    if self.mode == "puzzle" then
        if not self.extra then Solved() end
        local streak = school.Streak()
        self:Say(self.extra and "Solved! Want another?" or (streak > 1 and ("Solved! That's " .. streak .. " days in a row.")
            or "Solved! Come back tomorrow for a new one."))
        window.status:SetText("Solved!")
    else
        local index = self.lessonIndex
        local wasBadge = school.Badge()
        Progress().done[Lesson(index).id] = true
        ns.Notify("CHESSSCHOOL")
        local lesson = Lesson(index)
        local function Close()
            self:Say(lesson.outro)
            if index == GRADUATION then
                self:Say("Your pawn has reached the far side: it's a queen now. Graduate of my school!")
            elseif school.Badge() ~= wasBadge then
                self:Say("That's Part " .. lesson.part .. " done! Your badge is a " .. school.Badge() .. " now.")
            end
            if index < GRADUATION and school.Unlocked(index + 1) then
                self:Say("Next up: " .. Lesson(index + 1).name .. ". Press Next when you're ready.")
            end
            window.status:SetText("Lesson done!")
        end
        if lesson.watch then
            local lines = { "Once more, start to finish. Just watch." }
            for i = 2, #lesson.watch do lines[i] = lesson.watch[i] end
            self:Then(function() Watch(lines, Close) end, 0.8)
        else
            Close()
        end
    end
    self:PaintPanel()
end

-- Your move -------------------------------------------------------------------------------------

local function Lines(value, uci)
    if type(value) == "table" and value[1] == nil then return value[uci] or value[uci:sub(1, 4)] end
    return value
end

-- Kibitz's answer to your move, then the next step.
function school:Answer(step, uci)
    local reply = teacher.Reply(step, uci)
    local token = self.token
    local function Play(move)
        if self.token ~= token then return end
        local words = teacher.Words(self.state, move)
        local _, san = Move(move)
        self:Say(Lines(step.replySay, uci) or (san .. ": " .. words .. "."))
        self:Advance()
    end
    if reply == "bot" then
        self:Then(function() self:Think("normal", Play) end)
    elseif reply then
        self:Then(function() Play(reply) end, 0.5)
    else
        self:Advance()
    end
end

function school:Wrong(line)
    self.misses = self.misses + 1
    local step = self:Step()
    local answer = self.mode ~= "puzzle" and self.misses >= 2 and teacher.Answer(self.state, step)
    self:Say(line or "Not quite.")
    if answer then
        self:Say("Here's the move: " .. teacher.Words(self.state, answer) .. ".")
        local teach = teacher.Teach(step, self.state)
        teach.arrows[#teach.arrows + 1] = teacher.MoveArrow(answer)
        window.board:Teach(teach)
    end
    self:SayTurn()
    Present(true)
    Pick()
end

-- A finished game or mate step: a win moves on, anything else waits for Restart.
function school:GameOver(won, line)
    self.awaiting = nil
    Present(false)
    if won then
        self:Say(line)
        self:Say(self:Step().good)
        self:Advance()
    else
        self:Say(line)
        window.status:SetText("Press Restart to try again")
    end
end

-- Kibitz moves in a game or a mate step, and you move again.
function school:Reply()
    local step = self:Step()
    local token = self.token
    local function After(move)
        if self.token ~= token then return end
        local mine = self.side == "w" and "b" or "w"
        local took = #self.state.captured[mine]
        local words = teacher.Words(self.state, move)
        local _, san = Move(move)
        if step.kind == "mate" and #self.state.captured[mine] > took then
            return self:GameOver(false, "I took your piece! Keep it far from my king. Press Restart and try again.")
        end
        if step.game == "pawnwars" then
            if teacher.PawnWarsWinner(self.state) then
                return self:GameOver(false, "My pawn made it! Press Restart and try again. Look for a pawn I can't catch.")
            end
        elseif self.state.result then
            if self.state.result.reason == "checkmate" then
                return self:GameOver(false, "Checkmate. I got you this time. Look before every move, and try again.")
            end
            local graduated = step.game == "graduation"
            return self:GameOver(graduated, graduated and "A draw! That counts. Well played."
                or "That's a draw. Press Restart and try again.")
        end
        if step.game == "graduation" then
            self:Coach(san, words)
        end
        Present(true)
        window.status:SetText(step.task)
    end
    if step.game == "pawnwars" then
        self:Then(function() After(teacher.PawnWarsMove(self.state)) end, 0.7)
    else
        self:Then(function() self:Think(step.game == "graduation" and "easy" or (step.defend or "normal"), After) end)
    end
end

-- Kibitz's coaching in the graduation game, after his move.
function school:Coach(san, words)
    local threat = teacher.Hanging(chess.Lesson((chess.Fen(self.state):gsub(" [wb] ", " " .. (self.side == "w" and "b" or "w") .. " ", 1):gsub(" %a%d ", " - ", 1))), self.side)
    if threat and threat.square ~= self.warned then
        self.warned = threat.square
        self:Say(san .. ". Now look: your " .. threat.name .. " on " .. threat.square .. " is attacked and unguarded.")
    elseif self.state.inCheck then
        self:Say(san .. ", check. Run, block or take.")
    end
end

function school:Play(uci)
    if not self.awaiting then return end
    self:Hurry()
    local step = self:Step()
    local kind = step.kind or "move"
    if kind == "move" then
        local right, why = teacher.Judge(self.state, step, uci)
        if not right then return self:Wrong(why) end
        self.awaiting = nil
        window.board:Teach(nil)
        Move(uci, teacher.Stays(self.state, step))
        if step.good then self:Say(Lines(step.good, uci)) end
        return self:Answer(step, uci)
    elseif kind == "hunt" then
        Move(uci, true)
        window.board:Teach(nil)
        if teacher.Cleared(self.state, self.side) then
            self.awaiting = nil
            self:Say(step.good)
            return self:Advance()
        end
        Present(true)
        return Pick()
    elseif kind == "mate" then
        Move(uci)
        window.board:Teach(nil)
        self.moveCount = self.moveCount + 1
        local result = self.state.result
        if result and result.reason == "checkmate" then
            return self:GameOver(true, "Checkmate!")
        elseif result then
            return self:GameOver(false, "Stalemate! My king can't move but isn't in check, so it's a draw. Press Restart and leave him a square.")
        elseif self.moveCount >= 50 then
            return self:GameOver(false, "That's taking a while. Press Restart and try the method from the hint.")
        end
        self.awaiting = nil
        return self:Reply()
    elseif kind == "game" then
        local wasCastle = teacher.Words(self.state, uci):find("castles")
        Move(uci)
        window.board:Teach(nil)
        if step.game == "pawnwars" then
            if teacher.PawnWarsWinner(self.state) then return self:GameOver(true, "You made it to the far side!") end
        else
            local result = self.state.result
            if result then
                if result.reason == "checkmate" then return self:GameOver(true, "Checkmate! You beat me fair and square.") end
                return self:GameOver(true, "A draw! That counts. Well played.")
            end
            if wasCastle and not self.castled then
                self.castled = true
                self:Say("Castled. Your king's safe now.")
            end
            local loose = teacher.Hanging(self.state, self.side)
            if loose and loose.square ~= self.warned then
                self.warned = loose.square
                self:Say("Careful: your " .. loose.name .. " on " .. loose.square .. " can be taken for free.")
            end
        end
        self.awaiting = nil
        return self:Reply()
    end
end

function school:Square(name)
    if not self.awaiting and not self.wantsSquare then return end
    if not self.wantsSquare or self.finished then return end
    self:Hurry()
    local step = self:Step()
    if name == step.want then
        self.wantsSquare = false
        self.awaiting = nil
        window.board:Teach({ squares = { { name, "move" } } })
        self:Say(step.good)
        return self:Advance()
    end
    self.misses = self.misses + 1
    self:Say("That's " .. name .. ".")
    if self.misses >= 2 then
        window.board:Teach({ squares = { { step.want, "move" } } })
        self:Say("There it is, highlighted.")
    end
    self:SayTurn()
end

-- Hint, then the answer. When the lesson's done, the button goes on to the next.
function school:Hint()
    if self.finished then
        if self.mode == "lesson" and self.lessonIndex < GRADUATION then return self:Start(self.lessonIndex + 1) end
        return
    end
    local step = self:Step()
    if not step or not self.awaiting and not self.wantsSquare then return end
    self:Hurry()
    if self.hinted and (step.kind or "move") == "move" then
        local answer = teacher.Answer(self.state, step)
        if answer then
            local teach = teacher.Teach(step, self.state)
            teach.arrows[#teach.arrows + 1] = teacher.MoveArrow(answer)
            window.board:Teach(teach)
            self:Say("Here's the move: " .. teacher.Words(self.state, answer) .. ".")
            return
        end
    end
    self.hinted = true
    self:Say(step.hint or "Look at every check, capture and threat.")
end

-- Starts the step again from where it began; a finished lesson starts over.
function school:Restart()
    if self.finished then
        if self.mode == "lesson" then return self:Start(self.lessonIndex) end
        return self:OpenPuzzle(self.extra)
    end
    if not self.snapshot then return end
    self:Stop()
    self.state = teacher.Restore(self.snapshot)
    self.shownResult, self.moveCount, self.warned, self.castled = nil, 0, nil, nil
    self.token = (self.token or 0) + 1
    self:Await()
end

-- The panel -----------------------------------------------------------------------------------

function school:Browse(step)
    local part = (self.browse or Lesson(self.lessonIndex or 1).part) + step
    self.browse = math.max(1, math.min(#lessons.parts, part))
    self:PaintPanel()
end

-- The lessons of one part; graduation closes the last.
local function PartLessons(part)
    local list = {}
    for index, lesson in ipairs(lessons.list) do
        if lesson.part == part then list[#list + 1] = index end
    end
    if part == #lessons.parts then list[#list + 1] = GRADUATION end
    return list
end
school.PartLessons = PartLessons

function school:PaintPanel()
    if not window then return end
    local panel, board = window.panel, window.board
    local surface = board.surfaceKey or "starlight"
    local atlas = chess.Modern("parts-" .. surface)
    for _, piece in ipairs(panel.back) do
        parts.Art(piece, atlas)
        piece:SetTexCoord(piece.coords[1], piece.coords[2], piece.coords[3], piece.coords[4])
    end
    for _, plaque in pairs(panel.plaques) do
        parts.Art(plaque.halo, atlas)
        plaque.halo:SetTexCoord(0.25, 0.5, 0.75, 1)
    end
    local bottom = panel.plaques.bottom
    parts.Art(bottom.medal, style.MEDIA .. "chess\\school\\badge-" .. school.Badge())
    bottom.name:SetText(ns.FirstName(ns.player) or "You")
    bottom.name:SetTextColor(ns.ClassColor(ns.player))
    local puzzle = self.mode == "puzzle"
    panel.title:SetText(puzzle and "DAILY PUZZLE" or "CHESS SCHOOL")
    panel.left:SetShown(not puzzle)
    panel.right:SetShown(not puzzle)
    local rows = {}
    if puzzle then
        local p = self.puzzle
        panel.header:SetText("Mate in " .. teacher.NUMBERS[p.n or 2])
        rows[#rows + 1] = { text = (p.fen:match(" w ") and "White" or "Black") .. " to move" }
        rows[#rows + 1] = { text = "" }
        local streak = school.Streak()
        rows[#rows + 1] = { text = school.SolvedToday() and "Solved today" or "Today's not solved yet",
            done = school.SolvedToday() }
        rows[#rows + 1] = { text = "Streak: " .. streak .. (streak == 1 and " day" or " days") }
    else
        local part = self.browse or Lesson(self.lessonIndex).part
        self.browse = part
        local title = lessons.parts[part].title
        panel.header:SetText("Part " .. part .. ": " .. title)
        panel.left:SetEnabled(part > 1)
        panel.right:SetEnabled(part < #lessons.parts)
        panel.left:SetAlpha(part > 1 and 1 or 0.35)
        panel.right:SetAlpha(part < #lessons.parts and 1 or 0.35)
        for number, index in ipairs(PartLessons(part)) do
            rows[#rows + 1] = { lesson = index, number = number, text = Lesson(index).name, done = school.Done(index),
                current = index == self.lessonIndex, open = school.Unlocked(index) }
        end
    end
    for index, row in ipairs(panel.rows) do
        local info = rows[index]
        row:SetShown(info ~= nil)
        if info then
            row.lesson, row.open, row.current = info.lesson, info.open, info.current
            row.back:SetColorTexture(0.38, 0.27, 0.59, 1)
            row.back:SetShown(info.current and true or false)
            row.check:SetShown(info.done and true or false)
            row.number:SetText((info.number and not info.done) and tostring(info.number) or "")
            row.name:SetText(info.text)
            local ink = info.current and ROW_INK or ((info.done or info.open or puzzle) and DONE_INK or LOCKED_INK)
            row.name:SetTextColor(ink[1], ink[2], ink[3])
            row.number:SetTextColor(ink[1], ink[2], ink[3])
            if puzzle then
                row.name:ClearAllPoints()
                row.name:SetPoint("LEFT", row, "LEFT", info.done and 20 or 4, 0)
            else
                row.name:ClearAllPoints()
                row.name:SetPoint("LEFT", row, "LEFT", 20, 0)
            end
        end
    end
    local step = self:Step()
    panel.task:SetText(self.finished and (puzzle and "Solved!" or "Lesson done!")
        or (self.watching and "Watch the line") or (self.ready and "Click the board") or (step and step.task or ""))
    local total = self.steps and #self.steps or 0
    local showSteps = not puzzle and total > 1
    panel.step:SetShown(showSteps)
    panel.step:SetText(showSteps and ("Step " .. math.min(self.stepIndex or 1, total) .. " of " .. total) or "")
    for index, dot in ipairs(panel.dots) do
        local shown = showSteps and index <= total
        dot:SetShown(shown)
        if shown then
            dot:ClearAllPoints()
            dot:SetPoint("CENTER", board, "TOPLEFT", X1 - 3 - (total - index) * 7, -Y.step)
            local lit = index < (self.stepIndex or 1) or (self.finished and true)
            local now = index == self.stepIndex and not self.finished
            local c = (lit or now) and { 1, 0.78, 0.3 } or { 0.35, 0.3, 0.47 }
            dot:SetVertexColor(c[1], c[2], c[3], now and 0.75 or 1)
        end
    end
    -- Lessons: Hint and Restart side by side, Hint turning into Next when a lesson's done.
    -- Puzzles: Hint and Hit me again, one above the other.
    panel.hint:ClearAllPoints()
    panel.restart:ClearAllPoints()
    panel.again:ClearAllPoints()
    if puzzle then
        panel.task:ClearAllPoints()
        panel.task:SetPoint("LEFT", board, "TOPLEFT", X0 + 3, -Y.puzzleTask)
        panel.hint:SetWidth(X1 - X0)
        panel.hint:SetPoint("TOPLEFT", board, "TOPLEFT", X0, -Y.puzzleHint)
        panel.again:SetPoint("TOPLEFT", board, "TOPLEFT", X0, -Y.puzzleAgain)
        panel.again:Show()
        panel.restart:Hide()
        panel.hint:SetText("Hint")
        panel.hint:SetFill(kit.MALI)
    else
        panel.task:ClearAllPoints()
        panel.task:SetPoint("LEFT", board, "TOPLEFT", X0 + 3, -Y.task)
        panel.hint:SetWidth(48)
        panel.hint:SetPoint("TOPLEFT", board, "TOPLEFT", X0, -Y.buttons)
        panel.restart:SetPoint("TOPLEFT", board, "TOPLEFT", X0 + 54, -Y.buttons)
        panel.restart:Show()
        panel.again:Hide()
        local next = self.finished and self.lessonIndex < GRADUATION
        panel.hint:SetText(next and "Next" or "Hint")
        panel.hint:SetFill(next and kit.GO or kit.MALI)
    end
end

-- /mgg debug school: start the school over on this character, or open every lesson.
ns.debugCommands.school = function(args)
    local what = (args or ""):lower()
    if what == "reset" then
        ns.charDB.chessSchool = { done = {} }
        ns.Print("Chess school: back to the first lesson, as a new student.")
    elseif what == "unlock" then
        for index = 1, LESSONS - 1 do Progress().done[Lesson(index).id] = true end
        ns.Print("Chess school: every lesson is open, and graduation is next.")
    else
        return ns.Print("Chess school: /mgg debug school reset (start over) or unlock (open every lesson)")
    end
    if window and window:IsShown() then
        if school.mode == "lesson" then school.browse = nil end
        school:PaintPanel()
    end
    ns.Notify("CHESSSCHOOL")
end
