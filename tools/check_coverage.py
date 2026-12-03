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
import re
import subprocess
import sys
import tempfile
from pathlib import Path

FLOOR_FILE = Path(__file__).resolve().parent / "coverage_floor.v1.json"
DIFF_MINIMUM = 80.0  # OST-128: değişen yürütülebilir satırların kapsaması (hedefte `diff_minimum` ile artırılabilir)
_HUNK = re.compile(r"^@@ -\d+(?:,(\d+))? \+(\d+)(?:,(\d+))? @@")
# Lcov'da hiç kaydı olmayan (testlerce yüklenmemiş) dosyada koda SAYILMAYAN satırlar.
_NON_CODE = re.compile(r"^\s*(//.*|[})\];,]*|import .*|export .*|part .*|library .*)$")

# OST-225 (H-29): üretilmiş ileti kimliği haritası. Dosya yalnız const literal tutar (yürütülebilir satır yok),
# bu yüzden lcov'da hiç `SF:` kaydı olmaz ve eklenen her harita girdisi "kapsanmamış" sayılırdı. Kural DAR:
# YALNIZ bu yol, YALNIZ dosya lcov'da kaydı yokken, YALNIZ aşağıdaki iki girdi kalıbına uyan eklenen satırlar
# kod sayılmaz; kapı sayıyı çıktıya açıkça yazar. Kalıplar üreticinin (tool/build_message_ids.py) çıktı
# biçimine bağlı: kaçışlı dizge dilbilgisi, 16 onaltılık kimlik, tek satır; zincirli/sahte satır uymaz.
MSGID_MAP_PATH = "lib/app/app_message_ids.dart"
_STR = r'"(?:[^"\\$]|\\.)*"'  # kaçışsız `$` yok: Dart'ta `${…}` ifade çalıştırır; üretici `$`'ı `\$` yazar
_MAP_ENTRY = re.compile(
    rf'^\s*\({_STR},\s*{_STR}\):\s*"[0-9a-f]{{16}}",?$'                        # ("en", "tr"): "kimlik",
    rf'|^\s*"[0-9a-f]{{16}}":\s*\{{(?:{_STR}:\s*(?:\d+|{_STR})(?:,\s*{_STR}:\s*(?:\d+|{_STR}))*)?\}},?$'  # "kimlik": {...},
)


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
    # OST-128: paket asgarisi (taban kuralının ÜSTÜNE eklenir; taban gevşemez). Alan yoksa uygulanmaz.
    minimum = spec.get("minimum")
    if minimum is not None and pct + 1e-9 < float(minimum):
        return 1, (f"⛔ {name}: kapsama %{pct:.2f} < paket asgarisi %{float(minimum):.2f} "
                   f"({lh}/{lf} satır, {n} dosya) — asgari altı")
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


def parse_da(text):
    """{SF: {satır: isabet}} — kaydı olan dosya DA'sız olsa da anahtar olur (dosya 'bilinir')."""
    files = {}
    cur = None
    for raw in text.splitlines():
        line = raw.strip()
        if line.startswith("SF:"):
            cur = files.setdefault(line[3:], {})
        elif line.startswith("DA:") and cur is not None:
            n, _, hits = line[3:].partition(",")
            hits = hits.split(",")[0]
            cur[int(n)] = cur.get(int(n), 0) + int(hits)
        elif line == "end_of_record":
            cur = None
    return files


def parse_diff(text):
    """{yol: [(satır_no, içerik)]} — `git diff -U0` çıktısındaki EKLENEN satırlar (silinenler yok)."""
    out, path, lines, i = {}, None, text.splitlines(), 0
    while i < len(lines):
        ln = lines[i]
        i += 1
        if ln.startswith("+++ "):
            tgt = ln[4:].strip()
            if tgt.startswith('"b/') and tgt.endswith('"'):  # git özel karakterli yolu tırnaklar
                tgt = tgt[1:-1]
            path = tgt[2:] if tgt.startswith("b/") else None  # /dev/null → silinen dosya
            continue
        m = _HUNK.match(ln)
        if not m or path is None:
            continue
        rem_del = int(m.group(1)) if m.group(1) is not None else 1
        start = int(m.group(2))
        rem_add = int(m.group(3)) if m.group(3) is not None else 1
        no = start
        while (rem_del or rem_add) and i < len(lines):
            body = lines[i]
            i += 1
            if body.startswith("-") and rem_del:
                rem_del -= 1
            elif body.startswith("+") and rem_add:
                out.setdefault(path, []).append((no, body[1:]))
                no += 1
                rem_add -= 1
    return out


def parse_diff_added(text):
    return {p: [n for n, _ in v] for p, v in parse_diff(text).items()}


