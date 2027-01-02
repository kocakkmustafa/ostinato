#!/usr/bin/env python3
"""Check of the reading and theory drafts. Reads the JSON files only, with its
own note arithmetic, so that a fault in build.py is not repeated here.
Run: python3 check.py  (exit 1 and one line per fault when something is off).
"""
import json
import os
import re
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
# Semitones above C, and the position of each letter on the staff.
PITCHES = {"C": (0, 0), "D": (2, 1), "E": (4, 2), "F": (5, 3), "G": (7, 4), "A": (9, 5), "B": (11, 6)}
LOW, HIGH = "E2", "C6"
LENGTHS = {"w": 48, "h": 24, "q": 12, "e": 6, "s": 3}  # 48 = one whole note
BAR = {"4/4": 48, "3/4": 36, "2/4": 24, "6/8": 36}
SHARP_ORDER, FLAT_ORDER = "FCGDAEB", "BEADGCF"
MAJOR_FIFTHS = {"C": 0, "G": 1, "D": 2, "A": 3, "E": 4, "F": -1, "Bb": -2, "Eb": -3, "Ab": -4}


def parse(pitch):
    m = re.fullmatch(r"([A-G])(bb|##|b|#)?(\d)", pitch)
    if not m:
        raise ValueError(f"bad pitch {pitch!r}")
    semi, pos = PITCHES[m[1]]
    alt = {None: 0, "b": -1, "#": 1, "bb": -2, "##": 2}[m[2]]
    octave = int(m[3])
    return 12 * (octave + 1) + semi + alt, 7 * octave + pos, m[1] + (m[2] or "")


def length(token):
    m = re.fullmatch(r"[^:]+:([whqes])(\.|t)?(~)?", token)
    if not m:
        raise ValueError(f"bad token {token!r}")
    n = LENGTHS[m[1]]
    if m[2] == ".":
        n += n // 2
    if m[2] == "t":
        n = n * 2 // 3
    return n


def interval_name(low, high):
    lm, lp, _ = parse(low)
    hm, hp, _ = parse(high)
    number, semis = hp - lp + 1, hm - lm
    natural = {1: 0, 2: 2, 3: 4, 4: 5, 5: 7, 6: 9, 7: 11, 8: 12}[number]
    diff = semis - natural
    if number in (1, 4, 5, 8):
        kind = {0: "P", 1: "A", -1: "d"}[diff]
    else:
        kind = {0: "M", -1: "m", 1: "A", -2: "d"}[diff]
    return f"{kind}{number}"


CHORD_NAMES = {
    ("M3", "P5"): "maj", ("m3", "P5"): "min", ("m3", "d5"): "dim", ("M3", "A5"): "aug",
    ("M3", "P5", "M7"): "maj7", ("M3", "P5", "m7"): "dom7", ("m3", "P5", "m7"): "min7",
    ("m3", "d5", "m7"): "hdim7", ("m3", "d5", "d7"): "dim7",
}


def signature(tonic, mode):
    if mode == "major":
        n = MAJOR_FIFTHS[tonic]
    else:  # relative major is a minor third above
        _, pos, _ = parse(tonic + "3")
        target = (parse(tonic + "3")[0] + 3) % 12
        n = next(v for k, v in MAJOR_FIFTHS.items()
                 if parse(k + "3")[0] % 12 == target and (PITCHES[k[0]][1] - pos) % 7 == 2)
    return "0" if n == 0 else f"{abs(n)}{'#' if n > 0 else 'b'}"


def degree_name(root, scale, degree):
    tonic = root[:-1]
    letters = "CDEFGAB"
    letter = letters[(letters.index(tonic[0]) + degree - 1) % 7]
    sig = signature(tonic, "major" if scale == "major" else "natural")
    count = int(sig[:-1]) if sig != "0" else 0
    alt = 0
    if sig.endswith("#") and letter in SHARP_ORDER[:count]:
        alt = 1
    if sig.endswith("b") and letter in FLAT_ORDER[:count]:
        alt = -1
    if (scale, degree) in {("harmonic", 7), ("melodic", 6), ("melodic", 7)}:
        alt += 1
    return letter + {-1: "b", 0: "", 1: "#", 2: "##"}[alt]


