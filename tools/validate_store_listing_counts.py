#!/usr/bin/env python3
"""OST-209 + YENİ-12: mağaza metnindeki ders/test sayısı, ders sayımının TEK kaynağıyla eşleşmeli.

## Neden var

Mağaza listesi (14 dil) "283 ders ve 7 seviye testi" gibi sayılar taşır. Sayı elle
yazılır; kurs içeriği değişince (ders eklenir/çıkar) metin sessizce eskir ve mağazada
yanlış vaat kalır. Ders sayımının tek kaynağı `tool/count_lessons.py`dir (OST-180, H-19);
bu kapı her koşuda ONDAN hesaplar, burada sabit sayı tutulmaz.

    python3 tools/validate_store_listing_counts.py            # 14 dil gerçek dosyalarla
    python3 tools/validate_store_listing_counts.py --selftest # sabotaj + vakum

## README (YENİ-12)

`README.md` ders/test sayısını elle taşıyamaz: `check_prose` beklenen [toplam ders, toplam test]
dizisini sırayla arar, toplam derse yakın eski sayıyı kırmızı sayar. Ders ve test ayrı yayımlanır
(H-19: tek toplam yazılmaz). Site metni (K-70) bu depoda değil `yulalab-com` deposundadır; orada
elle sayı yazmama kuralı o depoda ayrı bekçi ister (bu PR'a dahil değil).

## Ne okunur

Yalnız SEVK edilen alanlar (kapalı liste; `validate_store_listing_limits.SHIPPED_FIELDS`
ile aynı küme olmak ZORUNDA — yeni sevk alanı sınıflanmamışsa kapı kırmızı).
`$` ile başlayan her anahtar (tarihsel bloklar: $releaseCandidate*, $status, ...) ve
docs/store/*.md OKUNMAZ.

## Kural (dil-bağımsız; sözlük yok)

Sayı olarak yalnız ≥ 3 tamsayılar sayılır (1 ve 2 "bir/iki" gürültüsüdür: ja/ko/zh "1つ",
ar "اختباران" kelime biçimi). Alan → beklenen dizi tablosu `SEQUENCED`:
  promotionalText, shortDescription : [toplam ders, toplam test]
  description                       : [toplam ders, toplam test, kurs başı ders/test...,
                                       seviye-1 ders (kurs sırasıyla)]
1) Beklenen dizi, alandaki ≥3 tamsayılar içinde SIRAYLA alt dizi olmalı (sayı kayarsa,
   eksikse ya da yer değişirse KIRMIZI).
2) Yakın ıskalama: dizili alanda, beklenen bir sayıya (yalnız ≥ NEAR_MIN_EXPECTED olanlara)
   ±NEAR içinde olup HİÇBİR beklenen sayıya eşit olmayan tamsayı KIRMIZI (282, 284, 236 ...).
   Küçük beklenen sayılar (test sayıları 5/7) bandın dışında: ±5 bandı "3 mod" gibi ilgisiz
   küçük sayıları yanlış yakalıyordu (ölçüm: ja description "3モード"); küçük sayıların
   kayması kural 1 ile zaten yakalanır.
3) Dizisiz alanlar (name, subtitle, keywords): ≥3 tamsayı KIRMIZI.
Kör kapı yok: ölçüm boş/sorunluysa, 14'ten az dil dosyası varsa, dizili alanda beklenen
sayı yoksa kırmızı.

Bilinen sınır: beklenen sayı 24'e ±5 yaklaşırsa (örn. seviye-1 kulak dersi 25 olursa)
"24 saat önce iptal" gibi ilgisiz bir 24 kural 2'yi tetikler — bilerek sıkı; o gün sayı
elle gözden geçirilir.
"""
from __future__ import annotations

import copy
import importlib.util
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(Path(__file__).resolve().parent))

import validate_store_listing_limits as limits  # noqa: E402

