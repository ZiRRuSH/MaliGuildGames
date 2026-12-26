"""Card, chip and card-table art, shared by every deck style.

    python3 make_cards.py <out folder> [--preview]

Most parts are drawn white with their light and shade, and tinted in game by
each deck's colours: the card face, the rank letters, the suit symbols, the
ace's ring and the layers of the picture cards and jokers. Only the card
backs and the chips are drawn once per deck. The table rail is one corner of
the oval, mirrored in game into the other three.
"""
import math
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont, ImageChops
from scipy.ndimage import gaussian_filter, distance_transform_edt

import shading

HERE = Path(__file__).parent
SERIF = str(HERE / "fonts" / "CrimsonPro-Bold.ttf")
CW, CH = 128, 180
SS = 4
GLYPHS = ["A", "2", "3", "4", "5", "6", "7", "8", "9", "10", "J", "Q", "K", "O", "E", "R"]
SUITS = ["club", "diamond", "heart", "spade"]

CHIPS = {
    "classic": dict(kind="clay", colors=[(236, 232, 220), (186, 40, 40), (40, 140, 70), (30, 30, 34), (110, 60, 150)],
                    spot=(246, 242, 232)),
    "mali": dict(kind="glass", colors=[(190, 170, 230), (230, 90, 190), (120, 80, 220), (70, 40, 120), (240, 200, 255)],
                 spot=(255, 220, 250)),
    "tavern": dict(kind="coin", colors=[(184, 110, 60), (196, 200, 206), (230, 180, 60), (200, 150, 90),
                                        (240, 210, 120)], spot=(255, 240, 200)),
    "fel": dict(kind="obsidian", colors=[(200, 230, 180), (240, 220, 80), (120, 236, 70), (60, 200, 120),
                                         (190, 90, 240)], spot=(220, 255, 200)),
    "frost": dict(kind="star", colors=[(222, 226, 244), (100, 214, 255), (176, 124, 255), (250, 200, 90),
                                       (255, 236, 170)], spot=(255, 255, 255)),
}
DENOMS = [1, 5, 25, 100, 500]


def shade(c, f):
    return tuple(max(0, min(255, int(v * f))) for v in c)


def lit_white(mask, strength=6, gloss=0.35, scale=0.05):
    """A white shape given depth and a highlight, ready to be tinted."""
    a = np.array(mask, float) / 255
    inside = distance_transform_edt(a > 0.5)
    height = gaussian_filter(np.clip(inside / max(3, mask.size[0] * scale), 0, 1), 1)
    albedo = np.full(a.shape + (3,), 235.0)
    out = shading.lit(albedo, height, strength, (0.78, 0.78, 0.8), (0.32, 0.31, 0.29), spec=gloss, power=20)
    return Image.fromarray(np.dstack([np.clip(out, 0, 255), a * 255]).astype(np.uint8), "RGBA")


def lit_soft(mask, strength=6, gloss=0.35, scale=0.06):
    """Like lit_white, but the bevel eases into the flat top, so no line shows where the slope ends."""
    a = np.array(mask, float) / 255
    inside = distance_transform_edt(a > 0.5)
    t = np.clip(inside / max(3, mask.size[0] * scale), 0, 1)
    height = gaussian_filter(t * t * (3 - 2 * t), 1.2)
    albedo = np.full(a.shape + (3,), 235.0)
    out = shading.lit(albedo, height, strength, (0.78, 0.78, 0.8), (0.32, 0.31, 0.29), spec=gloss, power=20)
    return Image.fromarray(np.dstack([np.clip(out, 0, 255), a * 255]).astype(np.uint8), "RGBA")


CARD_AT = (64, 38)


def card_canvas():
    """A 256 square with the card in the middle: the empty margin lets a tilted card's
    edge be smoothed by the texture's own filtering instead of drawn jagged."""
    return Image.new("RGBA", (256, 256), (0, 0, 0, 0))


def card_mask(scale=1):
    m = Image.new("L", (CW * scale, CH * scale), 0)
    ImageDraw.Draw(m).rounded_rectangle([0, 0, CW * scale - 1, CH * scale - 1], radius=10 * scale, fill=255)
    return m


# The card face -----------------------------------------------------------------

def face():
    s = SS
    noise = shading.fbm((CH * s, CW * s), 3, scales=(40, 10, 2), weights=(0.5, 0.3, 0.2))
    base = np.full((CH * s, CW * s, 3), 255.0) * (0.95 + noise * 0.05)[..., None]
    img = Image.fromarray(base.astype(np.uint8)).convert("RGBA")
    img.putalpha(card_mask(s))
    d = ImageDraw.Draw(img)
    d.rounded_rectangle([2 * s, 2 * s, CW * s - 3 * s, CH * s - 3 * s], radius=9 * s, outline=(205, 205, 205),
                        width=int(1.2 * s))
    img = img.resize((CW, CH), Image.LANCZOS)
    out = card_canvas()
    out.alpha_composite(img, CARD_AT)
    return out


# Rank letters and suit symbols ----------------------------------------------------

def glyphs():
    out = Image.new("RGBA", (1024, 64), (0, 0, 0, 0))
    for i, g in enumerate(GLYPHS):
        cell = Image.new("L", (64 * SS, 64 * SS), 0)
        d = ImageDraw.Draw(cell)
        size = 54 if g != "10" else 46
        font = ImageFont.truetype(SERIF, size * SS)
        box = d.textbbox((0, 0), g, font=font)
        w, h = box[2] - box[0], box[3] - box[1]
        x = (64 * SS - w) / 2 - box[0]
        if g == "10":
            x -= 3 * SS
            d.text((x, (64 * SS - h) / 2 - box[1]), "1", font=font, fill=255)
            d.text((x + font.getlength("1") * 0.82, (64 * SS - h) / 2 - box[1]), "0", font=font, fill=255)
        else:
            d.text((x, (64 * SS - h) / 2 - box[1]), g, font=font, fill=255)
        cell = cell.resize((64, 64), Image.LANCZOS)
        white = Image.new("RGBA", (64, 64), (255, 255, 255, 0))
        white.putalpha(cell)
        out.alpha_composite(white, (i * 64, 0))
    return out


def tangent_from(p, c, r, side):
    # Where a line from p touches the circle (c, r) on one side: +1 right, -1 left.
    dx, dy = p[0] - c[0], p[1] - c[1]
    a, b = math.atan2(dy, dx), math.acos(r / math.hypot(dx, dy))
    best = None
    for ang in (a + b, a - b):
        q = (c[0] + r * math.cos(ang), c[1] + r * math.sin(ang))
        if best is None or (q[0] - c[0]) * side > (best[0] - c[0]) * side:
            best = q
    return best


def smooth(m, size, amount):
    # Blur and cut back at the middle: the joins between pieces round off into one outline.
    return m.filter(ImageFilter.GaussianBlur(size * amount)).point(lambda v: 255 if v >= 128 else 0)


def stem(s, c):
    edge = [(c + s * (0.035 + 0.13 * (k / 20) ** 2.2), s * (0.6 + 0.34 * k / 20)) for k in range(21)]
    return edge + [(2 * c - x, y) for x, y in reversed(edge)]


