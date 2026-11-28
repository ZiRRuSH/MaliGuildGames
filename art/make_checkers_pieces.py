"""Mali checkers pieces: a man and a king, as fill, outline and glow layers.

Same layer scheme as the chess pieces (make_chess_pieces.py), so the game
tints them the same way: light pieces with a dark outline, dark pieces with
the board's edge color and a soft glow.
"""
import sys
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFilter

import make_chess_pieces as chess

GRID, SS = chess.GRID, chess.SS


def ring(draw, r, width):
    c = GRID / 2
    draw.ellipse([(c - r) * SS, (c - r) * SS, (c + r) * SS, (c + r) * SS], outline=255, width=int(width * SS))


def piece(name):
    """The silhouette and the carved detail: rims on every piece, a crown on the king."""
    mask, d = chess.canvas()
    detail, dd = chess.canvas()
    chess.ellipse(d, 128, 128, 104, 104)
    ring(dd, 80, 5)
    ring(dd, 62, 3)
    if name == "king":
        points = [(84, 150), (76, 96), (104, 120), (128, 80), (152, 120), (180, 96), (172, 150)]
        dd.polygon(chess.P(points), fill=255)
        dd.rectangle([84 * SS, 152 * SS, 172 * SS, 166 * SS], fill=255)
    return mask, detail


def export(out):
    out.mkdir(parents=True, exist_ok=True)
    for name in ("man", "king"):
        fill, detail = piece(name)
        fill, detail = chess.shrink(fill, GRID), chess.shrink(detail, GRID)
        edge = ImageChops.subtract(fill.filter(ImageFilter.MaxFilter(11)), fill.filter(ImageFilter.MinFilter(5)))
        edge = ImageChops.lighter(edge, ImageChops.multiply(detail, fill))
        halo = fill.filter(ImageFilter.MaxFilter(17)).filter(ImageFilter.GaussianBlur(4))
        glow = ImageChops.subtract(halo, fill).point(lambda v: int(v * 0.6))
        for kind, mask in (("fill", fill), ("line", edge), ("glow", glow)):
            image = Image.new("RGBA", (64, 64), (255, 255, 255, 0))
            image.putalpha(mask.resize((64, 64), Image.LANCZOS))
            image.save(out / f"checker-{name}-{kind}.tga")


def preview(out, path):
    g = chess.GAME
    square = 56
    image = Image.new("RGBA", (square * 8 + 40, square * 3 + 40), (20, 18, 24, 255))
    for col in range(8):
        for row in range(3):
            dark = (row + col) % 2 == 1
            x, y = 20 + col * square, 20 + row * square
            ImageDraw.Draw(image).rectangle([x, y, x + square - 1, y + square - 1],
                                            fill=(g["dark_sq"] if dark else g["light_sq"]) + (255,))
            if dark and row != 1:
                white = row == 2
                name = "king" if col in (2, 5) else "man"
                p = Image.new("RGBA", (square - 6, square - 6), (0, 0, 0, 0))

                def layer(kind):
                    return Image.open(out / f"checker-{name}-{kind}.tga").getchannel("A").resize(p.size, Image.LANCZOS)
                if not white:
                    p.alpha_composite(chess.tint(layer("glow"), g["edge"], 0.7))
                p.alpha_composite(chess.tint(layer("fill"), g["white_fill"] if white else g["black_fill"]))
                p.alpha_composite(chess.tint(layer("line"), g["white_line"] if white else g["edge"]))
                image.alpha_composite(p, (x + 3, y + 3))
    image.convert("RGB").save(path)


if __name__ == "__main__":
    out = Path(sys.argv[1] if len(sys.argv) > 1 else "out")
    export(out)
    if "--preview" in sys.argv:
        preview(out, out / "checkers-preview.png")
