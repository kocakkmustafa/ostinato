#!/usr/bin/env python3
"""Boyut bütçesi kapısı (OST-127, H-36 + ek 1). Yalnız stdlib, AĞSIZ; mağazaya YAZMAZ.

Kural (K6 değişmez; taban T1 = release/1.0.2+11):
  * toplam satırlar   : tavan = T1 × 1,10 (yukarı yuvarlanır)
  * bileşen satırları : tavan = T2 × 1,10 (libapp, libflutter, Rust)
  * donuk satırlar    : tavan = T2 × 1,00 (l10n, poz/kamera yığını)
  * bugün kuralı aşan TOPLAM satır `exceptions[]` kaydıyla taşınır (bilet + gerekçe + tarih);
    istisna tavanı en çok bugünkü T2'dir (+%0) ve yalnız iner (ratchet).
  * Tavanlar kuraldan yeniden hesaplanır; dosyadaki alan eşleşmezse KIRMIZI. Tabana (main'deki
    dosyaya) göre tavan yükseltmek KIRMIZI; tek izin, yeni ve geçerli bir istisna kaydıdır.
  * Ölçüm yok/bozuk/boş → çıkış 2 (yeşil SAYILMAZ). Çıktıda yerel yol/kullanıcı adı yok.

Kullanım:
  python3 tools/check_size_budget.py --baseline tools/size_baseline.v1.json
        [--measurement ölçüm.json] [--base-baseline önceki_taban.json]
  (--measurement yoksa yalnız taban dosyası doğrulanır.)
Çıkış: 0 temiz · 1 ihlal · 2 okunamadı.
"""
import argparse
import datetime
import json
import re
import sys

SCHEMA = 1
KINDS = {"total": "t1x1.10", "component": "t2x1.10", "frozen": "t2x1.00"}
RULES = {"t1x1.10": ("t1_bytes", 110), "t2x1.10": ("t2_bytes", 110), "t2x1.00": ("t2_bytes", 100)}
PLATFORMS = ("android", "ios")
MEASURED_IN = ("ci", "local")
MIN_REASON = 20
DATE_RE = re.compile(r"^\d{4}-\d{2}-\d{2}$")
TICKET_RE = re.compile(r"^OST-\d+$")
RATCHET_PERCENT = 95

# OST-283 (KARAR H-56): kayıtlı yenileme (`renewals[]`) YALNIZ bu satır için. Liste kapı kodunda SABİT
# (testle tam bir öğeye kilitli); tavan artışı = kayıt başına en çok %1 ve PR başına tam bir yeni kayıt.
RENEWABLE_ROWS = ("android.l10n_total",)
RENEWAL_MAX_PERCENT = 1
RENEWAL_FIELDS = ("row", "decision", "ticket", "reason", "date",
                  "previous_bytes", "new_bytes", "ci_run", "ci_job")
DECISION_RE = re.compile(r"^H-\d+$")

# The agreed raises: row -> (ceiling before, ceiling after). Exactly this step passes, once: when it is
# on main, the ceiling before is another one. A test locks the table.
# O2-145: the native library (practice judge, piano keys, voice drills).
# OS-14: the camera library (MediaPipe Tasks 0.10.35), agreed on 2027-01-01.
AGREED_RAISES = {
    "android.libostinato_native_arm64": (254203, 374374),
    "ios.ostinato_native_framework": (543498, 744480),
    "android.pose_camera_stack": (12668833, 13073208),
}


class Unreadable(Exception):
    """Girdi okunamadı/bozuk/boş: yeşil sayılmaz (çıkış 2)."""


def _is_bytes(value):
    return type(value) is int and value > 0


