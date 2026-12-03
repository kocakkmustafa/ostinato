#!/usr/bin/env python3
"""OST-211 — H1 integration_test sonuç denetleyicisi (ağsız, cihazsız, yalnız stdlib).

Girdi: `flutter test integration_test --machine` çıktısı (`result.jsonl`) + `meta.json`.
Saf çekirdek: `validate_results(events, meta, expected, expect_commit)`; CLI ince bir sarmalayıcıdır.

Çıkış kodları: 0 yeşil (ya da hiç sonuç yok: "SONUÇ YOK — D-KT1 bekleniyor", ASLA "geçti" değil) ·
1 kırmızı (kural ihlali) · 2 girdi okunamadı/boş/bozuk (yeşil SAYILMAZ).

Gizlilik (herkese açık depo): çıktı değer YANKILAMAZ (yalnız kural nedeni ve sabit adlar); mutlak yol, ev dizini,
dosya URL'si, makine/kullanıcı adı görülürse KIRMIZI; meta.json'da cihaz yalnız model + işletim sistemi sürümü.
Desenler PARÇALARDAN kurulur (kapı kendini yakalamasın; bkz. tools/check_licenses.py local_path_leaks).
"""
import argparse
import getpass
import json
import re
import socket
import sys
from datetime import datetime
from pathlib import Path

# Beklenen suite listesi KODDA sabittir (JSON dosyası değil). En az iki: guitar_course_smoke_test +
# production_main_boot_test. Yeni integration_test dosyası buraya eklenmeden yeşil sayılmaz
# (test_check_integration_result.py dizin ↔ liste eşitliğini denetler).
EXPECTED_SUITES = (
    "integration_test/guitar_course_smoke_test.dart",
    "integration_test/production_main_boot_test.dart",
)
MIN_EXPECTED_SUITES = 2
SUPPORTED_PROTOCOL_MAJORS = (0,)  # `flutter test --machine` protokolü; bilinmeyen ana sürümde KIRMIZI
NO_RESULT = "SONUÇ YOK — D-KT1 bekleniyor"
RESULT_FILE = "result.jsonl"
META_FILE = "meta.json"
DEFAULT_EVIDENCE_ROOT = Path(__file__).resolve().parent.parent / "docs" / "evidence" / "integration"
META_KEYS = frozenset(("commit", "dirty", "device", "started", "finished", "flutter"))
DEVICE_KEYS = frozenset(("model", "os"))
DROPPED_TEST_KEYS = ("url", "root_url", "line", "column", "root_line", "root_column")  # yol taşıyabilir, denetimde gereksiz

_HOME_NAMES = "|".join(("Us" + "ers", "ho" + "me"))  # ev dizini kök adları; parçalı yazım kapıyı kendinden korur
_ABS_RE = re.compile("|".join((
    "(?i:/(?:%s)/)" % _HOME_NAMES,                      # ev dizini (unix/macOS/linux), harf duyarsız
    r"(?<![A-Za-z0-9])[A-Za-z]:[\\/]",                  # Windows sürücü yolu
    "(?<![A-Za-z0-9])-(?i:%s)-" % _HOME_NAMES,          # tire-kodlu geçici dizin adı
    "file:" + "/",                                      # dosya URL'si
    r"(?<![\w.:/\\-])/[^\s/\"'`]+/[^\s/\"'`]+",         # herhangi mutlak yol (en az iki bölüm)
)))
_GENERIC_NAMES = frozenset(("root", "runner", "admin", "localhost", "ubuntu", "github", "docker"))
_SHA_RE = re.compile(r"[0-9a-f]{40}")
_PROTOCOL_RE = re.compile(r"(\d+)\.(\d+)(?:\.(\d+))?")
_LABEL_RE = re.compile(r"[A-Za-z0-9][A-Za-z0-9 ._()+,-]{0,63}")  # cihaz/sürüm etiketi: yol/ayraç karakteri yok


class InputError(Exception):
    """Girdi okunamadı/boş/bozuk (ileti değer içermez)."""


