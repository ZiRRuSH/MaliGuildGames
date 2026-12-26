local _, ns = ...
local style, parts, cards = ns.style, ns.parts, ns.cards

-- Pieces every game table shares: nameplates with a ring and initial, and
-- floating words that drift up over the table.
local kit = {}
ns.tablekit = kit

kit.GOLD = { 0.95, 0.78, 0.35 }
kit.DARK = { 0.055, 0.043, 0.07 }
kit.EDGE = { 0.27, 0.235, 0.35 }
local GOLD, DARK, EDGE = kit.GOLD, kit.DARK, kit.EDGE
local RISE, HOLD, FADE, WIN_HOLD = 6, 0.9, 0.5, 1.6
local JESTER_COLORS = { { 0.67, 0.83, 0.45 }, { 0.96, 0.55, 0.73 }, { 0.25, 0.78, 0.92 }, { 1, 0.49, 0.04 },
    { 1, 0.82, 0 } }

-- A seat's nameplate color: the player's class color, or one of Jester's own.
-- jester: Jester plays this seat at a guild table, where it has no name.
function kit.SeatColor(t, seat, jester)
    local name = t and t.seats[seat]
    if jester or (name and ns.tables.IsBot(name)) then return JESTER_COLORS[(seat - 2) % #JESTER_COLORS + 1] end
    return { ns.ClassColor(name) }
end

-- A card table in the room the player picked, with its table and deck, and the
-- deck to deal. Without masks the room can't frame the oval table, so none shows.
function kit.Dress(board, gameId)
    local roomKey, look, felt, deck = cards.Chosen(gameId)
    local open = roomKey ~= "plain" and board.felt.mask ~= nil
    if not open then roomKey = nil end
    if board.roomKey ~= (roomKey or "") then
        board.roomKey = roomKey or ""
        board.room:Apply(roomKey)
    end
    if board.maliFill then board.maliFill:SetShown(not open) end
    board.felt:Apply(look, felt, open)
    return deck
end

-- Placing by the board's own measurements, from its top left, and layers
-- stacked above it.
function kit.Placing(board)
    local function At(region, x, y, point)
        region:ClearAllPoints()
        region:SetPoint(point or "CENTER", board, "TOPLEFT", x, -y)
    end
    local function Layer(level)
        local frame = CreateFrame("Frame", nil, board)
        frame:SetAllPoints()
        frame:SetFrameLevel(board:GetFrameLevel() + level)
        return frame
    end
    return At, Layer
end

-- A button you can feel: shaded, edged and shadowed, it lights up under the
-- mouse and sinks a little when pressed.
function kit.Button(parent, label, w, h, fill, size)
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(w, h)
    button.fillColor = fill
    button.shadow = cards.Rounded(button, "button-shadow", 12, "BACKGROUND", -8, { 6, 4, 6, 9 })
    button.shadow:SetColor(0, 0, 0, 0.75)
    button.glow = cards.Rounded(button, "button-shadow", 12, "BACKGROUND", -7, { 7, 7, 7, 7 })
    button.fill = cards.Rounded(button, "button", 8, "BACKGROUND", 0)
    button.edge = cards.Rounded(button, "round-edge", 8, "BORDER", 0)
    button.label = kit.Text(button, size, false, { 1, 0.98, 0.95 })
    button.label:SetPoint("CENTER", 0, 0)
    button.label:SetText(label)
    button.small = kit.Text(button, 10, false, { 1, 0.95, 0.88 })
    button.small:Hide()

    function button:Refresh()
        local c, live = self.fillColor, self:IsEnabled()
        local r, g, b = c[1], c[2], c[3]
        if not live then
            local grey = (r + g + b) / 3 * 0.7 + 0.06
            r, g, b = grey, grey, grey
        elseif self.pressed then
            r, g, b = r * 0.78, g * 0.78, b * 0.78
        elseif self.hover then
            r, g, b = math.min(1, r * 1.22 + 0.04), math.min(1, g * 1.22 + 0.04), math.min(1, b * 1.22 + 0.04)
        end
        self.fill:SetColor(r, g, b, 1)
        self.edge:SetColor(math.min(1, r * 1.7 + 0.18), math.min(1, g * 1.7 + 0.16), math.min(1, b * 1.7 + 0.14),
            live and 0.95 or 0.5)
        self.glow:SetColor(math.min(1, c[1] * 2 + 0.2), math.min(1, c[2] * 2 + 0.2), math.min(1, c[3] * 2 + 0.2),
            (live and self.hover) and 0.5 or 0)
        local sink = self.pressed and live and -1 or 0
        if self.small:IsShown() then
            cards.CapTop(self.small, "TOP", 0, 5 - sink)
            cards.CapTop(self.label, "TOP", 0, 15 - sink)
        else
            self.label:ClearAllPoints()
            self.label:SetPoint("CENTER", 0, sink)
        end
        self.label:SetAlpha(live and 1 or 0.6)
        self.small:SetAlpha(live and 1 or 0.6)
    end

    button:SetScript("OnEnter", function(self) self.hover = true self:Refresh() end)
    button:SetScript("OnLeave", function(self) self.hover, self.pressed = false, false self:Refresh() end)
    button:SetScript("OnMouseDown", function(self) self.pressed = true self:Refresh() end)
    button:SetScript("OnMouseUp", function(self) self.pressed = false self:Refresh() end)

    -- A word alone, or a small word over a big amount: "Raise to" over 196.
    function button:SetLabel(word, amount)
        if amount then
            self.small:SetText(word)
            self.small:Show()
            self.label:SetText(amount)
        else
            self.small:Hide()
            self.label:SetText(word)
        end
        self:Refresh()
    end

    function button:SetLive(on)
        self:SetEnabled(on and true or false)
        self:Refresh()
    end

    button:Refresh()
    return button
end

-- Colours for the buttons outside the games: go, Mali purple, stop, and plain.
kit.GO, kit.MALI, kit.STOP, kit.PLAIN = { 0.16, 0.4, 0.23 }, { 0.36, 0.22, 0.53 }, { 0.45, 0.15, 0.15 }, { 0.2, 0.17, 0.26 }

-- The game button for the lobby and table windows: its text and enabled state
-- set the usual way, and its colour changed with SetFill.
function kit.Action(parent, label, w, h, fill)
    local button = kit.Button(parent, label, w, h or 26, fill or kit.PLAIN, 12)
    local enable = button.SetEnabled
    function button:SetEnabled(on)
        enable(self, on)
        self:Refresh()
    end
    function button:SetText(text) self:SetLabel(text) end
    function button:GetText() return self.label:GetText() end
    function button:SetFill(color)
        self.fillColor = color
        self:Refresh()
    end
    return button
end

function kit.Text(parent, size, outline, color)
    local text = cards.Text(parent, size, outline)
    if color then text:SetTextColor(color[1], color[2], color[3]) end
    return text
end

-- Logs ------------------------------------------------------------------------

-- The colour code still open at the end of a piece of text, if any.
local function OpenColor(text)
    local open
    for at, kind in text:gmatch("()|([cr])") do
        open = kind == "c" and text:sub(at, at + 9) or nil
    end
    return open
end

-- An entry as the lines it takes at this width: a long one breaks between
-- words and carries on indented, its colours carried across the break.
function kit.Wrap(measure, text, width)
    measure:SetText(text)
    if measure:GetStringWidth() <= width then return { text } end
    local lines, line = {}, ""
    for word in text:gmatch("%S+") do
        local trial = line == "" and word or line .. " " .. word
        measure:SetText(trial)
        if line ~= "" and measure:GetStringWidth() > width then
            local open = OpenColor(line)
            lines[#lines + 1] = open and line .. "|r" or line
            line = "   " .. (open or "") .. word
        else
            line = trial
        end
    end
    lines[#lines + 1] = line
    return lines
end

-- A log's lines show its newest entries, the newest at the bottom, fading
-- upwards. Entries show whole, so one too long for a line takes two.
function kit.LogLines(log, size, color)
    log.measure = kit.Text(log, size, false)
    log.measure:Hide()
    local line = kit.Text(log, size, false, color)
    line:SetJustifyH("LEFT")
    line:SetWordWrap(false)
    return line
end

function kit.PaintLog(log, history, width)
    local lines, shown = log.lines, {}
    for index = #history, 1, -1 do
        local parts = kit.Wrap(log.measure, history[index], width)
        if #shown + #parts > #lines then
            if #shown == 0 then
                for i = #lines, 1, -1 do table.insert(shown, 1, parts[i]) end
            end
            break
        end
        for i = #parts, 1, -1 do table.insert(shown, 1, parts[i]) end
    end
    local count = #lines
    for i, line in ipairs(lines) do
        line:SetText(shown[#shown - count + i] or "")
        line:SetAlpha(0.45 + 0.55 * i / count)
    end
end

function kit.Panel(frame, corner)
    frame.fill = cards.Rounded(frame, "round", corner, "BACKGROUND", 0)
    frame.fill:SetColor(DARK[1], DARK[2], DARK[3], 0.92)
    frame.edge = cards.Rounded(frame, "round-edge", corner, "BORDER", 0)
    frame.edge:SetColor(EDGE[1], EDGE[2], EDGE[3], 1)
end

function kit.Pill(parent, w, h, size)
    local pill = CreateFrame("Frame", nil, parent)
    pill:SetSize(w, h)
    pill.fill = cards.Rounded(pill, "round", math.floor(h / 2), "ARTWORK", 0)
    pill.text = kit.Text(pill, size, false, { 1, 0.96, 0.94 })
    pill.text:SetPoint("CENTER", 0, 0)
    return pill
end

-- A player's nameplate: a colored ring with their initial, their name, and a
-- gold line under it for whatever the game counts. plate.top sits above the
-- turn outline, for marks like the crown and a tag.
function kit.Plate(parent, width, height)
    local plate = CreateFrame("Frame", nil, parent)
    plate:SetSize(width, height)
    kit.Panel(plate, 10)
    plate.turn = CreateFrame("Frame", nil, plate)
    plate.turn:SetPoint("TOPLEFT", -5, 5)
    plate.turn:SetPoint("BOTTOMRIGHT", 5, -5)
    plate.turn.ring = cards.Rounded(plate.turn, "round-glow", 13, "OVERLAY", 0)
    plate.turn.ring:SetColor(GOLD[1], GOLD[2], GOLD[3], 1)
    plate.ring = plate:CreateTexture(nil, "ARTWORK", nil, 0)
    plate.ring:SetSize(30, 30)
    plate.ring:SetPoint("LEFT", 7, 0)
    parts.Art(plate.ring, style.MEDIA .. "cards\\dot")
    plate.disc = plate:CreateTexture(nil, "ARTWORK", nil, 1)
    plate.disc:SetSize(25, 25)
    plate.disc:SetPoint("CENTER", plate.ring, "CENTER", 0, 0)
    parts.Art(plate.disc, style.MEDIA .. "cards\\dot")
    plate.disc:SetVertexColor(DARK[1], DARK[2], DARK[3], 1)
    plate.letter = kit.Text(plate, 14, false)
    plate.letter:SetPoint("CENTER", plate.ring, "CENTER", 0, 0)
    plate.name = kit.Text(plate, 13, false, { 0.94, 0.92, 0.88 })
    cards.CapTop(plate.name, "TOPLEFT", 45, 10)
    plate.name:SetWidth(width - 76)
    plate.name:SetJustifyH("LEFT")
    plate.name:SetWordWrap(false)
    plate.detail = kit.Text(plate, 12, false, GOLD)
    cards.CapTop(plate.detail, "TOPLEFT", 45, 25)
    plate.detail:SetWidth(width - 104)
    plate.detail:SetJustifyH("LEFT")
    plate.detail:SetWordWrap(false)
    plate.top = CreateFrame("Frame", nil, plate)
    plate.top:SetAllPoints()
    plate.top:SetFrameLevel(plate.turn:GetFrameLevel() + 1)
    plate.crown = plate.top:CreateTexture(nil, "OVERLAY", nil, 2)
    cards.WearCrown(plate.crown, plate.ring, 30)
    plate.tag = kit.Pill(plate.top, 50, 17, 10)
    plate.tag:SetPoint("BOTTOMRIGHT", plate, "BOTTOMRIGHT", -7, 6)
    plate.clock = plate.top:CreateTexture(nil, "OVERLAY", nil, 1)
    plate.clock:SetPoint("BOTTOMLEFT", plate, "BOTTOMLEFT", 10, 3)
    plate.clock:SetHeight(3)
    plate.clock:Hide()

    -- A plate that fades or comes back gets its words drawn afresh: the game
    -- can drop a line of text and not redraw it while it stays the same.
    function plate:Fresh(look)
        if self.look ~= look then
            self.look = look
            self.name:SetText("")
            self.detail:SetText("")
        end
    end

    function plate:SetPlayer(label, color)
        self.ring:SetVertexColor(color[1], color[2], color[3], 1)
        local initial = ns.Initial(label)
        self.letter:SetText(initial)
        cards.CenterLetter(self.letter, self.ring, initial)
        self.letter:SetTextColor(color[1], color[2], color[3])
        self.name:SetText(label)
    end

    function plate:SetTag(text, color)
        self.tag:SetShown(text ~= nil)
        if text then
            self.tag.text:SetText(text)
            self.tag.fill:SetColor(color[1], color[2], color[3], color[4] or 0.95)
        end
    end

    -- Time left to act, draining along the bottom; red for the last ten seconds.
    function plate:SetClock(left, limit)
        if not left then
            self.clock:Hide()
            return
        end
        self.clock:SetWidth(math.max(1, (width - 20) * left / limit))
        if left <= 15 then
            self.clock:SetColorTexture(0.92, 0.3, 0.26, 0.55 + 0.4 * math.abs(math.sin(GetTime() * 5)))
        else
            self.clock:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.85)
        end
        self.clock:Show()
    end

    return plate
end

-- Floating words over the table: what a player just did, or what they won.
-- Positions are measured from anchor's top left.
function kit.Floats(layer, anchor)
    local floats = { list = {} }
    local pool = {}

    local function Place(frame, x, y)
        frame:ClearAllPoints()
        frame:SetPoint("CENTER", anchor, "TOPLEFT", x, -y)
    end

    -- A player's newer words replace their last ones; a win pushes them up instead.
    function floats:Add(key, text, color, big, x, y, start)
        local entry
        for _, spare in ipairs(pool) do
            if not spare.busy then entry = spare break end
        end
        if not entry then
            entry = { glide = cards.Glide(layer), plain = cards.Text(layer, 18, true) }
            entry.plain:SetJustifyH("CENTER")
            entry.glide:Hide()
            entry.plain:Hide()
            pool[#pool + 1] = entry
        end
        -- Letter pictures glide between pixels; a name the sheets can't spell
        -- falls back to ordinary text.
        local size = big == "huge" and 40 or (big and 24 or 18)
        if entry.glide:SetText(text, size) then
            entry.text = entry.glide
            entry.plain:Hide()
        else
            entry.text = entry.plain
            entry.glide:Hide()
            cards.Letter(entry.plain, size, true)
            entry.plain:SetText(text)
        end
        local list = self.list
        for i = #list, 1, -1 do
            local other = list[i]
            if other.key == key then
                if big or other.big then
                    other.lift = other.lift + (big == "huge" and 46 or (big and 28 or 22))
                else
                    other.text:Hide()
                    other.busy = false
                    table.remove(list, i)
                end
            end
        end
        entry.busy, entry.key, entry.start, entry.lift, entry.lifted, entry.big = true, key, start, 0, 0, big
        entry.hold = big and WIN_HOLD or HOLD
        entry.text:SetTextColor(color[1], color[2], color[3])
        entry.text:SetAlpha(0)
        entry.x, entry.y = x, y
        Place(entry.text, x, y)
        entry.text:Show()
        list[#list + 1] = entry
    end

    function floats:Drop(key)
        for i = #self.list, 1, -1 do
            if self.list[i].key == key then
                self.list[i].text:Hide()
                self.list[i].busy = false
                table.remove(self.list, i)
            end
        end
    end

    function floats:Clear()
        for i = #self.list, 1, -1 do
            self.list[i].text:Hide()
            self.list[i].busy = false
            self.list[i] = nil
        end
    end

    function floats:Step(now, elapsed)
        local list = self.list
        for i = #list, 1, -1 do
            local entry = list[i]
            local t = now - entry.start
            if t >= entry.hold + FADE then
                entry.text:Hide()
                entry.busy = false
                table.remove(list, i)
            elseif t >= 0 then
                entry.lifted = entry.lifted + (entry.lift - entry.lifted) * math.min(1, (elapsed or 0.016) * 10)
                Place(entry.text, entry.x, entry.y - t * RISE - entry.lifted)
                entry.text:SetAlpha(t < entry.hold and 1 or 1 - (t - entry.hold) / FADE)
            end
        end
    end

    return floats
end
