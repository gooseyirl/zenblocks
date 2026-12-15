#!/usr/bin/env python3
"""Helpers for store_screenshots.sh.

  store_scenes.py prefs SCENE OUT.xml   write the app's SharedPreferences for a scene
  store_scenes.py bounds DUMP.xml DESC  print "left top right bottom" of the view with that content-desc (or text=A|B)
  store_scenes.py drag GAMEVIEW_BOUNDS DENSITY SLOT SHAPE_W SHAPE_H ROW COL
      print "x0 y0 x1 y1": touch the tray slot, then where the finger must be
      for the piece to land with its top-left square at ROW,COL. Mirrors the
      layout maths in GameView.onSizeChanged / dragPieceOrigin.
"""
import re
import sys
from xml.sax.saxutils import escape

# Save format v2 (see GameSave.kt):
# v2|level|placed|levelScore|total|best|combo|movesSinceClear|lines|board|tray|levelTimeMs|fastestLevelMs
SCENES = {
    # Mid-level, about to finish a row and a column at once with the "###" piece.
    "drag": dict(
        level=6, placed=47, score=1240, total=9870, best=2310, lines=19, time=151000, fastest=288000,
        board=["5.43..66",
               "55.3.766",
               ".1.4477.",
               "11.4....",
               "1..1.22.",
               "66...777",
               "..21..5.",
               ".2215.55"],
        tray="3:2,9:4,26:6", phase=0.02),
    # A calm board in the evening colours.
    "twilight": dict(
        levels=12,
        level=11, placed=72, score=2140, total=24410, best=3380, lines=33, time=240000, fastest=271000,
        board=["........",
               ".66..33.",
               ".61..23.",
               "..1..2..",
               "..7447..",
               ".......5",
               "4....155",
               "44...1.5"],
        tray="13:0,5:3,25:5", phase=0.86),
    # Level finished: the card with score, lines and time.
    # The app opens on the welcome screen, which starts a new level after a
    # finished one, so this scene is one move short: the script drops the 1x1
    # into row 8's gap, which clears it and finishes the level.
    "complete": dict(
        levels=8,
        format="v4", length=100,
        level=8, placed=100, score=3110, total=17450, best=3120, lines=40, time=312000, fastest=288000,
        board=["..2.....",
               ".22..6..",
               "....66..",
               "3......4",
               "33...7.4",
               ".....7..",
               ".1......",
               "1135555."],
        tray="0:1,9:2,3:3", phase=0.45),
    # All the level's pieces placed: the bar glows until the next clear.
    # Not a store screenshot (taken to check the glow, then deleted).
    "finishing": dict(
        levels=6,
        format="v4", length=100,
        level=4, placed=100, score=2050, total=6900, best=2400, lines=27, time=198000, fastest=301000,
        board=["........",
               "..33....",
               "..3.....",
               ".....44.",
               "1....4..",
               "11......",
               "2222222.",
               "55.66..."],
        tray="0:1,9:2,3:3", phase=0.3),
    # Settings open over a game.
    "settings": dict(
        levels=3,
        level=3, placed=28, score=610, total=3890, best=1450, lines=9, time=80000, fastest=301000,
        board=["........",
               "........",
               "...22...",
               "..1..3..",
               "..1..3..",
               "...44...",
               "........",
               "........"],
        tray="9:5,4:0,22:2", phase=0.62),
}


def prefs(scene, out):
    s = SCENES[scene]
    board = "".join(s["board"])
    assert len(board) == 64, scene
    if s.get("format") == "v4":
        # v4|level|placed|levelScore|total|combo|movesSinceClear|lines|board|tray|levelTimeMs|length|records|complete
        game = "|".join(str(x) for x in [
            "v4", s["level"], s["placed"], s["score"], s["total"], 0, 0, s["lines"],
            board, s["tray"], s["time"], s["length"],
            f"{s['length']}:{s['best']}:{s['fastest']}", 0])
    else:
        game = "|".join(str(x) for x in [
            "v2", s["level"], s["placed"], s["score"], s["total"], s["best"], 0, 0, s["lines"],
            board, s["tray"], s["time"], s["fastest"]])
    # Levels cleared so far picks the scene (3 levels each: dawn, rain, forest, snow, night).
    levels = f'\n    <int name="stat_levels" value="{s["levels"]}" />' if "levels" in s else ""
    xml = f"""<?xml version='1.0' encoding='utf-8' standalone='yes' ?>
<map>
    <string name="game">{escape(game)}</string>
    <float name="bg_phase" value="{s['phase']}" />
    <int name="sound_set" value="0" />{levels}
</map>
"""
    open(out, "w").write(xml)


def bounds(dump, desc):
    """DESC is a content-desc (a trailing * matches a prefix), or text=A|B for a view showing text A or B."""
    text = open(dump, encoding="utf-8").read()
    texts = desc[5:].split("|") if desc.startswith("text=") else []
    for node in re.finditer(r"<node [^>]*>", text):
        n = node.group(0)
        if any(f'text="{t}"' in n for t in texts) or f'content-desc="{desc}"' in n or (desc.endswith("*") and f'content-desc="{desc[:-1]}' in n):
            b = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', n)
            print(*b.groups())
            return
    sys.exit(f"no view with content-desc {desc}")


def drag(view, density, slot, shape_w, shape_h, row, col):
    left, top, right, bottom = view
    w, h = right - left, bottom - top
    pad = 16 * density
    side = min(w - 2 * pad, (h - 3 * pad) * 0.70)
    tray_h = min(h - side - 3 * pad, side * 0.52)
    total = side + pad + tray_h
    board_top = max(pad * 0.5, (h - total) / 2 - pad)
    board_left = (w - side) / 2
    cell = side / 8
    slot_w = side / 3
    sx = board_left + (slot + 0.5) * slot_w
    sy = board_top + side + pad + tray_h / 2
    ex = board_left + col * cell + shape_w * cell / 2
    ey = board_top + row * cell + shape_h * cell + cell * 1.1
    print(int(left + sx), int(top + sy), int(left + ex), int(top + ey))


if __name__ == "__main__":
    cmd = sys.argv[1]
    if cmd == "prefs":
        prefs(sys.argv[2], sys.argv[3])
    elif cmd == "bounds":
        bounds(sys.argv[2], sys.argv[3])
    elif cmd == "drag":
        v = [int(x) for x in sys.argv[2].split()]
        drag(v, float(sys.argv[3]), *[int(x) for x in sys.argv[4:9]])