def suit_mask(suit, size):
    """Each suit as one smooth outline: lobes meet the sides along their tangents."""
    s = size * 8
    m = Image.new("L", (s, s), 0)
    d = ImageDraw.Draw(m)
    c = s / 2
    if suit == "heart":
        r = s * 0.245
        lobes = [(c - r * 0.98, s * 0.13 + r), (c + r * 0.98, s * 0.13 + r)]
        tip = (c, s * 0.9)
        for x, y in lobes:
            d.ellipse([x - r, y - r, x + r, y + r], fill=255)
        d.polygon([tangent_from(tip, lobes[0], r, -1), lobes[0], lobes[1], tangent_from(tip, lobes[1], r, 1), tip],
                  fill=255)
        m = smooth(m, s, 0.006)
    elif suit == "spade":
        r = s * 0.2
        lobes = [(c - r * 0.98, s * 0.56), (c + r * 0.98, s * 0.56)]
        tip = (c, s * 0.06)
        for x, y in lobes:
            d.ellipse([x - r, y - r, x + r, y + r], fill=255)
        d.polygon([tip, tangent_from(tip, lobes[1], r, 1), lobes[1], lobes[0], tangent_from(tip, lobes[0], r, -1)],
                  fill=255)
        d.polygon(stem(s, c), fill=255)
        m = smooth(m, s, 0.012)
    elif suit == "club":
        r = s * 0.175
        for x, y in ((c, s * 0.27), (c - s * 0.2, s * 0.54), (c + s * 0.2, s * 0.54)):
            d.ellipse([x - r, y - r, x + r, y + r], fill=255)
        d.ellipse([c - s * 0.1, s * 0.36, c + s * 0.1, s * 0.6], fill=255)
        d.polygon(stem(s, c), fill=255)
        m = smooth(m, s, 0.014)
    else:
        # Sharp points, each side curving in a little toward the middle.
        w, h, bend = s * 0.36, s * 0.47, 0.06
        corners = [(c, c - h), (c + w, c), (c, c + h), (c - w, c)]
        pts = []
        for k in range(4):
            a, b = corners[k], corners[(k + 1) % 4]
            mx, my = (a[0] + b[0]) / 2, (a[1] + b[1]) / 2
            px, py = mx + (c - mx) * bend * 2, my + (c - my) * bend * 2
            for t in [i / 24 for i in range(24)]:
                pts.append(((1 - t) ** 2 * a[0] + 2 * (1 - t) * t * px + t ** 2 * b[0],
                            (1 - t) ** 2 * a[1] + 2 * (1 - t) * t * py + t ** 2 * b[1]))
        d.polygon(pts, fill=255)
        m = smooth(m, s, 0.004)
    return m.resize((size, size), Image.LANCZOS)


def suits(glow=False):
    out = Image.new("RGBA", (256, 64), (0, 0, 0, 0))
    for i, suit in enumerate(SUITS):
        if glow:
            mask = Image.new("L", (64, 64), 0)
            mask.paste(suit_mask(suit, 44), (10, 10))
            g = mask.filter(ImageFilter.GaussianBlur(5)).point(lambda v: int(min(255, v * 1.7)))
            cell = Image.new("RGBA", (64, 64), (255, 255, 255, 0))
            cell.putalpha(g)
        else:
            cell = lit_white(suit_mask(suit, 64), strength=6, gloss=0.35)
        out.alpha_composite(cell, (i * 64, 0))
    return out


def ring(size=128):
    s = 128 * SS
    m = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    d = ImageDraw.Draw(m)
    c = s / 2
    for r, w in ((0.46, 3), (0.49, 1.4)):
        d.ellipse([c - r * s, c - r * s, c + r * s, c + r * s], outline=(255, 255, 255, 255), width=int(w * SS))
    for k in range(16):
        a = k / 16 * math.tau
        x, y = c + math.cos(a) * 0.475 * s, c + math.sin(a) * 0.475 * s
        d.ellipse([x - 3.5 * SS, y - 3.5 * SS, x + 3.5 * SS, y + 3.5 * SS], fill=(255, 255, 255, 255))
    return m.resize((size, size), Image.LANCZOS)


# Picture cards: the art for the top half, in three tintable layers -------------------
# 1: trim metal (crowns, sceptre), 2: the suit colour (jewels, plume, velvet), 3: steel and pearl.
# Each suit gets its own art, because the jewel set in each crown or helmet is the suit itself.

M, C_, S_ = (255, 0, 0), (0, 255, 0), (0, 0, 255)


def court_layers(kind, suit, size=128):
    w, h = 128 * SS, 128 * SS
    img = Image.new("RGB", (w, h), (0, 0, 0))
    alpha = Image.new("L", (w, h), 0)
    d, da = ImageDraw.Draw(img), ImageDraw.Draw(alpha)
    c = w / 2

    def poly(points, col):
        d.polygon(points, fill=col)
        da.polygon(points, fill=255)

    def line(points, col, width):
        d.line(points, fill=col, width=int(width), joint="curve")
        da.line(points, fill=255, width=int(width), joint="curve")
        r = width / 2
        for x, y in (points[0], points[-1]):
            d.ellipse([x - r, y - r, x + r, y + r], fill=col)
            da.ellipse([x - r, y - r, x + r, y + r], fill=255)

    def ellipse(box, col):
        d.ellipse(box, fill=col)
        da.ellipse(box, fill=255)

    def rect(box, col):
        d.rectangle(box, fill=col)
        da.rectangle(box, fill=255)

    def gem(cx, cy, size_px):
        # The suit itself as the jewel, in a round metal setting.
        r = size_px * 0.62
        ellipse([cx - r, cy - r, cx + r, cy + r], shade(M, 0.9))
        m = suit_mask(suit, int(size_px))
        x, y = int(cx - size_px / 2), int(cy - size_px / 2)
        img.paste(C_, (x, y), m)
        alpha.paste(255, (x, y), m)

    if kind == "K":
        line([(w * 0.16, h * 0.96), (w * 0.84, h * 0.22)], S_, w * 0.05)
        line([(w * 0.26, h * 0.66), (w * 0.44, h * 0.86)], M, w * 0.05)
        poly([(w * 0.84, h * 0.22), (w * 0.93, h * 0.08), (w * 0.77, h * 0.17)], S_)
        base_y = h * 0.82
        tips = [(c - w * 0.32, h * 0.46), (c - w * 0.17, h * 0.36), (c, h * 0.27), (c + w * 0.17, h * 0.36),
                (c + w * 0.32, h * 0.46)]
        valleys = [(c - w * 0.25, h * 0.6), (c - w * 0.09, h * 0.53), (c + w * 0.09, h * 0.53), (c + w * 0.25, h * 0.6)]
        outline = [(c - w * 0.31, base_y), tips[0]]
        for k in range(4):
            outline += [valleys[k], tips[k + 1]]
        outline += [(c + w * 0.31, base_y)]
        poly(outline, M)
        rect([c - w * 0.31, base_y - h * 0.11, c + w * 0.31, base_y], shade(M, 0.8))
        ellipse([c - w * 0.055, h * 0.27 - w * 0.1, c + w * 0.055, h * 0.27 + w * 0.01], M)
        line([(c, h * 0.27 - w * 0.09), (c, h * 0.27 - w * 0.19)], M, w * 0.026)
        line([(c - w * 0.04, h * 0.27 - w * 0.145), (c + w * 0.04, h * 0.27 - w * 0.145)], M, w * 0.026)
        for x, y in (tips[0], tips[1], tips[3], tips[4]):
            ellipse([x - w * 0.034, y - w * 0.034, x + w * 0.034, y + w * 0.034], C_)
        for x in (c - w * 0.2, c + w * 0.2):
            ellipse([x - w * 0.024, base_y - h * 0.055 - w * 0.024, x + w * 0.024, base_y - h * 0.055 + w * 0.024], S_)
        gem(c, base_y - h * 0.06, w * 0.13)
    elif kind == "Q":
        line([(w * 0.88, h * 0.96), (w * 0.8, h * 0.22)], M, w * 0.03)
        for k in range(3):
            line([(w * 0.88 - w * 0.03, h * (0.46 + k * 0.15)), (w * 0.88 + w * 0.02, h * (0.46 + k * 0.15) - h * 0.03)],
                 M, w * 0.016)
        fin = w * 0.13
        m = suit_mask(suit, int(fin))
        img.paste(C_, (int(w * 0.8 - fin / 2), int(h * 0.22 - fin * 0.92)), m)
        alpha.paste(255, (int(w * 0.8 - fin / 2), int(h * 0.22 - fin * 0.92)), m)
        base_y = h * 0.86
        band_h = h * 0.15
        yb = base_y - band_h
        top = yb - h * 0.34
        left = []
        for k in range(13):
            t = k / 12
            x = c - w * (0.285 + 0.06 * math.sin(t * math.pi * 0.85))
            y = yb - t * (yb - top - h * 0.05)
            left.append((x, y))
        crown_top = []
        for k in range(1, 24):
            t = k / 24
            x = c - w * 0.27 + t * w * 0.54
            y = top + h * 0.05 - math.sin(t * math.pi) * h * 0.06 + math.sin(t * math.pi * 2) ** 2 * h * 0.012
            crown_top.append((x, y))
        right = [(2 * c - x, y) for x, y in reversed(left)]
        poly(left + crown_top + right, shade(C_, 0.55))
        for sx in (-1, 1):
            fold = []
            for k in range(9):
                t = k / 8
                fold.append((c + sx * w * (0.1 + 0.03 * math.sin(t * math.pi)), yb - t * (yb - top - h * 0.08)))
            line(fold, shade(C_, 0.4), w * 0.014)
        line([(c, yb), (c, top - h * 0.005)], M, w * 0.065)
        for sx in (-1, 1):
            strap = []
            for k in range(13):
                t = k / 12
                strap.append((c + sx * w * (0.21 - 0.06 * t ** 1.6 + 0.04 * math.sin(t * math.pi)),
                              yb - t * (yb - top - h * 0.03)))
            line(strap, M, w * 0.05)
        ellipse([c - w * 0.032, top - h * 0.045, c + w * 0.032, top + h * 0.015], M)
        line([(c, top - h * 0.04), (c, top - h * 0.14)], M, w * 0.024)
        line([(c - w * 0.035, top - h * 0.1), (c + w * 0.035, top - h * 0.1)], M, w * 0.024)
        rect([c - w * 0.31, yb, c + w * 0.31, base_y], M)
        rect([c - w * 0.31, yb + band_h * 0.46, c + w * 0.31, yb + band_h * 0.54], shade(M, 0.7))
        for k in range(9):
            x = c - w * 0.27 + k * w * 0.0675
            if k != 4:
                y = base_y - band_h * 0.22
                ellipse([x - w * 0.012, y - w * 0.012, x + w * 0.012, y + w * 0.012], S_)
        for sx in (-1, 1):
            x = c + sx * w * 0.21
            ellipse([x - w * 0.028, yb + band_h * 0.3 - w * 0.028, x + w * 0.028, yb + band_h * 0.3 + w * 0.028], C_)
        gem(c, yb + band_h * 0.42, w * 0.12)
    else:
        for sx in (1, -1):
            x0, x1 = c - sx * w * 0.36, c + sx * w * 0.1
            line([(x0, h * 0.96), (x1, h * 0.42)], S_, w * 0.028)
            gx, gy = x0 + (x1 - x0) * 0.18, h * 0.96 + (h * 0.42 - h * 0.96) * 0.18
            line([(gx - w * 0.045, gy - h * 0.022), (gx + w * 0.045, gy + h * 0.022)], M, w * 0.024)
        top, base_y = h * 0.36, h * 0.88
        poly([(c - w * 0.22, base_y), (c - w * 0.24, h * 0.58), (c - w * 0.16, top + h * 0.06), (c, top),
              (c + w * 0.16, top + h * 0.06), (c + w * 0.24, h * 0.58), (c + w * 0.22, base_y)], S_)
        line([(c, top + 4 * SS), (c, h * 0.5)], shade(S_, 0.5), w * 0.02)
        for k in range(4):
            y = h * (0.66 + k * 0.05)
            line([(c - w * 0.18, y), (c - w * 0.04, y)], shade(S_, 0.5), w * 0.016)
            line([(c + w * 0.04, y), (c + w * 0.18, y)], shade(S_, 0.5), w * 0.016)

        def curve(t):
            return c + 4 * SS + t * w * 0.3, top - math.sin(t * math.pi * 0.9) * h * 0.26 + t * t * h * 0.2

        plume = []
        for k in range(13):
            x, y = curve(k / 12)
            plume.append((x, y - (1 - k / 12 * 0.6) * 18 * SS * 0.6))
        for k in range(12, -1, -1):
            x, y = curve(k / 12)
            plume.append((x - 6 * SS * 0.6, y + (1 - k / 12 * 0.7) * 22 * SS * 0.6 + 6 * SS * 0.6))
        poly(plume, C_)
        for k in range(1, 6):
            x, y = curve(k / 6)
            line([(x, y - 4 * SS * 0.6), (x - 10 * SS * 0.6, y + 10 * SS * 0.6)], shade(C_, 0.7), 2 * SS * 0.6)
        gem(c, h * 0.565, w * 0.11)

    a = np.array(img, float)
    al = np.array(alpha, float) / 255
    inside = distance_transform_edt(al > 0.5)
    height = gaussian_filter(np.clip(inside / (6 * SS * 0.6), 0, 1), SS)
    n = shading.normals(height, 8)
    diffuse = np.clip((n * shading.LIGHT).sum(2), 0, 1)
    half = shading.LIGHT + np.array([0, 0, 1.0])
    half /= np.linalg.norm(half)
    spec = np.clip((n * half).sum(2), 0, 1) ** 18 * 0.45
    layers = []
    for channel in range(3):
        value = a[..., channel] / 255
        owned = (value > 0.05) & (a.max(2) == a[..., channel])
        tone = np.clip(value * (0.74 + diffuse * 0.4) * 235 + spec * 255, 0, 255)
        out = np.dstack([tone, tone, tone, np.where(owned, al * 255, 0)]).astype(np.uint8)
        layers.append(Image.fromarray(out, "RGBA").resize((size, size), Image.LANCZOS))
    return layers


