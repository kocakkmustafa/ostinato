#!/usr/bin/env python3
"""Translations of the reading and theory drafts into the app's other languages.

  python3 check_l10n.py --source   rewrite source.json from the drafts
  python3 check_l10n.py            check every language file (exit 1 on a fault)
  python3 check_l10n.py de fr      check only these languages

The drafts one folder up stay the source of English and Turkish.
"""
import hashlib
import json
import re
import sys
from collections import Counter
from pathlib import Path

HERE = Path(__file__).resolve().parent
COURSE = HERE.parent
APP_L10N = HERE.parents[3] / "assets" / "l10n"
FILES = ["course.json"] + [f"stage-{n}.json" for n in range(5)]
NOTES = "CDEFGAB"
# Korean music terms are written with digits where English uses words
# (quarter note, perfect fifth, triad, first inversion).
TERM_NUMBER = {"ko": r"\d+(?=분|도|화음|음|전위)"}
LATIN = "A-Za-z\u00c0-\u024f"


def key(pair):
    return "s" + hashlib.sha1(f"{pair['en']}\x00{pair['tr']}".encode()).hexdigest()[:10]


def pairs(node, path=""):
    """Every {en, tr} object with the place it stands."""
    if isinstance(node, dict):
        if set(node) == {"en", "tr"}:
            yield path, node
            return
        for name, value in node.items():
            yield from pairs(value, f"{path}.{name}" if path else name)
    elif isinstance(node, list):
        for n, value in enumerate(node):
            label = value["id"] if isinstance(value, dict) and "id" in value else str(n)
            yield from pairs(value, f"{path}.{label}")


def drafts():
    return {name: json.loads((COURSE / name).read_text(encoding="utf-8")) for name in FILES}


def founder_rows():
    """The {en, tr} rows of FOUNDER-LIST.md."""
    rows = (COURSE / "FOUNDER-LIST.md").read_text(encoding="utf-8").splitlines()
    cells = [[c.strip() for c in row.strip("|").split("|")] for row in rows if row.startswith("|")]
    return [{"en": c[1], "tr": c[0]} for c in cells[2:]]


def source():
    strings = {}
    for name, data in drafts().items():
        for path, pair in pairs(data):
            entry = strings.setdefault(key(pair), {"en": pair["en"], "tr": pair["tr"], "where": []})
            entry["where"].append(f"{name}:{path}")
    # The course title stands in no draft file, only in the founder's list.
    for pair in founder_rows():
        entry = strings.setdefault(key(pair), {**pair, "where": ["FOUNDER-LIST.md"]})
        entry["founder"] = True
    return {"status": "NOT APPROVED", "strings": strings}


def languages():
    return sorted(p.stem for p in APP_L10N.glob("*.json")
                  if "." not in p.stem and p.stem not in ("en", "tr"))


def numbers(text):
    return Counter(n.replace(",", ".") for n in re.findall(r"\d+(?:[.,]\d+)?", text))


def numbers_differ(lang, en, text):
    want, got = numbers(en), numbers(text)
    if lang not in TERM_NUMBER:
        return want != got
    terms = Counter(re.findall(TERM_NUMBER[lang], text))
    return bool(want - got) or bool((got - want) - terms)


def fixed(text):
    """Signs that stay as they are in every language."""
    found = re.findall(
        rf"\{{[^}}]*\}}|\d+/\d+|(?<![{LATIN}])(?:[A-G]/[A-G]|[A-G](?:maj7|m7|7)|D\.C\.|D\.S\."
        rf"|AABA|IV|vi|ii|V)(?![{LATIN}])|[<>]", text)
    return Counter(found)


def question_choices():
    for name, data in drafts().items():
        for lesson in data.get("lessons", []):
            if not isinstance(lesson, dict):
                continue
            for n, q in enumerate(lesson["questions"]):
                yield f"{lesson['id']} question {n + 1}", q["choices"]


def check(lang, src, faults):
    path = HERE / f"{lang}.json"
    if not path.exists():
        faults.append(f"{lang}: file missing")
        return
    data = json.loads(path.read_text(encoding="utf-8"))
    if set(data) != {"language", "status", "noteNames", "strings"}:
        faults.append(f"{lang}: top keys {sorted(data)}")
        return
    if data["language"] != lang or data["status"] != "NOT APPROVED":
        faults.append(f"{lang}: language or status line")
    names = data["noteNames"]
    if sorted(names) != sorted(NOTES) or len(set(names.values())) != 7:
        faults.append(f"{lang}: noteNames needs seven different names")
    got, want = data["strings"], src["strings"]
    faults += [f"{lang}: {k} missing" for k in want.keys() - got.keys()]
    faults += [f"{lang}: {k} not in source" for k in got.keys() - want.keys()]
    for k in want.keys() & got.keys():
        text, en = got[k], want[k]["en"]
        if not isinstance(text, str) or not text.strip() or text != text.strip():
            faults.append(f"{lang}: {k} empty or padded")
            continue
        if numbers_differ(lang, en, text):
            faults.append(f"{lang}: {k} numbers differ: {en!r} -> {text!r}")
        if fixed(text) != fixed(en):
            faults.append(f"{lang}: {k} fixed signs differ: {en!r} -> {text!r}")
    for where, choices in question_choices():
        shown = [got.get(key(c)) if isinstance(c, dict) else c for c in choices]
        if None not in shown and len(set(shown)) != len(shown):
            faults.append(f"{lang}: {where}: two choices read the same: {shown}")


def main(args):
    if args == ["--source"]:
        (HERE / "source.json").write_text(
            json.dumps(source(), ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
        return 0
    faults = []
    src = json.loads((HERE / "source.json").read_text(encoding="utf-8"))
    if src != source():
        faults.append("source.json is stale: run check_l10n.py --source")
    faults += [f"founder row without a key: {p['en']!r}" for p in founder_rows()
               if key(p) not in src["strings"]]
    want = languages()
    if not args:
        have = sorted(p.stem for p in HERE.glob("*.json") if p.stem != "source")
        if have != want:
            faults.append(f"languages are {have}, the app has {want}")
    for lang in args or want:
        check(lang, src, faults)
    for fault in faults:
        print(fault)
    if not faults:
        print(f"ok: {len(src['strings'])} strings, {len(args or want)} languages")
    return 1 if faults else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
