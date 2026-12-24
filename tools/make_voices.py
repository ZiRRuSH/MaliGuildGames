"""Writes Voices.lua from the game's emote sound tables.

    python3 tools/make_voices.py EmotesText.csv EmotesTextSound.csv

Download both tables as CSV from wago.tools for the build WoW Forever runs.
Only the sound kit numbers for the emotes below go into the addon.
"""
import csv
import sys
from pathlib import Path

ADDON = Path(__file__).resolve().parent.parent
WANTED = {"THANK": "thank", "CHARGE": "charge", "SIGH": "sigh", "CHEER": "cheer", "LAUGH": "laugh", "RASP": "rasp",
          "HELLO": "hello", "BYE": "bye", "YAWN": "yawn", "CONGRATULATE": "congratulate", "NOD": "nod", "NO": "no",
          "CRY": "cry", "TRAIN": "train"}


def main(text_csv, sound_csv):
    names = {}
    with open(text_csv, newline="", encoding="utf-8") as f:
        for row in csv.DictReader(f):
            if row["Name"] in WANTED:
                names[int(row["ID"])] = WANTED[row["Name"]]
    kits = {key: {} for key in WANTED.values()}
    with open(sound_csv, newline="", encoding="utf-8") as f:
        for row in csv.DictReader(f):
            emote = names.get(int(row["EmotesTextID"]))
            if not emote or int(row["ClassID"]) != 0:
                continue
            race, sex = int(row["RaceID"]), int(row["SexID"])
            kits[emote].setdefault(race, [0, 0])[sex] = int(row["SoundID"])
    out = [
        "local _, ns = ...",
        "",
        "-- Made by tools/make_voices.py from the game's EmotesTextSound table: the sound",
        "-- kit each race plays for an emote, as { male, female }.",
        "ns.voiceKits = {",
    ]
    for emote in WANTED.values():
        races = kits[emote]
        out.append(f"    {emote} = {{")
        items = [f"[{race}] = {{ {pair[0]}, {pair[1]} }}," for race, pair in sorted(races.items())]
        for i in range(0, len(items), 4):
            out.append("        " + " ".join(items[i:i + 4]))
        out.append("    },")
    out.append("}")
    (ADDON / "Voices.lua").write_text("\n".join(out) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
