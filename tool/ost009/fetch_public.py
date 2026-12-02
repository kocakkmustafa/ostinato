#!/usr/bin/env python3
"""OST-009 — lisansı uygun KAMU verisini seçici indirir ve manifest üretir.

Kurallar (görev emri): indirilen veri DEPO DIŞINDA, kendi boş dizininde durur
(`--out`); betik oradan koşulmaz, yol argümanla verilir. Toplam indirme ≤ 1 GB,
0 USD. Lisans her koşuda kaynağından okunur ve anlık görüntü yazılır.

  GuitarSet 1.1.0  — Zenodo 3371780, CC BY 4.0 (Zenodo API `metadata.license.id`).
  OpenSLR 28 (RIRs & Noises) — Apache-2.0 (openslr.org/28 sayfası).

ATIF (CC BY 4.0): Xi, Q., Bittner, R., Pauwels, J., Ye, X., Bello, J.P.
"GuitarSet: A Dataset for Guitar Transcription", ISMIR 2018.
OpenSLR 28: Ko, T., Peddinti, V., Povey, D., Seltzer, M., Khudanpur, S.,
"A study on data augmentation of reverberant speech for robust speech
recognition", ICASSP 2017 (Apache-2.0).

`HttpRangeFile` mevcut `tool/fetch_guitarset_fixtures.py`tan İÇE AKTARILIR
(kopyalanmaz, değiştirilmez). Kullanım:

  PYTHONDONTWRITEBYTECODE=1 python3 tool/ost009/fetch_public.py <komut> ...
    licenses      --out <dizin>                       lisans anlık görüntüleri
    plan          --out <dizin> [--per-player 10]     GuitarSet seçimi (ağ: dizin okuma)
    fetch         --out <dizin> --selection <json> --k6-evidence <json>
    manifest      --data <dizin> --out <dizin>        manifest-guitarset-{urun,k6}.json
    openslr       --out <dizin>                       6 telefon RIR'ı (OpenSLR 28, Apache-2.0)
"""

import argparse
import datetime
import hashlib
import json
import os
import sys
import urllib.request
import wave
import zipfile

sys.dont_write_bytecode = True  # depoya __pycache__ yazma
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
from fetch_guitarset_fixtures import (  # noqa: E402  mevcut HTTP Range ZIP okuyucu
    ANNOTATION_ZIP_URL,
    AUDIO_ZIP_URL,
    HttpRangeFile,
)

ZENODO_API = "https://zenodo.org/api/records/3371780"
OPENSLR_PAGE = "https://www.openslr.org/28/"
MAX_BYTES = 1_000_000_000
K6_TRACKS = ("BN1-129-Eb", "SS3-98-C")
K6_PLAYERS = ("00", "01", "02", "03")
ATTRIBUTION = (
    "Xi, Bittner, Pauwels, Ye, Bello: GuitarSet: A Dataset for Guitar "
    "Transcription, ISMIR 2018 (CC BY 4.0)"
)


def today():
    return datetime.date.today().isoformat()


def http_get(url, timeout=60):
    with urllib.request.urlopen(urllib.request.Request(url), timeout=timeout) as r:
        return r.read()


def sha256(data):
    return hashlib.sha256(data).hexdigest()


def write_json(path, value):
    with open(path, "w", encoding="utf-8") as f:
        json.dump(value, f, indent=2, ensure_ascii=False)
        f.write("\n")


def cmd_licenses(args):
    os.makedirs(args.out, exist_ok=True)
    api = http_get(ZENODO_API)
    p = os.path.join(args.out, f"zenodo-3371780.api.{today()}.json")
    with open(p, "wb") as f:
        f.write(api)
    license_id = json.loads(api)["metadata"]["license"]["id"]
    if license_id != "cc-by-4.0":
        sys.exit(f"GuitarSet lisansı beklenen değil: {license_id}")
    page = http_get(OPENSLR_PAGE)
    q = os.path.join(args.out, f"openslr-28.index.{today()}.html")
    with open(q, "wb") as f:
        f.write(page)
    if b"Apache 2.0" not in page:
        sys.exit("OpenSLR 28 sayfasında 'Apache 2.0' bulunamadı")
    print(f"GuitarSet: {license_id} ({p})")
    print(f"OpenSLR 28: Apache 2.0 ({q})")


