"""More piece shapes for the mock: Slim, Café, Spire and Block, shaded like the turned set."""
import math
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont
from scipy.ndimage import distance_transform_edt, gaussian_filter

sys.path.insert(0, str(Path(__file__).resolve().parent))
import turned  # noqa: E402
from turned import CX, MATS, N, ball, albedo  # noqa: E402

MATS["cream"] = dict(base=(238, 228, 204), grain=(214, 200, 170), kind="metal", spec=0.8, shine=40)
MATS["lacquer"] = dict(base=(30, 26, 30), grain=(16, 14, 16), kind="metal", spec=1.3, shine=50, rim=(255, 210, 190))


def from_points(p):
    p.sort(key=lambda point: point[0])
    return np.array([a for a, _ in p]), np.array([b for _, b in p])


def lathe_from(p):
    ys, rs = from_points(p)
    y = np.arange(N, dtype=np.float32)
    r = gaussian_filter(np.interp(y, ys, rs, left=0, right=0), 1.0)
    dr = np.gradient(r)
    xx = np.arange(N, dtype=np.float32)[None, :] - CX
    rr = r[:, None]
    inside = np.abs(xx) < rr
    nx = np.where(inside, xx / np.maximum(rr, 1e-3), 0)
    nz = np.sqrt(np.clip(1 - nx ** 2, 0, 1))
    ny = np.where(inside, -dr[:, None] * nz * 0.9, 0)
    n = np.dstack([nx, ny, nz])
    n /= np.linalg.norm(n, axis=2, keepdims=True) + 1e-6
    return inside.astype(np.float32), n, np.where(inside, np.arcsin(np.clip(nx, -1, 1)), 0)


def domed(img, strength=40, power=0.5, bevel=None):
    m = np.asarray(img, np.float32) / 255
    d = distance_transform_edt(m > 0.5)
    if bevel:
        h = np.minimum(d, bevel) / bevel
    else:
        h = (d / max(d.max(), 1)) ** power
    h = gaussian_filter(h, 1.2)
    gy, gx = np.gradient(h * strength)
    n = np.dstack([-gx, -gy, np.ones_like(h)])
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    return m, n


def merge(parts):
    mask = np.zeros((N, N), np.float32)
    n = np.dstack([np.zeros((N, N)), np.zeros((N, N)), np.ones((N, N))])
    theta = np.zeros((N, N), np.float32)
    for m, pn, th in parts:
        sel = m > 0.5
        n = np.where(sel[..., None], pn, n)
        theta = np.where(sel, th, theta)
        mask = np.maximum(mask, m)
    return mask, n, theta


def flat(img, **kw):
    m, n = domed(img, **kw)
    return m, n, (np.arange(N)[None, :] - CX) / 160.0 * np.ones((N, 1))


def sphere(cx, cy, r):
    yy, xx = np.mgrid[0:N, 0:N].astype(np.float32)
    dx, dy = (xx - cx) / r, (yy - cy) / r
    d2 = dx * dx + dy * dy
    m = (d2 < 1).astype(np.float32)
    nz = np.sqrt(np.clip(1 - d2, 0, 1))
    n = np.dstack([dx * m, dy * m, np.where(m > 0, nz, 1)])
    n /= np.linalg.norm(n, axis=2, keepdims=True) + 1e-6
    return m, n, np.arcsin(np.clip(dx, -1, 1)) * m


def canvas():
    img = Image.new("L", (N, N), 0)
    return img, ImageDraw.Draw(img)


