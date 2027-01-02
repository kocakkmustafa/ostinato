"""Writes stage-N.json and FOUNDER-LIST.md from source/. Run: python3 build.py"""
import importlib
import json
import re
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path[:0] = [str(HERE), str(HERE / "source")]
sys.dont_write_bytecode = True

SOUND = (
    "{bpm} BPM hızda yazılanın tamamını, doğru notalarla ve nabızdan kopmadan art arda iki kez çalıyorsun.",
    "At {bpm} BPM you play everything written twice in a row, with the right notes and a steady pulse.",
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


def check_of(check, bpm):
    if check in ("s", "m"):
        tr, en = SOUND if check == "s" else MUTE
        return {"by": "sound" if check == "s" else "self",
                "text": pair(tr.format(bpm=bpm), en.format(bpm=bpm))}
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
                "pass": check_of(x["check"], x["target"]),
                "programme": {"name": f"bass-stage-{number}", "day": day},
            })
    parts = [{"title": pair(tr, en), "play": {"beatsPerBar": 4,
              "feel": "shuffle" if tr == "Salınım" else "straight", "bars": bars(b),
              "chords": "".join(chords).split()},
              "tempo": {"start": bpm, "target": bpm}, "pass": check_of(c, bpm)}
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
    rows = [("Hedef hızda çalma (her derste hız yazar)", SOUND[0], SOUND[1]),
            ("Suslu dersler (öğrenci kendi karar verir)", MUTE[0], MUTE[1])]
    for s in stages:
        n = s["stage"]["number"]
        rows.append((f"Seviye {n} adı", s["stage"]["title"]["tr"], s["stage"]["title"]["en"]))
    test = stages[0]["test"]
    rows.append(("Seviye testi adı", "Seviye {n} testi", "Level {n} test"))
    rows.append(("Seviye testi amacı", test["goal"]["tr"], test["goal"]["en"]))
    rows.append(("Seviye testini geçme", test["pass"]["tr"], test["pass"]["en"]))
    templates = {check_of(k, x["tempo"]["target"])["text"]["tr"]
                 for s in stages for x in s["lessons"] for k in ("s", "m")}
    for s in stages:
        for x in s["lessons"]:
            if x["pass"]["text"]["tr"] not in templates:
                rows.append((x["id"], x["pass"]["text"]["tr"], x["pass"]["text"]["en"]))
    for s in stages:
        for x in s["lessons"]:
            if "cihaz" in x["how"]["tr"] or "akort" in x["goal"]["tr"].lower():
                rows.append((x["id"] + " (akort)", x["goal"]["tr"] + " " + x["how"]["tr"],
                             x["goal"]["en"] + " " + x["how"]["en"]))
    body = "".join(f"| {i} | {w} | {tr} | {en} |\n" for i, (w, tr, en) in enumerate(rows, 1))
    return ("# Bass course drafts: the important sentences\n\n"
            "NOT APPROVED. Written by build.py; do not edit by hand. {bpm} stands for the lesson's tempo.\n\n"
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
