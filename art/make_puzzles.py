"""Makes the daily chess puzzles: games/ChessPuzzles.lua.

    python3 art/make_puzzles.py <addon dir> [games per run] [raw file ...]

Builds art/puzzles/puzzles.c, has it play games against itself (two runs, one per core) and
keeps the positions where the side to move mates in two or three, with exactly one first move
that works and no quicker mate. Only real puzzles are kept for the daily set: the first move is
quiet or a sacrifice, or a check among several that don't work; the side to move isn't already
far ahead; and the answer to the first move isn't forced. From those come 365 daily puzzles
(two- and three-movers mixed), 53 three-movers for Mondays, more for "Hit me again", and a few
clean two-piece mates for the Part 4 lessons. Quiet first moves are rare, so it takes about
20,000 games (the default, about two hours on two cores) to fill the sets. Given raw files from
an earlier run, it uses those instead of playing.
"""
import os
import random
import subprocess
import sys
import tempfile

DAILY, MONDAY, EXTRA = 365, 53, 235
SEEDS = (11, 23)

# Two-bishop mates hardly ever come up in self-play, so the lesson keeps these if a run finds
# none. Both are mates in two with one first move that works.
KEEP = {
    "two-bishops": [
        "5r1k/7p/n2p2b1/p1pB4/6R1/B3P3/4K3/6q1 w - - 2 34|a3b2 f8f6 b2f6|check:b",
        "1rbk1bnr/4pn2/2B3p1/p1p3P1/8/pP1PP1K1/2PBN3/3N1R2 w - - 4 30|d2a5 b8b6 a5b6|check:b",
    ],
}


def build(root):
    exe = os.path.join(tempfile.gettempdir(), "mali-puzzles")
    src = os.path.join(root, "art", "puzzles", "puzzles.c")
    subprocess.run(["gcc", "-O3", "-march=native", "-o", exe, src], check=True)
    return exe


def play(exe, games):
    runs = [subprocess.Popen([exe, "games", str(games), str(seed)], stdout=subprocess.PIPE, text=True) for seed in SEEDS]
    lines = []
    for run in runs:
        out, _ = run.communicate()
        lines += out.splitlines()
    return lines


def detail(exe, lines):
    out = subprocess.run([exe, "detail"], input="\n".join(lines) + "\n", stdout=subprocess.PIPE, text=True, check=True)
    return out.stdout.splitlines()


def pieces_on(fen):
    return sum(ch.isalpha() for ch in fen.split()[0])


def hard(p):
    """A real puzzle: a first move you have to find, with something to think about after it."""
    if not -12 <= p["material"] <= 3 or p["replies"] < 2:
        return False
    return p["key"] in ("quiet", "sac") or (p["key"] == "check" and p["checks"] >= 3)


