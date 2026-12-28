"""Shuffleboard art: each room's table seen down its length from the thrower's end,
ray-cast through the same camera the board places pucks with, its overhead map and
lobby mini, and the puck sets: drums seen at the table's angles, and small icons.

    python3 art/make_shuffleboard.py [tables] [maps] [pucks] [parts] [meter] [glow]

Writes into media/shuffle, and the glow round the table into media/cards (room art
goes there, named room-*). Needs NumPy, OpenCV and Pillow.
"""
import math, os, re, sys
import cv2
import numpy as np
from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
OUT = os.path.join(ROOT, "media", "shuffle")
SERIF = os.path.join(HERE, "fonts", "CrimsonPro-Bold.ttf")
SANS = os.path.join(ROOT, "media", "fonts", "Poppins-Bold.ttf")

# The camera and the box the table picture fills, read from the board so the two agree.
_src = open(os.path.join(ROOT, "games", "ShuffleBoard.lua")).read()
_cam = dict(re.findall(r"(\w+) = (-?[\d.]+)", re.search(r"CAMERA = \{([^}]*)\}", _src).group(1)))
FOCAL, PITCH, CAM_H, CAM_BACK = (float(_cam[k]) for k in ("focal", "pitch", "height", "back"))
CX, CY = float(_cam["cx"]), float(_cam["cy"])
BOX = [float(v) for v in re.search(r"TABLE_BOX = \{([^}]*)\}", _src).group(1).split(",")]

# Table units. X runs from the near outer edge to the far one, Y across from the middle
# (the thrower's left negative), Z up from the playfield.
L, W, R = 1000, 200, 14
FRAME, GUTTER = 22, 36
NEAR = FRAME + GUTTER                       # where the playfield starts
OUT_L, OUT_W = L + 2 * NEAR, W + 2 * (FRAME + GUTTER)
HALF = OUT_W / 2
Z_RAIL, Z_GUTTER, Z_BASE = 5.0, -9.0, -20.0
FOUL, TWO, THREE, START = 700, 830, 945, 50
K = 3                                       # top-down texture: pixels per table unit


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def lin(c):
    return (np.asarray(c, np.float32) / 255.0) ** 2.2


def srgb(a):
    return np.clip(a, 0, 1) ** (1 / 2.2)


def vnoise(h, w, ch, cw, seed):
    """Smooth noise with features about ch by cw pixels, unit spread."""
    rng = np.random.default_rng(seed)
    gh, gw = int(math.ceil(h / ch)) + 4, int(math.ceil(w / cw)) + 4
    g = rng.standard_normal((gh, gw)).astype(np.float32)
    big = cv2.resize(g, (int(gw * cw), int(gh * ch)), interpolation=cv2.INTER_CUBIC)
    oy, ox = int(ch * 1.5), int(cw * 1.5)
    n = big[oy:oy + h, ox:ox + w]
    return (n - n.mean()) / (n.std() + 1e-6)


def fbm(h, w, ch, cw, seed, octaves=4):
    total, amp, norm = np.zeros((h, w), np.float32), 1.0, 0.0
    for o in range(octaves):
        total += amp * vnoise(h, w, max(ch / 2 ** o, 1.5), max(cw / 2 ** o, 1.5), seed + o * 31)
        norm += amp
        amp *= 0.5
    return total / norm


def wood(h, w, base, dark, seed, along="rows", rings=0.05, contrast=0.55, figure=1.0):
    """Wood grain, the grain running down the rows (along the table) or across them."""
    if along == "rows":
        warp = fbm(h, w, h * 0.12, w * 0.3, seed, 3) * 9 + fbm(h, w, 60, 40, seed + 9, 2) * 2.5
        across = np.arange(w, dtype=np.float32)[None, :] + warp
        pores = np.clip(fbm(h, w, 90, 1.2, seed + 2, 2), 0, None) * 0.35
        streak = fbm(h, w, 500, 6, seed + 3, 3) * 0.12
    else:
        warp = fbm(h, w, h * 0.3, w * 0.12, seed, 3) * 9 + fbm(h, w, 40, 60, seed + 9, 2) * 2.5
        across = np.arange(h, dtype=np.float32)[:, None] + warp
        pores = np.clip(fbm(h, w, 1.2, 90, seed + 2, 2), 0, None) * 0.35
        streak = fbm(h, w, 6, 500, seed + 3, 3) * 0.12
    band = (across * rings + fbm(h, w, h * 0.3, w * 0.3, seed + 1, 2) * 0.6 * figure) % 1.0
    late = smooth(0.6, 0.9, band) * (1 - smooth(0.9, 0.99, band))
    g = np.clip(late * contrast + pores + streak, 0, 1)
    alb = lin(base) * (1 - g[..., None]) + lin(dark) * g[..., None]
    return alb * (1 + 0.07 * fbm(h, w, h * 0.2, w * 0.2, seed + 4, 2))[..., None]


def stone(h, w, base, vein, seed, scale=1.0):
    mottle = fbm(h, w, 60 * scale, 60 * scale, seed, 4)
    cracks = smooth(0.8, 0.97, 1 - np.abs(fbm(h, w, 40 * scale, 40 * scale, seed + 1, 3)) / 0.22) * 0.55
    c = lin(base) * (1 + 0.16 * mottle)[..., None]
    return c * (1 - cracks[..., None]) + lin(vein) * cracks[..., None]


def lacquer(h, w, base, seed):
    return lin(base) * (1 + 0.04 * fbm(h, w, 200, 200, seed, 3))[..., None]


def swirl(h, w, k, seed, size=110):
    """Noise pushed round by two more noises: the marbling of poured resin."""
    rows = np.arange(h, dtype=np.float32)[:, None] + 0 * np.arange(w, dtype=np.float32)[None, :]
    cols = 0 * rows + np.arange(w, dtype=np.float32)[None, :]
    n = fbm(h, w, size * k, size * 0.7 * k, seed, 4)
    for i in range(2):
        dx = fbm(h, w, size * 1.3 * k, size * k, seed + 10 + i, 3) * 28 * k
        dy = fbm(h, w, size * 1.3 * k, size * k, seed + 20 + i, 3) * 28 * k
        n = cv2.remap(n, cols + dx, rows + dy, cv2.INTER_LINEAR, borderMode=cv2.BORDER_REFLECT)
    return n


def leather(X, Y, k, base, dark, seed):
    """Buttoned leather on the rails: a row of pillows down each rail's middle, creased
    across at each button. Returns its colour, relief, gloss, how far in from the outer
    edge each point is, and how far along its rail."""
    h, w = X.shape
    d_side = np.minimum(Y + HALF, HALF - Y)
    d_end = np.minimum(X, OUT_L - X)
    along = np.where(d_side < d_end, X, Y + HALF)
    depth = np.minimum(d_side, d_end)
    pitch = 44.0
    frac = along / pitch - np.round(along / pitch)
    across = np.clip(depth / FRAME, 0, 1)
    pillow = np.clip(np.sin(np.pi * across) * (1 - np.exp(-(frac / 0.16) ** 2)), 0, 1) ** 0.7
    button = smooth(1.9, 1.2, np.sqrt((frac * pitch) ** 2 + (depth - FRAME / 2) ** 2))
    relief = pillow * 1.8 - button * 0.5
    pebble = fbm(h, w, 0.9 * k, 0.9 * k, seed, 2)
    crease = 1 - pillow
    col = lin(base) * (1 + 0.07 * pebble)[..., None]
    col = col * (1 - 0.5 * crease[..., None]) + lin(dark) * (0.5 * crease)[..., None]
    col = col * (1 - button[..., None]) + lin(dark) * (0.6 * button)[..., None]
    return col, relief, 0.3 + 0.25 * pillow, depth, along


def obsidian(h, w, k, base, sheen, seed):
    """Black volcanic glass: faint banding in its sheen and shallow ripples of fracture."""
    flow = fbm(h, w, 160 * k, 30 * k, seed, 3)
    bands = (0.5 + 0.5 * np.sin(flow * 6.0)) ** 6
    col = lin(base) * (1 + 0.3 * fbm(h, w, 40 * k, 40 * k, seed + 1, 3))[..., None]
    col = col + lin(sheen) * (0.35 * bands)[..., None]
    ripple = fbm(h, w, 60 * k, 60 * k, seed + 2, 2)
    return col, ripple * 0.35, bands


def resin(h, w, k, deep, light, vein, seed):
    """A poured resin top: dark, with marbled clouds and thin bright lacing."""
    m = swirl(h, w, k, seed)
    cloud = smooth(-0.6, 1.2, m)
    col = lin(deep) * (1 - cloud[..., None]) + lin(light) * cloud[..., None]
    lace = np.exp(-((m - 0.55) / 0.03) ** 2) + 0.5 * np.exp(-((m + 0.5) / 0.025) ** 2)
    col = col * (1 - 0.3 * lace[..., None]) + lin(vein) * (0.3 * lace)[..., None]
    return col


def slate(h, w, k, base, dark, seed):
    """Honed slate: a fine grain, soft mottling and long faint layers down the table."""
    mottle = fbm(h, w, 34 * k, 34 * k, seed, 4)
    cloud = fbm(h, w, 120 * k, 120 * k, seed + 2, 3)
    t = np.clip(0.5 + 0.2 * mottle + 0.15 * cloud, 0, 1)
    col = lin(base) * (1 - t[..., None]) + lin(dark) * t[..., None]
    return col * (1 + 0.06 * fbm(h, w, 1.5 * k, 1.5 * k, seed + 1, 2))[..., None]


# Each room's table. field: the playfield's two wood tones; ink: its lines and numbers;
# rail: the frame (wood, lacquer or stone); trough: the gutter floor; sight: the rail
# inlays; cap: the corner caps (None for none); glow: light along the gutters.
STYLES = {
    "classic": dict(field=((246, 234, 210), (226, 208, 172)), ink=(26, 22, 22), num_ink=(214, 170, 78), font=SERIF,
                    rail=("wood", (110, 44, 26), (52, 16, 10)), rail_gloss=0.65, pinstripe=(214, 170, 78),
                    trough=(22, 74, 46), trough_kind="felt", suits=True,
                    sight=((226, 182, 96), (110, 76, 30)), cap=("brass", (206, 160, 76)), glow=None, stars=False,
                    trim=(196, 150, 70)),
    "mali": dict(field=((40, 12, 58), (126, 36, 130)), field_kind="resin", vein=(255, 170, 240),
                 ink=(255, 84, 200), ink_kind="neon", font=SANS,
                 rail=("leather", (70, 30, 74), (20, 8, 24)), stitch=(232, 170, 236),
                 trough=(34, 20, 48), trough_kind="velvet",
                 sight=((255, 130, 210), (140, 40, 110)), cap=None, glow=(255, 70, 190), stars=False,
                 trim=(186, 130, 255)),
    "tavern": dict(field=((230, 192, 132), (200, 150, 88)), ink=(122, 34, 26), font=SERIF,
                   rail=("wood", (156, 104, 60), (82, 48, 24)), trough=(46, 30, 20), trough_kind="wood",
                   sight=((236, 200, 124), (124, 86, 36)), cap=("iron", (64, 62, 68)), glow=None, stars=False,
                   trim=(190, 140, 60)),
    "fel": dict(field=((66, 74, 70), (36, 42, 40)), field_kind="slate", ink=(110, 255, 80), ink_kind="carved",
                font=SERIF,
                rail=("obsidian", (8, 10, 10), (40, 110, 60)), trough=(18, 22, 18), trough_kind="stone",
                sight=((150, 250, 110), (40, 100, 30)), cap=("iron", (44, 46, 50)), glow=(100, 240, 70), stars=False,
                trim=(124, 186, 94)),
    "frost": dict(field=((86, 62, 118), (48, 32, 74)), ink=(226, 214, 255), ink_kind="shine", font=SERIF,
                  rail=("lacquer", (52, 46, 104), (24, 20, 52)), trough=(5, 4, 14), trough_kind="abyss",
                  sight=((226, 232, 248), (110, 116, 150)), cap=("silver", (196, 202, 220)), glow=None, stars=True,
                  trim=(200, 214, 236)),
}
ORDER = ["classic", "mali", "tavern", "fel", "frost"]


