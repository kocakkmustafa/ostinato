#!/usr/bin/env python3
"""Ölü kod kapısı (OST-123 · DEN-KT-28 · K2 "ölü kod 0": kullanılmayan dosya, yalnız-test dosya).

    python3 tools/check_dead_code.py                  # kapı: muafsız ölü dosya / bayat muaf = KIRMIZI
    python3 tools/check_dead_code.py --surum-adayi    # + "silinecek" muaf kaldıysa KIRMIZI (2.0 sürüm adayı)
    python3 tools/check_dead_code.py --arac-cikti DOSYA   # + dart_code_linter bulgusu ⊆ muaf listesi (CI çapraz denetimi)
    python3 tools/check_dead_code.py --root DIR --exempt JSON   # başka ağaç (sabotaj/öz-test)

Ölçüt: `lib/main.dart`'tan `import` / `export` / `part` (koşullu içe aktarmanın TÜM yolları dahil)
grafiğiyle ERİŞİLEMEYEN her `lib/**/*.dart` dosyası ölüdür. Üç tür söylenir: yalnız-test (test/ kullanır),
yalnız-araç (tool/ ya da integration_test/ kullanır), hiçbir yerden (kullanan yok). Bayraklar `const bool`
olduğundan içe aktarmayı koşullamaz: kapalı bayrak arkasındaki kod burada ERİŞİLEBİLİR sayılır (kapalı bayrak
arkası kod payı ayrı bir ölçümdür, OST-123 PR-5). Dosya içi kullanılmayan kod (kullanılmayan dışa aktarım)
bu kapının işi DEĞİL: dart_code_linter `check-unused-code` ile ölçülür (`.github/workflows/dead-code.yml`).

MUAF LİSTESİ `tools/dead_code_exempt.v1.json` (sürümlü). Her girdi ZORUNLU olarak: `yol`, `kategori`
(`2x` = 2.x için kalır, 2.0 paketine girmez, H-8/6 · `silinecek` = bir bilet silecek, geçici), `gerekce`, `bilet`
(OST-nnn), `sona_erme` (hangi koşulda girdi biter). Bayat girdi (dosya yok ya da main'den erişilebilir) KIRMIZIdır:
dosyayı silen ya da bağlayan PR girdiyi de siler. `arac` bloğu CI'da sabitlenen tarama aracının sürümünü taşır
(`dead-code.yml` aynı sürümü kurar; test eşitliği sınar).

KAPSAM: yalnız kök `lib/` taranır; `packages/*/lib` kendi paketinin işidir (bu kapıda DEĞİL). Muaf listesi
yalnız küçülür (`MUAF_TAVAN`); bilet numarasının var/açık olduğu burada DENETLENMEZ (yalnız `OST-nnn` biçimi):
bu, PR gözden geçirmesinin işidir (`/tools/` CODEOWNERS'ta).

KAPI GEVŞEMEZ: muaf eklemek gerekçe + bilet + sona erme koşulu ister, kural ve test bu dosyadadır. Bu kapı yalnız
SIKILAŞTIRIR; mevcut kapılara (kapsama, `coverage:ignore`, değişen satır) dokunmaz.
"""
import argparse
import json
import posixpath
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
EXEMPT = ROOT / "tools" / "dead_code_exempt.v1.json"
ENTRY = "lib/main.dart"
PKG = "ostinato"
CATEGORIES = ("2x", "silinecek")
FIELDS = ("gerekce", "bilet", "sona_erme", "kategori")
TICKET = re.compile(r"^OST-\d+$")
#: `import|export|part ... ;` ifadesi (çok satırlı olabilir; koşullu içe aktarma tek ifadedir).
STATEMENT = re.compile(r"^[ \t]*(?:import|export|part)\b[^;]*;", re.M)
STRING = re.compile(r"""(['"])(.*?)\1""")
#: Kod olmayan bölgeler (içe aktarma sayılmaz): üç tırnaklı dize, blok yorum, tam satır yorumu (`//`, `///`).
TRIPLE = re.compile(r"'''.*?'''|\"\"\".*?\"\"\"", re.S)
BLOCK_COMMENT = re.compile(r"/\*.*?\*/", re.S)
LINE_COMMENT = re.compile(r"^[ \t]*//.*$", re.M)
#: Muaf listesinin EN ÇOK uzunluğu (PR-1a'da 16; OST-123 PR-3 practice_controller'ı silince 15). Liste yalnız
#: küçülür: yeni muaf için bu sabiti yükseltmek bir KOD değişikliğidir (tools/ CODEOWNERS'ta, gözden geçirmede
#: görünür); doğrusu sil ya da bağla. Bir muaf girdisi silinince tavan da o PR'da aşağı çekilir.
#: O2-018 (kurucu kararı §11/9, 2026-12-19): #362 üç üretilmiş köprü girdisini sildi, tavan 15'te kalmıştı; tavan
#: listenin gerçek uzunluğuna iner ve test EŞİTLİK ister (boş yuva kalmaz, her silme tavanı da indirir).
MUAF_TAVAN = 12