def solo_audio_entries(zf):
    return sorted(n for n in zf.namelist() if n.endswith("_solo_mic.wav"))


def cmd_plan(args):
    """Çalgıcı başına eşit aralıklı `per-player` solo + K6 kayıtları."""
    os.makedirs(args.out, exist_ok=True)
    audio = zipfile.ZipFile(HttpRangeFile(AUDIO_ZIP_URL))
    ann = zipfile.ZipFile(HttpRangeFile(ANNOTATION_ZIP_URL))
    entries = solo_audio_entries(audio)
    by_player = {}
    for n in entries:
        by_player.setdefault(n[:2], []).append(n)
    chosen = set()
    k = args.per_player
    for player, names in sorted(by_player.items()):
        for i in range(k):
            chosen.add(names[round(i * (len(names) - 1) / (k - 1))])
    for player in K6_PLAYERS:
        for track in K6_TRACKS:
            name = f"{player}_{track}_solo_mic.wav"
            if name not in entries:
                sys.exit(f"K6 kaydı kaynakta yok: {name}")
            chosen.add(name)
    items = []
    total = 0
    for n in sorted(chosen):
        jams = n.replace("_mic.wav", ".jams")
        if jams not in ann.namelist():
            sys.exit(f"JAMS yok: {jams}")
        wi, ji = audio.getinfo(n), ann.getinfo(jams)
        items.append(
            {
                "player": n[:2],
                "audio_entry": n,
                "audio_bytes": wi.file_size,
                "annotation_entry": jams,
                "annotation_bytes": ji.file_size,
            }
        )
        total += wi.file_size + ji.file_size
    players = sorted({i["player"] for i in items})
    write_json(
        os.path.join(args.out, "selection.json"),
        {
            "date": today(),
            "per_player": k,
            "players": players,
            "count": len(items),
            "uncompressed_bytes": total,
            "items": items,
        },
    )
    print(f"seçim: {len(items)} kayıt, {len(players)} çalgıcı, {total/1e6:.1f} MB")
    if total > MAX_BYTES:
        sys.exit("seçim 1 GB sınırını aşıyor")


def cmd_fetch(args):
    os.makedirs(args.out, exist_ok=True)
    if os.listdir(args.out) and not os.path.exists(
        os.path.join(args.out, "receipt.json")
    ):
        sys.exit(f"--out boş dizin olmalı: {args.out}")
    sel = json.load(open(args.selection, encoding="utf-8"))
    evidence = json.load(open(args.k6_evidence, encoding="utf-8"))
    pinned = {i["entry"]: i["sha256"] for i in evidence["source"]["inputFiles"]}
    audio_f = HttpRangeFile(AUDIO_ZIP_URL)
    ann_f = HttpRangeFile(ANNOTATION_ZIP_URL)
    audio, ann = zipfile.ZipFile(audio_f), zipfile.ZipFile(ann_f)
    receipt = {
        "date": today(),
        "sources": [AUDIO_ZIP_URL, ANNOTATION_ZIP_URL],
        "license": "CC-BY-4.0",
        "cost_usd": 0,
        "files": [],
    }
    mismatches = []
    for it in sel["items"]:
        for zf, entry in ((audio, it["audio_entry"]), (ann, it["annotation_entry"])):
            # ZIP girdi adı yalnız düz dosya adı olabilir (yol kaçışı yok).
            if entry != os.path.basename(entry) or entry in ("", ".", ".."):
                sys.exit(f"geçersiz ZIP girdi adı: {entry!r}")
            dest = os.path.join(args.out, entry)
            if os.path.exists(dest):
                data = open(dest, "rb").read()
            else:
                data = zf.read(entry)
                with open(dest, "wb") as f:
                    f.write(data)
            digest = sha256(data)
            row = {"entry": entry, "bytes": len(data), "sha256": digest}
            if entry in pinned:
                row["k6_pinned_sha256"] = pinned[entry]
                row["k6_pin_match"] = pinned[entry] == digest
                if not row["k6_pin_match"]:
                    mismatches.append(entry)
            receipt["files"].append(row)
    receipt["network_bytes"] = audio_f.fetched_bytes + ann_f.fetched_bytes
    receipt["file_bytes"] = sum(r["bytes"] for r in receipt["files"])
    write_json(os.path.join(args.out, "receipt.json"), receipt)
    print(
        f"indirildi: {len(receipt['files'])} dosya, ağ {receipt['network_bytes']/1e6:.1f} MB, "
        f"dosya {receipt['file_bytes']/1e6:.1f} MB; K6 SHA uyuşmazlığı: {len(mismatches)}"
    )
    if receipt["network_bytes"] > MAX_BYTES:
        sys.exit("indirme 1 GB sınırını aştı")
    if mismatches:
        print("K6 pinlenmiş SHA ile UYUŞMAYAN:", *mismatches, sep="\n  ")
        sys.exit(1)  # sessiz geçiş yok: pin farkı = çıkış ≠ 0


