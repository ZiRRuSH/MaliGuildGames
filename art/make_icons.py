"""Draw the Mali family's line icons: white strokes on transparent, 64x64 TGA.

Drawn on a 256 grid at 4x supersampling, then scaled down so edges stay smooth.
WoW tints them in-game with SetVertexColor.
"""
import math, os, sys
from PIL import Image, ImageDraw

SCALE = 4
SIZE = 256 * SCALE
WIDTH = 20  # stroke width on the 256 grid


def canvas():
    image = Image.new("L", (SIZE, SIZE), 0)
    return image, ImageDraw.Draw(image)


def P(x, y):
    return (x * SCALE, y * SCALE)


def stroke(draw, points, closed=False, width=WIDTH):
    pts = [P(*p) for p in points]
    if closed:
        pts = pts + [pts[0]]
    w = width * SCALE
    draw.line(pts, fill=255, width=w, joint="curve")
    r = w / 2
    for x, y in pts:  # round caps and joins
        draw.ellipse((x - r, y - r, x + r, y + r), fill=255)


def arc_points(cx, cy, radius, start, end, steps=24):
    return [(cx + radius * math.cos(math.radians(start + (end - start) * i / steps)),
             cy + radius * math.sin(math.radians(start + (end - start) * i / steps))) for i in range(steps + 1)]


def rounded_rect(draw, x0, y0, x1, y1, r):
    pts = []
    pts += arc_points(x1 - r, y0 + r, r, -90, 0)
    pts += arc_points(x1 - r, y1 - r, r, 0, 90)
    pts += arc_points(x0 + r, y1 - r, r, 90, 180)
    pts += arc_points(x0 + r, y0 + r, r, 180, 270)
    stroke(draw, pts, closed=True)


def speaker(draw):
    stroke(draw, [(44, 104), (84, 104), (132, 60), (132, 196), (84, 152), (44, 152)], closed=True)


ICONS = {}


def icon(name):
    def wrap(fn):
        ICONS[name] = fn
        return fn
    return wrap


@icon("play")
def _(d): stroke(d, [(84, 58), (84, 198), (200, 128)], closed=True)

@icon("stop")
def _(d): rounded_rect(d, 66, 66, 190, 190, 18)

@icon("prev")
def _(d):
    stroke(d, [(196, 62), (196, 194), (96, 128)], closed=True)
    stroke(d, [(64, 62), (64, 194)])

@icon("next")
def _(d):
    stroke(d, [(60, 62), (60, 194), (160, 128)], closed=True)
    stroke(d, [(192, 62), (192, 194)])

@icon("expand")
def _(d):
    for (x, y, dx, dy) in [(48, 48, 1, 1), (208, 48, -1, 1), (48, 208, 1, -1), (208, 208, -1, -1)]:
        stroke(d, [(x + dx * 56, y), (x, y), (x, y + dy * 56)])

@icon("compact")
def _(d):
    for (x, y, dx, dy) in [(104, 104, -1, -1), (152, 104, 1, -1), (104, 152, -1, 1), (152, 152, 1, 1)]:
        stroke(d, [(x + dx * 52, y), (x, y), (x, y + dy * 52)])

@icon("close")
def _(d):
    stroke(d, [(66, 66), (190, 190)])
    stroke(d, [(190, 66), (66, 190)])

@icon("shuffle")
def _(d):
    stroke(d, [(40, 80), (96, 80), (160, 176), (212, 176)])
    stroke(d, [(40, 176), (96, 176), (160, 80), (212, 80)])
    stroke(d, [(184, 52), (212, 80), (184, 108)])
    stroke(d, [(184, 148), (212, 176), (184, 204)])

@icon("repeat")
def _(d):
    stroke(d, [(44, 128)] + arc_points(80, 100, 36, 180, 270) + [(212, 64)])
    stroke(d, [(180, 32), (212, 64), (180, 96)])
    stroke(d, [(212, 128)] + arc_points(176, 156, 36, 0, 90) + [(44, 192)])
    stroke(d, [(76, 160), (44, 192), (76, 224)])

@icon("volume")
def _(d):
    speaker(d)
    stroke(d, arc_points(132, 128, 44, -40, 40))
    stroke(d, arc_points(132, 128, 84, -42, 42))

@icon("mute")
def _(d):
    speaker(d)
    stroke(d, [(168, 100), (220, 156)])
    stroke(d, [(220, 100), (168, 156)])

@icon("music")
def _(d):
    stroke(d, arc_points(76, 188, 30, 0, 360, 40), closed=True)
    stroke(d, arc_points(180, 164, 30, 0, 360, 40), closed=True)
    stroke(d, [(106, 188), (106, 60), (210, 36), (210, 164)])
    stroke(d, [(106, 100), (210, 76)])

@icon("chevron-right")
def _(d): stroke(d, [(100, 56), (172, 128), (100, 200)])