CAP_TIPS = []


def jester_layers(size=128, lit=None):
    """The Joker's cap in four tintable parts: the left, middle and right points, and the bells."""
    w = h = 128 * SS
    c, base = w / 2, h * 0.78
    masks = []
    tips = []
    for root, peak, tip in ((-0.16, (-0.3, 0.16), (-0.44, 0.5)), (0.0, (0.06, 0.04), (0.16, 0.24)),
                            (0.16, (0.32, 0.14), (0.44, 0.46))):
        m = Image.new("L", (w, h), 0)
        d = ImageDraw.Draw(m)
        pts = []
        for k in range(21):
            t = k / 20
            x = (1 - t) ** 2 * (c + root * w - w * 0.13) + 2 * (1 - t) * t * (c + peak[0] * w) + t * t * (c + tip[0] * w)
            y = (1 - t) ** 2 * base + 2 * (1 - t) * t * (peak[1] * h) + t * t * (tip[1] * h)
            pts.append((x, y))
        for k in range(20, -1, -1):
            t = k / 20
            x = (1 - t) ** 2 * (c + root * w + w * 0.13) + 2 * (1 - t) * t * (c + peak[0] * w + w * 0.05) \
                + t * t * (c + tip[0] * w)
            y = (1 - t) ** 2 * base + 2 * (1 - t) * t * (peak[1] * h + h * 0.08) + t * t * (tip[1] * h)
            pts.append((x, y))
        d.polygon(pts, fill=255)
        masks.append(m)
        tips.append((c + tip[0] * w, tip[1] * h))
    band = Image.new("L", (w, h), 0)
    ImageDraw.Draw(band).rounded_rectangle([c - w * 0.32, base - h * 0.05, c + w * 0.32, base + h * 0.12],
                                           radius=12 * SS, fill=255)
    masks[1] = ImageChops.lighter(masks[1], band)
    bells = Image.new("L", (w, h), 0)
    bd = ImageDraw.Draw(bells)
    for x, y in tips:
        bd.ellipse([x - 0.055 * w, y - 0.04 * h, x + 0.055 * w, y + 0.07 * h], fill=255)
    out = []
    for m in masks + [bells]:
        out.append((lit or lit_white)(m.resize((size, size), Image.LANCZOS), strength=8, gloss=0.4, scale=0.04))
    return out


# Rim and frame -----------------------------------------------------------------------
# A dark deck's cards get a coloured rim around the edge and a fine frame just inside it,
# so they stand apart from each other and from a dark table.

def card_rim(width=2.6):
    s = SS
    m = card_mask(s)
    inner = Image.new("L", m.size, 0)
    inset = width * s
    ImageDraw.Draw(inner).rounded_rectangle([inset, inset, CW * s - 1 - inset, CH * s - 1 - inset],
                                            radius=(10 - width) * s, fill=255)
    out = card_canvas()
    out.alpha_composite(white(ImageChops.subtract(m, inner)).resize((CW, CH), Image.LANCZOS), CARD_AT)
    return out


def card_frame(inset=6, width=1.3):
    s = SS
    m = Image.new("L", (CW * s, CH * s), 0)
    ImageDraw.Draw(m).rounded_rectangle([inset * s, inset * s, CW * s - 1 - inset * s, CH * s - 1 - inset * s],
                                        radius=6 * s, outline=255, width=int(width * s))
    out = card_canvas()
    out.alpha_composite(white(m).resize((CW, CH), Image.LANCZOS), CARD_AT)
    return out


# Whole-card layers ----------------------------------------------------------------
# Every card is the face plus a few layers that each cover the whole card, drawn at
# four times size and shrunk once. The game tints each layer, so one set serves every
# deck, and because the layers line up with the card exactly, nothing lands between
# pixels and the hand can be tilted as one piece. Slots, in the order Cards.lua uses:
#   0-35 the number cards, 2 to 10, each in clubs, diamonds, hearts, spades (suit colour)
#   36-39 the aces (suit colour), 40-51 the jacks, queens and kings (suit colour)
#   52 the ace's ring, 53-55 J Q K trim, 56-58 J Q K steel
#   59-62 the joker's cap and bells, 63 the word JOKER

