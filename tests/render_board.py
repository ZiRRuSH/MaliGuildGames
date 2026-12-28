"""Draws a dump from render-board.lua the way the client would, roughly: fonts and buttons are approximate.

    texlua tests/render-board.lua . /tmp/dump.txt mali deck turn 7 5
    python3 tests/render_board.py /tmp/dump.txt board.png

Moments: turn (your turn on the flop), wait (waiting, pre-action boxes), show (end of a showdown).
"""
import math
import sys
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageFont

ADDON = Path(__file__).resolve().parent.parent
FONTS = {"regular": str(ADDON / "media/Inter-Regular.ttf"), "medium": str(ADDON / "media/Inter-Medium.ttf")}
cache = {}


def load(path):
    if path not in cache:
        rel = path.replace("\\", "/").split("MaliGuildGames/", 1)[-1]
        f = ADDON / (rel + ".png")
        if not f.exists():
            f = ADDON / (rel + ".tga")
        if not f.exists():
            f = ADDON / rel
        if path.endswith("WHITE8X8") or not f.exists():
            cache[path] = Image.new("RGBA", (8, 8), (255, 255, 255, 255))
        else:
            cache[path] = Image.open(f).convert("RGBA")
    return cache[path]


def Runs(text):
    """Text with |cffRRGGBB colors and |T inline icons, as drawable runs."""
    import re
    runs, color = [], None
    for part in re.split(r"(\|c[0-9a-fA-F]{8}|\|r|\|T[^|]*\|t)", text):
        if not part:
            continue
        if part.startswith("|c"):
            h = part[4:]
            color = (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16))
        elif part == "|r":
            color = None
        elif part.startswith("|T"):
            fields = part[2:-2].split(":")
            tint = tuple(int(v) for v in fields[-3:]) if len(fields) >= 12 else (255, 255, 255)
            runs.append(("icon", fields[0], tint))
        else:
            runs.append(("text", part, color))
    return runs