def parse_jsonl(text):
    events = []
    for number, line in enumerate(text.splitlines(), 1):
        if not line.strip():
            continue
        try:
            event = json.loads(line)
        except ValueError:
            raise InputError(f"satır {number} geçerli JSON değil") from None
        if not isinstance(event, dict):
            raise InputError(f"satır {number} bir JSON nesnesi değil")
        events.append(event)
    if not events:
        raise InputError("olay akışı boş")
    return events


def _strings(node):
    if isinstance(node, str):
        yield node
    elif isinstance(node, dict):
        for key, value in node.items():
            yield from _strings(key)
            yield from _strings(value)
    elif isinstance(node, (list, tuple)):
        for item in node:
            yield from _strings(item)


def _machine_name_re():
    names = set()
    for getter in (getpass.getuser, socket.gethostname):
        try:
            value = getter()
        except Exception:  # noqa: BLE001 — kullanıcı/makine adı alınamazsa bu savunma katmanı atlanır
            continue
        if not isinstance(value, str):
            continue
        for candidate in {value, value.split(".")[0]}:
            if len(candidate) >= 4 and candidate.lower() not in _GENERIC_NAMES:
                names.add(candidate)
    if not names:
        return None
    return re.compile("|".join(r"[/\\-]%s[/\\-]" % re.escape(n) for n in sorted(names)), re.IGNORECASE)


def _privacy_errors(events, meta):
    errors = []
    name_re = _machine_name_re()
    for label, node in (("olay", events), ("meta", meta)):
        items = node if (label == "olay" and isinstance(node, list)) else [node]
        path_hits, name_hits, first = 0, 0, None
        for index, item in enumerate(items):
            for text in _strings(item):
                if _ABS_RE.search(text):
                    path_hits += 1
                    first = index if first is None else first
                if name_re is not None and name_re.search(text):
                    name_hits += 1
                    first = index if first is None else first
        where = f"{label} #{first + 1}'den başlayarak" if (label == "olay" and first is not None) else label
        if path_hits:
            errors.append(f"gizlilik: mutlak yol, ev dizini ya da dosya URL'si görüldü ({where}; {path_hits} yer) "
                          "— sonuç yazılmadan önce --sanitize ile depo-göreli yapılmalı")
        if name_hits:
            errors.append(f"gizlilik: makine ya da kullanıcı adı yol parçası olarak görüldü ({where}; {name_hits} yer)")
    return errors


def _parse_time(value):
    if not isinstance(value, str) or not value:
        return None
    text = value[:-1] + "+00:00" if value.endswith("Z") else value
    try:
        moment = datetime.fromisoformat(text)
    except ValueError:
        return None
    return moment if moment.tzinfo is not None else None


def _label_errors(name, value, need_digit=False):
    if not isinstance(value, str) or not value.strip():
        return [f"meta {name} boş ya da metin değil"]
    if not _LABEL_RE.fullmatch(value):
        return [f"meta {name} yalnız harf/rakam/boşluk/. _ ( ) + , - içerebilir (en çok 64 karakter)"]
    if re.search(r"[0-9A-Fa-f]{16,}", value.replace("-", "")):
        return [f"meta {name} cihaz tanıtıcısı (UDID/seri no) gibi görünüyor"]
    if need_digit and not re.search(r"\d", value):
        return [f"meta {name} sürüm numarası içermeli"]
    return []


def meta_errors(meta, expect_commit=None):
    if not isinstance(meta, dict):
        return ["meta bir nesne olmalı"]
    errors = []
    if set(meta) != META_KEYS:
        errors.append("meta alanları tam olarak commit, dirty, device, started, finished, flutter olmalı "
                      "(ek ya da eksik alan; kimlik/yol/makine adı alanı YASAK)")
    commit = meta.get("commit")
    if not isinstance(commit, str) or not _SHA_RE.fullmatch(commit):
        errors.append("meta commit 40 karakterlik küçük harf SHA olmalı")
    elif expect_commit is not None and commit != expect_commit:
        errors.append("meta commit beklenen commit ile eşleşmiyor")
    if expect_commit is not None and (not isinstance(expect_commit, str) or not _SHA_RE.fullmatch(expect_commit)):
        errors.append("beklenen commit 40 karakterlik küçük harf SHA olmalı")
    if meta.get("dirty") is not False:
        errors.append("meta dirty tam olarak false olmalı (kirli ağaçtan koşu kanıt sayılmaz)")
    device = meta.get("device")
    if not isinstance(device, dict):
        errors.append("meta device bir nesne olmalı")
    else:
        if set(device) != DEVICE_KEYS:
            errors.append("meta device yalnız model ve os içermeli (UDID/seri no/ad alanı YASAK)")
        errors += _label_errors("device.model", device.get("model"))
        errors += _label_errors("device.os", device.get("os"), need_digit=True)
    started, finished = _parse_time(meta.get("started")), _parse_time(meta.get("finished"))
    if started is None or finished is None:
        errors.append("meta started/finished saat dilimli ISO-8601 zaman olmalı")
    elif started > finished:
        errors.append("meta started, finished'tan sonra olamaz")
    errors += _label_errors("flutter", meta.get("flutter"))
    return errors


