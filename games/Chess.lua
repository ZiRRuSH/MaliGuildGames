local _, ns = ...

-- Chess rules on a 10x12 mailbox: the 8x8 board sits inside a border of
-- "off" squares, so a step off the edge lands on a sentinel instead of
-- needing bounds checks. Squares run a1 = 21 .. h8 = 98.

local chess = {
    name = "Chess",
    icon = "game-chess",
    seats = 2,
    drawOffers = true,
}

local FILES = "abcdefgh"
local EMPTY, OFF = ".", "x"
local START = "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1"

local KNIGHT = { 21, 19, 12, 8, -8, -12, -19, -21 }
local BISHOP = { 11, 9, -9, -11 }
local ROOK = { 10, -10, 1, -1 }
local ROYAL = { 11, 9, -9, -11, 10, -10, 1, -1 }
local SLIDES = { b = BISHOP, r = ROOK, q = ROYAL }
local PROMOTIONS = { "q", "r", "b", "n" }

local function Square(file, rank)
    return 21 + file + rank * 10
end

local function FileOf(sq)
    return (sq - 21) % 10
end

local function RankOf(sq)
    return math.floor((sq - 21) / 10)
end

local function Name(sq)
    local file = FileOf(sq)
    return FILES:sub(file + 1, file + 1) .. (RankOf(sq) + 1)
end
chess.Name = Name

local function Parse(name)
    local file = FILES:find(name:sub(1, 1), 1, true)
    local rank = tonumber(name:sub(2, 2))
    if file and rank and rank >= 1 and rank <= 8 then
        return Square(file - 1, rank - 1)
    end
end
chess.Parse = Parse
chess.Square = Square

local function IsWhite(piece)
    return piece ~= EMPTY and piece ~= OFF and piece:upper() == piece
end

local function Owner(piece)
    if piece == EMPTY or piece == OFF then
        return nil
    end
    return IsWhite(piece) and "w" or "b"
end
chess.Owner = Owner

local function Other(side)
    return side == "w" and "b" or "w"
end

local function Copy(rights)
    return { K = rights.K, Q = rights.Q, k = rights.k, q = rights.q }
end

-- Attacks

local function Attacked(board, sq, by)
    local white = by == "w"
    local pawn, knight, bishop, rook, queen, king = "p", "n", "b", "r", "q", "k"
    if white then
        pawn, knight, bishop, rook, queen, king = "P", "N", "B", "R", "Q", "K"
    end
    local back = white and -10 or 10
    if board[sq + back - 1] == pawn or board[sq + back + 1] == pawn then
        return true
    end
    for _, d in ipairs(KNIGHT) do
        if board[sq + d] == knight then
            return true
        end
    end
    for _, d in ipairs(ROYAL) do
        if board[sq + d] == king then
            return true
        end
    end
    for _, d in ipairs(BISHOP) do
        local to = sq + d
        while board[to] == EMPTY do
            to = to + d
        end
        if board[to] == bishop or board[to] == queen then
            return true
        end
    end
    for _, d in ipairs(ROOK) do
        local to = sq + d
        while board[to] == EMPTY do
            to = to + d
        end
        if board[to] == rook or board[to] == queen then
            return true
        end
    end
    return false
end

-- A lesson position can leave a king off the board; a side without one is never in check.
local function InCheck(state, side)
    local king = state.kings[side]
    return king ~= nil and Attacked(state.board, king, Other(side))
end

-- Move generation

