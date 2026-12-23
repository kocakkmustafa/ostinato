#!/usr/bin/env python3
"""O2-145: turns the log of the judge measurement into tables (Markdown).

Usage: report.py <log file>...     (one table per log; "-" reads stdin)
Any log works that has the lines `OSTINATO_JUDGE {...}` in it: `flutter run`,
`adb logcat`, the log of a simulator. Stdlib only.

Exit: 0 = complete and the judges agree, 1 = complete but they differ,
2 = the log is not complete (no numbers are printed from it).
"""
import json
import math
import sys
from statistics import median

TAG = "OSTINATO_JUDGE "
PATHS = {
    "dartCall": "Dart judge, bare call",
    "rustCall": "Rust judge, bare call (bridge included)",
    "bridge": "Bridge alone (same samples, no judging)",
    "dartIsolate": "Dart judge in a new isolate (the app today)",
    "rustIsolate": "Rust judge in a new isolate (loads the bridge)",
    "rustLoad": "... of that, loading the bridge",
}


class Incomplete(Exception):
    pass


def records(text):
    """The records of the last run in the log."""
    out = []
    for line in text.splitlines():
        at = line.find(TAG)
        if at < 0:
            continue
        try:
            r, _ = json.JSONDecoder().raw_decode(line[at + len(TAG):])
        except ValueError:
            raise Incomplete(f"cut line: {line[at:at + 60]}") from None
        if not isinstance(r, dict) or "k" not in r:
            raise Incomplete(f"not a record: {line[at:at + 60]}")
        if r["k"] == "live":
            continue
        if r["k"] == "start":
            out = []
        out.append(r)
    return out


def p95(values):
    """Nearest rank: the smallest value that 95 % of the runs do not exceed."""
    return sorted(values)[math.ceil(0.95 * len(values)) - 1]


def check(rs):
    failed = [r for r in rs if r["k"] == "failed"]
    if failed:
        raise Incomplete(f"the run failed: {failed[0].get('error')}")
    if not rs or rs[0]["k"] != "start" or rs[-1]["k"] != "end":
        raise Incomplete("no whole run (start ... end) in the log")
    start = rs[0]
    if start["rounds"] < 1:
        raise Incomplete("no timed rounds")
    cases = [r for r in rs if r["k"] == "case"]
    if not cases or [c["i"] for c in cases] != list(range(start["cases"])):
        raise Incomplete("cases missing")
    for c in cases:
        if not c["diff"] and any(c["dart"][k] != c["rust"][k] for k in ("mark", "reason", "attack", "midi")):
            raise Incomplete(f"case {c['i']}: the answers differ and the record says they do not")
    times = {(r["path"], r["i"]): r["us"] for r in rs if r["k"] == "time"}
    for path in PATHS:
        for c in cases:
            if len(times.get((path, c["i"]), [])) != start["rounds"]:
                raise Incomplete(f"times missing: {path}, case {c['i']}")
    memory = [r for r in rs if r["k"] == "memory"]
    if len(memory) != 1:
        raise Incomplete("memory missing")
    return start, cases, times, memory[0]


def ms(us):
    return f"{us / 1000:.2f}"


def report(rs):
    """(the tables, whether all answers are equal)"""
    start, cases, times, memory = check(rs)
    out = [
        f"## {start['os']} · {start['build']} build",
        "",
        f"{start['osVersion']}, {start['cpus']} cores. {len(cases)} cases, "
        f"warm-up {start['warmup']} rounds (not counted), {start['rounds']} timed rounds, "
        f"{len(cases) * start['rounds']} runs per path.",
        "",
    ]
    if start["build"] == "debug":
        out += ["**Debug build: the Dart code is not compiled ahead. The times say nothing "
                "about the shipped app; only the answers count.**", ""]
    out += ["| Path | fastest ms | median ms | p95 ms | slowest ms |", "|---|---:|---:|---:|---:|"]
    for path, name in PATHS.items():
        us = [v for c in cases for v in times[path, c["i"]]]
        out.append(f"| {name} | {ms(min(us))} | {ms(median(us))} | {ms(p95(us))} | {ms(max(us))} |")
    out += ["", "| Case | samples | Dart median | Rust median | bridge median | answer (Dart) "
                "| difference |",
            "|---|---:|---:|---:|---:|---|---|"]
    for c in cases:
        m = [ms(median(times[p, c["i"]])) for p in ("dartCall", "rustCall", "bridge")]
        d = c["dart"]
        answer = " ".join(str(d[k]) for k in ("mark", "reason", "midi") if d[k] is not None)
        out.append(f"| {c['name']} | {c['samples']} | {m[0]} | {m[1]} | {m[2]} | {answer} | "
                   f"{', '.join(c['diff']) or 'none'} |")
    steps = ("start", "timed", "dart1", "rust1", "dart2", "rust2")
    mb = [memory["rss"][k] / 1e6 for k in steps] + [memory["max"] / 1e6]
    out += ["", f"Memory of the whole process in MB; each step is {start['memoryCalls']} notes, "
                "each in a new isolate:", "",
            "| start | after the timed part | Dart | Rust | Dart again | Rust again | highest |",
            "|---:|---:|---:|---:|---:|---:|---:|",
            "| " + " | ".join(f"{v:.1f}" for v in mb) + " |"]
    equal = sum(not c["diff"] for c in cases)
    out += ["", f"Answers: {equal} of {len(cases)} cases equal."]
    return "\n".join(out), equal == len(cases)


def main(argv):
    if not argv:
        print(__doc__)
        return 2
    code = 0
    for path in argv:
        if path == "-":
            text = sys.stdin.read()
        else:
            with open(path, encoding="utf-8", errors="replace") as f:
                text = f.read()
        try:
            table, equal = report(records(text))
        except (Incomplete, KeyError, TypeError) as e:
            print(f"{path}: NOT COMPLETE, {type(e).__name__} {e}", file=sys.stderr)
            code = 2
            continue
        print(table + "\n")
        if not equal:
            code = max(code, 1)
    return code


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