def diff_coverage(lcov_text, diff_text, prefix, root, minimum):
    """(çıkış_kodu, mesaj) — OST-128: DEĞİŞEN (eklenen) yürütülebilir satırların kapsaması ≥ minimum.

    Yürütülebilir = lcov'da `DA:` kaydı olan satır; diff'te eklenip DA'sı olmayan satır (yorum, `}`,
    bildirim) sayılmaz. Lcov'da hiç kaydı olmayan dosya (hiçbir test yüklememiş; yeni dosya):
    boş/yorum/`}`/import dışındaki eklenen satırlar KAPSANMAMIŞ sayılır (sessiz yeşil yok).
    Yalnız `<root>/<prefix>` altındaki `.dart` dosyaları sayılır; test/ ve başka paket yok sayılır.
    OST-225 (H-29): `MSGID_MAP_PATH` lcov'da kaydı yokken iki harita girdisi kalıbına uyan eklenen satırlar
    kod sayılmaz ve mesajda "app_message_ids.dart: N harita satırı kod sayılmadı" diye açıkça yazılır."""
    da = parse_da(lcov_text)
    base = "" if root in (".", "") else root.rstrip("/") + "/"
    cov = tot = 0
    rows = []
    skipped_map = 0

    for path, added in sorted(parse_diff(diff_text).items()):
        if not path.startswith(base) or not path.endswith(".dart"):
            continue
        rel = path[len(base):]
        if not rel.startswith(prefix):
            continue
        if rel in da:
            code_lines = [(n, da[rel][n] > 0) for n, _ in added if n in da[rel]]
        else:
            if path == MSGID_MAP_PATH:
                entries = [n for n, body in added if _MAP_ENTRY.match(body)]
                skipped_map += len(entries)
                skip = set(entries)
                added = [(n, body) for n, body in added if n not in skip]
            code_lines = [(n, False) for n, body in added if not _NON_CODE.match(body)]
        if not code_lines:
            continue
        c = sum(1 for _, hit in code_lines if hit)
        cov, tot = cov + c, tot + len(code_lines)
        miss = [n for n, hit in code_lines if not hit]
        rows.append((path, c, len(code_lines), miss, rel not in da))
    # Sessiz geçiş yok: sayılmayan harita satırları her çıktıda (yeşil ya da kırmızı) açıkça yazılır.
    note = (f" · {Path(MSGID_MAP_PATH).name}: {skipped_map} harita satırı kod sayılmadı"
            if skipped_map else "")
    if tot == 0:
        return 0, f"✅ değişen yürütülebilir satır yok — değişen satır kapsaması uygulanmadı{note}"
    pct = 100.0 * cov / tot
    if pct + 1e-9 < minimum:
        worst = "; ".join(
            f"{p} {c}/{t}{' (lcov kaydı yok)' if nolcov else ''} kapsanmayan satır {m[:8]}"
            for p, c, t, m, nolcov in rows if c < t)
        return 1, (f"⛔ değişen satır kapsaması %{pct:.2f} < %{minimum:.2f} ({cov}/{tot} satır) — {worst}{note}")
    return 0, (f"✅ değişen satır kapsaması %{pct:.2f} ≥ %{minimum:.2f} "
               f"({cov}/{tot} satır, {len(rows)} dosya){note}")


def git_diff(ref, path):
    """`git diff -U0 <ref>...HEAD -- <path>` metni; git/ref başarısızsa None (fail-closed: 2)."""
    try:
        # Önekler ve yol alıntılama SABİTLENİR: kullanıcının git ayarı (diff.noprefix, mnemonicPrefix,
        # core.quotePath) çıktıyı değiştirip dosyaları sessizce atlatamasın (yerelde yeşil sızıntısı).
        r = subprocess.run(["git", "-c", "core.quotePath=false", "diff", "-U0", "--no-color", "--no-ext-diff",
                            "--src-prefix=a/", "--dst-prefix=b/", f"{ref}...HEAD", "--", path],
                           capture_output=True, text=True, check=False)
    except OSError:
        return None
    return r.stdout if r.returncode == 0 else None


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
    diff_ref = None
    args = argv[1:]
    while len(args) >= 4 and args[2] in ("--base", "--diff"):
        if args[2] == "--base":
            base = Path(args[3])
        else:
            diff_ref = args[3]
        args = args[:2] + args[4:]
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
    if diff_ref is not None and name in targets:
        spec = targets[name]
        root = spec.get("root", ".")
        if not Path(root).is_dir():  # yanlış kök hiçbir dosyayla eşleşmez = sessiz yeşil; fail-closed
            print(f"⛔ {name}: hedefin `root` yolu {root!r} bir dizin değil — değişen satır kapsaması "
                  f"ölçülemedi (depo kökünden koş), yeşil SAYILMAZ")
            return 2
        text = git_diff(diff_ref, root)
        if text is None:
            print(f"⛔ {name}: `git diff {diff_ref}...HEAD` alınamadı (taban bulunamadı / sığ klon) — "
                  f"değişen satır kapsaması ölçülemedi, yeşil SAYILMAZ")
            return 2
        dcode, dmsg = diff_coverage(new_text, text, spec.get("prefix", "lib/"), root,
                                    float(spec.get("diff_minimum", DIFF_MINIMUM)))
        print(dmsg)
        code = 2 if 2 in (code, dcode) else max(code, dcode)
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
