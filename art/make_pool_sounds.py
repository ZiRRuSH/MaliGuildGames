"""Billiards sounds, made from scratch: ball clicks, cushion thumps, pocket drops, the cue.

    python3 art/make_pool_sounds.py media/sounds/pool

Needs NumPy and ffmpeg (for the Ogg Vorbis files WoW plays).
"""
import os, subprocess, sys, wave
import numpy as np

RATE = 44100
rng = np.random.default_rng(7)


def t(seconds):
    return np.arange(int(RATE * seconds)) / RATE


def env(x, attack, decay):
    return np.minimum(x / max(attack, 1e-4), 1) * np.exp(-x / decay)


def lowpass(sig, cut):
    f = np.fft.rfft(sig)
    freqs = np.fft.rfftfreq(len(sig), 1 / RATE)
    f *= 1 / (1 + (freqs / cut) ** 4)
    return np.fft.irfft(f, len(sig))


def bandpass(sig, lo, hi):
    f = np.fft.rfft(sig)
    freqs = np.fft.rfftfreq(len(sig), 1 / RATE)
    f *= (1 / (1 + (lo / np.maximum(freqs, 1)) ** 4)) * (1 / (1 + (freqs / hi) ** 4))
    return np.fft.irfft(f, len(sig))


def room(sig, amount=0.22):
    """A small room: a few early reflections and a short, dull tail."""
    ir = np.zeros(int(RATE * 0.12))
    ir[0] = 1
    for ms, g in ((6.5, 0.32), (10.8, 0.24), (16.3, 0.17), (23.9, 0.12), (31.0, 0.08)):
        ir[int(RATE * ms / 1000)] += g * amount * 3
    tail = rng.normal(size=len(ir)) * np.exp(-np.arange(len(ir)) / (RATE * 0.03)) * 0.05 * amount
    ir += lowpass(tail, 3500)
    out = np.convolve(sig, ir)[: len(sig) + len(ir) // 2]
    return out


def click(strength, seed=0):
    """Resin balls meeting: a short, solid clack with a knock under it and no ring."""
    r = np.random.default_rng(seed)
    x = t(0.09)
    out = np.zeros_like(x)
    for f, a, dec in ((1650, 1.0, 0.0042), (2620, 0.55, 0.0030), (3900, 0.25, 0.0018)):
        f = f * (1 + r.normal() * 0.03) * (0.94 + strength * 0.08)
        out += a * np.sin(2 * np.pi * f * x + r.random() * 6) * env(x, 0.00025, dec)
    out += np.sin(2 * np.pi * 520 * x) * env(x, 0.0004, 0.006) * 0.55
    out += np.sin(2 * np.pi * 260 * x) * env(x, 0.0008, 0.008) * 0.35
    burst = bandpass(r.normal(size=len(x)), 700, 5500) * env(x, 0.0001, 0.0012)
    out += burst * (0.5 + 0.3 * strength)
    out = lowpass(out, 3800 + strength * 2600)
    out = room(out, 0.2)
    return out / np.max(np.abs(out)) * (0.35 + 0.6 * strength)


def cushion(strength, seed=1):
    """A ball into the rubber: a dull thump with a little cloth."""
    r = np.random.default_rng(seed)
    x = t(0.22)
    body = np.sin(2 * np.pi * (140 + 40 * strength) * x * (1 - x * 1.5)) * env(x, 0.002, 0.045)
    thud = lowpass(r.normal(size=len(x)), 600) * env(x, 0.001, 0.03)
    tick = bandpass(r.normal(size=len(x)), 1800, 5000) * env(x, 0.0003, 0.004) * 0.25
    out = room(body * 0.8 + thud * 0.6 + tick, 0.15)
    return out / np.max(np.abs(out)) * (0.3 + 0.55 * strength)


def pocket(seed=2):
    """A ball dropping into a leather pocket, a knock, then rolling down the return."""
    r = np.random.default_rng(seed)
    x = t(1.1)
    drop = np.sin(2 * np.pi * 95 * x) * env(x, 0.003, 0.06) + lowpass(r.normal(size=len(x)), 500) * env(x, 0.002, 0.05) * 0.8
    knock = np.zeros_like(x)
    for at, a in ((0.11, 0.5), (0.19, 0.3), (0.24, 0.18)):
        k = np.maximum(x - at, 0)
        knock += (np.sin(2 * np.pi * 620 * k) + 0.5 * np.sin(2 * np.pi * 1040 * k)) * env(k, 0.0005, 0.015) * a * (x > at)
    roll = lowpass(r.normal(size=len(x)), 260) * np.clip((x - 0.25) / 0.1, 0, 1) * np.exp(-np.maximum(x - 0.35, 0) / 0.25)
    roll *= 1 + 0.3 * np.sin(2 * np.pi * 11 * x)
    out = drop * 0.9 + knock + roll * 0.9
    return out / np.max(np.abs(out)) * 0.75


def cue(strength, seed=3):
    """The leather tip on the cue ball: a soft, woody tock, then the ball's own clack."""
    r = np.random.default_rng(seed)
    x = t(0.1)
    out = np.zeros_like(x)
    for f, a, dec in ((820, 1.0, 0.007), (1350, 0.5, 0.005), (2100, 0.2, 0.003)):
        out += a * np.sin(2 * np.pi * f * x + r.random()) * env(x, 0.0009, dec)
    out += lowpass(r.normal(size=len(x)), 1800) * env(x, 0.0006, 0.003) * 0.5
    out += np.sin(2 * np.pi * 190 * x) * env(x, 0.0015, 0.012) * 0.45
    out = room(out, 0.18)
    return out / np.max(np.abs(out)) * (0.35 + 0.55 * strength)


def write_wav(path, sig):
    sig = np.clip(sig, -1, 1)
    data = (sig * 32000).astype(np.int16)
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(data.tobytes())


def ogg(path, sig):
    import tempfile
    with tempfile.TemporaryDirectory() as tmp:
        wav = os.path.join(tmp, "sound.wav")
        write_wav(wav, sig)
        subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-i", wav, "-c:a", "libvorbis", "-q:a", "4", path], check=True)


SOUNDS = {
    "click-soft": lambda: click(0.25, 10), "click": lambda: click(0.6, 11), "click-hard": lambda: click(1.0, 12),
    "cushion-soft": lambda: cushion(0.3, 20), "cushion": lambda: cushion(0.8, 21),
    "pocket": lambda: pocket(30), "cue-soft": lambda: cue(0.3, 40), "cue": lambda: cue(0.9, 41),
}


if __name__ == "__main__":
    out = sys.argv[1]
    os.makedirs(out, exist_ok=True)
    for name, fn in SOUNDS.items():
        ogg(os.path.join(out, name + ".ogg"), fn())
    print(len(SOUNDS), "sounds ->", out)