def knight_head(sx=1.0, sy=1.0, ox=0, oy=0):
    pts = [((x - 260) * sx + 260 + ox, (y - 392) * sy + 392 + oy) for x, y in turned.KNIGHT]
    img = Image.new("L", (N * 2, N * 2), 0)
    ImageDraw.Draw(img).polygon([(x * 2, y * 2) for x, y in pts], fill=255)
    head = img.filter(ImageFilter.GaussianBlur(3)).resize((N, N), Image.LANCZOS)
    m, n = domed(head, strength=60)
    groove = Image.new("L", (N, N), 0)
    g = ImageDraw.Draw(groove)

    def P(x, y):
        return ((x - 260) * sx + 260 + ox, (y - 392) * sy + 392 + oy)
    for i in range(6):
        t = i / 5
        a = P(330 - t * 10, 130 + t * 160)
        b = P(366 - t * 10, 152 + t * 160)
        g.line([a, b], fill=255, width=5)
    g.ellipse([*P(226, 146), *P(250, 164)], fill=255)
    g.ellipse([*P(150, 214), *P(166, 228)], fill=255)
    gm = gaussian_filter(np.asarray(groove, np.float32) / 255, 1.5)
    n = n.copy()
    n[..., 0] += np.gradient(gm, axis=1) * 8
    n[..., 1] += np.gradient(gm, axis=0) * 8
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    return m, n, (np.arange(N)[None, :] - 300) / 120.0 * np.ones((N, 1))


# --- Slim: tall and smooth, no collars --------------------------------------------

SLIM_BASE = [(472, 0), (472, 118), (464, 122), (452, 112), (438, 88), (420, 70)]


def slim(name):
    p = list(SLIM_BASE)
    if name == "pawn":
        p += [(380, 46), (330, 34), (300, 36)]
        ball(p, 252, 50)
        return [lathe_from(p)]
    if name == "rook":
        p += [(380, 58), (300, 50), (262, 50), (254, 66), (246, 66), (238, 54), (214, 58), (196, 76), (176, 90),
              (150, 92), (146, 0)]
        m, n, th = lathe_from(p)
        cut, c = canvas()
        for x0 in (-60, -12, 36):
            c.rectangle([CX + x0, 140, CX + x0 + 24, 172], fill=255)
        return [(m * (1 - np.asarray(cut, np.float32) / 255), n, th)]
    if name == "bishop":
        p += [(380, 52), (320, 38), (300, 40)]
        for i in range(21):
            t = i / 20
            p.append((298 - t * 178, 64 * math.sin(math.pi * (0.1 + 0.9 * t)) ** 0.8))
        ball(p, 112, 12, 8)
        return [lathe_from(p)]
    if name == "queen":
        p += [(380, 54), (290, 40), (250, 44), (210, 62), (186, 84), (176, 88), (170, 60)]
        ball(p, 136, 38)
        return [lathe_from(p)]
    if name == "king":
        p += [(380, 56), (290, 42), (240, 46), (206, 64), (182, 84), (172, 86), (166, 40), (90, 34)]
        ball(p, 88, 34)
        return [lathe_from(p)]
    p += [(400, 92), (394, 0)]
    return [lathe_from(p), knight_head(0.82, 1.08, -26, -6)]


# --- Café: chunky and round, big beads -------------------------------------------

CAFE_BASE = [(472, 0), (472, 168), (458, 174), (446, 162), (436, 150), (424, 156), (414, 148)]


def cafe(name):
    p = list(CAFE_BASE)
    if name == "pawn":
        p += [(400, 116), (360, 96), (330, 74), (320, 108), (306, 112), (296, 72)]
        ball(p, 236, 72)
        return [lathe_from(p)]
    if name == "rook":
        p += [(400, 128), (330, 134), (260, 118), (236, 128), (224, 138), (150, 138), (146, 0)]
        m, n, th = lathe_from(p)
        cut, c = canvas()
        for x0 in (-86, -18, 50):
            c.rectangle([CX + x0, 140, CX + x0 + 36, 180], fill=255)
        m = m * (1 - np.asarray(cut, np.float32) / 255)
        return [(m, n, th)]
    if name == "bishop":
        p += [(400, 120), (350, 96), (320, 80), (310, 116), (296, 120), (286, 84)]
        ball(p, 200, 90)
        ball(p, 100, 20, 8)
        m, n, th = lathe_from(p)
        cut, c = canvas()
        c.polygon([(CX + 4, 150), (CX + 80, 210), (CX + 70, 224), (CX - 6, 164)], fill=255)
        m = m * (1 - np.asarray(cut, np.float32) / 255)
        return [(m, n, th)]
    if name == "queen":
        p += [(400, 126), (330, 92), (270, 76), (256, 128), (244, 132), (232, 86), (200, 98), (170, 124),
              (158, 126), (150, 80), (140, 0)]
        parts = [lathe_from(p)]
        for i in range(7):
            a = math.pi * (0.12 + 0.76 * i / 6)
            parts.append(sphere(CX - math.cos(a) * 118, 150 - math.sin(a) * 14, 20))
        parts.append(sphere(CX, 122, 40))
        return parts
    if name == "king":
        p += [(400, 128), (330, 94), (272, 78), (258, 130), (246, 134), (234, 88), (200, 98), (172, 120),
              (160, 122), (150, 76), (136, 50), (126, 0)]
        img, d = canvas()
        d.rounded_rectangle([CX - 20, 30, CX + 20, 132], radius=8, fill=255)
        d.rounded_rectangle([CX - 52, 56, CX + 52, 92], radius=8, fill=255)
        return [lathe_from(p), flat(img, strength=40)]
    p += [(404, 148), (396, 0)]
    return [lathe_from(p), knight_head(1.2, 0.98, -52, 6)]


