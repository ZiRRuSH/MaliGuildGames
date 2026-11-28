"""Mali letter tokens: a player's initial on a round token, drawn as art so it
sits dead center at any size (a font in a tiny circle never quite does).

Each token is white on transparent so the game can tint it with the class color.
Run with an output folder; --preview draws a comparison sheet.
"""
import sys
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFont

SIZE = 64
SS = 8
BIG = SIZE * SS
FONT = "/usr/share/fonts/opentype/inter/InterDisplay-Black.otf"
LETTERS = "ABCDEFGHIJKLMNOPQRSTUVWXYZ"


def letter_mask(letter, height):
    """The letter alone, centered on its own ink rather than the font's line box."""
    font = ImageFont.truetype(FONT, int(height * BIG))
    box = font.getbbox(letter)
    mask = Image.new("L", (BIG, BIG), 0)
    draw = ImageDraw.Draw(mask)
    x = (BIG - (box[2] - box[0])) / 2 - box[0]
    y = (BIG - (box[3] - box[1])) / 2 - box[1]
    draw.text((x, y), letter, fill=255, font=font)
    return mask


def disc(scale=1.0):
    mask = Image.new("L", (BIG, BIG), 0)
    pad = BIG * (1 - scale) / 2 + SS
    ImageDraw.Draw(mask).ellipse([pad, pad, BIG - pad, BIG - pad], fill=255)
    return mask


def gem(scale=1.0):
    """An eight-sided cut, after the Mali Shard pieces."""
    mask = Image.new("L", (BIG, BIG), 0)
    r = (BIG / 2 - SS) * scale
    c = BIG / 2
    k = r * 0.414
    points = [(c - k, c - r), (c + k, c - r), (c + r, c - k), (c + r, c + k),
              (c + k, c + r), (c - k, c + r), (c - r, c + k), (c - r, c - k)]
    ImageDraw.Draw(mask).polygon(points, fill=255)
    return mask


def knockout(letter):
    return ImageChops.subtract(disc(), letter_mask(letter, 0.5))


def gem_knockout(letter):
    return ImageChops.subtract(gem(), letter_mask(letter, 0.48))


def small(mask, size=SIZE):
    return mask.resize((size, size), Image.LANCZOS)


def export(out):
    """One letter layer per letter (shared by both avatar styles) and the badge ring."""
    out.mkdir(parents=True, exist_ok=True)
    def save(mask, name):
        image = Image.new("RGBA", (SIZE, SIZE), (255, 255, 255, 0))
        image.putalpha(small(mask))
        image.save(out / f"{name}.tga")
    for letter in LETTERS:
        save(letter_mask(letter, 0.48), "letter-" + letter.lower())
    save(letter_mask("?", 0.48), "letter-unknown")
    save(ImageChops.subtract(disc(), disc(0.78)), "token-ring")


# Preview

CLASS = {
    "Mage": (63, 199, 235), "Druid": (255, 124, 10), "Paladin": (244, 140, 186), "Priest": (240, 240, 240),
    "Rogue": (255, 244, 104), "Warlock": (135, 136, 238), "Hunter": (170, 211, 114), "Death Knight": (196, 30, 58),
}
BACK = (20, 18, 24)
TOKEN_BACK = (16, 13, 22)


def tint(mask, color, size):
    layer = Image.new("RGBA", (size, size), color + (0,))
    layer.putalpha(small(mask, size))
    return layer


def token(style, letter, color, size):
    image = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    if style == "knockout":
        image.alpha_composite(tint(disc(0.96), TOKEN_BACK, size))
        image.alpha_composite(tint(knockout(letter), color, size))
    elif style == "badge":
        ring = ImageChops.subtract(disc(), disc(0.8))
        image.alpha_composite(tint(disc(), TOKEN_BACK, size))
        image.alpha_composite(tint(ring, color, size))
        image.alpha_composite(tint(letter_mask(letter, 0.44), color, size))
    elif style == "gem":
        image.alpha_composite(tint(gem(0.96), TOKEN_BACK, size))
        image.alpha_composite(tint(gem_knockout(letter), color, size))
    elif style == "font":
        # Roughly what the game does today: a font letter on a disc, centered on its line box.
        image.alpha_composite(tint(disc(), color, size))
        font = ImageFont.truetype("/usr/share/fonts/opentype/inter/Inter-Medium.otf", max(6, int(size * 0.55)))
        ImageDraw.Draw(image).text((size / 2 + 1, size / 2 + 1), letter, fill=(16, 13, 22), font=font, anchor="mm")
    return image


