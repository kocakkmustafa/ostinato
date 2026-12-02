"""Duruş kapılarının "hasat" girdisi: GERÇEK arşiv varsa o, yoksa SENTETİK fikstür.

Neden (OST-117, Orchestration H-9, DEN-KT-01, DEN-MH-31): bu kapılar `~/motion-harvest/ostinato`
altındaki eğitmen videosu türevi landmark verisini okuyordu. Bu veri depoya, CI'a ve "türetilmiş
özet" olarak da girmez (üçüncü taraf video türevi; hak durumu açık). Kapının MANTIĞI ise veri
gerçek olmadan da sınanabilir: bu modül aynı dosya düzenini (hold-windows-<çalgı>.json +
landmarks/<video>.full.json) tohumlu, video/kimlik/gerçek kare içermeyen sayılarla üretir.

Kip seçimi (`OSTINATO_HARVEST`):
  auto      (varsayılan) gerçek arşiv erişilebilirse GERÇEK, yoksa SENTETİK
  real      yalnız gerçek; yoksa çıkış 2
  synthetic her zaman sentetik

⚠️ Sentetik kip "gerçek karelerde sınandı" demek DEĞİLDİR: kapının mantığını (bölünme, sıfır
ateşleme, zincir) sınar; sayıların gerçek veriyle uyumu cihaz günü işidir (OST-074).
Her kapı hangi kipte koştuğunu çıktısına yazar (`banner()`).
"""
import atexit
import json
import math
import os
import random
import shutil
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
REAL_LIB = Path.home() / "motion-harvest" / "ostinato"
INSTRUMENTS = ("guitar", "voice", "piano")
FPS = 25
HOLD_START_S, HOLD_END_S = 5.0, 10.0
N_FRAMES = 500            # 20 sn
SWEEP_FILES_PER_INSTRUMENT = 4
SEED = 20261202

# Sabotajlar (testler için): kapının KIRMIZI yanabildiğini kanıtlar.
SABOTAGES = ("hold_over_threshold", "never_over_threshold", "no_hold_windows", "shifted_band",
             "empty_frames")

_tmp = None


def _unit(rng):
    """Küre üstünde düzgün rastgele birim vektör."""
    z = rng.uniform(-1.0, 1.0)
    a = rng.uniform(0.0, 2.0 * math.pi)
    r = math.sqrt(max(0.0, 1.0 - z * z))
    return (r * math.cos(a), r * math.sin(a), z)


def pose(rng, trunk_deg):
    """25 noktalı dünya karesi; `trunk_tilt` (replay_check.POSE) TAM trunk_deg olur.

    Yukarı = -y. Omuz orta noktası kalça orta noktasının `trunk_deg` kadar eğik üstündedir;
    dirsek/bilek rastgele yönlerde (kol metrikleri geçerli sayı üretir, anlamlı duruş iddiası yok).
    """
    t = math.radians(trunk_deg)
    side = rng.choice((-1.0, 1.0))
    hip_mid = (0.0, 0.0, 0.0)
    sh_mid = (side * math.sin(t) * 0.5, -math.cos(t) * 0.5, 0.0)
    w = [[0.0, 0.0, 0.0] for _ in range(25)]
    w[23] = [hip_mid[0] - 0.1, hip_mid[1], hip_mid[2]]
    w[24] = [hip_mid[0] + 0.1, hip_mid[1], hip_mid[2]]
    w[11] = [sh_mid[0] - 0.18, sh_mid[1], sh_mid[2]]
    w[12] = [sh_mid[0] + 0.18, sh_mid[1], sh_mid[2]]
    for sh, el, wr in ((11, 13, 15), (12, 14, 16)):
        u, v = _unit(rng), _unit(rng)
        w[el] = [w[sh][i] + 0.30 * u[i] for i in range(3)]
        w[wr] = [w[el][i] + 0.25 * v[i] for i in range(3)]
    return [[round(c, 5) for c in p] for p in w]


def _video(rng, base, over, hold_in_window_max, sabotage=None):
    """Bir videonun kareleri. Hold penceresinde trunk ≤ hold_in_window_max; dışında karışık."""
    frames = []
    for i in range(N_FRAMES):
        t_s = i / FPS
        in_window = HOLD_START_S <= t_s < HOLD_END_S
        if in_window:
            deg = base + rng.uniform(-0.5, 0.5)
            deg = min(max(deg, 0.5), hold_in_window_max)
        elif sabotage == "never_over_threshold":
            deg = rng.uniform(0.5, hold_in_window_max)
        else:
            # pencere dışı: %40 eşik üstü (eğitmen yürür/eğilir), kalanı eşik altı
            deg = rng.uniform(over + 1.0, over + 25.0) if rng.random() < 0.4 else rng.uniform(0.5, over - 1.0)
        frames.append({"t": int(round(t_s * 1000)), "detected": True, "world": pose(rng, deg)})
    if sabotage == "hold_over_threshold":
        k = int(((HOLD_START_S + HOLD_END_S) / 2) * FPS)
        frames[k] = {"t": frames[k]["t"], "detected": True, "world": pose(rng, over + 10.0)}
    return frames


