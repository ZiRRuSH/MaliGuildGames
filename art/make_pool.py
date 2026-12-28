"""Draw the billiards art: the ball atlas, the ball materials and the cues.

    python3 art/make_pool.py media/pool

The table is drawn in pieces by make_pool_table.py, which this runs too.

The ball atlas is 64-pixel cells, 16 across: the disc, its shading, the shine,
the shadow and a few guides in the first row; the stripe band and the number
spot at ten tilts in the next two; then the numbers 1 to 15 printed on the spot
at each of the ten tilts. A spot or band is drawn with its axis tilted towards
the right; the game turns it to face the way it should.

Each ball set is a small strip of the same 64-pixel cells: base, shading, shine,
finish and shadow. They light the ball the same way whichever way it has rolled,
so they never turn; the colours, stripes and numbers come from the atlas and
are the same in every set.

Each table style has its own finished cue, tip to the right through the middle
of a square, and all share one soft shadow.
"""
import math, os, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
ADDON = os.path.dirname(HERE)
W, H, R = 700, 350, 10
RAIL, CUSH = 36, 9
CORNER, SIDE = 29, 22
TILTS = 10
FONT = os.path.join(ADDON, "media", "fonts", "Poppins-Bold.ttf")
POCKETS = [(-6, -6, 21, 45), (W / 2, -14, 19, 90), (W + 6, -6, 21, 135),
           (-6, H + 6, 21, 315), (W / 2, H + 14, 19, 270), (W + 6, H + 6, 21, 225)]


def canvas(scale):
    return Image.new("RGBA", ((W + 2 * RAIL) * scale, (H + 2 * RAIL) * scale), (0, 0, 0, 0))


def U(x, y, scale):
    return ((RAIL + x) * scale, (RAIL + y) * scale)


def strips(scale):
    c = CUSH
    return [
        [U(CORNER, 0, scale), U(W / 2 - SIDE, 0, scale), U(W / 2 - SIDE + 4, -c, scale), U(CORNER - c, -c, scale)],
        [U(W / 2 + SIDE, 0, scale), U(W - CORNER, 0, scale), U(W - CORNER + c, -c, scale), U(W / 2 + SIDE - 4, -c, scale)],
        [U(CORNER, H, scale), U(W / 2 - SIDE, H, scale), U(W / 2 - SIDE + 4, H + c, scale), U(CORNER - c, H + c, scale)],
        [U(W / 2 + SIDE, H, scale), U(W - CORNER, H, scale), U(W - CORNER + c, H + c, scale), U(W / 2 + SIDE - 4, H + c, scale)],
        [U(0, CORNER, scale), U(0, H - CORNER, scale), U(-c, H - CORNER + c, scale), U(-c, CORNER - c, scale)],
        [U(W, CORNER, scale), U(W, H - CORNER, scale), U(W + c, H - CORNER + c, scale), U(W + c, CORNER - c, scale)],
    ]


def holes(scale):
    img = canvas(scale)
    for px, py, pr, face in POCKETS:
        cx, cy = U(px, py, scale)
        r = int(math.ceil(pr * scale)) + 1
        yy, xx = np.mgrid[0:2 * r, 0:2 * r]
        dx, dy = (xx - r + 0.5) / (pr * scale), (yy - r + 0.5) / (pr * scale)
        dist = np.sqrt(dx * dx + dy * dy)
        fx, fy = math.cos(math.radians(face)), math.sin(math.radians(face))
        toward = -(dx * fx + dy * fy)
        lip = np.exp(-((dist - 0.9) / 0.07) ** 2)
        depth = np.clip(1 - dist / 0.85, 0, 1)
        v = 30 - 22 * depth ** 0.7 + 10 * np.clip(toward, 0, 1) * (1 - depth)
        col = np.stack([v * 1.1 + 26 * lip, v * 0.95 + 18 * lip, v * 0.85 + 12 * lip], -1)
        a = np.clip((1 - dist) * pr * scale + 0.5, 0, 1) * 255
        cup = Image.fromarray(np.uint8(np.concatenate([np.clip(col, 0, 255), a[..., None]], -1)), "RGBA")
        img.alpha_composite(cup, (int(round(cx - r)), int(round(cy - r))))
    return img


