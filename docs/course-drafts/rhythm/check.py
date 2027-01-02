#!/usr/bin/env python3
"""Checks the rhythm course drafts."""
import json
import re
import sys
from fractions import Fraction
from pathlib import Path

HERE = Path(__file__).resolve().parent
# Same note letters as the app's sequence grammar (practice_score.dart).
BEATS = {"w": 4, "h": 2, "q": 1, "e": Fraction(1, 2), "t": Fraction(1, 3), "s": Fraction(1, 4)}
TOKEN = re.compile(r"^[whqets]\.?(~[whqets]\.?)*(r|~)?$")
# Meters the app's parser cannot read yet (not a whole number of quarters).
NEW_METERS = {"5/8", "7/8", "9/8"}
METERS = {"2/4", "3/4", "4/4", "5/4", "7/4", "6/8", "12/8"} | NEW_METERS
INPUTS = {"clap", "tap", "self"}
FIELDS = ("id", "kind", "approval", "title", "goal", "how", "input", "play", "pass", "programme", "minutes")
BANNED = re.compile(r"\bwrong\b|yanlış", re.I)
errors = []


def parse(line, where):
    """Returns (meter, onsets) and reports bars that do not add up."""
    meter, _, body = line.partition(": ")
    if meter not in METERS:
        errors.append(f"{where}: meter {meter}")
        return meter, 0
    top, bottom = map(int, meter.split("/"))
    onsets, tied = 0, False
    for number, bar in enumerate(body.split("|"), 1):
        total = Fraction(0)
        triplets = 0
        for token in bar.split():
            if token == "ee":
                total += 1
                onsets += 2 - tied
                tied = False
                continue
            if not TOKEN.match(token):
                errors.append(f"{where}: token {token}")
                continue
            for part in token.rstrip("r~").split("~"):
                total += BEATS[part[0]] * (Fraction(3, 2) if part.endswith(".") else 1)
                triplets += part[0] == "t"
            if token.endswith("r"):
                tied = False
            else:
                onsets += not tied
                tied = token.endswith("~")
        if total != Fraction(top * 4, bottom):
            errors.append(f"{where}: bar {number} of '{line}' holds {total} quarters")
        if triplets % 3:
            errors.append(f"{where}: bar {number} has an open triplet")
    if tied:
        errors.append(f"{where}: tie without a following note")
    return meter, onsets


def app_rule():
    """The rhythm pass rule as the app's code holds it: level -> (window ms, on time %), heard %."""
    loop = HERE.parents[2] / "lib/app/practice/loop"
    rhythm = (loop / "practice_rhythm.dart").read_text(encoding="utf-8")
    outcome = (loop / "practice_outcome.dart").read_text(encoding="utf-8")

    def table(name):
        body = re.search(name + r" = \{([^}]*)\}", rhythm).group(1)
        return {int(k): float(v) for k, v in re.findall(r"(\d+):\s*([\d.]+)", body)}

    window, ratio = table("onTimeWindowMs"), table("onTimeRatio")
    heard = float(re.search(r"defaultMinHeard = ([\d.]+);", outcome).group(1))
    return {n: (int(window[n]), round(ratio[n] * 100)) for n in window}, round(heard * 100)


def check_pass(lesson, stage, rules, heard, where):
    """A pass sentence and its numbers say what the app requires at this level."""
    rule, sentence = lesson["pass"], lesson["pass"]["text"]
    if lesson["input"] == "self":
        if rule["mode"] != "selfCheck" or not sentence["en"].startswith("Not measured"):
            errors.append(f"{where}: a lesson that is not measured must say so")
        return
    level = max(stage, 1)  # stage 0 is the set-up part of level 1
    window, percent = rules[level]
    held = (rule.get("level"), rule.get("windowMs"), rule.get("onTimePercent"), rule.get("heardPercent"))
    if held != (level, window, percent, heard):
        errors.append(f"{where}: pass values {held}, the app has {(level, window, percent, heard)}")
    numbers = {window, percent} | ({heard} if lesson["kind"] == "lesson" else set())
    for lang, value in sentence.items():
        if {int(n) for n in re.findall(r"\d+", value)} != numbers:
            errors.append(f"{where}: the {lang} pass sentence does not name {sorted(numbers)}")


