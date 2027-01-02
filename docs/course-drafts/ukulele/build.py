#!/usr/bin/env python3
"""Builds stage-N.json and FOUNDER-LIST.md from stageN.py. Run from anywhere."""
import importlib.util, json, os, re, sys

HERE = os.path.dirname(os.path.abspath(__file__))
STATUS = "NOT APPROVED"
sys.dont_write_bytecode = True
IMPORTANT = ("akort ale", "kulağınla", "zorlama", "acı ", "dinlen", "yorul")
PER_STAGE, PER_WEEK = 30, 5
OPEN = {4: 67, 3: 60, 2: 64, 1: 69}  # high-G: string -> MIDI number of the open string
NAMES = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}
# Frets of strings 4,3,2,1.
SHAPES = {
    "C": "0003", "Am": "2000", "F": "2010", "G7": "0212", "G": "0232", "C7": "0001",
    "Dm": "2210", "Em": "0432", "D": "2220", "A": "2100", "A7": "0100", "E7": "1202",
    "D7": "2223", "Bb": "3211", "Gm": "0231", "Gm7": "0211", "B7": "2322", "Bm": "4222",
    "E": "4442", "Cm": "0333", "Fm": "1013", "Cmaj7": "0002", "Fmaj7": "2413",
    "Am7": "0000", "Dm7": "2213", "Em7": "0202", "Csus4": "0013", "Dsus4": "0230",
    "Asus4": "2200", "Gsus4": "0233", "F#m": "2120",
}
PASS = {
    "tuner": ("Dört telin her biri akort aletinde hedef notayı gösterir; fark en çok 10 cent olur.",
              "Each of the four strings shows its target note on a tuner, no more than 10 cents away."),
    "notes": ("Hedef tempoda notaların en az %80'i doğru nota olarak duyulur, art arda iki denemede.",
              "At the target tempo at least 80% of the notes are heard as the right note, in two tries in a row."),
    "rhythm": ("Hedef tempoda vuruşların en az %80'i zamanında duyulur, art arda iki denemede.",
               "At the target tempo at least 80% of the strokes are heard on time, in two tries in a row."),
    "chord": ("Her akorun tellerini tek tek çalınca hepsi net duyulur ve kalıbı durmadan iki kez çalarsın. Bunu sen kontrol edersin.",
              "Every string of each chord rings clearly when played one by one, and you play the pattern twice without stopping. You check this yourself."),
    "self": ("Dersteki adımları yaparsın ve sonucu kendin işaretlersin.",
             "You do the steps of the lesson and mark the result yourself."),
    "test": ("Her bölüm kendi ölçütüyle geçilir; uygulamanın ölçemediği bölümü sen işaretlersin.",
             "Each part is passed by its own rule; you mark the part the app cannot measure."),
}


def midi(name):
    m = re.fullmatch(r"([A-G])([#b]?)(\d)", name)
    if not m:
        raise ValueError("not a note: " + name)
    step, acc, octave = m.groups()
    return NAMES[step] + {"#": 1, "b": -1, "": 0}[acc] + 12 * (int(octave) + 1)


def place(name, forced=0):
    """Lowest fret, unless a string is forced; the high G string only as an open string."""
    pitch = midi(name)
    if forced:
        fret = pitch - OPEN[forced]
        if not 0 <= fret <= 12:
            raise ValueError("not on that string: " + name)
        return forced, fret
    spots = [(pitch - OPEN[s], s) for s in (3, 2, 1) if 0 <= pitch - OPEN[s] <= 12]
    if pitch == OPEN[4]:
        spots.append((0, 4))
    if not spots:
        raise ValueError("outside the instrument: " + name)
    fret, string = min(spots)
    return string, fret


