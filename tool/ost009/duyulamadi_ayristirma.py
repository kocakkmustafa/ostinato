#!/usr/bin/env python3
"""GuitarSet ÖN: "duyulamadı" oranının nedenini ayrıştırır (yalnız okur, ses yazmaz).

Girdi: manifest-guitarset-urun.json + düzenek çıktısı olaylar.json + WAV'lar (depo dışı).
Çıktı: <out>/duyulamadi-analizi.md (yalnız sayı).
Kullanım: PYTHONDONTWRITEBYTECODE=1 python3 -I tool/ost009/duyulamadi_ayristirma.py <manifest.json> <olaylar.json> <çıktı dizini>
"""
import json
import math
import os
import sys
import wave

import numpy as np

sys.dont_write_bytecode = True


def wilson(s, n, z=1.959963984540054):
    if n == 0:
        return (float("nan"),) * 3
    p = s / n
    d = 1 + z * z / n
    c = (p + z * z / (2 * n)) / d
    m = z * math.sqrt(p * (1 - p) / n + z * z / (4 * n * n)) / d
    return p, max(0.0, c - m), min(1.0, c + m)


def fmt(s, n):
    p, lo, hi = wilson(s, n)
    if n == 0:
        return "—"
    return f"{100*p:.1f}% [{100*lo:.1f}–{100*hi:.1f}] ({s}/{n})"


def load_mono(path):
    w = wave.open(path)
    assert w.getsampwidth() == 2, "yalnız 16-bit PCM"
    raw = np.frombuffer(w.readframes(w.getnframes()), dtype="<i2").astype(np.float64) / 32768.0
    if w.getnchannels() > 1:
        raw = raw.reshape(-1, w.getnchannels()).mean(axis=1)
    return raw, w.getframerate()


def rms_db(x):
    if len(x) == 0:
        return -160.0
    return 20 * math.log10(max(float(np.sqrt(np.mean(x * x))), 1e-9))


