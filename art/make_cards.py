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

import kablammo_paint as kp

HERE = Path(__file__).parent
SERIF = str(HERE / "fonts" / "CrimsonPro-Bold.ttf")
CW, CH = 128, 180
SS = 4
GLYPHS = ["A", "2", "3", "4", "5", "6", "7", "8", "9", "10", "J", "Q", "K", "O", "E", "R"]
SUITS = ["club", "diamond", "heart", "spade"]

DECKS = {
    "classic": dict(back=(150, 26, 36), back2=(236, 222, 190), emblem="cap", glow=None),
    "mali": dict(back=(30, 16, 48), back2=(170, 90, 230), emblem="shard", glow=(200, 90, 240)),
    "tavern": dict(back=(84, 52, 30), back2=(206, 160, 70), emblem="coin", glow=None),
    "fel": dict(back=(14, 26, 12), back2=(120, 230, 60), emblem="flame", glow=(120, 240, 60)),
    "frost": dict(back=(26, 64, 110), back2=(200, 230, 250), emblem="flake", glow=None),
}
CHIPS = {
    "classic": dict(kind="clay", colors=[(236, 232, 220), (186, 40, 40), (40, 140, 70), (30, 30, 34), (110, 60, 150)],
                    spot=(246, 242, 232)),
    "mali": dict(kind="glass", colors=[(190, 170, 230), (230, 90, 190), (120, 80, 220), (70, 40, 120), (240, 200, 255)],
                 spot=(255, 220, 250)),
    "tavern": dict(kind="coin", colors=[(184, 110, 60), (196, 200, 206), (230, 180, 60), (200, 150, 90),
                                        (240, 210, 120)], spot=(255, 240, 200)),
    "fel": dict(kind="obsidian", colors=[(200, 230, 180), (240, 220, 80), (120, 236, 70), (60, 200, 120),
                                         (190, 90, 240)], spot=(220, 255, 200)),
    "frost": dict(kind="ice", colors=[(240, 246, 252), (160, 210, 240), (90, 200, 210), (60, 110, 200),
                                      (150, 120, 220)], spot=(255, 255, 255)),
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
    out = kp.lit(albedo, height, strength, (0.78, 0.78, 0.8), (0.32, 0.31, 0.29), spec=gloss, power=20)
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
    noise = kp.fbm((CH * s, CW * s), 3, scales=(40, 10, 2), weights=(0.5, 0.3, 0.2))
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


def suit_mask(suit, size):
    s = size * 4
    m = Image.new("L", (s, s), 0)
    d = ImageDraw.Draw(m)
    c = s / 2
    if suit == "heart":
        r = s * 0.25
        d.ellipse([c - 2 * r + s * 0.02, s * 0.12, c + s * 0.02, s * 0.12 + 2 * r], fill=255)
        d.ellipse([c - s * 0.02, s * 0.12, c + 2 * r - s * 0.02, s * 0.12 + 2 * r], fill=255)
        d.polygon([(c - 2 * r * 0.97 + s * 0.02, s * 0.12 + r * 1.25), (c + 2 * r * 0.97 - s * 0.02, s * 0.12 + r * 1.25),
                   (c, s * 0.92)], fill=255)
    elif suit == "diamond":
        pts = []
        for k in range(64):
            t = k / 64 * math.tau
            x, y = math.sin(t), -math.cos(t)
            pts.append((c + np.sign(x) * abs(x) ** 1.3 * s * 0.37, c + np.sign(y) * abs(y) ** 1.3 * s * 0.47))
        d.polygon(pts, fill=255)
    elif suit == "club":
        r = s * 0.17
        for cx, cy in ((c, s * 0.27), (c - s * 0.2, s * 0.53), (c + s * 0.2, s * 0.53)):
            d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=255)
        d.polygon([(c - s * 0.08, s * 0.45), (c + s * 0.08, s * 0.45), (c, s * 0.62)], fill=255)
        d.polygon([(c - s * 0.04, s * 0.58), (c + s * 0.04, s * 0.58), (c + s * 0.16, s * 0.92), (c - s * 0.16, s * 0.92)],
                  fill=255)
    else:
        r = s * 0.22
        d.ellipse([c - 2 * r + s * 0.03, s * 0.36, c + s * 0.03, s * 0.36 + 2 * r], fill=255)
        d.ellipse([c - s * 0.03, s * 0.36, c + 2 * r - s * 0.03, s * 0.36 + 2 * r], fill=255)
        d.polygon([(c - 2 * r * 0.97 + s * 0.03, s * 0.36 + r * 0.75), (c + 2 * r * 0.97 - s * 0.03, s * 0.36 + r * 0.75),
                   (c, s * 0.06)], fill=255)
        d.polygon([(c - s * 0.04, s * 0.62), (c + s * 0.04, s * 0.62), (c + s * 0.16, s * 0.94), (c - s * 0.16, s * 0.94)],
                  fill=255)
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