# The table from above ------------------------------------------------------------------
# One picture of every flat part (rails, gutters, playfield), the far end at the top:
# row = (OUT_L - X) * K, col = (Y + HALF) * K. Alongside it: how glossy each part is,
# what glows, and the rail's rounded profile as a slope for its shading.

def numeral(text, font, height, widen, alpha=0.92):
    """A painted number, height pixels along the table, its own shape widened by widen."""
    size = 400
    f = ImageFont.truetype(font, size)
    im = Image.new("L", (size * 2, size * 2), 0)
    d = ImageDraw.Draw(im)
    d.text((size, size), text, font=f, fill=255, anchor="mm")
    box = im.getbbox()
    im = im.crop(box)
    width = height * im.width / im.height * widen
    im = im.resize((max(1, int(width)), max(1, int(height))), Image.LANCZOS)
    return np.asarray(im, np.float32) / 255 * alpha


def topdown(key, stretch=False, scale=K):
    s = STYLES[key]
    k = scale
    H, Wd = int(OUT_L * k), int(OUT_W * k)
    rows = np.arange(H, dtype=np.float32)[:, None] + 0.5
    cols = np.arange(Wd, dtype=np.float32)[None, :] + 0.5
    X = OUT_L - rows / k + 0 * cols
    Y = cols / k - HALF + 0 * rows
    seed = ORDER.index(key) * 101

    gloss = np.zeros((H, Wd), np.float32)
    glow = np.zeros((H, Wd, 3), np.float32)
    sheen = np.zeros((H, Wd), np.float32)  # obsidian's banding, for the flat overhead view
    bump = np.zeros((H, Wd), np.float32)  # relief in table units, for the shading
    kind = np.zeros((H, Wd), np.uint8)     # 0 rail, 1 gutter, 2 playfield

    # Rails: side rails grain along the table, end rails across it, meeting on a mitre.
    rk, rc, rd = s["rail"]
    if rk == "wood":
        side = wood(H, Wd, rc, rd, seed + 1, "rows", 0.06, 0.6)
        end = wood(H, Wd, rc, rd, seed + 2, "cols", 0.06, 0.6)
        rail_gloss = 0.35
    elif rk == "stone":
        side = end = stone(H, Wd, rc, rd, seed + 1, k / 3)
        rail_gloss = 0.15
    elif rk == "leather":
        side, rail_bump, rail_gloss, l_depth, l_along = leather(X, Y, k, rc, rd, seed + 1)
        end = side
    elif rk == "obsidian":
        side, rail_bump, sheen = obsidian(H, Wd, k, rc, rd, seed + 1)
        end = side
        rail_gloss = 1.5
    else:
        side = end = lacquer(H, Wd, rc, seed + 1)
        rail_gloss = 0.7
    d_side = np.minimum(Y + HALF, HALF - Y)
    d_end = np.minimum(X, OUT_L - X)
    out = np.where((d_end < d_side)[..., None], end, side)
    gloss[:] = rail_gloss

    inner = (X > FRAME) & (X < OUT_L - FRAME) & (np.abs(Y) < HALF - FRAME)
    if "rail_gloss" in s:
        gloss[:] = s["rail_gloss"]
    if "pinstripe" in s:
        depth = np.minimum(d_side, d_end)
        pin = (smooth(0.55, 0.25, np.abs(depth - 3.2)) + smooth(0.55, 0.25, np.abs(depth - (FRAME - 3.2)))) * ~inner
        out = out * (1 - pin[..., None]) + lin(s["pinstripe"]) * pin[..., None]
        gloss = np.where(pin > 0.5, 1.1, gloss)
    if rk in ("leather", "obsidian"):
        bump = np.where(inner, 0, rail_bump).astype(np.float32)
    if rk == "leather":
        st = np.zeros((H, Wd), np.float32)
        for dd in (2.4, FRAME - 2.4):
            st = np.maximum(st, smooth(0.5, 0.2, np.abs(l_depth - dd)) * (((l_along / 3.0) % 1.0) < 0.55))
        st = st * ~inner
        out = out * (1 - st[..., None]) + lin(s["stitch"]) * st[..., None]
        bump += st * 0.15
    field = (X > NEAR) & (X < OUT_L - NEAR) & (np.abs(Y) < W / 2)
    gut = inner & ~field
    kind[gut] = 1
    kind[field] = 2

    # Gutters: a dark trough, felt or wood or stone.
    tk = s["trough_kind"]
    if tk == "wood":
        trough = wood(H, Wd, s["trough"], tuple(int(c * 0.6) for c in s["trough"]), seed + 5, "rows", 0.05, 0.4)
        tg = 0.15
    elif tk == "stone":
        trough = stone(H, Wd, s["trough"], (8, 10, 8), seed + 5, k / 3)
        tg = 0.1
    elif tk == "abyss":
        # Looking down into a starry dark: faint stars and a violet haze, deepest mid-gutter.
        trough = lin(s["trough"]) * np.ones((H, Wd, 1), np.float32)
        tg = 0.0
        rng = np.random.default_rng(seed + 5)
        st = (rng.random((H, Wd)) > 0.995).astype(np.float32) * (0.3 + 0.7 * rng.random((H, Wd)))
        st = cv2.GaussianBlur(st, (0, 0), 0.5 * k / 3 + 0.3) * 3
        to_wall = np.minimum(np.minimum(X - FRAME, OUT_L - FRAME - X), HALF - FRAME - np.abs(Y))
        to_field = np.maximum(np.maximum(NEAR - X, X - (OUT_L - NEAR)), np.abs(Y) - W / 2)
        deep = smooth(0, 10, to_wall) * smooth(0, 8, to_field)
        haze = np.clip(fbm(H, Wd, 40 * k, 40 * k, seed + 6, 3) * 0.5 + 0.5, 0, 1) * deep
        glow += (st * deep * gut)[..., None] * lin((220, 210, 255))
        glow += (haze * 0.05 * gut)[..., None] * lin((140, 80, 255))
    else:
        fuzz = fbm(H, Wd, 2, 2, seed + 5, 2) * 0.06 + fbm(H, Wd, 40, 40, seed + 6, 2) * 0.05
        trough = lin(s["trough"]) * (1 + fuzz)[..., None]
        tg = 0.04 if tk == "felt" else 0.12
    out = np.where(gut[..., None], trough, out)
    gloss[gut] = tg

    # The playfield: long strips of hard maple under a deep coat, or poured resin, or slate.
    fa, fb = s["field"]
    fk = s.get("field_kind", "maple")
    if fk == "resin":
        maple = resin(H, Wd, k, fa, fb, s["vein"], seed + 7)
        field_gloss = 0.55
    elif fk == "slate":
        maple = slate(H, Wd, k, fa, fb, seed + 7)
        field_gloss = 0.3
        ridge = np.abs(fbm(H, Wd, 110 * k, 110 * k, seed + 12, 3))
        where = smooth(0.1, 0.6, fbm(H, Wd, 260 * k, 260 * k, seed + 13, 2))
        vein = smooth(0.035, 0.0, ridge) * where
        maple = maple * (1 - 0.4 * vein[..., None])
        glow += lin(s["ink"]) * (vein * 0.22 * field)[..., None]
    else:
        maple = wood(H, Wd, fa, fb, seed + 7, "rows", 0.025, 0.28, 0.8)
        strips = (Y + W / 2) / 25.0
        seam = np.exp(-((strips - np.round(strips)) * 25 / 0.35) ** 2) * (np.abs(Y) < W / 2 - 1)
        tone = 1 + 0.035 * np.sin(np.floor(strips) * 2.4 + seed)
        maple = maple * tone[..., None] * (1 - 0.18 * seam)[..., None]
        field_gloss = 1.0
    if s["stars"]:
        rng = np.random.default_rng(seed + 8)
        neb = np.clip(fbm(H, Wd, 160 * k / 3, 160 * k / 3, seed + 9, 4), 0, None)
        maple = maple * (1 - 0.3 * neb[..., None]) + lin((150, 100, 230)) * (0.3 * neb)[..., None]
        st = (rng.random((H, Wd)) > 0.9965).astype(np.float32) * (0.4 + 0.6 * rng.random((H, Wd)))
        st = cv2.GaussianBlur(st, (0, 0), 0.7 * k / 3 + 0.3) * 6
        glow += st[..., None] * lin((255, 250, 255)) * field[..., None]
    if fk == "resin":
        rng = np.random.default_rng(seed + 8)
        gl_ = (rng.random((H, Wd)) > 0.998).astype(np.float32) * rng.random((H, Wd))
        gl_ = cv2.GaussianBlur(gl_, (0, 0), 0.4 * k / 3 + 0.3) * 3
        glow += gl_[..., None] * lin((255, 200, 250)) * field[..., None]
    out = np.where(field[..., None], maple, out)
    gloss[field] = field_gloss

    # Lines across the playfield, a release line at the near end, and the numbers.
    ink = lin(s["ink"])
    def line_at(px, thick, alpha=0.9):
        Xl = NEAR + px
        m = smooth(thick / 2 + 0.6, thick / 2 - 0.6, np.abs(X - Xl)) * field * alpha
        return m
    paint = np.zeros((H, Wd), np.float32)
    for px in (FOUL, TWO, THREE):
        paint = np.maximum(paint, line_at(px, 4.0))
    paint = np.maximum(paint, line_at(START + R + 6, 2.5, 0.55))
    nums = np.zeros((H, Wd), np.float32)
    # All three numbers the same size, the most the 3's zone can hold. Seen down the
    # table they'd look squashed, so they're painted wider to read upright.
    zones = [("1", FOUL, TWO), ("2", TWO, THREE), ("3", THREE, L)]
    for text, a, b in zones:
        mid = NEAR + (a + b) / 2
        if stretch:
            hgt = (L - THREE) - 8
            x0_, y0_ = project(mid, 0, 0)
            x1_, _ = project(mid, 1, 0)
            _, y2_ = project(mid + 1, 0, 0)
            widen = (y0_ - y2_) / (x1_ - x0_) * 1.4
        else:
            hgt, widen = 40, 1.0
        glyph = numeral(text, s["font"], hgt * k, widen)
        gh, gw = glyph.shape
        cx_row = int((OUT_L - mid) * k - gh / 2)
        cy_col = int(Wd / 2 - gw / 2)
        nums[cx_row:cx_row + gh, cy_col:cy_col + gw] = np.maximum(nums[cx_row:cx_row + gh, cy_col:cy_col + gw], glyph)
    worn = 0.85 + 0.15 * np.clip(fbm(H, Wd, 30, 30, seed + 11, 3) * 0.5 + 0.6, 0, 1)
    if "num_ink" in s:
        # Gold-leaf numbers with a fine black keyline, apart from the lines.
        rim = np.clip(cv2.dilate(nums, np.ones((5, 5), np.uint8)) - nums, 0, 1)
        out = out * (1 - 0.9 * rim[..., None]) + lin(s["ink"]) * (0.9 * rim)[..., None]
        leaf = 1 + 0.12 * fbm(H, Wd, 6, 6, seed + 14, 2)
        out = out * (1 - nums[..., None]) + lin(s["num_ink"]) * (nums * leaf)[..., None]
        gloss = np.where(nums > 0.5, 1.2, gloss)
    else:
        paint = np.maximum(paint, nums)
    paint *= worn
    ik = s.get("ink_kind", "paint")
    if ik == "neon":
        # Glass tubes: dark where unlit, the colour all in the light, a hot white core.
        halo = cv2.GaussianBlur(paint, (0, 0), 2.4 * k)
        out = out * (1 - paint[..., None]) + ink * (0.25 * paint)[..., None]
        glow += ink * (paint * 1.5 + halo * 1.1)[..., None] + lin((255, 240, 250)) * (paint ** 3 * 0.7)[..., None]
    elif ik == "carved":
        # Cut into the stone, the cuts glowing.
        halo = cv2.GaussianBlur(paint, (0, 0), 1.8 * k)
        bump -= paint * 1.2
        out = out * (1 - 0.75 * paint[..., None])
        glow += ink * (paint * 1.1 + halo * 0.4)[..., None]
    else:
        out = out * (1 - paint[..., None]) + ink * paint[..., None]
        if ik == "shine":
            glow += ink * (paint * 0.22)[..., None]

    # Sights along the side rails, at eighths of the playfield: diamonds, or the four suits.
    sa, sb = lin(s["sight"][0]), lin(s["sight"][1])
    if s.get("suits"):
        shapes = [lambda d, n: spade(d, n, 0.82), lambda d, n: heart(d, n, 0.88),
                  lambda d, n: diamond(d, n, 0.95), lambda d, n: club(d, n, 0.8)]
        for j in range(1, 8):
            xs = NEAR + L * j / 8
            for side_i, ys in enumerate((-(HALF - FRAME / 2), HALF - FRAME / 2)):
                size = int(13 * k / 0.76)
                m = mask_from(shapes[(j + side_i) % 4], 128)
                m = cv2.resize(m, (size, size), interpolation=cv2.INTER_AREA)
                r0, c0 = int((OUT_L - xs) * k - size / 2), int((ys + HALF) * k - size / 2)
                inlay = np.zeros((H, Wd), np.float32)
                inlay[r0:r0 + size, c0:c0 + size] = m
                rim = np.clip(inlay - cv2.erode(inlay, np.ones((3, 3), np.uint8)), 0, 1)
                out = out * (1 - inlay[..., None]) + (sa * (1 - rim[..., None]) + sb * rim[..., None]) * inlay[..., None]
                gloss = np.where(inlay > 0.5, 1.2, gloss)
    for j in (range(1, 8) if not s.get("suits") else ()):
        xs = NEAR + L * j / 8
        for ys in (-(HALF - FRAME / 2), HALF - FRAME / 2):
            d = np.abs(X - xs) / 6.5 + np.abs(Y - ys) / 4.2
            m = smooth(1.05, 0.9, d)
            rim = smooth(0.7, 0.9, d) * m
            out = out * (1 - m[..., None]) + (sa * (1 - rim[..., None]) + sb * rim[..., None]) * m[..., None]
            gloss = np.where(m > 0.5, 0.9, gloss)
            if s["glow"] is not None:
                glow += lin(s["sight"][0]) * (m * 0.8)[..., None]

    # Corner caps: a metal plate over each corner's mitre, with screws.
    caps = np.zeros((H, Wd), np.float32)
    if s["cap"] is not None:
        metal_kind, mc = s["cap"]
        for sx, sy in ((0, -1), (0, 1), (1, -1), (1, 1)):
            ex = X if sx == 0 else OUT_L - X
            ey = Y + HALF if sy < 0 else HALF - Y
            arm = 46
            m = ((ex < FRAME + 0.5) & (ey < arm)) | ((ey < FRAME + 0.5) & (ex < arm))
            m = m & (np.minimum(ex, ey) >= 0)
            edge = smooth(0, 1.2, np.minimum(FRAME + 0.5 - np.minimum(ex, ey), arm - np.maximum(ex, ey)))
            caps = np.maximum(caps, m * edge)
        mcol = lin(mc)
        brushed = 1 + 0.06 * fbm(H, Wd, 1.5, 40, seed + 13, 2)
        out = out * (1 - caps[..., None]) + mcol * brushed[..., None] * caps[..., None]
        gloss = np.where(caps > 0.5, 1.2 if metal_kind != "iron" else 0.5, gloss)
        for sx, sy in ((0, -1), (0, 1), (1, -1), (1, 1)):
            for ax, ay in ((FRAME / 2, FRAME / 2), (FRAME / 2, 36), (36, FRAME / 2)):
                px = ax if sx == 0 else OUT_L - ax
                py = -HALF + ay if sy < 0 else HALF - ay
                d = np.sqrt((X - px) ** 2 + (Y - py) ** 2)
                m = smooth(2.6, 2.0, d)
                out = out * (1 - m[..., None]) + (mcol * 0.55 + 0.02) * m[..., None]
                hl = smooth(1.6, 0.4, np.sqrt((X - px - 0.6) ** 2 + (Y - py + 0.6) ** 2))
                out += hl[..., None] * 0.25

    # Neon or fel light along the gutters' outer walls and the rails' inner edge.
    if s["glow"] is not None:
        g = lin(s["glow"])
        din = np.minimum(np.minimum(X - FRAME, OUT_L - FRAME - X), HALF - FRAME - np.abs(Y))
        strip = np.exp(-((din - 1.6) / 0.9) ** 2) * (din > -2) * (X > FRAME - 2)
        glow += g * (strip * 1.4)[..., None]
        haze = gut * np.exp(-np.maximum(din, 0) / 9.0) * 0.18
        glow += g * haze[..., None]
        out = out * (1 - 0.6 * strip[..., None])
    return dict(albedo=out.astype(np.float32), gloss=gloss, glow=glow.astype(np.float32), kind=kind, caps=caps,
                bump=bump.astype(np.float32), sheen=(sheen * (kind == 0) * (1 - caps)).astype(np.float32))


