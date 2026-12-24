"""Turned chess pieces: lathe profiles shaded as real solids, plus carved tops and a sculpted knight."""
import math
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from scipy.ndimage import distance_transform_edt, gaussian_filter

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
from shading import fbm  # noqa: E402

N = 512
CX = N / 2
L = np.array([-0.5, -0.62, 0.6])
L = L / np.linalg.norm(L)
H = (L + np.array([0, 0, 1.0]))
H = H / np.linalg.norm(H)


def ball(points, cy, r, steps=24):
    for i in range(steps + 1):
        y = cy - r + 2 * r * i / steps
        points.append((y, math.sqrt(max(0.0, r * r - (y - cy) ** 2))))


BASE = [(472, 0), (472, 150), (462, 152), (452, 146), (446, 134), (440, 138), (432, 132), (424, 116), (416, 104),
        (408, 108), (400, 96)]


def profile(name):
    p = list(BASE)
    if name == "pawn":
        p += [(380, 80), (350, 62), (326, 54), (320, 92), (312, 96), (304, 60), (296, 48)]
        ball(p, 238, 64)
    elif name == "rook":
        p += [(380, 100), (300, 92), (250, 88), (240, 100), (232, 112), (150, 118), (146, 0)]
    elif name == "bishop":
        p += [(380, 84), (340, 66), (318, 58), (312, 98), (304, 104), (296, 70), (290, 58)]
        for i in range(25):
            t = i / 24
            y = 288 - t * 170
            p.append((y, 80 * math.sin(math.pi * (0.12 + 0.88 * t)) ** 0.85 * (1 - 0.25 * t)))
        ball(p, 108, 15, 10)
    elif name == "queen":
        p += [(380, 92), (330, 70), (270, 56), (256, 64), (250, 116), (242, 120), (234, 70), (226, 60),
              (200, 70), (176, 92), (160, 104), (154, 100), (150, 70), (140, 0)]
    elif name == "king":
        p += [(380, 96), (330, 72), (268, 58), (254, 66), (248, 120), (240, 124), (232, 72), (224, 62),
              (196, 72), (172, 92), (160, 98), (154, 90), (146, 56), (136, 34), (128, 0)]
    elif name == "knight":
        p += [(390, 112), (384, 0)]
    p.sort(key=lambda point: point[0])
    ys = np.array([a for a, _ in p])
    rs = np.array([b for _, b in p])
    return ys, rs


def lathe(name):
    ys, rs = profile(name)
    y = np.arange(N, dtype=np.float32)
    r = np.interp(y, ys, rs, left=0, right=0)
    r = gaussian_filter(r, 1.0)
    dr = np.gradient(r)
    xx = np.arange(N, dtype=np.float32)[None, :] - CX
    rr = r[:, None]
    inside = np.abs(xx) < rr
    nx = np.where(inside, xx / np.maximum(rr, 1e-3), 0)
    nz = np.sqrt(np.clip(1 - nx ** 2, 0, 1))
    # A radius growing downward means the surface faces up.
    ny = np.where(inside, -dr[:, None] * nz * 0.9, 0)
    n = np.dstack([nx, ny, nz])
    n /= np.linalg.norm(n, axis=2, keepdims=True) + 1e-6
    mask = inside.astype(np.float32)
    theta = np.where(inside, np.arcsin(np.clip(nx, -1, 1)), 0)
    return mask, n, theta