# Picture cards: the top half of each panel in three tintable layers ---------------
# 1: trim metal (crowns, sceptre), 2: the suit colour (jewels, plume), 3: steel and pearl.

M, C_, S_ = (255, 0, 0), (0, 255, 0), (0, 0, 255)


def court_layers(kind, size=128):
    w, h = 128 * SS, 128 * SS
    img = Image.new("RGB", (w, h), (0, 0, 0))
    alpha = Image.new("L", (w, h), 0)
    d, da = ImageDraw.Draw(img), ImageDraw.Draw(alpha)

    def poly(points, col):
        d.polygon(points, fill=col)
        da.polygon(points, fill=255)

    def line(points, col, width):
        d.line(points, fill=col, width=int(width))
        da.line(points, fill=255, width=int(width))

    def ellipse(box, col):
        d.ellipse(box, fill=col)
        da.ellipse(box, fill=255)

    def rect(box, col):
        d.rectangle(box, fill=col)
        da.rectangle(box, fill=255)

    c = w / 2
    if kind == "K":
        line([(w * 0.16, h * 0.96), (w * 0.84, h * 0.22)], S_, w * 0.05)
        line([(w * 0.26, h * 0.66), (w * 0.44, h * 0.86)], M, w * 0.05)
        poly([(w * 0.84, h * 0.22), (w * 0.93, h * 0.08), (w * 0.77, h * 0.17)], S_)
        base_y = h * 0.8
        poly([(c - w * 0.3, base_y), (c - w * 0.32, h * 0.42), (c - w * 0.18, h * 0.6), (c - w * 0.1, h * 0.3),
              (c, h * 0.52), (c + w * 0.1, h * 0.3), (c + w * 0.18, h * 0.6), (c + w * 0.32, h * 0.42),
              (c + w * 0.3, base_y)], M)
        rect([c - w * 0.3, base_y - h * 0.09, c + w * 0.3, base_y], shade(M, 0.78))
        for x, y in ((c - w * 0.32, h * 0.42), (c - w * 0.1, h * 0.3), (c + w * 0.1, h * 0.3), (c + w * 0.32, h * 0.42)):
            ellipse([x - w * 0.04, y - w * 0.04, x + w * 0.04, y + w * 0.04], C_)
        ellipse([c - w * 0.05, base_y - h * 0.08, c + w * 0.05, base_y - h * 0.01], C_)
    elif kind == "Q":
        line([(w * 0.86, h * 0.96), (w * 0.74, h * 0.18)], M, w * 0.035)
        ellipse([w * 0.67, h * 0.04, w * 0.83, h * 0.2], C_)
        for k in range(3):
            line([(w * 0.86 - w * 0.03, h * (0.42 + k * 0.15)), (w * 0.86 + w * 0.02, h * (0.42 + k * 0.15) - h * 0.03)],
                 M, w * 0.016)
        base_y = h * 0.86
        points = []
        for k in range(7):
            x = c - w * 0.3 + k * w * 0.1
            tall = (1 - abs(k - 3) / 3.5) * h * 0.4 + h * 0.1
            points += [(x, base_y - h * 0.08 - tall), (x + w * 0.05, base_y - h * 0.08 - tall * 0.45)]
        poly([(c - w * 0.3, base_y), (c - w * 0.3, base_y - h * 0.08)] + points[:-1]
             + [(c + w * 0.3, base_y - h * 0.08), (c + w * 0.3, base_y)], M)
        rect([c - w * 0.3, base_y - h * 0.06, c + w * 0.3, base_y - h * 0.02], shade(M, 0.75))
        for k in range(7):
            x = c - w * 0.3 + k * w * 0.1
            tall = (1 - abs(k - 3) / 3.5) * h * 0.4 + h * 0.1
            r = w * (0.035 if k == 3 else 0.024)
            ellipse([x - r, base_y - h * 0.08 - tall - r, x + r, base_y - h * 0.08 - tall + r], S_)
        ellipse([c - w * 0.07, base_y - h * 0.27, c + w * 0.07, base_y - h * 0.12], C_)
    else:
        for sx in (1, -1):
            x0, x1 = c - sx * w * 0.36, c + sx * w * 0.1
            line([(x0, h * 0.96), (x1, h * 0.42)], S_, w * 0.028)
            gx, gy = x0 + (x1 - x0) * 0.18, h * 0.96 + (h * 0.42 - h * 0.96) * 0.18
            line([(gx - w * 0.045, gy - h * 0.022), (gx + w * 0.045, gy + h * 0.022)], M, w * 0.024)
        top, base_y = h * 0.36, h * 0.88
        poly([(c - w * 0.22, base_y), (c - w * 0.24, h * 0.58), (c - w * 0.16, top + h * 0.06), (c, top),
              (c + w * 0.16, top + h * 0.06), (c + w * 0.24, h * 0.58), (c + w * 0.22, base_y)], S_)
        line([(c, top + 4 * SS), (c, base_y - 4 * SS)], shade(S_, 0.5), w * 0.02)
        for k in range(4):
            y = h * (0.6 + k * 0.055)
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
    a = np.array(img, float)
    al = np.array(alpha, float) / 255
    inside = distance_transform_edt(al > 0.5)
    height = gaussian_filter(np.clip(inside / (6 * SS * 0.6), 0, 1), SS)
    n = kp.normals(height, 8)
    diffuse = np.clip((n * kp.LIGHT).sum(2), 0, 1)
    half = kp.LIGHT + np.array([0, 0, 1.0])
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


