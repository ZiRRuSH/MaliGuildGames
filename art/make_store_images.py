"""CurseForge gallery images: the addon's windows drawn from its own art,
colors and font, staged with real game positions. Not screenshots.

    python3 make_store_images.py <out folder>
"""
import math
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = Path(__file__).resolve().parent.parent
MEDIA = ROOT / "media"
S = 2  # drawing scale: one UI pixel is two image pixels

FONT = str(MEDIA / "Inter-Medium.ttf")
FONT_REGULAR = str(MEDIA / "Inter-Regular.ttf")

# The Mali Flavor theme.
BG = (14, 14, 18)
BORDER = (77, 64, 102)
ACCENT = (242, 158, 59)
SECONDARY = (184, 152, 238)
SELECTION = (77, 51, 115)
GOLD = (255, 209, 0)
TEXT = (232, 228, 222)
DIM = (157, 157, 157)
GREEN = (114, 223, 121)
TOKEN_DARK = (15, 13, 20)

CLASS = {
    "Mali Gnosis": (135, 136, 238),       # warlock
    "Ithras Grimvalor": (198, 155, 109),  # warrior
    "Thalia Brightwater": (63, 199, 235),  # mage
    "Borin Ashforge": (244, 140, 186),    # paladin
    "Kesh Duskwind": (255, 244, 104),     # rogue
    "Lyra Moonvale": (255, 124, 10),      # druid
    "Jester (computer)": (200, 196, 210),
}

BOARDS = {
    "midnight": ((0.34, 0.41, 0.59), (0.13, 0.16, 0.26), (0.67, 0.78, 1)),
    "mali": ((0.44, 0.37, 0.55), (0.17, 0.13, 0.24), (0.98, 0.68, 0.33)),
    "walnut": ((0.72, 0.55, 0.38), (0.35, 0.22, 0.14), (1, 0.85, 0.62)),
}
WHITE_FILL, WHITE_LINE, BLACK_FILL = (247, 245, 255), (20, 13, 28), (14, 6, 20)


def rgb(t):
    return tuple(round(v * 255) for v in t)


def font(size, regular=False):
    return ImageFont.truetype(FONT_REGULAR if regular else FONT, int(size * S))


_masks = {}


def mask(path, size):
    key = (str(path), size)
    if key not in _masks:
        _masks[key] = Image.open(path).getchannel("A").resize((size, size), Image.LANCZOS)
    return _masks[key]


