#!/usr/bin/env python3
"""Canlı yüzeyin sözleşme varlığını ÜRET — `assets/config/posture-contract.json`.

Neden üretilir, elle yazılmaz: kabuğun gösterdiği her sayı referans
artefaktına bağlı kalmalı. Elle yazılan bir varlık, regen sonrası sessizce
bayatlar ve ekranda "7 eğitmen" yazarken artefakt başka bir şey söyler —
tam olarak O-029'un (vitrin korumasızdı) canlı-yüzey hâli.

`--check` modu: varlık artefaktlarla hâlâ aynı şeyi söylüyor mu?
"""
import json, math, sys
from pathlib import Path
sys.path.insert(0, str(Path(__file__).parent))
from replay_check import POSE

INSTRUMENTS = ["guitar", "voice", "piano"]
OUT = Path("assets/config/posture-contract.json")
from harvest_source import LIB, MODE, banner  # noqa: E402 — gerçek arşiv ya da SENTETİK fikstür (OST-117)
SOURCE_CLASS = {"guitar": "guitar teachers", "voice": "voice teachers",
                "piano": "piano teachers"}


def med(xs):
    s = sorted(xs); n = len(s)
    return s[n // 2] if n % 2 else (s[n // 2 - 1] + s[n // 2]) / 2


def build():
    out = {}
    for inst in INSTRUMENTS:
        ref = json.loads(Path(f"config/references/{inst}-posture-setup.v1.json")
                         .read_text(encoding="utf-8"))
        cfg = json.loads(Path(f"config/rulesets/{inst}@0.2.0-draft.json")
                         .read_text(encoding="utf-8"))
        cue = cfg["observationCues"][0]
        k = ref["joints"].index("trunk_tilt")
        disp = round(math.degrees(med([f[k] for f in ref["frames"]["dispersionRad"]])), 2)

        # Eğitmen bandı: hold-penceresi take-medyanları (teacher_range dersinin
        # veri kaynağı). Uydurulmaz — kaynağın kendi kaydından ölçülür.
        man = json.loads((LIB / f"hold-windows-{inst}.json").read_text())
        win = {r["videoId"]: r for r in man["sources"] if r.get("tStartS") is not None}
        meds = []
        for t in ref["takes"]:
            row = win.get(t["id"])
            if not row:
                continue
            doc = json.loads((LIB / "landmarks" / f"{t['id']}.full.json").read_text())
            vals = [POSE["trunk_tilt"](fr["world"]) for fr in doc["frames"]
                    if fr.get("detected") and fr.get("world")
                    and row["tStartS"] <= fr["t"] / 1000.0 < row["tEndS"]]
            vals = [v for v in vals if v == v]
            if vals:
                meds.append(med(vals))
        out[inst] = {
            "scoringToleranceDeg": cfg["metrics"]["trunk_tilt"]["noiseBand"],
            "cueThresholdDeg": cue["condition"]["value"],
            "teacherCount": ref["result"]["contributingTakes"],
            "sourceClass": SOURCE_CLASS[inst],
            "bandLowDeg": round(min(meds), 1),
            "bandHighDeg": round(max(meds), 1),
            "cueTemplateId": cue["template"],
            "dispersionMedianDeg": disp,
            "_derivedFrom": {
                "artifact": f"config/references/{inst}-posture-setup.v1.json",
                "generatedAt": ref["generatedAt"],
            },
        }
    return out


BAND_KEYS = ("bandLowDeg", "bandHighDeg")


def check_synthetic(built, cur):
    """Sentetik kipte `--check` (OST-117, H-9): bant sayıları GERÇEK videodan gelir ve sentetik
    veriyle karşılaştırılamaz (gerçek eşitlik cihaz günü / yerel arşivle). Burada üç şey sınanır:
      (1) depodan türeyen her alan varlıkla BİREBİR eşit (tolerans, cue eşiği, eğitmen sayısı…),
      (2) varlıktaki bant yapısal olarak sağlam (0 ≤ alt ≤ üst ≤ cue eşiği — referansı kuran
          pencereler cue'yu ateşlememeli),
      (3) türetici mantığı: sentetik fikstürün BİLİNEN bandını kapıdan bağımsız hesaplanan
          beklenenle eşleştiriyor (bant mantığı çalışıyor)."""
    import harvest_source
    problems = []
    for i in INSTRUMENTS:
        c, b = cur.get(i, {}), built[i]
        for k in b:
            if k in BAND_KEYS:
                continue
            if c.get(k) != b[k]:
                problems.append(f"{i}.{k}: varlık {c.get(k)!r} != artefakt {b[k]!r}")
        lo, hi = c.get("bandLowDeg"), c.get("bandHighDeg")
        cue = b["cueThresholdDeg"]
        if not (isinstance(lo, (int, float)) and isinstance(hi, (int, float))
                and 0 <= lo <= hi <= cue):
            problems.append(f"{i}: varlıktaki bant [{lo}, {hi}] yapısal olarak bozuk "
                            f"(0 ≤ alt ≤ üst ≤ cue eşiği {cue} olmalı)")
        elo, ehi = harvest_source.expected_band(i)
        if abs(b["bandLowDeg"] - elo) > 0.3 or abs(b["bandHighDeg"] - ehi) > 0.3:
            problems.append(f"{i}: türetici mantığı sentetik bandı [{b['bandLowDeg']}, "
                            f"{b['bandHighDeg']}] buldu, beklenen [{elo}, {ehi}] ±0,3")
    return problems


def main():
    print(banner(MODE))
    built = build()
    if "--check" in sys.argv:
        if not OUT.exists():
            print(f"⛔ {OUT} YOK — `python3 tools/gen_posture_contract.py` koştur")
            return 1
        cur = json.loads(OUT.read_text(encoding="utf-8"))
        if MODE != "GERÇEK":
            problems = check_synthetic(built, cur)
            if problems:
                print("⛔ sözleşme varlığı sentetik kipte tutarsız:")
                for p in problems:
                    print(f"   - {p}")
                return 1
            print("✅ canlı yüzey sözleşmesi: depodan türeyen alanlar artefaktlarla EŞİT, bant yapısı sağlam, "
                  "türetici mantığı sentetik fikstürde doğru (bant sayılarının gerçek veriyle eşitliği: "
                  "yerel arşivle ya da cihaz günü)")
            return 0
        bad = [i for i in INSTRUMENTS if cur.get(i) != built[i]]
        if bad:
            print(f"⛔ sözleşme varlığı BAYAT: {bad} — artefaktla uyuşmuyor. "
                  f"`python3 tools/gen_posture_contract.py` ile yeniden üret.")
            for i in bad:
                for kk in built[i]:
                    if cur.get(i, {}).get(kk) != built[i][kk]:
                        print(f"   {i}.{kk}: varlık {cur.get(i,{}).get(kk)!r} != "
                              f"artefakt {built[i][kk]!r}")
            return 1
        print("✅ canlı yüzey sözleşmesi artefaktlarla EŞİT "
              + " · ".join(f"{i}: bant {built[i]['bandLowDeg']}-{built[i]['bandHighDeg']}° "
                           f"({built[i]['teacherCount']} eğitmen)" for i in INSTRUMENTS))
        return 0
    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text(json.dumps(built, ensure_ascii=False, indent=1), encoding="utf-8")
    print(f"✅ {OUT} üretildi")
    for i in INSTRUMENTS:
        b = built[i]
        print(f"   {i}: bant {b['bandLowDeg']}–{b['bandHighDeg']}° · "
              f"tolerans {b['scoringToleranceDeg']}° · cue {b['cueThresholdDeg']}° · "
              f"{b['teacherCount']} {b['sourceClass']}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