class ExemptionFileError(Exception):
    """Muaf listesi okunamıyor/ayrıştırılamıyor: ölçülemeyen = kırmızı (çıkış 2), yeşil DEĞİL."""


def dart_files(root, top):
    base = root / top
    if not base.is_dir():
        return []
    return sorted(p.relative_to(root).as_posix() for p in base.rglob("*.dart"))


def strip_noncode(text):
    """Yorum ve üç tırnaklı dize içindeki sahte `import '...';` ölü dosyayı erişilebilir göstermesin."""
    return LINE_COMMENT.sub("", BLOCK_COMMENT.sub("", TRIPLE.sub("", text)))


def targets(root, rel, text):
    """Bir dosyanın içe aktardığı kök-göreli .dart yolları (dosya varsa)."""
    text = strip_noncode(text)
    out = []
    for stmt in STATEMENT.finditer(text):
        for _q, uri in STRING.findall(stmt.group(0)):
            if not uri.endswith(".dart") or uri.startswith("dart:"):
                continue
            if uri.startswith("package:"):
                if not uri.startswith(f"package:{PKG}/"):
                    continue
                dest = "lib/" + uri[len(f"package:{PKG}/"):]
            elif ":" in uri:
                continue
            else:
                dest = posixpath.normpath(posixpath.join(posixpath.dirname(rel), uri))
            if (root / dest).is_file():
                out.append(dest)
    return out


def read(root, rel):
    return (root / rel).read_text(encoding="utf-8-sig", errors="replace")


def reach(root, starts, universe):
    """`starts`tan içe aktarma grafiğiyle erişilen, `universe` içindeki dosyalar."""
    seen, stack = set(), [s for s in starts if s in universe]
    while stack:
        cur = stack.pop()
        if cur in seen:
            continue
        seen.add(cur)
        for dest in targets(root, cur, read(root, cur)):
            if dest in universe and dest not in seen:
                stack.append(dest)
    return seen


def direct_uses_of_lib(root, top, lib):
    used = set()
    for rel in dart_files(root, top):
        used.update(d for d in targets(root, rel, read(root, rel)) if d in lib)
    return used


def classify(root, lib, reached):
    """ölü dosya → 'yalnız-test' | 'yalnız-araç' | 'hiçbir yerden'."""
    tests = reach(root, sorted(direct_uses_of_lib(root, "test", lib)), lib)
    tools = reach(root, sorted(direct_uses_of_lib(root, "tool", lib) | direct_uses_of_lib(root, "integration_test", lib)), lib)
    kinds = {}
    for rel in lib - reached:
        kinds[rel] = "yalnız-test" if rel in tests else "yalnız-araç" if rel in tools else "hiçbir yerden"
    return kinds


def load_exempt(path):
    try:
        data = json.loads(Path(path).read_text(encoding="utf-8"))
    except (OSError, ValueError) as e:
        raise ExemptionFileError(f"muaf listesi okunamadı ({path}): {e}") from e
    if not isinstance(data, dict) or not isinstance(data.get("muaf"), list):
        raise ExemptionFileError(f"muaf listesi biçimi yanlış ({path}): 'muaf' dizisi yok")
    return data


