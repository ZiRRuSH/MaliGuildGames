local _, ns = ...
local style, parts = ns.style, ns.parts
local greedle = ns.games.greedle

local WIDTH, HEIGHT = 500, 340
local SCORE_WIDTH = 176
local DIE, SMALL = 50, 28
local TRAY_WIDTH, TRAY_HEIGHT = 292, 212
local TUMBLE = 0.5

greedle.options = {
    { key = "hints", label = "Show which dice can score", default = true },
    { key = "dice", label = "Dice style", default = "classic",
        choices = { { "classic", "Classic" }, { "bone", "Tavern Bone" }, { "shard", "Mali Shard" },
            { "arcane", "Arcane" }, { "fel", "Fel" } } },
    { key = "surface", label = "Table surface", default = "felt-green", choices = ns.SurfaceChoices() },
    { key = "tumble", label = "Tumble the dice when they roll", default = true },
}

local function Face(texture, value)
    parts.Art(texture, style.MEDIA .. "dice\\" .. ns.GameOption("greedle", "dice") .. "-" .. value)
end

local function Name(state, seat, t)
    local name = t and t.seats[seat]
    if not name then
        return "Seat " .. seat
    end
    return ns.IsMe(name) and "You" or ns.FirstName(name)
end

-- On the scoreboard everyone goes by their character's first name, yours marked.
local function ScoreName(seat, t)
    local name = t and t.seats[seat]
    if not name then
        return "Seat " .. seat
    end
    local accent = parts.Legible(style.Color("accent"))
    return ns.FirstName(name) .. (ns.IsMe(name)
        and string.format(" |cff%02x%02x%02x(you)|r", accent[1] * 255, accent[2] * 255, accent[3] * 255) or "")
end

-- Dice that could be part of some keep: 1s, 5s, three or more of a kind,
-- or every die when the whole roll is a straight or three pairs.
local function Keepable(dice)
    local counts = { 0, 0, 0, 0, 0, 0 }
    for _, v in ipairs(dice) do counts[v] = counts[v] + 1 end
    local whole = #dice == 6 and greedle.Score(dice) ~= nil
    local keep = {}
    for i, v in ipairs(dice) do
        keep[i] = whole or v == 1 or v == 5 or counts[v] >= 3
    end
    return keep
end

local COUNT_WORDS = { "A single", "Two", "Three", "Four", "Five", "Six" }

-- Why a pick doesn't score, naming the dice at fault.
local function Why(values)
    local counts = { 0, 0, 0, 0, 0, 0 }
    for _, v in ipairs(values) do counts[v] = counts[v] + 1 end
    for face = 2, 6 do
        if face ~= 5 and counts[face] > 0 and counts[face] < 3 then
            local word = COUNT_WORDS[counts[face]]
            return word .. " " .. face .. (counts[face] > 1 and "s don't" or " doesn't")
                .. " score. Keep 1s, 5s, or three or more of a kind."
        end
    end
    return "Every die you keep has to score."
end

local function Thousands(n)
    local text = tostring(math.floor(n))
    while true do
        local changed
        text, changed = text:gsub("^(%d+)(%d%d%d)", "%1,%2")
        if changed == 0 then return text end
    end
end