STORE_DIR = ROOT / "docs" / "store"
README_PATH = ROOT / "README.md"
COUNTER_PATH = ROOT / "tool" / "count_lessons.py"
MIN_LANGUAGES = 14
MIN_CLAIM = 3        # 1 ve 2 gürültü: kelime biçimleri ("bir", "اختباران")
NEAR = 5             # yakın ıskalama bandı
NEAR_MIN_EXPECTED = 20  # bant yalnız bu değer ve üstündeki beklenen sayılara uygulanır

# Alan → beklenen dizi türü. SHIPPED_FIELDS ile aynı küme olmak zorunda.
SEQUENCED = {
    ("appStore", "promotionalText"): "total",
    ("playStore", "shortDescription"): "total",
    (None, "description"): "full",
}
UNSEQUENCED = (
    ("appStore", "name"),
    ("appStore", "subtitle"),
    ("appStore", "keywords"),
)


def load_counter():
    """tool/count_lessons.py (OST-180) — dersin TEK sayım kaynağı."""
    spec = importlib.util.spec_from_file_location("count_lessons_ost180", COUNTER_PATH)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def measure() -> dict:
    """Sayım aracından ölçüm: toplam, kurs başı ve seviye-1 (ders, test)."""
    counter = load_counter()
    base = counter.measure()
    courses = {c: (v["lessons"], v["tests"]) for c, v in base["courses"].items()}
    level1: dict[str, tuple[int, int]] = {}
    for course in courses:
        lessons = tests = 0
        folder = counter.APP / "content" / "v1" / course
        for path in sorted(folder.glob(f"{course}-s1-*.json")):
            if counter.TEST_FILE.search(path.name):
                tests += 1
            else:
                lessons += 1
        level1[course] = (lessons, tests)
    return {
        "total": (base["total"]["lessons"], base["total"]["tests"]),
        "courses": courses,
        "level1": level1,
        "problems": list(base["problems"]),
    }


def expected_sequences(measured: dict) -> dict[str, list[int]]:
    """Beklenen diziler, her koşuda ölçümden; ≥ MIN_CLAIM olmayanlar dizi dışı."""
    total = list(measured["total"])
    per_course = [n for c in measured["courses"].values() for n in c]
    level1_lessons = [measured["level1"][c][0] for c in measured["courses"]]
    full = total + per_course + level1_lessons
    return {
        "total": [n for n in total if n >= MIN_CLAIM],
        "full": [n for n in full if n >= MIN_CLAIM],
    }


def claim_numbers(text: str) -> list[int]:
    return [n for n in (int(m) for m in re.findall(r"\d+", text)) if n >= MIN_CLAIM]


def is_subsequence(expected: list[int], values: list[int]) -> bool:
    it = iter(values)
    return all(any(v == e for v in it) for e in expected)


def field_value(listing: dict, key: tuple) -> str:
    block, name = key
    holder = listing if block is None else listing.get(block, {})
    value = holder.get(name, "") if isinstance(holder, dict) else ""
    return value if isinstance(value, str) else ""


def label_of(key: tuple) -> str:
    return key[1] if key[0] is None else f"{key[0]}/{key[1]}"


# Lehçe çoğul uyumu (yalnız pl): sayı + ders/test adı. 1 -> tekil; son basamak 2-4 ve son iki
# basamak 12-14 DEĞİL -> yalın çoğul (lekcje/testy); diğerleri -> tamlayan çoğul (lekcji/testów).
PL_NOUNS = {"lekcja": ("lekcja", "lekcje", "lekcji"), "test": ("test", "testy", "testów")}
PL_NOUN_RE = re.compile(r"(\d+) (lekcja|lekcje|lekcji|testy|testów|test)(?!\w)")
PL_NOUN_BASE = {"lekcja": "lekcja", "lekcje": "lekcja", "lekcji": "lekcja",
                "test": "test", "testy": "test", "testów": "test"}


def pl_noun_form(n: int, base: str) -> str:
    one, few, many = PL_NOUNS[base]
    if n == 1:
        return one
    if n % 10 in (2, 3, 4) and n % 100 not in (12, 13, 14):
        return few
    return many


