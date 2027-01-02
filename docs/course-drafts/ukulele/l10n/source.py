"""Writes source.json: every text of the drafts once, as key -> {en, tr}. Run: python3 source.py

Identical texts share the key of their first place. The sentences of FOUNDER-LIST.md come last and carry
"important": true, so they are translated after the rest.
"""
import json
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
DRAFTS = HERE.parent


def strings():
    listed = (DRAFTS / "FOUNDER-LIST.md").read_text(encoding="utf-8")
    out, seen = {}, set()

    def add(key, pair):
        if (pair["tr"], pair["en"]) not in seen:
            seen.add((pair["tr"], pair["en"]))
            out[key] = {"en": pair["en"], "tr": pair["tr"]}
            if f'{pair["tr"]} | {pair["en"]}' in listed:
                out[key]["important"] = True

    # The drafts carry no course title field; taken from the heading of the drafts' README.
    add("course.title", {"tr": "Ukulele", "en": "Ukulele"})
    for n in range(5):
        for lesson in json.loads((DRAFTS / f"stage-{n}.json").read_text(encoding="utf-8")):
            for field in ("title", "goal", "text"):
                add(f'{lesson["id"]}.{field}', lesson[field])
            add(f'pass.{lesson["pass"]["type"]}.s{n}', lesson["pass"]["text"])
    return dict(sorted(out.items(), key=lambda kv: kv[1].get("important", False)))


if __name__ == "__main__":
    text = json.dumps(strings(), ensure_ascii=False, indent=1) + "\n"
    (HERE / "source.json").write_text(text, encoding="utf-8")
    print(len(strings()), "texts")