@icon("chevron-left")
def _(d): stroke(d, [(156, 56), (84, 128), (156, 200)])


@icon("scissors")
def _(d):
    stroke(d, arc_points(90, 192, 28, 0, 360, 32), closed=True)
    stroke(d, arc_points(166, 192, 28, 0, 360, 32), closed=True)
    stroke(d, [(104, 167), (176, 44)])
    stroke(d, [(152, 167), (80, 44)])


@icon("chevron-down")
def _(d): stroke(d, [(56, 100), (128, 172), (200, 100)])

@icon("search")
def _(d):
    stroke(d, arc_points(110, 110, 62, 0, 360, 48), closed=True)
    stroke(d, [(156, 156), (210, 210)])

@icon("check")
def _(d): stroke(d, [(56, 134), (104, 182), (200, 82)], width=26)


def fill_circle(draw, cx, cy, r):
    x, y = P(cx, cy)
    r *= SCALE
    draw.ellipse((x - r, y - r, x + r, y + r), fill=255)


@icon("disc")
def _(d): fill_circle(d, 128, 128, 104)

@icon("ring")
def _(d): stroke(d, arc_points(128, 128, 94, 0, 360, 64), closed=True)

@icon("plus")
def _(d):
    stroke(d, [(128, 56), (128, 200)])
    stroke(d, [(56, 128), (200, 128)])

@icon("table")
def _(d):
    stroke(d, arc_points(128, 128, 58, 0, 360, 48), closed=True)
    for angle in (0, 90, 180, 270):
        stroke(d, arc_points(128, 128, 100, angle - 24, angle + 24, 8))

@icon("crown")
def _(d):
    stroke(d, [(52, 184), (44, 84), (96, 128), (128, 64), (160, 128), (212, 84), (204, 184)], closed=True)

@icon("eye")
def _(d):
    stroke(d, arc_points(128, 212, 128, 228, 312) + arc_points(128, 44, 128, 48, 132), closed=True)
    fill_circle(d, 128, 128, 30)

@icon("lock")
def _(d):
    rounded_rect(d, 60, 116, 196, 212, 16)
    stroke(d, [(88, 116)] + arc_points(128, 92, 40, 180, 360) + [(168, 116)])

@icon("chat")
def _(d):
    stroke(d, [(92, 172), (72, 212), (128, 172)] + arc_points(180, 120, 52, 90, -90, 20)
           + arc_points(76, 120, 52, 270, 90, 20), closed=True)

@icon("game-four")
def _(d):
    rounded_rect(d, 36, 44, 220, 188, 14)
    for x in (84, 128, 172):
        for y in (92, 142):
            fill_circle(d, x, y, 20)
    stroke(d, [(60, 188), (44, 220)])
    stroke(d, [(196, 188), (212, 220)])


@icon("resize")
def _(d):
    stroke(d, [(212, 92), (92, 212)])
    stroke(d, [(212, 144), (144, 212)])
    stroke(d, [(212, 196), (196, 212)])


@icon("gear")
def _(d):
    stroke(d, arc_points(128, 128, 30, 0, 360, 32), closed=True)
    points = []
    for i in range(8):
        a0 = math.radians(i * 45 - 12)
        a1 = math.radians(i * 45 + 12)
        a2 = math.radians(i * 45 + 33)
        points += [(128 + 92 * math.cos(a0), 128 + 92 * math.sin(a0)),
                   (128 + 92 * math.cos(a1), 128 + 92 * math.sin(a1)),
                   (128 + 68 * math.cos(a1 + 0.12), 128 + 68 * math.sin(a1 + 0.12)),
                   (128 + 68 * math.cos(a2), 128 + 68 * math.sin(a2))]
    stroke(d, points, closed=True)

@icon("game-chess")
def _(d):
    stroke(d, [(70, 214), (186, 214)])
    stroke(d, [(98, 214), (102, 172), (92, 150), (100, 134), (74, 140), (58, 124), (62, 104),
               (96, 74), (124, 58), (136, 34), (150, 60), (172, 90), (182, 140), (176, 214)])
    fill_circle(d, 116, 94, 11)


@icon("game-checkers")
def _(d):
    # A crowned checker seen from above, like the king piece.
    stroke(d, arc_points(128, 128, 98, 0, 360, 64), closed=True)
    stroke(d, [(80, 154), (72, 98), (104, 124), (128, 82), (152, 124), (184, 98), (176, 154)], closed=True, width=16)

@icon("game-greedle")
def _(d):
    # A die showing three.
    rounded_rect(d, 48, 48, 208, 208, 30)
    for x, y in ((92, 92), (128, 128), (164, 164)):
        fill_circle(d, x, y, 15)