R = 4
LW, LH = CW * R, CH * R
SLOT_W, SLOT_H, PAD_X, PAD_Y, PER_ROW, PER_ATLAS = 146, 204, 9, 12, 7, 35
GLOW_W, GLOW_H, GPAD_X, GPAD_Y, GPER_ROW = 73, 102, 4, 6, 14
RANK_ORDER = ["2", "3", "4", "5", "6", "7", "8", "9", "10"]
SUIT_ORDER = ["club", "diamond", "heart", "spade"]
PIPS = {
    2: [(0.5, 0.0), (0.5, 1.0)],
    3: [(0.5, 0.0), (0.5, 0.5), (0.5, 1.0)],
    4: [(0, 0), (1, 0), (0, 1), (1, 1)],
    5: [(0, 0), (1, 0), (0.5, 0.5), (0, 1), (1, 1)],
    6: [(0, 0), (1, 0), (0, 0.5), (1, 0.5), (0, 1), (1, 1)],
    7: [(0, 0), (1, 0), (0.5, 0.25), (0, 0.5), (1, 0.5), (0, 1), (1, 1)],
    8: [(0, 0), (1, 0), (0.5, 0.25), (0, 0.5), (1, 0.5), (0.5, 0.75), (0, 1), (1, 1)],
    9: [(0, 0), (1, 0), (0, 1 / 3), (1, 1 / 3), (0.5, 0.5), (0, 2 / 3), (1, 2 / 3), (0, 1), (1, 1)],
    10: [(0, 0), (1, 0), (0.5, 1 / 6), (0, 1 / 3), (1, 1 / 3), (0, 2 / 3), (1, 2 / 3), (0.5, 5 / 6), (0, 1), (1, 1)],
}


def layer():
    return Image.new("RGBA", (LW, LH), (255, 255, 255, 0))


def put(canvas, img, x, y, flip=False):
    if flip:
        img = img.rotate(180)
    canvas.alpha_composite(img, (int(round(x)), int(round(y))))


def white(mask):
    out = Image.new("RGBA", mask.size, (255, 255, 255, 0))
    out.putalpha(mask)
    return out


