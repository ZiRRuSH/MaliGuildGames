"""Chess art made in 3D: the six turned sets, the Fantasy set of painted miniatures, the
boards with their frames and studs, and the moves panels. Run it after
art/make_chess_modern.py, on the same folder: it fills each board's stud into the parts
sheet that script draws.

    python3 art/make_chess_3d.py media/chess/modern
    python3 art/make_chess_3d.py out --sets crystal slim-metal   # just these sets
    python3 art/make_chess_3d.py out --fantasy                   # just the Fantasy set
    python3 art/make_chess_3d.py out --boards                    # just the boards and panels

Needs gcc (with OpenMP) for the renderers. Their working files go in art/chess3d/build/,
which git ignores.
"""
import subprocess
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE / "chess3d"))
import boards3d  # noqa: E402
import fantasy3d  # noqa: E402
import sets3d  # noqa: E402
import shapes3d  # noqa: E402
import sheets3d  # noqa: E402

BUILD = HERE / "chess3d" / "build"
SURFACES = ("inlay", "leather", "marble", "slate", "starlight", "ice")


def renderer(name="render3d", flags=()):
    exe, source = BUILD / name, HERE / "chess3d" / f"{name}.c"
    if not exe.exists() or exe.stat().st_mtime < source.stat().st_mtime:
        BUILD.mkdir(parents=True, exist_ok=True)
        subprocess.run(["gcc", "-O3", "-march=native", "-ffast-math", *flags, "-o", str(exe), str(source), "-lm"],
                       check=True)
    return exe


def maps():
    folder, done = BUILD / "maps", BUILD / "maps" / "done"
    source = HERE / "chess3d" / "shapes3d.py"
    if not done.exists() or done.stat().st_mtime < source.stat().st_mtime:
        shapes3d.main(folder)
        done.touch()
    return folder


# The dark sets' black pieces get a soft pale glow round them, so they still stand out on
# the dark squares.
HALO_SETS = ("staunton-wood", "staunton-marble", "cafe-wood", "slim-marble")


def halo(img, radius=6, color=(200, 190, 240), opacity=0.55):
    a = np.asarray(img.convert("RGBA"), np.float32)
    alpha = a[..., 3] / 255
    soft = Image.fromarray(((alpha > 0.3) * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(radius))
    glow = np.clip(np.asarray(soft, np.float32) / 255 * 1.6, 0, 1) * opacity
    # Above the piece's top the glow stays faint, so the piece still stands inside its square.
    rows = np.nonzero((alpha > 0.15).any(axis=1))[0]
    if rows.size:
        cap = np.clip(0.14 + (np.arange(alpha.shape[0]) - rows[0]) / 5, 0.14, 1)
        glow = np.minimum(glow, cap[:, None])
    out_a = alpha + glow * (1 - alpha)
    rgb = (a[..., :3] * alpha[..., None] + np.array(color, np.float32) * (glow * (1 - alpha))[..., None])
    rgb /= np.maximum(out_a, 1e-6)[..., None]
    return Image.fromarray(np.dstack([np.clip(rgb, 0, 255), out_a * 255]).astype(np.uint8), "RGBA")


def sets(out, keys):
    sets3d.RENDERER, sets3d.MAPS, sets3d.RAW = renderer(), maps(), BUILD / "raw"
    sets3d.render(keys)
    for key in keys:
        for side in ("white", "black"):
            for name in sets3d.PIECES:
                img = sets3d.piece_image(key, side, name, 128)
                if side == "black" and key in HALO_SETS:
                    img = halo(img)
                img.save(out / f"{key}-{side}-{name}.tga")
        print("set", key, "at", sets3d.ZOOM[key])


def fantasy(out):
    fantasy3d.RENDERER, fantasy3d.RAW = renderer("mini3d", ["-fopenmp"]), BUILD / "fantasy"
    pieces, zoom = fantasy3d.build()
    for (side, name), img in pieces.items():
        img.save(out / f"fantasy-{side}-{name}.tga")
    print("set fantasy at", round(zoom, 4))


def boards(out):
    boards3d.RENDERER = renderer()
    for key in SURFACES:
        atlas, rim, stud = boards3d.build(key, BUILD)
        atlas.save(out / f"board-{key}.tga")
        rim.convert("RGBA").save(out / f"rim-{key}.tga")
        parts = Image.open(out / f"parts-{key}.tga").convert("RGBA")
        parts.paste(Image.new("RGBA", (64, 64), (0, 0, 0, 0)), (0, 192))
        parts.alpha_composite(stud, (0, 192))
        parts.save(out / f"parts-{key}.tga")
        sheets3d.sheet(key).save(out / f"sheet-{key}.tga")
        print("board", key)


if __name__ == "__main__":
    out = Path(sys.argv[1] if len(sys.argv) > 1 else "out")
    out.mkdir(parents=True, exist_ok=True)
    args = sys.argv[2:]
    if "--boards" in args:
        boards(out)
    elif "--fantasy" in args:
        fantasy(out)
    elif "--sets" in args:
        sets(out, args[args.index("--sets") + 1:])
    else:
        sets(out, list(sets3d.SETS))
        fantasy(out)
        boards(out)
