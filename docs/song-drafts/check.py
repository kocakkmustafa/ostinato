#!/usr/bin/env python3
"""Checks the song drafts. Run from the repository root:

    python3 docs/song-drafts/check.py              # check the drafts
    python3 docs/song-drafts/check.py --self-test  # prove the check can fail
"""
import copy
import json
import re
import sys
from fractions import Fraction
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent.parent
COURSES = ["guitar", "piano", "voice", "ukulele", "bass", "violin", "flute", "rhythm"]
LEVELS = [1, 2, 3, 4]
METERS = {"2/4": Fraction(2), "3/4": Fraction(3), "4/4": Fraction(4), "6/8": Fraction(3)}
DUR = {"w": Fraction(4), "h": Fraction(2), "q": Fraction(1), "e": Fraction(1, 2), "s": Fraction(1, 4)}
STEPS = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}
SHARP = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]
FLAT = ["C", "Db", "D", "Eb", "E", "F", "Gb", "G", "Ab", "A", "Bb", "B"]
# Lowest and highest pitch per course, levels 1 to 4 (MIDI numbers, middle C = 60).
RANGES = {
    "guitar": ("E2", "G5"), "piano": ("C2", "C6"), "voice": ("G3", "E5"),
    "ukulele": ("C4", "A5"), "bass": ("E1", "G3"), "violin": ("G3", "D6"),
    "flute": ("D4", "A5"),
}
PROOF_FIELDS = ["composer", "composerDied", "date", "whyFree", "arrangement", "sources"]
NOT_APPROVED = "NOT APPROVED"


def midi(name):
    m = re.fullmatch(r"([A-G])([#b♯♭]?)(\d)", name)
    if not m:
        raise ValueError(f"not a pitch: {name}")
    acc = {"": 0, "#": 1, "♯": 1, "b": -1, "♭": -1}[m.group(2)]
    return 12 * (int(m.group(3)) + 1) + STEPS[m.group(1)] + acc


