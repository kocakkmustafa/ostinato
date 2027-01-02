#!/usr/bin/env python3
"""Source of the reading and theory drafts. Writes course.json, stage-N.json
and FOUNDER-LIST.md next to this file. Edit here, run it, then run check.py.

Note tokens are "<pitch>:<length>": pitch is a spelled sounding pitch
(C4 = middle C), "x" for a clapped beat, "r" for a rest. Lengths: w h q e s,
a trailing "." for dotted, "t" for one note of an eighth triplet, a trailing
"~" ties into the next note. A list inside a bar is several pitches together.
"""
import hashlib
import json
import os
import runpy

HERE = os.path.dirname(os.path.abspath(__file__))
LETTERS = "CDEFGAB"
SEMI = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}
ACC = {-2: "bb", -1: "b", 0: "", 1: "#", 2: "##"}


def midi(p):
    letter, rest = p[0], p[1:]
    alt = 0
    while rest[0] in "#b":
        alt += 1 if rest[0] == "#" else -1
        rest = rest[1:]
    return 12 * (int(rest) + 1) + SEMI[letter] + alt


def up(p, steps, semis):
    """Spelled pitch `steps` letters and `semis` semitones above p."""
    i = LETTERS.index(p[0]) + steps
    letter = LETTERS[i % 7]
    octave = int(p[-1]) + i // 7
    alt = midi(p) + semis - midi(f"{letter}{octave}")
    return f"{letter}{ACC[alt]}{octave}"


def pc(p):
    return p[:-1]


INTERVALS = {
    "m2": (1, 1), "M2": (1, 2), "m3": (2, 3), "M3": (2, 4), "P4": (3, 5),
    "A4": (3, 6), "d5": (4, 6), "P5": (4, 7), "m6": (5, 8), "M6": (5, 9),
    "m7": (6, 10), "M7": (6, 11), "P8": (7, 12),
}
CHORDS = {
    "maj": [(0, 0), (2, 4), (4, 7)],
    "min": [(0, 0), (2, 3), (4, 7)],
    "dim": [(0, 0), (2, 3), (4, 6)],
    "aug": [(0, 0), (2, 4), (4, 8)],
    "maj7": [(0, 0), (2, 4), (4, 7), (6, 11)],
    "dom7": [(0, 0), (2, 4), (4, 7), (6, 10)],
    "min7": [(0, 0), (2, 3), (4, 7), (6, 10)],
    "hdim7": [(0, 0), (2, 3), (4, 6), (6, 10)],
    "dim7": [(0, 0), (2, 3), (4, 6), (6, 9)],
}
SCALES = {
    "major": [0, 2, 4, 5, 7, 9, 11, 12],
    "natural": [0, 2, 3, 5, 7, 8, 10, 12],
    "harmonic": [0, 2, 3, 5, 7, 8, 11, 12],
    "melodic": [0, 2, 3, 5, 7, 9, 11, 12],
}


def chord(root, quality):
    return [up(root, s, n) for s, n in CHORDS[quality]]


def scale(root, kind):
    return [up(root, i, n) for i, n in enumerate(SCALES[kind])]


# ---- labels shown for coded answers -------------------------------------
LABELS = {
    "m2": ("minor second", "küçük ikili"), "M2": ("major second", "büyük ikili"),
    "m3": ("minor third", "küçük üçlü"), "M3": ("major third", "büyük üçlü"),
    "P4": ("perfect fourth", "tam dörtlü"), "A4": ("augmented fourth", "artık dörtlü"),
    "d5": ("diminished fifth", "eksik beşli"), "P5": ("perfect fifth", "tam beşli"),
    "m6": ("minor sixth", "küçük altılı"), "M6": ("major sixth", "büyük altılı"),
    "m7": ("minor seventh", "küçük yedili"), "M7": ("major seventh", "büyük yedili"),
    "P8": ("octave", "sekizli (oktav)"),
    "maj": ("major", "majör"), "min": ("minor", "minör"),
    "dim": ("diminished", "eksik"), "aug": ("augmented", "artık"),
    "maj7": ("major seventh chord", "majör yedili akor"),
    "dom7": ("dominant seventh chord", "dominant yedili akor"),
    "min7": ("minor seventh chord", "minör yedili akor"),
    "hdim7": ("half-diminished chord", "yarı eksik yedili akor"),
    "dim7": ("diminished seventh chord", "eksik yedili akor"),
}
# How a note name is shown: English letters, Turkish solfège.
NOTE_NAMES_TR = dict(zip(LETTERS, ["do", "re", "mi", "fa", "sol", "la", "si"]))