# The camera --------------------------------------------------------------------------

def rays(bx, by):
    u, v = bx - CX, CY - by
    cp, sp = math.cos(PITCH), math.sin(PITCH)
    dx = FOCAL * cp + v * sp
    dy = u
    dz = -FOCAL * sp + v * cp
    return dx, dy, dz


def project(X, Y, Z):
    dX, dZ = X + CAM_BACK, Z - CAM_H
    cp, sp = math.cos(PITCH), math.sin(PITCH)
    depth = dX * cp - dZ * sp
    return CX + FOCAL * Y / depth, CY - FOCAL * (dX * sp + dZ * cp) / depth


LAMPS = [((360, 0, 320), 0.55), ((690, 0, 320), 0.8), ((1000, 0, 320), 0.85)]


def render_table(key, n=2048, out_size=1024):
    s = STYLES[key]
    td = topdown(key, stretch=True)
    x0, y0, x1, y1 = BOX
    jj, ii = np.mgrid[0:n, 0:n].astype(np.float32)
    bx = x0 + (ii + 0.5) * (x1 - x0) / n
    by = y0 + (jj + 0.5) * (y1 - y0) / n
    dx, dy, dz = rays(bx, by)
    ox, oz = -CAM_BACK, CAM_H
    big = np.float32(1e9)
    t_best = np.full((n, n), big, np.float32)
    surf = np.zeros((n, n), np.int8)        # 0 none, 1 top (rail/field/gutter), 2 side wall, 3 end wall, 4 field edge, 5 front

    def take(t, ok, code):
        nonlocal t_best, surf
        better = ok & (t > 0) & (t < t_best)
        t_best = np.where(better, t, t_best)
        surf = np.where(better, np.int8(code), surf)

    def flat(z):
        t = (z - oz) / dz
        return t, ox + t * dx, t * dy

    t, X, Y = flat(Z_RAIL)
    take(t, (X >= 0) & (X <= OUT_L) & (np.abs(Y) <= HALF) & ~((X > FRAME) & (X < OUT_L - FRAME) & (np.abs(Y) < HALF - FRAME)), 1)
    t, X, Y = flat(0.0)
    take(t, (X >= NEAR) & (X <= OUT_L - NEAR) & (np.abs(Y) <= W / 2), 1)
    t, X, Y = flat(Z_GUTTER)
    take(t, (X > FRAME) & (X < OUT_L - FRAME) & (np.abs(Y) < HALF - FRAME), 1)
    for side in (-1, 1):
        yw = side * (HALF - FRAME)
        t = yw / np.where(dy == 0, 1e-6, dy)
        X, Z = ox + t * dx, oz + t * dz
        take(t, (np.sign(dy) == side) & (X > FRAME) & (X < OUT_L - FRAME) & (Z >= Z_GUTTER) & (Z <= Z_RAIL), 2)
    def wall_x(xw, zlo, zhi, half, code):
        t = (xw - ox) / dx
        Y, Z = t * dy, oz + t * dz
        take(t, (np.abs(Y) <= half) & (Z >= zlo) & (Z <= zhi), code)
    wall_x(OUT_L - FRAME, Z_GUTTER, Z_RAIL, HALF - FRAME, 3)
    wall_x(NEAR, Z_GUTTER, 0.0, W / 2, 4)
    wall_x(0.0, Z_BASE, Z_RAIL, HALF, 5)

    hit = surf > 0
    t = np.where(hit, t_best, 0)
    PX, PY, PZ = ox + t * dx, t * dy, oz + t * dz
    col = np.zeros((n, n, 3), np.float32)
    nrm = np.zeros((n, n, 3), np.float32)
    nrm[..., 2] = 1
    gl = np.zeros((n, n), np.float32)
    em = np.zeros((n, n, 3), np.float32)

    # Flat parts look up the picture from above.
    top = surf == 1
    mapx = ((PY + HALF) * K).astype(np.float32)
    mapy = ((OUT_L - PX) * K).astype(np.float32)
    for name in ("albedo", "glow"):
        src = td[name]
        got = cv2.remap(src, mapx, mapy, cv2.INTER_LINEAR, borderMode=cv2.BORDER_REPLICATE)
        if name == "albedo":
            col = np.where(top[..., None], got, col)
        else:
            em = np.where(top[..., None], got, em)
    g = cv2.remap(td["gloss"], mapx, mapy, cv2.INTER_LINEAR, borderMode=cv2.BORDER_REPLICATE)
    gl = np.where(top, g, gl)
    # Relief tilts the flat parts' normals: rows run against X, columns with Y.
    d_row, d_col = np.gradient(td["bump"])
    for axis, slope in ((0, -d_row * K), (1, d_col * K)):
        got = cv2.remap(slope.astype(np.float32), mapx, mapy, cv2.INTER_LINEAR, borderMode=cv2.BORDER_REPLICATE)
        nrm[..., axis] = np.where(top, nrm[..., axis] - got, nrm[..., axis])
    capm = cv2.remap(td["caps"], mapx, mapy, cv2.INTER_LINEAR, borderMode=cv2.BORDER_REPLICATE)

    # The rail tops are rounded at both edges; tilt their normals there.
    on_rail = top & (PZ > Z_RAIL - 0.5)
    d_out = np.minimum(np.minimum(PX, OUT_L - PX), HALF - np.abs(PY))
    d_in = np.minimum(np.minimum(PX - FRAME, OUT_L - FRAME - PX), HALF - FRAME - np.abs(PY))
    d_in = np.where((PX > FRAME) & (PX < OUT_L - FRAME), np.minimum(d_in, HALF - FRAME - np.abs(PY)), d_in)
    bevel_out = smooth(4.5, 0, d_out) * on_rail * (1 - capm * 0.7)
    bevel_in = smooth(-4.5, 0, d_in) * on_rail * (1 - capm * 0.7)
    # outward direction from the table's middle, nearest edge
    ex = np.where(PX < OUT_L / 2, -1.0, 1.0)
    ey = np.sign(PY)
    use_x = np.minimum(PX, OUT_L - PX) < HALF - np.abs(PY)
    ox_dir = np.where(use_x, ex, 0)
    oy_dir = np.where(use_x, 0, ey)
    tilt = bevel_out * 0.9 - bevel_in * 0.9
    nrm[..., 0] += ox_dir * tilt
    nrm[..., 1] += oy_dir * tilt

    # Walls: wood or stone like the rails, darker; the field's edge; the cabinet's face.
    rk, rc, rd = s["rail"]
    wall_col = lin(rc) * 0.62
    side_wall = surf == 2
    nrm = np.where(side_wall[..., None], np.stack([np.zeros_like(PY), -np.sign(PY), np.zeros_like(PY)], -1), nrm)
    grain = 1 + 0.08 * np.sin(PX * 0.31 + np.sin(PZ * 0.9) * 2) * (rk == "wood")
    col = np.where(side_wall[..., None], wall_col * grain[..., None], col)
    gl = np.where(side_wall, 0.2, gl)
    end_wall = surf == 3
    nrm = np.where(end_wall[..., None], np.array([-1, 0, 0], np.float32), nrm)
    col = np.where(end_wall[..., None], wall_col, col)
    if rk == "obsidian":
        # Glass walls would only show what they reflect, which straight on is nothing:
        # give them a little body, and the gutter's light climbing them from below.
        walls = side_wall | end_wall
        col = np.where(walls[..., None], lin(rc) + lin(rd) * 0.1, col)
        gl = np.where(walls, 0.9, gl)
        if s["glow"] is not None:
            rise = np.exp(-(PZ - Z_GUTTER) / 3.0) * 0.6 + 0.08
            em = np.where(walls[..., None], em + lin(s["glow"]) * rise[..., None], em)
    edge = surf == 4
    nrm = np.where(edge[..., None], np.array([-1, 0, 0], np.float32), nrm)
    col = np.where(edge[..., None], lin(s["field"][1]) * 0.7, col)
    gl = np.where(edge, 0.6, gl)
    front = surf == 5
    nrm = np.where(front[..., None], np.array([-1, 0, 0], np.float32), nrm)
    fz = (PZ - Z_BASE) / (Z_RAIL - Z_BASE)
    if rk == "wood":
        fcol = lin(rc) * (0.8 + 0.08 * np.sin(PY * 0.23 + np.sin(PZ * 0.6) * 2))[..., None]
    else:
        fcol = lin(rc) * 0.9 * np.ones_like(PY)[..., None]
    moulding = np.exp(-((fz - 0.8) / 0.045) ** 2) * 0.35
    trim_line = np.exp(-((fz - 0.55) / 0.05) ** 2)
    fcol = fcol * (1 + moulding)[..., None]
    fcol = fcol * (1 - 0.5 * trim_line[..., None]) + lin(s["trim"]) * (0.5 * trim_line)[..., None]
    col = np.where(front[..., None], fcol, col)
    gl = np.where(front, 0.4, gl)
    if s["glow"] is not None:
        em = np.where(front[..., None], em + lin(s["glow"]) * (trim_line * 1.2)[..., None], em)
    nrm /= np.linalg.norm(nrm, axis=-1, keepdims=True) + 1e-6

    # Light: lamps over the playfield, a dim room, and reflections in the coat.
    view = np.stack([ox - PX, -PY, oz - PZ], -1)
    view /= np.linalg.norm(view, axis=-1, keepdims=True) + 1e-6
    ndv = np.clip((nrm * view).sum(-1), 0, 1)
    refl = 2 * ndv[..., None] * nrm - view
    diff = np.zeros((n, n), np.float32)
    spec = np.zeros((n, n), np.float32)
    rel = np.sqrt(refl[..., 0] ** 2 + refl[..., 1] ** 2) + 1e-6
    for (lx, ly, lz), power in LAMPS:
        lv = np.stack([lx - PX, ly - PY, lz - PZ], -1)
        dist = np.linalg.norm(lv, axis=-1) + 1e-6
        lv /= dist[..., None]
        ndl = np.clip((nrm * lv).sum(-1), 0, 1)
        fall = 1 / (1 + (dist / 420) ** 2)
        diff += power * ndl * fall * 1.25
        # A lamp's reflection in a polished coat stretches toward the viewer.
        az = np.arctan2(refl[..., 1], refl[..., 0]) - np.arctan2(lv[..., 1], lv[..., 0])
        el = np.arctan2(refl[..., 2], rel) - np.arctan2(lv[..., 2], np.sqrt(lv[..., 0] ** 2 + lv[..., 1] ** 2))
        spec += power * (np.exp(-(az / 0.05) ** 2 - (el / 0.16) ** 2) * 0.9
                         + np.exp(-(az / 0.18) ** 2 - (el / 0.4) ** 2) * 0.18)
    fres = 0.04 + 0.96 * (1 - ndv) ** 5
    env = 0.12 + 0.2 * smooth(-0.2, 0.6, refl[..., 2])

    # Shade in the troughs and where walls meet floors.
    ao = np.ones((n, n), np.float32)
    gutter = top & (PZ < Z_GUTTER + 0.5)
    to_wall = np.minimum(np.minimum(PX - FRAME, OUT_L - FRAME - PX), HALF - FRAME - np.abs(PY))
    to_field = np.maximum(np.maximum(NEAR - PX, PX - (OUT_L - NEAR)), np.abs(PY) - W / 2)
    ao = np.where(gutter, 0.35 + 0.65 * smooth(0, 14, to_wall) * smooth(0, 10, to_field), ao)
    field_m = top & (np.abs(PZ) < 0.5)
    to_edge = np.minimum(np.minimum(PX - NEAR, OUT_L - NEAR - PX), W / 2 - np.abs(PY))
    ao = np.where(field_m, 0.82 + 0.18 * smooth(0, 10, to_edge), ao)
    ao = np.where(side_wall | end_wall, 0.45 + 0.55 * smooth(Z_GUTTER, Z_RAIL, PZ), ao)
    ao = np.where(front, 0.55 + 0.45 * fz, ao)
    if s["trough_kind"] == "abyss":
        # The gutter walls fall away into the dark.
        fall = smooth(Z_GUTTER, Z_RAIL, PZ) ** 1.8
        ao = np.where(side_wall | end_wall | edge, ao * fall, ao)
        ao = np.where(gutter, 0.1, ao)

    amb = 0.2
    lit = col * ((amb + diff) * ao)[..., None]
    spec_amt = gl * (spec + env * fres * 3.0) * ao
    lit += (spec_amt * 0.45)[..., None] * lin((255, 238, 214))
    lit += em
    lit = np.where(hit[..., None], lit, 0)

    rgb = srgb(lit / (1 + 0.15 * lit))
    alpha = hit.astype(np.float32)
    # A soft shadow on the floor under the cabinet's front.
    _, fy_bottom = project(0, 0, Z_BASE)
    below = (by > fy_bottom - 1) & (np.abs(bx - CX) < (HALF + 8) * (project(0, 1, Z_BASE)[0] - CX))
    shade = smooth(fy_bottom + 9, fy_bottom - 1, by) * below * 0.75
    alpha = np.maximum(alpha, shade * ~hit)
    rgb = np.where(hit[..., None], rgb, 0)
    pre = np.concatenate([rgb * alpha[..., None], alpha[..., None]], -1)
    small = cv2.resize(pre, (out_size, out_size), interpolation=cv2.INTER_AREA)
    a = small[..., 3:4]
    rgb = np.where(a > 1e-4, small[..., :3] / np.maximum(a, 1e-4), 0)
    img = np.concatenate([np.clip(rgb, 0, 1), a], -1)
    return Image.fromarray((img * 255 + 0.5).astype(np.uint8), "RGBA")