def _expected_errors(expected):
    if not isinstance(expected, (list, tuple)) or not expected:
        return ["beklenen suite listesi boş olamaz"]
    if any(not isinstance(x, str) or not x for x in expected) or len(set(expected)) != len(expected):
        return ["beklenen suite listesi benzersiz, boş olmayan adlardan oluşmalı"]
    if len(expected) < MIN_EXPECTED_SUITES:
        return [f"beklenen suite listesi en az {MIN_EXPECTED_SUITES} suite içermeli"]
    return []


def _count(items):
    return sum(1 for _ in items)


def _stream_errors(events, expected):
    if not isinstance(events, list) or not events:
        return ["olay akışı boş ya da liste değil"]
    if any(not isinstance(e, dict) for e in events):
        return ["olay akışında nesne olmayan öğe var"]
    errors = []

    starts = [e for e in events if e.get("type") == "start"]
    if len(starts) != 1 or events[0].get("type") != "start":
        errors.append("start olayı akışın ilk ve tek başlangıç olayı olmalı")
    else:
        version = starts[0].get("protocolVersion")
        match = _PROTOCOL_RE.fullmatch(version) if isinstance(version, str) else None
        if match is None:
            errors.append("protokol sürümü (protocolVersion) yok ya da bozuk — sessiz kabul yok")
        elif int(match.group(1)) not in SUPPORTED_PROTOCOL_MAJORS:
            errors.append("protokol ana sürümü bilinmiyor (desteklenen ana sürümler: "
                          + ",".join(str(m) for m in SUPPORTED_PROTOCOL_MAJORS) + ") — denetleyici güncellenmeli")

    finals = [e for e in events if e.get("type") == "done"]
    if len(finals) != 1:
        errors.append("tam olarak bir done olayı olmalı")
    elif events[-1] is not finals[0]:
        errors.append("done olayı akışın son olayı olmalı")
    if finals and finals[-1].get("success") is not True:
        errors.append("done olayında success tam olarak true olmalı")

    if any(e.get("type") == "error" for e in events):
        errors.append("akışta error olayı var")

    suites, dup_suite = {}, False
    for e in events:
        if e.get("type") != "suite":
            continue
        suite = e.get("suite")
        if not isinstance(suite, dict) or "id" not in suite or not isinstance(suite.get("path"), str):
            errors.append("bozuk suite olayı (id ya da path yok)")
            continue
        if suite["id"] in suites:
            dup_suite = True
        suites[suite["id"]] = suite["path"]
    if dup_suite:
        errors.append("aynı suite kimliği birden çok kez tanımlı")
    unlisted = _count(p for p in suites.values() if p not in expected)
    if unlisted:
        errors.append(f"beklenen listede olmayan suite var ({unlisted}) — yeni dosya listeye eklenmeden yeşil sayılmaz")

    tests, dup_test, skipped_start = {}, False, False
    for e in events:
        if e.get("type") != "testStart":
            continue
        test = e.get("test")
        if not isinstance(test, dict) or "id" not in test or not isinstance(test.get("name"), str):
            errors.append("bozuk testStart olayı (test.id ya da test.name yok)")
            continue
        if test["id"] in tests:
            dup_test = True
        tests[test["id"]] = test
        metadata = test.get("metadata")
        if isinstance(metadata, dict) and metadata.get("skip") not in (False, None):
            skipped_start = True
    if dup_test:
        errors.append("aynı test kimliği birden çok kez başlamış")
    if skipped_start:
        errors.append("atlanan (skip) test var")

    dones, dup_done, unknown_done = {}, False, False
    for e in events:
        if e.get("type") != "testDone":
            continue
        if e.get("testID") not in tests:
            unknown_done = True
            continue
        if e["testID"] in dones:
            dup_done = True
        dones[e["testID"]] = e
    if unknown_done:
        errors.append("başlamamış bir test için testDone olayı var")
    if dup_done:
        errors.append("bir test için birden çok testDone olayı var")
    unfinished = _count(t for t in tests if t not in dones)
    if unfinished:
        errors.append(f"bitmemiş test var ({unfinished}): testDone olayı yok")
    failed = _count(d for d in dones.values() if d.get("result") != "success")
    if failed:
        errors.append(f"başarısız test var ({failed}): result tam olarak success olmalı (gizli yükleme adımı dahil)")
    if any(d.get("skipped") is not False for d in dones.values()):
        errors.append("atlanan (skipped) test var ya da skipped alanı yok")
    if any(not isinstance(d.get("hidden"), bool) for d in dones.values()):
        errors.append("testDone olayında hidden alanı bool olmalı")

    visible = {}  # suite kimliği → görünür (gizli olmayan) test adları
    orphan = False
    for test_id, done in dones.items():
        if done.get("hidden") is not False:
            continue
        sid = tests[test_id].get("suiteID")
        if sid not in suites:
            orphan = True
            continue
        visible.setdefault(sid, []).append((tests[test_id]["name"], done.get("result")))
    if orphan:
        errors.append("görünür test tanımsız bir suite'e bağlı")
    if any(len({n for n, _ in items}) != len(items) for items in visible.values()):
        errors.append("aynı suite içinde çift test adı var")

    for path in expected:
        ids = [sid for sid, p in suites.items() if p == path]
        if not ids:
            errors.append(f"beklenen suite sonuçta yok: {path}")
            continue
        passed = _count(1 for sid in ids for _, result in visible.get(sid, ()) if result == "success")
        if passed < 1:
            errors.append(f"beklenen suite'te görünür başarılı test yok: {path}")
    if sum(len(v) for v in visible.values()) < max(1, len(expected)):
        errors.append("toplam görünür test sayısı yetersiz (sıfır test yeşil sayılmaz)")
    return errors