def main(root, games=10000, raw=()):
    exe = build(root)
    lines = []
    if raw:
        for path in raw:
            lines += open(path).read().splitlines()
    else:
        lines = play(exe, games)
    lines = [line for line in lines if line.count("|") == 9]
    found = []
    for line, extra in zip(lines, detail(exe, lines)):
        n, fen, moves, seconds, tag, checks, material, ply, key, replies = line.split("|")
        pieces, where, key = extra.split("|")
        found.append(dict(n=int(n), fen=fen, moves=moves, seconds=seconds, tag=tag, checks=int(checks),
                          material=int(material), ply=int(ply), key=key, replies=int(replies), pieces=pieces, where=where))
    seen, pool = set(), []
    for p in found:
        place = " ".join(p["fen"].split()[:2])
        if place in seen:
            continue
        seen.add(place)
        pool.append(p)
    rng = random.Random(1984)
    rng.shuffle(pool)

    # Clean two-piece mates for the lessons, fewest pieces first: a mate in two, then a harder
    # one, in three if there is one.
    lesson_tags = {
        "backrank": lambda p: p["tag"] == "backrank",
        "queen-bishop": lambda p: p["pieces"] in ("Q:B", "B:Q"),
        "queen-knight": lambda p: p["pieces"] in ("Q:N", "N:Q"),
        "rook-bishop": lambda p: p["pieces"] in ("R:B", "B:R"),
        "rook-knight": lambda p: p["pieces"] in ("R:N", "N:R"),
        "two-bishops": lambda p: p["pieces"] == "B:B",
    }
    lessons, used = {}, set()
    for name, test in lesson_tags.items():
        picks = sorted((p for p in pool if test(p) and -12 <= p["material"] <= 5), key=lambda p: pieces_on(p["fen"]))
        chosen = []
        for want in ((2,), (3, 2)):
            for p in picks:
                if p["n"] in want and id(p) not in used:
                    chosen.append(p)
                    used.add(id(p))
                    break
        lessons[name] = chosen

    # Mondays get the three-movers that don't start with a check, as far as they go. The rest
    # mix freely, but no more than two in five start with a check.
    rest = [p for p in pool if id(p) not in used and hard(p)]
    threes = sorted((p for p in rest if p["n"] == 3), key=lambda p: p["key"] == "check")
    monday = threes[:MONDAY]
    taken = {id(m) for m in monday}
    rest = [p for p in rest if id(p) not in taken]
    quiet = [p for p in rest if p["key"] != "check"]
    checking = [p for p in rest if p["key"] == "check"]

    def mix(count):
        out = []
        while len(out) < count and (quiet or checking):
            if checking and (not quiet or sum(p["key"] == "check" for p in out) < 0.4 * (len(out) + 1)):
                out.append(checking.pop())
            else:
                out.append(quiet.pop())
        rng.shuffle(out)
        return out

    daily = mix(DAILY)
    extra = mix(EXTRA)

    def entry(p):
        mate = p["tag"] if p["tag"] in ("backrank", "smothered") else p["pieces"].split(":")[0].lower()
        text = "%s|%s|%s:%s" % (p["fen"], p["moves"], p["key"], mate)
        if p["n"] == 3:
            text += "|" + p["seconds"]
        return '"%s"' % text

    out = os.path.join(root, "games", "ChessPuzzles.lua")
    with open(out, "w") as f:
        f.write("local _, ns = ...\n\n")
        f.write("-- Made by art/make_puzzles.py from games our own engine played against itself. Every one is a\n")
        f.write("-- forced mate in two or three with exactly one first move that works and no quicker mate.\n")
        f.write("-- Each is \"position|line|hint|seconds\": the line runs from the first move to the mate with\n")
        f.write("-- the hardest answers; the hint is the first move's kind and what mates; seconds, for a mate\n")
        f.write("-- in three, are all the second moves that still mate in time.\n")
        f.write("ns.chessPuzzles = {\n")
        for name, items in (("daily", daily), ("monday", monday), ("extra", extra)):
            f.write("    %s = {\n" % name)
            for p in items:
                f.write("        %s,\n" % entry(p))
            f.write("    },\n")
        f.write("    lessons = {\n")
        for name, items in lessons.items():
            texts = [entry(p) for p in items]
            if len(texts) < 2 and name in KEEP:
                texts = ['"%s"' % text for text in KEEP[name]]
            f.write('        ["%s"] = { %s },\n' % (name, ", ".join(texts)))
        f.write("    },\n}\n")
    counts = lambda items: "%d (%d in three)" % (len(items), sum(p["n"] == 3 for p in items))
    kinds = {}
    for p in daily + monday + extra:
        kinds[p["key"]] = kinds.get(p["key"], 0) + 1
    print("daily %s, monday %s, extra %s, first moves %s; lessons: %s -> %s" % (
        counts(daily), counts(monday), counts(extra), kinds,
        ", ".join("%s %s" % (k, "+".join(str(p["n"]) for p in v)) for k, v in lessons.items()), out))


if __name__ == "__main__":
    root = sys.argv[1] if len(sys.argv) > 1 else "."
    games = int(sys.argv[2]) if len(sys.argv) > 2 else 10000
    main(root, games, sys.argv[3:])