def check(root, exempt_path):
    """→ (problemler [str], özet {erisilebilir, muafsiz, muaf_2x, muaf_silinecek})."""
    root = Path(root)
    data = load_exempt(exempt_path)
    lib = set(dart_files(root, "lib"))
    reached = reach(root, [ENTRY], lib)
    dead = classify(root, lib, reached)
    problems, valid = [], {}
    arac = data.get("arac") if isinstance(data.get("arac"), dict) else {}
    if not str(arac.get("surum", "")).strip() or not str(arac.get("ad", "")).strip():
        problems.append("muaf listesi: araç sürümü (arac.ad + arac.surum) yok; CI'da sabitlenen tarama aracı yazılmalı")
    if len(data["muaf"]) > MUAF_TAVAN:
        problems.append(f"muaf listesi tavanı aşıldı ({len(data['muaf'])} > {MUAF_TAVAN}): liste yalnız küçülür; "
                        "yeni muaf yerine dosyayı sil ya da bağla (tavanı yükseltmek kod değişikliğidir)")
    elif len(data["muaf"]) < MUAF_TAVAN and Path(exempt_path).resolve() == EXEMPT.resolve():
        # O2-018: gerçek listede boş yuva kalmaz; girdi silen PR tavanı da aynı PR'da indirir.
        problems.append(f"muaf listesi tavanın altında ({len(data['muaf'])} < {MUAF_TAVAN}): girdi silindiyse "
                        "MUAF_TAVAN da aynı PR'da listenin uzunluğuna indirilir (boş yuva yeni muafa kapı bırakır)")
    seen = set()
    for i, e in enumerate(data["muaf"]):
        yol = str(e.get("yol", "")).strip() if isinstance(e, dict) else ""
        if not yol:
            problems.append(f"muaf girdisi #{i + 1}: 'yol' yok")
            continue
        if yol in seen:
            problems.append(f"{yol}: muaf listede birden çok girdi var")
            continue
        seen.add(yol)
        bad = False
        for field in FIELDS:
            if not str(e.get(field, "")).strip():
                problems.append(f"{yol}: muaf girdide '{field}' boş (gerekçe + bilet + sona erme koşulu + kategori zorunlu)")
                bad = True
        if str(e.get("bilet", "")).strip() and not TICKET.match(str(e["bilet"]).strip()):
            problems.append(f"{yol}: 'bilet' OST-nnn biçiminde olmalı ({e['bilet']!r})")
            bad = True
        if str(e.get("kategori", "")).strip() and e["kategori"] not in CATEGORIES:
            problems.append(f"{yol}: 'kategori' {CATEGORIES} içinden biri olmalı ({e['kategori']!r})")
            bad = True
        if yol not in lib:
            problems.append(f"{yol}: bayat muaf — dosya yok (dosyayı silen PR girdiyi de siler)")
        elif yol in reached:
            problems.append(f"{yol}: bayat muaf — dosya main'den erişilebilir (bağlayan PR girdiyi de siler)")
        elif not bad:
            valid[yol] = e["kategori"]
    muafsiz = sorted(rel for rel in dead if rel not in seen)
    for rel in muafsiz:
        problems.append(f"{rel}: ölü dosya ({dead[rel]}) ve muaf listede yok — sil, bağla ya da gerekçeli muaf yaz")
    summary = {
        "erisilebilir": len(reached),
        "muafsiz": muafsiz,
        "muaf_2x": sum(1 for k in valid.values() if k == "2x"),
        "muaf_silinecek": sum(1 for k in valid.values() if k == "silinecek"),
        "olu": len(dead),
        "arac": f"{arac.get('ad', '?')} {arac.get('surum', '?')}",
    }
    return problems, summary


class ToolOutputError(Exception):
    """Araç çıktısı ayrıştırılamıyor: ölçülemeyen = kırmızı (çıkış 2), yeşil DEĞİL."""


# dart_code_linter 4.4.5 `check-unused-files` gerçek çıktısı (CI günlüğünden, #240):
#   "⚠ unused file: <koşucu-kökü>/lib/app/x.dart"  (her bulgu; mutlak yol)
#   "✖ total unused files - 6"                                           (toplam)
TOOL_FINDING = re.compile(r"unused file:\s*(\S+\.dart)\s*$", re.IGNORECASE | re.MULTILINE)
ANSI = re.compile(r"\x1b\[[0-9;?]*[A-Za-z]")
TOOL_TOTAL = re.compile(r"total unused files\s*-\s*(\d+)", re.IGNORECASE)


def _tool_rel(raw, root):
    """Araç yolunu `lib/...` göreli biçime getirir (koşucu mutlak yolu, yerel kök ya da zaten göreli)."""
    raw = raw.replace("\\", "/")
    prefix = Path(root).as_posix().rstrip("/") + "/"
    if raw.startswith(prefix):
        return raw[len(prefix):]
    if raw.startswith("lib/"):
        return raw
    i = raw.find("/lib/")
    return raw[i + 1:] if i >= 0 else raw