def t(en, tr):
    return {"en": en, "tr": tr}


# ---- question makers ------------------------------------------------------
def pick(answer, pool, n=4):
    """Stable choice list: the answer plus the next entries of the pool."""
    i = pool.index(answer)
    out = [pool[(i + k) % len(pool)] for k in range(n)]
    return sorted(out, key=pool.index)


def q(prompt, answer, choices, **verify):
    d = {"prompt": prompt, "answer": answer, "choices": choices}
    if verify:
        d["verify"] = verify
    return d


def names(clef, *pitches):
    out = []
    for p in pitches:
        name = pc(p)
        pool = list(LETTERS)
        if len(name) > 1:
            pool = [name, name[0], name[0] + ("b" if name[1] == "#" else "#"),
                    LETTERS[(LETTERS.index(name[0]) + 1) % 7]]
            choices = sorted(pool)
        else:
            choices = pick(name, pool)
        out.append(q(t("Which note is on the staff?", "Dizekteki nota hangisi?"),
                     name, choices, type="note", pitch=p, clef=clef))
    return out


BEATS = ["0.25", "0.5", "0.75", "1", "1.5", "2", "3", "4"]


def values(*tokens):
    size = {"w": 4, "h": 2, "q": 1, "e": 0.5, "s": 0.25}
    out = []
    for tok in tokens:
        v = size[tok[0]] * (1.5 if tok.endswith(".") else 1)
        a = f"{v:g}"
        out.append(q(t("When a quarter note is one beat, how many beats is this?",
                       "Dörtlük nota bir vuruşsa bu kaç vuruştur?"),
                     a, pick(a, BEATS), type="value", token=tok))
    return out


def intervals(*pairs, pool=None):
    pool = pool or list(INTERVALS)
    out = []
    for low, code in pairs:
        s, n = INTERVALS[code]
        out.append(q(t("Which interval is this?", "Bu hangi aralık?"), code,
                     pick(code, pool, min(4, len(pool))),
                     type="interval", notes=[low, up(low, s, n)]))
    return out


def steps(*pairs):
    half, whole = t("half step", "yarım ses"), t("whole step", "tam ses")
    return [{"prompt": t("Half step or whole step?", "Yarım ses mi, tam ses mi?"),
             "answer": half if midi(high) - midi(low) == 1 else whole,
             "choices": [half, whole], "verify": {"type": "step", "notes": [low, high]}}
            for low, high in pairs]


def numbers(*pairs):
    out = []
    for low, high in pairs:
        n = LETTERS.index(high[0]) + 7 * int(high[-1]) - LETTERS.index(low[0]) - 7 * int(low[-1]) + 1
        pool = ["1", "2", "3", "4", "5", "6", "7", "8"]
        out.append(q(t("Count the letter names: what is the interval number?",
                       "Nota adlarını sayın: aralığın sayısı kaç?"),
                     str(n), pick(str(n), pool), type="number", notes=[low, high]))
    return out


def chords(*pairs, pool=None):
    pool = pool or ["maj", "min", "dim", "aug"]
    return [q(t("What kind of chord is this?", "Bu ne tür bir akor?"), quality,
              pick(quality, pool, min(4, len(pool))),
              type="chord", notes=chord(root, quality))
            for root, quality in pairs]


ORDINAL = {2: ("2nd", "2."), 3: ("3rd", "3."), 4: ("4th", "4."),
           5: ("5th", "5."), 6: ("6th", "6."), 7: ("7th", "7.")}
KIND = {"major": ("major", "majör"), "natural": ("natural minor", "doğal minör"),
        "harmonic": ("harmonic minor", "armonik minör"),
        "melodic": ("melodic minor (going up)", "melodik minör (çıkıcı)")}


def keyname(root, kind):
    n = pc(root)
    return (f"{n} {KIND[kind][0]}",
            f"{NOTE_NAMES_TR[n[0]].capitalize()}{n[1:].replace('#', ' diyez').replace('b', ' bemol')} {KIND[kind][1]}")


def degrees(root, kind, *ds):
    out = []
    notes = scale(root, kind)
    en, tr = keyname(root, kind)
    for d in ds:
        a = pc(notes[d - 1])
        pool = [pc(x) for x in notes[:7]]
        out.append(q(t(f"{en}: which is the {ORDINAL[d][0]} note?",
                       f"{tr} dizisinin {ORDINAL[d][1]} sesi hangisi?"),
                     a, pick(a, pool), type="degree", root=root, scale=kind, degree=d))
    return out