def build(root, sabotage=None):
    """Sentetik hasatı `root` altına yazar (gerçek düzen). Dönüş: {çalgı: [videoId…]} (referans take'leri)."""
    assert sabotage is None or sabotage in SABOTAGES, sabotage
    root = Path(root)
    (root / "landmarks").mkdir(parents=True, exist_ok=True)
    rng = random.Random(SEED)
    fmap = json.loads((ROOT / "config" / "fixture-instrument-map.json").read_text(encoding="utf-8"))
    ref_ids = {}
    for inst in INSTRUMENTS:
        ref = json.loads((ROOT / "config" / "references" / f"{inst}-posture-setup.v1.json")
                         .read_text(encoding="utf-8"))
        bar = float(ref["gates"]["clusterToleranceDeg"])
        ids = [t["id"] for t in ref["takes"]]
        ref_ids[inst] = ids
        sources = []
        for k, vid in enumerate(ids):
            base = 2.0 + 0.8 * k                     # take başına bilinen hold-penceresi eğimi
            if sabotage == "shifted_band" and k == 0:
                base += 4.0                           # bant medyanı beklenenden kayar
            frames = _video(rng, base, bar, 0.6 * bar, sabotage)
            if sabotage == "empty_frames":
                frames = []           # taranacak kare YOK: boş fikstür yeşil sayılmamalı
            (root / "landmarks" / f"{vid}.full.json").write_text(
                json.dumps({"frames": frames}, separators=(",", ":")), encoding="utf-8")
            row = {"videoId": vid}
            if sabotage != "no_hold_windows":
                row.update({"tStartS": HOLD_START_S, "tEndS": HOLD_END_S})
            sources.append(row)
        (root / f"hold-windows-{inst}.json").write_text(
            json.dumps({"sources": sources}), encoding="utf-8")
        # fixture_check / replay_check için: çalgı başına birkaç tarama videosu (tam alan taraması).
        mine = [v for v, i in sorted(fmap.items()) if i == inst][:SWEEP_FILES_PER_INSTRUMENT]
        for vid in mine:
            if (root / "landmarks" / f"{vid}.full.json").exists():
                continue
            frames = [{"t": int(i * 1000 / FPS), "detected": True,
                       "world": pose(rng, rng.uniform(0.0, 45.0))} for i in range(N_FRAMES)]
            if sabotage == "empty_frames":
                frames = []           # taranacak kare YOK: boş fikstür yeşil sayılmamalı
            (root / "landmarks" / f"{vid}.full.json").write_text(
                json.dumps({"frames": frames}, separators=(",", ":")), encoding="utf-8")
    return ref_ids


def expected_band(inst):
    """Sentetik hold-penceresi take medyanlarının (min, max)'ı — üretici parametrelerinden, kapıdan BAĞIMSIZ."""
    ref = json.loads((ROOT / "config" / "references" / f"{inst}-posture-setup.v1.json")
                     .read_text(encoding="utf-8"))
    n = len(ref["takes"])
    return 2.0, 2.0 + 0.8 * (n - 1)


def real_available():
    return (REAL_LIB / "hold-windows-guitar.json").exists() and (REAL_LIB / "landmarks").is_dir()


def resolve():
    """(lib_yolu, kip) — kip 'GERÇEK' ya da 'SENTETİK'. Gerçek istenip yoksa çıkış 2."""
    want = os.environ.get("OSTINATO_HARVEST", "auto")
    if want not in ("auto", "real", "synthetic"):
        raise SystemExit(f"OSTINATO_HARVEST={want!r}: auto|real|synthetic")
    if want in ("auto", "real") and real_available():
        return REAL_LIB, "GERÇEK"
    if want == "real":
        print("⛔ OSTINATO_HARVEST=real ama gerçek arşiv bu makinede yok", file=sys.stderr)
        raise SystemExit(2)
    global _tmp
    if _tmp is None:
        _tmp = tempfile.mkdtemp(prefix="ostinato-synth-harvest-")
        atexit.register(shutil.rmtree, _tmp, True)
        # `OSTINATO_SYNTH_SABOTAGE`: yalnız TESTLER içindir (kapı kırmızı yanabiliyor mu).
        build(_tmp, sabotage=os.environ.get("OSTINATO_SYNTH_SABOTAGE") or None)
    return Path(_tmp), "SENTETİK"


def banner(mode):
    if mode == "GERÇEK":
        return "VERİ: GERÇEK ARŞİV (yerel; eğitmen videosu türevi, depoda yok)"
    return ("VERİ: SENTETİK fikstür (tohumlu; video, kimlik ve gerçek kare YOK) — kapının MANTIĞI sınandı; "
            "gerçek veriyle uyum cihaz günü işi (OST-074)")


LIB, MODE = resolve()