def glyph(text, size):
    m = Image.new("L", (size * 2, size * 2), 0)
    d = ImageDraw.Draw(m)
    font = ImageFont.truetype(SERIF, int(size * (46 if text == "10" else 54) / 64))
    if text == "10":
        w = font.getlength("1") * 0.82 + font.getlength("0")
        box = d.textbbox((0, 0), "0", font=font)
        x = size - w / 2 - size * 3 / 64
        y = size - (box[3] - box[1]) / 2 - box[1]
        d.text((x, y), "1", font=font, fill=255)
        d.text((x + font.getlength("1") * 0.82, y), "0", font=font, fill=255)
    else:
        box = d.textbbox((0, 0), text, font=font)
        d.text((size - (box[2] - box[0]) / 2 - box[0], size - (box[3] - box[1]) / 2 - box[1]), text, font=font, fill=255)
    return white(m.crop((size // 2, size // 2, size // 2 + size, size // 2 + size)))


def pip(suit, size):
    return lit_soft(suit_mask(suit, size), strength=6, gloss=0.35)


def index_marks(canvas, rank, suit):
    g, ss = int(0.24 * LW), int(0.15 * LW)
    gl, sm = glyph(rank, g), pip(suit, ss)
    put(canvas, gl, 0.01 * LW, 0.012 * LH)
    put(canvas, sm, 0.055 * LW, 0.012 * LH + g * 0.92)
    put(canvas, gl, LW - 0.01 * LW - g, LH - 0.012 * LH - g, flip=True)
    put(canvas, sm, LW - 0.055 * LW - ss, LH - 0.012 * LH - g * 0.92 - ss, flip=True)


def number_layer(rank, suit):
    canvas, glow = layer(), Image.new("L", (LW, LH), 0)
    index_marks(canvas, rank, suit)
    p = int(0.2 * LW)
    one, mask = pip(suit, p), suit_mask(suit, p)
    for fx, fy in PIPS[int(rank)]:
        x = 0.3 * LW + 0.4 * LW * fx - p / 2
        y = 0.17 * LH + 0.66 * LH * fy - p / 2
        put(canvas, one, x, y, flip=fy > 0.5)
        glow.paste(ImageChops.lighter(glow.crop((int(x), int(y), int(x) + p, int(y) + p)),
                                      mask.rotate(180) if fy > 0.5 else mask), (int(x), int(y)))
    return canvas, glow_of(glow, p * 0.09, 0.42)


def ace_layer(suit):
    canvas, glow = layer(), Image.new("L", (LW, LH), 0)
    index_marks(canvas, "A", suit)
    p = int(0.46 * LW)
    put(canvas, pip(suit, p), LW * 0.27, LH / 2 - LW * 0.23)
    glow.paste(suit_mask(suit, p), (int(LW * 0.27), int(LH / 2 - LW * 0.23)))
    return canvas, glow_of(glow, p * 0.07, 1.0)


def glow_of(mask, blur, strength):
    g = mask.filter(ImageFilter.GaussianBlur(blur)).point(lambda v: int(min(255, v * 1.7 * strength)))
    return white(g).resize((LW // 8, LH // 8), Image.LANCZOS)


def ring_layer():
    canvas = layer()
    size = int(0.74 * LW)
    put(canvas, ring(size), LW * 0.13, LH / 2 - LW * 0.37)
    return canvas


COURT_ART = 0.62


def court_size():
    # 62% of the card's width keeps every picture about 12 card pixels clear of the corner marks.
    return int(LW * COURT_ART), LW / 2, LH / 2


def court_halves(canvas, art):
    size, cx, cy = court_size()
    put(canvas, art, cx - size / 2, cy - size)
    put(canvas, art, cx - size / 2, cy, flip=True)


def court_suit_layer(kind, suit, layers):
    canvas = layer()
    court_halves(canvas, layers[1])
    index_marks(canvas, kind, suit)
    return canvas


def court_trim_layer(layers):
    canvas = layer()
    court_halves(canvas, layers[0])
    return canvas


def court_steel_layer(layers):
    canvas = layer()
    court_halves(canvas, layers[2])
    return canvas


def joker_layers():
    size = int(0.72 * LW)
    caps = []
    for part in jester_layers(size, lit_soft):
        canvas = layer()
        put(canvas, part, (LW - size) / 2, (LH - size) / 2)
        caps.append(canvas)
    text = layer()
    g = int(0.15 * LW)
    for i, ch in enumerate("JOKER"):
        gl = glyph(ch, g)
        put(text, gl, 0.04 * LW, 0.03 * LH + i * g * 0.95)
        put(text, gl, LW - 0.04 * LW - g, LH - 0.03 * LH - (i + 1) * g * 0.95, flip=True)
    return caps + [text]


def card_layers():
    """Every layer in slot order, shrunk to card size, and the glows for the first 40."""
    full, glows = [], []
    for rank in RANK_ORDER:
        for suit in SUIT_ORDER:
            canvas, glow = number_layer(rank, suit)
            full.append(canvas)
            glows.append(glow)
    for suit in SUIT_ORDER:
        canvas, glow = ace_layer(suit)
        full.append(canvas)
        glows.append(glow)
    size = court_size()[0]
    courts = {(kind, suit): court_layers(kind, suit, size) for kind in "JQK" for suit in SUIT_ORDER}
    for kind in "JQK":
        for suit in SUIT_ORDER:
            full.append(court_suit_layer(kind, suit, courts[(kind, suit)]))
    full.append(ring_layer())
    for kind in "JQK":
        full.append(court_trim_layer(courts[(kind, "heart")]))
    for kind in "JQK":
        full.append(court_steel_layer(courts[(kind, "heart")]))
    full += joker_layers()
    return [img.resize((CW, CH), Image.LANCZOS) for img in full], glows


def card_atlases(full, glows):
    atlases = []
    for start in range(0, len(full), PER_ATLAS):
        atlas = Image.new("RGBA", (1024, 1024), (255, 255, 255, 0))
        for j, img in enumerate(full[start:start + PER_ATLAS]):
            atlas.alpha_composite(img, ((j % PER_ROW) * SLOT_W + PAD_X, (j // PER_ROW) * SLOT_H + PAD_Y))
        atlases.append(atlas)
    glow = Image.new("RGBA", (1024, 512), (255, 255, 255, 0))
    for i, img in enumerate(glows):
        glow.alpha_composite(img, ((i % GPER_ROW) * GLOW_W + GPAD_X, (i // GPER_ROW) * GLOW_H + GPAD_Y))
    return atlases, glow


def card_shadow():
    m = Image.new("L", (128, 256), 0)
    ImageDraw.Draw(m).rounded_rectangle([12, 14, 116, 166], radius=10, fill=255)
    m = m.filter(ImageFilter.GaussianBlur(5))
    out = Image.new("RGBA", (128, 256), (0, 0, 0, 0))
    out.putalpha(m)
    return out


def card_halo():
    m = Image.new("L", (128, 256), 0)
    ImageDraw.Draw(m).rounded_rectangle([8, 10, 120, 170], radius=12, outline=255, width=5)
    return white(m.filter(ImageFilter.GaussianBlur(3)).point(lambda v: min(255, int(v * 1.8))))


# Panels, pills and knobs, for nameplates and buttons ------------------------------

def rounded(size=64, radius=14, edge=None):
    s = size * SS
    m = Image.new("L", (s, s), 0)
    d = ImageDraw.Draw(m)
    if edge:
        d.rounded_rectangle([0, 0, s - 1, s - 1], radius=radius * SS, outline=255, width=int(edge * SS))
    else:
        d.rounded_rectangle([0, 0, s - 1, s - 1], radius=radius * SS, fill=255)
    return white(m.resize((size, size), Image.LANCZOS))


def dot(size=64):
    s = size * SS
    m = Image.new("L", (s, s), 0)
    ImageDraw.Draw(m).ellipse([SS, SS, s - SS, s - SS], fill=255)
    return white(m.resize((size, size), Image.LANCZOS))


def knob():
    m = Image.new("L", (32 * SS, 32 * SS), 0)
    ImageDraw.Draw(m).ellipse([2 * SS, 2 * SS, 30 * SS, 30 * SS], fill=255)
    return lit_white(m.resize((32, 32), Image.LANCZOS), strength=6, gloss=0.6, scale=0.25)


# Chips ---------------------------------------------------------------------------

def chip(style, index, size=64):
    st = CHIPS[style]
    col = st["colors"][index]
    s = size * 4
    sq, depth = 0.55, s * 0.12
    img = Image.new("RGBA", (s, int(s * sq + depth) + 4), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    top = [0, 0, s - 1, s * sq]
    side = shade(col, 0.62)
    d.rectangle([0, s * sq / 2, s - 1, s * sq / 2 + depth], fill=side)
    d.ellipse([0, depth, s - 1, s * sq + depth], fill=side)
    kind = st["kind"]
    if kind == "clay":
        for k in range(8):
            a = (k + 0.5) / 8 * math.pi
            x = s / 2 - math.cos(a) * s / 2 * 0.98
            if 0.08 * s < x < 0.92 * s:
                d.rectangle([x - s * 0.03, s * sq / 2 + depth * 0.15, x + s * 0.03, s * sq / 2 + depth * 0.85],
                            fill=st["spot"])
    elif kind == "coin":
        for k in range(48):
            x = s * (0.03 + k / 48 * 0.94)
            d.line([(x, s * sq / 2 + 2), (x, s * sq / 2 + depth - 2)], fill=shade(col, 0.45), width=3)
    d.ellipse(top, fill=col)
    if kind == "clay":
        for k in range(8):
            a = k / 8 * math.tau
            x, y = s / 2 + math.cos(a) * s * 0.44, s * sq / 2 + math.sin(a) * s * sq * 0.44
            d.ellipse([x - s * 0.05, y - s * sq * 0.05, x + s * 0.05, y + s * sq * 0.05], fill=st["spot"])
        d.ellipse([s * 0.2, s * sq * 0.2, s * 0.8, s * sq * 0.8], outline=st["spot"], width=4)
        d.ellipse([s * 0.26, s * sq * 0.26, s * 0.74, s * sq * 0.74], fill=shade(col, 1.08))
    elif kind == "coin":
        d.ellipse([s * 0.06, s * sq * 0.06, s * 0.94, s * sq * 0.94], outline=shade(col, 0.7), width=5)
        d.ellipse([s * 0.14, s * sq * 0.14, s * 0.86, s * sq * 0.86], outline=shade(col, 1.2), width=3)
        f = ImageFont.truetype(SERIF, int(s * 0.3))
        label = str(DENOMS[index])
        tw = d.textlength(label, font=f)
        d.text((s / 2 - tw / 2, s * sq / 2 - s * 0.2), label, font=f, fill=shade(col, 0.6))
    else:
        base = {"glass": (28, 18, 40), "obsidian": (24, 26, 22), "star": (20, 14, 44)}.get(kind, shade(col, 0.95))
        d.ellipse(top, fill=base)
        d.ellipse([s * 0.06, s * sq * 0.06, s * 0.94, s * sq * 0.94], outline=col, width=7)
        core = Image.new("L", img.size, 0)
        cd = ImageDraw.Draw(core)
        if kind == "glass":
            cd.polygon([(s / 2, s * sq * 0.18), (s * 0.6, s * sq * 0.45), (s * 0.55, s * sq * 0.82),
                        (s * 0.45, s * sq * 0.82), (s * 0.4, s * sq * 0.45)], fill=255)
        elif kind == "obsidian":
            cd.ellipse([s * 0.34, s * sq * 0.3, s * 0.66, s * sq * 0.7], fill=255)
            for k in range(5):
                a = k / 5 * math.tau
                cd.line([(s / 2, s * sq / 2), (s / 2 + math.cos(a) * s * 0.38, s * sq / 2 + math.sin(a) * s * sq * 0.38)],
                        fill=200, width=4)
        elif kind == "star":
            pts = []
            for k in range(8):
                a = k / 8 * math.tau - math.pi / 2
                r = 0.34 if k % 2 == 0 else 0.09
                pts.append((s / 2 + math.cos(a) * s * r, s * sq / 2 + math.sin(a) * s * sq * r))
            cd.polygon(pts, fill=255)
            rng = np.random.default_rng(index + 3)
            for _ in range(7):
                a, r = rng.random() * math.tau, 0.18 + rng.random() * 0.22
                x, y = s / 2 + math.cos(a) * s * r, s * sq / 2 + math.sin(a) * s * sq * r
                cd.ellipse([x - 4, y - 4, x + 4, y + 4], fill=200)
        else:
            for k in range(6):
                a = k / 6 * math.tau
                cd.line([(s / 2, s * sq / 2), (s / 2 + math.cos(a) * s * 0.3, s * sq / 2 + math.sin(a) * s * sq * 0.3)],
                        fill=255, width=8)
        layer = Image.new("RGBA", img.size, col + (0,))
        layer.putalpha(core.filter(ImageFilter.GaussianBlur(8)))
        img.alpha_composite(layer)
        solid = Image.new("RGBA", img.size, (shade(col, 1.15) if kind != "ice" else (255, 255, 255)) + (0,))
        solid.putalpha(core)
        img.alpha_composite(solid)
        if kind in ("glass", "ice", "star"):
            ImageDraw.Draw(img).arc([s * 0.1, s * sq * 0.08, s * 0.9, s * sq * 0.9], 200, 260,
                                    fill=(255, 255, 255, 180), width=5)
    return img.resize((size, int(img.height * size / s)), Image.LANCZOS)


def chip_atlas(style):
    out = Image.new("RGBA", (512, 64), (0, 0, 0, 0))
    for i in range(5):
        c = chip(style, i, 60)
        out.alpha_composite(c, (i * 64 + 2, 64 - c.height - 2))
    return out


# The table ----------------------------------------------------------------------
# One corner of the oval (the top left), drawn on a 1024 by 512 table: a shadow
# outside the rail, the padded rail in grey to be tinted, and a soft darkening
# of the felt inside it.

TABLE_W, TABLE_H = 1024, 512
OUTER = (500, 244)
INNER = (452, 200)


def pebbles(shape, cell, seed):
    """Leather's pebbled grain: a field of small rounded bumps."""
    from scipy.spatial import cKDTree
    rng = np.random.default_rng(seed)
    h, w = shape
    count = int(h * w / (cell * cell))
    points = rng.random((count, 2)) * [h, w]
    ys, xs = np.mgrid[0:h, 0:w]
    d, _ = cKDTree(points).query(np.dstack([ys, xs]).reshape(-1, 2) + 0.5)
    return 1 - np.clip(d.reshape(h, w) / (cell * 0.75), 0, 1) ** 2


def rail_corner():
    """The padded leather rail, one corner of the oval. Returns the leather (tinted by
    the deck), its shine (added on top, so dark leather still catches the light) and
    the stitching (tinted its own colour)."""
    w, h = TABLE_W, TABLE_H
    ys, xs = np.mgrid[0:h // 2, 0:w // 2].astype(float) + 0.5
    cx, cy = w / 2, h / 2

    def dist(rx, ry):
        return np.sqrt(((xs - cx) / rx) ** 2 + ((ys - cy) / ry) ** 2)

    outer, inner = dist(*OUTER), dist(*INNER)
    mx, my = (OUTER[0] + INNER[0]) / 2, (OUTER[1] + INNER[1]) / 2
    mid = dist(mx, my)
    on_rail = np.clip((1 - outer) * 120, 0, 1) * np.clip((inner - 1) * 120, 0, 1)
    u = np.clip((mid - 1) * 2 / ((OUTER[0] - INNER[0]) / OUTER[0]), -1, 1)

    pebble = pebbles((h // 2, w // 2), 2.8, 7)
    crease = shading.fbm((h // 2, w // 2), 9, scales=(40, 18), weights=(0.6, 0.4))
    crease = np.clip(1 - np.abs(crease - 0.5) * 14, 0, 1) * 0.5
    roll = np.sqrt(1 - u * u) ** 0.8 * 0.55
    lip = np.clip(1 - np.abs(u + 0.86) * 9, 0, 1) * 0.06

    # Stitching a little in from each edge: dashes spaced evenly along the oval,
    # with a gap where the mirrored corners meet so the seams line up.
    phi = np.arctan2(np.abs(ys - cy) / my, np.abs(xs - cx) / mx)
    grid = np.linspace(0, math.pi / 2, 2000)
    step = np.sqrt((mx * np.sin(grid)) ** 2 + (my * np.cos(grid)) ** 2) * (grid[1] - grid[0])
    arc = np.concatenate([[0], np.cumsum(step[:-1])])
    length = np.interp(phi, grid, arc)
    dashes = round(arc[-1] / 9)
    frac = (length / (arc[-1] / dashes)) % 1
    dash = np.clip(1 - np.abs(frac - 0.5) / 0.28, 0, 1) ** 0.6
    thread = 0
    groove = 0
    for at in (-0.6, 0.62):
        band = np.clip(1 - np.abs(u - at) * 9, 0, 1)
        thread = np.maximum(thread, band * dash)
        groove = np.maximum(groove, np.clip(1 - np.abs(u - at) * 6, 0, 1))

    height = roll - lip + pebble * 0.008 - crease * 0.01 - groove * 0.03 + thread * 0.03
    # Lit from straight above: the corner is mirrored into the other three,
    # so the light has to look the same from every side.
    n = shading.normals(height, 22)
    diffuse = np.clip(n[..., 2], 0, 1) ** 2.2
    tone = (0.22 + diffuse * 0.85) * 235 * (0.93 + pebble * 0.08 - crease * 0.25) * (1 - groove * 0.25)
    tone = np.clip(tone * (1 - np.clip(np.abs(u) - 0.88, 0, 1) * 4), 0, 255)
    shadow = np.clip(1 - (outer - 1) * 14, 0, 1) * (outer > 1) * 0.55
    vignette = np.clip((inner - 0.55) / 0.45, 0, 1) ** 2.2 * (inner < 1) * 0.42
    alpha = np.maximum(on_rail, np.maximum(shadow, vignette))
    rgb = np.where(on_rail[..., None] > 0.5, np.dstack([tone] * 3), 0)
    leather = Image.fromarray(np.dstack([rgb, alpha * 255]).astype(np.uint8), "RGBA")

    sheen = np.clip(n[..., 2], 0, 1) ** 40 * 0.55 + np.clip(n[..., 2], 0, 1) ** 8 * pebble * 0.12
    sheen = np.clip(sheen * on_rail * (1 - thread) * (1 - np.clip(np.abs(u) - 0.8, 0, 1) * 5), 0, 1)
    shine = Image.fromarray(np.dstack([np.full(sheen.shape + (3,), 255.0), sheen * 255]).astype(np.uint8), "RGBA")

    lit_thread = np.clip(0.75 + (n[..., 0] * -0.2 + n[..., 1] * -0.2), 0, 1) * 255
    stitch = Image.fromarray(np.dstack([np.dstack([lit_thread] * 3), thread * on_rail * 255]).astype(np.uint8), "RGBA")
    return leather, shine, stitch


def rail_material(deck):
    """The rail in the deck's own material, coloured rather than tinted: buttoned plum
    leather (Lounge) or violet lacquer with a silver inlay and a scatter of stars
    (Celestial). Same outline and shadow as
    the leather."""
    w, h = TABLE_W, TABLE_H
    ys, xs = np.mgrid[0:h // 2, 0:w // 2].astype(float) + 0.5
    cx, cy = w / 2, h / 2

    def dist(rx, ry):
        return np.sqrt(((xs - cx) / rx) ** 2 + ((ys - cy) / ry) ** 2)

    outer, inner = dist(*OUTER), dist(*INNER)
    mx, my = (OUTER[0] + INNER[0]) / 2, (OUTER[1] + INNER[1]) / 2
    mid = dist(mx, my)
    on_rail = np.clip((1 - outer) * 120, 0, 1) * np.clip((inner - 1) * 120, 0, 1)
    u = np.clip((mid - 1) * 2 / ((OUTER[0] - INNER[0]) / OUTER[0]), -1, 1)
    phi = np.arctan2(np.abs(ys - cy) / my, np.abs(xs - cx) / mx)
    grid = np.linspace(0, math.pi / 2, 2000)
    step = np.sqrt((mx * np.sin(grid)) ** 2 + (my * np.cos(grid)) ** 2) * (grid[1] - grid[0])
    arc = np.concatenate([[0], np.cumsum(step[:-1])])
    along = np.interp(phi, grid, arc)
    across = u * 23
    roll = np.sqrt(1 - u * u) ** 0.8 * 0.55
    rng = np.random.default_rng(5)

    if deck == "mali":
        count = round(arc[-1] / 34)
        spacing = arc[-1] / count
        da = (((along / spacing) - 0.25) % 1 - 0.5) * spacing
        db = (((along / spacing) - 0.75) % 1 - 0.5) * spacing
        d = np.minimum(np.hypot(da, across + 7.5), np.hypot(db, across - 7.5))
        dimple = np.clip(1 - d / 13, 0, 1) ** 1.4
        height = roll - dimple * 0.16
        n = shading.normals(height, 22)
        lit = np.clip(n[..., 2] * 0.8 - n[..., 0] * 0.25 - n[..., 1] * 0.35, 0, 1)
        light = (0.2 + lit ** 2 * 0.95) * (1 - dimple * 0.45)
        base = np.array([74, 32, 78], float) * (0.94 + pebbles((h // 2, w // 2), 2.8, 7) * 0.08)[..., None]
        tone = base * light[..., None] * 1.25
        button = np.clip(1 - d / 3.0, 0, 1)
        tone = tone * (1 - button[..., None]) + np.array([30, 12, 34], float) * button[..., None]
        tone += np.array([255, 230, 255], float) * (np.clip(1 - np.hypot(da + 0.7, across + 8.2) / 0.9, 0, 1)
                                                  + np.clip(1 - np.hypot(db + 0.7, across - 6.8) / 0.9, 0, 1))[..., None] * 0.5
    else:
        height = roll
        n = shading.normals(height, 22)
        light = 0.3 + np.clip(n[..., 2], 0, 1) ** 2.2 * 0.85
        tone = np.array([56, 46, 116], float)[None, None] * light[..., None] * 1.2
        inlay = np.maximum(np.clip(1 - np.abs(u + 0.55) * 30, 0, 1), np.clip(1 - np.abs(u - 0.55) * 30, 0, 1))
        tone = tone * (1 - inlay[..., None]) + np.array([214, 220, 236], float) * (light * inlay)[..., None]
        stars = (rng.random(u.shape) > 0.994) * rng.random(u.shape)
        stars = gaussian_filter(stars, 0.6) * 3
        tone = tone + 255 * np.clip(stars, 0, 1)[..., None] * (np.abs(u) < 0.48)[..., None]
        tone += 255 * (np.clip(n[..., 2], 0, 1) ** 50 * 0.35)[..., None]
    tone = np.clip(tone * (1 - np.clip(np.abs(u) - 0.88, 0, 1) * 4)[..., None], 0, 255)
    shadow = np.clip(1 - (outer - 1) * 14, 0, 1) * (outer > 1) * 0.55
    vignette = np.clip((inner - 0.55) / 0.45, 0, 1) ** 2.2 * (inner < 1) * 0.42
    alpha = np.maximum(on_rail, np.maximum(shadow, vignette))
    rgb = np.where(on_rail[..., None] > 0.5, tone, 0)
    return Image.fromarray(np.dstack([rgb, alpha * 255]).astype(np.uint8), "RGBA")


def rail_classic():
    """Card Room: the leather rail, coloured, with a polished cherry racetrack inside it
    and a brass strip where the wood meets the felt."""
    w, h = TABLE_W, TABLE_H
    ys, xs = np.mgrid[0:h // 2, 0:w // 2].astype(float) + 0.5
    x, y = np.abs(xs - w / 2), np.abs(ys - h / 2)
    leather, _, _ = rail_corner()
    hide = np.array(leather, float)
    outer = np.sqrt((x / OUTER[0]) ** 2 + (y / OUTER[1]) ** 2)
    on_rail = np.clip((1 - outer) * 120, 0, 1) * np.clip((np.sqrt((x / INNER[0]) ** 2 + (y / INNER[1]) ** 2) - 1) * 120, 0, 1)

    lo, hi = np.full(x.shape, -40.0), np.full(x.shape, 120.0)
    for _ in range(32):
        mid = (lo + hi) / 2
        inside = (x / (INNER[0] - mid)) ** 2 + (y / (INNER[1] - mid)) ** 2 < 1
        lo, hi = np.where(inside, mid, lo), np.where(inside, hi, mid)
    depth = (lo + hi) / 2
    width, brass = 19.0, 2.6
    t = np.clip(depth / width, 0, 1)
    on_wood = np.clip((depth + 1.5) * 2, 0, 1) * np.clip((width - depth) * 2, 0, 1)

    mx, my = INNER[0] - width / 2, INNER[1] - width / 2
    phi = np.arctan2(y / my, x / mx)
    grid = np.linspace(0, math.pi / 2, 2000)
    step = np.sqrt((mx * np.sin(grid)) ** 2 + (my * np.cos(grid)) ** 2) * (grid[1] - grid[0])
    arc = np.concatenate([[0], np.cumsum(step[:-1])])
    along = np.interp(phi, grid, arc)
    boards = 3
    board = np.minimum((along / arc[-1] * boards).astype(int), boards - 1)
    joint = np.abs(((along / arc[-1] * boards) + 0.5) % 1 - 0.5) * arc[-1] / boards

    rng = np.random.default_rng(31)
    lines = np.linspace(0, 2000, 8000)
    profile = gaussian_filter(rng.standard_normal(lines.size), 2.2)
    profile = profile / profile.std()
    streak = gaussian_filter(rng.standard_normal(lines.size), 14)
    streak = streak / streak.std()
    wobble = np.zeros(x.shape)
    for f, a in ((0.004, 6.0), (0.013, 2.0), (0.05, 0.4)):
        wobble += np.sin(along * f * math.tau + board * 2.1 + f * 900) * a
    v = (depth + wobble + board * 137.0 + 300) * 4
    grain = np.interp(v, np.arange(lines.size), profile)
    band = np.interp(v, np.arange(lines.size), streak)
    dark = np.clip(grain * 0.5 + 0.25, 0, 1) ** 1.3
    base = np.array([112, 44, 24], float) * (1 + band[..., None] * 0.1)
    tone = base * (1 - dark[..., None] * 0.55)
    pores = (rng.random(x.shape) > 0.985) * 0.25
    tone *= (1 - pores)[..., None]

    rise = np.sin(np.clip(t, 0, 1) * math.pi) ** 0.35
    light = 0.62 + rise * 0.38
    tone = tone * light[..., None]
    gloss = np.exp(-((t - 0.4) / 0.06) ** 2) * 0.42 + np.exp(-((t - 0.42) / 0.22) ** 2) * 0.07
    tone += np.array([255, 232, 214], float) * gloss[..., None] * (0.9 + band * 0.08)[..., None]
    tone *= (1 - np.clip(1 - depth / 5, 0, 1) ** 1.6 * 0.5)[..., None]
    seam = np.clip(1 - joint / 0.9, 0, 1)
    tone *= (1 - seam * 0.55)[..., None]

    strip = np.clip((depth - (width - brass)) * 3, 0, 1) * on_wood
    shine = np.exp(-(((depth - (width - brass / 2)) / (brass / 2)) ** 2))
    metal = np.array([150, 112, 52], float) + np.array([105, 95, 70], float) * shine[..., None]
    tone = tone * (1 - strip[..., None]) + metal * strip[..., None]

    rail_rgb = hide[..., :3] * np.array([150, 92, 52], float) / 255
    rgb = np.where(on_rail[..., None] > 0.5, rail_rgb, tone)
    felt_edge = np.sqrt((x / (INNER[0] - width)) ** 2 + (y / (INNER[1] - width)) ** 2)
    vignette = np.clip((felt_edge - 0.55) / 0.45, 0, 1) ** 2.2 * 0.34 + np.clip(1 - (depth - width) / 6, 0, 1) ** 2 * 0.45
    vignette *= depth > width
    shadow = hide[..., 3] / 255 * (outer > 1)
    alpha = np.maximum(np.maximum(on_rail, on_wood), np.maximum(shadow, vignette))
    rgb = np.where((on_rail + on_wood)[..., None] > 0.5, rgb, 0)
    return Image.fromarray(np.dstack([np.clip(rgb, 0, 255), alpha * 255]).astype(np.uint8), "RGBA")


def star_stud():
    """Celestial's stud: a small four-pointed silver star."""
    s = 32 * SS
    ys, xs = np.mgrid[0:s, 0:s].astype(float) + 0.5
    x, y = xs / s * 2 - 1, ys / s * 2 - 1
    r, th = np.hypot(x, y), np.arctan2(y, x)
    reach = 0.3 + 0.62 * np.abs(np.cos(2 * th)) ** 8
    a = np.clip((reach - r) * 24, 0, 1)
    tone = np.clip(200 + 55 * np.clip(1 - r / 0.4, 0, 1), 0, 255)
    img = Image.fromarray(np.dstack([tone, tone, tone, a * 255]).astype(np.uint8), "RGBA")
    return img.resize((32, 32), Image.LANCZOS)


def trim_corner():
    """The gold line just inside the rail and the faint oval round the middle of the felt."""
    w, h = TABLE_W, TABLE_H
    ys, xs = np.mgrid[0:h // 2, 0:w // 2].astype(float) + 0.5
    cx, cy = w / 2, h / 2
    edge = np.sqrt(((xs - cx) / (INNER[0] - 6)) ** 2 + ((ys - cy) / (INNER[1] - 6)) ** 2)
    oval = np.sqrt(((xs - cx) / (INNER[0] * 0.6)) ** 2 + ((ys - cy) / (INNER[1] * 0.56)) ** 2)
    line = np.clip(1 - np.abs(edge - 1) * INNER[1] / 1.4, 0, 1) * 0.6
    ring = np.clip(1 - np.abs(oval - 1) * INNER[1] * 0.56 / 1.2, 0, 1) * 0.26
    alpha = np.maximum(line, ring)
    return Image.fromarray(np.dstack([np.full(alpha.shape + (3,), 255.0), alpha * 255]).astype(np.uint8), "RGBA")


SHADOW_GROW = 1.12


def shadow_corner():
    """A soft shadow under the table, drawn 12% bigger than the table so it spills past the rail.
    It stops under the rail, so it never darkens the felt."""
    w, h = TABLE_W, TABLE_H
    ys, xs = np.mgrid[0:h // 2, 0:w // 2].astype(float) + 0.5
    cx, cy = w / 2, h / 2
    d = np.sqrt(((xs - cx) / (OUTER[0] / SHADOW_GROW)) ** 2 + ((ys - cy) / (OUTER[1] / SHADOW_GROW)) ** 2)
    alpha = np.clip((1.09 - d) / 0.12, 0, 1) ** 1.6 * 0.7 * np.clip((d - 0.9) / 0.03, 0, 1)
    return Image.fromarray(np.dstack([np.zeros(alpha.shape + (3,)), alpha * 255]).astype(np.uint8), "RGBA")


def surround_corner():
    w, h = TABLE_W, TABLE_H
    ys, xs = np.mgrid[0:h // 2, 0:w // 2].astype(float) + 0.5
    d = np.sqrt(((xs - w / 2) / (OUTER[0] - 2)) ** 2 + ((ys - h / 2) / (OUTER[1] - 2)) ** 2)
    alpha = np.clip((d - 1) * 200, 0, 1)
    rgb = np.full(alpha.shape + (3,), 255.0)
    return Image.fromarray(np.dstack([rgb, alpha * 255]).astype(np.uint8), "RGBA")


def stud():
    """A domed metal stud with a bright catch-light and a dark rim, tinted by the deck."""
    s = 32 * SS
    m = Image.new("L", (s, s), 0)
    ImageDraw.Draw(m).ellipse([3 * SS, 3 * SS, 29 * SS, 29 * SS], fill=255)
    a = np.array(m, float) / 255
    ys, xs = np.mgrid[0:s, 0:s].astype(float)
    r = np.sqrt((xs - s / 2) ** 2 + (ys - s / 2) ** 2) / (13 * SS)
    dome = np.sqrt(np.clip(1 - r * r, 0, 1))
    n = shading.normals(dome, 6)
    light = np.clip((n * np.array([0, 0, 1.0])).sum(2), 0, 1)
    spot = np.clip(1 - np.sqrt((xs - s * 0.4) ** 2 + (ys - s * 0.38) ** 2) / (4 * SS), 0, 1) ** 1.5
    tone = np.clip(70 + light ** 3 * 150 + spot * 255 - np.clip(r - 0.8, 0, 1) * 300, 0, 255)
    img = Image.fromarray(np.dstack([tone, tone, tone, a * 255]).astype(np.uint8), "RGBA")
    return img.resize((32, 32), Image.LANCZOS)


def button(size=64, radius=12):
    """A button face to tint: lighter at the top, a bright inner rim along the top
    edge and a darker lip along the bottom."""
    s = size * SS
    m = Image.new("L", (s, s), 0)
    ImageDraw.Draw(m).rounded_rectangle([0, 0, s - 1, s - 1], radius=radius * SS, fill=255)
    ys = np.linspace(0, 1, s)[:, None]
    tone = np.broadcast_to(255 - ys * 70, (s, s)).copy()
    inner = np.array(m.filter(ImageFilter.MinFilter(2 * SS + 1)), float) / 255
    rim = np.clip(1 - np.abs(ys - 0.07) / 0.035, 0, 1) * inner * 40
    lip = np.clip((ys - 0.86) / 0.1, 0, 1) * 55
    tone = np.clip(tone + rim - lip, 0, 255)
    img = Image.fromarray(np.dstack([tone, tone, tone, np.array(m, float)]).astype(np.uint8), "RGBA")
    return img.resize((size, size), Image.LANCZOS)


def button_shadow(size=64, inset=8, blur=4):
    """A soft rounded shadow, drawn inside a margin so it can be cut into nine."""
    s = size * SS
    m = Image.new("L", (s, s), 0)
    ImageDraw.Draw(m).rounded_rectangle([inset * SS, inset * SS, s - inset * SS, s - inset * SS], radius=10 * SS,
                                        fill=255)
    m = m.filter(ImageFilter.GaussianBlur(blur * SS)).resize((size, size), Image.LANCZOS)
    return white(m)


def coach_bulb(size=32):
    """The coach's mark on a nameplate: a light bulb, glass and base drawn apart so each deck can tint the glass."""
    s = size * SS
    glass = Image.new("L", (s, s), 0)
    d = ImageDraw.Draw(glass)
    d.ellipse([s * 0.2, s * 0.06, s * 0.8, s * 0.62], fill=255)
    d.polygon([(s * 0.33, s * 0.5), (s * 0.67, s * 0.5), (s * 0.61, s * 0.7), (s * 0.39, s * 0.7)], fill=255)
    base = Image.new("L", (s, s), 0)
    d = ImageDraw.Draw(base)
    for i in range(3):
        y = s * (0.72 + i * 0.075)
        w = 0.21 if i < 2 else 0.14
        d.rounded_rectangle([s * (0.5 - w), y, s * (0.5 + w), y + s * 0.055], radius=s * 0.025, fill=255)
    glass_lit = lit_white(glass, strength=6, gloss=0.7, scale=0.05)
    hd = ImageDraw.Draw(glass_lit)
    hd.ellipse([s * 0.3, s * 0.15, s * 0.45, s * 0.33], fill=(255, 255, 255, 255))
    glass_lit.putalpha(glass)
    base_lit = lit_white(base, strength=5, gloss=0.5, scale=0.05)
    base_lit.putalpha(base)
    return glass_lit.resize((size, size), Image.LANCZOS), base_lit.resize((size, size), Image.LANCZOS)


def tick(size=32):
    s = size * SS
    m = Image.new("L", (s, s), 0)
    ImageDraw.Draw(m).line([(s * 0.16, s * 0.52), (s * 0.4, s * 0.76), (s * 0.86, s * 0.24)], fill=255,
                           width=int(s * 0.15), joint="curve")
    for x, y in ((0.16, 0.52), (0.86, 0.24)):
        r = s * 0.075
        ImageDraw.Draw(m).ellipse([x * s - r, y * s - r, x * s + r, y * s + r], fill=255)
    return white(m.resize((size, size), Image.LANCZOS))


def arrow_up(size=32):
    s = size * SS
    m = Image.new("L", (s, s), 0)
    d = ImageDraw.Draw(m)
    d.polygon([(s * 0.5, s * 0.12), (s * 0.84, s * 0.5), (s * 0.62, s * 0.5), (s * 0.62, s * 0.86),
               (s * 0.38, s * 0.86), (s * 0.38, s * 0.5), (s * 0.16, s * 0.5)], fill=255)
    return white(m.resize((size, size), Image.LANCZOS))


def export(out):
    out.mkdir(parents=True, exist_ok=True)
    face().save(out / "face.tga")
    full, glows = card_layers()
    atlases, glow = card_atlases(full, glows)
    for name, atlas in zip("ab", atlases):
        atlas.save(out / f"layers-{name}.tga")
    glow.save(out / "glow.tga")
    card_shadow().save(out / "card-shadow.tga")
    card_halo().save(out / "card-halo.tga")
    card_rim().save(out / "card-rim.tga")
    card_frame().save(out / "card-frame.tga")
    import card_backs
    for deck, draw in card_backs.BACKS.items():
        draw().save(out / f"back-{deck}.tga")
    for deck in CHIPS:
        chip_atlas(deck).save(out / f"chips-{deck}.tga")
    leather, shine, stitch = rail_corner()
    leather.save(out / "rail.tga")
    shine.save(out / "rail-shine.tga")
    stitch.save(out / "rail-stitch.tga")
    for deck in ("mali", "frost"):
        rail_material(deck).save(out / f"rail-{deck}.tga")
    rail_classic().save(out / "rail-classic.tga")
    star_stud().save(out / "stud-star.tga")
    trim_corner().save(out / "trim.tga")
    shadow_corner().save(out / "shadow.tga")
    surround_corner().save(out / "surround.tga")
    stud().save(out / "stud.tga")
    glass, base = coach_bulb()
    glass.save(out / "bulb.tga")
    base.save(out / "bulb-base.tga")
    tick().save(out / "tick.tga")
    arrow_up().save(out / "arrow-up.tga")
    rounded().save(out / "round.tga")
    rounded(edge=2).save(out / "round-edge.tga")
    rounded(edge=5).save(out / "round-glow.tga")
    dot().save(out / "dot.tga")
    knob().save(out / "knob.tga")
    button().save(out / "button.tga")
    button_shadow().save(out / "button-shadow.tga")


def preview(out, path):
    """Each deck's face parts tinted the way the game tints them, for a quick look."""
    from make_cards_preview import render
    render(out, path)


if __name__ == "__main__":
    folder = Path(sys.argv[1] if len(sys.argv) > 1 else "out")
    export(folder)
    if "--preview" in sys.argv:
        preview(folder, folder / "cards-preview.png")