def pl_plural_fix(text: str) -> str:
    return PL_NOUN_RE.sub(lambda m: f"{m[1]} {pl_noun_form(int(m[1]), PL_NOUN_BASE[m[2]])}", text)


def pl_plural_errors(text: str, where: str) -> list[str]:
    return [f"{where}: '{m[0]}' Lehçe çoğul biçimi yanlış; '{m[1]} {pl_noun_form(int(m[1]), PL_NOUN_BASE[m[2]])}' olmalı"
            for m in PL_NOUN_RE.finditer(text) if m[2] != pl_noun_form(int(m[1]), PL_NOUN_BASE[m[2]])]


def check_listing(listing: dict, measured: dict, lang: str) -> list[str]:
    errors: list[str] = []
    seqs = expected_sequences(measured)
    for key, kind in SEQUENCED.items():
        expected = seqs[kind]
        values = claim_numbers(field_value(listing, key))
        where = f"{lang}: {label_of(key)}"
        if not values:
            errors.append(f"{where}: sayı bulunamadı (beklenen {expected})")
            continue
        if not is_subsequence(expected, values):
            errors.append(f"{where}: beklenen {expected} sırayla bulunamadı; metinde {values}")
        for v in values:
            if v in expected:
                continue
            for e in expected:
                if e >= NEAR_MIN_EXPECTED and abs(v - e) <= NEAR:
                    errors.append(f"{where}: {v} sayısı beklenen {e}'e yakın ama eşit değil (eski sayı mı?)")
                    break
    if lang == "pl":
        for key in (*SEQUENCED, *UNSEQUENCED):
            errors += pl_plural_errors(field_value(listing, key), f"{lang}: {label_of(key)}")
    for key in UNSEQUENCED:
        values = claim_numbers(field_value(listing, key))
        if values:
            errors.append(f"{lang}: {label_of(key)}: dizisiz alanda ≥{MIN_CLAIM} sayı {values}")
    return errors


def check_measurement(measured: dict) -> list[str]:
    errors = [f"sayım sorunu: {p}" for p in measured.get("problems", [])]
    lessons, tests = measured.get("total", (0, 0))
    if not measured.get("courses") or lessons <= 0 or tests <= 0:
        errors.append("ölçüm BOŞ (kapı kör): sevk edilen kurs/ders bulunamadı")
    for course in measured.get("courses", {}):
        if course not in measured.get("level1", {}) or measured["level1"][course][0] <= 0:
            errors.append(f"seviye-1 ölçümü yok: {course}")
    return errors


def check_field_classification(fields) -> list[str]:
    known = set(SEQUENCED) | set(UNSEQUENCED)
    shipped = set(fields)
    errors = [f"sevk alanı sınıflanmamış: {label_of(k)}" for k in sorted(shipped - known, key=str)]
    errors += [f"sınıflanan alan sevk listesinde yok: {label_of(k)}" for k in sorted(known - shipped, key=str)]
    return errors


def check_prose(text: str, measured: dict, where: str) -> list[str]:
    """YENİ-12: serbest metin (README) ders/test sayısını elle taşıyamaz.

    Beklenen dizi [toplam ders, toplam test] metinde ≥3 tamsayılar içinde sırayla bulunmalı;
    toplam derse ±NEAR içinde ama eşit olmayan tamsayı kırmızı (eski sayı). Başka sayılar
    (duruş dersi, adım, dosya, dil) serbesttir.
    """
    expected = expected_sequences(measured)["total"]
    values = claim_numbers(text)
    if not is_subsequence(expected, values):
        return [f"{where}: beklenen {expected} sırayla bulunamadı; metinde {values}"]
    errors: list[str] = []
    for v in values:
        if v in expected:
            continue
        for e in expected:
            if e >= NEAR_MIN_EXPECTED and abs(v - e) <= NEAR:
                errors.append(f"{where}: {v} sayısı beklenen {e}'e yakın ama eşit değil (eski sayı mı?)")
                break
    return errors


