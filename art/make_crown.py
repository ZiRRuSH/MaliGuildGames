"""The crown that marks the dealer, the button, the breaker and a table's host:
worn on a player's 30px token. Its band's underside is the ring's own curve,
so turned about the ring's centre it sits snug on the ring at any angle.

    python3 art/make_crown.py media/cards

Prints where the crown goes, from the ring's centre, for the Lua side.
"""
import math
import os
import sys

from PIL import Image, ImageChops, ImageDraw, ImageFilter

import make_cards as mc

SS = mc.SS
GOLD, BAND = (244, 192, 78), (226, 168, 60)
AMETHYST, LAVENDER, PEARL = (146, 80, 226), (200, 176, 252), (250, 244, 232)
EDGE, SETTING = (36, 22, 8), (120, 82, 22)

DRAWN, PAD = 64, 11
RING, SHOWN, TILT = 15, 22, 35
BAND_H, BAND_TOP, CHORD = 10, 50, 44.6
RING_U = RING * DRAWN / SHOWN
RING_CY = BAND_TOP + RING_U
HALF = math.degrees(math.asin(CHORD / 2 / (RING_U + BAND_H)))
SIZE = SHOWN * (DRAWN + 2 * PAD) / DRAWN
REACH = (RING_CY - 32) * SHOWN / DRAWN


def arc(cx, cy, r, a0, a1, steps=48):
    return [(cx + r * math.cos(math.radians(a0 + (a1 - a0) * i / steps)),
             cy + r * math.sin(math.radians(a0 + (a1 - a0) * i / steps))) for i in range(steps + 1)]


def bezier(p, steps=24):
    out = []
    for i in range(steps + 1):
        t = i / steps
        a, b, c, d = (1 - t) ** 3, 3 * (1 - t) ** 2 * t, 3 * (1 - t) * t ** 2, t ** 3
        out.append((a * p[0][0] + b * p[1][0] + c * p[2][0] + d * p[3][0],
                    a * p[0][1] + b * p[1][1] + c * p[2][1] + d * p[3][1]))
    return out


def lit(mask, color, strength, gloss, scale):
    img = mc.lit_white(mask, strength=strength, gloss=gloss, scale=scale)
    img = ImageChops.multiply(img, Image.new("RGBA", img.size, color + (255,)))
    img.putalpha(mask)
    return img


def crown(size=64, tilt=TILT):
    s = size * SS
    u = s / (DRAWN + 2 * PAD)

    def P(x, y):
        return ((x + PAD) * u, (y + PAD) * u)

    def B(*pts):
        return bezier([P(*p) for p in pts])

    cx, cy = P(32, RING_CY)
    inner, outer = RING_U * u, (RING_U + BAND_H) * u
    top_arc = arc(cx, cy, outer, -90 - HALF, -90 + HALF)
    low_arc = arc(cx, cy, inner, -90 + HALF, -90 - HALF)
    lx, ly = top_arc[0][0] / u - PAD, top_arc[0][1] / u - PAD
    # The outer points rise, then curl over and down to a bell, as on a jester's cap.
    peak, end, back, dip = (lx - 4.5, 13), (lx - 9.5, 19.5), (lx - 7.4, 17.8), (22.5, 31)
    left = (B((lx, ly), (lx - 1.2, ly - 10), (lx - 4.5, 24), (lx - 5.4, 17))
            + B((lx - 5.4, 17), (lx - 5.6, 14.6), (peak[0] - 0.4, peak[1] + 0.2), peak)[1:]
            + B(peak, (lx - 7, peak[1] - 0.8), (lx - 9.6, 15.8), end)[1:]
            + B(end, (lx - 9, 18.8), (lx - 8.3, 18.2), back)[1:]
            + B(back, (lx - 4, 19), (dip[0] - 5, dip[1] - 7), dip)[1:])
    right = [(2 * cx - x, y) for x, y in left][::-1]
    mid = P(32, 6)
    body = Image.new("L", (s, s), 0)
    ImageDraw.Draw(body).polygon(left + [mid] + right + top_arc[::-1], fill=255)
    band = Image.new("L", (s, s), 0)
    ImageDraw.Draw(band).polygon(top_arc + low_arc, fill=255)
    pearls = Image.new("L", (s, s), 0)
    pd = ImageDraw.Draw(pearls)
    ex, ey = P(*end)
    for (x, y), r in (((ex, ey), 3.4), (mid, 3.9), ((2 * cx - ex, ey), 3.4)):
        pd.ellipse([x - r * u, y - r * u, x + r * u, y + r * u], fill=255)
    shape = ImageChops.lighter(ImageChops.lighter(body, band), pearls)

    out = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    out.alpha_composite(lit(body, GOLD, 7, 0.6, 0.05))
    out.alpha_composite(lit(band, BAND, 6, 0.7, 0.08))
    draw = ImageDraw.Draw(out)
    draw.line(arc(cx, cy, outer - 1.2 * u, -90 - HALF + 2, -90 + HALF - 2), fill=(255, 226, 150, 170),
              width=max(1, int(0.7 * u)))
    out.alpha_composite(lit(pearls, PEARL, 6, 0.9, 0.1))
    big, small = 4.6, 2.8
    middle = inner + BAND_H * u / 2
    spread = math.degrees((big + small + 2.2) / (middle / u))
    for angle, color, r in ((0, AMETHYST, big), (-spread, LAVENDER, small), (spread, LAVENDER, small)):
        a = math.radians(-90 + angle)
        x, y = cx + middle * math.cos(a), cy + middle * math.sin(a)
        draw.ellipse([x - (r + 0.8) * u, y - (r + 0.8) * u, x + (r + 0.8) * u, y + (r + 0.8) * u], fill=SETTING + (255,))
        draw.ellipse([x - r * u, y - r * u, x + r * u, y + r * u], fill=color + (255,))
        draw.ellipse([x - r * u * 0.5, y - r * u * 0.7, x + r * u * 0.05, y - r * u * 0.1], fill=(255, 255, 255, 160))

    edge = shape.filter(ImageFilter.MaxFilter(int(SS * 1.5) * 2 + 1))
    framed = Image.new("RGBA", (s, s), EDGE + (0,))
    framed.putalpha(edge.point(lambda v: int(v * 0.9)))
    framed.alpha_composite(out)
    return framed.rotate(tilt, resample=Image.BICUBIC).resize((size, size), Image.LANCZOS)


def main(out):
    os.makedirs(out, exist_ok=True)
    crown().save(os.path.join(out, "crown.png"))
    a = math.radians(TILT)
    print("size %.1f, centre from the ring's centre: x %.1f, y %.1f" % (SIZE, -REACH * math.sin(a), REACH * math.cos(a)))


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else "media/cards")
