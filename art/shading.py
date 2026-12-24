"""Shared shading helpers for the painted art: fractal noise, surface normals from a
height map, and simple top-left lighting."""
import numpy as np
from scipy.ndimage import gaussian_filter

LIGHT = np.array([-0.55, -0.65, 0.52])
LIGHT = LIGHT / np.linalg.norm(LIGHT)


def fbm(shape, seed, scales=(64, 24, 8, 3), weights=(0.5, 0.28, 0.15, 0.07)):
    rng = np.random.default_rng(seed)
    out = np.zeros(shape)
    for s, w in zip(scales, weights):
        f = gaussian_filter(rng.random(shape), s, mode="wrap")
        out += (f - f.mean()) / (f.std() + 1e-9) * w
    return (out - out.min()) / (out.max() - out.min())


def normals(height, strength):
    gy, gx = np.gradient(height * strength)
    n = np.dstack([-gx, -gy, np.ones_like(height)])
    return n / np.linalg.norm(n, axis=2, keepdims=True)


def lit(albedo, height, strength, ambient, sun, spec=0.0, power=24):
    n = normals(height, strength)
    diffuse = np.clip((n * LIGHT).sum(2), 0, 1)
    half = LIGHT + np.array([0, 0, 1.0])
    half /= np.linalg.norm(half)
    s = np.clip((n * half).sum(2), 0, 1) ** power * spec
    light = np.array(ambient)[None, None, :] + diffuse[..., None] * np.array(sun)[None, None, :]
    return np.clip(albedo * light + s[..., None] * 255, 0, 255)
