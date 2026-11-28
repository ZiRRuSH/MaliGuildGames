"""Mali Guild Games icon: a jester's cap in the Mali family style."""
import math
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont

SIZE = 512
SS = 4
BIG = SIZE * SS

BACKGROUND = (9, 7, 12)
RIM = (77, 64, 102)
LAVENDER_LOW = (184, 152, 238)
LAVENDER_HIGH = (226, 210, 255)
VIOLET = (120, 60, 210)
MAROON = (110, 22, 48)


def radial(size, center, radius, color, strength):
    layer = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    mask = Image.new("L", (size, size), 0)
    draw = ImageDraw.Draw(mask)
    steps = 60
    for i in range(steps):
        r = radius * (1 - i / steps)
        alpha = int(255 * strength * (i / steps) ** 1.6)
        draw.ellipse([center[0] - r, center[1] - r, center[0] + r, center[1] + r], fill=alpha)
    layer.paste(color + (255,), (0, 0), mask)
    return layer


def background():
    image = Image.new("RGBA", (SIZE, SIZE), BACKGROUND + (255,))
    image.alpha_composite(radial(SIZE, (430, 80), 330, (90, 40, 150), 0.55))
    image.alpha_composite(radial(SIZE, (256, 600), 360, (90, 18, 40), 0.7))
    return image


def haze(shape_mask):
    """A violet-to-maroon ember glow rising behind the motif."""
    small = shape_mask.resize((SIZE, SIZE), Image.LANCZOS)
    glow = small.filter(ImageFilter.GaussianBlur(30))
    gradient = Image.new("RGBA", (SIZE, SIZE))
    pixels = gradient.load()
    for y in range(SIZE):
        t = y / (SIZE - 1)
        color = tuple(int(VIOLET[i] * (1 - t) + MAROON[i] * t) for i in range(3))
        for x in range(SIZE):
            pixels[x, y] = color + (255,)
    flames = Image.new("L", (SIZE, SIZE), 0)
    draw = ImageDraw.Draw(flames)
    for i, (x, h) in enumerate([(150, 150), (215, 210), (256, 250), (300, 200), (365, 160)]):
        draw.polygon([(x - 46, 470), (x + 46, 470), (x + 8 * (-1) ** i, 470 - h - 120)], fill=150)
    flames = flames.filter(ImageFilter.GaussianBlur(30))
    merged = Image.new("L", (SIZE, SIZE))
    merged.putdata([max(int(a * 1.25), int(b * 1.5)) for a, b in zip(flames.get_flattened_data(), glow.get_flattened_data())])
    gradient.putalpha(merged.point(lambda v: min(235, v)))
    return gradient


def lavender_fill(mask):
    gradient = Image.new("RGBA", (BIG, BIG))
    draw = ImageDraw.Draw(gradient)
    for y in range(BIG):
        t = y / (BIG - 1)
        color = tuple(int(LAVENDER_HIGH[i] * (1 - t) + LAVENDER_LOW[i] * t) for i in range(3))
        draw.line([(0, y), (BIG, y)], fill=color + (255,))
    gradient.putalpha(mask)
    return gradient


def bezier(points, steps=60):
    out = []
    n = len(points) - 1
    for s in range(steps + 1):
        t = s / steps
        x = y = 0.0
        for i, (px, py) in enumerate(points):
            c = math.comb(n, i) * (1 - t) ** (n - i) * t ** i
            x += c * px
            y += c * py
        out.append((x * SS, y * SS))
    return out


def cubic(p0, p1, p2, p3, t):
    u = 1 - t
    x = u ** 3 * p0[0] + 3 * u * u * t * p1[0] + 3 * u * t * t * p2[0] + t ** 3 * p3[0]
    y = u ** 3 * p0[1] + 3 * u * u * t * p1[1] + 3 * u * t * t * p2[1] + t ** 3 * p3[1]
    return x, y


def horn(spine, base_width, tip_width, steps=80):
    """A floppy cap point: a tapered stroke along a curved spine."""
    centers = [cubic(*spine, s / steps) for s in range(steps + 1)]
    left, right = [], []
    for i, (x, y) in enumerate(centers):
        ax, ay = centers[max(i - 1, 0)]
        bx, by = centers[min(i + 1, steps)]
        dx, dy = bx - ax, by - ay
        length = math.hypot(dx, dy) or 1
        nx, ny = -dy / length, dx / length
        t = i / steps
        half = (base_width * (1 - t) ** 1.2 + tip_width * (1 - (1 - t) ** 1.2)) / 2
        left.append(((x + nx * half) * SS, (y + ny * half) * SS))
        right.append(((x - nx * half) * SS, (y - ny * half) * SS))
    return left + right[::-1], centers[-1]


