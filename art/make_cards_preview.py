"""Puts cards together from the layers exactly as games/Cards.lua does, to check the art."""
from pathlib import Path

import numpy as np
from PIL import Image, ImageChops

# Kept in step with DECKS and the layout in games/Cards.lua.
DECKS = {
    "classic": dict(face=(246, 240, 226), red=(186, 28, 40), black=(26, 26, 32), trim=(176, 138, 60),
                    steel=(206, 208, 216), glow=None),
    "mali": dict(face=(38, 26, 56), red=(236, 92, 196), black=(214, 200, 246), trim=(160, 110, 230),
                 steel=(196, 188, 222), glow=(200, 90, 240)),
    "tavern": dict(face=(232, 212, 172), red=(150, 40, 28), black=(52, 36, 26), trim=(190, 140, 60),
                   steel=(200, 196, 188), glow=None),
    "fel": dict(face=(22, 32, 20), red=(140, 236, 70), black=(222, 228, 200), trim=(110, 200, 60),
                steel=(196, 206, 190), glow=(120, 240, 60)),
    "frost": dict(face=(236, 244, 250), red=(176, 34, 76), black=(28, 46, 84), trim=(110, 170, 220),
                  steel=(200, 214, 230), glow=None),
}
SUITS = "cdhs"
COURT = "JQK"
SLOT_W, SLOT_H, PAD_X, PAD_Y, PER_ROW, PER_ATLAS = 146, 204, 9, 12, 7, 35
GLOW_W, GLOW_H, GPAD_X, GPAD_Y, GPER_ROW = 73, 102, 4, 6, 14
RING, PANEL, TRIM, STEEL, CAP, WORD = 52, 53, 54, 57, 60, 64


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
        f = st["face"]
        lift = 16 if sum(f) < 300 else 0
        panel = tuple(int(v * 0.92 + lift) for v in f)
        return [(PANEL, panel), (TRIM + k, st["trim"]), (40 + k * 4 + suit, color), (STEEL + k, st["steel"])], None
    if rank == "A":
        return [(RING, st["trim"]), (36 + suit, color)], 36 + suit
    n = 10 if rank == "T" else int(rank)
    return [((n - 2) * 4 + suit, color)], (n - 2) * 4 + suit


def card(parts, deck, code, w):
    st = DECKS[deck]
    out = tinted(parts["face"].crop((64, 38, 192, 218)), st["face"])
    layers, glow = layers_for(deck, code)
    if glow is not None and st["glow"]:
        out = add(out, glow_slot(parts, glow), st["glow"], 0.6)
    for index, color in layers:
        out.alpha_composite(tinted(slot(parts, index), color))
    return out.resize((int(w), int(w * 180 / 128)), Image.LANCZOS)


def joker(parts, deck, big, w):
    return card(parts, deck, "BJ" if big else "LJ", w)


def load(folder):
    folder = Path(folder)
    parts = {name: Image.open(folder / f"{name}.tga").convert("RGBA")
             for name in ("face", "layers-a", "layers-b", "glow")}
    for deck in DECKS:
        parts["back-" + deck] = Image.open(folder / f"back-{deck}.tga").crop((64, 38, 192, 218))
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