def main():
    stages = [json.loads(p.read_text(encoding="utf-8")) for p in sorted(HERE.glob("stage-*.json"))]
    if [s["stage"] for s in stages] != [0, 1, 2, 3, 4]:
        errors.append("stages 0 to 4 expected")
    rules, heard = app_rule()
    sentences, ids, lessons, tests, new_meter_lessons = [], set(), 0, 0, []

    def text(value, where):
        if set(value) != {"en", "tr"} or not all(v.strip() for v in value.values()):
            errors.append(f"{where}: needs en and tr")
            return
        if any(BANNED.search(v) for v in value.values()):
            errors.append(f"{where}: banned word")
        if (value["en"], value["tr"]) not in [s[1:] for s in sentences]:
            sentences.append((where, value["en"], value["tr"]))

    for stage in stages:
        n = stage["stage"]
        text(stage["name"], f"stage {n} name")
        text(stage["dailyRoutine"], f"stage {n} routine")
        seen_days = set()
        for lesson in stage["lessons"]:
            where = lesson.get("id", f"stage {n} ?")
            missing = [f for f in FIELDS if not lesson.get(f)]
            if lesson.get("kind") == "lesson" and "tempo" not in lesson:
                missing.append("tempo")
            if missing:
                errors.append(f"{where}: missing {missing}")
                continue
            if where in ids:
                errors.append(f"{where}: id used twice")
            ids.add(where)
            lessons += lesson["kind"] == "lesson"
            tests += lesson["kind"] == "test"
            if lesson["approval"] != "NOT APPROVED":
                errors.append(f"{where}: must be NOT APPROVED")
            if lesson["input"] not in INPUTS:
                errors.append(f"{where}: input {lesson['input']}")
            for key in ("title", "goal", "how"):
                text(lesson[key], f"{where} {key}")
            text(lesson["pass"]["text"], f"{where} pass")
            check_pass(lesson, n, rules, heard, where)
            day = (lesson["programme"]["week"], lesson["programme"]["session"])
            if day in seen_days or not 1 <= day[1] <= stage["sessionsPerWeek"]:
                errors.append(f"{where}: programme day {day}")
            seen_days.add(day)
            tempos = [p.get("tempo") for p in lesson["play"]]
            if "tempo" in lesson:
                t = lesson["tempo"]
                tempos = [t["open"], t["target"]] + lesson.get("steps", [])
                if t["open"] > t["target"]:
                    errors.append(f"{where}: tempo goes down")
            if not all(isinstance(t, int) and 30 <= t <= 240 for t in tempos):
                errors.append(f"{where}: tempo outside 30-240")
            meters = set()
            for play in lesson["play"]:
                meter, onsets = parse(play["rhythm"], where)
                meters.add(meter)
                for key, allowed in (("hands", {"R", "L"}), ("sounds", {"low", "high"})):
                    if key in play:
                        marks = play[key].split()
                        if len(marks) != onsets or not set(marks) <= allowed:
                            errors.append(f"{where}: {key} {len(marks)} for {onsets} onsets")
                if any(not 0 <= a < onsets for a in play.get("accents", [])):
                    errors.append(f"{where}: accent outside the line")
            bars = lesson["play"][0]["rhythm"].count("|") + 1
            if any(not 1 <= b <= bars for b in lesson.get("silentBars", [])):
                errors.append(f"{where}: silent bar outside the line")
            if meters & NEW_METERS:
                new_meter_lessons.append(where)

    if not 95 <= lessons + tests <= 110 or tests != 5:
        errors.append(f"count: {lessons} lessons, {tests} tests")
    # Every row of the founder's list must be a sentence of the course, word for word.
    known = {(en, tr) for _, en, tr in sentences}
    listing = (HERE / "FOUNDER-LIST.md").read_text(encoding="utf-8")
    rows = [line for line in listing.splitlines() if line.startswith("| ")][1:]
    for row in rows:
        _, _, en, tr, _ = [cell.strip() for cell in row.split("|")]
        if (en, tr) not in known:
            errors.append(f"FOUNDER-LIST.md: not in the course: {en}")
    if "NOT APPROVED" not in listing or not rows:
        errors.append("FOUNDER-LIST.md: empty or not marked")
    for e in errors:
        print("FAIL", e)
    print(f"{lessons} lessons, {tests} tests, {len(sentences)} sentences, "
          f"{len(new_meter_lessons)} in meters the app cannot read yet: {', '.join(new_meter_lessons)}")
    print(f"{len(errors)} faults")
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main())
