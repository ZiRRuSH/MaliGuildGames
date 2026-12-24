local _, ns = ...
local style, cards = ns.style, ns.cards

-- Every game window is its game's room: the board's room reaches out to every
-- edge, and the chat sits over it on a see-through panel with the status line
-- and the buttons. Each game's board must have a room.
local fullwindow = {}
ns.fullwindow = fullwindow

local INSET, TOP = 6, 40
local MARGIN, PAD, GAP = 10, 8, 6
local STATUS, LOG, INPUT = 16, 76, 24
local ACTIONS = { "stop", "ask", "rematch", "decline", "accept", "resign", "offer" }
local GLASS, GLASS_LEVEL = 0.55, 14

function fullwindow.Arrange(window, minScale, maxScale)
    local board, stage = window.board, window.stage
    local layout = { live = true }

    stage:ClearAllPoints()
    stage:SetPoint("TOPLEFT", INSET, -TOP)
    stage:SetPoint("BOTTOMRIGHT", -INSET, INSET)
    local slot = CreateFrame("Frame", nil, stage)
    slot:SetPoint("TOPLEFT")
    board:ClearAllPoints()
    board:SetPoint("CENTER", slot)

    -- Levels stay within what ns.ui.Front keeps when it brings the window forward:
    -- a board's layers reach 13 above the window, the glass sits at 14.
    local glass = CreateFrame("Frame", nil, window)
    glass:SetFrameLevel(window:GetFrameLevel() + GLASS_LEVEL)
    glass.fill = cards.Rounded(glass, "round", 12, "BACKGROUND", 0)
    glass.fill:SetColor(0, 0, 0, GLASS)
    glass:SetPoint("BOTTOMLEFT", INSET + MARGIN, INSET + MARGIN)
    glass:SetPoint("BOTTOMRIGHT", -INSET - MARGIN, INSET + MARGIN)
    layout.glass = glass

    -- The chat, status and buttons move onto the glass; nothing is rebuilt,
    -- so a half-typed line and the scroll survive.
    -- A window without a chat box (the chess school's, where only Kibitz talks) gives its log the room.
    local panel, input, status = window.chatPanel, window.chatInput, window.status
    local inputRoom = input and INPUT + GAP or 0
    panel:SetParent(glass)
    if input then input:SetParent(glass) end
    status:SetParent(glass)
    status:ClearAllPoints()
    status:SetPoint("TOPLEFT", glass, "TOPLEFT", PAD + 4, -PAD)
    status:SetPoint("RIGHT", glass, "RIGHT", -PAD, 0)
    panel:ClearAllPoints()
    panel:SetPoint("TOPLEFT", glass, "TOPLEFT", PAD, -(PAD + STATUS + GAP))
    panel:SetPoint("BOTTOMRIGHT", glass, "BOTTOMRIGHT", -PAD, PAD + inputRoom)
    if input then
        input:ClearAllPoints()
        input:SetPoint("BOTTOMLEFT", glass, "BOTTOMLEFT", PAD + 2, PAD)
        input:SetPoint("BOTTOMRIGHT", glass, "BOTTOMRIGHT", -PAD - 2, PAD)
    end

    -- The game's own buttons (resign, rematch, draws) sit in the title bar, right
    -- to left before its icons, so the chat below keeps their room.
    function layout:PlaceActions()
        local watching = window.watching and window.watching:IsShown() and window.watching
        local anchor = watching or window.help or window.gear
        local gap = watching and 10 or 8
        for _, key in ipairs(window.actionKeys or ACTIONS) do
            local button = window[key]
            button:ClearAllPoints()
            if button:IsShown() then
                button:SetPoint("RIGHT", anchor, "LEFT", -gap, 0)
                anchor, gap = button, 6
            end
        end
        window.title:ClearAllPoints()
        window.title:SetPoint("TOPLEFT", 16, -14)
        window.title:SetPoint("RIGHT", anchor, "LEFT", -12, 0)
        window.title:SetWordWrap(false)
    end

    -- A frame given a new parent keeps its old level, so everything moved onto the glass is lifted above it.
    local function Lift(frame, level)
        frame:SetFrameLevel(level)
        for _, child in ipairs({ frame:GetChildren() }) do Lift(child, level + 1) end
    end
    for _, frame in ipairs({ panel, input }) do
        Lift(frame, glass:GetFrameLevel() + 1)
    end

    local function Height()
        return PAD + STATUS + GAP + LOG + GAP + inputRoom + PAD
    end

    -- Room taken from the bottom of the window: the glass and the gaps around it.
    local function Space()
        return Height() + 2 * MARGIN
    end

    function layout:Natural()
        return board.width + 2 * INSET, board.height + TOP + INSET + Space()
    end

    function layout:Heights()
        local fixed = TOP + INSET + Space()
        return math.floor(board.height * minScale + fixed), math.floor(board.height * maxScale + fixed)
    end

    function layout:Fit(final)
        local width = window:GetWidth() - 2 * INSET
        local height = window:GetHeight() - TOP - INSET
        local space = Space()
        local tall = height - space
        local scale = math.max(0.1, math.min(width / board.width, tall / board.height))
        glass:SetHeight(Height())
        slot:SetPoint("BOTTOMRIGHT", stage, "BOTTOMRIGHT", 0, space)
        board:SetScale(scale)
        local left = (width - board.width * scale) / 2 / scale
        local top = (tall - board.height * scale) / 2 / scale
        local bottom = (height - board.height * scale) / scale - top
        board.room:Extend(left + 1, top + 1, left + 1, bottom + 1)
        if board.Reach then board:Reach(left, bottom - space / scale, top) end
        if final then
            style.Resnap()
        end
    end

    -- A board that changes size (chess switching looks) is fitted again.
    function board.Refit()
        window.bounds[2], window.bounds[4] = layout:Heights()
        window:ApplyBounds()
        layout:Fit(true)
    end

    return layout
end
