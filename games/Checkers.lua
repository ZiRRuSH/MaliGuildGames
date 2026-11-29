local _, ns = ...

-- American checkers: the dark-square board numbered 1 to 32 from the dark
-- side, dark moving first. Jumps are required and a jump sequence must be
-- finished; a man crowned mid-jump stops there.
local checkers = {
    name = "Checkers",
    icon = "game-checkers",
    seats = 2,
    drawOffers = true,
    turnHint = "Click a piece, then where it goes.",
}

local EMPTY = "."
local NO_PROGRESS = 80
local FORWARD = { b = 1, w = -1 }
local KING_DIRS = { { 1, -1 }, { 1, 1 }, { -1, -1 }, { -1, 1 } }

local function Pos(n)
    local row = math.floor((n - 1) / 4)
    local column = ((n - 1) % 4) * 2 + (row % 2 == 0 and 1 or 0)
    return row, column
end

local function Square(row, column)
    if row < 0 or row > 7 or column < 0 or column > 7 or (row + column) % 2 ~= 1 then
        return nil
    end
    return row * 4 + math.floor(column / 2) + 1
end
checkers.Pos, checkers.Square = Pos, Square

local function SideOfPiece(piece)
    return piece ~= EMPTY and piece:lower() or nil
end

local function Other(side)
    return side == "b" and "w" or "b"
end

local function IsKing(piece)
    return piece == "B" or piece == "W"
end

local function Directions(piece)
    if IsKing(piece) then
        return KING_DIRS
    end
    local dr = FORWARD[piece]
    return { { dr, -1 }, { dr, 1 } }
end

local function CrownRow(side)
    return side == "b" and 7 or 0
end

local function Key(state)
    return table.concat(state.board) .. state.side
end