def glow(scale):
    img = canvas(scale)
    g = Image.new("L", img.size, 0)
    gd = ImageDraw.Draw(g)
    for poly in strips(scale):
        gd.line([poly[0], poly[1]], fill=255, width=2 * scale)
    g = g.filter(ImageFilter.GaussianBlur(2 * scale))
    return Image.fromarray(np.uint8(np.stack([np.full(img.size[::-1], 255)] * 3 + [np.asarray(g)], -1)), "RGBA")


# Balls -----------------------------------------------------------------------------

CELL = 64
SS = 4
PAD = 1.6  # the ball fills 1/PAD of its cell, so a turned cell never picks up its neighbour
LIGHT = np.array([-0.45, -0.55, 0.7])
LIGHT = LIGHT / np.linalg.norm(LIGHT)


def sphere():
    n = CELL * SS
    v, u = np.mgrid[0:n, 0:n]
    u = ((u + 0.5) / n * 2 - 1) * PAD
    v = ((v + 0.5) / n * 2 - 1) * PAD
    r2 = u * u + v * v
    z = np.sqrt(np.clip(1 - r2, 0, 1))
    return u, v, z, r2


def down(arr):
    img = Image.fromarray(np.uint8(np.clip(arr, 0, 255)), "RGBA")
    return img.resize((CELL, CELL), Image.LANCZOS)


def edge(r2):
    n = CELL * SS
    return np.clip((1 - np.sqrt(r2)) * n * 0.5 / PAD, 0, 1)


def tilt_axis(k):
    t = math.radians(90 * k / (TILTS - 1))
    return np.array([math.sin(t), 0, math.cos(t)])


def glyph_ink(n):
    size = 96
    img = Image.new("L", (size, size), 0)
    d = ImageDraw.Draw(img)
    font = ImageFont.truetype(FONT, int(size * (0.62 if n < 10 else 0.5)))
    b = d.textbbox((0, 0), str(n), font=font)
    d.text(((size - (b[2] - b[0])) / 2 - b[0], (size - (b[3] - b[1])) / 2 - b[1]), str(n), font=font, fill=255)
    return np.asarray(img, np.float32) / 255