local function Add(list, from, to, flag, promo)
    list[#list + 1] = { from = from, to = to, flag = flag, promo = promo }
end

local function Pseudo(state)
    local board, side, list = state.board, state.side, {}
    local forward = side == "w" and 10 or -10
    local startRank = side == "w" and 1 or 6
    local lastRank = side == "w" and 7 or 0
    for from = 21, 98 do
        local piece = board[from]
        if Owner(piece) == side then
            local kind = piece:lower()
            if kind == "p" then
                local one = from + forward
                if board[one] == EMPTY then
                    if RankOf(one) == lastRank then
                        for _, promo in ipairs(PROMOTIONS) do Add(list, from, one, nil, promo) end
                    else
                        Add(list, from, one)
                        local two = one + forward
                        if RankOf(from) == startRank and board[two] == EMPTY then
                            Add(list, from, two, "double")
                        end
                    end
                end
                for _, side_step in ipairs({ -1, 1 }) do
                    local to = from + forward + side_step
                    local target = board[to]
                    if target ~= OFF and Owner(target) == Other(side) then
                        if RankOf(to) == lastRank then
                            for _, promo in ipairs(PROMOTIONS) do Add(list, from, to, nil, promo) end
                        else
                            Add(list, from, to)
                        end
                    elseif to == state.ep then
                        Add(list, from, to, "ep")
                    end
                end
            elseif kind == "n" or kind == "k" then
                for _, d in ipairs(kind == "n" and KNIGHT or ROYAL) do
                    local target = board[from + d]
                    if target == EMPTY or (target ~= OFF and Owner(target) ~= side) then
                        Add(list, from, from + d)
                    end
                end
            else
                for _, d in ipairs(SLIDES[kind]) do
                    local to = from + d
                    while board[to] == EMPTY do
                        Add(list, from, to)
                        to = to + d
                    end
                    if board[to] ~= OFF and Owner(board[to]) ~= side then
                        Add(list, from, to)
                    end
                end
            end
        end
    end
    -- Castling: the rights, empty squares between, and no check on the king's path.
    local enemy = Other(side)
    local home = side == "w" and 0 or 70
    local kingSide, queenSide = side == "w" and "K" or "k", side == "w" and "Q" or "q"
    local king, rook = side == "w" and "K" or "k", side == "w" and "R" or "r"
    if board[25 + home] == king and not Attacked(board, 25 + home, enemy) then
        if state.rights[kingSide] and board[28 + home] == rook and board[26 + home] == EMPTY
            and board[27 + home] == EMPTY and not Attacked(board, 26 + home, enemy)
            and not Attacked(board, 27 + home, enemy) then
            Add(list, 25 + home, 27 + home, "castle")
        end
        if state.rights[queenSide] and board[21 + home] == rook and board[22 + home] == EMPTY
            and board[23 + home] == EMPTY and board[24 + home] == EMPTY
            and not Attacked(board, 24 + home, enemy) and not Attacked(board, 23 + home, enemy) then
            Add(list, 25 + home, 23 + home, "castle")
        end
    end
    return list
end

local CORNER_RIGHTS = { [21] = "Q", [28] = "K", [91] = "q", [98] = "k" }

local function Make(state, m)
    local board = state.board
    local piece = board[m.from]
    local undo = {
        captured = board[m.to], rights = Copy(state.rights), ep = state.ep,
        half = state.half, full = state.full, kings = { w = state.kings.w, b = state.kings.b },
    }
    local side = state.side
    local forward = side == "w" and 10 or -10
    board[m.to] = m.promo and (side == "w" and m.promo:upper() or m.promo) or piece
    board[m.from] = EMPTY
    if m.flag == "ep" then
        undo.epSquare = m.to - forward
        undo.captured = board[undo.epSquare]
        board[undo.epSquare] = EMPTY
    elseif m.flag == "castle" then
        local rookFrom = m.to > m.from and m.from + 3 or m.from - 4
        local rookTo = m.to > m.from and m.from + 1 or m.from - 1
        board[rookTo], board[rookFrom] = board[rookFrom], EMPTY
    end
    if piece:lower() == "k" then
        state.kings[side] = m.to
        if side == "w" then state.rights.K, state.rights.Q = false, false
        else state.rights.k, state.rights.q = false, false end
    end
    if CORNER_RIGHTS[m.from] then state.rights[CORNER_RIGHTS[m.from]] = false end
    if CORNER_RIGHTS[m.to] then state.rights[CORNER_RIGHTS[m.to]] = false end
    state.ep = m.flag == "double" and m.from + forward or nil
    if piece:lower() == "p" or undo.captured ~= EMPTY then
        state.half = 0
    else
        state.half = state.half + 1
    end
    if side == "b" then
        state.full = state.full + 1
    end
    state.side = Other(side)
    return undo
end

local function Unmake(state, m, undo)
    local board = state.board
    state.side = Other(state.side)
    local side = state.side
    local piece = board[m.to]
    if m.promo then
        piece = side == "w" and "P" or "p"
    end
    board[m.from] = piece
    if m.flag == "ep" then
        board[m.to] = EMPTY
        board[undo.epSquare] = undo.captured
    else
        board[m.to] = undo.captured
    end
    if m.flag == "castle" then
        local rookFrom = m.to > m.from and m.from + 3 or m.from - 4
        local rookTo = m.to > m.from and m.from + 1 or m.from - 1
        board[rookFrom], board[rookTo] = board[rookTo], EMPTY
    end
    state.rights, state.ep, state.half, state.full, state.kings = undo.rights, undo.ep, undo.half, undo.full, undo.kings
end

local function Legal(state)
    local side, list = state.side, {}
    for _, m in ipairs(Pseudo(state)) do
        local undo = Make(state, m)
        if not InCheck(state, side) then
            list[#list + 1] = m
        end
        Unmake(state, m, undo)
    end
    return list
end
chess.LegalMoves = Legal

local function Uci(m)
    return Name(m.from) .. Name(m.to) .. (m.promo or "")
end
chess.Uci = Uci

function chess.Perft(state, depth)
    if depth == 0 then
        return 1
    end
    local moves = Legal(state)
    if depth == 1 then
        return #moves
    end
    local nodes = 0
    for _, m in ipairs(moves) do
        local undo = Make(state, m)
        nodes = nodes + chess.Perft(state, depth - 1)
        Unmake(state, m, undo)
    end
    return nodes
end

-- FEN

local function Placement(board)
    local rows = {}
    for rank = 7, 0, -1 do
        local row, gap = "", 0
        for file = 0, 7 do
            local piece = board[Square(file, rank)]
            if piece == EMPTY then
                gap = gap + 1
            else
                if gap > 0 then row = row .. gap end
                gap = 0
                row = row .. piece
            end
        end
        if gap > 0 then row = row .. gap end
        rows[#rows + 1] = row
    end
    return table.concat(rows, "/")
end

local function RightsText(rights)
    local text = (rights.K and "K" or "") .. (rights.Q and "Q" or "") .. (rights.k and "k" or "") .. (rights.q and "q" or "")
    return text == "" and "-" or text
end

function chess.Fen(state)
    return table.concat({ Placement(state.board), state.side, RightsText(state.rights),
        state.ep and Name(state.ep) or "-", state.half, state.full }, " ")
end

function chess.FromFen(fen, kingless)
    local placement, side, rights, ep, half, full = fen:match("^(%S+) ([wb]) (%S+) (%S+) (%d+) (%d+)$")
    if not placement then
        return nil
    end
    local board = {}
    for i = 0, 119 do
        board[i] = OFF
    end
    local rank = 7
    for row in (placement .. "/"):gmatch("([^/]*)/") do
        local file = 0
        for ch in row:gmatch(".") do
            if ch:match("%d") then
                for _ = 1, tonumber(ch) do
                    if file > 7 then return nil end
                    board[Square(file, rank)] = EMPTY
                    file = file + 1
                end
            elseif ch:match("[prnbqkPRNBQK]") then
                if file > 7 then return nil end
                board[Square(file, rank)] = ch
                file = file + 1
            else
                return nil
            end
        end
        if file ~= 8 then return nil end
        rank = rank - 1
    end
    if rank ~= -1 then
        return nil
    end
    local state = {
        board = board, side = side, ep = ep ~= "-" and Parse(ep) or nil,
        rights = { K = rights:find("K", 1, true) ~= nil, Q = rights:find("Q", 1, true) ~= nil,
            k = rights:find("k", 1, true) ~= nil, q = rights:find("q", 1, true) ~= nil },
        half = tonumber(half), full = tonumber(full), kings = {},
        moves = {}, sans = {}, captured = { w = {}, b = {} }, history = {},
    }
    for sq = 21, 98 do
        if board[sq] == "K" then state.kings.w = sq end
        if board[sq] == "k" then state.kings.b = sq end
    end
    if not kingless and (not state.kings.w or not state.kings.b) then
        return nil
    end
    return state
end

-- Draw rules

-- The en passant square only counts toward repetition when the capture is really possible.
local function Key(state)
    local ep = "-"
    if state.ep then
        for _, m in ipairs(Legal(state)) do
            if m.flag == "ep" then ep = Name(state.ep) break end
        end
    end
    return Placement(state.board) .. state.side .. RightsText(state.rights) .. ep
end

local function Insufficient(board)
    local minors, bishopColors = 0, {}
    for sq = 21, 98 do
        local piece = board[sq]
        if piece ~= EMPTY and piece ~= OFF then
            local kind = piece:lower()
            if kind == "p" or kind == "r" or kind == "q" then
                return false
            elseif kind == "n" or kind == "b" then
                minors = minors + 1
                if kind == "b" then
                    bishopColors[(FileOf(sq) + RankOf(sq)) % 2] = true
                else
                    bishopColors.knight = true
                end
            end
        end
    end
    if minors <= 1 then
        return true
    end
    -- Any number of bishops all on one square color can never mate.
    return not bishopColors.knight and not (bishopColors[0] and bishopColors[1])
end

local function Settle(state)
    state.result = nil
    state.inCheck = InCheck(state, state.side)
    local moves = Legal(state)
    local mover = state.side == "w" and state.whiteSeat or 3 - state.whiteSeat
    if #moves == 0 then
        if state.inCheck then
            state.result = { winner = 3 - mover, reason = "checkmate" }
        else
            state.result = { draw = true, reason = "stalemate" }
        end
    elseif Insufficient(state.board) then
        state.result = { draw = true, reason = "material" }
    elseif state.half >= 100 then
        state.result = { draw = true, reason = "fifty" }
    elseif (state.history[Key(state)] or 0) >= 3 then
        state.result = { draw = true, reason = "repetition" }
    end
end

local function Remember(state)
    local key = Key(state)
    state.history[key] = (state.history[key] or 0) + 1
end

-- Standard algebraic notation for a legal move, worked out before it is made.
local function San(state, m, legal)
    local board = state.board
    local piece = board[m.from]
    local kind = piece:lower()
    local text
    if m.flag == "castle" then
        text = m.to > m.from and "O-O" or "O-O-O"
    else
        local capture = board[m.to] ~= EMPTY or m.flag == "ep"
        if kind == "p" then
            text = (capture and (FILES:sub(FileOf(m.from) + 1, FileOf(m.from) + 1) .. "x") or "") .. Name(m.to)
            if m.promo then text = text .. "=" .. m.promo:upper() end
        else
            local sameFile, sameRank, other = false, false, false
            for _, o in ipairs(legal) do
                if o.to == m.to and o.from ~= m.from and board[o.from] == piece then
                    other = true
                    if FileOf(o.from) == FileOf(m.from) then sameFile = true end
                    if RankOf(o.from) == RankOf(m.from) then sameRank = true end
                end
            end
            local from = ""
            if other then
                if not sameFile then
                    from = FILES:sub(FileOf(m.from) + 1, FileOf(m.from) + 1)
                elseif not sameRank then
                    from = tostring(RankOf(m.from) + 1)
                else
                    from = Name(m.from)
                end
            end
            text = kind:upper() .. from .. (capture and "x" or "") .. Name(m.to)
        end
    end
    local undo = Make(state, m)
    local check = InCheck(state, state.side)
    if check then
        text = text .. (#Legal(state) == 0 and "#" or "+")
    end
    Unmake(state, m, undo)
    return text
end

local function Find(state, uci)
    if type(uci) ~= "string" then
        return nil
    end
    for _, m in ipairs(Legal(state)) do
        if Uci(m) == uci then
            return m
        end
    end
end

-- The computer player searches with the same verified move generator.
chess.engine = {
    Legal = Legal, Make = Make, Unmake = Unmake, InCheck = InCheck,
    FileOf = FileOf, RankOf = RankOf, Owner = Owner, EMPTY = EMPTY, OFF = OFF,
}

-- Game module interface

function chess.New(_, first)
    local state = chess.FromFen(START)
    state.whiteSeat = first or 1
    Remember(state)
    Settle(state)
    return state
end

function chess.Turn(state)
    if state.result then
        return nil
    end
    return state.side == "w" and state.whiteSeat or 3 - state.whiteSeat
end

function chess.SideOf(state, seat)
    if not seat then return nil end
    return seat == state.whiteSeat and "w" or "b"
end

function chess.Legal(state, seat, uci)
    return chess.Turn(state) == seat and Find(state, uci) ~= nil
end

function chess.Apply(state, _, uci)
    local m = Find(state, uci)
    local san = San(state, m, Legal(state))
    local side = state.side
    local captured = m.flag == "ep" and (side == "w" and "p" or "P") or state.board[m.to]
    Make(state, m)
    if captured ~= EMPTY then
        table.insert(state.captured[side], captured)
    end
    state.moves[#state.moves + 1] = uci
    state.sans[#state.sans + 1] = san
    state.last = { from = m.from, to = m.to }
    Remember(state)
    Settle(state)
end

function chess.Result(state)
    return state.result
end

local REASONS = {
    checkmate = "Checkmate.", stalemate = "Stalemate.", material = "Not enough pieces left to checkmate.",
    fifty = "Fifty moves without a capture or pawn move.", repetition = "The same position three times.",
    agreement = "Draw agreed.",
}

function chess.ResultReason(result)
    return result and REASONS[result.reason]
end

function chess.Note(state)
    return state.inCheck and not state.result and "Check!" or nil
end

-- Save is the current position (used for syncing); Archive is the whole game, for /reload.
function chess.Save(state)
    return chess.Fen(state) .. " " .. state.whiteSeat
end

function chess.Load(text)
    if type(text) ~= "string" then
        return nil
    end
    local fen, seat = text:match("^(.+) ([12])$")
    local state = fen and chess.FromFen(fen)
    if not state then
        return nil
    end
    state.whiteSeat = tonumber(seat)
    Remember(state)
    Settle(state)
    return state
end

chess.rules = {
    { "The goal", "Checkmate the other king: attack it so it has no way to escape." },
    { "Moving", "Click a piece to see where it can go, then click a square.\nKing: one square any way. Queen: any distance in a straight line. Rook: straight lines. Bishop: diagonals. Knight: an L shape, jumping over pieces. Pawn: one square forward (two from its starting square), capturing one square diagonally forward." },
    { "Castling", "Move the king two squares toward a rook, or click the king and then the rook. Neither piece may have moved, and the king can't be in check or pass through or land on an attacked square." },
    { "En passant and promotion", "A pawn that just moved two squares can be captured by an enemy pawn as if it had moved one. A pawn reaching the far side becomes a queen, rook, bishop or knight." },
    { "Draws", "Stalemate (no legal move and not in check), the same position three times, fifty moves each with no capture or pawn move, too few pieces to checkmate, or agreement." },
}

function chess.SeatName(state, seat)
    return chess.SideOf(state, seat) == "w" and "white" or "black"
end

function chess.Archive(state)
    return state.whiteSeat .. " " .. table.concat(state.moves, " ")
end

function chess.Restore(text)
    local seat, list = tostring(text or ""):match("^([12])%s*(.*)$")
    if not seat then
        return nil
    end
    local state = chess.New(2, tonumber(seat))
    for uci in list:gmatch("%S+") do
        local seatToMove = chess.Turn(state)
        if not seatToMove or not chess.Legal(state, seatToMove, uci) then
            return nil
        end
        chess.Apply(state, seatToMove, uci)
    end
    return state
end

-- The chess school's positions. Kings are optional, nothing ends a game but checkmate or
-- stalemate, and with stay a move gets no answer: the same side moves again, as when a
-- piece clears the board of pawns.
chess.PASS = "-"

function chess.Lesson(fen)
    local state = chess.FromFen(fen, true)
    if not state then
        return nil
    end
    state.whiteSeat = 1
    state.inCheck = InCheck(state, state.side)
    return state
end

function chess.LessonMove(state, uci, stay)
    local m = Find(state, uci)
    if not m then
        return nil
    end
    local san = San(state, m, Legal(state))
    local side = state.side
    local captured = m.flag == "ep" and (side == "w" and "p" or "P") or state.board[m.to]
    Make(state, m)
    if captured ~= EMPTY then
        table.insert(state.captured[side], captured)
    end
    if stay then
        state.side, state.ep = side, nil
    end
    state.moves[#state.moves + 1] = uci
    state.sans[#state.sans + 1] = san
    -- The scoresheet shows the side that didn't answer with a dash.
    if stay then state.sans[#state.sans + 1] = chess.PASS end
    state.last = { from = m.from, to = m.to }
    state.inCheck = InCheck(state, state.side)
    state.result = nil
    if state.kings[state.side] and #Legal(state) == 0 then
        local stuck = state.side == "w" and 1 or 2
        state.result = state.inCheck and { winner = 3 - stuck, reason = "checkmate" } or { draw = true, reason = "stalemate" }
    end
    return m, san
end

function chess.PieceAt(state, file, rank)
    local piece = state.board[Square(file, rank)]
    if piece == EMPTY or piece == OFF then
        return nil
    end
    return piece
end

function chess.MovesFrom(state, sq)
    local list = {}
    for _, m in ipairs(Legal(state)) do
        if m.from == sq then
            list[#list + 1] = m
        end
    end
    return list
end

ns.RegisterGame("chess", chess)