def bell(draw, center, radius, ring=7):
    x, y = center[0] * SS, center[1] * SS
    r = radius * SS
    edge = r + ring * SS
    draw.ellipse([x - edge, y - edge, x + edge, y + edge], fill=0)
    draw.ellipse([x - r, y - r, x + r, y + r], fill=255)
    draw.ellipse([x - r * 0.22, y + r * 0.28, x + r * 0.22, y + r * 0.72], fill=0)


def cap(horns, band, bell_radius, gap=9):
    mask = Image.new("L", (BIG, BIG), 0)
    draw = ImageDraw.Draw(mask)
    tips = []
    for spine, base_width, drop in horns:
        outline, tip = horn(spine, base_width, 12)
        draw.polygon(outline, fill=255)
        draw.line(outline + [outline[0]], fill=0, width=gap * SS, joint="curve")
        draw.polygon(outline, fill=255)
        tips.append((tip, drop))
    left, top, right, bottom, sag = band
    upper = bezier([(left, top), (256, top + sag), (right, top)])
    lower = bezier([(right, bottom), (256, bottom + sag), (left, bottom)])
    draw.line(bezier([(left - 12, top - 4), (256, top + sag - 4), (right + 12, top - 4)]),
              fill=0, width=gap * SS)
    draw.polygon(upper + lower, fill=255)
    for (x, y), drop in tips:
        if drop:
            draw.line([(x * SS, y * SS), (x * SS, (y + drop) * SS)], fill=255, width=8 * SS)
            bell(draw, (x, y + drop + bell_radius * 0.6), bell_radius)
        else:
            bell(draw, (x, y - bell_radius * 0.55), bell_radius)
    return mask


SIDES = [
    (((190, 350), (176, 196), (90, 140), (54, 236)), 100, 12),
    (((322, 350), (336, 196), (422, 140), (458, 236)), 100, 12),
]
BAND = (114, 334, 398, 408, 30)


def concepts():
    return {
        "C3  final": cap(SIDES + [
            (((256, 350), (256, 200), (286, 96), (330, 110)), 96, 12),
        ], BAND, 30),
    }


def render(mask):
    image = background()
    image.alpha_composite(haze(mask))
    motif = lavender_fill(mask).resize((SIZE, SIZE), Image.LANCZOS)
    shadow = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    shadow.putalpha(motif.getchannel("A").filter(ImageFilter.GaussianBlur(6)).point(lambda v: int(v * 0.6)))
    image.alpha_composite(shadow, (0, 6))
    image.alpha_composite(motif)
    rim = ImageDraw.Draw(image)
    rim.rectangle([0, 0, SIZE - 1, SIZE - 1], outline=RIM + (255,), width=8)
    return image.convert("RGB")


def sheet(icons, path):
    sizes = [160, 64, 32, 20]
    pad, label_h = 28, 34
    width = pad + sum(s + pad for s in sizes)
    row_h = 160 + label_h + pad
    out = Image.new("RGB", (width, pad + row_h * len(icons)), (24, 22, 28))
    draw = ImageDraw.Draw(out)
    font = ImageFont.truetype("/usr/share/fonts/opentype/inter/Inter-Medium.otf", 18)
    for row, (name, icon) in enumerate(icons.items()):
        y = pad + row * row_h
        draw.text((pad, y), name, fill=(214, 200, 240), font=font)
        x = pad
        for s in sizes:
            small = icon.resize((s, s), Image.LANCZOS)
            out.paste(small, (x, y + label_h + (160 - s) // 2))
            x += s + pad
    out.save(path)


def main(out_dir):
    out = Path(out_dir)
    out.mkdir(parents=True, exist_ok=True)
    icons = {name: render(mask) for name, mask in concepts().items()}
    sheet(icons, out / "icon-preview.png")
    icon = icons["C3  final"]
    icon.save(out / "icon-512.png")
    icon.resize((64, 64), Image.LANCZOS).save(out / "icon.tga")


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else "out")
