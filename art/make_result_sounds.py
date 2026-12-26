"""Sounds for the end of a game, made from scratch: a brass fanfare and a
hand-drum and flute call for winning, and a softer pair for losing. Which pair
plays depends on the player's side.

    python3 art/make_result_sounds.py media/sounds/result

Needs NumPy and ffmpeg (for the Ogg Vorbis files WoW plays).
"""
import os
import subprocess
import sys
import tempfile
import wave

import numpy as np

RATE = 44100
rng = np.random.default_rng(23)


def secs(n):
    return np.arange(int(n * RATE)) / RATE


def filt(sig, lo=None, hi=None, order=4):
    f = np.fft.rfft(sig)
    fr = np.maximum(np.fft.rfftfreq(len(sig), 1 / RATE), 1)
    if lo:
        f *= 1 / (1 + (lo / fr) ** order)
    if hi:
        f *= 1 / (1 + (fr / hi) ** order)
    return np.fft.irfft(f, len(sig))


def place(track, sig, at, pan=0.0, gain=1.0):
    start = int(at * RATE)
    end = min(len(track), start + len(sig))
    if end <= start:
        return
    left, right = np.cos((pan + 1) * np.pi / 4), np.sin((pan + 1) * np.pi / 4)
    track[start:end, 0] += gain * sig[:end - start] * left * 1.41
    track[start:end, 1] += gain * sig[:end - start] * right * 1.41


def hall(track, length=1.4, decay=0.32, mix=0.22, hi=7000):
    n = int(length * RATE)
    x = np.arange(n) / RATE
    out = track.copy()
    total = len(track) + n
    for ch in range(2):
        ir = rng.standard_normal(n) * np.exp(-x / decay)
        ir[: int(0.012 * RATE)] *= 0.2
        for k in range(6):
            at = int(rng.uniform(0.008, 0.06) * RATE)
            ir[at] += rng.uniform(1.5, 3) * (1 if k % 2 else -1)
        ir = filt(ir, 200, hi)
        ir /= np.sqrt((ir ** 2).sum()) * 2.2
        wet = np.fft.irfft(np.fft.rfft(track[:, ch], total) * np.fft.rfft(ir, total))[: len(track)]
        out[:, ch] += mix * wet
    return out


def brass_voice(freq, length, level=1.0, vibrato=0.0, bright=1.0, scoop_cents=-35):
    x = secs(length)
    env = np.minimum(x / 0.018, 1) ** 0.7 * np.minimum(1, (length - x) / 0.06).clip(0, 1)
    env *= 0.82 + 0.18 * np.exp(-x / 0.08)
    cents = scoop_cents * np.exp(-x / 0.022) + vibrato * np.sin(2 * np.pi * 5.4 * x) * np.clip((x - 0.18) / 0.25, 0, 1)
    phase = 2 * np.pi * np.cumsum(freq * 2 ** (cents / 1200)) / RATE
    cut = freq * (2.5 + 9 * bright * env)
    tone = np.zeros_like(x)
    for k in range(1, 22):
        if k * freq > 16000:
            break
        tone += np.sin(k * phase) * (1 / k ** 0.9) * np.exp(-((k * freq) / cut) ** 1.5)
    tone /= np.abs(tone).max() + 1e-9
    buzz = filt(rng.standard_normal(len(x)), 800, 5000) * np.exp(-x / 0.012) * 0.25
    return level * env * (tone + buzz)


def brass(freq, length, voices=3, spread=7, **kw):
    out = np.zeros(int((length + 0.03) * RATE))
    for v in range(voices):
        detune = 2 ** ((v - (voices - 1) / 2) * spread / 1200)
        sig = brass_voice(freq * detune, length, **kw)
        lag = int(rng.uniform(0, 0.012) * RATE)
        out[lag:lag + len(sig)] += sig[: len(out) - lag] / voices
    return out


def snare(level=1.0):
    x = secs(0.25)
    noise = filt(rng.standard_normal(len(x)), 1200, 9000) * np.exp(-x / 0.06)
    body = np.sin(2 * np.pi * 190 * x) * np.exp(-x / 0.03)
    return level * (0.75 * noise / np.abs(noise).max() + 0.4 * body) * np.minimum(x / 0.0008, 1)