class Canvas:
    def __init__(self, width, height):
        self.image = Image.new("RGBA", (width * S, height * S), (0, 0, 0, 0))
        self.draw = ImageDraw.Draw(self.image)

    def rect(self, x, y, w, h, fill=None, outline=None, alpha=255, width=1):
        box = [x * S, y * S, (x + w) * S - 1, (y + h) * S - 1]
        if fill:
            layer = Image.new("RGBA", self.image.size, (0, 0, 0, 0))
            ImageDraw.Draw(layer).rectangle(box, fill=fill + (alpha,))
            self.image.alpha_composite(layer)
        if outline:
            self.draw.rectangle(box, outline=outline + (255,), width=width * S)

    def panel(self, x, y, w, h, alpha=250):
        self.rect(x, y, w, h, fill=BG, alpha=alpha)
        self.rect(x, y, w, h, outline=BORDER)

    def line(self, x0, y0, x1, y1, color=BORDER):
        self.draw.line([x0 * S, y0 * S, x1 * S, y1 * S], fill=color + (255,), width=S)

    def text(self, x, y, value, size=12, color=TEXT, anchor="la", regular=False):
        self.draw.text((x * S, y * S), value, font=font(size, regular), fill=color + (255,), anchor=anchor)

    def width_of(self, value, size=12, regular=False):
        return self.draw.textlength(value, font=font(size, regular)) / S

    def tint(self, path, x, y, size, color, alpha=1.0, center=True):
        px = int(size * S)
        m = mask(path, px)
        if alpha < 1:
            m = m.point(lambda v: int(v * alpha))
        layer = Image.new("RGBA", (px, px), color + (0,))
        layer.putalpha(m)
        ox, oy = (x - size / 2, y - size / 2) if center else (x, y)
        self.image.alpha_composite(layer, (int(ox * S), int(oy * S)))

    def icon(self, name, x, y, size, color, alpha=1.0):
        self.tint(MEDIA / "icons" / f"{name}.tga", x, y, size, color, alpha)

    def button(self, x, y, w, label, active=False, danger=False, h=22):
        self.rect(x, y, w, h, fill=(28, 24, 36))
        edge = ACCENT if active else ((178, 74, 74) if danger else BORDER)
        self.rect(x, y, w, h, outline=edge)
        self.text(x + w / 2, y + h / 2, label, 12, TEXT, anchor="mm")

    def avatar(self, name, x, y, size):
        color = CLASS.get(name, (200, 200, 200))
        self.icon("disc", x + size / 2, y + size / 2, size, TOKEN_DARK)
        self.tint(MEDIA / "letters" / "token-ring.tga", x + size / 2, y + size / 2, size, color)
        letter = name[0].lower()
        self.tint(MEDIA / "letters" / f"letter-{letter}.tga", x + size / 2, y + size / 2, size, color)

    def empty_seat(self, x, y, size):
        self.icon("ring", x + size / 2, y + size / 2, size, (120, 112, 140))
        self.icon("plus", x + size / 2, y + size / 2, size * 0.6, (170, 160, 190))

    def window(self, x, y, w, h, title, gear=True):
        # A soft drop shadow, the panel, the title bar and its divider.
        shadow = Image.new("RGBA", self.image.size, (0, 0, 0, 0))
        ImageDraw.Draw(shadow).rectangle([(x + 6) * S, (y + 10) * S, (x + w + 6) * S, (y + h + 10) * S], fill=(0, 0, 0, 150))
        self.image.alpha_composite(shadow.filter(ImageFilter.GaussianBlur(14 * S)))
        self.panel(x, y, w, h, alpha=248)
        self.text(x + 16, y + 14, title, 16, GOLD)
        self.line(x + 12, y + 40, x + w - 12, y + 40)
        self.icon("close", x + w - 18, y + 18, 11, TEXT)
        if gear:
            self.rect(x + w - 56, y + 8, 22, 22, outline=BORDER)
            self.icon("gear", x + w - 45, y + 19, 14, TEXT)


def backdrop(width, height):
    """A dusky Mali-purple backdrop standing in for the game world."""
    image = Image.new("RGBA", (width, height), (0, 0, 0, 255))
    px = image.load()
    for yy in range(height):
        for xx in range(0, width, 1):
            t = yy / height
            d = math.hypot(xx / width - 0.3, yy / height - 0.2)
            glow = max(0.0, 1 - d * 1.4)
            px[xx, yy] = (int(16 + 34 * glow + 6 * t), int(13 + 18 * glow), int(26 + 46 * glow + 10 * t), 255)
    return image