def rule_ceiling(row):
    """Satırın kuraldan hesaplanan tavanı (yukarı yuvarlanır)."""
    field, percent = RULES[row["rule"]]
    base = row[field]
    if not _is_bytes(base):
        raise ValueError(f"{row.get('id')}: {field} yok")
    return -(-base * percent // 100)


def _rows_by_id(baseline):
    return {r["id"]: r for r in baseline.get("rows", [])
            if isinstance(r, dict) and isinstance(r.get("id"), str)}


def _exceptions_by_row(baseline):
    out = {}
    for e in baseline.get("exceptions", []) or []:
        if isinstance(e, dict) and isinstance(e.get("row"), str) and e["row"] not in out:
            out[e["row"]] = e
    return out


def effective_ceiling(baseline, row_id):
    """İstisna kaydı varsa onun tavanı, yoksa kuraldan hesaplanan tavan."""
    row = _rows_by_id(baseline)[row_id]
    exception = _exceptions_by_row(baseline).get(row_id)
    if exception is not None and _is_bytes(exception.get("ceiling_bytes")):
        return exception["ceiling_bytes"]
    return rule_ceiling(row)


def _validate_row(row, seen, problems):
    if not isinstance(row, dict):
        problems.append("ROW_FIELD: satır bir nesne değil")
        return
    rid = row.get("id")
    if not isinstance(rid, str) or not rid:
        problems.append("ROW_FIELD: satırda id yok")
        return
    if rid in seen:
        problems.append(f"DUPLICATE_ROW: {rid} birden çok kez tanımlı")
    seen.add(rid)
    if row.get("platform") not in PLATFORMS:
        problems.append(f"ROW_FIELD: {rid}: platform geçersiz")
    if row.get("measured_in") not in MEASURED_IN:
        problems.append(f"ROW_FIELD: {rid}: measured_in geçersiz")
    kind, rule = row.get("kind"), row.get("rule")
    if kind not in KINDS:
        problems.append(f"BAD_KIND: {rid}: bilinmeyen tür")
    if rule not in RULES:
        problems.append(f"BAD_RULE: {rid}: bilinmeyen kural")
    if kind in KINDS and rule in RULES and KINDS[kind] != rule:
        problems.append(f"KIND_RULE: {rid}: {kind} satırı {KINDS[kind]} kuralını kullanmalı")
    if not _is_bytes(row.get("t2_bytes")):
        problems.append(f"ROW_FIELD: {rid}: t2_bytes pozitif tamsayı olmalı")
    if row.get("t1_bytes") is not None and not _is_bytes(row.get("t1_bytes")):
        problems.append(f"ROW_FIELD: {rid}: t1_bytes boş ya da pozitif tamsayı olmalı")
    if not _is_bytes(row.get("ceiling_bytes")):
        problems.append(f"ROW_FIELD: {rid}: ceiling_bytes pozitif tamsayı olmalı")
    if rule in RULES:
        field, _ = RULES[rule]
        if not _is_bytes(row.get(field)):
            if _is_bytes(row.get("t2_bytes")) or field != "t2_bytes":
                problems.append(f"ROW_FIELD: {rid}: {rule} kuralı için {field} gerekli")
        elif _is_bytes(row.get("ceiling_bytes")) and row["ceiling_bytes"] != rule_ceiling(row):
            problems.append(
                f"CEILING_MISMATCH: {rid}: ceiling_bytes {row['ceiling_bytes']} ≠ kuraldan "
                f"hesaplanan {rule_ceiling(row)} (tavan elle değiştirilemez)")


def _valid_date(text):
    if not isinstance(text, str) or not DATE_RE.match(text):
        return False
    try:
        datetime.date.fromisoformat(text)
    except ValueError:
        return False
    return True


def _validate_exceptions(baseline, rows, problems):
    seen = set()
    for exception in baseline.get("exceptions", []) or []:
        if not isinstance(exception, dict):
            problems.append("EXC_FIELD: istisna kaydı bir nesne değil")
            continue
        rid = exception.get("row")
        label = rid if isinstance(rid, str) else "?"
        if not isinstance(rid, str):
            problems.append("EXC_FIELD: istisnada satır (row) bir metin olmalı")
            continue
        ticket, reason = exception.get("ticket"), exception.get("reason")
        if not isinstance(ticket, str) or not TICKET_RE.match(ticket):
            problems.append(f"EXC_FIELD: {label}: bilet OST-<sayı> biçiminde olmalı")
        if not isinstance(reason, str) or len(reason.strip()) < MIN_REASON:
            problems.append(f"EXC_FIELD: {label}: gerekçe en az {MIN_REASON} karakter olmalı")
        if not _valid_date(exception.get("date")):
            problems.append(f"EXC_FIELD: {label}: tarih YYYY-MM-DD ve gerçek olmalı")
        ceiling = exception.get("ceiling_bytes")
        if not _is_bytes(ceiling):
            problems.append(f"EXC_FIELD: {label}: tavan pozitif tamsayı olmalı")
        if rid in seen:
            problems.append(f"EXC_DUPLICATE: {label}: aynı satır için birden çok istisna")
        seen.add(rid)
        row = rows.get(rid)
        if row is None:
            problems.append(f"EXC_UNKNOWN_ROW: {label}: istisnanın satırı tabanda yok")
            continue
        if row.get("kind") != "total":
            problems.append(f"EXC_KIND: {label}: istisna yalnız toplam satırlara tanınır")
        if _is_bytes(ceiling) and _is_bytes(row.get("t2_bytes")):
            if ceiling > row["t2_bytes"]:
                problems.append(
                    f"EXC_ABOVE_T2: {label}: istisna tavanı {ceiling} bugünkü T2'yi "
                    f"({row['t2_bytes']}) aşıyor (+%0)")
            try:
                if ceiling <= rule_ceiling(row):
                    problems.append(f"EXC_UNNEEDED: {label}: istisna gereksiz, kural tavanı yetiyor")
            except (ValueError, KeyError):
                pass


def _renewals_of(baseline):
    """`renewals` listesi; anahtar yok ya da liste değilse boş (liste olmayanı validate_baseline reddeder)."""
    value = baseline.get("renewals", []) if isinstance(baseline, dict) else []
    return value if isinstance(value, list) else []


def _validate_renewals(baseline, rows, problems):
    """Dosyadaki BÜTÜN yenileme kayıtlarının alan kuralları ve %1 sınırı (yeni/eski ayrımı yok; önceki taban gerekmez)."""
    if "renewals" not in baseline:
        return
    records = baseline["renewals"]
    if not isinstance(records, list):
        problems.append("RENEWAL_FIELD: renewals bir liste olmalı")
        return
    for index, record in enumerate(records, 1):
        label = f"renewals[{index}]"
        if not isinstance(record, dict):
            problems.append(f"RENEWAL_FIELD: {label} bir nesne değil")
            continue
        if set(record) != set(RENEWAL_FIELDS):
            problems.append(f"RENEWAL_FIELD: {label}: alanlar tam olarak {', '.join(RENEWAL_FIELDS)} olmalı")
            continue
        rid = record["row"]
        if not isinstance(rid, str) or rid not in RENEWABLE_ROWS or rid not in rows:
            problems.append(f"RENEWAL_ROW: {label}: yenileme yalnız {', '.join(RENEWABLE_ROWS)} için ve tabanda var olan satıra yapılır")
        if not isinstance(record["decision"], str) or not DECISION_RE.match(record["decision"]):
            problems.append(f"RENEWAL_FIELD: {label}: karar H-<sayı> biçiminde olmalı")
        if not isinstance(record["ticket"], str) or not TICKET_RE.match(record["ticket"]):
            problems.append(f"RENEWAL_FIELD: {label}: bilet OST-<sayı> biçiminde olmalı")
        if not isinstance(record["reason"], str) or len(record["reason"].strip()) < MIN_REASON:
            problems.append(f"RENEWAL_FIELD: {label}: gerekçe en az {MIN_REASON} karakter olmalı")
        if not _valid_date(record["date"]):
            problems.append(f"RENEWAL_FIELD: {label}: tarih YYYY-MM-DD ve gerçek olmalı")
        for field in ("previous_bytes", "new_bytes", "ci_run", "ci_job"):
            if not _is_bytes(record[field]):
                problems.append(f"RENEWAL_FIELD: {label}: {field} pozitif tamsayı olmalı")
        previous, new = record["previous_bytes"], record["new_bytes"]
        if _is_bytes(previous) and _is_bytes(new):
            if new <= previous:
                problems.append(f"RENEWAL_FIELD: {label}: new_bytes {new} previous_bytes {previous} değerinden büyük olmalı")
            elif (new - previous) * 100 > previous * RENEWAL_MAX_PERCENT:
                problems.append(
                    f"RENEWAL_OVER_LIMIT: {label}: artış {new - previous} bayt, önceki değerin "
                    f"%{RENEWAL_MAX_PERCENT}'ini ({previous * RENEWAL_MAX_PERCENT // 100}) aşıyor")


def validate_baseline(baseline):
    """Taban dosyasının iç tutarlılığı. Boş liste = temiz."""
    problems = []
    if not isinstance(baseline, dict) or baseline.get("schema") != SCHEMA:
        return [f"SCHEMA: taban bir nesne olmalı ve schema = {SCHEMA}"]
    rows = baseline.get("rows")
    if not isinstance(rows, list) or not rows:
        return ["SCHEMA: rows boş olamaz"]
    exceptions = baseline.get("exceptions", [])
    if exceptions is not None and not isinstance(exceptions, list):
        return ["SCHEMA: exceptions bir liste olmalı"]
    seen = set()
    for row in rows:
        _validate_row(row, seen, problems)
    _validate_exceptions(baseline, _rows_by_id(baseline), problems)
    _validate_renewals(baseline, _rows_by_id(baseline), problems)
    return problems


def _changed_fields(rid, old, new):
    """Satırın kimlik alanları main'deki taban kaydına göre yalnız SIKILAŞABİLİR.

    platform/kind/rule değişmez; measured_in yalnız local → ci (CI'da okunan satır sayısı
    artar, azalmaz: `local` satırlar CI'da hiç okunmaz); t1_bytes yalnız iner.
    """
    problems = []
    for field in ("platform", "kind", "rule"):
        if old.get(field) != new.get(field):
            problems.append(
                f"ROW_CHANGED: {rid}: {field} {old.get(field)!r} → {new.get(field)!r} değiştirilemez")
    if old.get("measured_in") == "ci" and new.get("measured_in") != "ci":
        problems.append(f"ROW_CHANGED: {rid}: measured_in ci → {new.get('measured_in')!r}: "
                        f"CI'da okunan satır CI dışına alınamaz")
    old_t1, new_t1 = old.get("t1_bytes"), new.get("t1_bytes")
    if _is_bytes(old_t1) and _is_bytes(new_t1) and new_t1 > old_t1:
        problems.append(f"ROW_CHANGED: {rid}: t1_bytes {old_t1} → {new_t1} yükseltilemez")
    return problems


def compare_to_base(base_baseline, baseline):
    """Yeni tabanı main'deki tabanla karşılaştır: kayıtsız tavan artışı KIRMIZI."""
    if base_baseline is None:
        return []
    problems = []
    old_rows, new_rows = _rows_by_id(base_baseline), _rows_by_id(baseline)
    old_exceptions = _exceptions_by_row(base_baseline)
    new_exceptions = _exceptions_by_row(baseline)
    # OST-283: yenileme kayıtları yalnız ekleme; eski kayıtlar bire bir aynı ve aynı sırada; PR başına en çok bir yeni kayıt.
    old_renewals, new_renewal_list = _renewals_of(base_baseline), _renewals_of(baseline)
    added = []
    if len(new_renewal_list) < len(old_renewals):
        problems.append("RENEWAL_REMOVED: eski yenileme kaydı silinemez (renewals[] yalnız ekleme)")
    elif new_renewal_list[:len(old_renewals)] != old_renewals:
        problems.append("RENEWAL_HISTORY_CHANGED: eski yenileme kayıtları bire bir aynı ve aynı sırada olmalı")
    else:
        added = new_renewal_list[len(old_renewals):]
        if len(added) > 1:
            problems.append(f"RENEWAL_COUNT: PR başına tam bir yeni yenileme kaydı; {len(added)} eklendi")
    renewal_used = False
    for rid in old_rows:
        if rid not in new_rows:
            problems.append(f"ROW_REMOVED: {rid}: satır tabandan silinemez")
            continue
        problems += _changed_fields(rid, old_rows[rid], new_rows[rid])
        try:
            old_eff = effective_ceiling(base_baseline, rid)
            new_eff = effective_ceiling(baseline, rid)
        except (ValueError, KeyError):
            problems.append(f"CEILING_RAISED: {rid}: tavan hesaplanamadı")
            continue
        if new_eff <= old_eff:
            continue
        if AGREED_RAISES.get(rid) == (old_eff, new_eff):
            continue
        brand_new_exception = rid in new_exceptions and rid not in old_exceptions
        if brand_new_exception:
            continue  # tek izin: yeni ve (validate_baseline ile) geçerli istisna kaydı
        if (rid in RENEWABLE_ROWS and len(added) == 1 and isinstance(added[0], dict)
                and added[0].get("row") == rid):
            # İkinci izin (H-56): tam bir yeni yenileme kaydı. Alan/%1 kuralları validate_baseline'da.
            renewal_used = True
            record = added[0]
            if record.get("previous_bytes") != old_eff:
                problems.append(
                    f"RENEWAL_PREVIOUS: {rid}: previous_bytes {record.get('previous_bytes')!r} ≠ "
                    f"ana daldaki geçerli tavan {old_eff}")
            if record.get("new_bytes") != new_eff or new_rows[rid].get("t2_bytes") != new_eff:
                problems.append(
                    f"RENEWAL_NEW: {rid}: new_bytes {record.get('new_bytes')!r} yeni t2 "
                    f"{new_rows[rid].get('t2_bytes')!r} ve yeni tavan {new_eff} ile bire bir eşit olmalı")
            continue
        problems.append(
            f"CEILING_RAISED: {rid}: tavan {old_eff} → {new_eff} yükseltildi; "
            f"kayıtsız artış yasak (yeni istisna kaydı gerekir, var olan istisna yükseltilemez)")
    if len(added) == 1 and not renewal_used:
        problems.append("RENEWAL_WITHOUT_RAISE: yeni yenileme kaydı var ama kayıtlı satırın tavanı artmadı")
    return problems


def new_renewals(base_baseline, baseline):
    """Önceki tabana göre EKLENEN yenileme kayıtları (geçmiş bozuksa ya da ekleme yoksa boş)."""
    old, new = _renewals_of(base_baseline), _renewals_of(baseline)
    if len(new) <= len(old) or new[:len(old)] != old:
        return []
    return new[len(old):]


def renewal_exactness(baseline, measurement, records):
    """H-56 şart 3 (PAY YOK) ve E1/E2/O2: yeni kayıt getiren PR'da CI ölçümü new_bytes'a BİRE BİR eşit olmalı.

    Satırın platformunun ölçümünde denetlenir; başka platformun işi yalnız bir bilgi satırı basar.
    → (sorunlar, notlar)
    """
    problems, notes = [], []
    rows = _rows_by_id(baseline)
    informed = False
    for record in records:
        rid = record["row"]
        platform = rows.get(rid, {}).get("platform")
        if measurement["platform"] != platform:
            if not informed:
                notes.append(
                    f"RENEWAL BİLGİ: bire bir eşitlik bu işte DEĞİL, {str(platform).capitalize()} işinde denetlenir "
                    f"({measurement['platform']} ölçümü yalnız yapısal denetimi koşar)")
                informed = True
            continue
        value = measurement["rows"].get(rid)
        if not _is_bytes(value):
            problems.append(
                f"RENEWAL_NOT_MEASURED: {rid}: yeni yenileme kaydı varken {platform} ölçümünde satır yok ya da okunamadı")
        elif value != record["new_bytes"]:
            problems.append(
                f"RENEWAL_NOT_EXACT: {rid}: CI ölçümü {value} ≠ new_bytes {record['new_bytes']} "
                f"(pay yok: bire bir eşit olmalı)")
        else:
            notes.append(f"RENEWAL EXACT {rid} ölçüm={value} new_bytes={record['new_bytes']}")
    return problems, notes


def _check_measurement(measurement):
    if not isinstance(measurement, dict) or measurement.get("schema") != SCHEMA:
        raise Unreadable("ölçüm bir nesne olmalı ve schema = 1")
    if measurement.get("platform") not in PLATFORMS:
        raise Unreadable("ölçümde platform geçersiz")
    rows = measurement.get("rows")
    if not isinstance(rows, dict) or not rows:
        raise Unreadable("ölçümde satır yok (boş ölçüm yeşil sayılmaz)")
    for key, value in rows.items():
        if not isinstance(key, str) or not _is_bytes(value):
            raise Unreadable(f"ölçüm satırı geçersiz: {key!r}")


def evaluate(baseline, measurement):
    """Ölçümü tabana karşı değerlendir → (sorunlar, notlar). Okunamazsa Unreadable."""
    _check_measurement(measurement)
    platform = measurement["platform"]
    measured = measurement["rows"]
    rows = _rows_by_id(baseline)
    problems, notes = [], []
    for rid, row in rows.items():
        if row.get("platform") != platform or row.get("measured_in") != "ci":
            continue
        if rid not in measured:
            problems.append(f"MISSING_ROW: {rid}: ölçümde yok")
            continue
        ceiling = effective_ceiling(baseline, rid)
        value = measured[rid]
        if value > ceiling:
            problems.append(f"EXCEEDS: {rid}: ölçüm {value} > tavan {ceiling} (+{value - ceiling} bayt)")
        elif value * 100 < ceiling * RATCHET_PERCENT:
            notes.append(
                f"RATCHET: {rid}: ölçüm {value}, tavan {ceiling}; tavan düşürülebilir "
                f"(sıkılaştırma serbest)")
    for rid in measured:
        if rid not in rows:
            problems.append(f"UNKNOWN_ROW: {rid}: tabanda kaydı yok (yeni bileşen için önce taban satırı)")
    return problems, notes


def _load_json(path, what):
    try:
        with open(path, encoding="utf-8") as handle:
            return json.load(handle)
    except FileNotFoundError:
        raise Unreadable(f"{what} dosyası yok")
    except (OSError, UnicodeError):
        raise Unreadable(f"{what} dosyası okunamadı")
    except ValueError:
        raise Unreadable(f"{what} dosyası geçerli JSON değil")


def main(argv=None):
    parser = argparse.ArgumentParser(description="Boyut bütçesi kapısı (OST-127)")
    parser.add_argument("--baseline", required=True)
    parser.add_argument("--measurement")
    parser.add_argument("--base-baseline")
    args = parser.parse_args(argv)
    try:
        baseline = _load_json(args.baseline, "taban")
        base_baseline = None
        if args.base_baseline is not None:
            base_baseline = _load_json(args.base_baseline, "önceki taban")
            if (not isinstance(base_baseline, dict) or not isinstance(base_baseline.get("rows"), list)
                    or not _rows_by_id(base_baseline)):
                raise Unreadable("önceki taban geçerli bir taban değil (satırsız/boş karşılaştırma yeşil sayılmaz)")
        measurement_given = args.measurement is not None
        measurement = _load_json(args.measurement, "ölçüm") if measurement_given else None
        problems = validate_baseline(baseline)
        if not problems:
            problems += compare_to_base(base_baseline, baseline)
        notes = []
        if not problems and measurement_given:
            found, notes = evaluate(baseline, measurement)
            problems += found
            if base_baseline is not None:
                added = new_renewals(base_baseline, baseline)
                if added:
                    found, extra_notes = renewal_exactness(baseline, measurement, added)
                    problems += found
                    notes += extra_notes
    except Unreadable as error:
        print(f"OKUNAMADI: {error} (yeşil sayılmaz)", file=sys.stderr)
        return 2
    for note in notes:
        print(note)
    if problems:
        for problem in problems:
            print(f"KIRMIZI {problem}")
        return 1
    scope = "taban dosyası" if not measurement_given else f"{measurement['platform']} ölçümü"
    print(f"BOYUT BÜTÇESİ YEŞİL: {scope}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