def name_of(number, flat=False):
    return (FLAT if flat else SHARP)[number % 12] + str(number // 12 - 1)


def length(text):
    total = Fraction(0)
    for part in text.split("~"):
        m = re.fullmatch(r"([whqes])(\.?)", part)
        if not m:
            raise ValueError(f"not a duration: {text}")
        total += DUR[m.group(1)] * (Fraction(3, 2) if m.group(2) else 1)
    return total


def parse_token(token):
    """(pitch name, 'x' or None for a rest; length in quarter notes)."""
    rest = re.fullmatch(r"([whqes]\.?)r", token)
    if rest:
        return None, length(rest.group(1))
    pitch, _, dur = token.partition(":")
    if pitch != "x":
        midi(pitch)
    return pitch, length(dur or "q")


def bars_of(notes):
    return [bar.split() for bar in notes.split("|")]


def derive(spec, root=ROOT):
    """Rebuild the notes of a public domain draft from the lesson file it names."""
    lesson = root / "content" / "v1" / spec["lesson"][:3] / (spec["lesson"] + ".json")
    text = json.loads(lesson.read_text(encoding="utf-8"))["practice"]["sequence"]
    text = re.sub(r"^\d/\d:\s*", "", text)
    bars = [bar for bar in text.split("|")]
    first, last = spec.get("bars", [1, len(bars)])
    out = []
    for bar in bars[first - 1:last]:
        tokens = []
        if spec["from"] == "degrees":
            # In degree lines "-" only separates notes of one beat each.
            raw = bar.replace("-", " ").split()
        else:
            raw = bar.split()
        for token in raw:
            if re.fullmatch(r"[whqes]\.?r", token):
                tokens.append(token)
                continue
            head, _, dur = token.partition(":")
            dur = dur or "q"
            if spec["from"] == "degrees":
                m = re.fullmatch(r"([b#]?)([1-7])([',]?)", head)
                if not m:
                    raise ValueError(f"{spec['lesson']}: not a degree: {head}")
                flat = m.group(1) == "b" or spec["tonic"].startswith("F")
                number = midi(spec["tonic"]) + [0, 2, 4, 5, 7, 9, 11][int(m.group(2)) - 1]
                number += {"b": -1, "#": 1, "": 0}[m.group(1)]
                number += {"'": 12, ",": -12, "": 0}[m.group(3)]
            else:
                flat = "b" in head[1:] or "♭" in head
                number = midi(head) + spec.get("semitones", 0)
            pitch = "x" if spec.get("rhythmOnly") else name_of(number, flat)
            tokens.append(f"{pitch}:{dur}")
        out.append(" ".join(tokens))
    if "ending" in spec:
        # Our own closing bar, where the lesson line runs on into the next part.
        out[-1] = spec["ending"]
    return " | ".join(out)


def shape(notes, size=9):
    """Runs of (interval, length): used to catch an own piece that repeats another."""
    seq, previous = [], None
    for bar in bars_of(notes):
        for token in bar:
            pitch, dur = parse_token(token)
            if pitch is None:
                continue
            number = None if pitch == "x" else midi(pitch)
            seq.append((0 if number is None or previous is None else number - previous, dur))
            previous = number
    return {tuple(seq[i:i + size]) for i in range(len(seq) - size + 1)}


def check_piece(piece, course, sources, errors, root=ROOT):
    pid = piece.get("id", "?")

    def bad(text):
        errors.append(f"{pid}: {text}")

    for field in ["id", "course", "level", "kind", "title", "titleStatus", "meter", "tempo", "notes", "proof"]:
        if not piece.get(field):
            bad(f"missing {field}")
            return
    if piece["course"] != course or not pid.startswith(course + "-"):
        bad("course and id do not match the file")
    if piece["level"] not in LEVELS:
        bad("level must be 1 to 4")
        return
    if piece["kind"] not in ("own", "public-domain"):
        bad("kind must be own or public-domain")
    if piece["titleStatus"] != NOT_APPROVED:
        bad("a title stays NOT APPROVED in a draft")
    proof = piece["proof"]
    for field in PROOF_FIELDS:
        if field not in proof or proof[field] in ("", None):
            bad(f"proof field missing: {field}")
    for ref in proof.get("sources", []):
        if ref not in sources:
            bad(f"unknown source {ref}")
    if piece["kind"] == "public-domain":
        if not proof.get("sources"):
            bad("public domain without a source")
        died = proof.get("composerDied")
        # The strictest term the project counts with: life plus 100 years.
        if died != "unknown" and not (isinstance(died, int) and died <= 1926):
            bad("composer death year does not prove the piece free")
        if died == "unknown":
            printed = proof.get("firstPrint")
            if not (isinstance(printed, int) and printed <= 1926):
                bad("unknown composer needs the year of an old print")
        cited = [sources[r] for r in proof.get("sources", []) if r in sources]
        title, composer = piece["title"], proof.get("composer")
        for source in cited:
            if title not in source.get("about", []) and composer not in source.get("about", []):
                bad(f"source is about something else: {source.get('name')}")
        if not any(s.get("shows") == "notes" and title in s.get("about", []) for s in cited):
            bad("no source for the notes of this work")
        if died != "unknown" and not any(s.get("shows") == "dates" and composer in s.get("about", []) for s in cited):
            bad("no source for the years of this composer")
        if "derivedFrom" not in piece:
            bad("public domain notes must name the lesson they come from")
        else:
            try:
                if derive(piece["derivedFrom"], root) != piece["notes"]:
                    bad("notes differ from what the named lesson gives")
            except (OSError, KeyError, ValueError) as err:
                bad(f"cannot rebuild from the lesson: {err}")
    lines = [piece["notes"]] + ([piece["lowerLine"]] if "lowerLine" in piece else [])
    if piece["meter"] not in METERS:
        bad("unknown meter")
        return
    for line in lines:
        bars = bars_of(line)
        for number, bar in enumerate(bars, 1):
            try:
                parsed = [parse_token(t) for t in bar]
            except ValueError as err:
                bad(f"bar {number}: {err}")
                continue
            total = sum((d for _, d in parsed), Fraction(0))
            want = METERS[piece["meter"]]
            if total != want and not (number == 1 and piece.get("pickup") and 0 < total < want):
                bad(f"bar {number} holds {total} quarters, not {want}")
            for pitch, _ in parsed:
                if pitch is None:
                    continue
                if course == "rhythm":
                    if pitch != "x":
                        bad(f"bar {number}: a rhythm line has no pitches")
                elif pitch == "x":
                    bad(f"bar {number}: pitch missing")
                else:
                    low, high = RANGES[course]
                    if not midi(low) <= midi(pitch) <= midi(high):
                        bad(f"bar {number}: {pitch} outside {low} to {high}")
        if "lowerLine" in piece and len(bars) != len(bars_of(piece["notes"])):
            bad("the two lines differ in length")


def check(pieces_by_course, sources, titles_list, root=ROOT):
    errors, seen_ids, titles = [], set(), {}
    for sid, source in sources.items():
        for field in ["name", "link", "licence", "read", "shows", "about"]:
            if not source.get(field):
                errors.append(f"source {sid}: missing {field}")
    for course in COURSES:
        pieces = pieces_by_course.get(course, [])
        for level in LEVELS:
            if not [p for p in pieces if p.get("level") == level and p.get("kind") == "own"]:
                errors.append(f"{course} level {level}: no own piece")
        for piece in pieces:
            check_piece(piece, course, sources, errors, root)
            pid = piece.get("id")
            if pid in seen_ids:
                errors.append(f"{pid}: id used twice")
            seen_ids.add(pid)
            title = piece.get("title")
            if piece.get("kind") == "own" and title in titles:
                errors.append(f"{pid}: title also used by {titles[title]}")
            titles[title] = pid
            if f"| `{pid}` | {title} |" not in titles_list:
                errors.append(f"{pid}: title not in sentences-not-approved.md")
    if not errors:
        everything = [p for c in COURSES for p in pieces_by_course.get(c, [])]
        shapes = [(p, shape(p["notes"])) for p in everything]
        for i, (first, a) in enumerate(shapes):
            for second, b in shapes[i + 1:]:
                if "own" in (first["kind"], second["kind"]) and (first["course"] == "rhythm") == (second["course"] == "rhythm"):
                    if first["course"] != "rhythm" and a & b:
                        errors.append(f"{first['id']} and {second['id']}: nine notes in a row are the same")
                    if first["course"] == "rhythm" and first["notes"] == second["notes"]:
                        errors.append(f"{first['id']} and {second['id']}: same rhythm")
    return errors


def check_lists(pieces_by_course, founder, reading):
    errors = []
    for course in COURSES:
        for piece in pieces_by_course.get(course, []):
            if piece["kind"] == "own" and piece["title"] not in founder:
                errors.append(f"{piece['id']}: title not in FOUNDER-LIST.md")
            if f"| `{piece['id']}` |" not in reading:
                errors.append(f"{piece['id']}: no reading recorded in READING.md")
    if NOT_APPROVED not in founder:
        errors.append("FOUNDER-LIST.md is not marked NOT APPROVED")
    return errors


def load(here=HERE):
    pieces = {}
    for course in COURSES:
        path = here / "pieces" / f"{course}.json"
        pieces[course] = json.loads(path.read_text(encoding="utf-8")) if path.exists() else []
    sources = json.loads((here / "sources.json").read_text(encoding="utf-8"))
    titles = (here / "sentences-not-approved.md").read_text(encoding="utf-8")
    return pieces, sources, titles


def self_test():
    pieces, sources, titles = load()
    assert check(pieces, sources, titles) == [], "the drafts must be clean before the self-test"
    own = next(i for i, p in enumerate(pieces["guitar"]) if p["kind"] == "own")
    old = next(i for i, p in enumerate(pieces["guitar"]) if p["kind"] == "public-domain")
    ode = next(i for i, p in enumerate(pieces["guitar"]) if p["title"] == "Ode to Joy, theme")
    faults = {
        "proof field missing": lambda p: p["guitar"][own]["proof"].pop("whyFree"),
        "public domain without a source": lambda p: p["guitar"][old]["proof"].update(sources=[]),
        "does not prove the piece free": lambda p: p["guitar"][old]["proof"].update(composerDied=1950),
        "differ from what the named lesson gives": lambda p: p["guitar"][old].update(notes=p["guitar"][own]["notes"]),
        "quarters, not": lambda p: p["guitar"][own].update(notes=p["guitar"][own]["notes"] + " | C4:q"),
        "outside": lambda p: p["guitar"][own].update(notes="C7:w"),
        "stays NOT APPROVED": lambda p: p["guitar"][own].update(titleStatus="APPROVED"),
        "no own piece": lambda p: p.update(bass=[x for x in p["bass"] if x["level"] != 2]),
        "about something else": lambda p: p["guitar"][ode]["proof"].update(sources=["horn-ode", "y-brahms"]),
        "no source for the years": lambda p: p["guitar"][ode]["proof"].update(sources=["horn-ode"]),
        "no source for the notes": lambda p: p["guitar"][ode]["proof"].update(sources=["y-beethoven"]),
        "unknown source": lambda p: p["guitar"][old]["proof"].update(sources=["nowhere"]),
    }
    for expected, break_it in faults.items():
        broken = copy.deepcopy(pieces)
        break_it(broken)
        found = check(broken, sources, titles)
        assert any(expected in e for e in found), f"fault not caught: {expected}: {found[:3]}"
    print(f"self-test ok: {len(faults)} planted faults caught")


def main():
    if "--self-test" in sys.argv:
        self_test()
        return 0
    pieces, sources, titles = load()
    errors = check(pieces, sources, titles)
    errors += check_lists(pieces, (HERE / "FOUNDER-LIST.md").read_text(encoding="utf-8"), (HERE / "READING.md").read_text(encoding="utf-8"))
    for error in errors:
        print(error)
    everything = [p for c in COURSES for p in pieces[c]]
    old = sum(p["kind"] == "public-domain" for p in everything)
    print(f"{len(everything)} pieces ({old} public domain, {len(everything) - old} own), {len(errors)} faults")
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main())
