local _, ns = ...

-- Grandmaster Kibitz's lessons. Each lesson opens with what it teaches, what it's good for and
-- when it isn't, then runs its steps in order. An outro, if there is one, closes it: where you'd
-- go from there, and what to watch for. With watch, Kibitz plays the whole line through on the
-- board before the steps and again after them (a line before each position it starts from), so
-- you see it twice and play it once. A step sets up a position (fen, or moves from the
-- start, or carries on from the step before), says its lines, marks the board, then gives its
-- turn, in the instruction colour: the one thing to do, plainly, and if more than one answer
-- counts, that it does. task is the same, short, for the panel.
--   want   the move that's right: a UCI move, a list of them, "*" for any move, "mate" for any
--          checkmate, "safe:e4" for the piece on e4 to any square it can't be taken on,
--          "develop" for a knight or bishop off its home square to a safe one, or a promotion
--          without its piece ("e7e8") for any piece
--   kind   "move" (the default), "square" (click the square named in want), "hunt" (take every
--          piece of the other side, which never answers), "mate" (checkmate Kibitz, who
--          defends), or "game" (a whole game: game = "pawnwars" or "graduation")
--   pick   the piece the step is about, picked up for you so its moves show and you only
--          choose where it goes: a square, or true for the square the wanted move starts from.
--          A hunt picks up your only piece by itself, after every capture.
--   reply  Kibitz's answer, by move or one for every move; "bot" lets him think of one
--   lead   what Kibitz says before a step sets up a new position, so the board doesn't just
--          change under you; he gives you a moment on the old one first
--   pre    Kibitz's move before yours, at the start of the step
--   why    what Kibitz says about a particular wrong move; hint is for any other miss
--   mark, ring and arrows colour the board, in one language for every lesson, and Kibitz calls
--          them by these names (chess-test checks that what he names is there):
--            highlighted (mark, "e4:move")   squares he's talking about, like the middle four
--            outlined (ring, "f7:attack")    where to go, or a piece to take or under attack
--            arrows ("c4-f7:defend")         a move, an attack or a defence; a knight's goes
--                                            through its corner ("g1-g3-f3:move")
--          An arrow for the wanted move also outlines the square it goes to, so step-by-step
--          lessons show exactly where; tactics and mates leave the finding to you.
-- Clicking is only spelled out where clicking is the lesson: the board's squares, and picking
-- up a piece yourself in the rook lesson.
-- Without kings a side never answers, so a lone piece can practise its moves.

local lessons = {}
ns.chessLessons = lessons

lessons.parts = {
    { title = "How to play" },
    { title = "Playing well" },
    { title = "Openings" },
    { title = "Checkmates" },
}

