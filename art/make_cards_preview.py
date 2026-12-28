"""Puts cards together from the layers exactly as games/Cards.lua does, to check the art."""
from pathlib import Path

import numpy as np
from PIL import Image, ImageChops

# Kept in step with DECKS and the layout in games/Cards.lua.
DECKS = {
    "classic": dict(face=(246, 240, 226), red=(186, 28, 40), black=(26, 26, 32), trim=(176, 138, 60),
                    steel=(206, 208, 216), glow=None),
    "mali": dict(face=(34, 33, 38), red=(226, 66, 158), black=(120, 184, 255), trim=(186, 130, 255),
                 steel=(196, 188, 222), glow="suit", glow_alpha=0.3, rim=(186, 130, 255)),
    "tavern": dict(face=(232, 212, 172), red=(150, 40, 28), black=(52, 36, 26), trim=(190, 140, 60),
                   steel=(200, 196, 188), glow=None),
    "fel": dict(face=(34, 33, 38), red=(255, 128, 50), black=(220, 146, 255), trim=(124, 186, 94),
                steel=(196, 206, 190), glow="suit", glow_alpha=0.3, rim=(124, 186, 94)),
    "frost": dict(face=(244, 238, 228), red=(178, 40, 112), black=(52, 40, 124), trim=(206, 168, 84),
                  steel=(214, 214, 226), glow=(190, 150, 255), glow_alpha=0.3, rim=(206, 172, 96)),
}
SUITS = "cdhs"
COURT = "JQK"
SLOT_W, SLOT_H, PAD_X, PAD_Y, PER_ROW, PER_ATLAS = 146, 204, 9, 12, 7, 35
GLOW_W, GLOW_H, GPAD_X, GPAD_Y, GPER_ROW = 73, 102, 4, 6, 14
RING, TRIM, STEEL, CAP, WORD = 52, 53, 56, 59, 63


def tinted(img, color, alpha=1.0):
    img = img.convert("RGBA")
    tint = Image.new("RGBA", img.size, tuple(color) + (255,))
    out = ImageChops.multiply(img, tint)
    a = np.array(img.getchannel("A"), float) * alpha
    out.putalpha(Image.fromarray(a.astype(np.uint8)))
    return out


