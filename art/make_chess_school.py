"""Art for the Chess School: the teaching marks on the board and the plaque medals.

    python3 art/make_chess_school.py <addon dir>

Board marks (media/chess/modern), all white or grey so the game tints them with the
lesson colours:
  teach-glow, teach-frame, teach-bloom   the neon square marks (see Square marks below)
  arrow-*          the teaching arrows, each drawn whole (see Arrows below)
Every free edge pixel is clear, since the board turns these past their edges.

Medals (media/chess/school), coins in loot-rarity colours, drawn big and shrunk:
  medal-kibitz     Kibitz's legendary king coin with a flare round it
  badge-pawn .. badge-rook   the student's coin for each part: grey, green, blue, purple
  badge-queen      the graduate's legendary queen coin
"""
import math
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from scipy.ndimage import distance_transform_edt

K = 4


def save(img, path):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    img.save(path)


def clear_edges(img, n=2):
    a = np.asarray(img).copy()
    a[:n, :, 3] = 0
    a[-n:, :, 3] = 0
    a[:, :n, 3] = 0
    a[:, -n:, 3] = 0
    return Image.fromarray(a, "RGBA")


# Arrows ------------------------------------------------------------------------------
#
# Arrows lie on top of the pieces, so nothing may be seen through a join: every line or
# diagonal arrow is one picture, and the knight's L is three pictures that meet square on.
# All are grey (the body) or white (the glow), tinted by the lesson colour in the game.
#
#   arrow-<L>             a slim arrow L long from tail to tip, tapering out to its head; the
#                         board turns it to any line or diagonal and stretches it a few percent
#   arrow-glow-<L>        its soft glow, drawn added, at half size
#   arrow-knight-tail     the knight's round tail
#   arrow-knight-strip    a few columns of tube, stretched to the length of the long leg
#   arrow-knight-turn-<H> the corner, the short leg and the head, H from corner to tip
#   arrow-knight-glow-tail, -glow-strip, -glow-turn-<H>   the same for the glow
#
# The board works out the same lists (ChessBoard.lua), so these numbers must agree.

BODY_LENGTHS = sorted({int(math.floor(24 * 1.12 ** i + 0.5)) for i in range(30)})
GLOW_LENGTHS = sorted({int(math.floor(24 * 1.25 ** i + 0.5)) for i in range(16)})
TURNS = [29, 33, 37, 41, 45]
BODY_H, BODY_TAIL = 32, 8
GLOW_H, GLOW_TAIL = 64, 24
TUBE, HEAD_W, HEAD_L = 7, 21, 17
HALO_W, HALO_HEAD_W, HALO_HEAD_L, HALO_BLUR = 16, 34, 24, 5


def pow2(n):
    size = 8
    while size < n:
        size *= 2
    return size


def outline(size, pts, width, head_w, head_l, taper):
    """An arrow as a white mask K times larger: tail, any corner, tip; tapered if asked."""
    big = Image.new("L", (size[0] * K, size[1] * K), 0)
    d = ImageDraw.Draw(big)
    p = [np.array(q, float) * K for q in pts]
    u = p[-1] - p[-2]
    u /= np.linalg.norm(u)
    n = np.array([-u[1], u[0]])
    tip, base = p[-1], p[-1] - u * head_l * K
    if taper:
        a = p[0]
        d.polygon([tuple(a + n * width * K * 0.3), tuple(base + n * width * K * 0.55),
                   tuple(base - n * width * K * 0.55), tuple(a - n * width * K * 0.3)], fill=255)
        r = width * K * 0.3
    else:
        d.line([tuple(q) for q in p[:-1]] + [tuple(base + u * 2)], fill=255, width=int(width * K), joint="curve")
        r = width * K / 2
    d.ellipse([p[0][0] - r, p[0][1] - r, p[0][0] + r, p[0][1] + r], fill=255)
    d.polygon([tuple(base + n * head_w * K / 2), tuple(tip), tuple(base - n * head_w * K / 2)], fill=255)
    return big