def compose(canvas, path, pad=40):
    w, h = canvas.image.size
    out = backdrop(w + pad * 2 * S // 2, h + pad * 2 * S // 2)
    out.alpha_composite(canvas.image, ((out.width - w) // 2, (out.height - h) // 2))
    out.convert("RGB").save(path)


# Lobby

def lobby(out):
    W, H = 700, 540
    c = Canvas(W + 40, H + 40)
    x0, y0 = 20, 14
    c.window(x0, y0, W, H, "Mali Guild Games")
    M, SIDE, GAP = 14, 210, 16
    list_w = W - SIDE - M * 2 - GAP
    side = x0 + W - SIDE - M
    c.text(x0 + M, y0 + 55, "Tables", 11, GOLD)
    c.button(x0 + M + list_w - 96, y0 + 50, 96, "New table")
    c.line(x0 + M, y0 + 78, x0 + M + list_w, y0 + 78)
    c.text(side, y0 + 55, "Players", 11, GOLD)
    c.line(side, y0 + 78, side + SIDE, y0 + 78)
    c.line(side - GAP / 2, y0 + 48, side - GAP / 2, y0 + H - M)

    tables = [
        ("Mali's table", "Your table", "Chess", "Playing, 2 watching", ["Mali Gnosis", "Ithras Grimvalor"], "game-chess", True),
        ("Thalia's table", None, "Checkers", "Open", ["Thalia Brightwater", None], "game-checkers", False),
        ("Borin's table", None, "Four in a Row", "Playing", ["Borin Ashforge", "Kesh Duskwind"], "game-four", False),
    ]
    for i, (name, tag, game, state, seats, game_icon, mine) in enumerate(tables):
        ry = y0 + 86 + i * 60
        if mine:
            c.rect(x0 + M - 8, ry - 1, list_w + 12, 62, fill=ACCENT, alpha=18)
            c.rect(x0 + M - 8, ry - 1, 2, 62, fill=ACCENT, alpha=230)
        # Table picture: the game on the tabletop and a seat on each side.
        px, py = x0 + M, ry + 2
        c.icon("disc", px + 28, py + 28, 24.6, SELECTION)
        c.icon("ring", px + 28, py + 28, 24.6, BORDER)
        c.icon(game_icon, px + 28, py + 28, 15, (237, 230, 250))
        for s, who in enumerate(seats):
            sx = px + (0 if s == 0 else 56 - 17)
            if who:
                c.avatar(who, sx, py + 19.5, 17)
            else:
                c.empty_seat(sx, py + 19.5, 17)
        c.text(px + 68, ry + 14, name, 13, TEXT)
        tx = px + 68 + c.width_of(name, 13) + 8
        if tag:
            c.text(tx, ry + 16, tag, 11, ACCENT)
        c.text(px + 68, ry + 33, game, 11, TEXT)
        c.text(px + 68 + c.width_of(game, 11) + 8, ry + 33, state, 11, DIM)
        bx = x0 + M + list_w
        if mine:
            c.button(bx - 64 - 72, ry + 19, 60, "Open")
            c.button(bx - 64, ry + 19, 64, "Close", danger=True)
        elif seats[1] is None:
            c.button(bx - 64 - 72, ry + 19, 60, "Sit", active=True)
            c.button(bx - 64, ry + 19, 64, "Watch")
        else:
            c.button(bx - 64, ry + 19, 64, "Watch")

    chat_top = y0 + 86 + 3 * 60 + 8
    c.line(x0 + M, chat_top, x0 + M + list_w, chat_top)
    c.text(x0 + M, chat_top + 10, "Chat", 11, GOLD)
    lines = [
        ("Thalia Brightwater", "anyone want a game"),
        ("Borin Ashforge", "after this one"),
        ("Lyra Moonvale", "brb dinner"),
        ("Kesh Duskwind", "ugh"),
        ("Thalia Brightwater", "lol"),
    ]
    for i, (who, said) in enumerate(lines):
        ly = chat_top + 32 + i * 17
        c.text(x0 + M, ly, who, 12, CLASS[who], regular=True)
        c.text(x0 + M + c.width_of(who, 12, True), ly, ": " + said, 12, TEXT, regular=True)
    c.rect(x0 + M, y0 + H - M - 24, list_w, 24, fill=(10, 9, 14))
    c.rect(x0 + M, y0 + H - M - 24, list_w, 24, outline=BORDER)
    c.text(x0 + M + 8, y0 + H - M - 12, "Say something...", 12, (110, 106, 116), anchor="lm", regular=True)

    players = [
        ("Mali Gnosis", "Playing", GREEN), ("Ithras Grimvalor", "Playing", GREEN),
        ("Borin Ashforge", "Playing", GREEN), ("Kesh Duskwind", "Playing", GREEN),
        ("Thalia Brightwater", "Seated", GREEN), ("Lyra Moonvale", "Watching", DIM),
    ]
    for i, (who, status, color) in enumerate(players):
        py = y0 + 84 + i * 28
        c.avatar(who, side + 2, py + 4, 20)
        c.text(side + 28, py + 14, who, 11, TEXT, anchor="lm")
        c.text(side + SIDE - 26, py + 14, status, 11, color, anchor="rm")
    compose(c, out / "1-lobby.png")


# Chess

SAN_PIECES = {"K": "king", "Q": "queen", "R": "rook", "B": "bishop", "N": "knight"}
FEN = "r1bqk2r/ppp1nppp/3p1b2/3P4/2B1R3/5N2/PP3PPP/R1BQ2K1"
SANS = "e4 e5 Nf3 Nc6 Bc4 Bc5 c3 Nf6 d4 exd4 cxd4 Bb4+ Nc3 Nxe4 O-O Bxc3 d5 Bf6 Re1 Ne7 Rxe4 d6".split()
LETTERS = {"k": "king", "q": "queen", "r": "rook", "b": "bishop", "n": "knight", "p": "pawn"}


def piece(c, folder, name, white, x, y, size, edge):
    base = MEDIA / folder
    if not white:
        c.tint(base / f"{name}-glow.tga", x, y, size, edge, 0.7)
    c.tint(base / f"{name}-fill.tga", x, y, size, WHITE_FILL if white else BLACK_FILL)
    c.tint(base / f"{name}-line.tga", x, y, size, WHITE_LINE if white else edge)


def move_list(c, x, y, w, h, sans, figurine_set):
    c.panel(x, y, w, h, alpha=128)
    c.text(x + 10, y + 8, "Moves", 11, GOLD)
    column = (w - 38) // 2
    for i in range(0, len(sans), 2):
        row = i // 2
        ry = y + 26 + row * 18
        if row % 2 == 1:
            c.rect(x + 4, ry, w - 8, 18, fill=(255, 255, 255), alpha=9)
        c.text(x + 4 + 24, ry + 9, f"{row + 1}.", 11, (140, 135, 148), anchor="rm")
        for side in range(2):
            ply = i + side
            if ply >= len(sans):
                continue
            san = sans[ply]
            latest = ply == len(sans) - 1
            color = ACCENT if latest else TEXT
            cx = x + 4 + 30 + side * column
            if latest:
                c.rect(cx, ry, column - 2, 18, fill=ACCENT, alpha=41)
            tx = cx + 4
            if san[0] in SAN_PIECES:
                c.tint(MEDIA / "chess" / f"{figurine_set}-{SAN_PIECES[san[0]]}-fill.tga", tx + 7, ry + 8.5, 15, color)
                tx += 15
                san = san[1:]
            c.text(tx, ry + 9, san, 11, color, anchor="lm")


def chat_panel(c, x, y, w, lines):
    c.panel(x, y, w, 88, alpha=102)
    for i, (who, said) in enumerate(lines):
        ly = y + 8 + i * 17
        c.text(x + 8, ly, who, 12, CLASS[who], regular=True)
        c.text(x + 8 + c.width_of(who, 12, True), ly, ": " + said, 12, TEXT, regular=True)
    c.rect(x, y + 94, w, 24, fill=(10, 9, 14))
    c.rect(x, y + 94, w, 24, outline=BORDER)
    c.text(x + 8, y + 106, "Say something...", 12, (110, 106, 116), anchor="lm", regular=True)


def watchers(c, x, y, count):
    c.icon("eye", x, y, 14, TEXT)
    c.text(x + 10, y, str(count), 11, TEXT, anchor="lm")


def chess_window(c, x0, y0, board_key="midnight", piece_set="staunton", chat=True):
    SQ, PAD, STRIP = 44, 12, 22
    bw = PAD + SQ * 8 + PAD + 168 + PAD
    bh = PAD + STRIP + 4 + SQ * 8 + 4 + STRIP + PAD
    chat_h = 124 if chat else 0
    W, H = bw + 28, bh + 48 + 78 + chat_h
    c.window(x0, y0, W, H, "Chess: Mali vs Ithras")
    watchers(c, x0 + W - 86, y0 + 19, 2)
    bx, by = x0 + 14, y0 + 48
    c.panel(bx, by, bw, bh, alpha=178)
    ax, ay = bx + PAD, by + PAD + STRIP + 4
    light, dark, edge = (rgb(v) for v in BOARDS[board_key])
    rows = FEN.split("/")
    selected, targets = None, set()
    for r, row in enumerate(rows):
        col = 0
        for ch in row:
            if ch.isdigit():
                for _ in range(int(ch)):
                    rank = 7 - r
                    sq_x, sq_y = ax + col * SQ, ay + r * SQ
                    is_light = (col + rank) % 2 == 1
                    c.rect(sq_x, sq_y, SQ, SQ, fill=light if is_light else dark)
                    if (col, rank) in targets:
                        mark = dark if is_light else light
                        c.icon("disc", sq_x + SQ / 2, sq_y + SQ / 2, 12, mark, 0.85)
                    col += 1
                continue
            rank = 7 - r
            sq_x, sq_y = ax + col * SQ, ay + r * SQ
            is_light = (col + rank) % 2 == 1
            c.rect(sq_x, sq_y, SQ, SQ, fill=light if is_light else dark)
            if (col, rank) == (3, 5):
                c.rect(sq_x, sq_y, SQ, SQ, fill=SECONDARY, alpha=82)
            if (col, rank) == selected:
                c.icon("ring", sq_x + SQ / 2, sq_y + SQ / 2, SQ, edge, 0.95)
            piece(c, "chess", f"{piece_set}-{LETTERS[ch.lower()]}", ch.isupper(), sq_x + SQ / 2, sq_y + SQ / 2, SQ - 4, edge)
            col += 1
    # The square the last move came from (d6 came from d7).
    c.rect(ax + 3 * SQ, ay + 1 * SQ, SQ, SQ, fill=SECONDARY, alpha=82)
    for i in range(8):
        text = dark if (i % 2 == 1) else light
        c.text(ax + i * SQ + SQ - 3, ay + 8 * SQ - 13, "abcdefgh"[i], 9, text, anchor="ra")
        c.text(ax + 2, ay + i * SQ + 2, str(8 - i), 9, light if i % 2 == 1 else dark)
    # Captured pieces: white has taken a pawn and a knight, black three.
    for i, p in enumerate(["pawn", "knight"]):
        piece(c, "chess", f"{piece_set}-{p}", False, ax + 11 + i * 20, ay + 8 * SQ + 4 + 11, 22, edge)
    for i, p in enumerate(["pawn", "pawn", "knight"]):
        piece(c, "chess", f"{piece_set}-{p}", True, ax + 11 + i * 20, ay - 4 - 11, 22, edge)
    c.text(ax + 3 * 20 + 8, ay - 15, "+1", 11, (191, 186, 179), anchor="lm")
    move_list(c, ax + SQ * 8 + PAD, ay, 168, SQ * 8, SANS, piece_set)
    if chat:
        chat_panel(c, x0 + 14, y0 + H - 78 - 124 + 4, W - 28, [
            ("Mali Gnosis", "hmm"),
            ("Ithras Grimvalor", "take your time"),
            ("Mali Gnosis", "i am lol"),
        ])
    c.text(x0 + 18, y0 + H - 44 - 10, "Your turn.", 13, TEXT)
    c.button(x0 + 14, y0 + H - 34, 90, "Resign")
    c.button(x0 + 112, y0 + H - 34, 100, "Offer draw")
    return W, H


def chess_image(out):
    c = Canvas(624, 720)
    chess_window(c, 20, 14)
    compose(c, out / "2-chess.png")


# Checkers

CHECKERS = "..bb..bbwbb.bw....bw.w..w.ww.ww."


def checkers_pos(n):
    row = (n - 1) // 4
    col = ((n - 1) % 4) * 2 + (1 if row % 2 == 0 else 0)
    return row, col


def checkers_window(c, x0, y0, board_key="mali", chat=True):
    SQ, PAD, STRIP = 44, 12, 20
    bw = PAD + SQ * 8 + PAD
    bh = PAD + STRIP + 4 + SQ * 8 + 4 + STRIP + PAD
    chat_h = 124 if chat else 0
    W, H = bw + 28, bh + 48 + 78 + chat_h
    c.window(x0, y0, W, H, "Checkers: Mali vs Ithras")
    watchers(c, x0 + W - 86, y0 + 19, 1)
    bx, by = x0 + 14, y0 + 48
    c.panel(bx, by, bw, bh, alpha=178)
    ax, ay = bx + PAD, by + PAD + STRIP + 4
    light, dark, edge = (rgb(v) for v in BOARDS[board_key])
    # Mali plays dark, so the board is turned to put her pieces at the bottom.
    for r in range(8):
        for col in range(8):
            c.rect(ax + col * SQ, ay + r * SQ, SQ, SQ, fill=dark if (r + col) % 2 == 1 else light)
    def cell(n):
        row, col = checkers_pos(n)
        return ax + (7 - col) * SQ + SQ / 2, ay + (7 - row) * SQ + SQ / 2
    for n in (17, 14):
        x, y = cell(n)
        c.rect(x - SQ / 2, y - SQ / 2, SQ, SQ, fill=SECONDARY, alpha=82)
    for n, p in enumerate(CHECKERS, start=1):
        if p == ".":
            continue
        x, y = cell(n)
        name = "checker-king" if p.isupper() else "checker-man"
        piece(c, "checkers", name, p.lower() == "w", x, y, SQ - 6, edge)
    x, y = cell(10)
    c.icon("ring", x, y, SQ, edge, 0.95)
    x, y = cell(17)
    c.icon("disc", x, y, 12, light, 0.85)
    for i in range(3):
        piece(c, "checkers", "checker-man", True, ax + 10 + i * 16, ay + 8 * SQ + 4 + 10, 20, edge)
    for i in range(4):
        piece(c, "checkers", "checker-man", False, ax + 10 + i * 16, ay - 4 - 10, 20, edge)
    if chat:
        chat_panel(c, x0 + 14, y0 + H - 78 - 124 + 4, W - 28, [
            ("Ithras Grimvalor", "oh no"),
            ("Mali Gnosis", "hehe"),
        ])
    c.text(x0 + 18, y0 + H - 54, "A jump is required. Your turn.", 13, TEXT)
    c.button(x0 + 14, y0 + H - 34, 90, "Resign")
    c.button(x0 + 112, y0 + H - 34, 100, "Offer draw")
    return W, H


def checkers_image(out):
    c = Canvas(460, 720)
    checkers_window(c, 20, 14)
    compose(c, out / "3-checkers.png")


# Four in a Row

FOUR = {}
for (col, row), seat in {
    (3, 1): 1, (4, 2): 1, (5, 3): 1, (6, 4): 1, (6, 1): 1, (7, 1): 1,
    (4, 1): 2, (5, 1): 2, (5, 2): 2, (6, 2): 2, (6, 3): 2,
}.items():
    FOUR[(col, row)] = seat
WIN = [(3, 1), (4, 2), (5, 3), (6, 4)]


def four_window(c, x0, y0, chat=True):
    CELL, DISC, PAD = 34, 26, 12
    bw, bh = PAD * 2 + CELL * 7, PAD * 2 + CELL * 6
    scale = 1.45
    W = int(bw * scale) + 28
    chat_h = 124 if chat else 0
    H = int(bh * scale) + 48 + 78 + chat_h
    c.window(x0, y0, W, H, "Four in a Row: Mali vs Borin")
    watchers(c, x0 + W - 86, y0 + 19, 3)
    bx, by = x0 + 14, y0 + 48
    c.panel(bx, by, int(bw * scale), int(bh * scale), alpha=178)
    partner = (108, 255, 154)
    cell, disc = CELL * scale, DISC * scale
    for col in range(1, 8):
        for row in range(1, 7):
            x = bx + PAD * scale + (col - 0.5) * cell
            y = by + PAD * scale + (6 - row + 0.5) * cell
            c.icon("disc", x, y, disc, (6, 6, 9))
            c.icon("ring", x, y, disc, BORDER, 0.7)
            seat = FOUR.get((col, row))
            if seat == 1:
                if (col, row) in WIN:
                    c.icon("disc", x, y, disc * 1.45, ACCENT, 0.35)
                c.icon("disc", x, y, disc, ACCENT)
            elif seat == 2:
                c.icon("disc", x, y, disc, partner, 0.28)
                c.icon("ring", x, y, disc, partner)
    if chat:
        chat_panel(c, x0 + 14, y0 + H - 78 - 124 + 4, W - 28, [
            ("Borin Ashforge", "gg"),
            ("Mali Gnosis", "gg, again?"),
            ("Borin Ashforge", "sure"),
        ])
    c.text(x0 + 18, y0 + H - 54, "You win! Rematch when you're ready.", 13, TEXT)
    c.button(x0 + 14, y0 + H - 34, 90, "Rematch", active=True)
    return W, H


def four_image(out):
    c = Canvas(440, 720)
    four_window(c, 20, 14)
    compose(c, out / "4-four-in-a-row.png")


# All three together, with the logo

def collage(out):
    c = Canvas(1560, 860)
    chess_window(c, 20, 120, chat=False)
    checkers_window(c, 640, 150, board_key="walnut", chat=False)
    four_window(c, 1080, 200, chat=False)
    logo = Image.open(ROOT / "art" / "logo-mali-games-1024.png").convert("RGBA")
    logo.thumbnail((360 * S, 110 * S))
    c.image.alpha_composite(logo, (24 * S, 4 * S))
    c.text(400, 52, "Chess, Checkers and Four in a Row to start, with more games on the way.", 17, TEXT)
    c.text(400, 78, "Lobby, tables, chat, spectators, and Jester to practice against.", 14, DIM)
    compose(c, out / "5-collage.png")


if __name__ == "__main__":
    out = Path(sys.argv[1] if len(sys.argv) > 1 else "store")
    out.mkdir(parents=True, exist_ok=True)
    lobby(out)
    chess_image(out)
    checkers_image(out)
    four_image(out)
    collage(out)
    print("done")