OPENSLR_ZIP = "https://www.openslr.org/resources/28/rirs_noises.zip"
OPENSLR_DIR = "RIRS_NOISES/real_rirs_isotropic_noises/"
# Telefonla ölçülmüş gerçek oda yanıtları (AIR veri tabanı, el tutuşu "hhp"):
# 3 ortam × 2 oda. O1 sessiz oda, O2 olağan ev, O3 gürültülü/yankılı.
OPENSLR_ROOMS = ("office", "meeting", "kitchen", "lecture", "corridor", "bathroom")


def cmd_openslr(args):
    """6 telefon RIR'ı + README'yi indirir (toplam < 3 MB)."""
    os.makedirs(args.out, exist_ok=True)
    f = HttpRangeFile(OPENSLR_ZIP)
    z = zipfile.ZipFile(f)
    wanted = [f"{OPENSLR_DIR}air_type1_air_phone_{r}_hhp.wav" for r in OPENSLR_ROOMS]
    wanted += ["RIRS_NOISES/README"]
    receipt = {
        "date": today(),
        "source": OPENSLR_ZIP,
        "license": "Apache-2.0 (openslr.org/28)",
        "cost_usd": 0,
        "files": [],
    }
    for name in wanted:
        data = z.read(name)
        dest = os.path.join(args.out, os.path.basename(name))
        with open(dest, "wb") as out:
            out.write(data)
        receipt["files"].append({"entry": name, "bytes": len(data), "sha256": sha256(data)})
    receipt["network_bytes"] = f.fetched_bytes
    write_json(os.path.join(args.out, "receipt.json"), receipt)
    print(f"indirildi: {len(wanted)} dosya, ağ {f.fetched_bytes/1e6:.1f} MB")


def wav_info(path):
    with wave.open(path, "rb") as w:
        if w.getsampwidth() != 2 or w.getcomptype() != "NONE":
            raise RuntimeError(f"16-bit PCM değil: {path}")
        return w.getframerate(), w.getnframes(), w.getnchannels()


def note_events(jams):
    events = []
    for a in jams["annotations"]:
        if a["namespace"] == "note_midi":
            events.extend(a["data"])
    events.sort(key=lambda e: e["time"])
    return events


def cell():
    return {
        "device": "GuitarSet-mono-mic",
        "instrument": "GTR",
        "environment": "studyo",
    }


def source():
    return {
        "name": "GuitarSet 1.1.0",
        "license": "CC-BY-4.0",
        "url": "https://zenodo.org/records/3371780",
        "attribution": ATTRIBUTION,
    }


