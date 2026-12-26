"""Shuffleboard sounds, made from scratch: the puck leaving the hand, its long hiss down the
waxed table, pucks clacking, a drop into the gutter, and the bead board's click.

    python3 art/make_shuffle_sounds.py media/sounds/shuffle

Needs NumPy and ffmpeg (for the Ogg Vorbis files WoW plays).
"""
import os, sys
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from make_pool_sounds import RATE, t, env, lowpass, bandpass, room, ogg


def release(seed=1):
    """The hand letting go: a soft knock of the puck set down, and the first scrape."""
    r = np.random.default_rng(seed)
    x = t(0.25)
    knock = np.sin(2 * np.pi * 180 * x) * env(x, 0.002, 0.03) + np.sin(2 * np.pi * 410 * x) * env(x, 0.001, 0.015) * 0.5
    scrape = bandpass(r.normal(size=len(x)), 1200, 7000) * env(x, 0.01, 0.08) * 0.35
    out = room(knock * 0.8 + scrape, 0.15)
    return out / np.max(np.abs(out)) * 0.5


def slide(seconds, seed=2):
    """Steel on wax and grit: a hiss that grows thinner and quieter as the puck slows."""
    r = np.random.default_rng(seed)
    x = t(seconds)
    speed = np.clip(1 - x / seconds, 0, 1)
    hiss = bandpass(r.normal(size=len(x)), 1400, 7500)
    grit = bandpass(r.normal(size=len(x)), 3000, 9000) * (r.random(len(x)) > 0.996) * 4
    rumble = lowpass(r.normal(size=len(x)), 220) * 0.6
    flutter = 1 + 0.12 * np.sin(2 * np.pi * 7.3 * x + r.random() * 6) * speed
    body = (hiss * 0.55 + rumble * 0.5) * flutter + grit * 0.25
    out = body * np.minimum(x / 0.04, 1) * speed ** 1.4
    out = lowpass(out, 6500)
    return out / np.max(np.abs(out)) * 0.38


def clack(strength, seed=3):
    """Two steel-capped pucks meeting: a hard, bright clack with a short ring."""
    r = np.random.default_rng(seed)
    x = t(0.16)
    out = np.zeros_like(x)
    for f, a, dec in ((2350, 1.0, 0.012), (3720, 0.6, 0.008), (5600, 0.3, 0.004), (1180, 0.4, 0.01)):
        f = f * (1 + r.normal() * 0.02)
        out += a * np.sin(2 * np.pi * f * x + r.random() * 6) * env(x, 0.0002, dec)
    out += np.sin(2 * np.pi * 300 * x) * env(x, 0.0005, 0.01) * 0.5
    out += bandpass(r.normal(size=len(x)), 1500, 8000) * env(x, 0.0001, 0.0015) * 0.6
    out = lowpass(out, 4000 + strength * 4000)
    out = room(out, 0.18)
    return out / np.max(np.abs(out)) * (0.3 + 0.6 * strength)


def drop(seed=4):
    """Over the edge into the gutter: a knock on the trough, a small bounce, then still."""
    r = np.random.default_rng(seed)
    x = t(0.6)
    out = np.zeros_like(x)
    for at, a in ((0.0, 1.0), (0.09, 0.35), (0.14, 0.15)):
        k = np.maximum(x - at, 0)
        hit = (np.sin(2 * np.pi * 150 * k) * env(k, 0.002, 0.04) + np.sin(2 * np.pi * 520 * k) * env(k, 0.001, 0.012) * 0.6
               + lowpass(r.normal(size=len(x)), 900) * env(k, 0.001, 0.02) * 0.5)
        out += hit * a * (x >= at)
    out = room(out, 0.2)
    return out / np.max(np.abs(out)) * 0.6


def bead(seed=5):
    """Wooden beads slid along the wire: two quick clicks."""
    r = np.random.default_rng(seed)
    x = t(0.22)
    out = np.zeros_like(x)
    for at, a in ((0.0, 1.0), (0.075, 0.7)):
        k = np.maximum(x - at, 0)
        tick = (np.sin(2 * np.pi * 1900 * k) + 0.6 * np.sin(2 * np.pi * 3100 * k)) * env(k, 0.0003, 0.006)
        tick += lowpass(r.normal(size=len(x)), 3000) * env(k, 0.0002, 0.002) * 0.5
        out += tick * a * (x >= at)
    out = room(out, 0.12)
    return out / np.max(np.abs(out)) * 0.4


SOUNDS = {
    "release": release, "slide": lambda: slide(4.2), "slide-short": lambda: slide(2.2, 6),
    "clack": lambda: clack(1.0, 3), "clack-soft": lambda: clack(0.3, 7), "drop": drop, "bead": bead,
}


if __name__ == "__main__":
    out = sys.argv[1]
    os.makedirs(out, exist_ok=True)
    for name, fn in SOUNDS.items():
        ogg(os.path.join(out, name + ".ogg"), fn())
    print(len(SOUNDS), "sounds ->", out)
