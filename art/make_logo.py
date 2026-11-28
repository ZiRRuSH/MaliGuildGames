"""CurseForge logo for Mali Guild Games, in the Mali family logo style."""
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont

import make_jester_icon as icon

SIZE = 1024
FONT = "/usr/share/fonts/truetype/google-fonts/ofl/crimsontext/CrimsonText-SemiBold.ttf"
RIM = icon.RIM
INNER = (120, 100, 158)
RULE = (150, 130, 190)
TEXT_TOP = (226, 210, 255)
TEXT_BOTTOM = (200, 202, 214)
DIAMOND = (184, 152, 238)


def motif_layer():
    mask = icon.concepts()["C3  final"]
    layer = Image.new("RGBA", (icon.SIZE, icon.SIZE), (0, 0, 0, 0))
    glow = icon.haze(mask)
    fade = Image.new("L", (icon.SIZE, icon.SIZE), 0)
    ImageDraw.Draw(fade).ellipse([40, 30, icon.SIZE - 40, icon.SIZE - 20], fill=255)
    fade = fade.filter(ImageFilter.GaussianBlur(60))
    alpha = Image.new("L", fade.size)
    alpha.putdata([a * f // 255 for a, f in zip(glow.getchannel("A").get_flattened_data(), fade.get_flattened_data())])
    glow.putalpha(alpha)
    layer.alpha_composite(glow)
    motif = icon.lavender_fill(mask).resize((icon.SIZE, icon.SIZE), Image.LANCZOS)
    shadow = Image.new("RGBA", (icon.SIZE, icon.SIZE), (0, 0, 0, 0))
    shadow.putalpha(motif.getchannel("A").filter(ImageFilter.GaussianBlur(6)).point(lambda v: int(v * 0.6)))
    layer.alpha_composite(shadow, (0, 6))
    layer.alpha_composite(motif)
    return layer


def background():
    image = Image.new("RGBA", (SIZE, SIZE), icon.BACKGROUND + (255,))
    image.alpha_composite(icon.radial(SIZE, (860, 150), 660, (90, 40, 150), 0.55))
    image.alpha_composite(icon.radial(SIZE, (512, 1200), 720, (90, 18, 40), 0.7))
    return image


def diamond(draw, x, y, r, fill):
    draw.polygon([(x, y - r), (x + r, y), (x, y + r), (x - r, y)], fill=fill)


def frame(image):
    draw = ImageDraw.Draw(image)
    outer, inner = 26, 46
    draw.rectangle([outer, outer, SIZE - 1 - outer, SIZE - 1 - outer], outline=RIM + (255,), width=6)
    draw.rectangle([inner, inner, SIZE - 1 - inner, SIZE - 1 - inner], outline=INNER + (255,), width=2)
    for x in (outer + 3, SIZE - 1 - outer - 3):
        for y in (outer + 3, SIZE - 1 - outer - 3):
            diamond(draw, x, y, 20, icon.BACKGROUND + (255,))
            diamond(draw, x, y, 15, DIAMOND + (255,))


def spaced_text(text, size, tracking):
    font = ImageFont.truetype(FONT, size)
    widths = [font.getlength(ch) for ch in text]
    total = int(sum(widths) + tracking * (len(text) - 1))
    ascent, descent = font.getmetrics()
    mask = Image.new("L", (total + 4, ascent + descent), 0)
    draw = ImageDraw.Draw(mask)
    x = 0
    for ch, width in zip(text, widths):
        draw.text((x, 0), ch, font=font, fill=255)
        x += width + tracking
    box = mask.getbbox()
    mask = mask.crop(box)
    gradient = Image.new("RGBA", mask.size)
    gd = ImageDraw.Draw(gradient)
    for y in range(mask.size[1]):
        t = y / max(1, mask.size[1] - 1)
        color = tuple(int(TEXT_TOP[i] * (1 - t) + TEXT_BOTTOM[i] * t) for i in range(3))
        gd.line([(0, y), (mask.size[0], y)], fill=color + (255,))
    gradient.putalpha(mask)
    return gradient


def title(image, text, size, tracking, center_y):
    words = spaced_text(text, size, tracking)
    w, h = words.size
    x, y = (SIZE - w) // 2, center_y - h // 2
    shadow = Image.new("RGBA", words.size, (0, 0, 0, 0))
    shadow.putalpha(words.getchannel("A").filter(ImageFilter.GaussianBlur(5)).point(lambda v: int(v * 0.7)))
    image.alpha_composite(shadow, (x, y + 4))
    image.alpha_composite(words, (x, y))
    draw = ImageDraw.Draw(image)
    span = min(w + 90, SIZE - 2 * 110)
    left, right = (SIZE - span) // 2, (SIZE + span) // 2
    for rule_y in (y - 34, y + h + 34):
        draw.line([(left, rule_y), (right, rule_y)], fill=RULE + (255,), width=2)
        diamond(draw, left, rule_y, 6, RULE + (255,))
        diamond(draw, right, rule_y, 6, RULE + (255,))


def logo(text, size=100, tracking=20):
    image = background()
    art = motif_layer().resize((640, 640), Image.LANCZOS)
    image.alpha_composite(art, ((SIZE - 640) // 2, 80))
    title(image, text, size, tracking, 800)
    frame(image)
    return image.convert("RGB")


def main(out_dir):
    out = Path(out_dir)
    out.mkdir(parents=True, exist_ok=True)
    variants = {"mali-games": "MALI GAMES", "guild-games": "GUILD GAMES"}
    previews = []
    for slug, text in variants.items():
        image = logo(text)
        image.save(out / f"logo-{slug}-1024.png")
        image.resize((512, 512), Image.LANCZOS).save(out / f"logo-{slug}-512.png")
        small = image.resize((400, 400), Image.LANCZOS)
        small.save(out / f"logo-{slug}-400.png")
        previews.append(small)
    sheet = Image.new("RGB", (848, 448), (24, 22, 28))
    for i, preview in enumerate(previews):
        sheet.paste(preview, (16 + i * 416, 24))
    sheet.save(out / "logo-compare.png")


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else "out")