def carve_top(name, mask, n):
    """Adds the parts a lathe can't make: crenels, the mitre's cut, coronet points, the cross."""
    img = Image.new("L", (N, N), 0)
    cut = Image.new("L", (N, N), 0)
    d, c = ImageDraw.Draw(img), ImageDraw.Draw(cut)
    if name == "rook":
        for x0 in (-70, -14, 42):
            c.rectangle([CX + x0, 140, CX + x0 + 28, 176], fill=255)
    elif name == "bishop":
        c.polygon([(CX + 6, 150), (CX + 62, 196), (CX + 54, 206), (CX - 2, 162)], fill=255)
    elif name == "queen":
        for i in range(9):
            a = math.pi * (0.1 + 0.8 * i / 8)
            x = CX - math.cos(a) * 100
            y = 152 - math.sin(a) * 16
            d.ellipse([x - 13, y - 30, x + 13, y - 4], fill=255)
            d.ellipse([x - 11, y - 44, x + 11, y - 22], fill=255)
        d.ellipse([CX - 34, 96, CX + 34, 152], fill=255)
        d.ellipse([CX - 16, 62, CX + 16, 94], fill=255)
    elif name == "king":
        d.ellipse([CX - 40, 112, CX + 40, 150], fill=255)
        d.rounded_rectangle([CX - 13, 26, CX + 13, 124], radius=5, fill=255)
        d.rounded_rectangle([CX - 40, 52, CX + 40, 78], radius=5, fill=255)
    cutm = np.asarray(cut, np.float32) / 255
    mask = mask * (1 - cutm)
    extra = np.asarray(img, np.float32) / 255
    if extra.any():
        d2 = distance_transform_edt(extra > 0.5)
        h = gaussian_filter(np.sqrt(d2 / max(d2.max(), 1)), 1.5)
        gy, gx = np.gradient(h * 40)
        en = np.dstack([-gx, -gy, np.ones_like(h)])
        en /= np.linalg.norm(en, axis=2, keepdims=True)
        sel = (extra > 0.5)[..., None]
        n = np.where(sel & (mask[..., None] < 0.5), en, n)
        mask = np.maximum(mask, extra)
    return mask, n


KNIGHT_SHIFT = 40
KNIGHT = [(262, 392), (372, 392), (378, 330), (372, 262), (356, 196), (334, 146), (316, 112), (318, 84), (306, 62),
          (292, 82), (276, 70), (262, 90), (236, 104), (206, 128), (178, 160), (152, 196), (138, 226), (140, 246),
          (156, 258), (184, 260), (210, 250), (232, 240), (246, 252), (238, 286), (222, 322), (214, 360), (220, 392)]


def knight_head():
    img = Image.new("L", (N * 2, N * 2), 0)
    ImageDraw.Draw(img).polygon([(x * 2, y * 2) for x, y in KNIGHT], fill=255)
    head = np.asarray(img.filter(ImageFilter.GaussianBlur(3)).resize((N, N), Image.LANCZOS), np.float32) / 255
    d = distance_transform_edt(head > 0.5)
    h = (d / max(d.max(), 1)) ** 0.5
    groove = Image.new("L", (N, N), 0)
    g = ImageDraw.Draw(groove)
    for i in range(7):
        t = i / 6
        x0, y0 = 330 - t * 10, 128 + t * 170
        g.line([(x0, y0), (x0 + 36, y0 + 22)], fill=255, width=5)
    g.line([(290, 100), (250, 150), (226, 200)], fill=255, width=4)
    g.ellipse([226, 146, 250, 164], fill=255)
    g.ellipse([150, 214, 166, 228], fill=255)
    g.line([(146, 244), (196, 246)], fill=255, width=4)
    g.line([(232, 236), (272, 300)], fill=200, width=4)
    gm = gaussian_filter(np.asarray(groove, np.float32) / 255, 1.5)
    h = gaussian_filter(h, 2) - gm * 0.18
    gy, gx = np.gradient(h * 60)
    n = np.dstack([-gx, -gy, np.ones_like(h)])
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    return head, n, gm


