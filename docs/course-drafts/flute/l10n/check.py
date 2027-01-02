#!/usr/bin/env python3
"""Check the translations of the flute course drafts against the English source.

    python3 check.py            check the 12 language files
    python3 check.py --source DIR   also write source.en.json and source.tr.json to DIR
"""
import json
import re
import sys
from collections import Counter
from pathlib import Path

HERE = Path(__file__).resolve().parent
COURSE = HERE.parent
LANGS = "ar de es-419 fr hi id it ja ko pl pt-BR zh-Hans".split()
FIELDS = ("title", "goal", "text", "check")
PITCH = re.compile(r"(?<![A-Za-z])[A-G][#b♯♭]?[0-8](?![0-9])")
LATIN = "A-Za-zÀ-ɏ"
# A note letter standing alone. "A" is left out: it is also the English article.
NOTE = re.compile(rf"(?<![{LATIN}])[B-H](?![{LATIN}]|['’][{LATIN}])")
# German and Polish write the note B as H and may explain it next to the letter.
B_IS_H = re.compile(r"\((?:B = H|= H|polskie [HB]|international: B minor|Bm)\)")
KEY_NAME = re.compile(rf"(?<![{LATIN}])([A-Ha-h])-(?=(?:[Mm]oll|[Dd]ur)(?![{LATIN}]))")


def source(lang):
    # The draft holds no course title; this one follows the heading of ../README.md.
    out = {"course.title": {"en": "Flute and recorder course", "tr": "Flüt ve blok flüt kursu"}[lang]}
    stages = sorted(COURSE.glob("stage*.json"))
    for path in stages:
        for lesson in json.loads(path.read_text(encoding="utf-8"))["lessons"]:
            for field in FIELDS:
                if field in lesson[lang]:
                    out[f"{lesson['id']}.{field}"] = lesson[lang][field]
    # The pass and self sentences come last: they may still change.
    texts = json.loads((COURSE / "course.json").read_text(encoding="utf-8"))["passText"]
    for kind in ("app", "test"):
        for stage, pair in sorted(texts[kind].items()):
            out[f"passText.{kind}.{stage}"] = pair[lang]
    out["passText.self"] = texts["self"][lang]
    return out


def numbers(text):
    # "80%", "%80", "80 %" and the Arabic signs all count as the number 80.
    return Counter(re.findall(r"[0-9]+(?:\.[0-9]+)?", text))


def without_note_values(lang, text):
    # The app writes Korean note and rest values with digits, where English uses words.
    return re.sub(r"[0-9]+(?=분(?:음표|쉼표))", "", text) if lang == "ko" else text


def percents(text):
    return len(re.findall(r"[%٪％]", text))


def notes(lang, text):
    if lang == "en":
        text = re.sub(r"\b([B-H])s\b", r"\1", text)  # "three Bs"
    if lang in ("de", "pl"):
        text = KEY_NAME.sub(lambda m: m[1].upper().replace("H", "B") + "-", B_IS_H.sub("", text))
    return Counter(NOTE.findall(text))


def problems(lang, english):
    path = HERE / f"{lang}.json"
    if not path.exists():
        return [f"{lang}: file is missing"]
    data = json.loads(path.read_text(encoding="utf-8"))
    found = []
    if data.get("approval") != "NOT APPROVED" or data.get("locale") != lang:
        found.append(f"{lang}: header must say NOT APPROVED and its locale")
    texts = data.get("messages", {})
    found += [f"{lang}: missing {k}" for k in english if k not in texts]
    found += [f"{lang}: extra {k}" for k in texts if k not in english]
    for key, en in english.items():
        text = texts.get(key)
        if text is None:
            continue
        if not text.strip():
            found.append(f"{lang}: empty {key}")
            continue
        if numbers(without_note_values(lang, text)) != numbers(en):
            found.append(f"{lang}: numbers differ {key}: {text}")
        if percents(text) != percents(en):
            found.append(f"{lang}: percent signs differ {key}: {text}")
        if sorted(re.findall(r"\{[^}]*\}", text)) != sorted(re.findall(r"\{[^}]*\}", en)):
            found.append(f"{lang}: placeholders differ {key}: {text}")
        if Counter(PITCH.findall(text)) != Counter(PITCH.findall(en)):
            found.append(f"{lang}: pitch names differ {key}: {text}")
        if notes(lang, text) != notes("en", en):
            found.append(f"{lang}: note letters differ {key}: {text}")
        if text == en and len(en.split()) > 2:
            found.append(f"{lang}: still English {key}")
    return found


def main(argv):
    english = source("en")
    if len(argv) == 2 and argv[0] == "--source":
        for lang in ("en", "tr"):
            Path(argv[1], f"source.{lang}.json").write_text(
                json.dumps(source(lang), ensure_ascii=False, indent=1), encoding="utf-8")
    found = [p for lang in LANGS for p in problems(lang, english)]
    print("\n".join(found))
    print(f"{len(english)} strings, {len(LANGS)} languages, {len(found)} problems")
    return 1 if found else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
