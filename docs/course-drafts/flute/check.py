#!/usr/bin/env python3
"""Checks the flute and recorder lesson drafts. Standard library only.

    python3 check.py            check the drafts and that FOUNDER-LIST.md is current
    python3 check.py --write    rewrite FOUNDER-LIST.md, then check
"""
import json
import re
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
NOTE = re.compile(r"^(\()?([A-G][#b]?[0-9])(?::(\d+(?:\.\d+)?))?(['^_])?(\))?$")
REST = re.compile(r"^R(?::(\d+(?:\.\d+)?))?$")
DURATIONS = {0.25, 0.5, 0.75, 1, 1.5, 2, 3, 4, 6, 8}
SEMITONE = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}
LANGS = ("tr", "en")
APP_RULE = HERE.parents[2] / "lib/app/practice/loop/practice_outcome.dart"
# Turkish suffix of each percentage the app can ask for ("%85'i").
SUFFIX = {80: "i", 85: "i", 90: "ı"}


def midi(name):
    step = SEMITONE[name[0]] + {"#": 1, "b": -1}.get(name[1:-1], 0)
    return 12 * (int(name[-1]) + 1) + step


def parse(play, meter):
    """Returns (notes, breath_groups_in_beats, has_slur, problems)."""
    num, den = (int(x) for x in meter.split("/"))
    bar_length = num * 4 / den
    notes, groups, problems = [], [], []
    group = bar = 0.0
    slur_open = has_slur = False
    bars = []
    for token in play.split():
        if token == "|":
            bars.append(bar)
            bar = 0.0
            continue
        if token == ",":
            groups.append(group)
            group = 0.0
            continue
        rest, note = REST.match(token), NOTE.match(token)
        if rest:
            length = float(rest.group(1) or 1)
            groups.append(group)
            group = 0.0
        elif note:
            opening, name, length, _, closing = note.groups()
            length = float(length or 1)
            if opening:
                if slur_open:
                    problems.append("slur opened twice")
                slur_open = has_slur = True
            if closing:
                if not slur_open:
                    problems.append("slur closed but not open")
                slur_open = False
            notes.append(name)
            group += length
        else:
            problems.append(f"unknown token {token!r}")
            continue
        if length not in DURATIONS:
            problems.append(f"unusual length in {token!r}")
        bar += length
    bars.append(bar)
    groups.append(group)
    for index, total in enumerate(bars, 1):
        if abs(total - bar_length) > 1e-9:
            problems.append(f"bar {index} holds {total:g} beats, not {bar_length:g}")
    if slur_open:
        problems.append("slur never closed")
    return notes, groups, has_slur, problems


def app_rule():
    """Reads (minimum heard share, {level: minimum accuracy}) from the app."""
    source = APP_RULE.read_text(encoding="utf-8")
    heard = float(re.search(r"defaultMinHeard = (\d*\.\d+);", source).group(1))
    block = re.search(r"levelAccuracy = \{(.*?)\};", source, re.S).group(1)
    levels = {int(a): float(b) for a, b in re.findall(r"(\d+): (\d*\.\d+)", block)}
    # a level the app does not list (stage 0) gets the fallback of `forLesson`
    fallback = float(re.search(r"levelAccuracy\[lesson\.level\] \?\? (\d*\.\d+)", source).group(1))
    return heard, levels, fallback


def pass_sentence(kind, heard, correct):
    """The sentence the drafts must show for a measured lesson or a level test."""
    heard, correct = round(heard * 100), round(correct * 100)
    tr_tempo, en_tempo = {
        "app": ("en az başlangıç temposunda", "at the start tempo or faster"),
        "test": ("en az hedef tempoda", "at the target tempo or faster"),
    }[kind]
    return {
        "tr": f"Tekrar döngüsü ve bekleme modu kapalıyken baştan sona {tr_tempo} çal. Uygulama notaların en az %{heard}'ini duyar ve "
              f"duyduklarının en az %{correct}'{SUFFIX[correct]} doğru olursa geçersin.",
        "en": f"With looping and wait mode off, play from start to end {en_tempo}. You pass when the app hears at least "
              f"{heard}% of the notes and at least {correct}% of what it hears is right.",
    }


def check_pass_rule(course):
    problems = []
    heard, levels, fallback = app_rule()
    want = {str(n): levels.get(n, fallback) for n in range(len(course["lessonsPerStage"]))}
    rule = course["passRule"]
    if rule["minHeard"] != heard or rule["minCorrect"] != want:
        problems.append(f"passRule differs from the app: heard {heard}, correct {want}")
    for kind in ("app", "test"):
        for stage, correct in want.items():
            if course["passText"][kind].get(stage) != pass_sentence(kind, heard, correct):
                problems.append(f"passText.{kind}.{stage} differs from the app's rule")
    return problems


def load():
    course = json.loads((HERE / "course.json").read_text(encoding="utf-8"))
    stages = []
    for number in range(len(course["lessonsPerStage"])):
        path = HERE / f"stage{number}.json"
        stages.append(json.loads(path.read_text(encoding="utf-8")))
    return course, stages