-- Every finished jump sequence from one square, depth first.
local function Jumps(board, from, piece, list)
    local side = SideOfPiece(piece)
    local function Extend(at, path, taken)
        local row, column = Pos(at)
        local extended = false
        for _, d in ipairs(Directions(piece)) do
            local over = Square(row + d[1], column + d[2])
            local land = Square(row + 2 * d[1], column + 2 * d[2])
            if over and land and board[land] == EMPTY and not taken[over]
                and SideOfPiece(board[over]) == Other(side) then
                extended = true
                taken[over] = true
                path[#path + 1] = land
                -- A man stays a man until the jump ends, so one reaching the far
                -- row has nowhere further to go: crowning ends the turn.
                Extend(land, path, taken)
                path[#path] = nil
                taken[over] = nil
            end
        end
        if not extended and #path > 1 then
            local captured = {}
            for sq in pairs(taken) do captured[#captured + 1] = sq end
            list[#list + 1] = { path = { unpack(path) }, captured = captured }
        end
    end
    -- The moving piece leaves its square, so a king can jump back across it.
    board[from] = EMPTY
    Extend(from, { from }, {})
    board[from] = piece
end

local function LegalMoves(state)
    local board, side = state.board, state.side
    local jumps, steps = {}, {}
    for n = 1, 32 do
        local piece = board[n]
        if SideOfPiece(piece) == side then
            Jumps(board, n, piece, jumps)
            if #jumps == 0 then
                local row, column = Pos(n)
                for _, d in ipairs(Directions(piece)) do
                    local to = Square(row + d[1], column + d[2])
                    if to and board[to] == EMPTY then
                        steps[#steps + 1] = { path = { n, to }, captured = {} }
                    end
                end
            end
        end
    end
    return #jumps > 0 and jumps or steps
end
checkers.LegalMoves = LegalMoves

local function Text(move)
    return table.concat(move.path, #move.captured > 0 and "x" or "-")
end
checkers.Text = Text

-- Plays a move on the board only, returning what's needed to take it back.
local function Make(state, move)
    local board = state.board
    local from, to = move.path[1], move.path[#move.path]
    local piece = board[from]
    local undo = { piece = piece, captured = {}, half = state.half }
    for i, sq in ipairs(move.captured) do
        undo.captured[i] = board[sq]
        board[sq] = EMPTY
    end
    board[from] = EMPTY
    local side = SideOfPiece(piece)
    if not IsKing(piece) and Pos(to) == CrownRow(side) then
        board[to] = piece:upper()
        undo.crowned = true
    else
        board[to] = piece
    end
    state.half = (#move.captured > 0 or not IsKing(piece)) and 0 or state.half + 1
    state.side = Other(state.side)
    return undo
end

local function Unmake(state, move, undo)
    local board = state.board
    board[move.path[#move.path]] = EMPTY
    board[move.path[1]] = undo.piece
    for i, sq in ipairs(move.captured) do
        board[sq] = undo.captured[i]
    end
    state.half = undo.half
    state.side = Other(state.side)
end
checkers.engine = { Make = Make, Unmake = Unmake, LegalMoves = LegalMoves, Pos = Pos, IsKing = IsKing, EMPTY = EMPTY }

local function Find(state, text)
    for _, move in ipairs(LegalMoves(state)) do
        if Text(move) == text then
            return move
        end
    end
end

local function Settle(state)
    local moves = LegalMoves(state)
    if #moves == 0 then
        local left = false
        for n = 1, 32 do
            if SideOfPiece(state.board[n]) == state.side then left = true break end
        end
        state.result = { winner = checkers.SeatOf(state, Other(state.side)), reason = left and "blocked" or "captured" }
    elseif state.half >= NO_PROGRESS then
        state.result = { draw = true, reason = "progress" }
    elseif (state.history[Key(state)] or 0) >= 3 then
        state.result = { draw = true, reason = "repetition" }
    end
    state.mustJump = #moves > 0 and #moves[1].captured > 0
end

local function Fresh(blackSeat)
    local board = {}
    for n = 1, 32 do
        board[n] = n <= 12 and "b" or (n >= 21 and "w" or EMPTY)
    end
    return {
        board = board, side = "b", half = 0, blackSeat = blackSeat,
        moves = {}, history = {}, captured = { b = 0, w = 0 },
    }
end

checkers.rules = {
    { "The goal", "Take all of the other side's pieces, or leave them with no moves." },
    { "Moving", "Pieces move one square diagonally forward, on the dark squares. Click a piece, then where it goes. Dark moves first." },
    { "Jumping", "Jump an enemy piece by hopping over it to the empty square beyond, which captures it. Jumps are required, and if your piece can keep jumping, it must. Click each landing in turn, or just the last one." },
    { "Kings", "A piece that reaches the far row is crowned. Kings move and jump forward and backward. Being crowned ends your turn." },
    { "Draws", "The same position three times, forty moves each with no jump and no plain piece moved, or agreement." },
}

function checkers.SeatOf(state, side)
    return side == "b" and state.blackSeat or 3 - state.blackSeat
end

function checkers.SideOf(state, seat)
    if not seat then return nil end
    return seat == state.blackSeat and "b" or "w"
end

function checkers.SeatName(state, seat)
    return checkers.SideOf(state, seat) == "b" and "dark" or "light"
end

function checkers.New(_, first)
    local state = Fresh(first or 1)
    state.history[Key(state)] = 1
    Settle(state)
    return state
end

function checkers.Turn(state)
    if state.result then
        return nil
    end
    return checkers.SeatOf(state, state.side)
end

function checkers.Legal(state, seat, text)
    return checkers.Turn(state) == seat and type(text) == "string" and Find(state, text) ~= nil
end

function checkers.Apply(state, seat, text)
    local move = Find(state, text)
    local mover = state.side
    Make(state, move)
    state.captured[mover] = state.captured[mover] + #move.captured
    state.moves[#state.moves + 1] = text
    state.last = { from = move.path[1], to = move.path[#move.path] }
    state.history[Key(state)] = (state.history[Key(state)] or 0) + 1
    Settle(state)
end

function checkers.Result(state)
    return state.result
end

local REASONS = {
    captured = "All pieces taken.", blocked = "No moves left.",
    progress = "Forty moves each with no jump or man moved.", repetition = "The same position three times.",
    agreement = "Draw agreed.",
}

function checkers.ResultReason(result)
    return result and REASONS[result.reason]
end

function checkers.Note(state)
    return state.mustJump and not state.result and "A jump is required." or nil
end

-- Save is the position, for syncing: 32 squares, side, the no-progress count, the dark seat.
function checkers.Save(state)
    return table.concat(state.board) .. "," .. state.side .. "," .. state.half .. "," .. state.blackSeat
end

function checkers.Load(text)
    if type(text) ~= "string" then
        return nil
    end
    local squares, side, half, seat = text:match("^([bBwW%.]+),([bw]),(%d+),([12])$")
    if not squares or #squares ~= 32 then
        return nil
    end
    local state = Fresh(tonumber(seat))
    for n = 1, 32 do
        state.board[n] = squares:sub(n, n)
    end
    state.side, state.half = side, tonumber(half)
    state.history[Key(state)] = 1
    Settle(state)
    return state
end

-- Archive is the whole game, for /reload: the dark seat and every move.
function checkers.Archive(state)
    return state.blackSeat .. " " .. table.concat(state.moves, " ")
end

function checkers.Restore(text)
    local seat, list = tostring(text or ""):match("^([12])%s*(.*)$")
    if not seat then
        return nil
    end
    local state = checkers.New(2, tonumber(seat))
    for move in list:gmatch("%S+") do
        local mover = checkers.Turn(state)
        if not mover or not checkers.Legal(state, mover, move) then
            return nil
        end
        checkers.Apply(state, mover, move)
    end
    return state
end

function checkers.Perft(state, depth)
    if depth == 0 then
        return 1
    end
    local count = 0
    for _, move in ipairs(LegalMoves(state)) do
        if depth == 1 then
            count = count + 1
        else
            local undo = Make(state, move)
            count = count + checkers.Perft(state, depth - 1)
            Unmake(state, move, undo)
        end
    end
    return count
end

ns.RegisterGame("checkers", checkers)