def tables():
    os.makedirs(OUT, exist_ok=True)
    for key in ORDER:
        img = render_table(key)
        img.save(os.path.join(OUT, f"table-{key}.png"))
        print("table", key)



# Pucks ---------------------------------------------------------------------------------
# Each set is built its own way, not recoloured: a keg lid in a hoop, an enamel card-room
# puck with its suit pressed in, black acrylic with a neon tube, a cut gem in silver
# claws, marble with a star inlay, mother-of-pearl in a scalloped rim. A design is drawn
# from above (x right, y toward the thrower, z up; the puck's radius is 1) and shaded
# for whichever way it's seen.

SPAN = 1.25                                  # the design's square spans this many radii each way
THICK = 0.64                                 # a puck's thickness, in radii
LIGHT = np.array([-0.35, -0.55, 0.76], np.float32)
LIGHT /= np.linalg.norm(LIGHT)
TABLE_TONE = np.array([0.62, 0.5, 0.36], np.float32)   # what a puck's side reflects: the lit table


def env_color(refl):
    """What a polished surface reflects: the dim room and a lamp above, the table below."""
    rz = refl[..., 2]
    up = smooth(-0.08, 0.2, rz)
    room = 0.05 + 0.4 * smooth(0.45, 1.0, rz)
    lamp = np.exp(-(((refl[..., 0] + 0.22) / 0.32) ** 2 + ((refl[..., 1] + 0.3) / 0.26) ** 2)) * 2.2 * (rz > 0)
    sky = (room + lamp)[..., None] * np.ones(3, np.float32)
    low = TABLE_TONE * (0.55 + 0.45 * smooth(-1.0, -0.2, rz))[..., None]
    return sky * up[..., None] + low * (1 - up)[..., None]


def terms(nrm, view):
    half = LIGHT + view
    half = half / np.linalg.norm(half)
    ndl = np.clip(nrm @ LIGHT, 0, 1)
    ndh = np.clip(nrm @ half, 0, 1)
    ndv = np.clip(nrm @ view, 0, 1)
    refl = 2 * ndv[..., None] * nrm - view
    fres = 0.04 + 0.96 * (1 - ndv) ** 5
    return ndl, ndh, env_color(refl), fres


def shade_metal(col, ndl, ndh, env, rings=None):
    m = lin(col)
    c = m * env * 0.95 + m * 0.08 * ndl[..., None]
    if rings is not None:
        c *= rings[..., None]
    return c + (ndh ** 90)[..., None] * 1.6 + (ndh ** 12)[..., None] * m * 0.25


def shade_gloss(alb, ndl, ndh, env, fres, coat=1.0, sharp=150):
    return alb * (0.3 + 0.78 * ndl[..., None]) + (env * fres[..., None] * 0.9 + (ndh ** sharp)[..., None] * 1.3) * coat


def normals(h, n):
    gy, gx = np.gradient(h, 2 * SPAN / n)
    nrm = np.stack([-gx, -gy, np.ones_like(h)], -1)
    return nrm / np.linalg.norm(nrm, axis=-1, keepdims=True)


def mask_from(draw_fn, n):
    im = Image.new("L", (n, n), 0)
    draw_fn(ImageDraw.Draw(im), n)
    return np.asarray(im, np.float32) / 255


def to_px(v, n):
    return (v + SPAN) / (2 * SPAN) * n


def heart(d, n, sz, cy=0.02):
    c = lambda v: to_px(v, n)
    d.ellipse([c(-sz), c(cy - sz * 0.95), c(0.02 * sz), c(cy + sz * 0.05)], fill=255)
    d.ellipse([c(-0.02 * sz), c(cy - sz * 0.95), c(sz), c(cy + sz * 0.05)], fill=255)
    d.polygon([(c(-sz * 0.97), c(cy - sz * 0.35)), (c(sz * 0.97), c(cy - sz * 0.35)), (c(0), c(cy + sz * 0.95))], fill=255)


def spade(d, n, sz, cy=-0.04):
    c = lambda v: to_px(v, n)
    d.ellipse([c(-sz), c(cy - sz * 0.05), c(0.02 * sz), c(cy + sz * 0.95)], fill=255)
    d.ellipse([c(-0.02 * sz), c(cy - sz * 0.05), c(sz), c(cy + sz * 0.95)], fill=255)
    d.polygon([(c(-sz * 0.97), c(cy + sz * 0.35)), (c(sz * 0.97), c(cy + sz * 0.35)), (c(0), c(cy - sz * 0.95))], fill=255)
    d.polygon([(c(-sz * 0.12), c(cy + sz * 0.5)), (c(sz * 0.12), c(cy + sz * 0.5)), (c(sz * 0.42), c(cy + sz * 1.25)),
               (c(-sz * 0.42), c(cy + sz * 1.25))], fill=255)


def diamond(d, n, sz):
    c = lambda v: to_px(v, n)
    d.polygon([(c(0), c(-sz)), (c(sz * 0.72), c(0)), (c(0), c(sz)), (c(-sz * 0.72), c(0))], fill=255)


def club(d, n, sz):
    c = lambda v: to_px(v, n)
    r = sz * 0.42
    for cx_, cy_ in ((0, -sz * 0.5), (-sz * 0.5, sz * 0.12), (sz * 0.5, sz * 0.12)):
        d.ellipse([c(cx_ - r), c(cy_ - r), c(cx_ + r), c(cy_ + r)], fill=255)
    d.polygon([(c(-sz * 0.12), c(0)), (c(sz * 0.12), c(0)), (c(sz * 0.4), c(sz * 1.0)), (c(-sz * 0.4), c(sz * 1.0))], fill=255)


