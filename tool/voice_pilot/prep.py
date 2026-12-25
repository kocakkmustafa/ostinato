"""prep.py <vocadito.zip> <out dir>: 44.1 kHz mono f32 files and tracks.json. Run with python3 -I."""
import array
import csv
import hashlib
import io
import json
import re
import sys
import wave
import zipfile
from pathlib import Path

SHA_FILE = 'vocadito.sha256'
src, out = Path(sys.argv[1]), Path(sys.argv[2])
out.mkdir(parents=True, exist_ok=True)
sha = hashlib.sha256(src.read_bytes()).hexdigest()
(out / SHA_FILE).write_text(sha + '\n')
z = zipfile.ZipFile(src)
names = [n for n in z.namelist() if not n.startswith('__MACOSX')]
meta = {r['track_id']: r for r in csv.DictReader(io.StringIO(z.read('vocadito_metadata.csv').decode()))}


def rows(name):
    return [[float(v) for v in r[:3]] for r in csv.reader(io.StringIO(z.read(name).decode())) if r]


tracks = []
for name in sorted(n for n in names if n.lower().endswith('.wav')):
    tid = re.search(r'vocadito_(\d+)\.wav$', name)[1]
    with wave.open(io.BytesIO(z.read(name))) as w:
        ch, width, rate, n = w.getnchannels(), w.getsampwidth(), w.getframerate(), w.getnframes()
        raw = w.readframes(n)
    if width == 2:
        a = array.array('h', raw)
        x = [v / 32768 for v in a]
    elif width == 3:
        x = [int.from_bytes(raw[i:i + 3], 'little', signed=True) / 8388608 for i in range(0, len(raw), 3)]
    else:
        sys.exit(f'{name}: {width * 8} bit is not handled')
    if ch > 1:
        x = [sum(x[i:i + ch]) / ch for i in range(0, len(x), ch)]
    if rate not in (44100, 48000):
        sys.exit(f'{name}: {rate} Hz')
    array.array('f', x).tofile(open(out / f'{tid}.f32', 'wb'))
    f0 = rows(f'Annotations/F0/vocadito_{tid}_f0.csv')
    notes = rows(f'Annotations/Notes/vocadito_{tid}_notesA1.csv')
    tracks.append({'id': tid, 'singer': meta[tid]['singer_id'], 'rate': rate, 'seconds': len(x) / rate,
                   'f0': [[r[0], r[1]] for r in f0], 'notes': notes})
(out / 'tracks.json').write_text(json.dumps(tracks))
print(len(tracks), 'tracks', len({t['singer'] for t in tracks}), 'singers', sum(len(t['notes']) for t in tracks), 'notes', sha[:16])