def balls():
    atlas = Image.new("RGBA", (1024, 1024), (0, 0, 0, 0))
    u, v, z, r2 = sphere()
    inside = edge(r2)
    white = np.full(u.shape, 255.0)

    def put(col, row, arr):
        atlas.alpha_composite(down(arr), (col * CELL, row * CELL))

    # disc
    put(0, 0, np.stack([white, white, white, inside * 255], -1))
    # shading: darker away from the light, a cloth bounce underneath
    nrm = np.stack([u, v, z], -1)
    lam = np.clip(nrm @ LIGHT, 0, 1)
    dark = np.clip(1 - (0.32 + 0.78 * lam), 0, 1)
    put(1, 0, np.stack([white * 0, white * 0, white * 0, dark * 255 * 0.9 * inside], -1))
    half = LIGHT + np.array([0, 0, 1.0])
    half = half / np.linalg.norm(half)
    spec = np.clip(nrm @ half, 0, 1) ** 60
    put(2, 0, np.stack([white, white, white, spec * 255 * 0.85 * inside], -1))
    # shadow
    sh = Image.new("L", (CELL * SS, CELL * SS), 0)
    c, r = CELL * SS / 2, CELL * SS / 2 / PAD
    ImageDraw.Draw(sh).ellipse([c - r * 0.8 + r * 0.3, c - r * 0.8 + r * 0.38, c + r * 0.8 + r * 0.3, c + r * 0.8 + r * 0.38], fill=130)
    sh = sh.filter(ImageFilter.GaussianBlur(r * 0.14))
    s = np.asarray(sh, np.float32)
    put(3, 0, np.stack([s * 0, s * 0, s * 0, s], -1))
    # a soft ring for the glow around a ball
    ring = np.clip(1 - np.abs(np.sqrt(r2) - 1.18) / 0.3, 0, 1) ** 2
    put(4, 0, np.stack([white, white, white, ring * 255], -1))
    # the ghost ball: a thin circle
    thin = np.clip(1 - np.abs(np.sqrt(r2) - 0.95) / 0.07, 0, 1)
    put(5, 0, np.stack([white, white, white, thin * 255], -1))
    # a dot for the guide lines
    dot = np.clip((0.5 - np.sqrt(r2)) * CELL * SS * 0.2 / PAD, 0, 1)
    put(6, 0, np.stack([white, white, white, dot * 255], -1))
    # the cue ball's red mark: a spot on the axis, red
    for k in range(TILTS):
        axis = tilt_axis(k)
        dotted = (nrm @ axis) > 0.965
        a = dotted * inside * 255
        put(k, 13, np.stack([white * 0.75, white * 0.15, white * 0.15, a], -1))
    # bands and spots at each tilt
    for k in range(TILTS):
        axis = tilt_axis(k)
        along = nrm @ axis
        band = (np.abs(along) < 0.55) * inside
        put(k, 1, np.stack([white, white, white, band * 255], -1))
        spot = (along > 0.8) * inside
        put(k, 2, np.stack([white, white, white, spot * 255], -1))
        # numbers printed in that spot: the spot's own frame, x across, y down
        ex = np.array([math.cos(math.radians(90 * k / (TILTS - 1))), 0, -math.sin(math.radians(90 * k / (TILTS - 1)))])
        ey = np.array([0, 1, 0])
        px, py = nrm @ ex, nrm @ ey
        for n in range(1, 16):
            g = glyph_ink(n)
            gx = (px / 0.6 * 0.5 + 0.5) * (g.shape[1] - 1)
            gy = (py / 0.6 * 0.5 + 0.5) * (g.shape[0] - 1)
            ok = (along > 0.8) & (gx >= 0) & (gx < g.shape[1]) & (gy >= 0) & (gy < g.shape[0])
            ink = np.zeros(u.shape, np.float32)
            ink[ok] = g[gy[ok].astype(int), gx[ok].astype(int)]
            col, row = (n - 1) % 16, 3 + k
            put(col, row, np.stack([white * 0.06, white * 0.06, white * 0.07, ink * inside * 255 * 0.92], -1))
    return atlas


# Ball sets ---------------------------------------------------------------------------

def _rgba(u, r, g, b, a):
    return np.stack([r * np.ones_like(u), g * np.ones_like(u), b * np.ones_like(u), a], -1)


def _set_shadow(u, alpha):
    sh = Image.new("L", (CELL * SS, CELL * SS), 0)
    c, r = CELL * SS / 2, CELL * SS / 2 / PAD
    box = [c - r * 0.5, c - r * 0.42, c + r * 1.1, c + r * 1.18]
    ImageDraw.Draw(sh).ellipse(box, fill=alpha)
    return _rgba(u, 0, 0, 0, np.asarray(sh.filter(ImageFilter.GaussianBlur(r * 0.14)), np.float32))


def _crackle(rng):
    img = Image.new("L", (CELL * SS, CELL * SS), 0)
    d = ImageDraw.Draw(img)
    for _ in range(26):
        x, y = rng.random(2) * CELL * SS
        a = rng.random() * math.tau
        for _ in range(5):
            nx, ny = x + math.cos(a) * 18, y + math.sin(a) * 18
            d.line([x, y, nx, ny], fill=255, width=2)
            x, y, a = nx, ny, a + (rng.random() - 0.5) * 1.4
    return np.asarray(img, np.float32) / 255


