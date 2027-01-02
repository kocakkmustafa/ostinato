#!/usr/bin/env python3
"""Builds stage-N.json and FOUNDER-LIST.md from src/stageN.py.

Run after every edit: python3 docs/course-drafts/violin/build.py
"""
import json
import pathlib
import re
import runpy

HERE = pathlib.Path(__file__).resolve().parent
STATUS = "NOT APPROVED"
TOOLS = re.compile(r"\b(click|(?<!fine )tuner|record|app)", re.IGNORECASE)
SESSIONS_PER_WEEK = 4
LESSONS_PER_SESSION = 2

STAGES = {
    0: ("Set-up and first sound", "Hazırlık ve ilk ses"),
    1: ("Basics", "Temeller"),
    2: ("First pieces", "İlk parçalar"),
    3: ("Technique and reading", "Teknik ve okuma"),
    4: ("Intermediate and performing", "Orta düzey ve seslendirme"),
}

# block of the practice session the lesson fits
BLOCKS = {"w": "warm-up", "t": "technique", "p": "piece", "e": "ear-or-reading", "r": "review"}

# How a lesson is passed: the app's rule for a line of single notes, by level.
# check.py compares these numbers with the app's code. Stage 0 uses level 1.
ACCURACY = {0: 80, 1: 80, 2: 85, 3: 85, 4: 90}
HEARD = 80
# The app has no cent rule for the violin yet: a proposal, in no sentence.
CENTS = {0: 40, 1: 35, 2: 30, 3: 25, 4: 20}
PASS_TEXT = {
    "self": (
        "Tick every line of your own check. The app does not measure this.",
        "Kendi kontrolündeki her satırı işaretle. Uygulama bunu ölçmez.",
    ),
    "notes": (
        "To pass, at least {share} of 100 of the notes the app can judge are at the written "
        "pitch, and at least {heard} of 100 notes are heard. From {open} beats a minute the "
        "next lesson opens; at {target} this one is completed.",
        "Geçmek için uygulamanın değerlendirebildiği her 100 notanın en az {share} tanesi "
        "yazılı sesinde olmalı ve her 100 notanın en az {heard} tanesi duyulmalı. Dakikada "
        "{open} vuruştan itibaren sonraki ders açılır; {target} vuruşta bu ders tamamlanır.",
    ),
    "test": (
        "To pass, in every part at least {share} of 100 of all its notes are at the written "
        "pitch, at {target} beats a minute or faster. A note the app does not hear counts as "
        "missed. A passed part stays passed.",
        "Geçmek için her bölümde tüm notaların her 100 tanesinden en az {share} tanesi, "
        "dakikada en az {target} vuruş hızında yazılı sesinde olmalı. Uygulamanın duymadığı "
        "nota kaçırılmış sayılır. Geçilen bölüm geçilmiş kalır.",
    ),
}


def passing(stage, kind, bpm):
    rule = {"by": kind}
    numbers = {}
    if kind != "self":
        tempo = {"open": bpm if kind == "test" else max(40, bpm - 10), "target": bpm}
        rule.update(share=ACCURACY[stage] / 100, tempo=tempo, centsProposal=CENTS[stage])
        if kind == "notes":
            rule["heard"] = HEARD / 100
        numbers = {"share": ACCURACY[stage], "heard": HEARD, **tempo}
    english, turkish = PASS_TEXT[kind]
    rule["text"] = {"en": english.format(**numbers), "tr": turkish.format(**numbers)}
    return rule


