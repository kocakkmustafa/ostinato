"""Writes stage-N.json and FOUNDER-LIST.md from source/. Run: python3 build.py"""
import importlib
import json
import re
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path[:0] = [str(HERE), str(HERE / "source")]
sys.dont_write_bytecode = True

# The app's measured rule (lib/app/practice/loop/practice_outcome.dart, PassCriteria); check.py compares.
ACCURACY = {0: 80, 1: 80, 2: 85, 3: 85, 4: 90}  # by stage; stage 0 takes the level 1 value
HEARD = 80
SOUND = (
    "{target} BPM hedef hızda, karar verilen notalarda en az %{acc} doğruluk var ve notaların en az %{heard}'i duyulmuş.",
    "At the target {target} BPM at least {acc}% of the judged notes are right and at least {heard}% of the notes are heard.",
)
OPENS = (
    " Aynı sonuç {start} BPM açılış hızında sonraki dersi açar.",
    " The same result at the opening {start} BPM opens the next lesson.",
)
MUTE = (
    "{bpm} BPM hızda iki kez art arda çalıyorsun ve kayıtta suslarda hiçbir tel çınlamıyor.",
    "At {bpm} BPM you play it twice in a row and no string rings during the rests on playback.",
)


def pair(tr, en):
    return {"tr": tr, "en": en}


def bars(text):
    out = []
    for part in text.split("|"):
        part, _, times = part.partition("*")
        out += [part.split()] * int(times or 1)
    return out


def check_of(check, bpm, stage_number, start=None):
    """start: the opening tempo, when a pass there opens the next lesson (not for a module's last lesson or a test)."""
    if check == "s":
        values = {"target": bpm, "acc": ACCURACY[stage_number], "heard": HEARD, "start": start}
        tr, en = (text.format(**values) for text in SOUND)
        if start and start < bpm:
            tr, en = tr + OPENS[0].format(**values), en + OPENS[1].format(**values)
        return {"by": "sound", "text": pair(tr, en)}
    if check == "m":
        return {"by": "self", "text": pair(MUTE[0].format(bpm=bpm), MUTE[1].format(bpm=bpm))}
    return {"by": "self", "text": pair(*check)}


def stage(number):
    mod = importlib.import_module(f"s{number}")
    lessons, day = [], 0
    for m, module in enumerate(mod.MODULES, 1):
        for n, x in enumerate(module["lessons"], 1):
            day += 1
            lessons.append({
                "id": f"bass-s{number}-m{m:02d}-{n:02d}",
                "module": pair(*module["title"]),
                "title": pair(*x["title"]),
                "goal": pair(*x["goal"]),
                "how": pair(*x["how"]),
                "play": {"beatsPerBar": x["meter"], "feel": x["feel"], "bars": bars(x["bars"]),
                         "chords": x["chords"].split()},
                "tempo": {"start": x["start"], "target": x["target"]},
                "pass": check_of(x["check"], x["target"], number,
                                 None if n == len(module["lessons"]) else x["start"]),
                "programme": {"name": f"bass-stage-{number}", "day": day},
            })
    parts = [{"title": pair(tr, en), "play": {"beatsPerBar": 4,
              "feel": "shuffle" if tr == "Salınım" else "straight", "bars": bars(b),
              "chords": "".join(chords).split()},
              "tempo": {"start": bpm, "target": bpm}, "pass": check_of(c, bpm, number)}
             for tr, en, b, bpm, c, *chords in mod.TEST]
    return {
        "course": "bass",
        "approval": "NOT APPROVED",
        "stage": {"number": number, "title": pair(*mod.STAGE[1:])},
        "lessons": lessons,
        "test": {
            "id": f"bass-s{number}-test",
            "title": pair(f"Seviye {number} testi", f"Level {number} test"),
            "goal": pair("Bu seviyenin üç becerisini art arda göstermek.", "Show three skills of this stage in a row."),
            "pass": pair("Üç bölümün üçünü de geçiyorsun.", "You pass all three parts."),
            "parts": parts,
            "programme": {"name": f"bass-stage-{number}", "day": day + 1},
        },
    }


def founder_list(stages):
    """Only the sentences that say what the app hears, measures or promises, and the names on screen."""
    rows = [("Ölçülen ders ve test geçişi", SOUND[0].replace("{heard}", str(HEARD)),
             SOUND[1].replace("{heard}", str(HEARD))),
            ("Modülün son dersi dışındaki derslere eklenen cümle", OPENS[0].strip(), OPENS[1].strip()),
            ("Seviyelere göre %{acc}", ", ".join(f"seviye {n}: %{v}" for n, v in ACCURACY.items()),
             ", ".join(f"stage {n}: {v}%" for n, v in ACCURACY.items())),
            ("Suslu dersler (öğrenci kendi karar verir)", MUTE[0], MUTE[1])]
    for s in stages:
        n = s["stage"]["number"]
        rows.append((f"Seviye {n} adı", s["stage"]["title"]["tr"], s["stage"]["title"]["en"]))
    test = stages[0]["test"]
    rows.append(("Seviye testi adı", "Seviye {n} testi", "Level {n} test"))
    rows.append(("Seviye testi amacı", test["goal"]["tr"], test["goal"]["en"]))
    rows.append(("Seviye testini geçme", test["pass"]["tr"], test["pass"]["en"]))
    for s in stages:
        for x in s["lessons"]:
            if x["pass"]["by"] == "self" and "suslarda" not in x["pass"]["text"]["tr"]:
                rows.append((x["id"], x["pass"]["text"]["tr"], x["pass"]["text"]["en"]))
        for n, part in enumerate(s["test"]["parts"], 1):
            text = part["pass"]["text"]
            if part["pass"]["by"] == "self" and "suslarda" not in text["tr"]:
                rows.append((f'{s["test"]["id"]} part {n}', text["tr"], text["en"]))
    for s in stages:
        for x in s["lessons"]:
            if "cihaz" in x["how"]["tr"] or "akort" in x["goal"]["tr"].lower():
                rows.append((x["id"] + " (akort)", x["goal"]["tr"] + " " + x["how"]["tr"],
                             x["goal"]["en"] + " " + x["how"]["en"]))
    body = "".join(f"| {i} | {w} | {tr} | {en} |\n" for i, (w, tr, en) in enumerate(rows, 1))
    return ("# Bass course drafts: the important sentences\n\n"
            "NOT APPROVED. Written by build.py; do not edit by hand. {bpm}, {target} and {start} stand for the lesson's tempo, {acc} for the stage's share.\n\n"
            "| # | Where | Türkçe | English |\n|---|---|---|---|\n" + body)


def outputs():
    stages = [stage(n) for n in range(5)]
    files = {f"stage-{n}.json": json.dumps(s, ensure_ascii=False, indent=1) + "\n"
             for n, s in enumerate(stages)}
    files["FOUNDER-LIST.md"] = founder_list(stages)
    return files


if __name__ == "__main__":
    for name, text in outputs().items():
        (HERE / name).write_text(text, encoding="utf-8")