def crash(length=1.8):
    x = secs(length)
    noise = filt(rng.standard_normal(len(x)), 3500, 14000)
    shimmer = sum(np.sin(2 * np.pi * f * x + rng.uniform(0, 6)) for f in rng.uniform(3000, 9000, 18)) / 18
    env = np.minimum(x / 0.004, 1) * np.exp(-x / 0.7)
    return (0.8 * noise / np.abs(noise).max() + 0.4 * shimmer) * env


def glock(freq):
    x = secs(1.2)
    tone = sum(a * np.sin(2 * np.pi * freq * r * x) * np.exp(-x / d) for r, a, d in ((1, 1, 0.5), (2.76, 0.35, 0.15), (5.4, 0.15, 0.06)))
    return tone * np.minimum(x / 0.002, 1)


MODES = [1.0, 1.594, 2.136, 2.296, 2.653, 2.918, 3.156, 3.501]


def hand_drum(kind, level=1.0):
    if kind == "bass":
        base, amps, decay, slap = 68, [1, 0.35, 0.18, 0.1, 0.06, 0.04, 0.03, 0.02], 0.32, 0.15
    elif kind == "tone":
        base, amps, decay, slap = 205, [0.5, 1, 0.6, 0.45, 0.3, 0.2, 0.15, 0.1], 0.16, 0.25
    else:
        base, amps, decay, slap = 330, [0.2, 0.5, 0.7, 0.6, 0.5, 0.45, 0.4, 0.35], 0.06, 0.9
    x = secs(decay * 6)
    drop = 1 + 0.18 * np.exp(-x / 0.025)
    tone = np.zeros_like(x)
    for ratio, a in zip(MODES, amps):
        tone += a * np.sin(2 * np.pi * np.cumsum(base * ratio * drop) / RATE + rng.uniform(0, 6)) * np.exp(-x / (decay / ratio ** 0.6))
    tone /= np.abs(tone).max()
    skin = filt(rng.standard_normal(len(x)), 300 if kind != "slap" else 1200, 6000) * np.exp(-x / (0.012 if kind != "slap" else 0.02))
    skin /= np.abs(skin).max()
    return level * (tone + slap * skin) * np.minimum(x / 0.0012, 1)


def shaker(level=1.0, length=0.09):
    x = secs(length)
    noise = filt(rng.standard_normal(len(x)), 3500, 11000)
    env = np.minimum(x / 0.012, 1) * np.exp(-x / 0.03)
    return level * env * noise / np.abs(noise).max()


def flute(notes, level=1.0):
    """Each note is (freq, start, length, grace); grace is a quick flip up to that pitch, or None."""
    end = max(s + l for _, s, l, _ in notes) + 0.3
    x = secs(end)
    f0 = np.zeros_like(x)
    amp = np.zeros_like(x)
    for freq, start, length, grace in notes:
        a, b = int(start * RATE), int((start + length) * RATE)
        f0[a:b] = freq
        if grace:
            g = int(0.035 * RATE)
            f0[a:a + g] = grace
        local = np.arange(b - a) / RATE
        swell = np.minimum(local / 0.04, 1) * (0.85 + 0.15 * np.sin(np.pi * np.clip(local / length, 0, 1)))
        tail = np.minimum(1, (length - local) / 0.08).clip(0, 1)
        amp[a:b] = np.maximum(amp[a:b], swell * tail)
    for i in range(1, len(f0)):
        if f0[i] == 0:
            f0[i] = f0[i - 1]
    k = int(0.03 * RATE)
    f0 = np.convolve(f0, np.ones(k) / k, mode="same")
    amp = np.convolve(amp, np.ones(int(0.01 * RATE)) / int(0.01 * RATE), mode="same")
    vib = 1 + 0.012 * np.sin(2 * np.pi * 5.6 * x) * np.clip((amp - 0.6) * 2, 0, 1)
    phase = 2 * np.pi * np.cumsum(f0 * vib) / RATE
    tone = np.sin(phase) + 0.22 * np.sin(2 * phase + 0.4) + 0.07 * np.sin(3 * phase + 1.1)
    breath = filt(rng.standard_normal(len(x)), 900, 6000)
    breath /= np.abs(breath).max()
    chiff = np.zeros_like(x)
    for freq, start, length, grace in notes:
        a = int(start * RATE)
        n = int(0.05 * RATE)
        chiff[a:a + n] += np.exp(-np.arange(n) / RATE / 0.012)
    sig = amp * (tone + 0.16 * breath) + 0.35 * chiff * breath
    return level * sig / np.abs(sig).max()


