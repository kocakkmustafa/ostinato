#!/usr/bin/env python3
"""Checks the translations of the rhythm course drafts against stage-*.json."""
import json
import re
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
COURSE = HERE.parent
APP_L10N = HERE.parents[3] / "assets/l10n"
# Japanese and Korean note-value words are written with a digit; English spells them out.
NOTE_WORDS = re.compile(r"\d+(?=分(?:音符|休符))|\d+(?=분 ?(?:음표|쉼표))")
NUMBER = re.compile(r"\d+")
PLACEHOLDER = re.compile(r"\{[^}]*\}")
# The stage files hold no course title; it is the one in the heading of ../README.md.
TITLE = "Rhythm and hand percussion"


def source():
    """Key -> English sentence, for every {en, tr} pair of the stage files."""
    heading = (COURSE / "README.md").read_text(encoding="utf-8").splitlines()[0]
    if not heading.startswith(f"# {TITLE} course"):
        raise SystemExit(f"FAIL course title: README heading is '{heading}'")
    found = {"course.title": TITLE}

    def walk(value, path):
        if isinstance(value, dict):
            if set(value) == {"en", "tr"}:
                found[path] = value["en"]
                return
            for key, child in value.items():
                walk(child, f"{path}.{key}")
        elif isinstance(value, list):
            for index, child in enumerate(value):
                name = child.get("id", index) if isinstance(child, dict) else index
                walk(child, f"{path}.{name}")

    for file in sorted(COURSE.glob("stage-*.json")):
        stage = json.loads(file.read_text(encoding="utf-8"))
        walk(stage, f"s{stage['stage']}")
    return found


def languages():
    """The app's languages besides the two the drafts are written in."""
    names = {p.name.split(".")[0] for p in APP_L10N.glob("*.json")}
    return sorted(names - {"en", "tr"})


def main():
    english, errors = source(), []
    wanted = languages()
    present = sorted(p.stem for p in HERE.glob("*.json"))
    if present != wanted:
        errors.append(f"languages: have {present}, the app has {wanted}")
    for lang in present:
        data = json.loads((HERE / f"{lang}.json").read_text(encoding="utf-8"))
        if data.get("approval") != "NOT APPROVED" or data.get("language") != lang:
            errors.append(f"{lang}: header")
        texts = data["texts"]
        if list(texts) != list(english):
            missing = sorted(set(english) - set(texts))[:3]
            extra = sorted(set(texts) - set(english))[:3]
            errors.append(f"{lang}: keys differ, missing {missing}, extra {extra}")
        same = {}
        for key, en in english.items():
            value = texts.get(key, "")
            if not value.strip():
                errors.append(f"{lang} {key}: empty")
                continue
            digits = value
            if lang in ("ja", "ko") and not re.search(r"\d+(?:st|nd|rd|th)? note", en):
                digits = NOTE_WORDS.sub("", value)
            if sorted(NUMBER.findall(digits)) != sorted(NUMBER.findall(en)):
                errors.append(f"{lang} {key}: numbers {NUMBER.findall(digits)} for {NUMBER.findall(en)}")
            if sorted(PLACEHOLDER.findall(value)) != sorted(PLACEHOLDER.findall(en)):
                errors.append(f"{lang} {key}: placeholders")
            if value.count("%") + value.count("٪") != en.count("%"):
                errors.append(f"{lang} {key}: percent signs")
            # Sentences that differ only in numbers (the pass rules) are worded alike.
            shape = NUMBER.sub("#", value)
            if lang == "it":  # "il 75%" but "l'80%": the article follows the number's sound
                shape = shape.replace("l'#", "il #")
            if same.setdefault(NUMBER.sub("#", en), shape) != shape:
                errors.append(f"{lang} {key}: worded unlike the same English sentence")
    for error in errors:
        print("FAIL", error)
    print(f"{len(present)} languages, {len(english)} keys each")
    print(f"{len(errors)} faults")
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main())
