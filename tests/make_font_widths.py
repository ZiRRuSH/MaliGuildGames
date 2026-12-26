"""Writes tests/fontwidths.lua: each font's character widths at size 100, read from the font
files, so layout tests can measure text the way the game draws it.

    python3 tests/make_font_widths.py <addon dir>
"""
import os
import sys

from PIL import ImageFont

FONTS = {
    "Inter-Regular.ttf": "media/Inter-Regular.ttf",
    "Inter-Medium.ttf": "media/Inter-Medium.ttf",
    "Poppins-Bold.ttf": "media/fonts/Poppins-Bold.ttf",
}


def main(root):
    lines = ["-- Made by tests/make_font_widths.py: character widths at size 100.", "return {"]
    for name, path in FONTS.items():
        font = ImageFont.truetype(os.path.join(root, path), 100)
        widths = ", ".join("[%d] = %.2f" % (c, font.getlength(chr(c))) for c in range(32, 127))
        lines.append('    ["%s"] = { %s },' % (name, widths))
    lines.append("}")
    with open(os.path.join(root, "tests", "fontwidths.lua"), "w") as f:
        f.write("\n".join(lines) + "\n")


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else ".")