def check_verify(v, answer, where, fail):
    kind = v["type"]
    if kind == "note":
        expected = parse(v["pitch"])[2]
    elif kind == "interval":
        expected = interval_name(*v["notes"])
    elif kind == "step":
        gap = parse(v["notes"][1])[0] - parse(v["notes"][0])[0]
        expected = {1: "half step", 2: "whole step"}.get(gap)
        answer = answer["en"]
    elif kind == "number":
        expected = str(parse(v["notes"][1])[1] - parse(v["notes"][0])[1] + 1)
    elif kind == "chord":
        root = v["notes"][0]
        expected = CHORD_NAMES.get(tuple(interval_name(root, n) for n in v["notes"][1:]))
    elif kind == "value":
        expected = f"{length(v['token'].join(['x:', ''])) / 12:g}"
    elif kind == "keysig":
        expected = signature(v["tonic"], v["mode"])
    elif kind == "degree":
        expected = degree_name(v["root"], v["scale"], v["degree"])
    else:
        fail(f"{where}: unknown check type {kind}")
        return
    if expected != answer:
        fail(f"{where}: answer {answer!r}, worked out {expected!r}")
    for p in [v.get("pitch"), *v.get("notes", [])]:
        if p and not parse(LOW)[0] <= parse(p)[0] <= parse(HIGH)[0]:
            fail(f"{where}: {p} outside {LOW}-{HIGH}")


def app_shares():
    """The share needed on screen questions per level, read from the app itself."""
    repo = os.path.join(HERE, "..", "..", "..")
    with open(os.path.join(repo, "lib/app/drill/drill_session.dart"), encoding="utf-8") as f:
        default = round(100 * float(re.search(r"this\.passShare = ([0-9.]+)", f.read())[1]))
    with open(os.path.join(repo, "docs/v1-curriculum/00-ders-format-sozlesmesi.md"), encoding="utf-8") as f:
        row = re.search(r"^\| D soruları \|(.*)\|$", f.read(), re.M)[1]
    levels = [int(x) for x in re.findall(r"%(\d+)", row)]
    if len(levels) != 4 or levels[0] != default:
        raise SystemExit("the app's pass rule changed: look at it again")
    return {0: levels[0], **dict(enumerate(levels, 1))}


def bilingual(x):
    return isinstance(x, dict) and set(x) == {"en", "tr"} and all(isinstance(v, str) and v.strip() for v in x.values())


def patterns(asked):
    """Ways to pass without reading: one button, or a button order one can see."""
    answers = [json.dumps(q["answer"], sort_keys=True, ensure_ascii=False) for q in asked]
    if len(answers) < 3:
        return []
    keys = [json.dumps(q["answer"], sort_keys=True) for q in asked]
    places = [[json.dumps(c, sort_keys=True) for c in q["choices"]].index(k) if k in
              [json.dumps(c, sort_keys=True) for c in q["choices"]] else -1
              for q, k in zip(asked, keys)]
    found = []
    for name, row in (("answers", answers), ("answer buttons", places)):
        if len(set(row)) == 1:
            found.append(f"{name} are all the same")
        elif len(row) >= 4 and all(row[k] == row[k % 2] for k in range(len(row))):
            found.append(f"{name} take turns")
    size = max(len(q["choices"]) for q in asked)
    if len(places) >= 4 and len({(b - a) % size for a, b in zip(places, places[1:])}) == 1:
        found.append("answer buttons step in a fixed order")
    return list(dict.fromkeys(found))


