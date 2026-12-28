"""How close a teaching arrow may come to each piece, per side, measured against every set.

    python3 tests/arrow_reach.py <addon dir>   prints the ARROW_REACH table for games/ChessBoard.lua
"""
import sys, math
import numpy as np
from PIL import Image
from scipy.ndimage import maximum_filter

ROOT = sys.argv[1]
SETS = ["staunton-wood", "staunton-marble", "cafe-wood", "slim-marble", "slim-metal", "crystal", "fantasy"]
NAMES = {"k": "king", "q": "queen", "r": "rook", "b": "bishop", "n": "knight", "p": "pawn"}
MSQ = 62
SIZE = MSQ * 1.1
LEFT, TOP = -SIZE / 2, MSQ / 2 - 1 - SIZE
R = 0.25
EXT = 45
N = int(2 * EXT / R)
xs = -EXT + (np.arange(N) + 0.5) * R
X, Y = np.meshgrid(xs, xs)
HALF, HEAD_HALF, TIP, GAP = 4.5, 11.0, 17.0, 2.75
DIRS = {"n": (0, -1), "s": (0, 1), "e": (1, 0), "w": (-1, 0)}
for k, (a, b) in {"ne": (1, -1), "nw": (-1, -1), "se": (1, 1), "sw": (-1, 1)}.items():
    DIRS[k] = (a / math.sqrt(2), b / math.sqrt(2))


def points(path):
    im = np.asarray(Image.open(path).convert("RGBA"))[..., 3] > 38
    h, w = im.shape
    col = np.floor((X - LEFT) / SIZE * w).astype(int)
    row = np.floor((Y - TOP) / SIZE * h).astype(int)
    ok = (col >= 0) & (col < w) & (row >= 0) & (row < h)
    g = np.zeros_like(ok)
    g[ok] = im[row[ok], col[ok]]
    g = maximum_filter(g, size=int(GAP / R) * 2 + 1)
    return X[g], Y[g]


def tail_reach(px, py, u):
    a = px * u[0] + py * u[1]
    c = np.abs(-px * u[1] + py * u[0])
    band = a[c <= HALF]
    d = max(0.0, band.max() + R if band.size else 0.0)
    while ((px - d * u[0]) ** 2 + (py - d * u[1]) ** 2 <= HALF * HALF).any():
        d += R
    return d


def head_reach(px, py, u):
    a = px * u[0] + py * u[1]
    c = np.abs(-px * u[1] + py * u[0])
    band = a[c <= HALF]
    d = max(0.0, band.max() + R if band.size else 0.0)
    wide = (c > HALF) & (c <= HEAD_HALF)
    lo, hi = a[wide] - TIP, a[wide] - c[wide] * TIP / HEAD_HALF
    while ((d >= lo) & (d <= hi)).any():
        d += R
    return d


table = {}
for letter, name in NAMES.items():
    tails = {k: 0.0 for k in DIRS}
    heads = {k: 0.0 for k in DIRS}
    for s in SETS:
        for side in ("white", "black"):
            px, py = points(f"{ROOT}/media/chess/modern/{s}-{side}-{name}.png")
            for k, u in DIRS.items():
                tails[k] = max(tails[k], tail_reach(px, py, u))
                heads[k] = max(heads[k], head_reach(px, py, u))
    table[letter] = (tails, heads)

order = ["n", "ne", "e", "se", "s", "sw", "w", "nw"]
print("local ARROW_REACH = {")
for letter in "pnbrqk":
    tails, heads = table[letter]
    t = ", ".join("%s = %g" % (k, math.ceil(tails[k] * 2) / 2) for k in order)
    h = ", ".join("%s = %g" % (k, math.ceil(heads[k] * 2) / 2) for k in order)
    print("    %s = { tail = { %s },\n        head = { %s } }," % (letter, t, h))
print("}")