def pop():
    x = secs(0.2)
    crack = filt(rng.standard_normal(len(x)), 900, 7000) * np.exp(-x / 0.016)
    thump = np.sin(2 * np.pi * np.cumsum(70 + 110 * np.exp(-x / 0.03)) / RATE) * np.exp(-x / 0.04)
    return (0.55 * crack / np.abs(crack).max() + 0.45 * thump) * np.minimum(x / 0.0008, 1)


def finish(track, path, reverb):
    track = hall(track, **reverb)
    fade = np.ones(len(track))
    fade[-int(0.35 * RATE):] = np.linspace(1, 0, int(0.35 * RATE))
    track *= fade[:, None]
    track *= 10 ** (-2.5 / 20) / np.abs(track).max()
    with tempfile.TemporaryDirectory() as tmp:
        wav = os.path.join(tmp, "sound.wav")
        with wave.open(wav, "wb") as w:
            w.setnchannels(2)
            w.setsampwidth(2)
            w.setframerate(RATE)
            w.writeframes((track * 32767).astype(np.int16).tobytes())
        if os.environ.get("KEEP_WAV"):
            subprocess.run(["cp", wav, path[:-4] + ".wav"], check=True)
        subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-i", wav, "-c:a", "libvorbis", "-q:a", "6", path], check=True)


def droop(sig, start, cents):
    n = len(sig)
    x = np.arange(n) / RATE
    bend = 2 ** ((cents / 1200) * np.clip((x - start) / 0.5, 0, 1))
    idx = np.cumsum(bend)
    idx = idx[idx < n - 1]
    return np.interp(idx, np.arange(n), sig)