def melody(text, meter=None):
    head, _, rest = text.partition(" ")
    if "/" in head:
        meter, text = meter or head, rest
    meter = meter or "4/4"
    bars = []
    for bar in text.split("|"):
        events = []
        for token in bar.split():
            note, _, dur = token.partition(":")
            dur = dur or "q"
            if note == "r":
                events.append({"rest": True, "duration": dur})
                continue
            note, _, forced = note.partition("@")
            string, fret = place(note, int(forced or 0))
            events.append({"note": note, "duration": dur, "string": string, "fret": fret})
        bars.append(events)
    return {"type": "melody", "meter": meter, "bars": bars}


def strum(chords, pattern, meter="4/4"):
    names = chords.split()
    return {"type": "strum", "meter": meter, "slot": "1/8", "pattern": pattern,
            "bars": names, "shapes": {n: SHAPES[n] for n in names}}


def pick(chords, strings, meter="4/4"):
    """One eighth per token; a token such as 41 plucks strings 4 and 1 together."""
    names = chords.split()
    return {"type": "pick", "meter": meter, "slot": "1/8", "strings": strings.split(),
            "bars": names, "shapes": {n: SHAPES[n] for n in names}}


def tune():
    return {"type": "tuning", "strings": [{"string": s, "note": n} for s, n in
            ((4, "G4"), (3, "C4"), (2, "E4"), (1, "A4"))]}


def L(title, goal, text, play, tempo, passing, minutes):
    return {"title": title, "goal": goal, "text": text, "play": play,
            "tempo": tempo, "pass": passing, "minutes": minutes}


def pair(t):
    return {"tr": t[0], "en": t[1]}


def load(stage):
    spec = importlib.util.spec_from_file_location("stage%d" % stage, os.path.join(HERE, "stage%d.py" % stage))
    module = importlib.util.module_from_spec(spec)
    for fn in (L, melody, strum, pick, tune):
        setattr(module, fn.__name__, fn)
    spec.loader.exec_module(module)
    return module.LESSONS


def lessons(stage):
    out = []
    for i, row in enumerate(load(stage)):
        test = row["pass"] == "test"
        out.append({
            "id": "uke-s%d-%02d" % (stage, i + 1), "kind": "test" if test else "lesson",
            "stage": stage, "programme": {"week": i // PER_WEEK + 1, "day": i % PER_WEEK + 1,
                                          "sessionsPerWeek": PER_WEEK},
            "title": pair(row["title"]), "goal": pair(row["goal"]), "text": pair(row["text"]),
            "play": row["play"],
            "tempo": None if row["tempo"] is None else {"start": row["tempo"][0], "target": row["tempo"][1]},
            "pass": {"type": row["pass"], "text": pair(PASS[row["pass"]])},
            "minutes": row["minutes"], "approval": STATUS,
        })
    return out


def stages():
    return sorted(int(m.group(1)) for m in (re.fullmatch(r"stage(\d)\.py", f) for f in os.listdir(HERE)) if m)


def outputs():
    files, important = {}, {}
    for stage in stages():
        rows = lessons(stage)
        files["stage-%d.json" % stage] = "[\n" + ",\n".join(
            json.dumps(r, ensure_ascii=False, separators=(",", ":")) for r in rows) + "\n]\n"
        for r in rows:
            for field in (r["goal"], r["text"]):
                if any(w in field["tr"].lower() for w in IMPORTANT):
                    important.setdefault((field["tr"], field["en"]), r["id"])
    lines = ["# Ukulele course: the important sentences", "",
             "All **NOT APPROVED**. Turkish | English. Nothing else in these drafts says what the app hears.", "",
             "## How a lesson is passed (what the app hears, measures or leaves to the learner)", ""]
    lines += ["- %s | %s" % v for v in PASS.values()]
    lines += ["", "## Tuner, self-check and safety sentences in lessons (first lesson that uses it)", ""]
    lines += ["- %s: %s | %s" % (first, tr, en) for (tr, en), first in important.items()]
    files["FOUNDER-LIST.md"] = "\n".join(lines) + "\n"
    return files


if __name__ == "__main__":
    for name, body in outputs().items():
        with open(os.path.join(HERE, name), "w", encoding="utf-8") as f:
            f.write(body)
    print("built", len(outputs()), "files")