def validate_results(events, meta, expected=EXPECTED_SUITES, expect_commit=None):
    """Kural nedenlerinin listesi; boş liste = yeşil. Hiçbir ileti gözlenen değeri yankılamaz."""
    errors = _expected_errors(expected)
    errors += meta_errors(meta, expect_commit)
    errors += _privacy_errors(events, meta)
    errors += _stream_errors(events, expected if isinstance(expected, (list, tuple)) else ())
    return errors


def _summary(events):
    suites = {e["suite"]["id"] for e in events if e.get("type") == "suite" and isinstance(e.get("suite"), dict)}
    hidden = {e.get("testID") for e in events if e.get("type") == "testDone" and e.get("hidden") is not False}
    starts = _count(e for e in events if e.get("type") == "testStart")
    return len(suites), starts - len(hidden)


def _clean(node, root):
    if isinstance(node, str):
        text = node.replace("file://" + root + "/", "").replace(root + "/", "")
        return text.replace(root, ".")
    if isinstance(node, dict):
        return {key: _clean(value, root) for key, value in node.items()}
    if isinstance(node, list):
        return [_clean(item, root) for item in node]
    return node


def sanitize_text(text, root):
    """Ham `--machine` jsonl'i depoya girebilir hâle getirir: kök yolu depo-göreli yapar, yol taşıyabilen
    test alanlarını (url/root_url/line/column…) atar. Kalan mutlak yollar denetleyicide KIRMIZIdır."""
    root = str(root).rstrip("/\\")
    if not root:
        raise InputError("kök yol boş")
    lines = []
    for event in parse_jsonl(text):
        for key in ("test", "suite"):
            if isinstance(event.get(key), dict):
                event[key] = {k: v for k, v in event[key].items() if k not in DROPPED_TEST_KEYS}
        lines.append(json.dumps(_clean(event, root), ensure_ascii=False, separators=(",", ":")))
    return "\n".join(lines) + "\n"


