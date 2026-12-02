#!/usr/bin/env python3
"""Satır kapsaması tabanı (OST-117, H-8/1): lcov.info'daki oran, tabandan DÜŞERSE kırmızı.

    flutter test --coverage                       # → coverage/lcov.info
    python3 tools/check_coverage.py app coverage/lcov.info
    python3 tools/check_coverage.py ostinato_audio packages/ostinato_audio/coverage/lcov.info
    python3 tools/check_coverage.py --selftest
    # Kod silen PR (OST-147 b): taban ağacın lcov'u ile ORTAK dosya kıyası; silinen dosya hariç,
    # ortak her dosyada kapsanmayan satır (LF−LH) artmamalı (oran düşüşü yalnız silinen dosyalardan
    # ve kapsanmış kodun silinmesinden gelir; LH tek başına yanlış kırmızı verir: kapsanmış satır
    # silinince LF ve LH birlikte düşer, kapsanmayan sayı aynı kalır).
    python3 tools/check_coverage.py app coverage/lcov.info --base <ana-dal-lcov.info>

Oran = lcov'da görünen `SF:` dosyalarının (önek: hedefin `prefix`i, varsayılan `lib/`)
`LH` toplamı / `LF` toplamı. Taban `tools/coverage_floor.v1.json`dadır; bugünkü ölçümün
ALTINA inmez (Kılavuz §4 K3). Taban yükseltmek serbest, düşürmek yeni ölçüm ve Yönetim kararı ister.

Tabanı düşüren (kod silen) PR, `--base` çıktısını (ana dalın lcov'una karşı) PR açıklamasına
ekler; Yönetim kararı olmadan taban düşürülmez. `--base` henüz CI'ya bağlı değil (aday OST-153:
ana dal push koşusunun lcov'unu artefakt sakla, PR işinde indirip `--base` ile denetle).

Fail-closed: lcov yok / boş / hedefte eşleşen dosya yok → çıkış 2 (yeşil sayılmaz).
Çıkış: 0 tamam · 1 taban altı · 2 ölçülemedi.
"""
import json
import sys
import tempfile
from pathlib import Path

FLOOR_FILE = Path(__file__).resolve().parent / "coverage_floor.v1.json"


def parse_lcov(text):
    """{SF: [LF, LH]} — aynı dosya birden çok kayıtta gelirse toplanır."""
    files = {}
    cur = None
    for raw in text.splitlines():
        line = raw.strip()
        if line.startswith("SF:"):
            cur = line[3:]
            files.setdefault(cur, [0, 0])
        elif line.startswith("LF:") and cur is not None:
            files[cur][0] += int(line[3:])
        elif line.startswith("LH:") and cur is not None:
            files[cur][1] += int(line[3:])
        elif line == "end_of_record":
            cur = None
    return files


def percent(files, prefix):
    sel = {k: v for k, v in files.items() if k.startswith(prefix)}
    lf = sum(v[0] for v in sel.values())
    lh = sum(v[1] for v in sel.values())
    if not sel or lf == 0:
        return None, 0, 0, 0
    return 100.0 * lh / lf, lh, lf, len(sel)


def check(name, lcov_text, targets):
    """(çıkış_kodu, mesaj) — saf işlev."""
    if name not in targets:
        return 2, f"⛔ bilinmeyen hedef {name!r}; tanımlılar: {sorted(targets)}"
    spec = targets[name]
    pct, lh, lf, n = percent(parse_lcov(lcov_text), spec.get("prefix", "lib/"))
    if pct is None:
        return 2, (f"⛔ {name}: lcov'da {spec.get('prefix', 'lib/')!r} önekli satır yok — "
                   f"ölçülemedi (boş/yanlış dosya yeşil SAYILMAZ)")
    floor = float(spec["floor"])
    # Taban 0,1 hassasiyetinde yazılır; ölçüm aşağı yuvarlanmış tabana karşı karşılaştırılır.
    if pct + 1e-9 < floor:
        return 1, (f"⛔ {name}: kapsama %{pct:.2f} < taban %{floor:.2f} "
                   f"({lh}/{lf} satır, {n} dosya) — gerileme")
    return 0, (f"✅ {name}: kapsama %{pct:.2f} ≥ taban %{floor:.2f} ({lh}/{lf} satır, {n} dosya)")


