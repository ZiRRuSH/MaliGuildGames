"""Draws Poppins Bold, outlined, into letter sheets for words that glide, and
Comic Relief in chalk for the darts scoreboards.

    python3 art/make_glyphs.py

The game snaps text to whole pixels, so slow-moving text steps. Letters drawn
as pictures can sit between pixels. This writes one sheet per size into
media/cards and the letters' places and widths into games/Glyphs.lua.
"""
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ART = Path(__file__).resolve().parent
ADDON = ART.parent
FONT = str(ADDON / "media/fonts/Poppins-Bold.ttf")
# Each sheet is drawn at twice the size it's shown at, so it stays crisp.
SIZES = {18: 36, 24: 48}
# Bigger words share a sheet drawn larger than they're shown.
SHARED = {40: 24}
CHARS = [chr(c) for c in range(32, 127)] + [chr(c) for c in range(0xC0, 0x100) if c not in (0xD7, 0xF7)] + ["·"]
# In the game a line of Poppins is as tall as its size, with the tops of the
# capitals a tenth of the size down and the baseline below them.
CAP_TOP = 0.1
SHEET_W = 1024
CHALK_FONT = str(ART / "fonts/ComicRelief-Bold.ttf")
# Names need every letter; the big totals only ever need numbers.
CHALK_SIZES = {14: (28, CHARS), 18: (36, list("0123456789 -"))}


def sheet(shown, drawn):
    font = ImageFont.truetype(FONT, drawn)
    stroke = max(1, round(drawn / 18))
    pad = stroke + 4
    # Room above the line for accents over capitals, and a gap between rows so
    # one letter never bleeds into the next.
    top = pad + int(drawn * 0.3)
    gap = 4
    cap = -font.getbbox("H", anchor="ls")[1]
    baseline = top + CAP_TOP * drawn + cap
    cell_h = int(top + pad + drawn * 1.32)
    places = []
    x = y = 0
    for ch in CHARS:
        advance = font.getlength(ch)
        w = int(advance + pad * 2 + 0.999)
        if x + w > SHEET_W:
            x, y = 0, y + cell_h + gap
        places.append((ch, x, y, w, advance))
        x += w + gap
    height = 1
    while height < y + cell_h:
        height *= 2
    img = Image.new("RGBA", (SHEET_W, height), (0, 0, 0, 0))
    draw = ImageDraw.Draw(img)
    for ch, gx, gy, w, advance in places:
        draw.text((gx + pad, gy + baseline), ch, font=font, fill=(255, 255, 255, 255), anchor="ls",
                  stroke_width=stroke, stroke_fill=(0, 0, 0, 255))
    name = f"glyphs-{shown}"
    img.save(ADDON / "media/cards" / (name + ".tga"))
    return name, height, cell_h, pad, top, places


def chalk_sheet(shown, drawn, chars):
    """Each letter twice, with different chalk grain, so a letter written twice doesn't look stamped."""
    font = ImageFont.truetype(CHALK_FONT, drawn)
    pad = 4
    top = pad + int(drawn * 0.3)
    gap = 4
    cap = -font.getbbox("H", anchor="ls")[1]
    baseline = top + CAP_TOP * drawn + cap
    cell_h = int(top + pad + drawn * 1.32)
    places = []
    x = y = 0
    for variant in (0, 1):
        for ch in chars:
            advance = font.getlength(ch)
            w = int(advance + pad * 2 + 0.999)
            if x + w > SHEET_W:
                x, y = 0, y + cell_h + gap
            places.append((ch, variant, x, y, w, advance))
            x += w + gap
    height = 1
    while height < y + cell_h:
        height *= 2
    mask = Image.new("L", (SHEET_W, height), 0)
    draw = ImageDraw.Draw(mask)
    for ch, _, gx, gy, w, advance in places:
        draw.text((gx + pad, gy + baseline), ch, font=font, fill=255, anchor="ls")
    rng = np.random.default_rng(shown)
    a = np.asarray(mask, float) / 255
    g = rng.random(a.shape)
    keep = np.clip(0.55 + g * 0.35, 0, 1)
    keep[g < 0.08] = 0.15
    chalk = Image.fromarray((np.clip(a * keep, 0, 1) * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(0.5))
    dust = mask.filter(ImageFilter.GaussianBlur(max(2, drawn / 9))).point(lambda v: int(v * 0.22))
    alpha = Image.fromarray(np.maximum(np.asarray(chalk), np.asarray(dust)).astype(np.uint8))
    img = Image.new("RGBA", (SHEET_W, height), (255, 255, 255, 0))
    img.putalpha(alpha)
    name = f"chalk-{shown}"
    img.save(ADDON / "media/cards" / (name + ".tga"))
    letters = {}
    for ch, variant, gx, gy, w, advance in places:
        if variant == 0:
            letters[ch] = [gx, gy, w, advance]
        else:
            letters[ch] += [gx, gy]
    return name, height, cell_h, pad, top, letters


def lua_string(ch):
    if ch == "\\":
        return '"\\\\"'
    if ch == '"':
        return '"\\""'
    return '"' + ch + '"'


def main():
    out = [
        "local _, ns = ...",
        "",
        "-- Made by art/make_glyphs.py: where each letter sits on its sheet, in sheet",
        "-- pixels: x, y, width and the distance to the next letter.",
        "ns.glyphs = {",
    ]
    for shown, drawn in SIZES.items():
        name, height, cell_h, pad, top, places = sheet(shown, drawn)
        out.append(f"    [{shown}] = {{ sheet = \"{name}\", width = {SHEET_W}, height = {height}, drawn = {drawn},")
        out.append(f"        cell = {cell_h}, pad = {pad}, top = {top}, letters = {{")
        line = "            "
        for ch, x, y, w, advance in places:
            item = f"[{lua_string(ch)}] = {{ {x}, {y}, {w}, {advance:.2f} }}, "
            if len(line) + len(item) > 116:
                out.append(line.rstrip())
                line = "            "
            line += item
        out.append(line.rstrip())
        out.append("        } },")
    out.append("}")
    for shown, source in SHARED.items():
        out.append(f"ns.glyphs[{shown}] = ns.glyphs[{source}]")
    out.append("")
    out.append("-- The chalk letters, each with a second hand at the last two numbers.")
    out.append("ns.chalkGlyphs = {")
    for shown, (drawn, chars) in CHALK_SIZES.items():
        name, height, cell_h, pad, top, letters = chalk_sheet(shown, drawn, chars)
        out.append(f"    [{shown}] = {{ sheet = \"{name}\", width = {SHEET_W}, height = {height}, drawn = {drawn},")
        out.append(f"        cell = {cell_h}, pad = {pad}, top = {top}, letters = {{")
        line = "            "
        for ch, (x, y, w, advance, x2, y2) in letters.items():
            item = f"[{lua_string(ch)}] = {{ {x}, {y}, {w}, {advance:.2f}, {x2}, {y2} }}, "
            if len(line) + len(item) > 116:
                out.append(line.rstrip())
                line = "            "
            line += item
        out.append(line.rstrip())
        out.append("        } },")
    out.append("}")
    (ADDON / "games/Glyphs.lua").write_text("\n".join(out) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