def ball_sets(out):
    """The materials for each ball set, saved as balls-<set>.png."""
    u, v, z, r2 = sphere()
    inside = edge(r2)
    rad = np.sqrt(r2)
    nrm = np.stack([u, v, z], -1)
    lam = np.clip(nrm @ LIGHT, 0, 1)
    half = LIGHT + np.array([0, 0, 1.0])
    half = half / np.linalg.norm(half)
    ndh = np.clip(nrm @ half, 0, 1)
    fres = np.clip(1 - z, 0, 1)
    rng = np.random.default_rng(5)

    def rgba(r, g, b, a):
        return _rgba(u, r, g, b, a)

    sets = {}
    # standard: today's ball
    sets["standard"] = dict(
        disc=rgba(255, 255, 255, inside * 255),
        shade=rgba(0, 0, 0, np.clip(1 - (0.32 + 0.78 * lam), 0, 1) * 255 * 0.9 * inside),
        spec=rgba(255, 255, 255, ndh ** 60 * 255 * 0.85 * inside),
        finish=rgba(0, 0, 0, 0 * u), shadow=_set_shadow(u, 130))
    # glass: see-through in the middle, solid at the rim, light gathering inside the lower rim
    facing = np.clip(np.cos(np.arctan2(v, u) - math.radians(55)), 0, 1) ** 2
    caustic = facing * np.exp(-((rad - 0.72) / 0.13) ** 2) * inside
    glint = np.exp(-(((u + 0.12) ** 2 + (v + 0.5) ** 2) / 0.004)) * 0.6
    sets["glass"] = dict(
        disc=rgba(255, 255, 255, (0.42 + 0.55 * fres ** 1.6) * inside * 255),
        shade=rgba(0, 0, 0, np.clip(0.55 - 0.6 * lam, 0, 1) * 255 * 0.55 * inside),
        spec=rgba(255, 255, 255, np.clip(ndh ** 220 * 1.2 + glint, 0, 1) * 255 * inside),
        finish=rgba(255, 255, 255, caustic * 255 * 0.7), shadow=_set_shadow(u, 80))
    # pearl: the colour stays deep; a pink and blue shimmer only near the light and at the very edge
    irid = 0.5 + 0.5 * np.sin(np.arctan2(v, u) * 2 + 0.6 + r2 * 3)
    shimmer = np.clip(ndh ** 6 * 0.55 + np.clip((rad - 0.8) / 0.2, 0, 1) ** 2 * 0.45, 0, 1)
    sets["pearl"] = dict(
        disc=rgba(255, 255, 255, inside * 255),
        shade=rgba(0, 0, 0, np.clip(1 - (0.38 + 0.74 * lam), 0, 1) * 255 * 0.8 * inside),
        spec=rgba(255, 255, 255, (ndh ** 22 * 0.3 + ndh ** 120 * 0.6) * 255 * inside),
        finish=np.stack([255 * (0.98 - 0.3 * irid), 255 * (0.8 + 0.12 * irid), 255 * (0.86 + 0.14 * irid),
                         shimmer * 255 * inside], -1),
        shadow=_set_shadow(u, 120))
    # vintage: softer shine, a fine crackle in the finish
    sets["vintage"] = dict(
        disc=rgba(255, 255, 255, inside * 255),
        shade=rgba(0, 0, 0, np.clip(1 - (0.36 + 0.74 * lam), 0, 1) * 255 * 0.85 * inside),
        spec=rgba(255, 255, 255, ndh ** 28 * 255 * 0.45 * inside),
        finish=rgba(70, 52, 30, _crackle(rng) * 255 * 0.15 * inside), shadow=_set_shadow(u, 130))
    # neon: lit from inside, a glowing rim, and a coloured halo on the cloth instead of a shadow
    glow = Image.new("L", (CELL * SS, CELL * SS), 0)
    c, r = CELL * SS / 2, CELL * SS / 2 / PAD
    ImageDraw.Draw(glow).ellipse([c - r * 1.05, c - r * 1.05, c + r * 1.05, c + r * 1.05], fill=255)
    halo = np.asarray(glow.filter(ImageFilter.GaussianBlur(r * 0.28)), np.float32) / 255
    halo = halo * np.clip((rad - 0.7) / 0.4, 0, 1)
    sets["neon"] = dict(
        disc=rgba(255, 255, 255, inside * 255),
        shade=rgba(0, 0, 0, np.clip(1 - (0.6 + 0.6 * lam), 0, 1) * 255 * 0.5 * inside),
        spec=rgba(255, 255, 255, ndh ** 80 * 255 * 0.6 * inside),
        finish=rgba(255, 255, 255, np.clip(fres ** 1.8 * 0.85 + 0.1, 0, 1) * 255 * inside),
        shadow=rgba(255, 255, 255, halo * 255 * 0.75))
    for name, cells in sets.items():
        atlas = Image.new("RGBA", (512, 64), (0, 0, 0, 0))
        for i, key in enumerate(("disc", "shade", "spec", "finish", "shadow")):
            atlas.alpha_composite(down(cells[key]), (i * CELL, 0))
        atlas.save(os.path.join(out, "balls-" + name + ".png"))


