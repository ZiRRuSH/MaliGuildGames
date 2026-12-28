"""Art for the lobby's room view: the footprints at a darts spot, and the
halo and edge around an open seat.

    python3 art/make_lobby.py media/lobby

White with soft edges, tinted in game.
"""
import os
import sys

from PIL import Image, ImageDraw, ImageFilter

SS = 4


def footprints(size=64):
    big = Image.new("L", (size * SS, size * SS), 0)
    d = ImageDraw.Draw(big)
    k = size * SS / 26
    for side in (-1, 1):
        x = 13 + side * 4.6
        d.ellipse([(x - 3.1) * k, 2.5 * k, (x + 3.1) * k, 14.5 * k], fill=255)
        d.ellipse([(x - 2.7) * k, 15.8 * k, (x + 2.7) * k, 22.5 * k], fill=255)
    alpha = big.filter(ImageFilter.GaussianBlur(SS * 0.6)).resize((size, size), Image.LANCZOS)
    out = Image.new("RGBA", (size, size), (255, 255, 255, 0))
    out.putalpha(alpha)
    return out


def ring(size, inner, outer, blur):
    big = Image.new("L", (size * SS, size * SS), 0)
    d = ImageDraw.Draw(big)
    c = size * SS / 2
    d.ellipse([c - outer * c, c - outer * c, c + outer * c, c + outer * c], fill=255)
    d.ellipse([c - inner * c, c - inner * c, c + inner * c, c + inner * c], fill=0)
    alpha = big.filter(ImageFilter.GaussianBlur(SS * blur)).resize((size, size), Image.LANCZOS)
    out = Image.new("RGBA", (size, size), (255, 255, 255, 0))
    out.putalpha(alpha)
    return out


def main(out):
    os.makedirs(out, exist_ok=True)
    footprints().save(os.path.join(out, "footprints.png"))
    # The halo is drawn 1.7 times the token's size; the token's edge sits at 0.59 of it.
    ring(64, 0.5, 0.86, 3.2).save(os.path.join(out, "seat-halo.png"))
    ring(64, 0.84, 1.0, 0.5).save(os.path.join(out, "seat-edge.png"))


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else "media/lobby")