def slot(parts, index):
    atlas = parts["layers-a"] if index < PER_ATLAS else parts["layers-b"]
    j = index % PER_ATLAS
    x, y = (j % PER_ROW) * SLOT_W + PAD_X, (j // PER_ROW) * SLOT_H + PAD_Y
    return atlas.crop((x, y, x + 128, y + 180))


def glow_slot(parts, index):
    x, y = (index % GPER_ROW) * GLOW_W + GPAD_X, (index // GPER_ROW) * GLOW_H + GPAD_Y
    return parts["glow"].crop((x, y, x + 64, y + 90)).resize((128, 180), Image.LANCZOS)


def add(card, layer, color, alpha):
    a = np.array(tinted(layer, color, alpha), float)
    b = np.array(card, float)
    b[..., :3] = np.clip(b[..., :3] + a[..., :3] * (a[..., 3:] / 255), 0, 255)
    return Image.fromarray(b.astype(np.uint8), "RGBA")


def layers_for(deck, code):
    """The layers and tints Cards.lua uses for a card, bottom first, and its glow."""
    st = DECKS[deck]
    if code in ("BJ", "LJ"):
        big = code == "BJ"
        tints = [st["red"], st["trim"], st["black"], st["trim"]] if big else [st["black"]] * 3 + [st["trim"]]
        return [(CAP + i, t) for i, t in enumerate(tints)] + [(WORD, st["red"] if big else st["black"])], None
    rank, suit = code[0], SUITS.index(code[1])
    color = st["red"] if code[1] in "dh" else st["black"]
    if rank in COURT:
        k = COURT.index(rank)
        return [(TRIM + k, st["trim"]), (40 + k * 4 + suit, color), (STEEL + k, st["steel"])], None
    if rank == "A":
        return [(RING, st["trim"]), (36 + suit, color)], 36 + suit
    n = 10 if rank == "T" else int(rank)
    return [((n - 2) * 4 + suit, color)], (n - 2) * 4 + suit


def card(parts, deck, code, w):
    st = DECKS[deck]
    out = tinted(parts["face"].crop((64, 38, 192, 218)), st["face"])
    layers, glow = layers_for(deck, code)
    if glow is not None and st["glow"]:
        color = (st["red"] if code[1] in "dh" else st["black"]) if st["glow"] == "suit" else st["glow"]
        out = add(out, glow_slot(parts, glow), color, st.get("glow_alpha", 0.6))
    for index, color in layers:
        out.alpha_composite(tinted(slot(parts, index), color))
    if st.get("rim"):
        out.alpha_composite(tinted(parts["card-frame"], st["rim"], 0.32))
        out.alpha_composite(tinted(parts["card-rim"], st["rim"], 0.9))
    return out.resize((int(w), int(w * 180 / 128)), Image.LANCZOS)


def joker(parts, deck, big, w):
    return card(parts, deck, "BJ" if big else "LJ", w)


def load(folder):
    folder = Path(folder)
    parts = {name: Image.open(folder / f"{name}.png").convert("RGBA")
             for name in ("face", "layers-a", "layers-b", "glow")}
    for name in ("card-rim", "card-frame"):
        parts[name] = Image.open(folder / f"{name}.png").convert("RGBA").crop((64, 38, 192, 218))
    for deck in DECKS:
        parts["back-" + deck] = Image.open(folder / f"back-{deck}.png").crop((64, 38, 192, 218))
    return parts


def render(folder, path):
    parts = load(folder)
    w = 110
    h = int(w * 180 / 128)
    codes = ["As", "Kh", "Qc", "Jd", "Th", "7s", "3d"]
    sheet = Image.new("RGBA", (40 + (len(codes) + 3) * (w + 12), 30 + 5 * (h + 20)), (30, 60, 40, 255))
    for r, deck in enumerate(DECKS):
        y = 20 + r * (h + 20)
        x = 20
        for code in codes:
            sheet.alpha_composite(card(parts, deck, code, w), (x, y))
            x += w + 12
        sheet.alpha_composite(joker(parts, deck, True, w), (x, y))
        x += w + 12
        sheet.alpha_composite(joker(parts, deck, False, w), (x, y))
        x += w + 12
        sheet.alpha_composite(parts["back-" + deck].resize((w, h), Image.LANCZOS), (x, y))
    sheet.convert("RGB").save(path)


NAMES = {"classic": "Card Room", "mali": "Lounge", "tavern": "Tavern", "fel": "Eldritch", "frost": "Celestial"}
SHOWN = {"classic": "Kh", "mali": "Qs", "tavern": "Jd", "fel": "Kc", "frost": "Qh"}


def decks_picture(folder, path):
    """Each room's deck, its back with a picture card over it, for the README."""
    from PIL import ImageDraw, ImageFilter, ImageFont
    parts = load(folder)
    title = ImageFont.truetype(str(Path(__file__).resolve().parent.parent / "media" / "fonts" / "Poppins-Bold.ttf"), 20)
    w = 144
    h = int(w * 180 / 128)
    sheet = Image.new("RGBA", (1600, 323), (20, 19, 27, 255))
    draw = ImageDraw.Draw(sheet)
    for i, deck in enumerate(DECKS):
        cx = 180 + i * 310
        draw.text((cx, 50), NAMES[deck], font=title, fill=(255, 255, 255), anchor="ms")
        back = parts["back-" + deck].convert("RGBA").resize((w, h), Image.LANCZOS)
        face = card(parts, deck, SHOWN[deck], w)
        for picture, x, y in ((back, cx - 132, 70), (face, cx - 12, 92)):
            shadow = Image.new("RGBA", sheet.size, (0, 0, 0, 0))
            shadow.paste((0, 0, 0, 140), (x + 3, y + 6), picture.split()[3])
            sheet.alpha_composite(shadow.filter(ImageFilter.GaussianBlur(6)))
            sheet.alpha_composite(picture, (x, y))
    sheet.convert("RGB").save(path, quality=92)


if __name__ == "__main__":
    import sys
    decks_picture(sys.argv[1], sys.argv[2])
