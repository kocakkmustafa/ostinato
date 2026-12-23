#!/usr/bin/env python3
"""O2-145: cuts the recorded notes of the judge measurement into Dart.

Source: University of Iowa Electronic Music Studios, Musical Instrument
Samples, guitar (https://theremin.music.uiowa.edu/MISguitar.html), free to use
without restrictions. The files are downloaded by hand and turned to mono:
  afconvert -f WAVE -d LEI16@44100 -c 1 <name>.stereo.aif <name>.wav
Usage: make_recordings.py <folder with the .wav files> <recordings.dart>
Each note keeps its own level; 8-bit mu-law keeps the file small. Stdlib only.
"""
import base64
import struct
import sys
from pathlib import Path

RATE, BEFORE, LENGTH = 44100, 17640, 48510  # 0.4 s before the strike, 1.1 s in all
# (name, midi, file, the strike lies in the two seconds from here)
NOTES = [
    ("E string, F#2", 42, "Guitar.mf.sulE.E2B2", 22.3),
    ("A string, B2", 47, "Guitar.mf.sulA.A2B2", 23.1),
    ("D string, F#3", 54, "Guitar.mf.sulD.D3B3", 54.5),
    ("G string, G#3", 56, "Guitar.mf.sulG.G3B3", 10.8),
]


def samples(path):
    b = path.read_bytes()
    i = b.index(b"data") + 8
    n = min(struct.unpack("<I", b[i - 4:i])[0], len(b) - i) // 2
    return struct.unpack(f"<{n}h", b[i:i + 2 * n])


def strike(x, second):
    """First 1 ms block over a tenth of the loudest one in these two seconds."""
    h = RATE // 1000
    at = int(second * RATE)
    blocks = [max(map(abs, x[at + k * h:at + k * h + h])) for k in range(2000)]
    limit = max(blocks) / 10
    return at + h * next(k for k, v in enumerate(blocks) if v >= limit)


def mu_law(v):
    sign = 0x80 if v < 0 else 0
    v = min(abs(v), 32635) + 0x84
    exponent = v.bit_length() - 8
    return ~(sign | exponent << 4 | (v >> (exponent + 3)) & 0x0F) & 0xFF


def main(folder, target):
    out = [
        "// Made by make_recordings.py; do not edit. Recorded guitar notes from the",
        "// University of Iowa Musical Instrument Samples (free to use without",
        "// restrictions): mono, 8-bit mu-law, level unchanged.",
        "",
        f"const int kRecordingRate = {RATE};",
        "",
        "/// Sample at which the string is struck.",
        f"const int kRecordingStrike = {BEFORE};",
        "",
        "const List<({String name, int midi, String muLaw})> kRecordings = [",
    ]
    for name, midi, file, second in NOTES:
        x = samples(Path(folder) / f"{file}.wav")
        at = strike(x, second) - BEFORE
        code = base64.b64encode(bytes(mu_law(v) for v in x[at:at + LENGTH])).decode()
        out += ["  (", f"    name: '{name}',", f"    midi: {midi},", "    muLaw:",
                f"        '{code}',", "  ),"]
    Path(target).write_text("\n".join(out + ["];", ""]), encoding="utf-8")


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