def check(course, stages):
    problems, known, ids, titles = check_pass_rule(course), set(), set(), set()
    low, high = (midi(n) for n in course["instruments"]["flute"]["writtenRange"])
    for instrument in course["instruments"].values():
        bottom, top = (midi(n) for n in instrument["writtenRange"])
        low, high = max(low, bottom), min(high, top)
    avoided = set(course["avoidedNotes"])
    per_session = course["programme"]["lessonsPerSession"]
    sessions = course["programme"]["sessionsPerWeek"]

    for number, stage in enumerate(stages):
        lessons = [x for x in stage["lessons"] if x.get("type", "lesson") == "lesson"]
        tests = [x for x in stage["lessons"] if x.get("type") == "test"]
        want = course["lessonsPerStage"][number]
        if len(lessons) != want:
            problems.append(f"stage {number}: {len(lessons)} lessons, expected {want}")
        if len(tests) != 1 or stage["lessons"][-1].get("type") != "test":
            problems.append(f"stage {number}: needs exactly one level test, at the end")

        for position, item in enumerate(stage["lessons"]):
            where = item.get("id", f"stage {number} #{position + 1}")
            is_test = item.get("type") == "test"
            expected_id = f"flt-s{number}-test" if is_test else f"flt-s{number}-{position + 1:02d}"
            if where != expected_id:
                problems.append(f"{where}: id should be {expected_id}")
            if where in ids:
                problems.append(f"{where}: id used twice")
            ids.add(where)

            missing = [k for k in ("day", "meter", "tempo", "by", "new", "play", *LANGS) if k not in item]
            if missing:
                problems.append(f"{where}: missing {', '.join(missing)}")
                continue
            if item["by"] not in ("app", "self"):
                problems.append(f"{where}: 'by' is app or self")
            fields = ["title", "goal", "text"] + (["check"] if item["by"] == "self" else [])
            for lang in LANGS:
                for field in fields:
                    if not str(item[lang].get(field, "")).strip():
                        problems.append(f"{where}: empty {lang}.{field}")
                extra = set(item[lang]) - set(fields)
                if extra:
                    problems.append(f"{where}: unexpected {lang} fields {sorted(extra)}")
                title = (lang, item[lang].get("title"))
                if title in titles:
                    problems.append(f"{where}: {lang} title used twice")
                titles.add(title)

            day = {"week": position // per_session // sessions + 1,
                   "session": position // per_session % sessions + 1}
            if item["day"] != day:
                problems.append(f"{where}: day should be {day}")

            start, target = item["tempo"]
            if not 40 <= start <= target <= 160:
                problems.append(f"{where}: tempo {item['tempo']}")

            notes, groups, has_slur, found = parse(item["play"], item["meter"])
            problems += [f"{where}: {p}" for p in found]
            if not notes and (item["by"] != "self" or number != 0):
                problems.append(f"{where}: no notes (only a set-up lesson of stage 0 may be silent)")
            for name in item["new"]:
                if name not in notes:
                    problems.append(f"{where}: new note {name} is not played")
                if name in known:
                    problems.append(f"{where}: note {name} is not new")
            known.update(item["new"])
            for name in sorted(set(notes)):
                if not low <= midi(name) <= high:
                    problems.append(f"{where}: {name} outside the range of both instruments")
                if name in avoided:
                    problems.append(f"{where}: {name} is on the avoided list")
                if name not in known:
                    problems.append(f"{where}: {name} is played before it is taught")
            limit = 12 if number < 2 else 15
            longest = max(groups, default=0) * 60 / start
            if longest > limit:
                problems.append(f"{where}: {longest:.0f} s without a breath (limit {limit})")
            marked = has_slur or "'" in item["play"] or "^" in item["play"]
            if item["by"] == "app" and marked:
                problems.append(f"{where}: slurs, short notes and accents are not measured, use by=self")
            if is_test and item["by"] != "app":
                problems.append(f"{where}: a level test is measured")
    return problems


def founder_list(course, stages):
    """The short list of important sentences: what the app hears or promises, and safety."""
    lessons = {item["id"]: item for stage in stages for item in stage["lessons"]}
    out = ["# Flute and recorder course: important sentences", "",
           "**NOT APPROVED.** Written by `check.py --write`; do not edit by hand.",
           "The course adds no screen or store text of its own. The other lesson texts are",
           "covered by the full reading in `READING.md`.", "",
           "## What the app hears, measures and promises (shown on every lesson)", ""]
    rows = [(f"pass.self", course["passText"]["self"])]
    rows += [(f"pass.{kind}.{stage} (stage {stage} {name})", text)
             for kind, name in (("app", "measured lessons"), ("test", "level test"))
             for stage, text in course["passText"][kind].items()]
    for key, text in rows:
        out += [f"- `{key}`", f"  - TR: {text['tr']}", f"  - EN: {text['en']}"]
    out += ["", "## Safety and instrument statements", ""]
    for lesson, field, why in course["founderList"]:
        item = lessons[lesson]
        out += [f"- `{lesson}` {field} ({why})",
                f"  - TR: {item['tr'][field]}", f"  - EN: {item['en'][field]}"]
    return "\n".join(out) + "\n"


def main():
    course, stages = load()
    target = HERE / "FOUNDER-LIST.md"
    problems = check(course, stages)
    if "--write" in sys.argv:
        target.write_text(founder_list(course, stages), encoding="utf-8")
    elif not target.exists() or target.read_text(encoding="utf-8") != founder_list(course, stages):
        problems.append("FOUNDER-LIST.md is not current: run check.py --write")
    for problem in problems:
        print(problem)
    total = sum(len(s["lessons"]) for s in stages)
    print(f"{total} items (lessons and level tests), {len(problems)} problems")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