def star4(d, n, sz, inner=0.28):
    c = lambda v: to_px(v, n)
    pts = []
    for i in range(8):
        a = -np.pi / 2 + i * np.pi / 4
        rr = sz if i % 2 == 0 else sz * inner
        pts.append((c(np.cos(a) * rr), c(np.sin(a) * rr)))
    d.polygon(pts, fill=255)


def blur(a, sigma):
    return cv2.GaussianBlur(a.astype(np.float32), (0, 0), max(sigma, 0.3))


# set key: (design, name of side A, name of side B)
PUCK_SETS = {
    "vintage": ("keg", "Light oak", "Dark walnut"),
    "standard": ("suit", "Hearts", "Spades"),
    "neon": ("neon", "Pink", "Cyan"),
    "crystal": ("gem", "Sapphire", "Emerald"),
    "marble": ("star", "Silver star", "Gold star"),
    "pearl": ("shell", "Gold shell", "Silver shell"),
    "brimstone": ("fire", "Ember", "Soul"),
    "celestial": ("cosmic", "Sun", "Galaxy"),
}
SET_ORDER = ["vintage", "standard", "neon", "crystal", "marble", "pearl", "brimstone", "celestial"]
GLOWS = {("neon", "a"): (255, 70, 170), ("neon", "b"): (60, 220, 255),
         ("gem", "a"): (90, 160, 255), ("gem", "b"): (80, 236, 64),
         ("fire", "a"): (255, 120, 30), ("fire", "b"): (176, 80, 255),
         ("cosmic", "a"): (255, 196, 80), ("cosmic", "b"): (80, 200, 255)}

# The band round each puck's side: metal (a colour), black acrylic with a neon line,
# or a scalloped metal rim; rivets on the keg's hoop.
BANDS = {
    ("keg", "a"): dict(metal=(222, 172, 84), rivets=True),
    ("keg", "b"): dict(metal=(84, 82, 90), rivets=True, dull=True),
    ("suit", "a"): dict(metal=(222, 226, 234)), ("suit", "b"): dict(metal=(222, 226, 234)),
    ("neon", "a"): dict(acrylic=True), ("neon", "b"): dict(acrylic=True),
    ("gem", "a"): dict(metal=(204, 208, 220)), ("gem", "b"): dict(metal=(204, 208, 220)),
    ("star", "a"): dict(metal=(206, 210, 222)), ("star", "b"): dict(metal=(232, 188, 96)),
    ("shell", "a"): dict(metal=(236, 190, 92), ribs=True), ("shell", "b"): dict(metal=(168, 174, 190), ribs=True),
    ("fire", "a"): dict(acrylic=True), ("fire", "b"): dict(acrylic=True),
    ("cosmic", "a"): dict(acrylic=True), ("cosmic", "b"): dict(acrylic=True),
}


