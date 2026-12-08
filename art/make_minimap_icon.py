"""Round minimap version of the Mali Guild Games icon: transparent corners,
so the button's own ring (drawn in game in the theme's border color) frames it."""
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter

import make_jester_icon as icon

SIZE = icon.SIZE


ALERT = {
    "VIOLET": (230, 150, 30),
    "MAROON": (150, 50, 10),
    "LAVENDER_HIGH": (255, 240, 180),
    "LAVENDER_LOW": (250, 196, 70),
}


def alert_background():
    image = Image.new("RGBA", (SIZE, SIZE), (14, 9, 4, 255))
    image.alpha_composite(icon.radial(SIZE, (430, 80), 330, (170, 100, 20), 0.55))
    image.alpha_composite(icon.radial(SIZE, (256, 600), 360, (140, 50, 10), 0.7))
    return image


def alert_icon():
    """The same cap in warm gold, shown while lobby chat is unread."""
    saved = {name: getattr(icon, name) for name in ALERT}
    for name, color in ALERT.items():
        setattr(icon, name, color)
    try:
        return round_icon(alert_background())
    finally:
        for name, color in saved.items():
            setattr(icon, name, color)


def round_icon(base=None):
    mask = icon.concepts()["C3  final"]
    layer = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    layer.alpha_composite(icon.haze(mask))
    motif = icon.lavender_fill(mask).resize((SIZE, SIZE), Image.LANCZOS)
    shadow = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    shadow.putalpha(motif.getchannel("A").filter(ImageFilter.GaussianBlur(6)).point(lambda v: int(v * 0.6)))
    layer.alpha_composite(shadow, (0, 6))
    layer.alpha_composite(motif)
    # Shrunk a little so the side bells stay inside the circle.
    scaled = layer.resize((int(SIZE * 0.9), int(SIZE * 0.9)), Image.LANCZOS)
    image = base or icon.background()
    offset = (SIZE - scaled.width) // 2
    image.alpha_composite(scaled, (offset, offset + 14))
    circle = Image.new("L", (SIZE * 4, SIZE * 4), 0)
    ImageDraw.Draw(circle).ellipse([0, 0, SIZE * 4 - 1, SIZE * 4 - 1], fill=255)
    image.putalpha(circle.resize((SIZE, SIZE), Image.LANCZOS))
    return image


def preview(image, path):
    sizes = [160, 64, 32, 20]
    sheet = Image.new("RGBA", (sum(s + 24 for s in sizes) + 24, 200), (40, 46, 40, 255))
    x = 24
    for s in sizes:
        small = image.resize((s, s), Image.LANCZOS)
        sheet.alpha_composite(small, (x, 20 + (160 - s) // 2))
        x += s + 24
    sheet.save(path)


def main(out_dir):
    out = Path(out_dir)
    out.mkdir(parents=True, exist_ok=True)
    image = round_icon()
    image.resize((64, 64), Image.LANCZOS).save(out / "minimap.tga")
    preview(image, out / "minimap-preview.png")
    alert = alert_icon()
    alert.resize((64, 64), Image.LANCZOS).save(out / "minimap-alert.tga")
    preview(alert, out / "minimap-alert-preview.png")


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else "out")