# Cues -------------------------------------------------------------------------------
# One finished cue per table style, tip to the right through the middle of a square
# (the game turns it), plus the soft shadow it throws on the cloth.

CUE_SS = 4
SIZE, LENGTH = 512, 500
S = SIZE * CUE_SS
CY = S / 2
X_TIP = (SIZE + LENGTH) / 2 * CUE_SS
MAPLE = (230, 204, 162)

CUE_THEMES = {
    "classic": dict(forearm=(96, 58, 34), points=(24, 20, 18), veneer=(236, 226, 204), trim=(206, 208, 214),
                    wrap=(28, 26, 26), sleeve=(70, 42, 26), inlay=(236, 226, 204)),
    "mali": dict(forearm=(48, 40, 58), points=(150, 96, 222), veneer=(214, 196, 240), trim=(178, 160, 214),
                 wrap=(36, 30, 46), sleeve=(34, 28, 42), inlay=(150, 96, 222)),
    "tavern": dict(forearm=(190, 134, 66), points=(86, 52, 28), veneer=(232, 200, 120), trim=(204, 162, 78),
                   wrap=(88, 54, 34), sleeve=(120, 76, 38), inlay=(204, 162, 78)),
    "fel": dict(forearm=(36, 40, 34), points=(108, 222, 60), veneer=(190, 250, 150), trim=(120, 170, 110),
                wrap=(22, 24, 22), sleeve=(30, 34, 28), inlay=(108, 222, 60)),
    "frost": dict(forearm=(56, 42, 116), points=(226, 186, 96), veneer=(244, 238, 228), trim=(214, 214, 226),
                  wrap=(30, 24, 56), sleeve=(62, 46, 124), inlay=(226, 186, 96)),
    "ice": dict(forearm=(208, 204, 196), points=(110, 162, 228), veneer=(236, 244, 252), trim=(214, 224, 238),
                wrap=(58, 68, 88), sleeve=(176, 186, 200), inlay=(110, 162, 228)),
}
def cue_half(s):  # half-width in texture px at distance s from the tip
    return 2.3 + s / LENGTH * 3.9


def cue_x(s):
    return X_TIP - s * CUE_SS


