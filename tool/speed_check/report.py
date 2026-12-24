#!/usr/bin/env python3
"""O2-113: reads the log of the speed check and holds it against the limits.

Usage: report.py <log file>   (the lines `OSTINATO_SPEED {...}`; stdlib only)
Scenes, runs and limits: README.md. They were fixed before the first number.

Exit: 0 = complete and inside every limit, 1 = complete and over a limit,
2 = not complete (then no number is printed), 3 = complete, but a debug build:
no verdict.
"""
import json
import math
import sys
from statistics import median

TAG = "OSTINATO_SPEED "
MAX_LOAD = 25
# scene: (numbers of the counted runs, p90 limit ms, p99 limit ms or None, hard limit ms or None)
TIMES = {
    "open": (range(3, 23), 2500, None, 5000),
    "list_first": (range(3, 23), 1000, None, None),
    "list_again": (range(2, 22), 300, None, None),
}
FRAMES = {"scroll": (range(1, 6), 16.7, 33.3, 700), "practice": (range(1, 6), 16.7, 33.3, 700)}
# A run with fewer frames drew almost nothing: no result, never a good one.
LEAST_FRAMES = {"scroll": 40, "practice": 600}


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
    if build == "profile" and {r["os"] for r in rs if r["k"] == "device"} != {"android"}:
        raise Incomplete("a profile build counts on the Android emulator only")
    kinds = [r["k"] for r in rs]
    if kinds.count("complete") != 1 or (kinds[0], *kinds[-2:]) != ("load", "load", "complete"):
        raise Incomplete("run.py did not finish this log, or it holds two of them")
    loads = [r["load"] for r in rs if r["k"] == "load"]
    if len(loads) != 2 or max(loads) > MAX_LOAD:
        raise Incomplete(f"load of the Mac {loads}: two readings of at most {MAX_LOAD} are needed")
    rows, notes, good = [], [], True
    for scenes, key in ((TIMES, "ms"), (FRAMES, "frames")):
        for name, (runs, l90, l99, hard) in scenes.items():
            found = [r for r in rs if r["k"] == name and not r["warmup"]]
            if sorted(r["run"] for r in found) != list(runs):
                raise Incomplete(f"{name}: runs {sorted(r['run'] for r in found)}, {list(runs)} are needed")
            values = [r["ms"] for r in found] if key == "ms" else [
                max(f[:2]) for r in found for f in r["frames"]]
            if key == "ms" and min(values) <= 0:
                raise Incomplete(f"{name}: a time of {min(values)} ms, the device clock was moved")
            if key == "frames":
                least = min(len(r["frames"]) for r in found)
                if least < LEAST_FRAMES[name]:
                    raise Incomplete(f"{name}: a run with {least} frames, {LEAST_FRAMES[name]} are needed")
                gap = max(b[2] - a[2] for r in found for a, b in zip(r["frames"], r["frames"][1:]))
                notes.append(f"{name}: at least {least} frames in a run, longest time from one frame "
                             f"to the next {gap:.0f} ms (no limit).")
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
    tail = ["", *notes, "", "An emulator or simulator is no phone. Battery and heat: not shown."]
    return "\n".join(head + rows + tail), good if build == "profile" else None


def main(argv):
    if len(argv) != 1:
        print(__doc__)
        return 2
    with open(argv[0], encoding="utf-8", errors="replace") as f:
        text = f.read()
    try:
        table, good = report(records(text))
    except (Incomplete, KeyError, TypeError, ValueError) as e:
        print(f"NOT COMPLETE, {type(e).__name__} {e}", file=sys.stderr)
        return 2
    print(table)
    return {True: 0, False: 1, None: 3}[good]


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