def check_all(listings: dict[str, dict], measured: dict) -> list[str]:
    errors = check_measurement(measured)
    if len(listings) < MIN_LANGUAGES:
        errors.append(f"{len(listings)} dil dosyası bulundu, en az {MIN_LANGUAGES} gerekir (kapı kör olmasın)")
    if errors:
        return errors
    for lang in sorted(listings):
        errors += check_listing(listings[lang], measured, lang)
    return errors


def check_readme(measured: dict) -> list[str]:
    if not README_PATH.is_file():
        return ["README.md yok (kapı kör olmasın)"]
    return check_prose(README_PATH.read_text("utf-8"), measured, "README.md")


def load_listings() -> dict[str, dict]:
    out: dict[str, dict] = {}
    for path in (STORE_DIR / "listing.json", *sorted(STORE_DIR.glob("listing.*.json"))):
        lang = "en" if path.name == "listing.json" else path.name[len("listing."):-len(".json")]
        out[lang] = json.loads(path.read_text("utf-8"))
    return out


def self_test() -> int:
    measured = {
        "total": (283, 7),
        "courses": {"gtr": (235, 5), "ear": (48, 2)},
        "level1": {"gtr": (39, 1), "ear": (24, 1)},
        "problems": [],
    }
    good = {
        "description": "283 a 7 b: 235 a 5 b, 48 a 2 b. L1 (39 a 1 b) (24 a 1 b). 14 gün, 24 saat, 3 mod",
        "appStore": {"name": "X", "subtitle": "1 nota", "promotionalText": "283 a 7 b", "keywords": "k"},
        "playStore": {"shortDescription": "283 a, 7 b"},
    }
    cases: list[tuple[str, bool]] = []

    def red(label, mutate):
        listing = copy.deepcopy(good)
        mutate(listing)
        cases.append((label, bool(check_listing(listing, measured, "t"))))

    cases.append(("temiz sentetik YEŞİL", not check_listing(good, measured, "t")))
    red("toplam 283→284 KIRMIZI", lambda d: d["playStore"].update(shortDescription="284 a, 7 b"))
    red("kurs 235→236 KIRMIZI", lambda d: d.update(description=d["description"].replace("235", "236")))
    red("sayı yok KIRMIZI", lambda d: d["appStore"].update(promotionalText="dersler"))
    red("yer değişimi KIRMIZI", lambda d: d["appStore"].update(promotionalText="7 b 283 a"))
    red("yakın ıskalama 282 KIRMIZI", lambda d: d.update(description=d["description"] + " 282"))
    red("dizisiz alanda sayı KIRMIZI", lambda d: d["appStore"].update(name="X 283"))
    cases.append(("boş ölçüm KIRMIZI (vakum)", bool(check_measurement(
        {"total": (0, 0), "courses": {}, "level1": {}, "problems": []}))))
    cases.append(("13 dil KIRMIZI (vakum)", bool(check_all({f"l{i}": good for i in range(13)}, measured))))
    cases.append(("14 dil YEŞİL", not check_all({f"l{i}": good for i in range(14)}, measured)))
    bad = [name for name, ok in cases if not ok]
    for name, ok in cases:
        print(("✅ " if ok else "⛔ ") + name)
    return 1 if bad else 0


def main() -> int:
    if "--selftest" in sys.argv[1:]:
        return self_test()
    errors = check_field_classification(limits.SHIPPED_FIELDS)
    measured = measure()
    listings = load_listings()
    errors += check_all(listings, measured)
    if not errors:
        errors += check_readme(measured)
    if errors:
        for e in errors:
            print(f"⛔ {e}")
        print(f"⛔ mağaza metni ↔ ders sayımı KIRMIZI: {len(errors)} sorun (tek kaynak: tool/count_lessons.py)")
        return 1
    seqs = expected_sequences(measured)
    print(
        f"✅ mağaza metni + README ↔ ders sayımı: {len(listings)} dil, toplam {measured['total'][0]} ders + "
        f"{measured['total'][1]} test, description {seqs['full']}"
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
