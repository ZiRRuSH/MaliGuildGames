"""Art for the end of a game: the light rays, the plaque's glow, the sparkle,
the dimming after a loss and a confetti piece. White on alpha, tinted in game.
The glow's ring sits on the plaque's edge: Finale.lua sizes it from w, h and inset.

    python3 art/make_result_art.py media/result
"""
import math
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter


def save(alpha, path, rgb=255):
    a = np.clip(alpha, 0, 1)
    out = np.zeros(a.shape + (4,), np.uint8)
    out[..., :3] = rgb
    out[..., 3] = (a * 255).astype(np.uint8)
    Image.fromarray(out, "RGBA").save(path)


def rays(size=256, count=14, width=0.07):
    s = 4
    big = size * s
    c = big / 2
    mask = Image.new("L", (big, big), 0)
    draw = ImageDraw.Draw(mask)
    for i in range(count):
        a = i * math.tau / count
        draw.polygon([(c, c), (c + math.cos(a - width) * c * 1.3, c + math.sin(a - width) * c * 1.3),
                      (c + math.cos(a + width) * c * 1.3, c + math.sin(a + width) * c * 1.3)], fill=255)
    mask = mask.resize((size, size), Image.LANCZOS).filter(ImageFilter.GaussianBlur(size / 170))
    y, x = np.mgrid[0:size, 0:size]
    dist = np.hypot(x - size / 2, y - size / 2) / (size / 2)
    fall = np.clip(1 - dist, 0, 1) ** 1.4 * np.clip(dist / 0.18, 0, 1)
    return np.asarray(mask, np.float32) / 255 * fall


def glow(w=256, h=160, inset=28, corner=11, spread=9):
    y, x = np.mgrid[0:h, 0:w].astype(np.float32)
    left, top, right, bottom = inset, inset, w - inset, h - inset
    qx = np.maximum(np.maximum(left + corner - x, x - (right - corner)), 0)
    qy = np.maximum(np.maximum(top + corner - y, y - (bottom - corner)), 0)
    outside = np.hypot(qx, qy) - corner
    inner = np.minimum(np.minimum(x - left, right - x), np.minimum(y - top, bottom - y))
    d = np.where(outside > 0, outside, -np.minimum(inner, corner))
    return np.exp(-(np.maximum(d, 0) / spread) ** 2) * np.clip(1 + d / 6, 0, 1)


def star(size=64):
    y, x = np.mgrid[0:size, 0:size].astype(np.float32)
    u, v = (x - size / 2 + 0.5) / (size / 2), (y - size / 2 + 0.5) / (size / 2)
    cross = np.exp(-(np.abs(u) / 0.06) ** 2) * np.clip(1 - np.abs(v), 0, 1) ** 2
    cross = np.maximum(cross, np.exp(-(np.abs(v) / 0.06) ** 2) * np.clip(1 - np.abs(u), 0, 1) ** 2)
    du, dv = (u + v) / math.sqrt(2), (u - v) / math.sqrt(2)
    diag = np.maximum(np.exp(-(np.abs(du) / 0.05) ** 2) * np.clip(1 - np.abs(dv) / 0.5, 0, 1) ** 2,
                      np.exp(-(np.abs(dv) / 0.05) ** 2) * np.clip(1 - np.abs(du) / 0.5, 0, 1) ** 2)
    core = np.exp(-(u ** 2 + v ** 2) / 0.012)
    return np.maximum(np.maximum(cross, 0.6 * diag), core)


def dim(size=128):
    y, x = np.mgrid[0:size, 0:size].astype(np.float32)
    d = np.hypot((x - size / 2) / (size * 0.62), (y - size / 2) / (size * 0.62))
    return np.clip((d - 0.25) / 0.75, 0, 1) * 0.85 + 0.15


def main(out_dir):
    out = Path(out_dir)
    out.mkdir(parents=True, exist_ok=True)
    save(rays(), out / "rays.png")
    save(glow(), out / "glow.png")
    save(star(), out / "star.png")
    save(dim(), out / "dim.png", rgb=0)
    save(np.ones((8, 8), np.float32), out / "piece.png")


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else "media/result")
