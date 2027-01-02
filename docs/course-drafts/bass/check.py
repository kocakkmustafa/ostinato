"""Checks the bass course drafts. Run: python3 check.py"""
import json
import re
import sys

sys.dont_write_bytecode = True
from build import HERE, outputs

NOTE = re.compile(r"^([hps]?)(?:r|([EADG])(x|\d{1,2}))([whqes])(\.?)(~?)$")
BEATS = {"w": 4, "h": 2, "q": 1, "e": 0.5, "s": 0.25}
OPEN = {"E": 28, "A": 33, "D": 38, "G": 43}  # sounding MIDI, standard four-string
PITCH = {"C": 0, "C#": 1, "Db": 1, "D": 2, "D#": 3, "Eb": 3, "E": 4, "F": 5, "F#": 6,
         "Gb": 6, "G": 7, "G#": 8, "Ab": 8, "A": 9, "A#": 10, "Bb": 10, "B": 11}
MAX_FRET = 12
APP_RULE = HERE.parents[2] / "lib/app/practice/loop/practice_outcome.dart"


def app_rule():
    """The shares the app itself asks for: {level: percent right}, percent heard."""
    code = APP_RULE.read_text(encoding="utf-8")
    levels = re.search(r"levelAccuracy = \{(.*?)\};", code, re.S).group(1)
    share = {int(k): round(float(v) * 100) for k, v in re.findall(r"(\d): ([.\d]+)", levels)}
    heard = re.search(r"defaultMinHeard = ([.\d]+);", code).group(1)
    return share, round(float(heard) * 100)


def check_rule(where, passed, tempo, stage_number, opens, rule, errors):
    if passed["by"] != "sound":
        return
    share, heard = rule
    acc = share[max(stage_number, 1)]  # the app has levels 1 to 4
    start, target = tempo["start"], tempo["target"]
    wanted = {"tr": [f"{target} BPM hedef", f"en az %{acc} doğruluk", f"en az %{heard}'i duyulmuş"],
              "en": [f"target {target} BPM", f"least {acc}% of the judged", f"least {heard}% of the notes are heard"]}
    opening = {"tr": f"{start} BPM açılış", "en": f"opening {start} BPM"}
    for language, parts in wanted.items():
        text = passed["text"][language]
        for part in parts:
            if part not in text:
                errors.append(f"{where}: {language} pass does not state the app's rule ({part})")
        if (opening[language] in text) != (opens and start < target):
            errors.append(f"{where}: {language} pass is wrong about the opening tempo")


def check_play(where, play, tempo, errors):
    if not play["bars"]:
        errors.append(f"{where}: no bars")
    if play["chords"] and len(play["chords"]) != len(play["bars"]):
        errors.append(f"{where}: {len(play['chords'])} chords for {len(play['bars'])} bars")
    if not 40 <= tempo["start"] <= tempo["target"] <= 140:
        errors.append(f"{where}: tempo {tempo}")
    last = None  # (string, fret) of the note before
    tie = None
    for i, bar in enumerate(play["bars"]):
        total, halves = 0, {}
        for token in bar:
            m = NOTE.match(token)
            if not m:
                errors.append(f"{where}: bad note {token!r}")
                continue
            how, string, fret, length, dot, tied = m.groups()
            total += BEATS[length] * (1.5 if dot else 1)
            note = None
            if string and fret != "x":
                fret = int(fret)
                if fret > MAX_FRET:
                    errors.append(f"{where}: {token} is above fret {MAX_FRET}")
                note = (string, fret)
                half = 1 if total - BEATS[length] * (1.5 if dot else 1) >= play["beatsPerBar"] / 2 else 0
                halves.setdefault(half, OPEN[string] + fret)
            if tie and note != tie:
                errors.append(f"{where}: tie into a different note at {token}")
            if how:
                ok = note and last and last[0] == note[0] and note[1] != last[1]
                if ok and how == "h":
                    ok = note[1] > last[1]
                if ok and how == "p":
                    ok = note[1] < last[1]
                if not ok:
                    errors.append(f"{where}: impossible {how} at {token}")
            tie = note if tied else None
            last = note
        if total != play["beatsPerBar"]:
            errors.append(f"{where}: bar {i + 1} has {total} beats")
        if play["chords"] and halves and i < len(play["chords"]):
            # "G+C" names one chord for each half of the bar.
            for half, chord in enumerate(play["chords"][i].split("+")):
                root = re.match(r"[A-G][#b]?", chord).group(0)
                note = halves.get(half) if "+" in play["chords"][i] else halves[min(halves)]
                if note is None or note % 12 != PITCH[root]:
                    errors.append(f"{where}: bar {i + 1} ({chord}) does not start on its root")
    if tie:
        errors.append(f"{where}: tie at the end")


def texts(where, node, errors):
    for key in ("title", "goal"):
        value = node.get(key, {})
        if not (value.get("tr", "").strip() and value.get("en", "").strip()):
            errors.append(f"{where}: missing {key}")


def main():
    errors = []
    rule = app_rule()
    for name, text in outputs().items():
        path = HERE / name
        if not path.exists() or path.read_text(encoding="utf-8") != text:
            errors.append(f"{name} is not what build.py writes")
    stages = [json.loads((HERE / f"stage-{n}.json").read_text(encoding="utf-8")) for n in range(5)]
    ids, titles, lessons = [], [], 0
    for stage in stages:
        if stage["approval"] != "NOT APPROVED":
            errors.append("a stage is not marked NOT APPROVED")
        if len(stage["lessons"]) != 30:
            errors.append(f"stage {stage['stage']['number']}: {len(stage['lessons'])} lessons")
        days = [x["programme"]["day"] for x in stage["lessons"]] + [stage["test"]["programme"]["day"]]
        if days != list(range(1, 32)):
            errors.append(f"stage {stage['stage']['number']}: programme days {days}")
        for x in stage["lessons"]:
            where = x.get("id", "?")
            ids.append(where)
            titles.append(x["title"]["tr"])
            lessons += 1
            texts(where, x, errors)
            for key in ("how", "module"):
                if not (x[key]["tr"].strip() and x[key]["en"].strip()):
                    errors.append(f"{where}: missing {key}")
            if x["pass"]["by"] not in ("sound", "self") or not x["pass"]["text"]["tr"]:
                errors.append(f"{where}: pass")
            check_play(where, x["play"], x["tempo"], errors)
            check_rule(where, x["pass"], x["tempo"], stage["stage"]["number"],
                       not where.endswith("-06"), rule, errors)
            if "suslarda" in x["pass"]["text"]["tr"] and not any(
                    n.startswith("r") for bar in x["play"]["bars"] for n in bar):
                errors.append(f"{where}: pass speaks of rests, the lesson has none")
        test = stage["test"]
        ids.append(test["id"])
        texts(test["id"], test, errors)
        if len(test["parts"]) != 3:
            errors.append(f"{test['id']}: needs three parts")
        for n, part in enumerate(test["parts"], 1):
            check_play(f"{test['id']} part {n}", part["play"], part["tempo"], errors)
            check_rule(f"{test['id']} part {n}", part["pass"], part["tempo"], stage["stage"]["number"],
                       False, rule, errors)
    for kind, values in (("id", ids), ("title", titles)):
        for value in sorted({v for v in values if values.count(v) > 1}):
            errors.append(f"repeated {kind}: {value}")
    for e in errors:
        print("FAIL", e)
    print(f"{lessons} lessons, {len(stages)} level tests, {len(errors)} errors")
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main())