def icon(name, size, color):
    mask = Image.open(Path(__file__).parent.parent / "media" / "icons" / f"{name}.tga").getchannel("A")
    layer = Image.new("RGBA", (size, size), color + (0,))
    layer.putalpha(mask.resize((size, size), Image.LANCZOS))
    return layer


def table_picture(kind, seats, game, size=56):
    """Old: a tabletop seen from above with a seat each side. New: the game on the tabletop."""
    image = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    top = int(size * 0.38) if kind == "old" else int(size * 0.44)
    table = Image.new("RGBA", (top, top), (0, 0, 0, 0))
    table.alpha_composite(tint(disc(), (77, 51, 115), top))
    if kind == "new":
        ring = ImageChops.subtract(disc(), disc(0.86))
        table.alpha_composite(tint(ring, (140, 116, 180), top))
        glyph = icon(game, int(top * 0.62), (236, 228, 250))
        table.alpha_composite(glyph, ((top - glyph.width) // 2, (top - glyph.height) // 2))
    image.alpha_composite(table, ((size - top) // 2, (size - top) // 2))
    seat = int(size * 0.32)
    for index, who in enumerate(seats):
        x = 0 if index == 0 else size - seat
        y = (size - seat) // 2
        if who:
            letter, color = who
            piece = token("font" if kind == "old" else "knockout", letter, color, seat)
        else:
            piece = Image.new("RGBA", (seat, seat), (0, 0, 0, 0))
            piece.alpha_composite(tint(ImageChops.subtract(disc(), disc(0.8)), (120, 112, 140), seat))
            plus = icon("plus", int(seat * 0.6), (170, 160, 190))
            piece.alpha_composite(plus, ((seat - plus.width) // 2, (seat - plus.height) // 2))
        image.alpha_composite(piece, (x, y))
    return image


def preview(path):
    title = ImageFont.truetype("/usr/share/fonts/opentype/inter/Inter-Medium.otf", 18)
    label = ImageFont.truetype("/usr/share/fonts/opentype/inter/Inter-Medium.otf", 13)
    sample = [("M", CLASS["Warlock"]), ("J", CLASS["Priest"]), ("I", CLASS["Druid"]), ("W", CLASS["Mage"]),
              ("A", CLASS["Paladin"]), ("Q", CLASS["Hunter"]), ("G", CLASS["Rogue"]), ("O", CLASS["Death Knight"])]
    styles = [("font", "Now: a font letter (for comparison)"), ("knockout", "1  Knockout: the letter cut out of the token"),
              ("badge", "2  Badge: a ring and the letter in class color"), ("gem", "3  Gem: knockout on a Mali Shard cut")]
    width, row_h = 900, 120
    image = Image.new("RGBA", (width, 40 + row_h * len(styles) + 260), BACK + (255,))
    draw = ImageDraw.Draw(image)
    for i, (style, name) in enumerate(styles):
        y = 16 + i * row_h
        draw.text((20, y), name, fill=(214, 200, 240), font=title)
        x = 20
        for letter, color in sample:
            image.alpha_composite(token(style, letter, color, 56), (x, y + 32))
            x += 64
        x += 16
        for size in (22, 20, 17, 13):
            for letter, color in sample[:3]:
                image.alpha_composite(token(style, letter, color, size), (x, y + 32 + (56 - size) // 2))
                x += size + 4
            x += 10
    y = 40 + row_h * len(styles)
    draw.text((20, y - 10), "Lobby table picture: now, and with the game on the tabletop (real size, then 3x)",
              fill=(214, 200, 240), font=title)
    rows = [("old", [("M", CLASS["Warlock"]), ("J", CLASS["Priest"])], "game-chess"),
            ("new", [("M", CLASS["Warlock"]), ("J", CLASS["Priest"])], "game-chess"),
            ("new", [("M", CLASS["Warlock"]), None], "game-four")]
    for j, (kind, seats, game) in enumerate(rows):
        x = 20 + j * 290
        pic = table_picture(kind, seats, game)
        image.alpha_composite(pic, (x, y + 30))
        big = pic.resize((pic.width * 3, pic.height * 3), Image.NEAREST)
        image.alpha_composite(big, (x + 70, y + 30))
        caption = {0: "Now", 1: "New: chess table", 2: "New: Four in a Row, empty seat"}[j]
        draw.text((x, y + 210), caption, fill=(150, 140, 170), font=label)
    image.convert("RGB").save(path)


if __name__ == "__main__":
    out = Path(sys.argv[1] if len(sys.argv) > 1 else "out")
    out.mkdir(parents=True, exist_ok=True)
    if "--preview" in sys.argv:
        preview(out / "letter-tokens-preview.png")
    if "--export" in sys.argv:
        export(out)
