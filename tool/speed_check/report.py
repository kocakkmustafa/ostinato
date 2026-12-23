#!/usr/bin/env python3
"""O2-113: reads the log of the speed check and holds it against the limits.

Usage: report.py <log file>...   (the lines `OSTINATO_SPEED {...}`; stdlib only)
Scenes, runs and limits: README.md. They were fixed before the first number.

Exit: 0 = complete and inside every limit, 1 = complete and over a limit,
2 = not complete (then no number is printed).
"""
import json
import math
import sys
from statistics import median

TAG = "OSTINATO_SPEED "
MAX_LOAD = 25
# scene: (counted runs, p90 limit ms, p99 limit ms or None, hard limit ms or None)
TIMES = {
    "open": (20, 2500, None, 5000),
    "list_first": (20, 1000, None, None),
    "list_again": (20, 300, None, None),
}
FRAMES = {"scroll": (5, 16.7, 33.3, 700), "practice": (5, 16.7, 33.3, 700)}


class Incomplete(Exception):
    pass


def records(text):
    out = []
    for line in text.splitlines():
        at = line.find(TAG)
        if at < 0:
            continue
        try:
            out.append(json.JSONDecoder().raw_decode(line[at + len(TAG):])[0])
        except ValueError:
            raise Incomplete(f"cut line: {line[at:at + 60]}") from None
    return out


def rank(values, share):
    """Nearest rank: the smallest value that `share` of them do not exceed."""
    return sorted(values)[math.ceil(share * len(values)) - 1]


def verdict(p90, p99, worst, l90, l99, hard):
    over = p90 > l90 or (l99 is not None and p99 > l99)
    if hard is not None:
        # An opening may not reach 5 s; a frame may not be longer than 700 ms.
        over = over or (worst >= hard if hard == 5000 else worst > hard)
    return "over" if over else "inside"


def report(rs):
    """(table, whether every scene is inside its limits)"""
    build = {r["build"] for r in rs if r["k"] == "device"}
    if len(build) != 1:
        raise Incomplete("no build mode, or two of them, in the log")
    build = build.pop()
    loads = [r["load"] for r in rs if r["k"] == "load"]
    if len(loads) < 2 or max(loads) > MAX_LOAD:
        raise Incomplete(f"load of the Mac {loads}: two readings of at most {MAX_LOAD} are needed")
    rows, good = [], True
    for scenes, key in ((TIMES, "ms"), (FRAMES, "frames")):
        for name, (runs, l90, l99, hard) in scenes.items():
            found = [r for r in rs if r["k"] == name and not r["warmup"]]
            if len(found) != runs:
                raise Incomplete(f"{name}: {len(found)} runs, {runs} are needed")
            values = [r["ms"] for r in found] if key == "ms" else [
                max(f) for r in found for f in r["frames"]]
            if key == "frames" and any(not r["frames"] for r in found):
                raise Incomplete(f"{name}: a run without frames")
            p90, p99, worst = rank(values, .9), rank(values, .99), max(values)
            word = verdict(p90, p99, worst, l90, l99, hard)
            if build != "profile":
                word = "no verdict (debug)"
            good = good and word != "over"
            rows.append(f"| {name} | {len(values)} | {median(values):.1f} | {p90:.1f} | "
                        f"{p99:.1f} | {worst:.1f} | {word} |")
    head = [f"Build: {build}. Load of the Mac: {', '.join(map(str, loads))}.", "",
            "| Scene | values | median ms | p90 ms | p99 ms | slowest ms | limit |",
            "|---|---:|---:|---:|---:|---:|---|"]
    tail = ["", "An emulator or simulator is no phone. Battery and heat: not shown."]
    return "\n".join(head + rows + tail), good


def main(argv):
    if not argv:
        print(__doc__)
        return 2
    text = ""
    for path in argv:
        with open(path, encoding="utf-8", errors="replace") as f:
            text += f.read() + "\n"
    try:
        table, good = report(records(text))
    except (Incomplete, KeyError, TypeError, ValueError) as e:
        print(f"NOT COMPLETE, {type(e).__name__} {e}", file=sys.stderr)
        return 2
    print(table)
    return 0 if good else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