def main():
    man_path, ev_path, out = sys.argv[1:4]
    man = json.load(open(man_path, encoding="utf-8"))
    ev = json.load(open(ev_path, encoding="utf-8"))
    recs = {r["id"]: r for r in man["recordings"]}
    cache = {}
    rows = []
    for n in ev["nota"]:
        r = recs[n["kayit"]]
        notes = [e for e in r["events"] if e["type"] == "nota"]
        me = next(e for e in notes if e["id"] == n["olay"])
        on = me["refOnsetMs"]
        # eşzamanlı (akor benzeri): ±50 ms içinde başka nota onset'i
        chord = sum(1 for e in notes if e["id"] != me["id"] and abs(e["refOnsetMs"] - on) <= 50)
        # üst üste sönüm: başka notanın süresi bu onset'i kapsıyor (kendisi hariç, ±50 ms dışı)
        ring = sum(
            1
            for e in notes
            if e["id"] != me["id"]
            and abs(e["refOnsetMs"] - on) > 50
            and e["refOnsetMs"] < on < e["refOnsetMs"] + e.get("durationMs", 0)
        )
        if r["id"] not in cache:
            p = r["path"] if os.path.isabs(r["path"]) else os.path.join(man["root"], r["path"])
            cache[r["id"]] = load_mono(p)
        x, sr = cache[r["id"]]
        i0 = int(on * sr / 1000)
        pre = x[max(0, i0 - int(0.080 * sr)) : max(0, i0 - int(0.020 * sr))]
        post = x[i0 : i0 + int(0.060 * sr)]
        # Önceki pencere en az 20 ms değilse vekil TANIMSIZ (NaN): dosya başındaki
        # notalar için "önceki ses yok" ayrı bir grup olarak raporlanır.
        strength = (
            rms_db(post) - rms_db(pre) if len(pre) >= int(0.020 * sr) else float("nan")
        )
        # A priori grup (verilere bakmadan tanımlı): dosyanın ilk notası. Düzenek
        # nota seçiminde her kaydın ilk notasını daima alır (run.dart _pick).
        first = on == min(e["refOnsetMs"] for e in notes)
        gaps = [g for g in (n["onceki_ms"], n["sonraki_ms"]) if g is not None]
        rows.append(
            dict(
                kayit=n["kayit"],
                karar=n["karar"],
                neden=n["neden"],
                izole=n["izole"],
                min_gap=min(gaps) if gaps else float("inf"),
                chord=chord,
                ring=ring,
                dur=me.get("durationMs", 0),
                strength=strength,
                gozlem=n["gozlem_midi"] is not None,
                on=on,
                first=first,
                len_ms=len(x) * 1000.0 / sr,
            )
        )

    def table(title, groups):
        lines = [f"### {title}", "", "| grup | n | doğru | farklı nota | duyulamadı | duyulamadı nedeni |", "|---|---|---|---|---|---|"]
        for name, sel in groups:
            n = len(sel)
            c = sum(1 for r in sel if r["karar"] == "correct")
            d = sum(1 for r in sel if r["karar"] == "differentNote")
            u = [r for r in sel if r["karar"] == "couldNotHear"]
            reasons = {}
            for r in u:
                reasons[r["neden"]] = reasons.get(r["neden"], 0) + 1
            lines.append(
                f"| {name} | {n} | {fmt(c, n)} | {fmt(d, n)} | {fmt(len(u), n)} | {json.dumps(dict(sorted(reasons.items())), ensure_ascii=False)} |"
            )
        lines.append("")
        return "\n".join(lines)

    allr = rows
    md = ["# GuitarSet ÖN · \"duyulamadı\" ayrıştırması (ÖN · görülmüş veri · cihaz değil)", ""]
    md.append(f"Olay: {len(allr)} nota, kayıt {len({r['kayit'] for r in allr})}. Aralık = en yakın komşu nota onset'ine uzaklık (ms).\n")
    nan_n = sum(1 for r in allr if math.isnan(r["strength"]))
    first_n = sum(1 for r in allr if r["first"])
    iso_all = [r for r in allr if r["min_gap"] >= 600]
    md.append(
        f"Toplamlar: tümü {len(allr)}; izole (≥ 600 ms) {len(iso_all)}; dosyanın ilk notası {first_n} "
        f"(izole ∩ ilk nota {sum(1 for r in iso_all if r['first'])}); atak şiddeti vekili tanımsız (önceki ses < 20 ms) {nan_n}. "
        "Tablolardaki gruplar ayrık bir bölümlemedir (satır n'leri toplamı tablonun kapsadığı olay sayısına eşit); "
        "'İzole ∩ tek ses' tek gruplu bir kesişimdir; '(ek satır …)' ile başlayan satır bölümlemenin parçası değildir. "
        "Gruplar ÖN'de gözlenen veride bulundu ve nedensellik göstermez; yalnız 'dosyanın ilk notası' ve 'komşu aralığı' "
        "bölümleri veriye bakmadan (a priori) tanımlandı, atak şiddeti dilimleri ile 3 sn dosya kenarı eşiği veriye bakıldıktan sonra seçildi.\n"
    )
    md.append(table("Genel", [("tümü", allr)]))
    md.append(
        table(
            "Dosyadaki konuma göre (a priori)",
            [
                ("dosyanın ilk notası", [r for r in allr if r["first"]]),
                ("diğer notalar", [r for r in allr if not r["first"]]),
            ],
        )
    )
    md.append(
        table(
            "Komşu aralığına göre",
            [
                ("izole (≥ 600 ms; H1 B bölümü benzeri)", [r for r in allr if r["min_gap"] >= 600]),
                ("300–600 ms", [r for r in allr if 300 <= r["min_gap"] < 600]),
                ("150–300 ms", [r for r in allr if 150 <= r["min_gap"] < 300]),
                ("50–150 ms", [r for r in allr if 50 <= r["min_gap"] < 150]),
                ("< 50 ms (akor/eşzamanlı)", [r for r in allr if r["min_gap"] < 50]),
            ],
        )
    )
    md.append(
        table(
            "Çok seslilik (manifestten)",
            [
                ("tek ses (±50 ms'de başka nota yok, sönümde üst üste yok)", [r for r in allr if r["chord"] == 0 and r["ring"] == 0]),
                ("üst üste sönüm var, eşzamanlı yok", [r for r in allr if r["chord"] == 0 and r["ring"] > 0]),
                ("eşzamanlı nota var (akor/çift ses)", [r for r in allr if r["chord"] > 0]),
            ],
        )
    )
    st = np.array([r["strength"] for r in allr if not math.isnan(r["strength"])])
    qs = np.quantile(st, [0.25, 0.5, 0.75])
    md.append(
        f"Atak şiddeti vekili (ürün dışı, bağımsız): onset sonrası 60 ms RMS − önceki [−80, −20] ms RMS, dB; "
        f"önceki pencere en az 20 ms değilse tanımsız. Çeyrekler (tanımlı {len(st)} olay): {qs[0]:.1f} / {qs[1]:.1f} / {qs[2]:.1f} dB. "
        "Vekil komşu yoğunluğuyla karışıktır (önceki pencerede başka nota sönümü vekili düşürür).\n"
    )
    md.append(
        table(
            "Atak şiddeti vekiline göre (dört dilim + tanımsız)",
            [
                ("vekil tanımsız (önceki ses < 20 ms)", [r for r in allr if math.isnan(r["strength"])]),
                (f"zayıf (≤ {qs[0]:.1f} dB)", [r for r in allr if r["strength"] <= qs[0]]),
                (f"orta-zayıf ({qs[0]:.1f}–{qs[1]:.1f})", [r for r in allr if qs[0] < r["strength"] <= qs[1]]),
                (f"orta-güçlü ({qs[1]:.1f}–{qs[2]:.1f})", [r for r in allr if qs[1] < r["strength"] <= qs[2]]),
                (f"güçlü (> {qs[2]:.1f} dB)", [r for r in allr if r["strength"] > qs[2]]),
            ],
        )
    )
    md.append(
        table(
            "Nota süresine göre (annotasyon)",
            [
                ("< 150 ms", [r for r in allr if r["dur"] < 150]),
                ("150–400 ms", [r for r in allr if 150 <= r["dur"] < 400]),
                ("≥ 400 ms", [r for r in allr if r["dur"] >= 400]),
            ],
        )
    )
    # Birleşik: izole VE tek ses
    md.append(
        table(
            "İzole ∩ tek ses (H1 B bölümüne en yakın alt küme)",
            [("izole ∩ tek ses", [r for r in allr if r["min_gap"] >= 600 and r["chord"] == 0 and r["ring"] == 0])],
        )
    )
    iso = iso_all
    md.append(
        table(
            "İzole olaylar (≥ 600 ms): dosyanın ilk notası (a priori) ve geri kalanı",
            [
                ("izole ∩ dosyanın ilk notası", [r for r in iso if r["first"]]),
                ("izole ∩ ilk nota değil", [r for r in iso if not r["first"]]),
                (
                    "izole ∩ ilk nota değil ∩ vekil ≤ ilk çeyrek",
                    [r for r in iso if not r["first"] and r["strength"] <= qs[0]],
                ),
                (
                    "izole ∩ ilk nota değil ∩ vekil > ilk çeyrek",
                    [r for r in iso if not r["first"] and r["strength"] > qs[0]],
                ),
                (
                    "izole ∩ ilk nota değil ∩ vekil tanımsız",
                    [r for r in iso if not r["first"] and math.isnan(r["strength"])],
                ),
            ],
        )
    )
    md.append(
        table(
            "İzole olaylar: dosya kenarı (post hoc: 3 sn eşiği veriye bakıldıktan sonra seçildi)",
            [
                ("izole ∩ dosyanın ilk 3 sn'si ya da son 3 sn'si", [r for r in iso if r["on"] < 3000 or r["on"] > r["len_ms"] - 3000]),
                ("izole ∩ dosya ortası", [r for r in iso if 3000 <= r["on"] <= r["len_ms"] - 3000]),
                ("(ek satır, bölümlemenin parçası değil) izole ∩ etiketli onset < 25 ms (dosya başı)", [r for r in iso if r["on"] < 25]),
            ],
        )
    )
    os.makedirs(out, exist_ok=True)
    with open(os.path.join(out, "duyulamadi-analizi.md"), "w", encoding="utf-8") as f:
        f.write("\n".join(md))
    print("yazıldı", out)


main()