SIGS = ["0", "1#", "2#", "3#", "4#", "1b", "2b", "3b", "4b"]
SIG_OF = {("C", "major"): "0", ("G", "major"): "1#", ("D", "major"): "2#",
          ("A", "major"): "3#", ("E", "major"): "4#", ("F", "major"): "1b",
          ("Bb", "major"): "2b", ("Eb", "major"): "3b", ("Ab", "major"): "4b",
          ("A", "natural"): "0", ("E", "natural"): "1#", ("B", "natural"): "2#",
          ("F#", "natural"): "3#", ("C#", "natural"): "4#", ("D", "natural"): "1b",
          ("G", "natural"): "2b", ("C", "natural"): "3b", ("F", "natural"): "4b"}


def sigs(*keys):
    out = []
    for name, kind in keys:
        a = SIG_OF[(name, kind)]
        en, tr = keyname(name + "4", kind)
        out.append(q(t(f"How many sharps or flats does {en} have?",
                       f"{tr} donanımında kaç diyez ya da bemol var?"),
                     a, pick(a, SIGS), type="keysig", tonic=name, mode=kind))
    return out


def ask(en, tr, answer, *wrong):
    """A concept question. answer and wrong are (en, tr) pairs."""
    opts = [t(*answer)] + [t(*w) for w in wrong]
    k = sum(map(ord, en)) % len(opts)
    opts = opts[k:] + opts[:k]
    return {"prompt": t(en, tr), "answer": t(*answer), "choices": opts}


def play(clef, time, *bars, pickup=False, keys=None, marks=None):
    d = {"clef": clef, "time": time, "bars": [b.split() if isinstance(b, str) else b for b in bars]}
    if pickup:
        d["pickup"] = True
    if keys:  # key signature of each bar
        d["keys"] = keys.split() if " " in keys else [keys] * len(d["bars"])
    if marks:  # written signs: [bar number, sign]
        d["marks"] = [[int(n), s] for n, s in (m.split(":", 1) for m in marks.split("; "))]
    return d


def line(notes, length="q", per=4):
    """Bars from a list of pitches, padding the last bar with rests."""
    toks = [f"{p}:{length}" for p in notes]
    while len(toks) % per:
        toks.append(f"r:{length}")
    return [toks[i:i + per] for i in range(0, len(toks), per)]


def stacked(*pairs):
    """One whole-note chord per bar."""
    return [[[f"{p}:w" for p in chord(r, k)]] for r, k in pairs]


STAGES = []


def stage(num, en, tr):
    STAGES.append({"stage": num, "title": t(en, tr), "lessons": []})


def lesson(title, goal, text, played, bpm, questions):
    STAGES[-1]["lessons"].append(dict(title=t(*title), goal=t(*goal), text=t(*text),
                                      play=played, tempo=bpm, questions=questions))


exec(open(os.path.join(HERE, "lessons.py"), encoding="utf-8").read())

PER_WEEK = 4
# Share of screen questions needed, as the app has it (check.py compares):
# 80 % at levels 1 and 2 (the set-up stage too), 85 % at levels 3 and 4.
SHARE = {0: 80, 1: 80, 2: 80, 3: 85, 4: 85}

# Level test questions as (lesson, question), so that each stage's topics are asked.
TESTS = {
    1: [(1, 2), (3, 1), (4, 1), (5, 3), (6, 2), (7, 1), (8, 1), (10, 1), (13, 1), (15, 1), (16, 4), (17, 1)],
    2: [(1, 1), (3, 2), (5, 2), (8, 2), (9, 1), (11, 1), (12, 1), (13, 1), (15, 1), (16, 5), (17, 3), (18, 1)],
    3: [(2, 1), (4, 2), (5, 1), (6, 4), (8, 1), (11, 1), (13, 1), (14, 1), (15, 2), (16, 1), (17, 1), (18, 3)],
    4: [(1, 1), (3, 1), (4, 1), (6, 1), (7, 1), (8, 2), (10, 6), (11, 2), (12, 1), (13, 5), (14, 2), (17, 2)],
}


def mixed(seed, question):
    """The question with its choices in an order that depends on its place only."""
    def key(choice):
        return hashlib.sha256((seed + json.dumps(choice, sort_keys=True)).encode()).hexdigest()
    return {**question, "choices": sorted(question["choices"], key=key)}