def design(style, side, n, view, seed=3):
    """The top of a puck, n pixels square, seen along view: linear RGB and coverage."""
    view = np.asarray(view, np.float32)
    view = view / np.linalg.norm(view)
    y, x = np.mgrid[0:n, 0:n].astype(np.float32)
    x = (x + 0.5) / n * 2 * SPAN - SPAN
    y = (y + 0.5) / n * 2 * SPAN - SPAN
    r = np.sqrt(x * x + y * y)
    th = np.arctan2(y, x)
    Rr = np.ones_like(r)
    if style == "shell":
        Rr = 1 - 0.045 * (1 - np.abs(np.cos(th * 7))) ** 1.6
    rr = r / Rr
    capr = 0.7
    edge = np.clip((rr - 0.9) / 0.1, 0, 1)
    h = np.sqrt(np.clip(1 - edge * edge, 0, 1)) * 0.12
    cap = rr < capr
    h += np.where(cap, 0.016 * (1 - (rr / capr) ** 2), 0)
    h -= 0.012 * np.exp(-((rr - capr) / 0.012) ** 2)
    out = np.zeros((n, n, 3), np.float32)
    glowc = lin(GLOWS[(style, side)]) if (style, side) in GLOWS else None
    def noise(ch, seed_):
        return fbm(n, n, ch * n, ch * n, seed_, 3)

    if style == "keg":
        bolts = np.zeros_like(r)
        for k in range(8):
            a = k * np.pi / 4 + np.pi / 8
            bx, by = np.cos(a) * 0.85, np.sin(a) * 0.85
            bolts = np.maximum(bolts, np.clip(1 - ((x - bx) ** 2 + (y - by) ** 2) / 0.045 ** 2, 0, 1))
        h += np.sqrt(bolts) * 0.03
        seams = sum(np.exp(-((x - sx) / 0.012) ** 2) for sx in (-0.36, 0.0, 0.36))
        h -= np.where(cap, seams * 0.01, 0)
        bung = np.exp(-((rr - 0.12) / 0.02) ** 2)
        h += np.where(cap, bung * 0.012, 0)
        nrm = normals(h, n)
        ndl, ndh, env, fres = terms(nrm, view)
        hoop = BANDS[(style, side)]["metal"]
        if side == "a":
            bandc = shade_metal(hoop, ndl, ndh, env)
        else:
            iron = lin(hoop)
            bandc = iron * (0.25 + 0.7 * ndl[..., None]) + (ndh ** 60)[..., None] * 0.6 + env * iron * 0.3
        boltc = shade_metal((236, 226, 206) if side == "a" else (168, 162, 156), ndl, ndh, env)
        bandc = np.where((bolts > 0)[..., None], boltc, bandc)
        base, dark = ((236, 200, 142), (188, 140, 84)) if side == "a" else ((70, 44, 30), (30, 17, 11))
        stave = np.floor((x + 0.72) / 0.36)
        tone = 1 + 0.07 * np.sin(stave * 2.7)
        warp = noise(0.6, seed + 5) * 0.05
        band = ((x + warp) * 11 + noise(0.2, seed + 6) * 0.3 + stave * 0.37) % 1.0
        late = smooth(0.62, 0.9, band) * (1 - smooth(0.9, 0.99, band))
        pores = np.clip(fbm(n, n, n * 0.04, 1.5, seed + 7, 2), 0, None) * 0.3
        g = np.clip(late * 0.75 + pores, 0, 1)
        alb = (lin(base) * (1 - g[..., None]) + lin(dark) * g[..., None]) * tone[..., None]
        alb *= (1 - 0.7 * np.clip(seams, 0, 1))[..., None]
        capc = shade_gloss(alb, ndl, ndh, env, fres, 0.6)
        bungm = rr < 0.135
        capc = np.where(bungm[..., None], shade_metal((222, 166, 76), ndl, ndh, env), capc)
        capc = np.where((rr < 0.085)[..., None], lin((20, 12, 8)) * (0.4 + 0.6 * ndl[..., None]), capc)
        out = np.where(cap[..., None], capc, bandc)

    elif style == "suit":
        sym = mask_from(lambda d, n_: (heart if side == "a" else spade)(d, n_, 0.3), n)
        sym = blur(sym, n * 0.004)
        ring = np.exp(-((rr - 0.56) / 0.012) ** 2)
        h += sym * 0.02
        nrm = normals(h, n)
        ndl, ndh, env, fres = terms(nrm, view)
        rings = 0.92 + 0.08 * np.sin(rr * 420 + noise(0.01, seed + 3) * 0.8)
        bandc = shade_metal((214, 220, 230), ndl, ndh, env, rings)
        enamel = lin((196, 30, 38) if side == "a" else (28, 52, 150))
        capc = shade_gloss(enamel, ndl, ndh, env, fres, 1.0, 160)
        cream = lin((246, 238, 222))
        capc = capc * (1 - ring[..., None]) + shade_gloss(cream, ndl, ndh, env, fres) * ring[..., None]
        capc = capc * (1 - sym[..., None]) + shade_gloss(cream, ndl, ndh, env, fres, 1.1, 120) * sym[..., None]
        out = np.where(cap[..., None], capc, bandc)

    elif style == "neon":
        c = lambda v: to_px(v, n)
        if side == "a":
            tube = mask_from(lambda d, n_: (d.ellipse([to_px(-0.4, n_), to_px(-0.4, n_), to_px(0.4, n_), to_px(0.4, n_)], fill=255),
                                            d.ellipse([to_px(-0.22, n_), to_px(-0.46, n_), to_px(0.5, n_), to_px(0.26, n_)], fill=0)), n)
            spark = mask_from(lambda d, n_: d.polygon([(to_px(0.2, n_), to_px(-0.1, n_)), (to_px(0.26, n_), to_px(0.04, n_)),
                                                      (to_px(0.2, n_), to_px(0.18, n_)), (to_px(0.14, n_), to_px(0.04, n_))], fill=255), n)
        else:
            tube = mask_from(lambda d, n_: d.polygon([(to_px(0.0, n_), to_px(-0.46, n_)), (to_px(0.26, n_), to_px(-0.04, n_)),
                                                     (to_px(0.06, n_), to_px(-0.04, n_)), (to_px(0.16, n_), to_px(0.44, n_)),
                                                     (to_px(-0.26, n_), to_px(-0.08, n_)), (to_px(-0.06, n_), to_px(-0.08, n_))], fill=255), n)
            spark = mask_from(lambda d, n_: d.ellipse([to_px(-0.34, n_), to_px(0.2, n_), to_px(-0.22, n_), to_px(0.32, n_)], fill=255), n)
        inner = blur(tube, n * 0.012)
        outline = np.clip(tube - inner * 0.0, 0, 1)
        lit_tube = blur(outline, n * 0.003)
        nrm = normals(h, n)
        ndl, ndh, env, fres = terms(nrm, view)
        dark = lin((24, 22, 32))
        bandc = dark * (0.3 + 0.7 * ndl[..., None]) + (ndh ** 80)[..., None] * 0.8 + env * fres[..., None] * 0.5
        capc = shade_gloss(lin((14, 12, 20)), ndl, ndh, env, fres, 0.9, 200)
        rim = np.exp(-((rr - capr) / 0.02) ** 2)
        capc += glowc * (lit_tube * 1.8 + spark * 1.4 + rim * 0.9 + blur(lit_tube + spark, n * 0.03) * 0.8)[..., None]
        out = np.where(cap[..., None], capc, bandc)

    elif style == "fire":
        # Glossy black like the neon pucks, lit from inside: lava through cracked basalt
        # round a burning flame, or a soul gem in a ring of wisps.
        nrm = normals(h, n)
        ndl, ndh, env, fres = terms(nrm, view)
        bandc = lin((18, 14, 16)) * (0.3 + 0.7 * ndl[..., None]) + (ndh ** 80)[..., None] * 0.8 + env * fres[..., None] * 0.5
        rim = np.exp(-((rr - capr) / 0.02) ** 2)
        if side == "a":
            base = shade_gloss(lin((20, 14, 12)), ndl, ndh, env, fres, 0.7, 160)
            crack = smooth(0.06, 0.0, np.abs(noise(0.22, seed + 4))) * smooth(0.12, 0.3, rr)
            crack = np.maximum(crack, smooth(0.05, 0.0, np.abs(noise(0.12, seed + 6))) * smooth(0.3, 0.5, rr) * 0.7)
            flame = mask_from(lambda d, n_: (d.ellipse([to_px(-0.2, n_), to_px(-0.02, n_), to_px(0.2, n_), to_px(0.36, n_)], fill=255),
                                             d.polygon([(to_px(-0.19, n_), to_px(0.12, n_)), (to_px(0.0, n_), to_px(-0.46, n_)),
                                                        (to_px(0.19, n_), to_px(0.12, n_))], fill=255)), n)
            core = mask_from(lambda d, n_: (d.ellipse([to_px(-0.09, n_), to_px(0.12, n_), to_px(0.09, n_), to_px(0.3, n_)], fill=255),
                                            d.polygon([(to_px(-0.085, n_), to_px(0.19, n_)), (to_px(0.0, n_), to_px(-0.12, n_)),
                                                       (to_px(0.085, n_), to_px(0.19, n_))], fill=255)), n)
            flame, core = blur(flame, n * 0.004), blur(core, n * 0.006)
            capc = base * (1 - flame[..., None]) + glowc * (crack * 1.6 + rim * 0.9 + flame * 1.6
                                                            + blur(flame + crack * 0.5, n * 0.035) * 0.9)[..., None]
            capc += lin((255, 230, 140)) * (core * 1.6)[..., None]
        else:
            base = shade_gloss(lin((20, 12, 30)), ndl, ndh, env, fres, 0.9, 200)
            pts = [(0.0, -0.44), (0.24, -0.12), (0.17, 0.28), (0.0, 0.4), (-0.17, 0.28), (-0.24, -0.12)]
            gem = mask_from(lambda d, n_: d.polygon([(to_px(px, n_), to_px(py, n_)) for px, py in pts], fill=255), n)
            gem = blur(gem, n * 0.003)
            # Facets: six faces round a table, each lit differently; bright edges between.
            face = np.floor(((th + np.pi / 2) % (2 * np.pi)) / (np.pi / 3))
            shade = 0.55 + 0.45 * np.abs(np.sin(face * 1.9 + 0.5))
            table = smooth(0.1, 0.08, np.sqrt((x / 0.85) ** 2 + (y / 1.1) ** 2))
            shade = np.where(table > 0.5, 1.0, shade)
            edge = np.clip(gem - cv2.erode(gem, np.ones((5, 5), np.uint8)), 0, 1)
            swirl_in = 0.7 + 0.3 * np.sin(th * 2 + rr * 18 + noise(0.08, seed + 5) * 3)
            rng = np.random.default_rng(seed + 11)
            motes = np.zeros_like(rr)
            for _ in range(9):
                a, rd = rng.random() * 2 * np.pi, 0.5 + rng.random() * 0.12
                motes = np.maximum(motes, smooth(0.03, 0.0, np.sqrt((x - np.cos(a) * rd) ** 2 + (y - np.sin(a) * rd) ** 2)))
            capc = base * (1 - gem[..., None]) + glowc * (gem * shade * swirl_in * 1.3 + edge * 0.8 + rim * 0.9
                                                          + motes * 1.2 + blur(gem, n * 0.035) * 0.9)[..., None]
            capc += lin((245, 220, 255)) * (table * gem * 0.9 + (ndh ** 60) * gem * 0.5)[..., None]
        out = np.where(cap[..., None], capc, bandc)

    elif style == "cosmic":
        # A night sky in black glass: a blazing sun, or a spiral galaxy, among small stars.
        nrm = normals(h, n)
        ndl, ndh, env, fres = terms(nrm, view)
        bandc = lin((14, 14, 26)) * (0.3 + 0.7 * ndl[..., None]) + (ndh ** 80)[..., None] * 0.8 + env * fres[..., None] * 0.5
        rim = np.exp(-((rr - capr) / 0.02) ** 2)
        rng = np.random.default_rng(seed + (7 if side == "a" else 9))
        stars = (rng.random((n, n)) > 0.9985).astype(np.float32) * (0.4 + 0.6 * rng.random((n, n)))
        stars = blur(stars, n * 0.0025) * 12 * (rr < capr - 0.04)
        if side == "a":
            base = shade_gloss(lin((10, 12, 30)), ndl, ndh, env, fres, 0.8, 200)
            disc = smooth(0.17, 0.15, rr)
            rays = (0.5 + 0.5 * np.cos(th * 12)) ** 6 * smooth(0.15, 0.2, rr) * smooth(0.46, 0.24, rr)
            rays += (0.5 + 0.5 * np.cos(th * 12 + np.pi)) ** 10 * smooth(0.15, 0.19, rr) * smooth(0.36, 0.2, rr) * 0.6
            capc = base + glowc * (disc * 1.4 + rays * 1.4 + rim * 0.9 + blur(disc + rays * 0.5, n * 0.04) * 1.0)[..., None]
            capc += lin((255, 246, 210)) * (smooth(0.12, 0.0, rr) * 1.4)[..., None]
        else:
            base = shade_gloss(lin((14, 8, 30)), ndl, ndh, env, fres, 0.8, 200)
            arms = np.exp(-((((th - 2.4 * np.log(rr + 1e-3)) % np.pi) - np.pi / 2) / 0.42) ** 2)
            arms = arms * smooth(0.6, 0.12, rr) * smooth(0.02, 0.1, rr)
            dust = np.clip(noise(0.06, seed + 3) * 0.5 + 0.6, 0, 1)
            core = lin((190, 140, 255))
            capc = base + (core * (1 - smooth(0.1, 0.45, rr))[..., None] + glowc * smooth(0.1, 0.45, rr)[..., None]) \
                * (arms * dust * 1.5 + blur(arms, n * 0.03) * 0.7)[..., None] + glowc * (rim * 0.9)[..., None]
            capc += lin((240, 232, 255)) * (smooth(0.1, 0.0, rr) * 1.6)[..., None]
        capc += lin((255, 255, 255)) * stars[..., None]
        out = np.where(cap[..., None], capc, bandc)

    elif style == "gem":
        facet = np.floor((th + np.pi / 8) / (np.pi / 4))
        ang = facet * np.pi / 4
        table_m = rr < 0.32 * (1 / np.cos(((th + np.pi / 8) % (np.pi / 4)) - np.pi / 8))
        tilt = np.where(table_m, 0.0, np.where(rr < capr, 0.55, 0.0))
        nx, ny = np.cos(ang) * tilt, np.sin(ang) * tilt
        split = ((th + np.pi / 8) % (np.pi / 4)) > np.pi / 8
        nx += np.where(~table_m & cap, np.where(split, 0.12, -0.12) * -np.sin(ang), 0)
        ny += np.where(~table_m & cap, np.where(split, 0.12, -0.12) * np.cos(ang), 0)
        nrm_h = normals(h, n)
        nrm = np.where(cap[..., None], np.stack([nx, ny, np.ones_like(nx)], -1), nrm_h)
        nrm /= np.linalg.norm(nrm, axis=-1, keepdims=True)
        ndl, ndh, env, fres = terms(nrm, view)
        # Four claws over the gem's edge, broad enough to read at puck size.
        prong = np.zeros_like(r)
        prong_edge = np.zeros_like(r)
        for k in range(4):
            a = np.pi / 4 + k * np.pi / 2
            da = np.abs(np.angle(np.exp(1j * (th - a)))) * rr
            half = 0.11 + 0.05 * smooth(0.82, 0.55, rr)
            inside = (da < half) & (rr > 0.5) & (rr < 0.86)
            prong = np.maximum(prong, inside)
            prong_edge = np.maximum(prong_edge, (da < half + 0.025) & (rr > 0.475) & (rr < 0.885) & ~inside)
        bandc = shade_metal((200, 204, 216), ndl, ndh, env)
        inner = glowc * (0.15 + 0.9 * smooth(capr, 0.0, rr))[..., None]
        sparkle = (ndh ** 40) * 1.6 + env.mean(-1) * fres * 1.2
        lines = np.exp(-(((th + np.pi / 8) % (np.pi / 4) - np.pi / 8) * rr / 0.006) ** 2) * (~table_m) * 0.4
        capc = inner * (0.6 + 0.6 * ndl[..., None]) + sparkle[..., None] * (0.7 + 0.3 * glowc) + lines[..., None] * glowc
        out = np.where(cap[..., None], capc, bandc)
        out = np.where((prong_edge > 0)[..., None], out * 0.3, out)
        claw = lin((214, 218, 230)) * (0.62 + 0.3 * smooth(0.86, 0.5, rr))[..., None] + (ndh ** 30)[..., None] * 0.3
        out = np.where((prong > 0)[..., None], claw, out)

    elif style == "star":
        st = mask_from(lambda d, n_: star4(d, n_, 0.5), n)
        st = blur(st, n * 0.0025)
        groove = np.clip(blur(st, n * 0.01) - st, 0, 1)
        h -= groove * 0.01
        nrm = normals(h, n)
        ndl, ndh, env, fres = terms(nrm, view)
        rings = 0.92 + 0.08 * np.sin(rr * 420 + noise(0.01, seed + 3) * 0.8)
        bandc = shade_metal(BANDS[(style, side)]["metal"], ndl, ndh, env, rings)
        base, vein = ((236, 236, 240), (126, 130, 146)) if side == "a" else ((34, 34, 40), (150, 150, 164))
        warp = noise(0.12, seed + 8)
        f = noise(0.09, seed + 10) + 0.35 * warp
        v = smooth(0.55, 0.97, 1 - np.abs(f) / 0.18) * 0.9
        alb = lin(base) * (1 - v[..., None]) + lin(vein) * v[..., None]
        capc = shade_gloss(alb, ndl, ndh, env, fres, 1.1, 160)
        inlay = shade_metal((214, 218, 232) if side == "a" else (232, 196, 110), ndl, ndh, env)
        capc = capc * (1 - st[..., None]) + inlay * st[..., None]
        capc *= (1 - groove * 1.5)[..., None]
        out = np.where(cap[..., None], capc, bandc)

    elif style == "shell":
        ribs = np.cos(th * 14) * smooth(capr, 0.95, rr)
        h += ribs * 0.008
        nrm = normals(h, n)
        ndl, ndh, env, fres = terms(nrm, view)
        rib_shade = 0.88 + 0.12 * np.cos(th * 14)
        bandc = shade_metal(BANDS[(style, side)]["metal"], ndl, ndh, env, rib_shade)
        base = lin((242, 236, 228) if side == "a" else (56, 62, 116))
        swirl = noise(0.08, seed + 2)
        hue = 0.5 + 0.5 * np.sin(th * 2 + rr * 7 + swirl * 2.5)
        irid = np.stack([1.0 + 0.16 * hue, 0.98 + 0.1 * np.sin(th * 2 + 2.1 + swirl * 2.5), 1.02 + 0.18 * (1 - hue)], -1)
        sheen = smooth(capr, 0.0, rr) ** 0.7
        capc = base * irid * (0.32 + 0.6 * ndl[..., None] + 0.35 * sheen[..., None]) + env * fres[..., None] * 1.3 + (ndh ** 70)[..., None] * 1.2
        out = np.where(cap[..., None], capc, bandc)

    if style != "gem":
        out = np.where((np.abs(rr - capr) < 0.014)[..., None], out * 0.4, out)
    alpha = smooth(1.0, 0.985, rr)
    return out, alpha, glowc, Rr