def main(out):
    os.makedirs(out, exist_ok=True)
    # Winning, brass: a snare roll, a three-note pickup, then a held chord with horns, cymbal and bells.
    C4, E4, G4, C5, E5, G5, C6 = 261.63, 329.63, 392.0, 523.25, 659.25, 783.99, 1046.5
    t = np.zeros((int(2.6 * RATE), 2))
    place(t, pop(), 0.0, -0.5, 0.35)
    place(t, pop(), 0.04, 0.5, 0.3)
    for i, at in enumerate(np.linspace(0.0, 0.30, 9)):
        place(t, snare(0.25 + 0.5 * i / 8), at, 0.1)
    for f, at, ln, pan in ((G4, 0.32, 0.17, -0.1), (G4, 0.5, 0.07, -0.1), (C5, 0.58, 0.16, -0.1)):
        place(t, brass(f, ln, bright=1.1), at, pan, 0.5)
        place(t, brass(f * 1.5 if f == G4 else f * 1.26, ln, bright=1.0), at, 0.15, 0.28)
    place(t, brass(G5, 1.15, bright=1.15, vibrato=9), 0.76, 0.0, 0.42)
    place(t, brass(E5, 1.15, bright=1.0, vibrato=8), 0.765, -0.25, 0.32)
    place(t, brass(C5, 1.15, bright=0.9, vibrato=7), 0.77, 0.25, 0.3)
    place(t, brass(C4, 1.2, voices=4, bright=0.45, vibrato=5), 0.76, -0.35, 0.4)
    place(t, brass(G4, 1.2, voices=4, bright=0.45, vibrato=5), 0.77, 0.35, 0.28)
    place(t, snare(0.8), 0.76, 0.1)
    place(t, crash(), 0.76, 0.3, 0.32)
    for i, f in enumerate((C6, 1318.5, 1568.0, 2093.0)):
        place(t, glock(f), 0.8 + i * 0.07, -0.3 + 0.2 * i, 0.12)
    finish(t, os.path.join(out, "win-brass.ogg"), dict(length=1.6, decay=0.38, mix=0.26))

    # Winning, drums: a hand-drum groove and shaker under a wooden flute.
    A4, C5n, D5, E5n, G5n, A5 = 440.0, 523.25, 587.33, 659.25, 783.99, 880.0
    h = np.zeros((int(2.8 * RATE), 2))
    place(h, pop(), 0.0, -0.5, 0.3)
    place(h, pop(), 0.04, 0.5, 0.26)
    beat = 0.16
    pattern = [("bass", 0, 1.0), ("slap", 1, 0.55), ("slap", 1.5, 0.45), ("tone", 2, 0.75), ("bass", 3, 0.9),
               ("tone", 3.5, 0.55), ("slap", 4, 0.6), ("bass", 5, 1.05), ("bass", 6.5, 0.8), ("bass", 7, 1.1)]
    for kind, step, level in pattern:
        place(h, hand_drum(kind, level), step * beat, rng.uniform(-0.25, 0.25), 0.44)
    for i in range(16):
        place(h, shaker(0.5 if i % 2 == 0 else 0.3), i * beat / 2 + 0.01, 0.45, 0.16)
    melody = [(A4, 0.34, 0.14, None), (C5n, 0.5, 0.14, None), (D5, 0.66, 0.3, E5n), (C5n, 0.98, 0.12, None), (D5, 1.12, 1.0, E5n)]
    place(h, flute(melody), 0.0, -0.1, 0.66)
    place(h, flute([(D5 / 2, 1.12, 1.0, None)]) * 0.5, 0.0, 0.2, 0.24)
    finish(h, os.path.join(out, "win-drums.ogg"), dict(length=1.1, decay=0.22, mix=0.16, hi=6000))

    # Losing: brass sighing down into a minor chord, or a drum and a falling flute.
    C4, Ab3, F3, C5, Bb4, Ab4 = 261.63, 207.65, 174.61, 523.25, 466.16, 415.30
    a = np.zeros((int(2.6 * RATE), 2))
    place(a, brass(C5, 0.32, bright=0.55, scoop_cents=-20), 0.05, -0.1, 0.34)
    place(a, brass(Bb4, 0.32, bright=0.5, scoop_cents=-20), 0.40, -0.1, 0.32)
    held = brass(Ab4, 1.4, bright=0.45, vibrato=6, scoop_cents=-25)
    place(a, droop(held, 0.8, -40), 0.75, -0.1, 0.34)
    for note, pan, level in ((F3, -0.3, 0.30), (Ab3, 0.3, 0.22), (C4, 0.0, 0.18)):
        place(a, droop(brass(note, 1.4, voices=4, bright=0.35, vibrato=4), 0.8, -40), 0.76, pan, level)
    finish(a, os.path.join(out, "lose-brass.ogg"), dict(length=1.6, decay=0.4, mix=0.3))

    D5, C5n, A4, G4, D4 = 587.33, 523.25, 440.0, 392.0, 293.66
    h = np.zeros((int(2.8 * RATE), 2))
    place(h, hand_drum("bass", 1.0), 0.0, 0.0, 0.55)
    place(h, hand_drum("bass", 0.7), 0.9, 0.0, 0.4)
    line = flute([(D5, 0.25, 0.28, None), (C5n, 0.55, 0.28, None), (A4, 0.85, 1.1, None)])
    place(h, droop(line, 1.25, -200), 0.0, -0.1, 0.6)
    place(h, flute([(D4, 0.85, 1.1, None)]) * 0.5, 0.0, 0.2, 0.2)
    finish(h, os.path.join(out, "lose-drums.ogg"), dict(length=1.1, decay=0.25, mix=0.18, hi=5500))


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else "media/sounds/result")
