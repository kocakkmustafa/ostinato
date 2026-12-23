#!/usr/bin/env python3
"""O2-168: may the Rust judge become the first judge? Reads measured logs only.

Usage: decide.py --android <log>... --ios <log>...
Each side needs the bench (`app.dart`) and a practised lesson (`live` lines);
they may be in one log or in several. Format of the logs: see `report.py`.

The conditions were written before anybody had measured (2026-12-23); changing
one after a measurement needs a reason in the pull request.

Exit: 0 = yes, 1 = no (a condition failed), 2 = not enough measured.
A yes covers what was measured: an emulator or a simulator is not a phone, and
the switch itself (`ostinatoRustNoteJudge`) stays a decision of the founder.
"""
import argparse
import json
import sys
from pathlib import Path
from statistics import median

sys.path.insert(0, str(Path(__file__).resolve().parent))
import report  # noqa: E402

LIVE_NOTES = 40  # heard notes, about two runs of a short lesson
ANSWER_LIMIT_US = 1_000_000  # `RustFirstJudge.answerLimit`
GROWTH_MB = 10  # second round: more would be growth that goes on
BENCH = {"cases": 12, "rounds": 40, "memoryCalls": 200}  # `bench.dart`
HEARD = ("correct", "differentNote")


def live(name, texts):
    """(the judged notes of all logs, each once; questions without an answer)"""
    out = {}
    for line in "\n".join(texts).splitlines():
        at = line.find(report.TAG)
        if at < 0 or '"k":"live"' not in line:
            continue
        try:
            r = json.JSONDecoder().raw_decode(line[at + len(report.TAG):])[0]
        except ValueError:
            raise report.Incomplete("cut live line") from None
        if r["os"] != name:
            raise report.Incomplete(f"a lesson on {r['os']} was given as {name}")
        if not (any(k in r for k in ("asked", "failed", "skipped")) or isinstance(r["diff"], list)):
            raise report.Incomplete("live line without a comparison")
        out[r["run"], r["line"]] = r
    open_questions = 0
    for run in {run for run, _ in out}:
        rs = [r for (of, _), r in out.items() if of == run]
        if {r["line"] for r in rs} != set(range(len(rs))):
            raise report.Incomplete("lines of a lesson are missing in the log")
        asked = sum("asked" in r for r in rs)
        skipped = sum("skipped" in r for r in rs)
        open_questions += asked - (len(rs) - asked - skipped)
    return [r for r in out.values() if "asked" not in r], open_questions


def bench(name, texts):
    """The one bench run in the logs, or None."""
    runs = [t for t in texts for _ in range(t.count('"k":"start"'))]
    if not runs:
        return None
    if len(runs) > 1:
        raise report.Incomplete(f"{len(runs)} bench runs, give one")
    found = report.check(report.records(runs[0]))
    start, cases = found[:2]
    if start["os"] != name:
        raise report.Incomplete(f"a bench on {start['os']} was given as {name}")
    for what, least in BENCH.items():
        if start[what] < least:
            raise report.Incomplete(f"short bench: {start[what]} {what}, not {least}")
    if not all(isinstance(c["diff"], list) for c in cases):
        raise report.Incomplete("bench case without a comparison")
    if not set(HEARD) <= {c["dart"]["mark"] for c in cases}:
        raise report.Incomplete("the bench heard nothing")
    return found


def side(name, texts):
    """[(condition, True, False or None = not measured, what was seen)]"""
    rows, found, (notes, unanswered) = [], bench(name, texts), live(name, texts)
    if not found:
        rows.append((f"{name}: bench", None, "no run in the logs"))
    else:
        cases = found[1]
        equal = sum(not c["diff"] for c in cases)
        rows.append((f"{name}: bench answers equal", equal == len(cases), f"{equal} of {len(cases)}"))
        if name == "android":
            rows += speed(name, *found)
    failed = sum("failed" in n for n in notes)
    skipped = sum("skipped" in n for n in notes)
    differ = sum(bool(n.get("diff")) for n in notes)
    late = [n["build"] for n in notes if n.get("rustIsolate", 0) >= ANSWER_LIMIT_US]
    heard = [n for n in notes if n.get("mark") in HEARD]
    kinds = ", ".join(sorted({str(n.get("kind")) for n in heard})) or "none"
    seen = (f"{len(heard)} heard ({kinds}), {differ} different, {failed} failed, {len(late)} too late, "
            f"{skipped} not compared, {unanswered} without an answer")
    # No proof of a fault, but no yes either: practise again. The times of a
    # debug build are not the ones of the app.
    unsure = len(heard) < LIVE_NOTES or skipped or unanswered or late
    ok = False if differ or failed or "profile" in late else None if unsure else True
    rows.append((f"{name}: a practised lesson, {LIVE_NOTES} heard notes or more, all equal", ok, seen))
    return rows


def speed(name, start, cases, times, memory):
    if start["build"] != "profile":
        return [(f"{name}: times", None, f"{start['build']} build, only a profile build counts")]
    dart, rust = ([v for c in cases for v in times[p, c["i"]]] for p in ("dartIsolate", "rustIsolate"))
    rows = []
    for what, f in (("median", median), ("p95", report.p95)):
        rows.append((f"{name}: Rust {what} not slower than Dart today", f(rust) <= f(dart),
                     f"{report.ms(f(rust))} ms, Dart {report.ms(f(dart))} ms"))
    ratio = max(median(times["rustIsolate", c["i"]]) / median(times["dartIsolate", c["i"]]) for c in cases)
    rows.append((f"{name}: no single case more than a fifth slower", ratio <= 1.2, f"worst {ratio:.2f} of Dart"))
    rows.append((f"{name}: slowest Rust note under half the answer limit",
                 max(rust) * 2 < ANSWER_LIMIT_US, f"{report.ms(max(rust))} ms"))
    grown = (memory["rss"]["rust2"] - memory["rss"]["dart2"]) / 1e6
    rows.append((f"{name}: memory does not go on growing ({GROWTH_MB} MB)", grown <= GROWTH_MB, f"{grown:.1f} MB"))
    return rows


def main(argv):
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--android", nargs="+", action="extend", default=[])
    p.add_argument("--ios", nargs="+", action="extend", default=[])
    a = p.parse_args(argv)
    rows = []
    for name in ("android", "ios"):
        try:
            texts = [Path(f).read_text(encoding="utf-8", errors="replace") for f in getattr(a, name)]
            rows += side(name, texts)
        except (report.Incomplete, KeyError, TypeError, ValueError, ZeroDivisionError, OSError) as e:
            rows.append((f"{name}: logs readable and whole", None, f"{type(e).__name__} {e}"))
    print("| Condition | Result | Seen |\n|---|---|---|")
    for what, ok, seen in rows:
        print(f"| {what} | {'NOT MEASURED' if ok is None else 'yes' if ok else 'NO'} | {seen} |")
    results = [ok for _, ok, _ in rows]
    code = 1 if False in results else 2 if None in results else 0
    print("\n" + {0: "YES: the Rust judge may go first.", 1: "NO: the Dart judge stays first.",
                  2: "NOT DECIDED: something was not measured; the Dart judge stays first."}[code])
    return code


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