def jester_layers(size=128):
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
        out.append(lit_white(m.resize((size, size), Image.LANCZOS), strength=8, gloss=0.4, scale=0.04))
    return out


# Backs ---------------------------------------------------------------------------

def back(deck):
    st = DECKS[deck]
    s = SS
    W, H = CW * s, CH * s
    noise = kp.fbm((H, W), 5, scales=(30, 8), weights=(0.6, 0.4))
    base = np.broadcast_to(np.array(st["back"], float), (H, W, 3)) * (0.92 + noise * 0.08)[..., None]
    card = Image.fromarray(base.astype(np.uint8)).convert("RGBA")
    card.putalpha(card_mask(s))
    d = ImageDraw.Draw(card)
    step = 12 * s
    for i in range(-H // step, W // step + H // step + 2):
        d.line([(i * step, 0), (i * step + H, H)], fill=st["back2"] + (55,), width=s)
        d.line([(i * step, H), (i * step + H, 0)], fill=st["back2"] + (55,), width=s)
    d.rounded_rectangle([7 * s, 7 * s, W - 8 * s, H - 8 * s], radius=7 * s, outline=st["back2"], width=int(1.6 * s))
    d.rounded_rectangle([11 * s, 11 * s, W - 12 * s, H - 12 * s], radius=5 * s, outline=st["back2"] + (120,), width=s)
    cx, cy, r = W / 2, H / 2, 38 * s
    d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=st["back"], outline=st["back2"], width=int(1.8 * s))
    mark = Image.new("L", (W, H), 0)
    md = ImageDraw.Draw(mark)
    e, k = st["emblem"], s * 0.32
    if e == "cap":
        for tip in ((cx - 95 * k, cy - 70 * k), (cx + 5 * k, cy - 95 * k), (cx + 95 * k, cy - 60 * k)):
            md.polygon([(cx - 70 * k, cy + 40 * k), (cx + 70 * k, cy + 40 * k), tip], fill=255)
        md.rectangle([cx - 75 * k, cy + 35 * k, cx + 75 * k, cy + 60 * k], fill=255)
    elif e == "shard":
        md.polygon([(cx, cy - 100 * k), (cx + 46 * k, cy - 20 * k), (cx + 28 * k, cy + 90 * k), (cx - 28 * k, cy + 90 * k),
                    (cx - 46 * k, cy - 20 * k)], fill=255)
    elif e == "coin":
        md.ellipse([cx - 80 * k, cy - 80 * k, cx + 80 * k, cy + 80 * k], fill=255)
    elif e == "flame":
        for sx, sy, sh in ((0, 0, 1), (-40, 20, 0.7), (40, 20, 0.7)):
            pts = [(cx + sx * k + math.sin(t) * 40 * k * sh * (1 - (t / math.pi) ** 2) ** 0.5,
                    cy + sy * k + 70 * k - (t + math.pi) / math.tau * 180 * k * sh)
                   for t in np.linspace(-math.pi, math.pi, 40)]
            md.polygon(pts, fill=255)
    else:
        for i in range(6):
            a = i / 6 * math.tau
            md.line([(cx, cy), (cx + math.cos(a) * 95 * k, cy + math.sin(a) * 95 * k)], fill=255, width=int(12 * k))
            for f in (0.5, 0.75):
                bx, by = cx + math.cos(a) * 95 * k * f, cy + math.sin(a) * 95 * k * f
                for sgn in (-1, 1):
                    md.line([(bx, by), (bx + math.cos(a + sgn * 0.8) * 26 * k, by + math.sin(a + sgn * 0.8) * 26 * k)],
                            fill=255, width=int(8 * k))
    if st["glow"]:
        g = mark.filter(ImageFilter.GaussianBlur(14 * k)).point(lambda v: int(min(255, v * 1.6)))
        layer = Image.new("RGBA", (W, H), st["glow"] + (0,))
        layer.putalpha(g)
        card.alpha_composite(layer)
    em = lit_white(mark, strength=8, gloss=0.5, scale=0.02)
    tint = Image.new("RGBA", (W, H), st["back2"] + (255,))
    em = ImageChops.multiply(em, tint)
    em.putalpha(mark)
    card.alpha_composite(em)
    if e == "coin":
        d = ImageDraw.Draw(card)
        d.ellipse([cx - 58 * k, cy - 58 * k, cx + 58 * k, cy + 58 * k], outline=shade(st["back2"], 0.7), width=int(6 * k))
        f = ImageFont.truetype(SERIF, int(90 * k))
        tw = d.textlength("G", font=f)
        d.text((cx - tw / 2, cy - 62 * k), "G", font=f, fill=shade(st["back2"], 0.65))
    out = card_canvas()
    out.alpha_composite(card.resize((CW, CH), Image.LANCZOS), CARD_AT)
    return out



