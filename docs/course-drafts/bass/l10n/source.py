"""Writes source.json: every text of the drafts once, as key -> {en, tr}. Run: python3 source.py

The measured and muted pass sentences are templates of build.py ({target}, {acc}, {heard}, {start}, {bpm}),
translated once. Identical texts share the key of their first place.
"""
import json
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
DRAFTS = HERE.parent
sys.dont_write_bytecode = True
sys.path.insert(0, str(DRAFTS))
import build  # noqa: E402

TEMPLATES = {"pass.sound": build.SOUND, "pass.opens": build.OPENS, "pass.mute": build.MUTE}


def built(pair):
    """True when the pass sentence is filled from a template."""
    return any(marker in pair["en"] for marker in ("BPM at least", "during the rests on playback"))


def strings():
    out, seen = {}, set()

    def add(key, pair):
        if (pair["tr"], pair["en"]) not in seen:
            seen.add((pair["tr"], pair["en"]))
            out[key] = {"en": pair["en"], "tr": pair["tr"]}

    # The drafts carry no course title field; taken from the heading of the drafts' README.
    add("course.title", {"tr": "Bas gitar", "en": "Electric bass"})
    for key, (tr, en) in TEMPLATES.items():
        add(key, {"tr": tr.strip(), "en": en.strip()})
    for n in range(5):
        stage = json.loads((DRAFTS / f"stage-{n}.json").read_text(encoding="utf-8"))
        add(f"bass-s{n}.title", stage["stage"]["title"])
        for lesson in stage["lessons"]:
            add(lesson["id"].rsplit("-", 1)[0] + ".module", lesson["module"])
            for field in ("title", "goal", "how"):
                add(f'{lesson["id"]}.{field}', lesson[field])
            if not built(lesson["pass"]["text"]):
                add(f'{lesson["id"]}.pass', lesson["pass"]["text"])
        test = stage["test"]
        for field in ("title", "goal", "pass"):
            add(f'{test["id"]}.{field}', test[field])
        for i, part in enumerate(test["parts"], 1):
            add(f'{test["id"]}.part{i}.title', part["title"])
            if not built(part["pass"]["text"]):
                add(f'{test["id"]}.part{i}.pass', part["pass"]["text"])
    return out


if __name__ == "__main__":
    (HERE / "source.json").write_text(json.dumps(strings(), ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
