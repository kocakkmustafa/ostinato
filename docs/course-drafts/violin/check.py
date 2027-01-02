#!/usr/bin/env python3
"""Proves counts, complete fields, bar lengths and the instrument range.

Run: python3 docs/course-drafts/violin/check.py  (exit code 0 = all hold)
"""
import json
import pathlib
import re
import sys
from fractions import Fraction

sys.dont_write_bytecode = True
HERE = pathlib.Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import build  # noqa: E402

COUNTS = {0: 14, 1: 39, 2: 35, 3: 36, 4: 36}  # stages 1 to 4 include one test
STRINGS = {"G": 55, "D": 62, "A": 69, "E": 76}  # open strings as MIDI numbers
# semitones above an open string that a hand reaches in each position
REACH = {1: set(range(0, 8)), 3: {0} | set(range(4, 11))}
STEPS = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}
BEATS = {"w": 4, "h.": 3, "h": 2, "q.": Fraction(3, 2), "q": 1, "e.": Fraction(3, 4),
         "e": Fraction(1, 2), "s": Fraction(1, 4)}  # in quarter notes
TOKEN = re.compile(r"^(?:(r)|([A-G])([#b]?)(\d))(?::(w|h\.|h|q\.|q|e\.|e|s))?(~|\^)?$")
BLOCKS = set(build.BLOCKS.values())
# semitones above the open string that each finger covers, per position
FINGERS = {1: {1: (1, 2), 2: (3, 4), 3: (5, 6), 4: (7, 7)},
           3: {1: (4, 5), 2: (6, 8), 3: (8, 9), 4: (10, 10)}}


def midi(letter, accidental, octave):
    return 12 * (int(octave) + 1) + STEPS[letter] + {"#": 1, "b": -1, "": 0}[accidental]


def check_play(item):
    faults = []
    top, bottom = (int(x) for x in item["meter"].split("/"))
    bar_length = Fraction(top * 4, bottom)
    moving = item["position"] == "1+3"
    position = item.get("startPosition", 1) if moving else item["position"]
    shifts = {(s["bar"], s["note"]): s for s in item.get("shifts", [])}
    if moving != bool(shifts) or (moving and "hand" not in item):
        faults.append("a change of position needs shifts and a hand sentence, and only then")
    if item["beat"] != ("q." if item["meter"] == "6/8" else "q"):
        faults.append("the beat that bpm counts does not fit the meter")
    bars = [bar.split() for bar in item["play"].split("|")]
    for index, bar in enumerate(bars, 1):
        total = Fraction(0)
        for place, token in enumerate(bar, 1):
            found = TOKEN.match(token)
            if not found:
                faults.append(f"bar {index}: unreadable token {token!r}")
                continue
            rest, letter, accidental, octave, value, _ = found.groups()
            total += BEATS[value or "q"]
            if rest:
                continue
            number = midi(letter, accidental, octave)
            offsets = [number - open_note for open_note in STRINGS.values()]
            shift = shifts.pop((index, place), None)
            if shift:
                if shift["position"] == position:
                    faults.append(f"bar {index}: shift to the position the hand is in")
                position = shift["position"]
                if not shift["finger"] and 0 not in offsets:
                    faults.append(f"bar {index}: {token} is fingered, its shift needs a finger")
                if shift["finger"]:
                    low, high = FINGERS[position][shift["finger"]]
                    if not any(low <= offset <= high for offset in offsets):
                        faults.append(f"bar {index}: finger {shift['finger']} does not reach {token}")
            if not any(offset in REACH[position] for offset in offsets):
                faults.append(f"bar {index}: {token} is outside position {position}")
        if total != bar_length:
            faults.append(f"bar {index}: {total} quarter notes, meter {item['meter']}")
    faults += [f"shift at {where} points at no note" for where in shifts]
    return faults


def check_promises(item):
    """The own check of a "self" entry and the parts of a test exist and are complete."""
    faults = []
    lines = item.get("checks", [])
    if (item["pass"]["by"] == "self") != (len(lines) >= 2):
        faults.append("own-check lines belong to every self entry, and only there")
    faults += ["empty own-check line" for x in lines if not (x["en"].strip() and x["tr"].strip())]
    parts = item.get("parts", [])
    bars = [n for p in parts for n in range(p["bars"][0], p["bars"][1] + 1)]
    wanted = list(range(1, len(item["play"].split("|")) + 1)) if item["kind"] == "test" else []
    if bars != wanted or (parts and len(parts) < 2):
        faults.append("the parts of a level test cover every bar once")
    return faults


def main():
    faults = []
    ids, titles = [], []
    for name, text in build.outputs().items():
        path = HERE / name
        if not path.exists() or path.read_text(encoding="utf-8") != text:
            faults.append(f"{name}: out of date, run build.py")
    total = 0
    for stage, count in COUNTS.items():
        data = json.loads((HERE / f"stage-{stage}.json").read_text(encoding="utf-8"))
        items = data["lessons"]
        total += len(items)
        tests = [i for i in items if i["kind"] == "test"]
        if len(items) != count:
            faults.append(f"stage {stage}: {len(items)} entries, expected {count}")
        if len(tests) != (0 if stage == 0 else 1) or (tests and items[-1] is not tests[0]):
            faults.append(f"stage {stage}: the level test is missing or not last")
        for item in items:
            where = item["id"]
            ids.append(where)
            for key in ("title", "goal", "tip"):
                for language in ("en", "tr"):
                    if not item[key][language].strip():
                        faults.append(f"{where}: empty {key}.{language}")
            titles.append((item["title"]["en"], item["title"]["tr"]))
            if item["status"] != "NOT APPROVED" or not item["skill"]:
                faults.append(f"{where}: status or skill")
            if item["programme"]["block"] not in BLOCKS or not 1 <= item["programme"]["session"] <= 4:
                faults.append(f"{where}: programme")
            if not 40 <= item["bpm"] <= 132:
                faults.append(f"{where}: tempo {item['bpm']}")
            if item["pass"]["by"] not in build.PASS_TEXT:
                faults.append(f"{where}: pass rule")
            if item["stroke"] not in ("bow", "pizzicato"):
                faults.append(f"{where}: stroke")
            faults += [f"{where}: {f}" for f in check_play(item)]
            faults += [f"{where}: {f}" for f in check_promises(item)]
    read = (HERE / "READING.md").read_text(encoding="utf-8")
    faults += [f"{i}: no line in READING.md" for i in ids if f"- {i} " not in read]
    for label, values in (("id", ids), ("title", titles)):
        for value in sorted({v for v in values if values.count(v) > 1}):
            faults.append(f"repeated {label}: {value}")
    for fault in faults:
        print(fault)
    print(f"{total} entries, {len(faults)} faults")
    return 1 if faults else 0


if __name__ == "__main__":
    sys.exit(main())