# Whole-card layers ----------------------------------------------------------------
# Every card is the face plus a few layers that each cover the whole card, drawn at
# four times size and shrunk once. The game tints each layer, so one set serves every
# deck, and because the layers line up with the card exactly, nothing lands between
# pixels and the hand can be tilted as one piece. Slots, in the order Cards.lua uses:
#   0-35 the number cards, 2 to 10, each in clubs, diamonds, hearts, spades (suit colour)
#   36-39 the aces (suit colour), 40-51 the jacks, queens and kings (suit colour)
#   52 the ace's ring, 53 the picture panel, 54-56 J Q K trim, 57-59 J Q K steel
#   60-63 the joker's cap and bells, 64 the word JOKER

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
    return lit_white(suit_mask(suit, size), strength=6, gloss=0.35)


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


PANEL = (0.2, 0.8, 0.1, 0.9)


def panel_layer():
    canvas = layer()
    x0, x1, y0, y1 = PANEL[0] * LW, PANEL[1] * LW, PANEL[2] * LH, PANEL[3] * LH
    ImageDraw.Draw(canvas).rectangle([x0, y0, x1, y1], fill=(255, 255, 255, 255))
    return canvas


def court_size():
    x0, x1, y0, y1 = PANEL[0] * LW, PANEL[1] * LW, PANEL[2] * LH, PANEL[3] * LH
    return int(min(x1 - x0, (y1 - y0) / 2) * 0.98), (x0 + x1) / 2, (y0 + y1) / 2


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
    x0, x1, y0, y1 = PANEL[0] * LW, PANEL[1] * LW, PANEL[2] * LH, PANEL[3] * LH
    d = ImageDraw.Draw(canvas)
    line = max(1, LW / 70)
    d.rectangle([x0, y0, x1, y1], outline=(255, 255, 255, 255), width=int(line))
    d.rectangle([x0 + 3 * R, (y0 + y1) / 2, x1 - 3 * R, (y0 + y1) / 2 + max(1, LW / 90)], fill=(255, 255, 255, 255))
    court_halves(canvas, layers[0])
    return canvas