def band_color(style, side, phi, hgt, elev):
    """The puck's side at angle phi (0 facing the viewer) and height hgt (0 bottom, 1 top).
    Each set's side is its own material: wooden staves under an iron or brass hoop, a
    poker chip's edge, black acrylic with a neon line, cut glass, marble, or nacre."""
    spec = BANDS[(style, side)]
    view = np.array([0, math.cos(elev), math.sin(elev)], np.float32)
    bev = smooth(0.78, 1.0, hgt) * 0.9 - smooth(0.2, 0.0, hgt) * 0.7
    nrm = np.stack([np.sin(phi), np.cos(phi), bev], -1)
    if spec.get("ribs"):
        rib = np.sin(phi * 14) * 0.25 * smooth(0.8, 0.88, hgt)
        nrm = nrm + np.stack([np.cos(phi) * rib, -np.sin(phi) * rib, np.zeros_like(phi)], -1)
    nrm = nrm / np.linalg.norm(nrm, axis=-1, keepdims=True)
    ndl, ndh, env, fres = terms(nrm, view)
    # Straight ahead the side mirrors the lit table; toward its edges the dark gutters
    # and rails; a band of the far rail runs round it just under the middle.
    facing = np.clip(np.cos(phi), 0, 1)
    env = env * (0.35 + 0.65 * facing ** 1.5)[..., None]
    env = env * (1 - 0.45 * np.exp(-((hgt - 0.58) / 0.07) ** 2))[..., None]
    n = phi.shape[0]
    around = (phi + np.pi / 2) / np.pi                     # 0 to 1 across the visible half
    lip = smooth(0.84, 0.88, hgt)                          # a metal lip where the side meets the top
    metal = shade_metal(spec["metal"], ndl, ndh, env) if "metal" in spec else None

    if style == "keg":
        base, dark = ((226, 186, 124), (172, 124, 70)) if side == "a" else ((84, 54, 36), (38, 22, 14))
        stave = np.floor(around * 7)
        tone = 1 + 0.09 * np.sin(stave * 2.3 + 0.7)
        grain = 0.5 + 0.5 * np.sin(around * 7 * 40 + np.sin(hgt * 5 + stave * 1.7) * 2.2 + stave * 3.1)
        g = smooth(0.55, 0.95, grain) * 0.55
        alb = (lin(base) * (1 - g[..., None]) + lin(dark) * g[..., None]) * tone[..., None]
        seam = np.exp(-((((around * 7) + 0.5) % 1.0 - 0.5) / 0.035) ** 2)
        alb = alb * (1 - 0.6 * seam[..., None])
        wood = shade_gloss(alb, ndl, ndh, env * 0.35, fres, 0.35, 60)
        hoop = np.abs(hgt - 0.5) < 0.17
        hoopc = metal
        if spec.get("dull"):
            m = lin(spec["metal"])
            hoopc = m * (0.3 + 0.6 * ndl[..., None]) + env * m * 0.5 + (ndh ** 50)[..., None] * 0.4
        for k in range(7):
            a = (k + 0.5) / 7
            d = np.sqrt(((around - a) * np.pi) ** 2 / 0.09 ** 2 + ((hgt - 0.5) / 0.09) ** 2)
            m = smooth(1.0, 0.6, d)
            hoopc = hoopc * (1 - m[..., None]) + (hoopc * 0.55 + 0.4 * smooth(0.6, 0.0, d)[..., None]) * m[..., None]
        col = np.where(hoop[..., None], hoopc, wood)
        col = col * (1 - 0.5 * (np.exp(-((np.abs(hgt - 0.5) - 0.17) / 0.012) ** 2))[..., None])

    elif style == "suit":
        enamel = lin((190, 28, 36) if side == "a" else (26, 48, 146))
        cream = lin((244, 236, 220))
        cell = (around * 8) % 1.0
        insert = (np.abs(cell - 0.5) < 0.17) & (np.abs(hgt - 0.46) < 0.3)
        alb = np.where(insert[..., None], cream, enamel)
        col = shade_gloss(alb, ndl, ndh, env, fres, 0.9, 140)
        col = col * (1 - lip[..., None]) + metal * lip[..., None]

    elif style == "gem":
        g = lin(GLOWS[(style, side)])
        facet = (around * 9) % 1.0
        face = 0.55 + 0.45 * np.abs(np.sin(np.pi * facet + 0.6))
        depth = 0.25 + 0.75 * smooth(1.0, 0.1, hgt)
        body = g * (0.22 * face * depth)[..., None]
        edges = np.exp(-(((facet + 0.5) % 1.0 - 0.5) / 0.03) ** 2)
        col = body + g * (edges * 0.35)[..., None] + (ndh ** 50)[..., None] * 1.4 + env * fres[..., None] * 0.8
        col = col * (1 - lip[..., None]) + metal * lip[..., None]

    elif style == "star":
        base, vein = ((232, 232, 238), (120, 124, 140)) if side == "a" else ((30, 30, 36), (150, 150, 166))
        f = fbm(n, n, n * 0.1, n * 0.05, 41 + (side == "b"), 3) + 0.4 * fbm(n, n, n * 0.3, n * 0.2, 43, 2)
        v = smooth(0.6, 0.97, 1 - np.abs(f) / 0.2) * 0.85
        alb = lin(base) * (1 - v[..., None]) + lin(vein) * v[..., None]
        col = shade_gloss(alb, ndl, ndh, env, fres, 1.0, 150)
        low = smooth(0.12, 0.08, hgt)
        col = col * (1 - lip[..., None]) + metal * lip[..., None]
        col = col * (1 - low[..., None]) + metal * low[..., None]

    elif style == "shell":
        base = lin((240, 234, 226) if side == "a" else (58, 64, 120))
        sw = fbm(n, n, n * 0.12, n * 0.12, 47 + (side == "b"), 3)
        hue = 0.5 + 0.5 * np.sin(around * 9 + hgt * 4 + sw * 3)
        irid = np.stack([1.0 + 0.22 * hue, 0.96 + 0.16 * np.sin(around * 9 + 2.1 + sw * 3), 1.04 + 0.24 * (1 - hue)], -1)
        layers = 0.92 + 0.08 * np.sin(hgt * 40 + sw * 4)
        col = base * irid * (0.35 + 0.6 * ndl[..., None]) * layers[..., None] + env * fres[..., None] * 1.1 \
            + (ndh ** 70)[..., None] * 1.1
        col = col * (1 - lip[..., None]) + metal * lip[..., None]

    elif style in ("fire", "cosmic"):
        g = lin(GLOWS[(style, side)])
        dark = lin((20, 14, 16) if style == "fire" else (14, 14, 28))
        col = dark * (0.3 + 0.7 * ndl[..., None]) + env * fres[..., None] * 0.6 + (ndh ** 80)[..., None] * 0.7
        line = np.exp(-((hgt - 0.5) / 0.07) ** 2)
        col = col + g * (line * 1.8 + np.exp(-((hgt - 0.5) / 0.3) ** 2) * 0.3)[..., None]
        if style == "fire" and side == "a":
            veins = smooth(0.07, 0.0, np.abs(fbm(n, n, n * 0.08, n * 0.03, 51, 3)))
            col = col + g * (veins * 1.1)[..., None]
        if style == "cosmic":
            rng = np.random.default_rng(53 + (side == "b"))
            st = (rng.random((n, n)) > 0.997).astype(np.float32)
            col = col + lin((255, 255, 255)) * (blur(st, 1.2) * 6)[..., None]

    else:
        dark = lin((22, 20, 30))
        col = dark * (0.3 + 0.7 * ndl[..., None]) + env * fres[..., None] * 0.6 + (ndh ** 80)[..., None] * 0.7
        g = lin(GLOWS[(style, side)])
        line = np.exp(-((hgt - 0.5) / 0.08) ** 2)
        col = col + g * (line * 2.0 + np.exp(-((hgt - 0.5) / 0.3) ** 2) * 0.35)[..., None]
    col *= (0.55 + 0.45 * smooth(0.0, 0.35, hgt))[..., None]
    return col


# Five angles a puck is seen at down the table, as the camera sees it at these points.
def bins():
    out = []
    for X in (108, 330, 600, 860, 1060):
        x0, y0 = project(X, 0, 0)
        x1, _ = project(X, 1, 0)
        _, y2 = project(X + 1, 0, 0)
        _, y3 = project(X, 0, 1)
        sc = x1 - x0
        out.append((X, (y0 - y2) / sc, (y0 - y3) / sc))
    return out


DRUM, DIAM, BASE_X, BASE_Y = 96, 64, 48, 60


def drum(style, side, top_img, top_alpha, ratio_e, ratio_z, glowc, ss=4):
    n = DRUM * ss
    jj, ii = np.mgrid[0:n, 0:n].astype(np.float32)
    px = (ii + 0.5) / ss
    py = (jj + 0.5) / ss
    rad = DIAM / 2
    lift = THICK * rad * ratio_z
    top_cy = BASE_Y - lift
    lx = (px - BASE_X) / rad
    ly = (py - top_cy) / (rad * ratio_e)
    # the top face, sampled from the design
    m = top_img.shape[0]
    mapx = ((lx + SPAN) / (2 * SPAN) * m - 0.5).astype(np.float32)
    mapy = ((ly + SPAN) / (2 * SPAN) * m - 0.5).astype(np.float32)
    topc = cv2.remap(top_img, mapx, mapy, cv2.INTER_LINEAR, borderMode=cv2.BORDER_CONSTANT)
    topa = cv2.remap(top_alpha, mapx, mapy, cv2.INTER_LINEAR, borderMode=cv2.BORDER_CONSTANT)
    # the side: the front half of the cylinder
    sx = np.clip(lx, -1, 1)
    front = np.sqrt(np.clip(1 - sx * sx, 0, 1))
    yb = BASE_Y + rad * ratio_e * front
    yt = top_cy + rad * ratio_e * front
    on_side = (np.abs(lx) <= 1) & (py >= yt) & (py <= yb)
    hgt = np.clip((yb - py) / np.maximum(yb - yt, 1e-3), 0, 1)
    phi = np.arcsin(sx)
    elev = math.asin(min(0.999, ratio_e))
    sidec = band_color(style, side, phi, hgt, elev)
    edge_aa = smooth(1.0, 0.97, np.abs(lx)) * smooth(yb + 0.6, yb - 0.6, py)
    col = np.where((topa > 0.5)[..., None], topc, sidec)
    alpha = np.maximum(topa, on_side * edge_aa)
    mix = (topa > 0) & (topa <= 0.5) & on_side
    col = np.where(mix[..., None], topc * topa[..., None] + sidec * (1 - topa[..., None]), col)
    rgb = srgb(col / (1 + 0.1 * col))
    pre = np.concatenate([rgb * alpha[..., None], alpha[..., None]], -1)
    small = cv2.resize(pre, (DRUM, DRUM), interpolation=cv2.INTER_AREA)
    return small


def unpremultiply(pre):
    a = pre[..., 3:4]
    rgb = np.where(a > 1e-4, pre[..., :3] / np.maximum(a, 1e-4), 0)
    return np.concatenate([np.clip(rgb, 0, 1), np.clip(a, 0, 1)], -1)


def icon(top_rgb, top_alpha, size):
    rgb = srgb(top_rgb / (1 + 0.1 * top_rgb))
    pre = np.concatenate([rgb * top_alpha[..., None], top_alpha[..., None]], -1)
    m = pre.shape[0]
    inner = int(round(m / SPAN))
    o = (m - inner) // 2
    crop = pre[o:o + inner, o:o + inner]
    return cv2.resize(crop, (size, size), interpolation=cv2.INTER_AREA)


def soft_disc(size, power=1.0):
    y, x = np.mgrid[0:size, 0:size].astype(np.float32)
    r = np.sqrt(((x + 0.5) / size * 2 - 1) ** 2 + ((y + 0.5) / size * 2 - 1) ** 2)
    a = smooth(1.0, 0.0, r) ** power
    return np.stack([np.ones_like(a), np.ones_like(a), np.ones_like(a), a], -1)


def puck_atlas(key):
    style = PUCK_SETS[key][0]
    atlas = np.zeros((256, 512, 4), np.float32)
    elev_mid = math.radians(32)
    for row, side in enumerate("ab"):
        top_view, ta, glowc, _ = design(style, side, 768, (0, 0, 1))
        top_view = cv2.resize(top_view, (384, 384), interpolation=cv2.INTER_AREA)
        ta = cv2.resize(ta, (384, 384), interpolation=cv2.INTER_AREA)
        obl, oa, _, _ = design(style, side, 768, (0, math.cos(elev_mid), math.sin(elev_mid)))
        obl = cv2.resize(obl, (384, 384), interpolation=cv2.INTER_AREA)
        oa = cv2.resize(oa, (384, 384), interpolation=cv2.INTER_AREA)
        for b, (_, re, rz) in enumerate(bins()):
            cell = drum(style, side, obl, oa, re, rz, glowc)
            atlas[row * DRUM:(row + 1) * DRUM, b * DRUM:(b + 1) * DRUM] = cell
        i64 = icon(top_view, ta, 64)
        atlas[192:256, row * 96:row * 96 + 64] = i64
        i32 = icon(top_view, ta, 32)
        atlas[192:224, 384 + row * 64:416 + row * 64] = i32
    atlas[192:256, 192:256] = soft_disc(64, 1.6)
    atlas[192:256, 288:352] = soft_disc(64, 2.2)
    img = unpremultiply(atlas)
    return Image.fromarray((img * 255 + 0.5).astype(np.uint8), "RGBA")


def pucks_all():
    os.makedirs(OUT, exist_ok=True)
    for key in SET_ORDER:
        puck_atlas(key).save(os.path.join(OUT, f"pucks-{key}.png"))
        print("pucks", key)



# The map and the lobby mini -------------------------------------------------------------
# The table from straight above, lit plainly: the map beside the table shows its far end
# (X from MAP_X0), and the lobby's little table the scoring end (X from MINI_X0).