PATTERNS = runpy.run_path(os.path.join(HERE, "check.py"))["patterns"]


def finish():
    index = []
    for s in STAGES:
        taught = s["lessons"]
        pool, seen = [], set()
        for les in taught:
            for qq in les["questions"]:
                key = json.dumps([qq["prompt"], qq.get("verify")], sort_keys=True)
                if key not in seen:
                    seen.add(key)
                    pool.append(qq)
        picks = TESTS.get(s["stage"])
        test_q = ([taught[n - 1]["questions"][k - 1] for n, k in picks] if picks
                  else [pool[i * len(pool) // 12] for i in range(12)])
        taught.append({
            "title": t(f"Stage {s['stage']} level test", f"{s['stage']}. aşama seviye testi"),
            "goal": t("Show that you can read what this stage taught.",
                      "Bu aşamada öğrendiklerinizi okuyabildiğinizi gösterin."),
            "text": t("Twelve questions from this stage. Take your time.",
                      "Bu aşamadan on iki soru. Acele etmeyin."),
            "play": taught[-1]["play"], "tempo": taught[-1]["tempo"],
            "questions": test_q,
        })
        out = []
        for i, les in enumerate(taught):
            test = i == len(taught) - 1
            of = len(les["questions"])
            need = -(-of * SHARE[s["stage"]] // 100)  # rounded up, as the app does
            rid = f"rt-s{s['stage']}-" + ("test" if test else f"{i + 1:02d}")
            # the first mix in which the answer buttons show no pattern
            for salt in range(100):
                mix = [mixed(f"{rid}-{n}-{salt}", qq) for n, qq in enumerate(les["questions"])]
                if not PATTERNS(mix):
                    break
            les["questions"] = mix
            rec = {
                "id": rid,
                "kind": "test" if test else "lesson",
                "stage": s["stage"],
                "status": "NOT APPROVED",
                "programme": {"week": i // PER_WEEK + 1, "session": i % PER_WEEK + 1,
                              "minutes": 15 if test else 10 + 2 * min(s["stage"], 3)},
                **les,
                "pass": {"correct": need, "of": of,
                         "rule": t(f"{need} of {of} answers correct.",
                                   f"{of} sorudan {need} doğru yanıt.")},
            }
            out.append(rec)
        s["lessons"] = out
        index.append({"stage": s["stage"], "title": s["title"], "file": f"stage-{s['stage']}.json",
                      "lessons": [r["id"] for r in out]})
        dump(f"stage-{s['stage']}.json", s)
    course = {"course": "reading-theory", "status": "NOT APPROVED",
              "programme": {"sessionsPerWeek": PER_WEEK, "minutes": [10, 20]},
              "range": {"low": "E2", "high": "C6"},
              "pitchSpelling": "sounding pitch as spelled; the key signature decides what is printed",
              "labels": {k: t(*v) for k, v in LABELS.items()},
              "noteNamesTr": NOTE_NAMES_TR,
              "stages": index}
    dump("course.json", course)
    founder = [course_title := t("Music reading and theory", "Nota okuma ve müzik teorisi")]
    founder += [s["title"] for s in STAGES]
    for s in STAGES:
        test = s["lessons"][-1]
        founder += [test["title"], test["text"]]
    founder += [les["pass"]["rule"] for s in STAGES for les in s["lessons"]]
    founder += [les["text"] for s in STAGES for les in s["lessons"] if "not covered" in les["text"]["en"]]
    seen, lines = [], ["# Important sentences of the reading and theory course", "",
                       "Every line is **NOT APPROVED**. Nothing here says that the app hears or measures",
                       "anything: the course is answered on the screen only.", "", "| Türkçe | English |", "|---|---|"]
    for x in founder:
        if x not in seen:
            seen.append(x)
            lines.append(f"| {x['tr']} | {x['en']} |")
    write("FOUNDER-LIST.md", "\n".join(lines) + "\n")


OUTPUT = {}


def write(name, text):
    OUTPUT[name] = text


def dump(name, data):
    write(name, json.dumps(data, ensure_ascii=False, indent=1) + "\n")


finish()

if __name__ == "__main__":
    for name, text in OUTPUT.items():
        with open(os.path.join(HERE, name), "w", encoding="utf-8") as f:
            f.write(text)
    print(len(OUTPUT), "files written")
