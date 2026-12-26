"""Reads the renderer's float output into Pillow images, and shrinks RGBA with premultiplied alpha."""
import numpy as np
from PIL import Image


def read(path, size, channels):
    a = np.fromfile(path, np.float32).reshape(size, size, channels)
    return a


def to_image(a):
    mode = "RGBA" if a.shape[2] == 4 else "RGB"
    return Image.fromarray((np.clip(a, 0, 1) * 255 + 0.5).astype(np.uint8), mode)


def shrink(a, size):
    """Area-average an RGBA float image down to size, in premultiplied alpha."""
    s = a.shape[0] // size
    if a.shape[2] == 4:
        rgb, alpha = a[..., :3] * a[..., 3:4], a[..., 3:4]
        rgb = rgb.reshape(size, s, size, s, 3).mean((1, 3))
        alpha = alpha.reshape(size, s, size, s, 1).mean((1, 3))
        rgb = np.where(alpha > 1e-4, rgb / np.maximum(alpha, 1e-4), 0)
        return np.concatenate([rgb, alpha], 2)
    return a.reshape(size, s, size, s, a.shape[2]).mean((1, 3))


def edged(a, width=6, strength=0.55):
    """Darkens a thin band just inside the silhouette, the way a real edge catches less light."""
    from scipy.ndimage import gaussian_filter
    alpha = a[..., 3]
    inner = np.clip(alpha - gaussian_filter(alpha, width), 0, 1)
    out = a.copy()
    out[..., :3] *= (1 - strength * inner)[..., None]
    return out


def rimmed(a, color, width=10, strength=0.55):
    """Lights a thin band just inside the silhouette, like a light behind the piece catching its edge."""
    from scipy.ndimage import gaussian_filter
    alpha = a[..., 3]
    inner = np.clip(alpha - gaussian_filter(alpha, width), 0, 1) * 1.6
    out = a.copy()
    k = np.clip(inner * strength, 0, 1)[..., None]
    out[..., :3] = out[..., :3] * (1 - k) + np.array(color, np.float32)[None, None, :] / 255 * k
    return out