def lesson(stage, number, row):
    skill, block, kind, bpm, play, title_en, title_tr, goal_en, goal_tr, tip_en, tip_tr, *extra = row
    extra = extra[0] if extra else {}
    slot = (number - 1) // LESSONS_PER_SESSION
    test = kind == "test"
    extras = runpy.run_path(str(HERE / "src" / "checks.py"))
    ident = f"vln-s{stage}-test" if test else f"vln-s{stage}-{number:02d}"
    meter = extra.get("meter", "4/4")
    moves = {}
    if ident in extras["CHECKS"]:
        moves["checks"] = [{"en": e, "tr": t} for e, t in extras["CHECKS"][ident]]
    if ident in extras["PARTS"]:
        moves["parts"] = [
            {"bars": [a, b], "title": {"en": e, "tr": t}} for a, b, e, t in extras["PARTS"][ident]
        ]
    if "hand" in extra:
        moves["hand"] = {"en": extra["hand"][0], "tr": extra["hand"][1]}
    if "shifts" in extra:
        moves["startPosition"] = extra.get("start", 1)
        moves["shifts"] = [
            {"bar": b, "note": n, "position": p, "finger": f} for b, n, p, f in extra["shifts"]
        ]
    return {
        "id": ident,
        "kind": "test" if test else "lesson",
        "stage": stage,
        "order": number,
        "skill": skill,
        "programme": {
            "week": slot // SESSIONS_PER_WEEK + 1,
            "session": slot % SESSIONS_PER_WEEK + 1,
            "block": BLOCKS[block],
        },
        "title": {"en": title_en, "tr": title_tr},
        "goal": {"en": goal_en, "tr": goal_tr},
        "tip": {"en": tip_en, "tr": tip_tr},
        "play": play,
        "meter": meter,
        "bpm": bpm,
        "beat": "q." if meter == "6/8" else "q",
        "position": extra.get("position", 1),
        **moves,
        "stroke": extra.get("stroke", "bow"),
        "pass": passing(stage, kind, bpm),
        "status": STATUS,
    }


def build():
    stages = {}
    for stage, (en, tr) in STAGES.items():
        rows = runpy.run_path(str(HERE / "src" / f"stage{stage}.py"))["LESSONS"]
        stages[stage] = {
            "course": "violin",
            "stage": stage,
            "title": {"en": en, "tr": tr},
            "status": STATUS,
            "programme": {"sessionsPerWeek": SESSIONS_PER_WEEK, "minutesPerSession": "10-20"},
            "lessons": [lesson(stage, n, row) for n, row in enumerate(rows, 1)],
        }
    return stages


def outputs():
    stages = build()
    files = {}
    for stage, data in stages.items():
        files[f"stage-{stage}.json"] = json.dumps(data, ensure_ascii=False, indent=1) + "\n"
    lines = [
        "# Violin course drafts: the important sentences",
        "",
        "Status of every line: NOT APPROVED. Generated by build.py; do not edit by hand.",
        "Screen texts and every sentence that says what the app hears, measures or offers.",
        "There are no store texts in these drafts.",
        "",
        "## Stage names (screen)",
        "",
    ]
    lines += [f"- {k}: {e} | {t}" for k, (e, t) in STAGES.items()]
    lines += ["", "## How a lesson is passed (what the app measures)", ""]
    lines += ["These are the app's rules for single note lines; the violin is not in the app yet.", ""]
    lines += [f"- {k}: {e} | {t}" for k, (e, t) in PASS_TEXT.items()]
    lines += [
        "",
        f"Numbers put into the sentences: share {ACCURACY[1]} (stages 0 and 1), {ACCURACY[2]} "
        f"(stages 2 and 3), {ACCURACY[4]} (stage 4); heard {HEARD}; open and target tempo per entry.",
    ]
    lines += ["", "## Lesson sentences that name a tool of the app (click, tuner, recording)", ""]
    for data in stages.values():
        for item in data["lessons"]:
            for key in ("title", "goal", "tip"):
                if TOOLS.search(item[key]["en"]):
                    lines.append(f"- {item['id']} {key}: {item[key]['en']} | {item[key]['tr']}")
            for line in item.get("checks", []):
                if TOOLS.search(line["en"]):
                    lines.append(f"- {item['id']} check: {line['en']} | {line['tr']}")
    files["FOUNDER-LIST.md"] = "\n".join(lines) + "\n"
    return files


if __name__ == "__main__":
    for name, text in outputs().items():
        (HERE / name).write_text(text, encoding="utf-8")
        print(name)
