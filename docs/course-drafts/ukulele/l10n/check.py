"""Checks the translations: source.json matches the drafts; every language has the same keys; numbers and
placeholders equal the English text (digits inside the app's own term names aside); every file says NOT APPROVED. Run: python3 check.py"""
import json
import re
import sys
from collections import Counter
from pathlib import Path

HERE = Path(__file__).resolve().parent
APP_L10N = HERE.parents[3] / "assets" / "l10n"
sys.dont_write_bytecode = True
sys.path.insert(0, str(HERE))
import source  # noqa: E402


def marks(text):
    """Placeholders and numbers; native digits and decimal commas count as the same number."""
    plain = "".join(str(int(c)) if c.isdecimal() else c for c in text)
    plain = re.sub(r"(?<=\d),(?=\d)", ".", plain)
    return Counter(re.findall(r"\{\w+\}|\d+(?:\.\d+)?", plain))


# The app's Korean names for note lengths and seventh chords carry a digit that English spells out.
APP_TERMS = {"ko": r"(?<!\d)(?:2|4|8|16)분(?=음표|쉼표)|[장단]7(?=화음)"}


def main():
    errors = []
    strings = json.loads((HERE / "source.json").read_text(encoding="utf-8"))
    if strings != source.strings():
        errors.append("source.json differs from the drafts: run python3 source.py")
    # The app's languages are the files without a course part: <language>.json.
    languages = sorted(p.stem for p in APP_L10N.glob("*.json") if "." not in p.stem)
    languages = [x for x in languages if x not in ("en", "tr")]
    if len(languages) != 12:
        errors.append(f"expected 12 languages in assets/l10n, found {len(languages)}: {languages}")
    for language in languages:
        path = HERE / f"{language}.json"
        if not path.exists():
            errors.append(f"{language}: file missing")
            continue
        data = json.loads(path.read_text(encoding="utf-8"))
        if data.get("approval") != "NOT APPROVED":
            errors.append(f"{language}: approval must be NOT APPROVED")
        texts = data.get("texts", {})
        errors += [f"{language}: missing {key}" for key in strings.keys() - texts.keys()]
        errors += [f"{language}: unknown key {key}" for key in texts.keys() - strings.keys()]
        for key in strings.keys() & texts.keys():
            if not isinstance(texts[key], str) or not texts[key].strip():
                errors.append(f"{language}: empty {key}")
            elif marks(re.sub(APP_TERMS.get(language, "$^"), "", texts[key])) != marks(strings[key]["en"]):
                errors.append(f"{language}: numbers differ in {key}: "
                              f"{dict(marks(strings[key]['en']))} != {dict(marks(texts[key]))}")
    for line in sorted(errors):
        print(line)
    print(f"{len(strings)} texts, {len(languages)} languages, {len(errors)} errors")
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main())
