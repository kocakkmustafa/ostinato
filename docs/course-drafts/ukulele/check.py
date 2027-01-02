#!/usr/bin/env python3
"""Proves counts, fields, note range, bar lengths, chord spelling and pass rules of the drafts. Exit 0 = ok."""
import json, os, re, sys
from fractions import Fraction

HERE = os.path.dirname(os.path.abspath(__file__))
sys.dont_write_bytecode = True
sys.path.insert(0, HERE)
import build  # noqa: E402

DUR = {"w": Fraction(4), "h": Fraction(2), "q": Fraction(1), "e": Fraction(1, 2), "s": Fraction(1, 4),
       "t": Fraction(1, 3)}
METER = {"4/4": 4, "3/4": 3, "6/8": 3, "2/4": 2}  # in quarter notes
FORMULA = {"": (0, 4, 7), "m": (0, 3, 7), "7": (0, 4, 7, 10), "m7": (0, 3, 7, 10),
           "maj7": (0, 4, 7, 11), "sus4": (0, 5, 7)}


def length(code):
    base = DUR[code[0]]
    return base * Fraction(3, 2) if code[1:] == "." else base


def chord_ok(name):
    root = name[:2] if name[1:2] in ("#", "b") else name[:1]
    quality = name[len(root):]
    start = build.midi(root + "4") % 12
    want = {(start + i) % 12 for i in FORMULA[quality]}
    frets = build.SHAPES[name]
    got = {(build.OPEN[s] + int(f)) % 12 for s, f in zip((4, 3, 2, 1), frets)}
    return got == want


def block_errors(b):
    if b["type"] == "tuning":
        return [] if [s["note"] for s in b["strings"]] == ["G4", "C4", "E4", "A4"] else ["tuning notes"]
    errors = []
    total = METER[b["meter"]]
    slots = total * 2
    if b["type"] == "melody":
        for n, bar in enumerate(b["bars"], 1):
            if sum(length(e["duration"]) for e in bar) != total:
                errors.append("bar %d does not add up" % n)
            for e in bar:
                if "rest" not in e:
                    if not 0 <= e["fret"] <= 12 or build.OPEN[e["string"]] + e["fret"] != build.midi(e["note"]):
                        errors.append("note outside range or wrong place: " + e["note"])
    else:
        errors += ["chord spelling: " + c for c in b["shapes"] if not chord_ok(c)]
        if not b["bars"]:
            errors.append("no bars")
        if b["type"] == "strum":
            if len(b["pattern"]) != slots or set(b["pattern"]) - set("DUX-"):
                errors.append("strum pattern " + b["pattern"])
        elif len(b["strings"]) != slots or any(t != "-" and set(t) - set("1234") for t in b["strings"]):
            errors.append("pick pattern " + " ".join(b["strings"]))
    return errors


def app_rules():
    """The numbers the drafts promise must be the ones the app's code holds."""
    app = os.path.join(HERE, "..", "..", "..", "lib", "app")

    def read(*parts):
        with open(os.path.join(app, *parts), encoding="utf-8") as f:
            return f.read()

    def table(text, name):
        body = re.search(name + r"\s*=\s*\{(.*?)\};", text, re.S).group(1)
        return {int(k): round(float(v) * 100) for k, v in re.findall(r"(\d):\s*([\d.]+)", body)}

    outcome = read("practice", "loop", "practice_outcome.dart")
    rhythm = read("practice", "loop", "practice_rhythm.dart")
    tuner = read("tuner", "tuner_guidance.dart")
    found = {
        "note accuracy": (table(outcome, "levelAccuracy"), build.ACCURACY),
        "on time": (table(rhythm, "onTimeRatio"), build.ON_TIME),
        "heard": (round(float(re.search(r"defaultMinHeard\s*=\s*([\d.]+)", outcome).group(1)) * 100), build.HEARD),
        "tuner cents": (int(re.search(r"kDefaultTunerToleranceCents\s*=\s*(\d+)", tuner).group(1)), build.CENTS),
    }
    return ["app rule differs, %s: app %s, drafts %s" % (k, a, d) for k, (a, d) in found.items() if a != d]


def together(block):
    """More than one note at a time, which the app cannot judge."""
    return block["type"] == "strum" or (block["type"] == "pick" and any(len(t) > 1 for t in block["strings"]))


def measured_errors(r):
    """A note check is only promised for single notes. A strum in a test or a rhythm line is timed or
    self-checked; a plucked pair in a test must be marked as the learner's own check."""
    kind = r["pass"]["type"]
    if kind == "notes" and any(together(b) for b in r["play"]):
        return ["%s: note rule on more than one note at a time" % r["id"]]
    if kind in ("test", "rhythm"):
        return ["%s: measured part plucks two strings at once" % r["id"] for b in r["play"]
                if b["type"] == "pick" and together(b) and b.get("checkedBy") != "learner"]
    return []


def main():
    errors, ids, titles = app_rules(), [], []
    errors += ["chord spelling: " + c for c in build.SHAPES if not chord_ok(c)]
    for name, body in build.outputs().items():
        path = os.path.join(HERE, name)
        if not os.path.exists(path) or open(path, encoding="utf-8").read() != body:
            errors.append(name + " is not what build.py writes")
    if build.stages() != [0, 1, 2, 3, 4]:
        errors.append("stages 0-4 expected, found %s" % build.stages())
    for stage in build.stages():
        with open(os.path.join(HERE, "stage-%d.json" % stage), encoding="utf-8") as f:
            rows = json.load(f)
        if len(rows) != build.PER_STAGE:
            errors.append("stage %d has %d lessons" % (stage, len(rows)))
        if [r["kind"] for r in rows].count("test") != 1 or rows[-1]["kind"] != "test":
            errors.append("stage %d: one level test, last" % stage)
        for r in rows:
            i = r["id"]
            ids.append(i)
            titles += [r["title"]["tr"], r["title"]["en"]]
            for key in ("title", "goal", "text"):
                for lang in ("tr", "en"):
                    s = r[key][lang]
                    if not s.strip() or len(s) > 320:
                        errors.append("%s %s.%s empty or long" % (i, key, lang))
                    if "yanlış" in s.lower() or "wrong" in s.lower():
                        errors.append("%s: forbidden word" % i)
            want = build.pass_sentence(r["pass"]["type"], stage)
            if (r["pass"]["text"]["tr"], r["pass"]["text"]["en"]) != want:
                errors.append(i + ": pass sentence differs from the rule of its stage")
            if r["approval"] != build.STATUS or not r["play"] or not 5 <= r["minutes"] <= 30:
                errors.append(i + ": approval, play or minutes")
            errors += measured_errors(r)
            if r["tempo"] is None:
                if any(b["type"] != "tuning" for b in r["play"]):
                    errors.append(i + ": tempo missing")
            elif not 30 <= r["tempo"]["start"] <= r["tempo"]["target"] <= 200:
                errors.append(i + ": tempo")
            if r["pass"]["type"] == "notes" and not any(b["type"] in ("melody", "pick") for b in r["play"]):
                errors.append(i + ": note rule without notes")
            for b in r["play"]:
                errors += ["%s: %s" % (i, e) for e in block_errors(b)]
    errors += ["repeated title: " + t for t in sorted({t for t in titles if titles.count(t) > 1})]
    if len(ids) != len(set(ids)) or len(ids) != 150:
        errors.append("150 different ids expected, found %d" % len(set(ids)))
    for e in errors:
        print("FAULT", e)
    print("%d lessons and tests, %d faults" % (len(ids), len(errors)))
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main())