MAP_X0 = float(re.search(r"MAP_X0 = ([\d.]+)", _src).group(1)) if "MAP_X0" in _src else 400.0
MINI_X0 = 730.0


def flat_lit(key, scale):
    td = topdown(key, stretch=False, scale=scale)
    alb, kind = td["albedo"], td["kind"]
    H, Wd = kind.shape
    rows = np.arange(H, dtype=np.float32)[:, None] + 0.5
    cols = np.arange(Wd, dtype=np.float32)[None, :] + 0.5
    X = OUT_L - rows / scale + 0 * cols
    Y = cols / scale - HALF + 0 * rows
    light = np.full((H, Wd), 0.85, np.float32)
    to_wall = np.minimum(np.minimum(X - FRAME, OUT_L - FRAME - X), HALF - FRAME - np.abs(Y))
    to_field = np.maximum(np.maximum(NEAR - X, X - (OUT_L - NEAR)), np.abs(Y) - W / 2)
    light = np.where(kind == 1, 0.55 + 0.45 * smooth(0, 10, to_wall) * smooth(0, 8, to_field), light)
    d_out = np.minimum(np.minimum(X, OUT_L - X), HALF - np.abs(Y))
    rail = kind == 0
    light = np.where(rail, 0.8 + 0.25 * smooth(4, 0, np.abs(d_out - 3)) - 0.25 * smooth(3, 0, d_out), light)
    pools = sum(np.exp(-(((X - lx) / 260) ** 2 + (Y / 160) ** 2)) for (lx, _, _), _p in LAMPS)
    light = np.where(kind == 2, 0.82 + 0.16 * pools, light)
    col = alb * light[..., None] + td["glow"] * 0.8
    if td["sheen"].any():
        # Seen flat, polished glass loses the reflections that show its shape in the
        # table view; put back a grey sheen shaped by its ripples, and its banding.
        d_row, d_col = np.gradient(td["bump"])
        ripple = np.clip((d_col - d_row) * scale * 5, -1, 1)
        glass = (kind == 0) * (1 - td["caps"])
        col += (lin((92, 100, 96)) * (0.45 + 0.4 * ripple)[..., None] + lin(STYLES[key]["rail"][2]) * td["sheen"][..., None] * 0.9) * glass[..., None]
    return np.concatenate([srgb(col), np.ones((H, Wd, 1), np.float32)], -1)


def maps_all():
    os.makedirs(OUT, exist_ok=True)
    for key in ORDER:
        img = flat_lit(key, 3)
        cut = img[: int((OUT_L - MAP_X0) * 3)]
        m = cv2.resize(cut, (256, 256), interpolation=cv2.INTER_AREA)
        # the table carries on toward you: fade it into the panel at the bottom
        fade = smooth(256 - 14, 256 - 1, np.arange(256, dtype=np.float32) + 0.5)[:, None, None]
        dark = np.array([0.055, 0.043, 0.07, 1.0], np.float32)
        m = m * (1 - fade * 0.92) + dark * (fade * 0.92)
        Image.fromarray((m * 255 + 0.5).astype(np.uint8), "RGBA").save(os.path.join(OUT, f"map-{key}.png"))
        # The lobby's little table: the scoring end from just short of the foul line,
        # far end up, no fade.
        mini = cv2.resize(img[: int((OUT_L - MINI_X0) * 3)], (128, 128), interpolation=cv2.INTER_AREA)
        mini[..., 3] *= smooth(128, 112, np.arange(128, dtype=np.float32) + 0.5)[:, None]
        Image.fromarray((mini * 255 + 0.5).astype(np.uint8), "RGBA").save(os.path.join(OUT, f"mini-{key}.png"))
        print("map", key)


# Small parts: an aim dot, a ring, the map's aim mark, an abacus bead --------------------

def parts():
    atlas = np.zeros((128, 256, 4), np.float32)
    ss = 4

    def grid(size):
        n = size * ss
        y, x = np.mgrid[0:n, 0:n].astype(np.float32)
        return ((x + 0.5) / n * 2 - 1), ((y + 0.5) / n * 2 - 1)

    def put(x0, y0, rgba):
        size = rgba.shape[0] // ss
        pre = np.concatenate([rgba[..., :3] * rgba[..., 3:4], rgba[..., 3:4]], -1)
        atlas[y0:y0 + size, x0:x0 + size] = cv2.resize(pre, (size, size), interpolation=cv2.INTER_AREA)

    # White shapes in a dark outline, so they show on pale wood and dark gutters alike.
    def outlined(shape, edge):
        lum = np.clip(shape, 0, 1)
        a = np.maximum(lum, edge * 0.85)
        col = np.where(a > 0, lum / np.maximum(a, 1e-4), 0)
        return np.stack([col, col, col, a], -1)

    x, y = grid(32)
    r = np.sqrt(x * x + y * y)
    put(0, 0, outlined(smooth(0.66, 0.58, r), smooth(0.88, 0.8, r)))
    x, y = grid(64)
    r = np.sqrt(x * x + y * y)
    put(48, 0, outlined(smooth(0.07, 0.03, np.abs(r - 0.8)), smooth(0.14, 0.1, np.abs(r - 0.8))))
    def cross_at(w):
        return np.maximum(smooth(w, w - 0.03, np.abs(x)) * (np.abs(y) > 0.3 - w) * (np.abs(y) < 0.92 + w),
                          smooth(w, w - 0.03, np.abs(y)) * (np.abs(x) > 0.3 - w) * (np.abs(x) < 0.92 + w))
    shape = np.maximum(cross_at(0.06), smooth(0.06, 0.03, np.abs(r - 0.55)))
    edge = np.maximum(cross_at(0.12), smooth(0.12, 0.09, np.abs(r - 0.55)))
    put(128, 0, outlined(shape, edge))
    # A glass bead seen side on, on a rod through it, in three parts: the body, white so
    # the game can tint it; its shine, which stays white over any colour; and a soft glow.
    x, y = grid(48)
    ex, ey = x / 0.9, y / 0.8
    body = ex * ex + ey * ey
    a = smooth(1.0, 0.9, body)
    nz = np.sqrt(np.clip(1 - body, 0, 1))
    nrm = np.stack([ex, ey, nz * 1.4], -1)
    nrm /= np.linalg.norm(nrm, axis=-1, keepdims=True) + 1e-6
    l = np.array([-0.45, -0.6, 0.66], np.float32)
    l /= np.linalg.norm(l)
    ndl = np.clip(nrm @ l, 0, 1)
    rim = smooth(0.55, 1.0, body)
    through = np.exp(-(((x - 0.3) / 0.45) ** 2 + ((y - 0.38) / 0.3) ** 2))
    notch = sum(np.exp(-(((x - sx) / 0.16) ** 2 + (y / 0.13) ** 2)) for sx in (-0.9, 0.9))
    lum = (0.3 + 0.7 * ndl) * (1 - 0.35 * rim) + 0.35 * through
    lum = lum * (1 - 0.6 * notch)
    put(8, 72, np.concatenate([np.repeat(np.clip(lum, 0, 1)[..., None], 3, -1), a[..., None]], -1))
    h = l + np.array([0, 0, 1], np.float32)
    h /= np.linalg.norm(h)
    spec = np.clip(nrm @ h, 0, 1) ** 60
    streak = np.exp(-(((x + 0.32) / 0.2) ** 2 + ((y + 0.42) / 0.09) ** 2)) * 0.8
    edge = smooth(0.78, 0.95, body) * smooth(1.0, 0.94, body) * np.clip(-y, 0, 1) * 0.35
    shine = np.clip(spec * 1.2 + streak + edge, 0, 1) * a
    put(72, 72, np.stack([np.ones_like(shine), np.ones_like(shine), np.ones_like(shine), shine], -1))
    r = np.sqrt(x * x + y * y)
    halo = np.clip(1 - r, 0, 1) ** 2.2
    put(136, 72, np.stack([np.ones_like(halo), np.ones_like(halo), np.ones_like(halo), halo], -1))
    img = unpremultiply(atlas)
    Image.fromarray((img * 255 + 0.5).astype(np.uint8), "RGBA").save(os.path.join(OUT, "parts.png"))
    print("parts")



# The colours round Clutch's mark, laid over the bar as the needle comes back: a pale
# sliver at the mark, then green, yellow and red, the red thinning into the bar. The
# strip covers THROW.reach either side of the mark.

THROW = dict(re.findall(r"(\w+) = (-?[\d.]+)", re.search(r"THROW = \{([^}]*)\}", _src).group(1)))
PERFECT = 0.015


def meter():
    band, reach = float(THROW["band"]), float(THROW["reach"])
    v = (np.arange(256) + 0.5) / 256 * 2 * reach - reach
    off = np.abs(v)
    u = off / band
    red, yellow = np.array([0.9, 0.22, 0.16]), np.array([0.98, 0.8, 0.2])
    green, pale = np.array([0.3, 0.84, 0.3]), np.array([0.86, 1.0, 0.78])
    t1 = np.clip((u - 0.12) / 0.38, 0, 1)[:, None]
    t2 = np.clip((u - 0.5) / 0.5, 0, 1)[:, None]
    col = np.where((u < 0.5)[:, None], green + (yellow - green) * t1, yellow + (red - yellow) * t2)
    sliver = np.clip((PERFECT - off) / 0.004 + 0.5, 0, 1)[:, None]
    col = col * (1 - sliver) + pale * sliver
    alpha = 0.95 * (1 - smooth(0.55, 1.3, u))
    img = np.zeros((8, 256, 4), np.uint8)
    img[:] = (np.clip(np.concatenate([col, alpha[:, None]], -1), 0, 1) * 255 + 0.5).astype(np.uint8)[None]
    Image.fromarray(img, "RGBA").save(os.path.join(OUT, "meter.png"))
    print("meter")


# The light round the table ---------------------------------------------------------------
# The room lays these over its wall: a glow that follows the table's outline outward
# and a dark rim with a short shadow at its edge, in the box GLOW_BOX on the board.

GLOW_BOX = [float(v) for v in re.search(r"GLOW_BOX = \{([^}]*)\}", _src).group(1).split(",")]


def table_glow():
    gx, gy, gw, gh = GLOW_BOX
    shape = np.asarray(Image.open(os.path.join(OUT, "table-tavern.png")), np.float32)[..., 3] / 255
    x0, y0, x1, y1 = BOX
    shape = cv2.resize(shape, (int(round(x1 - x0)), int(round(y1 - y0))), interpolation=cv2.INTER_AREA)
    canvas = np.zeros((int(gh), int(gw)), np.float32)
    ox, oy = int(round(x0 - gx)), int(round(y0 - gy))
    canvas[oy:oy + shape.shape[0], ox:ox + shape.shape[1]] = shape
    solid = (canvas > 0.9).astype(np.uint8)
    dist = cv2.distanceTransform(1 - solid, cv2.DIST_L2, 5)
    glow = np.clip(1 - dist / 95, 0, 1) ** 1.5
    edge = np.maximum(np.clip(1 - dist / 16, 0, 1) ** 1.6 * 0.8, np.clip(1.6 - dist, 0, 1)) * (dist > 0)
    def white(a, size):
        a = cv2.resize(a, size, interpolation=cv2.INTER_AREA)
        out = np.zeros(a.shape + (4,), np.uint8)
        out[..., :3] = 255
        out[..., 3] = (np.clip(a, 0, 1) * 255 + 0.5).astype(np.uint8)
        return Image.fromarray(out, "RGBA")
    cards = os.path.join(ROOT, "media", "cards")
    white(glow, (256, 256)).save(os.path.join(cards, "room-oval-shuffle.png"))
    white(edge, (512, 512)).save(os.path.join(cards, "room-edge-shuffle.png"))
    print("glow")


if __name__ == "__main__":
    what = set(sys.argv[1:]) or {"tables", "maps", "pucks", "parts", "meter", "glow"}
    if "tables" in what:
        tables()
    if "pucks" in what:
        pucks_all()
    if "maps" in what:
        maps_all()
    if "parts" in what:
        parts()
    if "meter" in what:
        meter()
    if "glow" in what:
        table_glow()