@icon("game-darts")
def _(d):
    # A dartboard with a dart stuck just off the bull.
    stroke(d, arc_points(116, 140, 92, 0, 360, 64), closed=True)
    stroke(d, arc_points(116, 140, 48, 0, 360, 48), closed=True, width=16)
    fill_circle(d, 116, 140, 13)
    stroke(d, [(126, 130), (204, 52)], width=16)
    d.polygon([P(204, 52), P(236, 44), P(214, 70)], fill=255)
    d.polygon([P(204, 52), P(212, 20), P(186, 42)], fill=255)


@icon("game-kablammo")
def _(d):
    # A round bomb with a lit fuse over a target grid.
    for i in range(1, 4):
        stroke(d, [(40 + i * 44, 40), (40 + i * 44, 216)], width=8)
        stroke(d, [(40, 40 + i * 44), (216, 40 + i * 44)], width=8)
    fill_circle(d, 128, 140, 62)
    d.polygon([P(150, 62), P(178, 62), P(178, 88), P(150, 88)], fill=255)
    stroke(d, [(164, 64), (196, 30)], width=12)
    fill_circle(d, 202, 24, 12)


@icon("game-holdem")
def _(d):
    # Two cards fanned in the hand, a spade on the front one.
    def card(cx, cy, angle):
        a = math.radians(angle)
        corners = []
        for x, y in ((-52, -76), (52, -76), (52, 76), (-52, 76)):
            corners.append((cx + x * math.cos(a) - y * math.sin(a), cy + x * math.sin(a) + y * math.cos(a)))
        return corners
    back = card(94, 122, -14)
    stroke(d, back, closed=True, width=16)
    front = card(158, 138, 10)
    d.polygon([P(*p) for p in front], fill=0)
    stroke(d, front, closed=True, width=16)
    a = math.radians(10)

    def at(x, y):
        x, y = x * 1.25, y * 1.25
        return P(158 + x * math.cos(a) - y * math.sin(a), 138 + x * math.sin(a) + y * math.cos(a))
    heart = [(0, -30), (26, -2), (22, 14), (8, 16), (0, 8), (-8, 16), (-22, 14), (-26, -2)]
    d.polygon([at(x, y) for x, y in heart], fill=255)
    for side in (-1, 1):
        cx, cy = 13 * side, 4
        r = 15
        d.ellipse([at(cx - r, cy - r)[0], at(cx - r, cy - r)[1], at(cx + r, cy + r)[0], at(cx + r, cy + r)[1]], fill=255)
    d.polygon([at(0, 6), at(10, 28), at(-10, 28)], fill=255)


def star_points(cx=128, cy=134, outer=100, inner=42):
    pts = []
    for i in range(10):
        r = outer if i % 2 == 0 else inner
        a = math.radians(-90 + i * 36)
        pts.append((cx + r * math.cos(a), cy + r * math.sin(a)))
    return pts


@icon("star")
def _(d):
    stroke(d, star_points(), closed=True, width=16)


@icon("star-filled")
def _(d):
    d.polygon([P(*p) for p in star_points()], fill=255)
    stroke(d, star_points(), closed=True, width=16)


@icon("help")
def _(d):
    stroke(d, arc_points(128, 104, 46, 200, 360, 20) + arc_points(128, 104, 46, 0, 80, 10)
           + [(136, 160)], width=24)
    fill_circle(d, 136, 206, 16)

@icon("frame-square")
def _(d):
    # A selection border that sits just inside a board square.
    stroke(d, [(14, 14), (242, 14), (242, 242), (14, 242)], closed=True, width=18)


@icon("frame-corners")
def _(d):
    # Corner marks for a square that can be captured.
    for x, y, dx, dy in ((0, 0, 1, 1), (256, 0, -1, 1), (0, 256, 1, -1), (256, 256, -1, -1)):
        d.polygon([P(x, y), P(x + 72 * dx, y), P(x, y + 72 * dy)], fill=255)


@icon("frame-die")
def _(d):
    # Hugs a die from the dice sets, which are rounded squares.
    rounded_rect(d, 12, 12, 244, 244, 50)

def main(out):
    os.makedirs(out, exist_ok=True)
    preview = Image.new("RGBA", (len(ICONS) * 72 + 8, 80), (14, 14, 18, 255))
    for index, (name, draw_fn) in enumerate(ICONS.items()):
        mask, draw = canvas()
        draw_fn(draw)
        mask = mask.resize((64, 64), Image.LANCZOS)
        image = Image.new("RGBA", (64, 64), (255, 255, 255, 0))
        image.putalpha(mask)
        image.save(os.path.join(out, f"{name}.tga"))
        tinted = Image.new("RGBA", (64, 64), (230, 224, 214, 255))
        tinted.putalpha(mask)
        preview.alpha_composite(tinted, (8 + index * 72, 8))
    preview.save(os.path.join(os.path.dirname(out.rstrip("/")), "..", "icon-preview.png"))
    print(f"{len(ICONS)} icons -> {out}")


if __name__ == "__main__":
    main(sys.argv[1])