# --- Spire: tiers and points ------------------------------------------------------

SPIRE_BASE = [(472, 0), (472, 150), (456, 150), (456, 130), (440, 130), (440, 112), (424, 112), (424, 96)]


def cone(p, y0, y1, r0):
    for i in range(16):
        t = i / 15
        p.append((y0 - (y0 - y1) * t, r0 * (1 - t) ** 1.2))


def spire(name):
    p = list(SPIRE_BASE)
    if name == "pawn":
        p += [(380, 60), (330, 48), (322, 80), (314, 80), (306, 52)]
        cone(p, 304, 196, 52)
        return [lathe_from(p)]
    if name == "rook":
        p += [(380, 90), (250, 84), (240, 104), (228, 104), (220, 84)]
        cone(p, 218, 110, 84)
        return [lathe_from(p)]
    if name == "bishop":
        p += [(380, 70), (300, 52), (290, 86), (280, 86), (270, 58), (240, 64)]
        cone(p, 238, 80, 64)
        return [lathe_from(p)]
    if name == "queen":
        p += [(380, 76), (290, 56), (280, 96), (270, 96), (260, 66), (216, 72), (206, 100), (196, 100), (188, 70)]
        cone(p, 186, 66, 70)
        parts = [lathe_from(p)]
        for x in (-80, -40, 40, 80):
            parts.append(sphere(CX + x, 198, 12))
        return parts
    if name == "king":
        p += [(380, 80), (290, 58), (280, 100), (270, 100), (260, 68), (214, 76), (204, 104), (194, 104),
              (186, 72)]
        cone(p, 184, 92, 72)
        img, d = canvas()
        d.rectangle([CX - 9, 20, CX + 9, 100], fill=255)
        d.rectangle([CX - 30, 40, CX + 30, 56], fill=255)
        return [lathe_from(p), flat(img, strength=30)]
    p += [(410, 120), (404, 0)]
    return [lathe_from(p), knight_head(0.95, 1.02, -40, -10)]


# --- Block: boxes and balls -------------------------------------------------------

def box(d, x0, y0, x1, y1):
    d.rounded_rectangle([CX + x0, y0, CX + x1, y1], radius=6, fill=255)


def block(name):
    img, d = canvas()
    parts = []
    if name == "pawn":
        box(d, -60, 360, 60, 472)
        parts.append(sphere(CX, 310, 50))
    elif name == "rook":
        box(d, -78, 200, 78, 472)
        for x0 in (-78, 26):
            box(d, x0, 160, x0 + 52, 206)
    elif name == "bishop":
        box(d, -64, 300, 64, 472)
        d.polygon([(CX, 150), (CX + 74, 228), (CX, 306), (CX - 74, 228)], fill=255)
    elif name == "queen":
        box(d, -72, 280, 72, 472)
        box(d, -54, 210, 54, 284)
        parts.append(sphere(CX, 160, 52))
    elif name == "king":
        box(d, -76, 270, 76, 472)
        box(d, -56, 170, 56, 274)
        box(d, -18, 60, 18, 174)
        box(d, -50, 90, 50, 124)
    else:
        box(d, -70, 340, 70, 472)
        box(d, -44, 190, 40, 344)
        box(d, -110, 190, -40, 250)
        box(d, 14, 150, 40, 196)
    parts.insert(0, flat(img, strength=50, bevel=10))
    return parts