local START = "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1"
local list = {}
lessons.list = list
local function L(lesson)
    list[#list + 1] = lesson
end

-- Part 1: How to play --------------------------------------------------------------------

L { id = "board", part = 1, name = "The board", title = "The board",
    intro = {
        "Welcome to my school! I'm Grandmaster Kibitz, and we'll learn chess one small idea at a time.",
        "First, the board. Every square has a name, and once you know them we can talk about any move.",
        "The columns are files, lettered a to h. The rows are ranks, numbered 1 to 8, counting up from White's side.",
        "Playing White, rank 1 is nearest you and the a-file is on your left. Playing Black, the board turns round, so rank 8 is nearest you.",
    },
    steps = {
        { fen = "8/8/8/8/8/8/8/8 w - - 0 1", kind = "square", want = "e4", mark = "e4:move",
          say = { "A square's name is its file letter, then its rank number. The highlighted square is e4: file e, rank 4." },
          turn = "Click the highlighted square, e4.", task = "Click e4", good = "That's e4. Easy, right?" },
        { kind = "square", want = "a1", say = { "You're White in this lesson, so a1 is your bottom left corner." },
          turn = "Click a1, the bottom left corner.", task = "Click a1",
          hint = "File a is the column on the far left. Rank 1 is the bottom row.", good = "a1, where it all starts." },
        { kind = "square", want = "h8", say = { "h8 is the opposite corner." }, turn = "Click h8, the top right corner.", task = "Click h8",
          hint = "File h is the column on the far right. Rank 8 is the top row.", good = "h8. You've got the corners." },
        { kind = "square", want = "d5", say = { "Now one in the middle, with no clues this time." }, turn = "Click d5.",
          task = "Click d5", hint = "d is the fourth column from the left. Count up five rows from the bottom.",
          good = "d5, right in the heart of the board." },
        { kind = "square", want = "g2", say = { "One more." }, turn = "Click g2.", task = "Click g2",
          hint = "g is the second column from the right. Rank 2 is the second row from the bottom.",
          good = "g2. You can find any square now." },
        { fen = START, kind = "square", want = "d1", lead = "Now let's put the pieces on.",
          say = { "This is how every game starts. White's pieces fill ranks 1 and 2, and Black's fill ranks 7 and 8.",
              "Each queen starts on her own colour, so White's queen stands on a light square, next to her king." },
          turn = "Click the square White's queen stands on.", task = "Click White's queen",
          hint = "She's on the bottom row, just left of the king.", good = "That's her, on d1. Next lesson, the pieces start moving." },
    },
}

L { id = "rook", part = 1, name = "The rook", title = "The rook",
    intro = {
        "The rook moves in straight lines: up, down, left or right, as far as it likes, until something's in the way.",
        "It's worth about five pawns, and it's strongest on open lines where nothing blocks it.",
        "Early in the game it's stuck in its corner behind its own pawns, so it usually joins the fight a bit later.",
    },
    steps = {
        { fen = "8/8/8/8/3R4/8/8/8 w - - 0 1", pick = true, arrows = "d4-d8:move", want = "d4d8",
          say = { "Here's a rook on d4. I've picked it up for you, and the dots show every square it can reach." },
          turn = "Send it to the top of its column, d8.", task = "Rook to d8",
          hint = "The outlined square, straight above your rook.", good = "Straight up. Rooks go as far as they like." },
        { want = "d8h8", arrows = "d8-h8:move",
          why = { d8a8 = "That's the other corner. I'd like h8, on the right." },
          say = { "Now you pick it up. Click any of your pieces and its dots appear, then click where it should go." },
          turn = "Click your rook, then click h8, the top right corner.", task = "Rook to h8",
          hint = "Click the rook first. Once its dots show, click the outlined corner.",
          good = "Up, down, left, right: that's all a rook needs." },
        { fen = "8/1p4p1/8/8/8/2p2p2/8/R7 w - - 0 1", kind = "hunt", lead = "Now let's give your rook something to capture.",
          say = { "A rook captures the way it moves: it lands on an enemy piece and takes its place.",
              "My four pawns will stand still. I'll keep your rook picked up for you." },
          turn = "Take all four of my pawns with your rook.", task = "Take all 4 pawns",
          hint = "Your rook reaches a pawn on its row or column with nothing in between. If none lines up, move to a square where one does.",
          good = "All gone! Straight lines, any distance: that's the rook." },
    },
}

L { id = "bishop", part = 1, name = "The bishop", title = "The bishop",
    intro = {
        "The bishop moves on diagonals, as far as it likes.",
        "Each bishop stays on one colour all game: one on light squares, one on dark. Each is worth about three pawns.",
        "It loves long open diagonals, and struggles when its own pawns sit on its colour and block it.",
    },
    steps = {
        { fen = "8/8/8/8/3B4/8/8/8 w - - 0 1", pick = true, arrows = "d4-h8:move", want = "d4h8",
          say = { "A bishop on d4. Its dots run along the two diagonals through it." },
          turn = "Send it to the far corner, h8.", task = "Bishop to h8",
          hint = "The outlined square, up and to the right.", good = "The long diagonal, end to end." },
        { fen = "8/6p1/1p6/4p3/8/2p5/8/B7 w - - 0 1", kind = "hunt", lead = "Now some pawns to hunt.",
          say = { "This bishop stands on a dark square, so it can only ever reach dark squares. My four pawns are on dark squares too, and they'll stand still." },
          turn = "Take all four pawns with your bishop.", task = "Take all 4 pawns",
          hint = "Your bishop reaches a pawn on its diagonal with nothing in between.",
          good = "Clean sweep. One colour, all the way across." },
    },
}

L { id = "queen", part = 1, name = "The queen", title = "The queen",
    intro = {
        "The queen moves like a rook and a bishop together: any straight line or diagonal, any distance.",
        "She's your strongest piece, worth about nine pawns.",
        "The catch: bring her out too early and my smaller pieces chase her around, gaining time while she runs.",
    },
    steps = {
        { fen = "8/8/8/8/3Q4/8/8/8 w - - 0 1", pick = true, arrows = "d4-a7:move", want = "d4a7",
          say = { "The queen on d4. Look at all those dots: that's a lot of board." },
          turn = "Move her diagonally, to a7.", task = "Queen to a7",
          hint = "The outlined square, up and to the left.", good = "A diagonal, like a bishop." },
        { pick = true, want = "a7a1", arrows = "a7-a1:move", say = { "That was a bishop's move. Now a rook's move." },
          turn = "Bring her straight down, to a1.", task = "Queen to a1",
          hint = "The outlined corner at the bottom.", good = "A straight line, like a rook. She does both." },
        { fen = "8/1p3p2/8/3p4/6p1/8/2p5/Q7 w - - 0 1", kind = "hunt", lead = "Now let her loose on some pawns.",
          say = { "My five pawns will stand still. See if you can take them all in as few moves as you can." },
          turn = "Take all five pawns with your queen.", task = "Take all 5 pawns",
          hint = "Look for a square where she lines up with more than one pawn.",
          good = "The queen goes everywhere. Use her well and she wins games." },
    },
}

L { id = "knight", part = 1, name = "The knight", title = "The knight",
    intro = {
        "The knight moves in an L: two squares one way, then one square to the side.",
        "It's the only piece that jumps over others, so nothing blocks it. It's worth about three pawns.",
        "Knights love the middle and are weak on the edge. There's an old saying: a knight on the rim is dim.",
    },
    steps = {
        { fen = "8/8/8/8/3N4/8/8/8 w - - 0 1", pick = true, arrows = "d4-d6-e6:move", want = "d4e6",
          say = { "From d4 the knight reaches the eight squares with dots. Each is an L away: two squares one way, then one to the side." },
          turn = "Jump to e6, along the arrow: two up, then one to the right.", task = "Knight to e6",
          hint = "The outlined square at the end of the arrow.", good = "Two up, one across. That's the L." },
        { fen = "8/8/8/8/8/8/PPP5/1N6 w - - 0 1", pick = true, lead = "Next, a tight spot.", want = { "b1c3", "b1a3" }, ring = "a3:move c3:move",
          say = { "Your knight's boxed in by its own pawns. Any other piece would be stuck, but a knight just jumps." },
          turn = "Jump over your pawns, to a3 or c3. Either is fine.", task = "Knight to a3 or c3",
          hint = "Either of the outlined squares.", good = "Over them like they weren't there." },
        { fen = "8/8/2p5/8/1p3p2/8/4p3/N7 w - - 0 1", kind = "hunt", lead = "Now a hunt, starting from the corner.",
          say = { "From the corner your knight reaches just two squares. My four pawns will stand still." },
          turn = "Take all four pawns with your knight.", task = "Take all 4 pawns",
          hint = "Plan one jump ahead: find a square that's an L away from a pawn, and land there first.",
          good = "Tricky piece, the knight. You'll learn to love it." },
    },
}

L { id = "pawn", part = 1, name = "The pawn", title = "The pawn",
    intro = {
        "Pawns move straight forward one square, or two on their very first move.",
        "They capture differently: one square diagonally forward. And they never go backwards.",
        "A pawn that reaches the far row becomes any piece you like, almost always a queen. That's promotion.",
    },
    steps = {
        { fen = "8/8/8/8/8/8/4P3/8 w - - 0 1", pick = true, arrows = "e2-e4:move", want = "e2e4",
          say = { "From its starting square, a pawn may move one square or two." },
          turn = "Push your pawn two squares, to e4.", task = "Pawn to e4",
          hint = "The outlined square, two above your pawn.", good = "Two at once, but only on its first move." },
        { pick = true, want = "e4e5", arrows = "e4-e5:move", say = { "After that first move, a pawn goes one square at a time." },
          turn = "Push it one more square, to e5.", task = "Pawn to e5", hint = "The outlined square, just above your pawn.",
          good = "Slow and steady." },
        { fen = "8/8/8/3p1p2/4P3/8/8/8 w - - 0 1", pick = true, lead = "Next, how pawns capture.", want = { "e4d5", "e4f5" }, ring = "d5:attack f5:attack",
          say = { "Pawns capture one square diagonally forward, never straight ahead. Your pawn attacks both of mine." },
          turn = "Take one of my pawns, on d5 or f5. Either is fine.", task = "Take a pawn",
          hint = "Diagonally forward, onto either outlined pawn.", good = "Diagonal captures. Remember that one." },
        { fen = "8/4P3/8/8/8/8/8/8 w - - 0 1", pick = true, lead = "Last, the best thing a pawn can do.", want = "e7e8", arrows = "e7-e8:move",
          say = { "One step from the far row. When it gets there, it becomes the piece you choose." },
          turn = "Push your pawn to e8, then choose the queen from the four pieces that appear.", task = "Promote to a queen",
          hint = "Move it to the outlined square. When four pieces appear, click the queen.",
          good = "A new queen! That little pawn just became your strongest piece." },
    },
}

L { id = "king", part = 1, name = "The king", title = "The king",
    intro = {
        "The king moves one square in any direction.",
        "He's the whole game: if he's trapped, you lose. So he may never step onto a square that's attacked.",
        "In the opening, keep him safe and tucked away. In the endgame, when the board empties, he becomes a fighter.",
    },
    steps = {
        { fen = "8/8/8/8/4K3/8/8/8 w - - 0 1", pick = "e4", want = "*",
          say = { "The king steps one square at a time, any way he likes. The dots are his eight choices." },
          turn = "Move your king one square, any way you like.", task = "King one square",
          good = "One step. Not fast, but he's the most important piece on the board." },
        { fen = "8/8/8/8/4K3/r7/8/8 w - - 0 1", pick = "e4", lead = "Now a king with danger nearby.", arrows = "a3-h3:attack", want = "*",
          say = { "My rook guards its whole row, so there are no dots on it. A king may never step onto a guarded square." },
          turn = "Move your king to any square with a dot.", task = "King to a safe square",
          good = "Never into an attack. The game won't even let him." },
        { fen = "8/8/1p6/8/5p2/3K4/8/8 w - - 0 1", kind = "hunt", lead = "Now a hunt.",
          say = { "The king captures too, one square away. My pawns will stand still.",
              "Remember from the pawn lesson: a pawn attacks diagonally forward. Mine move down the board, so each one guards the two squares diagonally below it, and your king can't step there." },
          turn = "Take both of my pawns with your king.", task = "Take both pawns",
          hint = "Come at each pawn from the side or from above, never from the squares diagonally below it.",
          good = "Kings can grab anything nobody guards." },
    },
}

L { id = "check", part = 1, name = "Check", title = "Check",
    intro = {
        "When a king is attacked, that's check, and getting out of it comes before anything else.",
        "There are three ways out: move the king, block the attack, or capture the attacker.",
        "Run, block or capture. Let's try each one.",
    },
    steps = {
        { fen = "4k3/8/8/8/8/8/8/r3K3 w - - 0 1", pick = "e1", want = "*", arrows = "a1-e1:attack", ring = "e1:attack",
          say = { "My rook checks your king along the bottom row. Nothing can block it or take it, so your king has to run." },
          turn = "Step your king up, off the bottom row. Any square with a dot will do.", task = "Move out of check",
          good = "Out of the line. That's running." },
        { fen = "4k3/8/8/8/8/4N3/3PPP2/r3K3 w - - 0 1", pick = true, lead = "Here's another check.", want = "e3d1", arrows = "a1-e1:attack e3-e1-d1:move",
          say = { "This time your own pawns box your king in, so running won't work. Put a piece in the way." },
          turn = "Block the check: jump your knight to d1, between my rook and your king.", task = "Block with the knight",
          hint = "The outlined square, right beside your king.", good = "Blocked. The knight takes the hit for its king." },
        { fen = "4k3/8/8/8/R7/8/3PPP2/r3K3 w - - 0 1", pick = true, lead = "And one more.", want = "a4a1", arrows = "a1-e1:attack a4-a1:move",
          say = { "Check again, but this time your rook can reach mine." },
          turn = "Take my rook with yours.", task = "Take the rook", hint = "Straight down your rook's column, onto mine.",
          good = "Captured! Run, block or capture: those are the only ways out of check." },
    },
}

L { id = "mate", part = 1, name = "Mate or stalemate", title = "Checkmate and stalemate",
    intro = {
        "Checkmate is a check the king can't get out of: he can't run, nothing can block, nothing can capture. That wins the game.",
        "Stalemate is a trap for the winner: the side to move isn't in check but has no legal move. That's a draw.",
        "So when you're ahead, always leave the other king a square until you're ready to finish him.",
    },
    steps = {
        { fen = "6k1/5ppp/8/8/8/8/8/R5K1 w - - 0 1", pick = "a1", want = "mate",
          say = { "My king is stuck behind his own three pawns, so he can't step forward." },
          turn = "Checkmate me in one move with your rook.", task = "Checkmate in one",
          hint = "Run your rook up its column to my back row.", good = "Checkmate! He's boxed in by his own pawns." },
        { fen = "7k/8/5K2/8/8/8/8/6Q1 w - - 0 1", pick = "g1", want = "mate", lead = "Another one, with a trap in it.",
          why = { g1g6 = "Stop! After that my king isn't in check, but he has no move. That's stalemate, a draw." },
          say = { "Queen to g6 would leave my king with no move but not in check: stalemate.",
              "There's a real checkmate here, one queen move away." },
          turn = "Checkmate me in one move with your queen, and not on g6!", task = "Mate, not stalemate",
          hint = "Put your queen right next to my king, on g7, where your own king protects her.",
          good = "Checkmate, and not a stalemate in sight." },
        { fen = "k7/8/1K6/8/8/8/8/7R w - - 0 1", pick = "h1", want = "mate", lead = "One more.",
          why = { h1b1 = "Careful! That leaves my king with no move and no check. Stalemate, and a draw." },
          say = { "A rook move to b1 would stalemate me here." },
          turn = "Checkmate me in one move with your rook.", task = "Checkmate in one",
          hint = "My king is stuck in the corner. Check him along the top row.", good = "That's how to finish a winning game." },
    },
}

L { id = "castling", part = 1, name = "Castling", title = "Castling",
    intro = {
        "Castling moves two pieces at once: your king steps two squares toward a rook, and the rook jumps over to the king's other side.",
        "It tucks your king into the corner and brings a rook toward the middle.",
        "You can't castle if either piece has moved, if anything stands between them, or if the king is in check or would cross or land on an attacked square.",
    },
    steps = {
        { fen = "4k3/8/8/8/8/8/PPPPPPPP/R3K2R w KQ - 0 1", pick = true, want = "e1g1", arrows = "e1-g1:move",
          say = { "To castle, your king moves two squares toward a rook, and the rook hops over him by itself." },
          turn = "Castle kingside: your king goes two squares right, to g1.", task = "Castle kingside",
          hint = "The outlined square, two to the right of your king.", good = "King in the corner, rook in the game." },
        { fen = "4k3/8/8/8/8/8/PPPPPPPP/R3K2R w KQ - 0 1", pick = true, want = "e1c1", arrows = "e1-c1:move",
          lead = "Let's set it back up and castle the other way.",
          say = { "This time the king goes toward the rook in the far corner." },
          turn = "Castle queenside: your king goes two squares left, to c1.", task = "Castle queenside",
          hint = "The outlined square, two to the left of your king.", good = "Long castling. Same idea, other corner." },
        { fen = "4kr2/8/8/8/8/8/PPPPP1PP/R3K2R w KQ - 0 1", pick = "e1", lead = "Now one where a side is closed.", want = "e1c1", ring = "c1:move", arrows = "f8-f1:attack",
          say = { "My rook attacks f1, and your king can't pass through an attacked square. That's why g1 has no dot: castling kingside isn't allowed." },
          turn = "Castle queenside instead, to c1.", task = "Castle queenside",
          hint = "The outlined square, two to the left of your king.", good = "Exactly. Always check the squares the king passes." },
    },
}

L { id = "enpassant", part = 1, name = "En passant", title = "En passant",
    intro = {
        "En passant is the strangest rule in chess. It's French for 'in passing'.",
        "When a pawn moves two squares and lands right beside your pawn, you may capture it as if it had moved only one.",
        "You only get the chance on the very next move. Wait, and it's gone.",
    },
    steps = {
        { fen = "4k3/3p4/8/4P3/8/8/8/4K3 b - - 0 1", pre = "d7d5", side = "w", pick = true, want = "e5d6", ring = "d6:move d5:attack",
          arrows = "e5-d6:move", say = { "Watch my pawn: it moves two squares and lands right beside yours." },
          turn = "Take it en passant: your pawn goes diagonally to d6, the square mine skipped over.",
          task = "Take en passant", hint = "The outlined square right behind my pawn.",
          good = "Your pawn lands on d6 and mine disappears. In passing!" },
        { fen = "4k3/5p2/8/6P1/8/8/8/4K3 b - - 0 1", pre = "f7f5", lead = "Here's another chance.", side = "w", pick = true, want = "g5f6", ring = "f6:move f5:attack",
          say = { "Watch my pawn again. It's now or never." },
          turn = "Take my pawn en passant, landing on f6.", task = "Take en passant",
          hint = "The outlined square right behind my pawn.", good = "You'll catch people with that one." },
    },
}

L { id = "notation", part = 1, name = "Reading the moves", title = "Reading the moves",
    intro = {
        "Players write moves in a short code called notation. It's what the moves panel on the right shows.",
        "A pawn move is just the square it lands on, so e4 means a pawn moves to e4.",
        "Other pieces get a capital letter first: K king, Q queen, R rook, B bishop, and N knight, because K was taken.",
    },
    steps = {
        { fen = START, pick = true, want = "e2e4", reply = "e7e5", replySay = "e5: my pawn moves to e5. See it in the panel?",
          arrows = "e2-e4:move", say = { "Watch the moves panel as we play." },
          turn = "Play e4: push the pawn in front of your king to e4.", task = "Play e4", hint = "The outlined square, e4." },
        { pick = true, want = "g1f3", reply = "b8c6", replySay = "Nc6: my knight moves to c6.", arrows = "g1-g3-f3:move",
          say = { "Nf3 means knight to f3." }, turn = "Play Nf3: your knight to f3.", task = "Play Nf3",
          hint = "The outlined square, f3." },
        { pick = true, want = "f1b5", reply = "a7a6", replySay = "a6: my pawn moves to a6 and attacks your bishop.", arrows = "f1-b5:move",
          say = { "Bb5 means bishop to b5." }, turn = "Play Bb5: your bishop to b5.", task = "Play Bb5",
          hint = "The outlined square, b5." },
        { pick = true, want = "b5c6", reply = "d7c6", replySay = "dxc6: when a pawn captures, it's written with the column it came from, then x.",
          arrows = "b5-c6:move", say = { "An x means a capture. Bxc6 means bishop takes on c6." },
          turn = "Play Bxc6: take my knight with your bishop.", task = "Play Bxc6", hint = "My knight, on the outlined square." },
        { pick = true, want = "e1g1", arrows = "e1-g1:move",
          say = { "O-O means castling on the king's side, and O-O-O on the queen's side." },
          turn = "Play O-O: castle, your king two squares right, to g1.", task = "Play O-O", hint = "The outlined square, g1.",
          good = { "Look at the panel: there's your O-O.",
              "You'll also see + for check, # for checkmate, and =Q when a pawn becomes a queen." } },
    },
}

L { id = "pawnwars", part = 1, name = "Pawn Wars", title = "Pawn Wars",
    intro = {
        "Time for a game! Pawn Wars: just pawns, eight each.",
        "The first to get a pawn to the far row wins. Capture all my pawns, or leave me with no move, and you win too.",
        "Pawns never go back, so every push counts. Look for a pawn I can't stop.",
    },
    steps = {
        { fen = "8/pppppppp/8/8/8/8/PPPPPPPP/8 w - - 0 1", kind = "game", game = "pawnwars",
          turn = "You're White. We take turns, one pawn move each, and the first to reach the far row wins.",
          task = "Win Pawn Wars", hint = "A pawn with no enemy pawn ahead of it, on its own column or the ones beside it, can't be stopped.",
          good = "You win! That's Part 1 done. You know how every piece moves." },
    },
}

-- Part 2: Playing well -----------------------------------------------------------------

L { id = "values", part = 2, name = "Piece values", title = "Piece values",
    intro = {
        "Pieces are worth different amounts: a pawn is 1, a knight or bishop 3, a rook 5, a queen 9. The king is priceless.",
        "Use the numbers to judge trades. Giving your knight for my rook gains you two.",
        "They're a guide, not a law: a piece that's doing a big job can be worth more than its number.",
    },
    steps = {
        { fen = "4k3/8/8/3r4/4p3/2N5/8/4K3 w - - 0 1", pick = "c3", want = "c3d5", ring = "d5:attack e4:attack",
          why = { c3e4 = "A pawn's worth only one. There's something much bigger for the taking." },
          say = { "Your knight can take my rook or my pawn, and nothing protects either one." },
          turn = "Take the more valuable one with your knight.", task = "Take the bigger piece",
          hint = "A rook is worth five, a pawn just one.", good = "Five points! When things are free, take the biggest." },
        { fen = "4k3/8/8/1p6/p5n1/8/8/3QK3 w - - 0 1", pick = "d1", lead = "Here's another.", want = "d1g4", ring = "a4:attack g4:attack",
          why = { d1a4 = "My pawn on b5 protects a4, so you'd lose your queen, 9, for a pawn, 1. Ouch." },
          say = { "Your queen can take my pawn on a4 or my knight on g4. But one of them is protected." },
          turn = "Make the capture where I can't take your queen back.", task = "Make the safe capture",
          hint = "A pawn attacks diagonally forward. Which of my pieces has a pawn guarding it?",
          good = "A free knight, and your queen stays safe." },
    },
}

L { id = "lookfirst", part = 2, name = "Look before moving", title = "Look before moving",
    intro = {
        "Before every move, ask two things: what does my opponent's last move threaten, and is my move safe?",
        "Most games between new players are lost to a hanging piece: one that's attacked and not protected.",
        "Look for checks, captures and threats, yours and mine. It takes a second and saves whole games.",
    },
    steps = {
        { moves = "e2e4 e7e5 d2d4 e5d4 d1d4 b8c6", pick = "d4", want = "safe:d4", ring = "d4:attack", arrows = "c6-c4-d4:attack",
          say = { "My knight just jumped to c6, and it attacks your queen on d4." },
          turn = "Move your queen to a square where none of my pieces can take her.", task = "Save your queen",
          hint = "Before you choose a dot, check which of my pieces could reach it. Watch my bishops' diagonals too.",
          good = "Safe. Always ask what my last move attacks." },
        { moves = "e2e4 e7e5 g1f3 d8g5", want = "f3g5", lead = "Now a different game.", ring = "g5:attack",
          say = { "I just put my queen on g5. Look carefully: is she safe there?" },
          turn = "If one of your pieces can take my queen, take her!", task = "Take the queen",
          hint = "Check every piece you've moved out so far. Which one reaches g5?",
          good = "A free queen! When a piece is hanging, take it, but check it isn't a trap first." },
    },
}

L { id = "center", part = 2, name = "Take the middle", title = "Take the middle",
    intro = {
        "The four squares in the middle, d4, e4, d5 and e5, are the most important on the board.",
        "Pieces in the middle reach more squares, and pawns there give your pieces room to come out.",
        "So start most games with a pawn on e4 or d4. Moves on the edge, like a3 or h3, can wait.",
    },
    steps = {
        { fen = START, want = { "e2e4", "d2d4" }, mark = "d4:move e4:move d5:move e5:move", arrows = "e2-e4:move d2-d4:move",
          reply = { e2e4 = "e7e5", d2d4 = "d7d5" },
          say = { "The four highlighted squares are the middle." },
          turn = "Push one of your middle pawns two squares, to e4 or d4. Either is fine.", task = "Pawn to e4 or d4",
          hint = "The pawns in front of your king and queen. Follow either arrow.", good = "That's how good games begin." },
        { want = { "g1f3", "b1c3" }, reply = "bot", arrows = "g1-g3-f3:move b1-b3-c3:move",
          why = { b1a3 = "From a3 the knight reaches only four squares. A knight on the rim is dim.",
              g1h3 = "From h3 the knight reaches only four squares. A knight on the rim is dim." },
          say = { "Knights on c3 and f3 aim at the middle. On a3 or h3 they'd sit on the edge and reach only four squares." },
          turn = "Bring a knight toward the middle, to f3 or c3. Either is fine.", task = "Knight to f3 or c3",
          hint = "Your knights start on b1 and g1. Follow either arrow.",
          good = "Pawns and pieces pointed at the middle. That's the plan in almost every game." },
    },
}

L { id = "develop", part = 2, name = "Getting pieces out", title = "Getting pieces out",
    intro = {
        "Bringing a piece into the game is called developing it. In the opening, nearly every move should develop a new piece.",
        "Knights and bishops come first, usually knights a little before bishops.",
        "Moving the same piece twice, or bringing the queen out early, wastes moves while I get my pieces out.",
    },
    steps = {
        { moves = "e2e4 e7e5", want = "develop", reply = "bot",
          say = { "Your pawn's in the middle. Now bring out a knight or a bishop: your knights start on b1 and g1, your bishops on c1 and f1." },
          turn = "Bring out a knight or a bishop, to a square where I can't take it.", task = "Develop a piece",
          hint = "For example, your knight from g1 to f3, or your bishop from f1 to c4.",
          why = { d1h5 = "The queen can wait. Bring out a knight or a bishop first.", d1f3 = "The queen can wait. Bring out a knight or a bishop first." },
          good = "One piece out." },
        { want = "develop", reply = "bot", say = { "Good. Another one." },
          turn = "Bring out another knight or bishop, somewhere safe.", task = "Develop a piece",
          hint = "A knight or bishop that's still on b1, g1, c1 or f1.", good = "Two pieces out." },
        { want = "develop", reply = "bot", say = { "And one more." },
          turn = "Bring out a third knight or bishop, somewhere safe.", task = "Develop a piece",
          hint = "A knight or bishop that's still on b1, g1, c1 or f1.",
          good = "Look at that: pieces out and ready. Next, the king gets safe." },
    },
}

L { id = "castleearly", part = 2, name = "Castling early", title = "Castling early",
    intro = {
        "Once the middle opens up, a king in the center is a target.",
        "Castling early, usually in the first ten moves, tucks him away and brings a rook toward the middle.",
        "You can't castle until the knight and bishop between your king and rook have moved out of the way.",
    },
    steps = {
        { moves = "e2e4 e7e5 g1f3 b8c6 f1c4 f8c5", pick = true, want = "e1g1", reply = "g8f6", arrows = "e1-g1:move",
          say = { "Your knight and bishop on the king's side have come out, so nothing stands between your king and his rook." },
          turn = "Castle kingside: your king goes two squares right, to g1.", task = "Castle",
          hint = "The outlined square, g1.", good = "Safe and sound." },
        { moves = "e2e4 e7e5 g1f3 b8c6 d2d4 e5d4 f3d4 g8f6 b1c3 f8b4 d4c6 b7c6 f1d3 d7d5 e4d5 c6d5", pick = true, want = "e1g1",
          ring = "g1:move", arrows = "d8-e7:move e7-e1:attack", reply = "e8g8",
          lead = "Here's another game, a few moves further along.",
          say = { "The e-file, the column your king stands on, is wide open. My queen could jump to e7 and check you down it, like the arrows show." },
          turn = "Castle kingside, and get your king off that open file.", task = "Castle",
          hint = "The outlined square, g1.", good = "Now my queen and rooks can stare down the e-file all they like." },
    },
}

L { id = "fork", part = 2, name = "The fork", title = "The fork",
    intro = {
        "A fork is one piece attacking two things at once. Your opponent can save only one.",
        "Knights are the best forkers: they jump in and attack in directions people forget about.",
        "A fork is deadliest when one target is the king, because check has to be answered first.",
    },
    steps = {
        { fen = "r3k3/8/8/1N6/8/8/8/4K3 w - - 0 1", pick = "b5", want = "b5c7", reply = "e8d7", ring = "a8:attack e8:attack",
          say = { "My king on e8 and my rook on a8 stand on the same row. One knight jump attacks them both." },
          turn = "Find the square where your knight attacks my king and my rook at once.", task = "Fork king and rook",
          hint = "Look for a dot that's one knight jump from both e8 and a8.",
          good = "Check, and my rook is attacked too. I have to move my king." },
        { pick = true, want = "c7a8", ring = "a8:attack", say = { "My king had to run, so my rook is left alone." },
          turn = "Take my rook on a8.", task = "Take the rook",
          hint = "My rook, in the outlined corner.", good = "Five points for one jump." },
        { fen = "4k3/8/8/2n1n3/8/3P4/8/4K3 w - - 0 1", pick = "d3", lead = "Now a fork from a humbler piece.", want = "d3d4", reply = "e5c6", ring = "c5:attack e5:attack",
          say = { "Even a pawn can do it. My two knights are standing side by side." },
          turn = "Push your pawn one square, so it attacks both of my knights.", task = "Fork with the pawn",
          hint = "A pawn attacks the two squares diagonally in front of it. From d4 it would attack c5 and e5.",
          good = "Both knights attacked. I can only save one." },
        { pick = true, want = "d4c5", ring = "c5:attack", say = { "I saved my knight from e5. The other one is still there." },
          turn = "Take my knight on c5.", task = "Take the knight",
          hint = "My knight, on the outlined square.", good = "A knight for free. Look for forks every move." },
    },
}

L { id = "pin", part = 2, name = "The pin", title = "The pin",
    intro = {
        "A pin is when a piece can't move because something more valuable stands behind it.",
        "Bishops, rooks and queens make pins along their lines.",
        "If the piece behind is the king, the pinned piece can't move at all. Then you can pile up on it.",
    },
    steps = {
        { fen = "4k3/7p/2n5/8/3P4/8/8/4KB2 w - - 0 1", pick = true, want = "f1b5", reply = "h7h6", arrows = "f1-b5:move",
          say = { "My knight on c6 stands in front of my king on e8, on one diagonal." },
          turn = "Bring your bishop to b5, on that same diagonal.", task = "Pin the knight",
          hint = "The outlined square, b5.", good = "Pinned. My knight can't move without exposing my king." },
        { pick = true, want = "d4d5", reply = "e8e7", ring = "c6:attack", arrows = "d4-d5:move",
          say = { "A pinned piece can't run away. Attack it." },
          turn = "Push your pawn to d5, where it attacks my knight.", task = "Attack the knight",
          hint = "The outlined square just above your pawn.", good = "It can't escape in time." },
        { pick = true, want = "d5c6", ring = "c6:attack", say = { "Now take it." }, turn = "Take my knight with your pawn.",
          task = "Take the knight", hint = "My knight, on the outlined square.",
          good = "That's the pin: freeze a piece, then win it." },
    },
}

-- Part 3: Openings ---------------------------------------------------------------------

L { id = "fourmove", part = 3, name = "Four-move mate", title = "The four-move mate",
    intro = {
        "This one catches more new players than anything: four moves and it's over. You'll learn to land it, then to stop it.",
        "The idea: a bishop on c4 and a queen on h5 or f3 both aim at f7, the square only Black's king protects.",
        "It only works against someone who isn't looking, and if they are, your queen is out early and gets chased. So above all, learn to stop it.",
    },
    watch = { "Here's how it goes, all four moves. Just watch.", "And here's how Black stops it." },
    outro = {
        "Remember the warning signs: a bishop on c4 and a queen on h5 or f3, both aiming at f7.",
        "Stop it calmly, with g6, Qe7 or Nf6, and the early queen becomes a target you can chase while you bring your pieces out.",
        "And don't count on it yourself: a player who's looking will stop it. Getting your pieces out and castling win more games.",
    },
    steps = {
        { fen = START, pick = true, want = "e2e4", reply = "e7e5", arrows = "e2-e4:move",
          say = { "Start with e4. It opens lines for your queen and your bishop." },
          turn = "Play e4: push the pawn in front of your king to e4.", task = "Play e4", hint = "The outlined square, e4." },
        { pick = true, want = "f1c4", reply = "b8c6", arrows = "f1-c4:move", ring = "f7:attack",
          say = { "Now bring your bishop out, aiming at f7." }, turn = "Play Bc4: your bishop to c4.", task = "Bishop to c4",
          hint = "The outlined square, c4." },
        { pick = true, want = { "d1h5", "d1f3" }, reply = { d1h5 = "g8f6", d1f3 = "c6d4" },
          arrows = "d1-h5:move c4-f7:attack", ring = "f7:attack f3:move",
          replySay = { d1h5 = "Knight to f6, to attack your queen. Big mistake, and you're about to show me why.",
              d1f3 = "Knight to d4, to attack your queen. Big mistake, and you're about to show me why." },
          say = { "Now your queen joins in. From h5 or f3 she aims at f7 too, so two of your pieces are on it." },
          turn = "Play Qh5 or Qf3: your queen to either square. Both work.", task = "Queen to h5 or f3",
          hint = "Either outlined square." },
        { pick = true, want = { "h5f7", "f3f7" }, ring = "f7:attack", arrows = "h5-f7:move f3-f7:move c4-f7:defend",
          why = { c4f7 = "Bishop takes is only check: my king steps to e7. Capture with the queen, with the bishop protecting her." },
          say = { "Capture on f7 with the queen, not the bishop: the queen also covers e7, my king's only escape." },
          turn = "Play Qxf7: take my pawn on f7 with your queen. That's checkmate.", task = "Queen takes f7",
          hint = "My pawn, on the outlined square.", good = "Checkmate in four moves! Now let's make sure nobody does it to you." },
        { fen = START, side = "b", pre = "e2e4", pick = true, want = "e7e5", reply = "f1c4", arrows = "e7-e5:move",
          lead = "Now let's swap sides.", say = { "You're Black, and I'll try it on you. I start with e4." },
          turn = "Play e5: push your king's pawn two squares, to e5.", task = "Play e5", hint = "The outlined square, e5." },
        { pick = true, want = "b8c6", reply = "d1h5", arrows = "b8-b6-c6:move c4-f7:attack", ring = "f7:attack",
          why = { g8f6 = "A good move too! Let's play Nc6 today, so you can see the trap coming." },
          say = { "My bishop is aiming at your f7. Bring out a knight." }, turn = "Play Nc6: your knight to c6.",
          task = "Knight to c6", hint = "The outlined square, c6." },
        { pick = true, want = "g7g6", reply = "h5f3", arrows = "h5-f7:attack c4-f7:attack g7-g6:move", ring = "f7:attack",
          why = { g8f6 = "That's the trap! Nf6 attacks my queen but leaves f7, and Qxf7 is checkmate.",
              d8e7 = "That protects f7 too, nicely. Today, let's practise the other answer: g6.",
              d8f6 = "That protects f7 too, nicely. Today, let's practise the other answer: g6." },
          say = { "Queen to h5: I'm threatening Qxf7, checkmate." },
          turn = "Stop it with g6: push that pawn one square. It blocks my queen's line and attacks her.", task = "Play g6",
          hint = "The outlined square, g6.", good = "My queen has to move." },
        { pick = true, want = "g8f6", arrows = "f3-f7:attack g8-g6-f6:move", ring = "f7:attack",
          say = { "Queen to f3: the same threat on f7, from another direction." },
          turn = "Block it with Nf6: your knight to f6.", task = "Knight to f6", hint = "The outlined square, f6.",
          good = "Stopped cold. Your knight's out and my queen has wasted two moves. That's the price of bringing her out early." },
    },
}

L { id = "italian", part = 3, name = "Italian Game", title = "The Italian Game",
    intro = {
        "Today: the Italian Game, one of the oldest openings there is. Your pieces come out fast and aim right at the middle.",
        "The plan: knight to f3, bishop to c4 aiming at f7, then c3 and d4 for a big pawn center.",
        "Its strengths are quick development, simple ideas and real chances to attack. Its weakness: Black has good answers, and if your center gets broken up, the attack fizzles.",
        "Use it when Black answers e4 with e5. Against other answers, like the Sicilian, you'll need something else. That's lesson 8 of this part.",
    },
    watch = { "Here's the whole line first. Just watch." },
    outro = {
        "From here, castle and get a rook to e1. Black's best answer is usually d5, hitting your center, so be ready to trade and keep your pieces active.",
        "If your center holds, pushing d5 or e5 drives my knights back and cramps my game.",
        "There's also a quieter version with d3 instead of d4: slower, but safe, and very popular.",
    },
    steps = {
        { fen = START, pick = true, want = "e2e4", reply = "e7e5", arrows = "e2-e4:move", say = { "e4 first, claiming the middle." },
          turn = "Play e4: push your king's pawn two squares.", task = "Play e4", hint = "The outlined square, e4." },
        { pick = true, want = "g1f3", reply = "b8c6", replySay = "Nc6: my knight protects my pawn.", arrows = "g1-g3-f3:move", ring = "e5:attack",
          say = { "Nf3 attacks my e5 pawn and covers the middle." }, turn = "Play Nf3: your knight to f3.",
          task = "Knight to f3", hint = "The outlined square, f3." },
        { pick = true, want = "f1c4", reply = "f8c5", replySay = "Bc5: I copy you. My bishop aims at your f2.", arrows = "f1-c4:move", ring = "f7:attack",
          say = { "Now the star of the show. See f7? Only my king protects it, so that's our target." },
          turn = "Play Bc4: your bishop to c4, aiming at f7.", task = "Bishop to c4", hint = "The outlined square, c4." },
        { pick = true, want = "c2c3", reply = "g8f6", arrows = "c2-c3:move", mark = "d4:move",
          say = { "c3 looks quiet, but it gets ready for d4: two pawns in the middle." },
          turn = "Play c3: push your c-pawn one square.", task = "Play c3", hint = "The outlined square, c3." },
        { pick = true, want = "d2d4", reply = "e5d4", arrows = "d2-d4:move", say = { "Now strike the middle with d4." },
          turn = "Play d4: push your d-pawn two squares.", task = "Play d4", hint = "The outlined square, d4." },
        { pick = true, want = "c3d4", reply = "c5b4", replySay = "Bb4: check! Your king has to deal with it.", arrows = "c3-d4:move",
          say = { "I took on d4. Take back with your c-pawn, and you'll have two big pawns in the middle." },
          turn = "Play cxd4: take my pawn with yours.", task = "Take back on d4",
          hint = "My pawn, on the outlined square." },
        { pick = true, want = "c1d2", reply = "b4d2", arrows = "b4-e1:attack c1-d2:move",
          why = { b1c3 = "That blocks too, but then I can take your e4 pawn. The bishop is the cleaner block today." },
          say = { "My bishop checks your king. Block it." }, turn = "Play Bd2: your bishop to d2, in the way of the check.",
          task = "Block with the bishop", hint = "The outlined square, d2." },
        { pick = true, want = "b1d2", arrows = "b1-d1-d2:move",
          say = { "I took your bishop, with check again. Take back with your knight." },
          turn = "Play Nbxd2: take my bishop with your knight.", task = "Knight takes d2",
          hint = "My bishop, on the outlined square.", good = "Pawns on d4 and e4, pieces out, castling next. That's the Italian dream." },
    },
}

L { id = "ruylopez", part = 3, name = "Ruy Lopez", title = "The Ruy Lopez",
    intro = {
        "The Ruy Lopez, also called the Spanish, is a favourite of world champions.",
        "Instead of aiming at f7, your bishop puts pressure on the knight on c6, the piece that protects e5. It's slow, deep pressure.",
        "Its strength is a lasting edge in rich positions. Its weakness: there's a lot to learn, and Black has many solid defences.",
        "It suits patient players. If you want a quick attack, the Italian is simpler.",
    },
    watch = { "Here's the whole line first. Just watch." },
    outro = {
        "From here, White usually plays h3 and d4 for a big center, and often brings the b1 knight round through d2 and f1 to g3.",
        "Your bishop on b3 keeps aiming at f7, and it often matters much later in the game.",
        "Expect a long game of slow maneuvering, not a quick knockout. Patience wins it.",
    },
    steps = {
        { fen = START, pick = true, want = "e2e4", reply = "e7e5", arrows = "e2-e4:move", say = { "The same start as the Italian." },
          turn = "Play e4: push your king's pawn two squares.", task = "Play e4", hint = "The outlined square, e4." },
        { pick = true, want = "g1f3", reply = "b8c6", arrows = "g1-g3-f3:move", ring = "e5:attack", say = { "Nf3, attacking my e5 pawn." },
          turn = "Play Nf3: your knight to f3.", task = "Knight to f3", hint = "The outlined square, f3." },
        { pick = true, want = "f1b5", reply = "a7a6", replySay = "a6: my pawn asks your bishop what it wants.", arrows = "f1-b5:move", ring = "c6:attack",
          say = { "Here's the difference: your bishop goes to b5, where it pressures my knight, and my knight is what protects e5." },
          turn = "Play Bb5: your bishop to b5.", task = "Bishop to b5", hint = "The outlined square, b5." },
        { pick = true, want = "b5a4", reply = "g8f6", arrows = "b5-a4:move",
          why = { b5c6 = "Taking is playable too, but keeping your bishop keeps the pressure. Step back to a4." },
          say = { "My pawn attacks your bishop. Step back, but stay on the same diagonal." },
          turn = "Play Ba4: your bishop steps back to a4.", task = "Bishop to a4", hint = "The outlined square, a4." },
        { pick = true, want = "e1g1", reply = "f8e7", arrows = "e1-g1:move",
          say = { "Castle now. Your e4 pawn looks loose, but it's well looked after." },
          turn = "Castle: your king two squares right, to g1.", task = "Castle", hint = "The outlined square, g1." },
        { pick = true, want = "f1e1", reply = "b7b5", arrows = "f1-e1:move", say = { "Your rook to e1 protects e4 and joins the middle." },
          turn = "Play Re1: your rook to e1.", task = "Rook to e1", hint = "The outlined square, e1." },
        { pick = true, want = "a4b3", reply = "d7d6", arrows = "a4-b3:move", say = { "My pawn attacks your bishop again. Retreat it, still aiming at f7." },
          turn = "Play Bb3: your bishop to b3.", task = "Bishop to b3", hint = "The outlined square, b3." },
        { pick = true, want = "c2c3", arrows = "c2-c3:move", say = { "c3 gets ready for d4, just like in the Italian." },
          turn = "Play c3: push your c-pawn one square.", task = "Play c3", hint = "The outlined square, c3.",
          good = "That's the main line of the Ruy Lopez, played for centuries." },
    },
}

L { id = "london", part = 3, name = "London System", title = "The London System",
    intro = {
        "The London System is more a setup than a line: d4, Bf4, e3, Nf3, c3, and your pieces go to the same squares nearly every game.",
        "Its strength: it's easy to learn and very solid, and you'll rarely be surprised, because you play much the same against almost anything.",
        "Its weakness: it's calm. If Black sets up well you'll get a quiet, equal game, and if you want a sharp fight from move one, it won't give you one.",
    },
    watch = { "Here's the whole line first. Just watch." },
    outro = {
        "Next, castle, then look for Ne5, or a pawn push to e4 that frees your pieces.",
        "Watch for my queen jumping to b6 to attack your b2 pawn once your bishop has left c1. Qb3 or Qc2 is a calm answer.",
        "Learn it once and you'll have a plan against almost anything Black plays.",
    },
    steps = {
        { fen = START, pick = true, want = "d2d4", reply = "d7d5", arrows = "d2-d4:move", say = { "Start with d4." },
          turn = "Play d4: push your queen's pawn two squares.", task = "Play d4", hint = "The outlined square, d4." },
        { pick = true, want = "c1f4", reply = "g8f6", arrows = "c1-f4:move",
          say = { "The London's trademark: your bishop comes out to f4 early, before e3 would shut it in." },
          turn = "Play Bf4: your bishop to f4.", task = "Bishop to f4", hint = "The outlined square, f4." },
        { pick = true, want = "e2e3", reply = "e7e6", arrows = "e2-e3:move", say = { "e3 makes a solid pawn chain and opens a path for your other bishop." },
          turn = "Play e3: push your king's pawn one square.", task = "Play e3", hint = "The outlined square, e3." },
        { pick = true, want = "g1f3", reply = "f8d6", replySay = "Bd6: I challenge your bishop.", arrows = "g1-g3-f3:move",
          say = { "Knight to f3." }, turn = "Play Nf3: your knight to f3.", task = "Knight to f3",
          hint = "The outlined square, f3." },
        { pick = true, want = "f4g3", reply = "e8g8", arrows = "f4-g3:move", say = { "Don't trade bishops on d6. Step back to g3 and keep yours." },
          turn = "Play Bg3: your bishop steps back to g3.", task = "Bishop to g3", hint = "The outlined square, g3." },
        { pick = true, want = "f1d3", reply = "c7c5", arrows = "f1-d3:move", say = { "Your other bishop goes to d3, aiming at my kingside." },
          turn = "Play Bd3: your bishop to d3.", task = "Bishop to d3", hint = "The outlined square, d3." },
        { pick = true, want = "c2c3", reply = "b8c6", arrows = "c2-c3:move", say = { "c3 holds your d4 pawn steady." },
          turn = "Play c3: push your c-pawn one square.", task = "Play c3", hint = "The outlined square, c3." },
        { pick = true, want = "b1d2", arrows = "b1-d1-d2:move", say = { "The last piece: your knight goes to d2." },
          turn = "Play Nd2: your knight to d2.", task = "Knight to d2", hint = "The outlined square, d2.",
          good = "That's the London: every piece in its spot. Castle next, and you're ready for anything." },
    },
}

L { id = "queensgambit", part = 3, name = "Queen's Gambit", title = "The Queen's Gambit",
    intro = {
        "In the Queen's Gambit, you offer a pawn with c4 to pull Black's d-pawn away from the middle.",
        "It's not a real sacrifice: if Black takes it, you usually win it back and own the center.",
        "Its strengths are a strong center and lasting pressure. Its weakness: chase the pawn too soon and your pieces fall behind.",
        "It's for players who start with d4. If Black doesn't answer d5, the ideas change.",
    },
    watch = { "Here's the whole line first. Just watch." },
    outro = {
        "From here, you'll look to win back the pawn on d4, or use your lead in development to attack while my king is still in the middle.",
        "Today Black took the gambit. More often they decline it, with e6 or c6. You'll play the e6 version from Black's side in the last lesson of this part.",
        "Either way, the Queen's Gambit gives you the center and clear plans.",
    },
    steps = {
        { fen = START, pick = true, want = "d2d4", reply = "d7d5", arrows = "d2-d4:move", say = { "d4 first." },
          turn = "Play d4: push your queen's pawn two squares.", task = "Play d4", hint = "The outlined square, d4." },
        { pick = true, want = "c2c4", reply = "d5c4", replySay = "dxc4: I take it. That's the Queen's Gambit Accepted.", arrows = "c2-c4:move",
          ring = "d5:attack", say = { "c4 is the gambit: your pawn offers itself to my d5 pawn." },
          turn = "Play c4: push your c-pawn two squares.", task = "Play c4", hint = "The outlined square, c4." },
        { pick = true, want = "e2e4", reply = "e7e5", arrows = "e2-e4:move", say = { "My pawn left the middle, so take the middle with e4." },
          turn = "Play e4: push your king's pawn two squares.", task = "Play e4", hint = "The outlined square, e4." },
        { pick = true, want = "g1f3", reply = "e5d4", arrows = "g1-g3-f3:move", ring = "e5:attack", say = { "Knight to f3, attacking my e5 pawn." },
          turn = "Play Nf3: your knight to f3.", task = "Knight to f3", hint = "The outlined square, f3." },
        { pick = true, want = "f1c4", reply = "b8c6", arrows = "f1-c4:move", say = { "I took your d4 pawn too. First, win back the gambit pawn on c4." },
          turn = "Play Bxc4: take my pawn on c4 with your bishop.", task = "Bishop takes c4",
          hint = "My pawn, on the outlined square." },
        { pick = true, want = "e1g1", arrows = "e1-g1:move", say = { "Castle, and your pieces all point at my king." },
          turn = "Castle: your king two squares right, to g1.", task = "Castle", hint = "The outlined square, g1.",
          good = "You're a pawn down for now, but your pieces are out, your king is safe and mine is still in the middle. That's what a gambit buys: time." },
    },
}

L { id = "e5", part = 3, name = "e5 against e4", title = "e5 against e4",
    intro = {
        "When White opens with e4, the classical answer is e5: claim your share of the middle.",
        "It leads to open games where pieces come out fast, so everything from Part 2 applies.",
        "Its strength: natural moves and a fair share of the center. Its weakness: the game opens early, so a careless move gets punished fast.",
        "You'll need to know the Italian and Ruy Lopez ideas from the other side. Let's play the Italian as Black.",
    },
    watch = { "Here's the whole line first, with you as Black. Just watch." },
    outro = {
        "That d5 is the key move against the Italian: it breaks up White's center before it can roll forward.",
        "Next, castle and bring out the rest of your pieces. If White takes on d5, take back with your knight: it's strong in the middle.",
        "Against the Ruy Lopez the same rules hold: develop, castle, and look for d5 to fight back in the middle.",
    },
    steps = {
        { fen = START, side = "b", pre = "e2e4", pick = true, want = "e7e5", reply = "g1f3", replySay = "Nf3: my knight attacks your e5 pawn.",
          arrows = "e7-e5:move", say = { "You're Black this time, at the bottom of the board. I open with e4." },
          turn = "Play e5: push your king's pawn two squares.", task = "Play e5", hint = "The outlined square, e5." },
        { pick = true, want = "b8c6", reply = "f1c4", replySay = "Bc4: the Italian. I'm aiming at your f7.", arrows = "b8-b6-c6:move",
          say = { "Protect your pawn and bring out a piece in one move." }, turn = "Play Nc6: your knight to c6.",
          task = "Knight to c6", hint = "The outlined square, c6." },
        { pick = true, want = "f8c5", reply = "c2c3", arrows = "f8-c5:move", say = { "Copy me: your bishop to c5, aiming at my f2." },
          turn = "Play Bc5: your bishop to c5.", task = "Bishop to c5", hint = "The outlined square, c5." },
        { pick = true, want = "g8f6", reply = "d2d4", arrows = "g8-g6-f6:move", ring = "e4:attack", say = { "Your knight to f6 attacks my e4 pawn." },
          turn = "Play Nf6: your knight to f6.", task = "Knight to f6", hint = "The outlined square, f6." },
        { pick = true, want = "e5d4", reply = "c3d4", arrows = "e5-d4:move", say = { "I struck the middle with d4. Take it." },
          turn = "Play exd4: take my pawn with yours.", task = "Take on d4",
          hint = "My pawn, on the outlined square." },
        { pick = true, want = "c5b4", reply = "c1d2", arrows = "c5-b4:move", say = { "A check with your bishop gains time." },
          turn = "Play Bb4: your bishop to b4. That's check.", task = "Bishop to b4",
          hint = "The outlined square, b4." },
        { pick = true, want = "b4d2", reply = "b1d2", arrows = "b4-d2:move", say = { "I blocked with my bishop. Trade bishops." },
          turn = "Play Bxd2: take my bishop with yours.", task = "Take on d2", hint = "My bishop, on the outlined square." },
        { pick = true, want = "d7d5", arrows = "d7-d5:move", say = { "Now hit back at my big center." },
          turn = "Play d5: push your queen's pawn two squares.", task = "Play d5", hint = "The outlined square, d5.",
          good = "My center's under fire and you're ready to castle. That's e5 done right." },
    },
}

L { id = "carokann", part = 3, name = "Caro-Kann", title = "The Caro-Kann",
    intro = {
        "The Caro-Kann starts 1.e4 c6. You get ready to play d5 and challenge White's center with a pawn.",
        "Your light-squared bishop gets out before e6 can shut it in. That's the Caro-Kann's big idea.",
        "Its strengths: it's very solid, with healthy pawns and few weaknesses. Its weakness: it's a little passive, and you defend for a while before you attack.",
        "If you want fireworks early, try e5 or the Sicilian.",
    },
    watch = { "Here's the whole line first, with you as Black. Just watch." },
    outro = {
        "From here, play e6, then your other knight to f6, your bishop to d6 or e7, and castle.",
        "White usually has a little more space. Finish developing, then strike back with c5 or e5 to free your game.",
        "It won't win quickly, but it rarely loses quickly either.",
    },
    steps = {
        { fen = START, side = "b", pre = "e2e4", pick = true, want = "c7c6", reply = "d2d4", arrows = "c7-c6:move", mark = "d5:move",
          say = { "You're Black. I open with e4. Answer quietly with c6, getting ready for d5." },
          turn = "Play c6: push your c-pawn one square.", task = "Play c6", hint = "The outlined square, c6." },
        { pick = true, want = "d7d5", reply = "b1c3", replySay = "Nc3: my knight protects my e4 pawn.", arrows = "d7-d5:move",
          say = { "Now challenge my center." }, turn = "Play d5: push your queen's pawn two squares.", task = "Play d5",
          hint = "The outlined square, d5." },
        { pick = true, want = "d5e4", reply = "c3e4", arrows = "d5-e4:move", say = { "Take my pawn." },
          turn = "Play dxe4: take my pawn with yours.", task = "Take on e4", hint = "My pawn, on the outlined square." },
        { pick = true, want = "c8f5", reply = "e4g3", replySay = "Ng3: my knight attacks your bishop.", arrows = "c8-f5:move",
          say = { "The Caro-Kann's point: your bishop gets out before you play e6." },
          turn = "Play Bf5: your bishop to f5.", task = "Bishop to f5", hint = "The outlined square, f5." },
        { pick = true, want = "f5g6", reply = "h2h4", replySay = "h4: my pawn is coming for your bishop.", arrows = "f5-g6:move",
          say = { "Step your bishop back to g6." }, turn = "Play Bg6: your bishop steps back to g6.", task = "Bishop to g6",
          hint = "The outlined square, g6." },
        { pick = true, want = "h7h6", reply = "g1f3", arrows = "h7-h6:move", say = { "Give your bishop a square to hide on, h7." },
          turn = "Play h6: push your h-pawn one square.", task = "Play h6", hint = "The outlined square, h6." },
        { pick = true, want = "b8d7", arrows = "b8-d8-d7:move", say = { "Your knight goes to d7, keeping everything tidy." },
          turn = "Play Nd7: your knight to d7.", task = "Knight to d7", hint = "The outlined square, d7.",
          good = "Solid as a rock. That's the Caro-Kann." },
    },
}

L { id = "sicilian", part = 3, name = "Sicilian", title = "The Sicilian",
    intro = {
        "The Sicilian, 1.e4 c5, is the most popular answer to e4 at every level.",
        "You fight for d4 from the side, so the game turns unbalanced. That's great when you need to win.",
        "Its strengths: rich, double-edged play and real winning chances for Black. Its weakness: White often attacks your king fast, and there's a lot of theory to know.",
        "If you'd like a quiet game, the Caro-Kann is calmer.",
    },
    watch = { "Here's the whole line first, with you as Black. Just watch." },
    outro = {
        "From here, Black usually plays e5 or e6, develops, and castles kingside.",
        "Your c-file is half open, so a rook on c8 can press on c3 and c2. And trading your c-pawn for White's d-pawn left you an extra center pawn.",
        "Expect White to throw pawns at your king. Count your defenders, and strike back in the center or on the queenside.",
    },
    steps = {
        { fen = START, side = "b", pre = "e2e4", pick = true, want = "c7c5", reply = "g1f3", arrows = "c7-c5:move", mark = "d4:attack",
          say = { "You're Black. I play e4. Answer from the side: c5 attacks d4." },
          turn = "Play c5: push your c-pawn two squares.", task = "Play c5", hint = "The outlined square, c5." },
        { pick = true, want = "d7d6", reply = "d2d4", arrows = "d7-d6:move", say = { "d6 keeps my knight out of e5 and opens a path for your bishop." },
          turn = "Play d6: push your queen's pawn one square.", task = "Play d6", hint = "The outlined square, d6." },
        { pick = true, want = "c5d4", reply = "f3d4", arrows = "c5-d4:move", say = { "Trade your side pawn for my center pawn. Good deal." },
          turn = "Play cxd4: take my pawn with yours.", task = "Take on d4", hint = "My pawn, on the outlined square." },
        { pick = true, want = "g8f6", reply = "b1c3", arrows = "g8-g6-f6:move", ring = "e4:attack", say = { "Your knight to f6 attacks my e4 pawn." },
          turn = "Play Nf6: your knight to f6.", task = "Knight to f6", hint = "The outlined square, f6." },
        { pick = true, want = "a7a6", arrows = "a7-a6:move", say = { "And a6: a quiet move that keeps my knights and bishops off b5." },
          turn = "Play a6: push your a-pawn one square.", task = "Play a6", hint = "The outlined square, a6.",
          good = "That's the Najdorf, the favourite of world champions Bobby Fischer and Garry Kasparov." },
    },
}

L { id = "qgd", part = 3, name = "Gambit Declined", title = "The Queen's Gambit Declined",
    intro = {
        "When White plays the Queen's Gambit, you don't have to take the pawn. Declining with e6 keeps your center pawn strong.",
        "Its strength: it's one of the most solid defences in chess, trusted by world champions for over a century.",
        "Its weakness: your light-squared bishop is stuck behind e6 for a while, and your game can feel a little cramped.",
        "Play it against d4 and c4 when you want a safe, sound game.",
    },
    watch = { "Here's the whole line first, with you as Black. Just watch." },
    outro = {
        "From here, play c6, then free your game with c5 or e5 at the right moment.",
        "Your problem piece is the bishop on c8. Free it with b6 and Bb7, or later with e5.",
        "Patience is the whole idea: let White push, and hit back once your pieces are ready.",
    },
    steps = {
        { fen = START, side = "b", pre = "d2d4", pick = true, want = "d7d5", reply = "c2c4", replySay = "c4: the Queen's Gambit.",
          arrows = "d7-d5:move", say = { "You're Black. I start with d4." }, turn = "Play d5: push your queen's pawn two squares.",
          task = "Play d5", hint = "The outlined square, d5." },
        { pick = true, want = "e7e6", reply = "b1c3", arrows = "e7-e6:move", ring = "d5:defend",
          why = { d5c4 = "Taking is the Accepted version. Today, decline: support your d5 pawn instead." },
          say = { "Don't take my pawn. Support your d5 pawn with e6." }, turn = "Play e6: push your king's pawn one square.",
          task = "Play e6", hint = "The outlined square, e6." },
        { pick = true, want = "g8f6", reply = "c1g5", replySay = "Bg5: I pin your knight to your queen.", arrows = "g8-g6-f6:move",
          say = { "Your knight to f6." }, turn = "Play Nf6: your knight to f6.", task = "Knight to f6",
          hint = "The outlined square, f6." },
        { pick = true, want = "f8e7", reply = "e2e3", arrows = "f8-e7:move", say = { "Put your bishop between my bishop and your queen to end the pin." },
          turn = "Play Be7: your bishop to e7.", task = "Bishop to e7", hint = "The outlined square, e7." },
        { pick = true, want = "e8g8", reply = "g1f3", arrows = "e8-g8:move", say = { "Castle." },
          turn = "Castle: your king two squares toward the rook, to g8.", task = "Castle", hint = "The outlined square, g8." },
        { pick = true, want = "b8d7", arrows = "b8-d8-d7:move", say = { "Your knight to d7. Everything's protected." },
          turn = "Play Nbd7: your knight to d7.", task = "Knight to d7", hint = "The outlined square, d7.",
          good = "That's the Queen's Gambit Declined. Very hard to crack." },
    },
}

-- Part 4: Checkmates -------------------------------------------------------------------

L { id = "backrank", part = 4, name = "Back rank", title = "The back-rank mate",
    intro = {
        "The back-rank mate: a rook or queen checks the king along his back row, and his own pawns block his way out.",
        "It's the most common mate between new players.",
        "To stop it, give your king a window: a pawn move like h3 gives him a square to breathe.",
    },
    steps = {
        { fen = "6k1/5ppp/8/8/8/8/5PPP/3R2K1 w - - 0 1", want = "mate", say = { "The classic. My king is stuck behind his pawns." },
          turn = "Checkmate me in one move.", task = "Checkmate in one", hint = "Your rook, all the way to my back row.",
          good = "Boxed in by his own pawns." },
        { pool = "backrank", n = 1, say = { "Now the same idea in a real game." } },
        { pool = "backrank", n = 2, say = { "Another one, a little harder." } },
    },
}

L { id = "queenbishop", part = 4, name = "Queen and bishop", title = "Queen and bishop",
    intro = {
        "The queen attacks, the bishop protects her. Together they mate a castled king again and again.",
        "Watch for a bishop aiming at the square next to the king, then land the queen there.",
        "It fails if a defender can capture the queen, so count the defenders of that square first.",
    },
    steps = {
        { fen = "5rk1/5pp1/8/7Q/8/3B4/8/6K1 w - - 0 1", want = "mate", arrows = "d3-h7:defend",
          say = { "My king has lost his h-pawn, and your bishop already aims at h7." },
          turn = "Checkmate me in one move.", task = "Checkmate in one", hint = "Your queen lands on h7, protected by the bishop.",
          good = "The queen strikes, the bishop backs her up." },
        { pool = "queen-bishop", n = 1, say = { "Now the same idea in a real game." } },
        { pool = "queen-bishop", n = 2, say = { "Another one, a little harder." } },
    },
}

L { id = "queenknight", part = 4, name = "Queen and knight", title = "Queen and knight",
    intro = {
        "A queen and a knight make a deadly pair: the knight covers squares the queen can't easily reach.",
        "Usually the knight protects the queen as she lands next to the king.",
        "Knights are slow, so this mate needs the knight close already.",
    },
    steps = {
        { fen = "5rk1/5p1p/8/5N2/6Q1/8/8/6K1 w - - 0 1", want = "mate", arrows = "f5-f7-g7:defend",
          say = { "Your knight on f5 protects g7." }, turn = "Checkmate me in one move.", task = "Checkmate in one",
          hint = "Your queen lands on g7, protected by the knight.", good = "The knight holds the square, the queen does the rest." },
        { pool = "queen-knight", n = 1, say = { "Now the same idea in a real game." } },
        { pool = "queen-knight", n = 2, say = { "Another one, a little harder." } },
    },
}

L { id = "rookbishop", part = 4, name = "Rook and bishop", title = "Rook and bishop",
    intro = {
        "A rook checks, and a bishop covers the squares the king would run to.",
        "Long-range teamwork: the bishop can help from across the board.",
        "Look for a bishop on a long diagonal pointing at the king's corner.",
    },
    steps = {
        { fen = "7k/6p1/8/8/8/3B4/8/4R1K1 w - - 0 1", want = "mate", arrows = "d3-h7:defend",
          say = { "Your bishop on d3 covers h7, my king's only way out. My back row is open." },
          turn = "Checkmate me in one move.", task = "Checkmate in one",
          hint = "Your rook to my back row: h7 is covered and g7 is his own pawn.", good = "Rook checks, bishop seals the exit." },
        { pool = "rook-bishop", n = 1, say = { "Now the same idea in a real game." } },
        { pool = "rook-bishop", n = 2, say = { "Another one, a little harder." } },
    },
}

L { id = "rookknight", part = 4, name = "Rook and knight", title = "Rook and knight",
    intro = {
        "A king in the corner is a target for a rook and a knight together.",
        "The knight protects the rook and covers an escape square at the same time.",
        "It's an old pattern, and it still catches people every day.",
    },
    steps = {
        { fen = "7k/R7/5N2/8/8/8/8/K7 w - - 0 1", want = "mate", say = { "My king's in the corner, and your knight is close." },
          turn = "Checkmate me in one move.", task = "Checkmate in one",
          hint = "Your rook to h7: the knight protects it there and also covers g8.",
          good = "The knight protects the rook and blocks the escape. Corner mate!" },
        { pool = "rook-knight", n = 1, say = { "Now the same idea in a real game." } },
        { pool = "rook-knight", n = 2, say = { "Another one, a little harder." } },
    },
}

L { id = "twobishops", part = 4, name = "Two bishops", title = "Two bishops",
    intro = {
        "Two bishops cover both colours at once, so together they reach what one alone can't.",
        "They're at their best on open boards, raking across from a distance.",
        "In a crowded position they get blocked, so open the lines first.",
    },
    steps = {
        { fen = "7k/4BK2/8/8/8/3B4/8/8 w - - 0 1", want = "mate", arrows = "d3-h7:defend",
          say = { "Your king covers g8 and g7. Your bishop on d3 covers h7. Your other bishop can finish." },
          turn = "Checkmate me in one move.", task = "Checkmate in one", hint = "Your bishop on e7 can check me from f6.",
          good = "Light squares and dark squares, both covered." },
        { pool = "two-bishops", n = 1, say = { "Now the same idea in a real game." } },
        { pool = "two-bishops", n = 2, say = { "Another one, a little harder." } },
    },
}

L { id = "smothered", part = 4, name = "Smothered mate", title = "The smothered mate",
    intro = {
        "The smothered mate: a lone knight checks a king so surrounded by his own pieces that he can't move.",
        "It's rare, and beautiful when it lands.",
        "It needs the king boxed in completely, usually in the corner behind his own pieces.",
    },
    steps = {
        { fen = "6rk/6pp/8/6N1/8/8/8/6K1 w - - 0 1", pick = "g5", want = "mate", say = { "My king is wrapped up in his own pieces." },
          turn = "Checkmate me in one move with your knight.", task = "Checkmate in one", hint = "A knight check from f7.",
          good = "Smothered! He's stuck under his own blanket." },
        { fen = "5r1k/6pp/7N/8/2Q5/8/8/6K1 w - - 0 1", pick = "c4", lead = "Now the famous version.", want = "c4g8", reply = "f8g8", ring = "g8:move",
          replySay = "I have to take your queen with my rook. And now my king is buried.",
          say = { "It starts with a queen sacrifice: give a check that only my rook can answer, by taking." },
          turn = "Put your queen on g8. It's check, and your knight protects her there.", task = "Sacrifice the queen",
          hint = "The outlined square, g8. My king can't take her, because your knight guards it." },
        { pick = "h6", want = "mate", say = { "My rook now blocks my king's last square." }, turn = "Checkmate me with your knight.",
          task = "Checkmate", hint = "A knight check from f7.", good = "The most beautiful mate in chess." },
    },
}

L { id = "ladder", part = 4, name = "Two-rook ladder", title = "The two-rook ladder",
    intro = {
        "With two rooks you can mate a lone king without your own king's help.",
        "The rooks take turns: one checks, the other walls off the next row, and the king is pushed to the edge.",
        "Keep the rooks far from my king, or he'll walk over and capture one.",
    },
    steps = {
        { fen = "8/8/8/4k3/8/8/R7/1R4K1 w - - 0 1", kind = "mate", defend = "normal", arrows = "a2-h2:move",
          say = { "Your rook on a2 walls my king off from the bottom two rows. Climb the ladder toward the top edge.",
              "I'll move my king each turn. Stalemate me, or let me take a rook, and you'll press Restart." },
          turn = "Checkmate my king with your two rooks.", task = "Mate with two rooks",
          hint = "Check with the lower rook, one row above the other. If my king gets close to a rook, slide that rook far away along its row.",
          good = "Rung by rung, all the way to the edge." },
    },
}

L { id = "queenking", part = 4, name = "Queen and king", title = "Queen and king",
    intro = {
        "A queen and king against a lone king is a win, if you know how. Don't let it end in stalemate!",
        "Use the queen to shrink the box around my king, staying a knight's jump away from him.",
        "Once he's on the edge, bring your own king up to help, and only then deliver mate.",
    },
    steps = {
        { fen = "8/8/8/4k3/8/8/8/3QK3 w - - 0 1", kind = "mate", defend = "normal",
          say = { "Your queen and king against my king. Push me to the edge.",
              "I'll move my king each turn. Stalemate me, or let me take your queen, and you'll press Restart." },
          turn = "Checkmate my king with your queen and king.", task = "Mate: queen and king",
          hint = "Keep your queen a knight's jump from my king to shrink his box. At the edge, bring your king two squares from mine, then mate.",
          good = "Clean, and no stalemate." },
    },
}

L { id = "rookking", part = 4, name = "Rook and king", title = "Rook and king",
    intro = {
        "The last lesson: rook and king against a lone king. It takes longer, but it always works.",
        "The rook cuts my king off along a row or column, and your king walks up to face mine.",
        "When the kings stand face to face, the rook checks along the edge. Be patient: waiting moves are part of it.",
    },
    steps = {
        { fen = "8/8/8/4k3/8/8/8/R3K3 w - - 0 1", kind = "mate", defend = "normal",
          say = { "Your rook and king against my king. Every player should know this one.",
              "I'll move my king each turn. Stalemate me, or let me take your rook, and you'll press Restart." },
          turn = "Checkmate my king with your rook and king.", task = "Mate: rook and king",
          hint = "Cut my king off with your rook, then walk your king toward mine. When the kings face each other, check on the edge.",
          good = "That's every lesson done. Only graduation is left!" },
    },
}

-- Graduation ---------------------------------------------------------------------------

lessons.graduation = { id = "graduation", part = 4, name = "Graduation", title = "Graduation",
    intro = {
        "Graduation day! A whole game against me. I'll play gently, and I'll coach you as we go.",
        "Take the middle, get your pieces out, castle early, and look before every move.",
        "Win or draw and you graduate, and your badge becomes a queen. Good luck!",
    },
    steps = {
        { fen = START, kind = "game", game = "graduation",
          turn = "Play a whole game as White. Win or draw to graduate.", task = "Play the whole game",
          hint = "Middle, develop, castle, and look for checks, captures and threats every move.",
          good = "Congratulations, graduate! It's been a joy teaching you." },
    },
}