MATS = {
    "boxwood": dict(base=(226, 186, 124), grain=(186, 136, 78), kind="wood", spec=0.35, shine=26),
    "ebony": dict(base=(62, 38, 26), grain=(30, 18, 12), kind="wood", spec=0.6, shine=30, rim=(255, 210, 150)),
    "marble": dict(base=(238, 236, 232), grain=(140, 138, 146), kind="marble", spec=0.7, shine=50),
    "onyx": dict(base=(34, 32, 40), grain=(170, 160, 186), kind="marble", spec=0.9, shine=60, rim=(220, 200, 255)),
    "brass": dict(base=(206, 158, 64), grain=(120, 84, 28), kind="metal", spec=1.4, shine=14),
    "pewter": dict(base=(132, 138, 150), grain=(70, 74, 84), kind="metal", spec=1.2, shine=14, rim=(220, 230, 255)),
    "frost": dict(base=(168, 214, 255), grain=(90, 150, 220), kind="glass", spec=1.6, shine=60, glow=(150, 210, 255)),
    "fel": dict(base=(96, 230, 70), grain=(30, 130, 24), kind="glass", spec=1.6, shine=60, glow=(120, 255, 80)),
}


def albedo(kind, theta, base, grain, seed):
    h, w = theta.shape
    n = fbm((h, w), seed, scales=(20, 8, 3), weights=(0.6, 0.3, 0.1))
    yy = np.arange(h, dtype=np.float32)[:, None] * np.ones((1, w))
    if kind == "wood":
        t = (np.sin(theta * 9 + n * 6 + yy * 0.01) * 0.5 + 0.5) ** 2.5
    elif kind == "marble":
        v = np.abs(np.sin(theta * 3 + yy * 0.018 + n * 10))
        t = np.clip(1 - v * 7, 0, 1) * 0.85
    elif kind == "metal":
        t = n * 0.3
    else:
        t = n * 0.4
    base, grain = np.array(base, np.float32), np.array(grain, np.float32)
    return base * (1 - t[..., None]) + grain * t[..., None]


def render(name, mat, size=256, seed=3):
    m = MATS[mat]
    mask, n, theta = lathe(name)
    if name == "knight":
        head, hn, gm = knight_head()
        head, hn = np.roll(head, -KNIGHT_SHIFT, axis=1), np.roll(hn, -KNIGHT_SHIFT, axis=1)
        sel = (head > 0.5)[..., None]
        n = np.where(sel, hn, n)
        mask = np.maximum(mask, head)
        theta = np.where(head > 0.5, (np.arange(N)[None, :] - 300) / 120.0, theta)
    else:
        mask, n = carve_top(name, mask, n)
    a = albedo(m["kind"], theta, m["base"], m["grain"], seed)
    diffuse = np.clip((n * L).sum(2), 0, 1)
    spec = np.clip((n * H).sum(2), 0, 1) ** m["shine"] * m["spec"]
    # Light bouncing back from the board along the lower right edge.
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
    from PIL import ImageFont
    font = ImageFont.truetype(str(Path(__file__).resolve().parents[2] / "media/fonts/Poppins-Bold.ttf"), 24)
    rows = [("Wood", "boxwood", "ebony"), ("Marble", "marble", "onyx"), ("Brass & pewter", "brass", "pewter"),
            ("Crystal", "frost", "fel")]
    cell = 140
    sheet = Image.new("RGBA", (260 + cell * 6, 30 + len(rows) * (cell * 2 + 30)), (24, 21, 30, 255))
    d = ImageDraw.Draw(sheet)
    for i, (label, light, dark) in enumerate(rows):
        y = 20 + i * (cell * 2 + 30)
        d.text((20, y + cell), label, font=font, fill=(242, 196, 90), anchor="lm")
        for j, name in enumerate(["king", "queen", "rook", "bishop", "knight", "pawn"]):
            for side, mat in ((0, light), (1, dark)):
                x0, y0 = 260 + j * cell, y + side * cell
                d.rectangle([x0, y0, x0 + cell, y0 + cell], fill=(96, 88, 104) if (j + side) % 2 else (60, 54, 66))
                sheet.alpha_composite(render(name, mat, cell - 6, seed=j + side * 7), (x0 + 3, y0 + 2))
    sheet.convert("RGB").save(sys.argv[1] if len(sys.argv) > 1 else "out/turned.png")
