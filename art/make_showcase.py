"""Showcase pictures for the CurseForge page: one game's looks side by side, each
titled with its room and captioned with what it's made of, on the dark backdrop the
chess sets picture uses. The pictures come from the render tools in tests/.

Run: python3 art/make_showcase.py <out.jpg> <columns> <title|caption|picture|x0,y0,x1,y1> ...
     python3 art/make_showcase.py <out.jpg> rows <caption|picture|x0,y0,x1,y1> ... / ...
The second form is a collage: each row's pictures share a height and fill the width,
captioned underneath, with "/" between rows.
"""
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont

MEDIA = Path(__file__).resolve().parent.parent / "media"
BACK = (20, 19, 27)
TITLE = ImageFont.truetype(str(MEDIA / "fonts" / "Poppins-Bold.ttf"), 24)
CAPTION = ImageFont.truetype(str(MEDIA / "Inter-Regular.ttf"), 15)
WIDTH, GAP, MARGIN, RADIUS = 1600, 34, 30, 12


def rounded(image):
    shape = Image.new("L", image.size, 0)
    ImageDraw.Draw(shape).rounded_rectangle([0, 0, image.width - 1, image.height - 1], RADIUS, fill=255)
    image.putalpha(shape)
    return image


def showcase(out, columns, items):
    cell = (WIDTH - 2 * MARGIN - (columns - 1) * GAP) // columns
    tiles = []
    for title, caption, path, box in items:
        picture = Image.open(path).convert("RGB").crop(box)
        picture = picture.resize((cell, round(cell * picture.height / picture.width)), Image.LANCZOS)
        tiles.append((title, caption, rounded(picture.convert("RGBA"))))
    rows = [tiles[i:i + columns] for i in range(0, len(tiles), columns)]
    row_h = max(t[2].height for t in tiles) + 44 + 32
    canvas = Image.new("RGBA", (WIDTH, 2 * MARGIN - 10 + len(rows) * row_h), BACK + (255,))
    draw = ImageDraw.Draw(canvas)
    y = MARGIN - 6
    for row in rows:
        x = (WIDTH - len(row) * cell - (len(row) - 1) * GAP) // 2
        for title, caption, picture in row:
            draw.text((x + cell / 2, y + 26), title, font=TITLE, fill=(255, 255, 255), anchor="ms")
            shadow = Image.new("RGBA", canvas.size, (0, 0, 0, 0))
            ImageDraw.Draw(shadow).rounded_rectangle([x, y + 44 + 6, x + cell, y + 44 + 6 + picture.height],
                                                     RADIUS, fill=(0, 0, 0, 150))
            canvas.alpha_composite(shadow.filter(ImageFilter.GaussianBlur(8)))
            canvas.alpha_composite(picture, (x, y + 44))
            draw.text((x + cell / 2, y + 44 + picture.height + 10), caption, font=CAPTION,
                      fill=(168, 166, 184), anchor="mt")
            x += cell + GAP
        y += row_h
    canvas.convert("RGB").save(out, quality=92)


def collage(out, rows):
    pictures = [[(caption, Image.open(path).convert("RGB").crop(box)) for caption, path, box in row] for row in rows]
    heights = []
    for row in pictures:
        aspect = sum(p.width / p.height for _, p in row)
        heights.append(round((WIDTH - 2 * MARGIN - (len(row) - 1) * 20) / aspect))
    canvas = Image.new("RGBA", (WIDTH, MARGIN + sum(h + 46 for h in heights) + MARGIN - 16), BACK + (255,))
    draw = ImageDraw.Draw(canvas)
    y = MARGIN
    for row, height in zip(pictures, heights):
        x = MARGIN
        for caption, picture in row:
            width = round(height * picture.width / picture.height)
            tile = rounded(picture.resize((width, height), Image.LANCZOS).convert("RGBA"))
            shadow = Image.new("RGBA", canvas.size, (0, 0, 0, 0))
            ImageDraw.Draw(shadow).rounded_rectangle([x, y + 6, x + width, y + 6 + height], RADIUS, fill=(0, 0, 0, 150))
            canvas.alpha_composite(shadow.filter(ImageFilter.GaussianBlur(8)))
            canvas.alpha_composite(tile, (x, y))
            draw.text((x + width / 2, y + height + 10), caption, font=CAPTION, fill=(168, 166, 184), anchor="mt")
            x += width + 20
        y += height + 46
    canvas.convert("RGB").save(out, quality=92)


if __name__ == "__main__":
    if sys.argv[2] == "rows":
        rows, row = [], []
        for spec in sys.argv[3:]:
            if spec == "/":
                rows.append(row)
                row = []
                continue
            caption, path, box = spec.split("|")
            row.append((caption, path, tuple(int(v) for v in box.split(","))))
        collage(sys.argv[1], rows + [row])
        sys.exit()
    items = []
    for spec in sys.argv[3:]:
        title, caption, path, box = spec.split("|")
        items.append((title, caption, path, tuple(int(v) for v in box.split(","))))
    showcase(sys.argv[1], int(sys.argv[2]), items)