def check_lesson(les, fail, shares=app_shares()):
    i = les.get("id", "?")
    need = {"id", "kind", "stage", "status", "programme", "title", "goal", "text", "play", "tempo", "questions", "pass"}
    if need - set(les):
        fail(f"{i}: missing {sorted(need - set(les))}")
        return
    for key in ("title", "goal", "text"):
        if not bilingual(les[key]):
            fail(f"{i}: {key} is not English and Turkish")
    if les["status"] != "NOT APPROVED":
        fail(f"{i}: status is not NOT APPROVED")
    p = les["programme"]
    if not (p["week"] >= 1 and 1 <= p["session"] <= 5 and 10 <= p["minutes"] <= 20):
        fail(f"{i}: programme {p}")
    if not 30 <= les["tempo"] <= 240:
        fail(f"{i}: tempo {les['tempo']}")

    play = les["play"]
    bars = play["bars"]
    if not bars:
        fail(f"{i}: nothing is played")
    for n, bar in enumerate(bars):
        total = 0
        for item in bar:
            group = item if isinstance(item, list) else [item]
            total += length(group[0])
            for token in group:
                if length(token) != length(group[0]):
                    fail(f"{i}: bar {n + 1} chord with unequal lengths")
                pitch = token.split(":")[0]
                if pitch not in ("x", "r") and not parse(LOW)[0] <= parse(pitch)[0] <= parse(HIGH)[0]:
                    fail(f"{i}: {pitch} outside {LOW}-{HIGH}")
        full = BAR[play["time"]]
        if play.get("pickup") and n == 0:
            if total >= full:
                fail(f"{i}: pickup bar is not short")
        elif total != full:
            fail(f"{i}: bar {n + 1} holds {total}, needs {full}")

    for n, (bar, sig) in enumerate(zip(bars, play.get("keys", []))):
        count = int(sig[:-1]) if sig != "0" else 0
        order, sign = (SHARP_ORDER, "#") if sig.endswith("#") else (FLAT_ORDER, "b")
        for item in bar:
            for token in item if isinstance(item, list) else [item]:
                pitch = token.split(":")[0]
                if pitch not in ("x", "r") and parse(pitch)[2][1:] != (sign if pitch[0] in order[:count] else ""):
                    fail(f"{i}: bar {n + 1} {pitch} does not fit the signature {sig}")
    if "keys" in play and len(play["keys"]) != len(bars):
        fail(f"{i}: one key signature per bar")
    for bar, sign in play.get("marks", []):
        if not (1 <= bar <= len(bars) and sign.strip()):
            fail(f"{i}: mark {sign!r} on bar {bar}")

    asked = les["questions"]
    of, correct = les["pass"]["of"], les["pass"]["correct"]
    need = -(-len(asked) * shares[les["stage"]] // 100)
    if of != len(asked) or correct != need:
        fail(f"{i}: pass {correct} of {of} with {len(asked)} questions")
    rule = les["pass"]["rule"]
    if not bilingual(rule) or rule["en"] != f"{correct} of {of} answers correct." \
            or rule["tr"] != f"{of} sorudan {correct} doğru yanıt.":
        fail(f"{i}: pass rule text")
    for fault in patterns(asked):
        fail(f"{i}: {fault}")
    seen = set()
    for n, q in enumerate(asked):
        where = f"{i} question {n + 1}"
        if not bilingual(q["prompt"]):
            fail(f"{where}: prompt is not English and Turkish")
        choices = [json.dumps(c, sort_keys=True, ensure_ascii=False) for c in q["choices"]]
        if len(choices) < 2 or len(set(choices)) != len(choices):
            fail(f"{where}: choices")
        for lang in ("en", "tr"):
            shown = [c[lang] if isinstance(c, dict) else c for c in q["choices"]]
            if len(set(shown)) != len(shown):
                fail(f"{where}: two choices read the same in {lang}")
        if json.dumps(q["answer"], sort_keys=True, ensure_ascii=False) not in choices:
            fail(f"{where}: answer is not among the choices")
        # A staff question may repeat its words; the note asked must differ.
        key = json.dumps([q["prompt"], q.get("verify")], sort_keys=True, ensure_ascii=False)
        if key in seen:
            fail(f"{where}: asked twice in the same lesson")
        seen.add(key)
        if "verify" in q:
            check_verify(q["verify"], q["answer"], where, fail)


def run(folder=HERE):
    faults = []
    fail = faults.append

    def load(name):
        with open(os.path.join(folder, name), encoding="utf-8") as f:
            return json.load(f)

    course = load("course.json")
    ids, tests, lessons = [], 0, 0
    for entry in course["stages"]:
        stage = load(entry["file"])
        if [x["id"] for x in stage["lessons"]] != entry["lessons"]:
            fail(f"{entry['file']}: lesson list differs from course.json")
        if [x["kind"] for x in stage["lessons"]].count("test") != 1 or stage["lessons"][-1]["kind"] != "test":
            fail(f"{entry['file']}: needs one level test, at the end")
        days = [(x["programme"]["week"], x["programme"]["session"]) for x in stage["lessons"]]
        if days != sorted(set(days)):
            fail(f"{entry['file']}: programme days repeat or go back")
        for les in stage["lessons"]:
            check_lesson(les, fail)
            ids.append(les["id"])
            tests += les["kind"] == "test"
            lessons += les["kind"] == "lesson"
    with open(os.path.join(folder, "FOUNDER-LIST.md"), encoding="utf-8") as f:
        if "NOT APPROVED" not in f.read():
            fail("FOUNDER-LIST.md is not marked NOT APPROVED")
    if len(ids) != len(set(ids)):
        fail("a lesson id is used twice")
    if [e["stage"] for e in course["stages"]] != [0, 1, 2, 3, 4]:
        fail("stages are not 0 to 4")
    if not (75 <= len(ids) <= 90 and tests == 5):
        fail(f"{lessons} lessons and {tests} tests, want about 80 with 5 tests")
    return faults, lessons, tests


def main():
    faults, lessons, tests = run()
    built = subprocess.run([sys.executable, "-c", (
        "import os,runpy,sys;g=runpy.run_path(sys.argv[1]);d=os.path.dirname(sys.argv[1]);"
        "sys.exit(any(open(os.path.join(d,n),encoding='utf-8').read()!=x for n,x in g['OUTPUT'].items()))"
    ), os.path.join(HERE, "build.py")])
    if built.returncode:
        faults.append("the JSON files are not what build.py writes: run build.py")
    for line in faults:
        print(line)
    print(f"{lessons} lessons, {tests} level tests, {len(faults)} faults")
    sys.exit(1 if faults else 0)


if __name__ == "__main__":
    main()
