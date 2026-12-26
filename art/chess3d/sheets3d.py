"""A moves panel for each board, drawn as a 256x512 texture for the 144x536 panel: a chalk
slate, a leather-bound scorecard, an ivory card, a stone tablet, a star chart and a frosted
pane. Driven by art/make_chess_3d.py.
"""
import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter

H, W = 512, 256
KX, KY = W / 144, H / 536
LIGHT = np.array([-0.45, 0.6, 0.65]) / np.linalg.norm([-0.45, 0.6, 0.65])


def c(*rgb):
    return np.array(rgb, np.float32) / 255


def noise(seed, beta, h=H, w=W):
    rng = np.random.RandomState(seed)
    fy, fx = np.fft.fftfreq(h)[:, None], np.fft.fftfreq(w)[None, :]
    k = np.sqrt(fx ** 2 + fy ** 2)
    k[0, 0] = 1
    spec = (rng.normal(size=(h, w)) + 1j * rng.normal(size=(h, w))) / k ** beta
    spec[0, 0] = 0
    n = np.real(np.fft.ifft2(spec))
    return (n - n.min()) / (n.max() - n.min())


def units():
    y, x = np.mgrid[0:H, 0:W].astype(np.float32)
    return (x + 0.5) / KX, (y + 0.5) / KY


def edge_distance():
    x, y = units()
    return np.minimum(np.minimum(x, y), np.minimum(144 - x, 536 - y)), x, y


def shade(color, height, depth=6.0):
    gy, gx = np.gradient(height * depth)
    n = np.stack([-gx, gy, np.ones_like(gx)], -1)
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    return color * (0.8 + 0.2 * (n @ LIGHT) / LIGHT[2])[..., None]


def frame(inner, border, width, bevel_height=1.0, corner=None):
    """Lays a raised border of `width` units around `inner`, bevelled toward the inside."""
    e, x, y = edge_distance()
    rim = e < width
    out = np.where(rim[..., None], border, inner)
    ramp = np.clip(1 - np.abs(e - width) / 1.6, 0, 1)
    height = np.where(rim, bevel_height, 0) + ramp * 0.0
    out = shade(out, gaussian_filter(height, 1.2), depth=8)
    inset = np.clip(1 - (e - width) / 6, 0, 1) * (e >= width)
    out = out * (1 - 0.22 * inset)[..., None]
    if corner is not None:
        for cx, cy in ((width / 2, width / 2), (144 - width / 2, width / 2), (width / 2, 536 - width / 2),
                       (144 - width / 2, 536 - width / 2)):
            d = np.sqrt((x - cx) ** 2 + (y - cy) ** 2)
            dot = np.clip(1 - d / (width * 0.32), 0, 1)
            lit = np.clip(1 - np.sqrt((x - cx + 1) ** 2 + (y - cy + 1) ** 2) / (width * 0.2), 0, 1)
            rivet = corner * (0.6 + 0.4 * dot)[..., None] + 0.35 * lit[..., None]
            out = out * (1 - dot[..., None]) + rivet * dot[..., None]
    return out


def wood_strips(base, dark, width, seed):
    """A mitred wooden frame: grain runs along each side."""
    e, x, y = edge_distance()
    n = noise(seed, 2.2)
    along_x = np.sin((y * 2.2 + n * 30)) * 0.5 + 0.5
    along_y = np.sin((x * 2.2 + n * 30)) * 0.5 + 0.5
    horizontal = (np.minimum(y, 536 - y) < np.minimum(x, 144 - x))
    grain = np.where(horizontal, along_x, along_y) ** 2
    return base * (1 - grain[..., None] * 0.5) + dark * (grain[..., None] * 0.5)


def chalk_slate():
    slate = c(40, 46, 42) * (0.85 + 0.25 * noise(11, 2.6))[..., None]
    dust = gaussian_filter(noise(12, 1.2), 3) * noise(13, 2.8)
    slate = slate + (dust * 0.12)[..., None] * c(220, 224, 214)
    wood = wood_strips(c(120, 76, 42), c(70, 42, 22), 8, 14)
    return frame(slate, wood, 8, 1.0)


def scorecard(cover, gold):
    paper = c(242, 234, 214) * (0.96 + 0.06 * noise(21, 2.4))[..., None]
    e, x, y = edge_distance()
    grain = 0.92 + 0.08 * noise(22, 0.8)
    leather = cover * grain[..., None]
    out = frame(paper, leather, 8, 1.0)
    line = np.exp(-((e - 3.8) / 0.55) ** 2)
    return out * (1 - line[..., None]) + gold * line[..., None]


def ivory_card():
    card = c(246, 240, 236) * (0.97 + 0.05 * noise(31, 2.6))[..., None]
    e, x, y = edge_distance()
    out = card.copy()
    for at, col, width in ((5, c(196, 198, 210), 1.4), (8, c(220, 150, 206), 0.7)):
        line = np.exp(-((e - at) / width) ** 2)
        out = out * (1 - line[..., None]) + col * line[..., None]
    return out


def stone_tablet():
    stone = c(52, 56, 54) * (0.82 + 0.3 * noise(41, 2.7))[..., None]
    pits = np.clip(noise(42, 0.6) - 0.6, 0, 1) * 1.5
    height = noise(43, 2.4) * 0.6 - pits * 0.3
    inner = shade(c(44, 48, 46) * (0.85 + 0.25 * noise(44, 2.7))[..., None], height, 5)
    rim = shade(stone, noise(45, 2.2), 6)
    return frame(inner, rim, 8, 1.2, corner=c(110, 106, 100))


def star_chart():
    e, x, y = edge_distance()
    sky = c(28, 18, 56) * (0.8 + 0.4 * noise(51, 2.8))[..., None]
    cloud = np.clip((noise(52, 2.6) - 0.55) * 2.2, 0, 1) ** 1.5
    sky = sky * (1 - cloud[..., None] * 0.5) + c(96, 54, 150) * (cloud[..., None] * 0.5)
    rng = np.random.RandomState(53)
    for _ in range(70):
        sx, sy = rng.uniform(10, 134), rng.uniform(10, 526)
        r = rng.choice([0.3, 0.45, 0.7], p=[0.6, 0.3, 0.1])
        core = np.exp(-((x - sx) ** 2 + (y - sy) ** 2) / (2 * r * r))
        sky = sky + core[..., None] * rng.uniform(0.25, 0.7) * c(240, 230, 255)
    glow = np.exp(-((e - 4) / 1.0) ** 2) * 0.9 + np.exp(-((e - 4) / 4.0) ** 2) * 0.25
    return sky + glow[..., None] * c(204, 170, 255)


def frosted_pane():
    e, x, y = edge_distance()
    pane = c(206, 222, 242) * (0.95 + 0.07 * noise(61, 2.6) + 0.04 * (noise(62, 0.4) - 0.5))[..., None]
    metal = c(188, 198, 216) * (0.85 + 0.2 * (0.5 + 0.5 * np.sin((x + y) * 0.05)))[..., None]
    out = frame(pane, metal, 7, 1.0)
    bright = np.clip(1 - (e - 7) / 4, 0, 1) * (e >= 7)
    return out + bright[..., None] * 0.12


SHEETS = {
    "inlay": chalk_slate,
    "leather": lambda: scorecard(c(40, 82, 58), c(206, 168, 84)),
    "marble": ivory_card,
    "slate": stone_tablet,
    "starlight": star_chart,
    "ice": frosted_pane,
}


def sheet(key):
    a = np.clip(SHEETS[key](), 0, 1)
    return Image.fromarray((a * 255 + 0.5).astype(np.uint8), "RGB").convert("RGBA")