def cue_picture(theme):
    t = CUE_THEMES[theme]
    color = np.zeros((S, S, 3), np.float32)
    alpha = Image.new("L", (S, S), 0)
    ad = ImageDraw.Draw(alpha)
    ad.polygon([(cue_x(0), CY - cue_half(0) * CUE_SS), (cue_x(LENGTH), CY - cue_half(LENGTH) * CUE_SS),
                (cue_x(LENGTH), CY + cue_half(LENGTH) * CUE_SS), (cue_x(0), CY + cue_half(0) * CUE_SS)], fill=255)
    # rounded tip and bumper
    r = cue_half(0) * CUE_SS
    ad.ellipse([cue_x(0) - r, CY - r, cue_x(0) + r * 0.6, CY + r], fill=255)
    r2 = cue_half(LENGTH) * CUE_SS
    ad.ellipse([cue_x(LENGTH) - r2 * 0.6, CY - r2, cue_x(LENGTH) + r2, CY + r2], fill=255)
    base = Image.new("RGB", (S, S), (0, 0, 0))
    d = ImageDraw.Draw(base)

    def band(a, b, rgb):
        d.polygon([(cue_x(a), CY - cue_half(a) * CUE_SS - 4), (cue_x(b), CY - cue_half(b) * CUE_SS - 4),
                   (cue_x(b), CY + cue_half(b) * CUE_SS + 4), (cue_x(a), CY + cue_half(a) * CUE_SS + 4)], fill=rgb)

    band(-6, 5, (58, 104, 170))          # chalked tip
    band(5, 13, (240, 236, 226))         # ferrule
    band(13, 272, MAPLE)                 # shaft
    band(272, 279, t["trim"])            # joint
    band(279, 384, t["forearm"])         # forearm
    band(384, 387, t["trim"])
    band(387, 446, t["wrap"])            # wrap
    band(446, 449, t["trim"])
    band(449, 494, t["sleeve"])          # sleeve
    band(494, 506, (20, 18, 18))         # bumper
    # points: long Vs from the wrap end toward the joint, veneer edges then the point
    for lift, rgb, grow in ((0, t["veneer"], 1.0), (6, t["points"], 0.78)):
        apex, root = 300 + lift, 384
        w = cue_half(root) * CUE_SS * grow
        d.polygon([(cue_x(root), CY - w), (cue_x(apex), CY), (cue_x(root), CY + w)], fill=rgb)
    # sleeve inlay: a row of small diamonds
    for k in range(4):
        s = 456 + k * 9.5
        c, h = cue_x(s), cue_half(s) * CUE_SS * 0.45
        d.polygon([(c - 10, CY), (c, CY - h), (c + 10, CY), (c, CY + h)], fill=t["inlay"])
    color = np.asarray(base, np.float32)
    # wood grain along the length on shaft, forearm and sleeve
    rng = np.random.default_rng(7)
    yy, xx = np.mgrid[0:S, 0:S]
    streak = rng.random(S)
    grain = 0.965 + 0.035 * np.sin(yy / 3.1 + xx / 900.0) + 0.03 * (streak[yy] - 0.5)
    s_of_x = (X_TIP - xx) / CUE_SS
    woody = ((s_of_x > 13) & (s_of_x < 272)) | ((s_of_x > 279) & (s_of_x < 384)) | ((s_of_x > 449) & (s_of_x < 494))
    color = np.where(woody[..., None], color * grain[..., None], color)
    # linen wrap: fine crosshatch
    wrap = (s_of_x > 387) & (s_of_x < 446)
    hatch = 0.85 + 0.15 * ((np.sin(xx / 2.1 + yy / 2.1) > 0) ^ (np.sin(xx / 2.1 - yy / 2.1) > 0))
    color = np.where(wrap[..., None], color * hatch[..., None], color)
    # round it: light from above, a highlight a third of the way down, dark edges
    hw = (2.3 + np.clip(s_of_x, 0, LENGTH) / LENGTH * 3.9) * CUE_SS
    v = np.clip((yy - CY) / hw, -1, 1)
    shade = 0.62 + 0.5 * np.sqrt(np.clip(1 - v * v, 0, 1)) + 0.28 * np.exp(-((v + 0.38) / 0.22) ** 2)
    color = np.clip(color * shade[..., None], 0, 255)
    img = Image.fromarray(np.uint8(color), "RGB").convert("RGBA")
    img.putalpha(alpha)
    return img.resize((SIZE, SIZE), Image.LANCZOS)


def cue_shadow():
    a = Image.new("L", (S, S), 0)
    ImageDraw.Draw(a).polygon([(cue_x(0), CY - cue_half(0) * CUE_SS), (cue_x(LENGTH), CY - cue_half(LENGTH) * CUE_SS),
                               (cue_x(LENGTH), CY + cue_half(LENGTH) * CUE_SS), (cue_x(0), CY + cue_half(0) * CUE_SS)], fill=215)
    a = a.filter(ImageFilter.GaussianBlur(4 * CUE_SS)).resize((SIZE, SIZE), Image.LANCZOS)
    img = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    img.putalpha(a)
    return img



def main(out):
    os.makedirs(out, exist_ok=True)
    import make_pool_table
    make_pool_table.main(out)
    balls().save(os.path.join(out, "balls.png"))
    ball_sets(out)
    for theme in CUE_THEMES:
        cue_picture(theme).save(os.path.join(out, "cue-" + theme + ".png"))
    cue_shadow().save(os.path.join(out, "cue-shadow.png"))
    print("pool art ->", out)


if __name__ == "__main__":
    main(sys.argv[1])