function greedle.Board(parent)
    local board = CreateFrame("Frame", nil, parent)
    board:SetSize(WIDTH, HEIGHT)
    board.width, board.height = WIDTH, HEIGHT
    style.Panel(board, 0.7)

    -- Scoreboard: every seat, with the player to move marked.
    local scores = CreateFrame("Frame", nil, board)
    scores:SetPoint("TOPLEFT", 12, -12)
    scores:SetSize(SCORE_WIDTH, HEIGHT - 24)
    style.Panel(scores, 0.5)
    board.target = parts.Text(scores, "GameFontNormalSmall")
    board.target:SetPoint("TOPLEFT", 10, -8)
    board.target:SetText("First to " .. Thousands(greedle.TARGET))
    board.rows = {}
    for seat = 1, 6 do
        local row = CreateFrame("Frame", nil, scores)
        row:SetSize(SCORE_WIDTH - 12, 30)
        row:SetPoint("TOPLEFT", 6, -28 - (seat - 1) * 32)
        row.mark = row:CreateTexture(nil, "BACKGROUND")
        row.mark:SetAllPoints()
        row.avatar = parts.Avatar(row, 22)
        row.avatar:SetPoint("LEFT", 4, 0)
        row.name = parts.Text(row, "GameFontHighlightSmall")
        row.name:SetPoint("LEFT", 32, 0)
        row.name:SetWidth(96)
        row.name:SetWordWrap(false)
        row.score = parts.Text(row, "GameFontHighlight")
        row.score:SetPoint("RIGHT", -6, 0)
        row.score:SetJustifyH("RIGHT")
        board.rows[seat] = row
    end

    -- The table: whose turn, the dice just rolled, the ones set aside.
    local left = 12 + SCORE_WIDTH + 14
    local trayWidth = WIDTH - left - 12
    board.turn = parts.Text(board, "GameFontHighlight")
    board.turn:SetPoint("TOPLEFT", left, -16)
    board.turn:SetWidth(trayWidth)
    board.turn:SetJustifyH("LEFT")
    board.news = parts.Text(board, "GameFontHighlightSmall")
    board.news:SetPoint("TOPLEFT", left, -38)
    board.news:SetWidth(trayWidth)
    board.news:SetJustifyH("LEFT")

    local tray = ns.SurfaceTray(board, TRAY_WIDTH, TRAY_HEIGHT)
    tray:SetPoint("TOPLEFT", left - 6, -56)
    board.tray = tray
    local gridLeft = (TRAY_WIDTH - (3 * DIE + 2 * 22)) / 2
    local shadow = style.MEDIA .. "surfaces\\die-shadow"

    board.dice = {}
    for i = 1, 6 do
        local die = CreateFrame("Button", nil, tray)
        die:SetSize(DIE, DIE)
        local column, row = (i - 1) % 3, math.floor((i - 1) / 3)
        die:SetPoint("TOPLEFT", gridLeft + column * (DIE + 22), -14 - row * (DIE + 16))
        die.shadow = die:CreateTexture(nil, "BACKGROUND", nil, -8)
        die.shadow:SetPoint("CENTER", 2, -3)
        die.shadow:SetSize(DIE + 12, DIE + 12)
        parts.Art(die.shadow, shadow)
        die.face = die:CreateTexture(nil, "ARTWORK")
        die.face:SetAllPoints()
        die.pick = die:CreateTexture(nil, "OVERLAY")
        die.pick:SetPoint("CENTER")
        die.pick:SetSize(DIE + 8, DIE + 8)
        parts.Art(die.pick, style.Icon("frame-die"))
        die.pick:Hide()
        die.hint = die:CreateTexture(nil, "BACKGROUND")
        die.hint:SetPoint("CENTER")
        die.hint:SetSize(DIE + 8, DIE + 8)
        parts.Art(die.hint, style.Icon("frame-die"))
        die.hint:Hide()
        die.index = i
        die:SetScript("OnClick", function(self) board:Toggle(self.index) end)
        board.dice[i] = die
    end

    local shelfLeft = (TRAY_WIDTH - (6 * SMALL + 5 * 6)) / 2
    board.shelfLabel = parts.Text(tray, "GameFontNormalSmall")
    board.shelfLabel:SetPoint("TOPLEFT", shelfLeft, -150)
    board.shelf = {}
    for i = 1, 6 do
        local die = tray:CreateTexture(nil, "ARTWORK")
        die:SetSize(SMALL, SMALL)
        die:SetPoint("TOPLEFT", shelfLeft + (i - 1) * (SMALL + 6), -168)
        die.shadow = tray:CreateTexture(nil, "BORDER")
        die.shadow:SetPoint("CENTER", die, "CENTER", 1, -2)
        die.shadow:SetSize(SMALL + 6, SMALL + 6)
        parts.Art(die.shadow, shadow)
        board.shelf[i] = die
    end

    board.selected = parts.Text(board, "GameFontHighlightSmall")
    board.selected:SetPoint("TOPLEFT", left, -276)
    board.roll = parts.Button(board, "Roll", 132)
    board.roll:SetPoint("BOTTOMLEFT", left, 14)
    style.SetButtonActive(board.roll, true)
    board.roll:SetScript("OnClick", function() board:Act("r") end)
    board.bank = parts.Button(board, "Bank", 132)
    board.bank:SetPoint("LEFT", board.roll, "RIGHT", 10, 0)
    board.bank:SetScript("OnClick", function() board:Act("b") end)

    board.picked = {}

    local function Picks()
        local picks, values = "", {}
        for i = 1, #board.state.dice do
            if board.picked[i] then
                picks = picks .. i
                values[#values + 1] = board.state.dice[i]
            end
        end
        return picks, values
    end

    function board:Toggle(index)
        local state = self.state
        if not self.canPlay or not state.rolled or not state.dice[index] then
            return
        end
        self.picked[index] = not self.picked[index] or nil
        self:Paint()
    end

    function board:Act(kind)
        local state = self.state
        if not self.canPlay then
            return
        end
        if not state.rolled then
            ns.match.Play("r")
            return
        end
        local picks, values = Picks()
        if #values > 0 and greedle.Score(values) then
            self.picked = {}
            ns.match.Play("k" .. picks .. kind)
        end
    end

    function board:Paint()
        local state = self.state
        if not state then
            return
        end
        local t = self.table
        self.tray:Apply(ns.GameOption("greedle", "surface"))
        local accent = parts.Legible(style.Color("accent"))
        local secondary = parts.Legible(style.Color("secondary"))
        for seat, row in ipairs(self.rows) do
            local seated = seat <= state.seats and t and t.seats[seat]
            local playing = state.scores[seat] ~= nil
            row:SetShown(seat <= state.seats and (playing or seated) and true or false)
            row.avatar:SetPlayer(seated or nil)
            style.SetText(row.name, ScoreName(seat, t))
            row.name:SetAlpha(playing and 1 or 0.45)
            row.score:SetText(playing and Thousands(state.scores[seat]) or "left")
            local current = state.turn == seat and not state.result
            local won = state.result and state.result.winner == seat
            row.mark:SetColorTexture(accent[1], accent[2], accent[3], (current or won) and 0.18 or 0)
            row.score:SetTextColor((current or won) and accent[1] or 0.9, (current or won) and accent[2] or 0.88,
                (current or won) and accent[3] or 0.84)
        end
        if state.result then
            self.turn:SetText("Game over")
        elseif self.canPlay then
            self.turn:SetText(state.turnScore > 0 and ("Your turn: " .. Thousands(state.turnScore) .. " so far") or "Your turn")
        else
            local name = Name(state, state.turn, t)
            self.turn:SetText(name .. (state.turnScore > 0 and (": " .. Thousands(state.turnScore) .. " so far") or "'s turn"))
        end
        local last = state.last
        if last and last.kind == "bust" then
            self.news:SetText("|cffff8a6a" .. Name(state, last.seat, t) .. " got greedy and lost " .. Thousands(last.points) .. "!|r")
        elseif last and last.kind == "bank" then
            self.news:SetText(Name(state, last.seat, t) .. " banked " .. Thousands(last.points) .. ".")
        else
            self.news:SetText("")
        end
        -- A bust leaves the losing roll on the table until the next player rolls.
        local showing = state.dice
        if #showing == 0 and last and last.kind == "bust" then
            showing = last.dice
        end
        local tumbling = self.tumbleUntil and GetTime() < self.tumbleUntil
        local keepable = (self.canPlay and state.rolled and ns.GameOption("greedle", "hints")) and Keepable(state.dice) or {}
        for i, die in ipairs(self.dice) do
            local value = showing[i]
            die:SetShown(value ~= nil)
            if value then
                Face(die.face, tumbling and math.random(6) or value)
                local faded = #state.dice == 0 and not state.result
                die.face:SetAlpha(faded and 0.45 or 1)
                die.shadow:SetAlpha(faded and 0.3 or 1)
                die.pick:SetVertexColor(accent[1], accent[2], accent[3], 0.95)
                die.pick:SetShown(self.picked[i] and not tumbling or false)
                die.hint:SetVertexColor(secondary[1], secondary[2], secondary[3], 0.5)
                die.hint:SetShown(keepable[i] and not self.picked[i] and not tumbling or false)
            end
        end
        self.shelfLabel:SetText(#state.kept > 0 and "Set aside this turn" or "")
        for i, die in ipairs(self.shelf) do
            local value = state.kept[i]
            die:SetShown(value ~= nil)
            die.shadow:SetShown(value ~= nil)
            if value then Face(die, value) end
        end
        local picks, values = Picks()
        local points = #values > 0 and greedle.Score(values)
        local canAct = self.canPlay and not tumbling
        if not state.rolled then
            self.roll:SetText(state.kept and #state.kept > 0 and "Roll" or "Roll the dice")
            self.roll:SetEnabled(canAct or false)
            self.bank:SetText("Bank")
            self.bank:SetEnabled(false)
            self.selected:SetText(self.canPlay and "" or "")
        else
            local left = 6 - #state.kept - #values
            self.roll:SetText(left == 0 and "Hot dice! Roll 6" or ("Roll " .. (left > 0 and left or 6)))
            self.roll:SetEnabled(canAct and points and true or false)
            self.bank:SetText(points and ("Bank " .. Thousands(state.turnScore + points)) or "Bank")
            self.bank:SetEnabled(canAct and points and true or false)
            if not self.canPlay then
                self.selected:SetText("")
            elseif #values == 0 then
                self.selected:SetText("Pick the dice to keep.")
            elseif points then
                self.selected:SetText("|cff" .. string.format("%02x%02x%02x", secondary[1] * 255, secondary[2] * 255, secondary[3] * 255)
                    .. "Keeping " .. Thousands(points) .. "|r")
            else
                self.selected:SetText("|cffff8a6a" .. Why(values) .. "|r")
            end
        end
    end

    board:SetScript("OnUpdate", function(self)
        if self.tumbleUntil then
            if GetTime() >= self.tumbleUntil then
                self.tumbleUntil = nil
            end
            self:Paint()
        end
    end)

    function board:Update(state, mine, canPlay, result)
        local key = state.rng .. ":" .. #state.dice .. ":" .. #state.kept
        if key ~= self.rollKey then
            self.picked = {}
            if self.rollKey and #state.dice > 0 and ns.GameOption("greedle", "tumble") then
                self.tumbleUntil = GetTime() + TUMBLE
            end
            self.rollKey = key
        end
        self.state, self.mine, self.canPlay, self.result = state, mine, canPlay, result
        local match = ns.match.Current()
        self.table = match and ns.tables.Get(match.tableId)
        self:Paint()
    end

    parts.OnRepaint(function() board:Paint() end)
    return board
end