STYLES = {"slim": slim, "cafe": cafe, "spire": spire, "block": block}


def render(style, name, mat, size=256, seed=3):
    m = MATS[mat]
    mask, n, theta = merge(STYLES[style](name))
    a = albedo(m["kind"], theta, m["base"], m["grain"], seed)
    L, H = turned.L, turned.H
    diffuse = np.clip((n * L).sum(2), 0, 1)
    spec = np.clip((n * H).sum(2), 0, 1) ** m["shine"] * m["spec"]
    back = np.clip((n * np.array([0.6, 0.5, 0.3])).sum(2), 0, 1) ** 2
    rim = np.array(m.get("rim", m["base"]), np.float32)
    col = a * (0.34 + 0.8 * diffuse[..., None]) + spec[..., None] * 255 + back[..., None] * rim * 0.35
    if m["kind"] == "glass":
        fres = (1 - np.clip(n[..., 2], 0, 1)) ** 2
        col = col * 0.8 + fres[..., None] * np.array(m["glow"]) * 0.9
    edge = mask - gaussian_filter(mask, 1.5)
    col = col * (1 - np.clip(edge, 0, 1)[..., None] * 0.6)
    alpha = mask * (0.9 if m["kind"] == "glass" else 1)
    out = Image.fromarray(np.dstack([np.clip(col, 0, 255), alpha * 255]).astype(np.uint8), "RGBA")
    if m["kind"] == "glass":
        glow = Image.new("RGBA", out.size, m["glow"] + (0,))
        glow.putalpha(Image.fromarray((mask * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(14))
                      .point(lambda v: int(v * 0.5)))
        glow.alpha_composite(out)
        out = glow
    if "rim" in m and m["kind"] != "glass":
        ring = Image.fromarray((mask * 255).astype(np.uint8)).filter(ImageFilter.MaxFilter(7))
        halo = Image.new("RGBA", out.size, m["rim"] + (0,))
        halo.putalpha(ring.point(lambda v: int(v * 0.55)))
        halo.alpha_composite(out)
        out = halo
    return out.resize((size, size), Image.LANCZOS)


if __name__ == "__main__":
    font = ImageFont.truetype(str(Path(__file__).resolve().parents[2] / "media/fonts/Poppins-Bold.ttf"), 26)
    small = ImageFont.truetype(str(Path(__file__).resolve().parents[2] / "media/fonts/Poppins-Bold.ttf"), 16)
    rows = [("Staunton", "the one you've seen", None, "boxwood", "ebony"),
            ("Slim", "tall and smooth", "slim", "marble", "onyx"),
            ("Café", "chunky and round", "cafe", "boxwood", "ebony"),
            ("Spire", "tiers and points", "spire", "pewter", "brass"),
            ("Block", "boxes and balls", "block", "cream", "lacquer")]
    cell = 130
    sheet = Image.new("RGBA", (250 + cell * 6, 20 + len(rows) * (cell * 2 + 26)), (24, 21, 30, 255))
    d = ImageDraw.Draw(sheet)
    for i, (label, note, style, light, dark) in enumerate(rows):
        y = 14 + i * (cell * 2 + 26)
        d.text((20, y + cell - 14), label, font=font, fill=(242, 196, 90), anchor="lm")
        d.text((20, y + cell + 18), note, font=small, fill=(150, 146, 160), anchor="lm")
        for j, name in enumerate(["king", "queen", "rook", "bishop", "knight", "pawn"]):
            for side, mat in ((0, light), (1, dark)):
                x0, y0 = 250 + j * cell, y + side * cell
                d.rectangle([x0, y0, x0 + cell, y0 + cell], fill=(96, 88, 104) if (j + side) % 2 else (60, 54, 66))
                img = (turned.render(name, mat, cell - 6, seed=j + side * 7) if style is None
                       else render(style, name, mat, cell - 6, seed=j + side * 7))
                sheet.alpha_composite(img, (x0 + 3, y0 + 2))
    sheet.convert("RGB").save(sys.argv[1] if len(sys.argv) > 1 else "out/shapes.png")