def check_tool_output(root, exempt_path, text):
    """İki bağımsız ölçümün çapraz denetimi (OST-123 #240): araç bulgusu ⊆ muaf listesi.

    dart_code_linter yalnız İLK HALKAYI bulur (lib içinde kimsenin içe aktarmadığı dosya); bu betik
    main'den erişilemeyen TÜM kümeyi bulur. Araç bir dosyayı muafsız bulursa (betiğin görmediği bir ölü
    dosya, ya da betiğin yanlış erişilebilir saydığı bir dosya) KIRMIZI. Çıktı beklenen biçimde değilse
    (toplam satırı yok) `ToolOutputError`: ölçülemeyen yeşil sayılmaz."""
    text = ANSI.sub("", text).replace("\r", "\n")  # ilerleme göstergesi/renk kaçışları
    total = TOOL_TOTAL.search(text)
    if total is None:
        raise ToolOutputError("araç çıktısında 'total unused files - N' satırı yok — biçim değişmiş ya da araç çökmüş")
    found = sorted({_tool_rel(m, root) for m in TOOL_FINDING.findall(text)})
    problems = []
    if int(total.group(1)) != len(found):
        problems.append(f"araç {total.group(1)} dosya dedi, çıktıdan {len(found)} ayrıştırıldı — çıktı biçimi değişmiş olabilir (ölçüm doğrulanamadı)")
    listed = {e.get("yol") for e in load_exempt(exempt_path)["muaf"] if isinstance(e, dict)}
    for rel in found:
        if rel not in listed:
            problems.append(f"{rel}: araç kullanılmayan buldu ve muaf listede yok — sil, bağla ya da gerekçeli muaf yaz")
    return problems


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--arac-cikti", default=None, metavar="DOSYA",
                    help="dart_code_linter check-unused-files çıktısı: bulgu ⊆ muaf listesi değilse KIRMIZI "
                         "(çıktı okunamaz/ayrıştırılamazsa çıkış 2)")
    ap.add_argument("--root", default=str(ROOT), help="taranacak ağaç (varsayılan: depo kökü)")
    ap.add_argument("--exempt", default=None, help="muaf listesi (varsayılan: <root>/tools/dead_code_exempt.v1.json)")
    ap.add_argument("--surum-adayi", action="store_true",
                    help="2.0 sürüm adayı kipi: 'silinecek' kategorisinde muaf kaldıysa kırmızı")
    args = ap.parse_args(argv)
    root = Path(args.root).resolve()
    if not (root / ENTRY).is_file():
        # Fail-closed: yanlış --root ya da lib/main.dart yok sessizce yeşil sayılmaz.
        print(f"⛔ ölü kod kapısı: {root / ENTRY} yok — erişilebilirlik ölçülemez (kök yanlış?)")
        return 2
    exempt = Path(args.exempt) if args.exempt else root / "tools" / "dead_code_exempt.v1.json"
    try:
        problems, s = check(root, exempt)
    except ExemptionFileError as e:
        print(f"⛔ ölü kod kapısı: {e}")
        return 2
    if args.surum_adayi and s["muaf_silinecek"]:
        problems.append(f"sürüm adayı: {s['muaf_silinecek']} 'silinecek' muaf kaldı — hepsi silinmeden 2.0 adayı olmaz")
    if args.arac_cikti:
        try:
            text = Path(args.arac_cikti).read_text(encoding="utf-8", errors="replace")
            problems.extend(check_tool_output(root, exempt, text))
        except OSError as e:
            print(f"⛔ ölü kod kapısı: araç çıktısı okunamadı ({args.arac_cikti}): {e}")
            return 2
        except ToolOutputError as e:
            print(f"⛔ ölü kod kapısı: {e}")
            return 2
    if problems:
        print(f"⛔ ölü kod kapısı: {len(problems)} sorun")
        for p in problems:
            print(f"   {p}")
        return 1
    print(f"✅ ölü kod kapısı: {s['erisilebilir']} dosya main'den erişilebilir · {s['olu']} ölü dosyanın hepsi gerekçeli muaf "
          f"(2.x: {s['muaf_2x']}, silinecek: {s['muaf_silinecek']}) · araç {s['arac']}"
          + (" · araç bulgusu ⊆ muaf listesi" if args.arac_cikti else ""))
    return 0


if __name__ == "__main__":
    sys.exit(main())