def over(color, alpha, c, a):
    out = a + alpha * (1 - a)
    mixed = np.where(out > 0, (c * a + color * alpha * (1 - a)) / np.maximum(out, 1e-6), 0)
    return mixed, out


def body_art(size, pts, taper):
    """The arrow itself: a soft shadow all round, a dark rim, and a body lit along its middle."""
    big = outline(size, pts, TUBE, HEAD_W, HEAD_L, taper)
    inside = np.asarray(big, np.float32) / 255
    depth = distance_transform_edt(inside > 0.5) / K
    lit = (0.72 + 0.28 * np.clip(depth / 1.6, 0, 1)) * inside
    shrink = lambda a: np.asarray(Image.fromarray(a.astype(np.float32), "F").resize(size, Image.BOX), np.float32)
    body = shrink(inside)
    light = shrink(lit) / np.maximum(body, 1e-6)
    rim = np.asarray(big.filter(ImageFilter.MaxFilter(5)).resize(size, Image.LANCZOS), np.float32) / 255
    shadow = np.asarray(Image.fromarray((rim * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(1.2)), np.float32) / 255
    c, a = np.zeros(size[::-1], np.float32), np.zeros(size[::-1], np.float32)
    c, a = over(c, a, np.zeros_like(c), shadow * 0.3)
    c, a = over(c, a, np.full_like(c, 0.35), np.clip(rim, 0, 1))
    c, a = over(c, a, np.clip(light, 0, 1), np.clip(body, 0, 1))
    out = np.zeros(size[::-1] + (4,), np.uint8)
    out[..., :3] = (np.clip(c, 0, 1) * 255 + 0.5).astype(np.uint8)[..., None]
    out[..., 3] = (np.clip(a, 0, 1) * 255 + 0.5).astype(np.uint8)
    return Image.fromarray(out, "RGBA")


def glow_art(size, pts):
    """The glow under an arrow, in board units: a wider arrow, blurred, stored at half size."""
    big = outline(size, pts, HALO_W, HALO_HEAD_W, HALO_HEAD_L, False)
    soft = big.resize(size, Image.LANCZOS).filter(ImageFilter.GaussianBlur(HALO_BLUR))
    half = soft.resize((size[0] // 2, size[1] // 2), Image.BOX)
    out = Image.new("RGBA", half.size, (255, 255, 255, 0))
    out.putalpha(half)
    return out


def clear(img, sides="ltrb", n=2):
    a = np.asarray(img).copy()
    if "t" in sides:
        a[:n, :, 3] = 0
    if "b" in sides:
        a[-n:, :, 3] = 0
    if "l" in sides:
        a[:, :n, 3] = 0
    if "r" in sides:
        a[:, -n:, 3] = 0
    return Image.fromarray(a, "RGBA")


def arrow_art():
    """Every arrow picture, by file name."""
    art = {}
    for length in BODY_LENGTHS:
        size = (pow2(length + 2 * BODY_TAIL), BODY_H)
        pts = [(BODY_TAIL, BODY_H / 2), (BODY_TAIL + length, BODY_H / 2)]
        art["arrow-%d" % length] = clear(body_art(size, pts, True))
    for length in GLOW_LENGTHS:
        size = (2 * pow2((length + 2 * GLOW_TAIL) / 2), GLOW_H)
        pts = [(GLOW_TAIL, GLOW_H / 2), (GLOW_TAIL + length, GLOW_H / 2)]
        art["arrow-glow-%d" % length] = clear(glow_art(size, pts))
    # The knight's L, drawn whole with a long first leg, then cut into its three parts.
    long = 100
    for h in TURNS:
        y0 = h + 32
        whole = body_art((BODY_TAIL + long + 32, y0 + 32), [(BODY_TAIL, y0), (BODY_TAIL + long, y0), (BODY_TAIL + long, y0 - h)], False)
        art["arrow-knight-tail"] = clear(whole.crop((0, y0 - 16, 16, y0 + 16)), "ltb")
        art["arrow-knight-strip"] = clear(whole.crop((40, y0 - 16, 48, y0 + 16)), "tb")
        turn = Image.new("RGBA", (32, 128), (0, 0, 0, 0))
        x = BODY_TAIL + long
        turn.paste(whole.crop((x - 16, y0 - h - 16, x + 16, y0 + 16)), (0, 96 - h))
        art["arrow-knight-turn-%d" % h] = clear(turn, "trb")
        long_g = 120
        y0 = h + 64 + h % 2
        whole = glow_art((GLOW_TAIL + long_g + 64, y0 + 64), [(GLOW_TAIL, y0), (GLOW_TAIL + long_g, y0), (GLOW_TAIL + long_g, y0 - h)])
        cut = lambda box: whole.crop(tuple(v // 2 for v in box))
        art["arrow-knight-glow-tail"] = clear(cut((0, y0 - 32, 64, y0 + 32)), "ltb")
        art["arrow-knight-glow-strip"] = clear(cut((64, y0 - 32, 72, y0 + 32)), "tb")
        turn = Image.new("RGBA", (32, 64), (255, 255, 255, 0))
        x = GLOW_TAIL + long_g
        part = whole.crop(((x - 32) // 2, 16, (x + 32) // 2, (y0 + 32) // 2))
        turn.paste(part, (0, 64 - part.height))
        art["arrow-knight-glow-turn-%d" % h] = clear(turn, "trb")
    return art


# Square marks: neon lines lit along a square's edges, white so the board tints them.
#   teach-glow   the highlighted square: a line round the edge, glowing inward
#   teach-frame  a target's outline: the line alone, with a little glow
#   teach-bloom  the light the line gives off, drawn added on top of either

def edge_units(s=128):
    yy, xx = np.mgrid[0:s, 0:s] + 0.5
    return np.minimum(np.minimum(xx, s - xx), np.minimum(yy, s - yy)) / (s / 62)


def white(alpha, grey=None):
    g = np.ones_like(alpha) if grey is None else grey
    rgb = (np.clip(g, 0, 1) * 255 + 0.5).astype(np.uint8)
    a = (np.clip(alpha, 0, 1) * 255 + 0.5).astype(np.uint8)
    return Image.fromarray(np.dstack([rgb, rgb, rgb, a]), "RGBA")


def inked(e):
    """A line's colour across it: full along the line, a darker edge just inside it, so it still
    reads on a pale square, then full again for the glow."""
    return np.where((e > 2.4) & (e < 3.6), 0.55, 1.0)


def line(e, width):
    return np.clip(width + 0.5 - e, 0, 1)


def teach_glow():
    e = edge_units()
    a = np.maximum(line(e, 2.5), np.where(e > 2.5, 0.14 + 0.62 * np.exp(-(e - 2.5) / 7), 1))
    a = np.where((e > 2.4) & (e < 3.6), np.maximum(a, 0.85), a)
    return white(a, inked(e))


def teach_frame():
    e = edge_units()
    a = np.maximum(line(e, 2.5), np.where(e > 2.5, 0.4 * np.exp(-(e - 2.5) / 3.5), 1))
    a = np.where((e > 2.4) & (e < 3.6), np.maximum(a, 0.85), a)
    return white(a, inked(e))


def teach_bloom():
    e = edge_units()
    return white(np.exp(-((e - 1.2) / 5.5) ** 2))


# Medals ------------------------------------------------------------------------------
#
# Coins in loot-rarity colours: a rim, a dark face and the piece (the Staunton shapes the
# boards use), centred on its own outline. Kibitz's king coin is legendary like the
# graduate's queen, with a flare behind it; it is drawn smaller on its picture so the game
# can show the picture bigger and the flare fits round the coin.

S = 512
TIERS = {"pawn": (157, 157, 157), "knight": (30, 255, 0), "bishop": (0, 112, 221), "rook": (163, 53, 238),
         "queen": (255, 128, 0), "king": (255, 128, 0)}
FACE = (26, 20, 40, 255)


def lighter(c, t):
    return tuple(int(v + (255 - v) * t) for v in c)


def darker(c, t):
    return tuple(int(v * (1 - t)) for v in c)


def tinted(alpha, color, k=1.0):
    img = Image.new("RGBA", alpha.size, color + (0,))
    img.putalpha(alpha.point(lambda v: int(min(255, v * k))))
    return img


def shapes(root, kind):
    def layer(name):
        return Image.open(os.path.join(root, "media", "chess", f"staunton-{kind}-{name}.png")).convert("RGBA").getchannel("A")
    fill, line = layer("fill"), layer("line")
    box = Image.fromarray(np.maximum(np.asarray(fill), np.asarray(line))).getbbox()
    return fill.crop(box), line.crop(box)


def flare(img, c, r, color):
    halo = Image.new("L", (S, S), 0)
    d = ImageDraw.Draw(halo)
    for i in range(12):
        a = i / 12 * 2 * math.pi
        d.polygon([(c + math.cos(a - 0.12) * r * 0.9, c + math.sin(a - 0.12) * r * 0.9),
                   (c + math.cos(a) * (S / 2 - 4), c + math.sin(a) * (S / 2 - 4)),
                   (c + math.cos(a + 0.12) * r * 0.9, c + math.sin(a + 0.12) * r * 0.9)], fill=200)
    d.ellipse([c - r - 18, c - r - 18, c + r + 18, c + r + 18], fill=255)
    img.alpha_composite(tinted(halo.filter(ImageFilter.GaussianBlur(14)), lighter(color, 0.15)))


def medal(root, kind, legend=False):
    color = TIERS[kind]
    img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    c = S / 2
    r = S / 2 - (64 if legend else 20)
    if legend:
        flare(img, c, r, color)
    d = ImageDraw.Draw(img)
    d.ellipse([c - r, c - r, c + r, c + r], fill=darker(color, 0.3) + (255,))
    d.ellipse([c - r + 14, c - r + 14, c + r - 14, c + r - 14], fill=lighter(color, 0.3) + (255,))
    inner = r - 28
    d.ellipse([c - inner, c - inner, c + inner, c + inner], fill=FACE)
    face = Image.new("L", (S, S), 0)
    ImageDraw.Draw(face).ellipse([c - inner, c - inner, c + inner, c + inner], fill=255)
    wash = Image.new("L", (S, S), 0)
    ImageDraw.Draw(wash).ellipse([c - inner * 0.8, c - inner * 0.95, c + inner * 0.8, c + inner * 0.35], fill=95)
    shine = Image.fromarray((np.asarray(face, np.float32) * np.asarray(wash.filter(ImageFilter.GaussianBlur(40)), np.float32) / 255).astype(np.uint8))
    img.alpha_composite(tinted(shine, color))
    fill, line = shapes(root, kind)
    height = inner * 1.5
    size = (max(1, round(fill.width * height / fill.height)), round(height))
    fill, line = fill.resize(size, Image.LANCZOS), line.resize(size, Image.LANCZOS)
    at = (round(c - size[0] / 2), round(c - size[1] / 2))
    img.alpha_composite(tinted(fill, lighter(color, 0.55)), at)
    img.alpha_composite(tinted(line, darker(color, 0.72), 0.95), at)
    return clear_edges(img.resize((128, 128), Image.LANCZOS), 1)


def main(root):
    modern = os.path.join(root, "media", "chess", "modern")
    school = os.path.join(root, "media", "chess", "school")
    for old in os.listdir(modern):
        if old.startswith("arrow-"):
            os.remove(os.path.join(modern, old))
    for name, img in arrow_art().items():
        save(img, os.path.join(modern, name + ".png"))
    save(teach_glow(), os.path.join(modern, "teach-glow.png"))
    save(teach_frame(), os.path.join(modern, "teach-frame.png"))
    save(teach_bloom(), os.path.join(modern, "teach-bloom.png"))
    save(medal(root, "king", legend=True), os.path.join(school, "medal-kibitz.png"))
    for kind in ("pawn", "knight", "bishop", "rook", "queen"):
        save(medal(root, kind), os.path.join(school, f"badge-{kind}.png"))
    print("chess school art ->", modern, school)


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else ".")