def court_steel_layer(layers):
    canvas = layer()
    court_halves(canvas, layers[2])
    return canvas


def joker_layers():
    size = int(0.72 * LW)
    caps = []
    for part in jester_layers(size):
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
    courts = {kind: court_layers(kind, court_size()[0]) for kind in "JQK"}
    for kind in "JQK":
        for suit in SUIT_ORDER:
            full.append(court_suit_layer(kind, suit, courts[kind]))
    full.append(ring_layer())
    full.append(panel_layer())
    for kind in "JQK":
        full.append(court_trim_layer(courts[kind]))
    for kind in "JQK":
        full.append(court_steel_layer(courts[kind]))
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
        base = (28, 18, 40) if kind == "glass" else (24, 26, 22) if kind == "obsidian" else shade(col, 0.95)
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
        if kind in ("glass", "ice"):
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
    crease = kp.fbm((h // 2, w // 2), 9, scales=(40, 18), weights=(0.6, 0.4))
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
    n = kp.normals(height, 22)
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
    n = kp.normals(dome, 6)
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


def dealer_crown(size=64, tilt=18):
    """The dealer's mark: a small gold crown with a ruby, already tilted, for a nameplate corner."""
    s = size * SS
    m = Image.new("L", (s, s), 0)
    d = ImageDraw.Draw(m)
    base, top = s * 0.74, s * 0.3
    d.polygon([(s * 0.14, base), (s * 0.12, top + s * 0.08), (s * 0.32, s * 0.5), (s * 0.5, top - s * 0.06),
               (s * 0.68, s * 0.5), (s * 0.88, top + s * 0.08), (s * 0.86, base)], fill=255)
    d.rounded_rectangle([s * 0.12, base - s * 0.04, s * 0.88, base + s * 0.1], radius=s * 0.03, fill=255)
    for x, y in ((0.12, top + 0.02), (0.5, top - 0.12), (0.88, top + 0.02)):
        r = s * 0.065
        d.ellipse([x * s - r, y * s - r, x * s + r, y * s + r], fill=255)
    body = lit_white(m, strength=7, gloss=0.6, scale=0.05)
    gold = Image.new("RGBA", body.size, (246, 196, 82, 255))
    body = ImageChops.multiply(body, gold)
    body.putalpha(m)
    jd = ImageDraw.Draw(body)
    for x, col, r in ((0.5, (214, 40, 60), 0.075), (0.3, (60, 120, 220), 0.045), (0.7, (60, 120, 220), 0.045)):
        y = base + s * 0.03
        jd.ellipse([x * s - r * s, y - r * s, x * s + r * s, y + r * s], fill=col + (255,))
        jd.ellipse([x * s - r * s * 0.4, y - r * s * 0.6, x * s, y - r * s * 0.1], fill=(255, 255, 255, 150))
    edge = m.filter(ImageFilter.MaxFilter(int(SS * 2) * 2 + 1))
    outline = Image.new("RGBA", body.size, (40, 26, 8, 0))
    outline.putalpha(edge.point(lambda v: int(v * 0.85)))
    outline.alpha_composite(body)
    out = outline.rotate(tilt, resample=Image.BICUBIC)
    return out.resize((size, size), Image.LANCZOS)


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
    for deck in DECKS:
        back(deck).save(out / f"back-{deck}.tga")
        chip_atlas(deck).save(out / f"chips-{deck}.tga")
    leather, shine, stitch = rail_corner()
    leather.save(out / "rail.tga")
    shine.save(out / "rail-shine.tga")
    stitch.save(out / "rail-stitch.tga")
    trim_corner().save(out / "trim.tga")
    shadow_corner().save(out / "shadow.tga")
    surround_corner().save(out / "surround.tga")
    stud().save(out / "stud.tga")
    dealer_crown().save(out / "crown.tga")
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