def common_loss(base_text, new_text, prefix):
    """(çıkış_kodu, mesaj, ihlaller) — OST-147 (b): ORTAK dosyalarda kapsanmayan satır artmaz.

    `base_text` taban ağacın (kodu silmeden önceki ana dal) lcov'u, `new_text` PR'ınki.
    Ortak = iki lcov'da da `SF:` olan, `prefix` önekli dosya; silinen (yalnız tabanda) ve yeni
    (yalnız PR'da) dosya sayılmaz. DOSYA BAŞINA karşılaştırılır: birinde azalma başkasındaki
    artışı örtmez. Ölçüt kapsanmayan satır U = LF − LH (LH değil): ortak dosyada kapsanmış kod
    silinirse LF ve LH birlikte düşer, U aynı kalır → kayıp DEĞİL (yeşil); bir satırın kapsaması
    kaybolursa (LF aynı, LH −1) U +1 → KIRMIZI. İhlal: [(dosya, base_U, new_U)].
    Fail-closed: taban boş ya da ortak dosya yok → 2 (kıyaslanamayan yeşil SAYILMAZ).
    """
    base = {k: v for k, v in parse_lcov(base_text).items() if k.startswith(prefix)}
    new = {k: v for k, v in parse_lcov(new_text).items() if k.startswith(prefix)}
    common = sorted(set(base) & set(new))
    if not base or not common:
        return 2, (f"⛔ ortak dosya kıyası: taban lcov'unda {prefix!r} önekli dosya "
                   f"{len(base)}, ortak {len(common)} — kıyaslanamadı"), []

    def uncovered(v):
        return v[0] - v[1]

    bad = [(f, uncovered(base[f]), uncovered(new[f])) for f in common
           if uncovered(new[f]) > uncovered(base[f])]
    deleted = len(set(base) - set(new))
    if bad:
        lines = "; ".join(f"{f} kapsanmayan {b}→{n}" for f, b, n in bad[:10])
        more = f" (+{len(bad) - 10} dosya daha)" if len(bad) > 10 else ""
        return 1, (f"⛔ ortak dosyalarda kapsanmayan satır arttı: {len(bad)}/{len(common)} dosya — "
                   f"{lines}{more}"), bad
    return 0, (f"✅ ortak dosyalarda kapsanmayan satır artmadı ({len(common)} ortak dosya, "
               f"{deleted} silinen dosya hariç)"), []


def load_targets(path=None):
    return json.loads(Path(path or FLOOR_FILE).read_text(encoding="utf-8"))["targets"]


def selftest():
    targets = {"t": {"floor": 80.0, "prefix": "lib/"}}
    ok = "SF:lib/a.dart\nLF:10\nLH:9\nend_of_record\nSF:lib/b.dart\nLF:10\nLH:7\nend_of_record\n"  # 80,0
    low = "SF:lib/a.dart\nLF:10\nLH:9\nend_of_record\nSF:lib/b.dart\nLF:10\nLH:6\nend_of_record\n"  # 75,0
    other = "SF:test/x.dart\nLF:10\nLH:10\nend_of_record\n"
    cases = [
        ("tam tabanda geçer", ok, 0),
        ("tabanın altı kırmızı", low, 1),
        ("başka önek ölçülemedi", other, 2),
        ("boş lcov ölçülemedi", "", 2),
        ("LF=0 ölçülemedi", "SF:lib/a.dart\nLF:0\nLH:0\nend_of_record\n", 2),
    ]
    bad = []
    for ad, text, want in cases:
        got, _ = check("t", text, targets)
        if got != want:
            bad.append(f"{ad}: {got} ≠ {want}")
    if check("yok", ok, targets)[0] != 2:
        bad.append("bilinmeyen hedef 2 vermedi")
    with tempfile.TemporaryDirectory() as d:
        f = Path(d) / "floor.json"
        f.write_text(json.dumps({"targets": targets}), encoding="utf-8")
        if load_targets(f) != targets:
            bad.append("taban dosyası okunamadı")
    if bad:
        print("⛔ öz-test:", *bad, sep="\n  - ")
        return 1
    print("✅ check_coverage öz-testi: eşit=geçer, altı=kırmızı, ölçülemedi=2 (fail-closed)")
    return 0


def main(argv):
    if argv[1:] == ["--selftest"]:
        return selftest()
    base = None
    args = argv[1:]
    if len(args) == 4 and args[2] == "--base":
        base, args = Path(args[3]), args[:2]
    if len(args) != 2:
        print(__doc__)
        return 2
    name, lcov = args[0], Path(args[1])
    if not lcov.is_file():
        print(f"⛔ {name}: {lcov} yok — kapsama ölçülmedi")
        return 2
    targets = load_targets()
    new_text = lcov.read_text(encoding="utf-8", errors="replace")
    code, msg = check(name, new_text, targets)
    print(msg)
    if base is None:
        return code
    if name not in targets:  # check() zaten 2 verdi
        return code
    if not base.is_file():
        print(f"⛔ {name}: taban lcov'u {base} yok — ortak dosya kıyası yapılamadı")
        return 2
    code2, msg2, _ = common_loss(base.read_text(encoding="utf-8", errors="replace"), new_text,
                                 targets[name].get("prefix", "lib/"))
    print(msg2)
    return max(code, code2) if 2 not in (code, code2) else 2


if __name__ == "__main__":
    sys.exit(main(sys.argv))