def render(dump, out, scale=2):
    lines = [l.rstrip("\n").split("|") for l in open(dump)]
    bw, bh = next((float(l[1]), float(l[2])) for l in lines if l[0] == "BOARD")
    regions = [l for l in lines if l[0] in ("Texture", "FontString")]
    regions.sort(key=lambda l: (int(l[5]), int(l[6]), int(l[7]), int(l[8])))
    W, H = int(bw * scale), int(bh * scale)
    canvas = Image.new("RGBA", (W, H), (22, 19, 28, 255))
    for r in regions:
        kind = r[0]
        l, t, rr, b = (float(v) * scale for v in r[1:5])
        alpha = float(r[9])
        # Like the client, a region covers the pixels whose centres fall inside it, so two
        # regions that meet leave neither a gap nor an overlap.
        px0, py0 = int(math.floor(l + 0.5)), int(math.floor(t + 0.5))
        w, h = int(math.floor(rr + 0.5)) - px0, int(math.floor(b + 0.5)) - py0
        if kind == "Texture":
            path, coords, color, vertex, blend = r[10], r[11], r[12], r[13], r[14]
            rotation = float(r[15]) if len(r) > 15 and r[15] else 0.0
            if w <= 0 or h <= 0:
                continue
            vr, vg, vb, va = (float(v) for v in vertex.split(","))
            if color:
                cr, cg, cb, ca = (float(v) for v in color.split(","))
                img = Image.new("RGBA", (w, h), (int(cr * 255), int(cg * 255), int(cb * 255), int(ca * 255)))
            elif path:
                src = load(path)
                c = [float(v) for v in coords.split(",")]
                if len(c) == 8:
                    # corners given one by one (a turned piece of an atlas): UL, LL, UR, LR.
                    # Like the client: a smaller copy of the texture (a mip) where it's drawn
                    # smaller than it is, and outside 0..1 the edge texels stretched out (CLAMP).
                    sw, sh = max(1, w), max(1, h)
                    dux, duy = (c[4] - c[0]) * src.width / sw, (c[5] - c[1]) * src.height / sw
                    dvx, dvy = (c[2] - c[0]) * src.width / sh, (c[3] - c[1]) * src.height / sh
                    texels = max(math.hypot(dux, duy), math.hypot(dvx, dvy))
                    level = max(0, int(math.floor(math.log2(texels)))) if texels > 1 else 0
                    mip = src
                    for _ in range(level):
                        if mip.width < 2 or mip.height < 2:
                            break
                        mip = mip.resize((max(1, mip.width // 2), max(1, mip.height // 2)), Image.BOX)
                    pad = 64
                    arr = np.pad(np.asarray(mip), ((pad, pad), (pad, pad), (0, 0)), mode="edge")
                    padded = Image.fromarray(arr, "RGBA")
                    ulx, uly, llx, lly, urx, ury = (v * d for v, d in zip(c[:6], (mip.width, mip.height) * 3))
                    fw, fh = max(rr - l, 1e-6), max(b - t, 1e-6)
                    ax, bx = (urx - ulx) / fw, (llx - ulx) / fh
                    ay, by = (ury - uly) / fw, (lly - uly) / fh
                    ox, oy = px0 - l, py0 - t
                    img = padded.transform((sw, sh), Image.AFFINE, (ax, bx, ulx + pad + ax * ox + bx * oy,
                                                                    ay, by, uly + pad + ay * ox + by * oy), resample=Image.BILINEAR)
                else:
                    x0, x1, y0, y1 = c[0] * src.width, c[1] * src.width, c[2] * src.height, c[3] * src.height
                    box = (int(round(min(x0, x1))), int(round(min(y0, y1))), int(round(max(x0, x1))), int(round(max(y0, y1))))
                    piece = src.crop(box)
                    if x0 > x1:
                        piece = piece.transpose(Image.FLIP_LEFT_RIGHT)
                    if y0 > y1:
                        piece = piece.transpose(Image.FLIP_TOP_BOTTOM)
                    if c[1] - c[0] > 1 or c[3] - c[2] > 1:
                        reps_x, reps_y = abs(c[1] - c[0]), abs(c[3] - c[2])
                        tile = src
                        big = Image.new("RGBA", (int(src.width * reps_x) + 1, int(src.height * reps_y) + 1))
                        for i in range(int(reps_x) + 1):
                            for j in range(int(reps_y) + 1):
                                big.paste(tile, (i * src.width, j * src.height))
                        piece = big.crop((0, 0, int(src.width * reps_x), int(src.height * reps_y)))
                    img = piece.resize((w, h), Image.LANCZOS)
            else:
                continue
            a = np.array(img, float)
            mask = r[16] if len(r) > 16 else ""
            if mask:
                m = np.array(load(mask).resize((w, h), Image.LANCZOS), float)[..., 3] / 255
                a[..., 3] *= m
            a[..., 0] *= vr
            a[..., 1] *= vg
            a[..., 2] *= vb
            a[..., 3] *= va * alpha
            x, y = px0, py0
            if rotation:
                im = Image.fromarray(np.clip(a, 0, 255).astype(np.uint8), "RGBA")
                im = im.rotate(math.degrees(rotation), expand=True, resample=Image.BICUBIC)
                x, y = int(round((l + rr) / 2 - im.width / 2)), int(round((t + b) / 2 - im.height / 2))
                a = np.array(im, float)
                h, w = a.shape[0], a.shape[1]
            if blend == "ADD":
                base = np.array(canvas, float)
                x0c, y0c = max(0, x), max(0, y)
                x1c, y1c = min(W, x + w), min(H, y + h)
                if x1c <= x0c or y1c <= y0c:
                    continue
                sub = a[y0c - y:y1c - y, x0c - x:x1c - x]
                base[y0c:y1c, x0c:x1c, :3] = np.clip(base[y0c:y1c, x0c:x1c, :3] + sub[..., :3] * sub[..., 3:] / 255, 0, 255)
                canvas = Image.fromarray(base.astype(np.uint8), "RGBA")
            else:
                layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
                layer.paste(Image.fromarray(np.clip(a, 0, 255).astype(np.uint8), "RGBA"), (x, y))
                canvas = Image.alpha_composite(canvas, layer)
        else:
            text, size, template, justify, color, sized = r[10].replace("\x01", "|"), float(r[11]), r[12], r[13], r[14], r[15]
            import re
            runs = Runs(text) if ("|T" in text or "|c" in text) else None
            text = re.sub(r"\|c[0-9a-fA-F]{8}", "", text).replace("|r", "")
            text = re.sub(r"\|T[^|]*\|t", "  ", text)
            if not text:
                continue
            if "Small" in template:
                size = 10 if size == 12 else size
            if "Large" in template:
                size = 15
            weight = "medium" if template.startswith("GameFontNormal") else "regular"
            path_font = r[17] if len(r) > 17 else ""
            flags = r[18] if len(r) > 18 else ""
            if path_font.lower().endswith(".ttf") and "fonts" in path_font:
                rel = path_font.replace("\\", "/").split("MaliGuildGames/", 1)[-1]
                font = ImageFont.truetype(str(ADDON / rel), int(size * scale))
            else:
                font = ImageFont.truetype(FONTS[weight], int(size * scale))
            col = tuple(int(float(v) * 255) for v in color.split(","))
            if template.startswith("GameFontNormal") and color == "1,1,1":
                col = (255, 209, 0)
            if "Disable" in template and color == "1,1,1":
                col = (128, 128, 128)
            d = ImageDraw.Draw(canvas)
            tw = d.textlength(text, font=font)
            # A text that doesn't wrap is cut short with an ellipsis, as the game does.
            if sized == "2" and rr - l > 0 and tw > rr - l + scale and "|" not in text:
                while len(text) > 1 and d.textlength(text + "...", font=font) > rr - l:
                    text = text[:-1]
                text = text.rstrip() + "..."
                tw = d.textlength(text, font=font)
            if sized in ("1", "2") and rr - l > 0:
                if justify == "CENTER":
                    x = (l + rr) / 2 - tw / 2
                elif justify == "RIGHT":
                    x = rr - tw
                else:
                    x = l
            else:
                point = r[16]
                x = l if "LEFT" in point else (l - tw if "RIGHT" in point else l - tw / 2)
            # Measured in game: a line is as tall as its font size, and Poppins'
            # capitals start a tenth of the size below its top.
            fh = size * scale
            if b - t >= 1:
                top = (t + b) / 2 - fh / 2
            else:
                point = r[16]
                top = t if "TOP" in point else (t - fh if "BOTTOM" in point else t - fh / 2)
            ty = top + fh * 0.805
            if runs:
                layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
                ld = ImageDraw.Draw(layer)
                cx = x
                for kind, value, tint in runs:
                    if kind == "text":
                        c = tint or col
                        ld.text((cx + scale, ty + scale), value, font=font, fill=(0, 0, 0, int(150 * alpha)), anchor="ls")
                        ld.text((cx, ty), value, font=font, fill=tuple(c) + (int(255 * alpha),), anchor="ls")
                        cx += ld.textlength(value, font=font)
                    else:
                        side = int(fh * 0.95)
                        icon = load(value).resize((side, side))
                        tinted = Image.new("RGBA", icon.size, tuple(tint) + (255,))
                        tinted.putalpha(icon.split()[-1].point(lambda v: int(v * alpha)))
                        layer.alpha_composite(tinted, (int(cx + scale), int(ty - side * 0.9)))
                        cx += side + 2 * scale
                canvas = Image.alpha_composite(canvas, layer)
                continue
            # A text with a width wraps at it, as the game does.
            if sized == "1" and rr - l > 0 and tw > rr - l + scale:
                lines, line = [], ""
                for word in text.split(" "):
                    trial = (line + " " + word).strip()
                    if line and d.textlength(trial, font=font) > rr - l:
                        lines.append(line)
                        line = word
                    else:
                        line = trial
                lines.append(line)
                layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
                ld = ImageDraw.Draw(layer)
                for index, part in enumerate(lines):
                    ly = ty + index * fh * 1.2
                    ld.text((l + scale, ly + scale), part, font=font, fill=(0, 0, 0, int(150 * alpha)), anchor="ls")
                    ld.text((l, ly), part, font=font, fill=col + (int(255 * alpha),), anchor="ls")
                canvas = Image.alpha_composite(canvas, layer)
                continue
            layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
            stroke = int(scale) if "OUTLINE" in flags else 0
            if not stroke:
                ImageDraw.Draw(layer).text((x + scale, ty + scale), text, font=font, fill=(0, 0, 0, int(150 * alpha)),
                                           anchor="ls")
            ImageDraw.Draw(layer).text((x, ty), text, font=font, fill=col + (int(255 * alpha),), anchor="ls",
                                       stroke_width=stroke, stroke_fill=(0, 0, 0, int(230 * alpha)))
            canvas = Image.alpha_composite(canvas, layer)
    canvas.convert("RGB").save(out)


if __name__ == "__main__":
    render(sys.argv[1], sys.argv[2])