def cmd_manifest(args):
    os.makedirs(args.out, exist_ok=True)
    receipt = json.load(open(os.path.join(args.data, "receipt.json"), encoding="utf-8"))
    sha_of = {r["entry"]: r["sha256"] for r in receipt["files"]}
    audio_entries = sorted(e for e in sha_of if e.endswith("_solo_mic.wav"))
    product, k6 = [], []
    for ent in audio_entries:
        jams_name = ent.replace("_mic.wav", ".jams")
        player, track = ent[:2], ent[3:].replace("_solo_mic.wav", "")
        rate, frames, channels = wav_info(os.path.join(args.data, ent))
        if channels != 1:
            raise RuntimeError(f"mono değil: {ent}")
        jams = json.load(open(os.path.join(args.data, jams_name), encoding="utf-8"))
        events = note_events(jams)
        rec_id = f"gs-{player}-{track}"
        window_s = 8192 / rate
        prod_events, k6_events = [], []
        for i, e in enumerate(events):
            onset, dur, val = float(e["time"]), float(e["duration"]), float(e["value"])
            midi = round(val)
            eligible = 40 <= midi <= 84 and abs(val - midi) <= 0.35
            base = {
                "id": f"n{i:04d}",
                "refOnsetMs": round(onset * 1000, 3),
                "durationMs": int(round(dur * 1000)),
                "refMethod": "GuitarSet JAMS note_midi (altıgen alıcı etiketi)",
            }
            if eligible:
                prod_events.append(
                    dict(base, type="nota", targetMidi=midi, annotatedMidi=val)
                )
            else:
                # Perde değerlendirmesine girmez ama onset referansıdır.
                prod_events.append(dict(base, type="ritim"))
            # K6 adayı: eski kuralın birebir hâli (guitar_single_note_corpus.py:52-100)
            start_s = onset + 0.11
            end_s = start_s + window_s
            if dur < 0.11 + window_s + 0.04 or end_s > frames / rate:
                continue
            if not eligible:
                continue
            if any(
                o is not e
                and float(o["time"]) < end_s + 0.04
                and float(o["time"]) + float(o["duration"]) > start_s - 0.04
                for o in events
            ):
                continue
            k6_events.append(
                dict(base, type="nota", targetMidi=midi, annotatedMidi=val)
            )
        recording = {
            "id": rec_id,
            "path": ent,
            "sha256": sha_of[ent],
            "source": source(),
            "cell": cell(),
            "player": player,
            "annotator": "GuitarSet etiketleri (altıgen alıcı; bağımsız referans)",
            "events": prod_events,
        }
        product.append(recording)
        if track in K6_TRACKS and player in K6_PLAYERS:
            k6.append(dict(recording, events=k6_events))
    for name, recs in (("manifest-guitarset-urun.json", product), ("manifest-guitarset-k6.json", k6)):
        write_json(
            os.path.join(args.out, name),
            {"schema": "ost009-manifest/1", "root": os.path.abspath(args.data), "recordings": recs},
        )
        print(f"{name}: {len(recs)} kayıt, {sum(len(r['events']) for r in recs)} olay")


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = ap.add_subparsers(dest="cmd", required=True)
    s = sub.add_parser("licenses")
    s.add_argument("--out", required=True)
    s = sub.add_parser("plan")
    s.add_argument("--out", required=True)
    s.add_argument("--per-player", type=int, default=10)
    s = sub.add_parser("fetch")
    s.add_argument("--out", required=True)
    s.add_argument("--selection", required=True)
    s.add_argument("--k6-evidence", required=True)
    s = sub.add_parser("manifest")
    s.add_argument("--data", required=True)
    s.add_argument("--out", required=True)
    s = sub.add_parser("openslr")
    s.add_argument("--out", required=True)
    args = ap.parse_args()
    {
        "licenses": cmd_licenses,
        "plan": cmd_plan,
        "fetch": cmd_fetch,
        "manifest": cmd_manifest,
        "openslr": cmd_openslr,
    }[args.cmd](args)


if __name__ == "__main__":
    main()