def _read(path):
    return Path(path).read_text(encoding="utf-8")


def audit_dir(directory, expect_commit=None, name_must_match=False):
    directory = Path(directory)
    try:
        events = parse_jsonl(_read(directory / RESULT_FILE))
        meta = json.loads(_read(directory / META_FILE))
    except (OSError, ValueError, InputError):
        print("FAIL_INTEGRATION_RESULT: sonuç ya da meta okunamadı, boş ya da bozuk (çıkış 2; yeşil sayılmaz)")
        return 2
    errors = validate_results(events, meta, expect_commit=expect_commit)
    if name_must_match and not (isinstance(meta, dict) and directory.name == meta.get("commit")):
        errors.append("sonuç klasörünün adı meta commit ile aynı olmalı")
    if errors:
        for error in errors:
            print(f"FAIL_INTEGRATION_RESULT: {error}")
        return 1
    suites, tests = _summary(events)
    print(f"PASS_INTEGRATION_RESULT: suites={suites} tests={tests} commit={meta['commit'][:12]}")
    return 0


def _latest_dir(root):
    root = Path(root)
    if not root.is_dir():
        return None
    candidates = [p for p in root.iterdir() if p.is_dir() and not p.name.startswith(".")]
    if not candidates:
        return None

    def rank(path):
        try:
            finished = _parse_time(json.loads(_read(path / META_FILE)).get("finished"))
        except (OSError, ValueError, AttributeError):
            finished = None
        # okunamayan/bozuk meta EN YENİ sayılır: kırmızıyı gizleyemez, denetlenir ve kırmızı olur
        return (1, path.name) if finished is None else (0, finished.timestamp())

    return max(candidates, key=rank)


def _emit_meta(args):
    flag = {"true": True, "false": False}.get(str(args.dirty).lower())
    meta = {"commit": args.commit, "dirty": flag,
            "device": {"model": args.model, "os": args.os},
            "started": args.started, "finished": args.finished, "flutter": args.flutter_version}
    errors = meta_errors(meta) + _privacy_errors([], meta)
    if errors:
        for error in errors:
            print(f"FAIL_INTEGRATION_RESULT: {error}")
        return 1
    Path(args.emit_meta).write_text(json.dumps(meta, indent=2) + "\n", encoding="utf-8")
    print("meta.json yazıldı")
    return 0


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument("--result", type=Path, help="sonuç klasörü (result.jsonl + meta.json) denetle")
    mode.add_argument("--latest", action="store_true", help="kanıt klasöründeki EN YENİ sonucu denetle; yoksa 'SONUÇ YOK'")
    mode.add_argument("--sanitize", nargs=2, metavar=("HAM", "ÇIKTI"), help="ham jsonl'i depo-göreli yap")
    mode.add_argument("--emit-meta", metavar="ÇIKTI", help="meta.json üret (geçersizse yazmaz)")
    parser.add_argument("--evidence-root", type=Path, default=DEFAULT_EVIDENCE_ROOT)
    parser.add_argument("--expect-commit")
    parser.add_argument("--root", type=Path, help="--sanitize: depo kökü (değer yankılanmaz)")
    for name in ("commit", "dirty", "model", "os", "started", "finished", "flutter-version"):
        parser.add_argument("--" + name, default="")
    args = parser.parse_args(argv)

    if args.emit_meta:
        return _emit_meta(args)
    if args.sanitize:
        raw, out = args.sanitize
        try:
            cleaned = sanitize_text(_read(raw), args.root if args.root is not None else "")
        except (OSError, ValueError, InputError):
            print("FAIL_INTEGRATION_RESULT: ham sonuç okunamadı, boş ya da bozuk (çıkış 2)")
            return 2
        Path(out).write_text(cleaned, encoding="utf-8")
        print(f"sanitize tamam: {cleaned.count(chr(10))} olay")
        return 0
    if args.latest:
        latest = _latest_dir(args.evidence_root)
        if latest is None:
            print(NO_RESULT)
            return 0
        return audit_dir(latest, name_must_match=True)
    return audit_dir(args.result, expect_commit=args.expect_commit)


if __name__ == "__main__":
    sys.exit(main())
