#!/usr/bin/env python3
"""OST-211 — H1 integration_test sonuç denetleyicisi (ağsız, cihazsız, yalnız stdlib).

Girdi: `flutter test integration_test --machine` çıktısı (`result.jsonl`) + `meta.json`.
Saf çekirdek: `validate_results(events, meta, expected, expect_commit)`; CLI ince bir sarmalayıcıdır.

Çıkış kodları: 0 yeşil · 1 kırmızı (kural ihlali) · 2 girdi okunamadı/boş/bozuk (yeşil SAYILMAZ) ·
3 hiç sonuç yok (`--latest`: "SONUÇ YOK — D-KT1 bekleniyor"; ASLA "geçti" değil, kırmızı da değil: AYRI durum;
run_gates bunu "kanıt bekliyor" diye ayrı gösterir ve "tüm kapılar yeşil" demez).

Gizlilik (herkese açık depo): çıktı değer YANKILAMAZ (yalnız kural nedeni ve sabit adlar); mutlak yol, ev dizini,
dosya URL'si, makine/kullanıcı adı görülürse KIRMIZI; meta.json'da cihaz yalnız model + işletim sistemi sürümü.
E-posta adresi ve cihaz tanıtıcısı (UDID) da kırmızıdır; klasörde bu iki dosyadan başkası bulunamaz.
Desenler PARÇALARDAN kurulur (kapı kendini yakalamasın; bkz. tools/check_licenses.py local_path_leaks).
"""
import argparse
import getpass
import json
import re
import socket
import sys
from datetime import datetime, timedelta, timezone
from pathlib import Path

# Beklenen suite listesi KODDA sabittir (JSON dosyası değil). En az iki: guitar_course_smoke_test +
# production_main_boot_test. Yeni integration_test dosyası buraya eklenmeden yeşil sayılmaz
# (test_check_integration_result.py dizin ↔ liste eşitliğini denetler).
EXPECTED_SUITES = (
    "integration_test/first_lesson_journey_test.dart",
    "integration_test/guitar_course_smoke_test.dart",
    "integration_test/production_main_boot_test.dart",
)
MIN_EXPECTED_SUITES = 2
SUPPORTED_PROTOCOL_MAJORS = (0,)  # `flutter test --machine` protokolü; bilinmeyen ana sürümde KIRMIZI
NO_RESULT = "SONUÇ YOK — D-KT1 bekleniyor"
EXIT_NO_RESULT = 3  # yeşil de kırmızı da değil: kanıt henüz yok (run_gates ayrı durum olarak gösterir)
# Zaman makullüğü (yalnız dosya denetiminde, saat verilince): ileri tarihli ya da çok eski `finished`,
# "en yeni sonuç" seçimini bozabilir (sonraki gerçek koşular hiç denetlenmez) → KIRMIZI.
EARLIEST_TIME = datetime(2020, 1, 1, tzinfo=timezone.utc)
FUTURE_SLACK = timedelta(minutes=10)
# Cihaz modeli serbest metin olmasın (kişi adı/seri no sızıntısı): bilinen marka/aile ile başlamalı.
# Yeni cihaz ailesi gerekirse buraya eklenir (kırmızı ileti bunu söyler).
DEVICE_MODEL_PREFIXES = ("Pixel", "Galaxy", "iPhone", "iPad", "SM-", "Redmi", "Xiaomi", "OnePlus", "Samsung",
                         "Huawei", "Oppo", "Vivo", "Motorola", "Moto", "Nokia", "Xperia", "Realme", "Honor", "Fairphone")
# Marka/aileden sonra gelebilen harfli sözcükler. Başka sözcük (kişi adı) KIRMIZI; yeni resmî model adı buraya eklenir.
DEVICE_MODEL_WORDS = frozenset(("pro", "max", "plus", "mini", "air", "ultra", "se", "fe", "lite", "note", "tab", "fold",
                                "flip", "edge", "power", "play", "galaxy", "redmi", "neo", "nord", "xl", "generation", "inch",
                                "a", "e", "g", "x", "z", "xr", "xs", "ii", "iii", "iv", "v", "vi", "vii",
                                "tablet", "ce", "mi", "mate", "find", "reno", "gt", "ace", "poco", "razr", "magic", "nova"))
RESULT_FILE = "result.jsonl"
META_FILE = "meta.json"
DEFAULT_EVIDENCE_ROOT = Path(__file__).resolve().parent.parent / "docs" / "evidence" / "integration"
META_KEYS = frozenset(("commit", "dirty", "device", "started", "finished", "flutter"))
DEVICE_KEYS = frozenset(("model", "os"))
MAX_JSON_DEPTH = 60
_EVENT_TYPES = ("start", "allSuites", "suite", "group", "testStart", "testDone", "print", "error", "debug", "done")
# Olay türüne göre teslimde kalan alanlar; listede olmayan tür yalnız type/time ile kalır.
_EVENT_KEYS = {
    "start": ("protocolVersion", "runnerVersion"), "suite": ("suite",), "testStart": ("test",),
    "testDone": ("testID", "result", "skipped", "hidden"), "error": ("testID", "isFailure"),
    "print": ("testID",), "done": ("success",),
}

_HOME_NAMES = "|".join(("Us" + "ers", "ho" + "me"))  # ev dizini kök adları; parçalı yazım kapıyı kendinden korur
_ABS_RE = re.compile("|".join((
    "(?i:/(?:%s)/)" % _HOME_NAMES,                      # ev dizini (unix/macOS/linux), harf duyarsız
    r"(?<![A-Za-z0-9])[A-Za-z]:[\\/]",                  # Windows sürücü yolu
    "(?<![A-Za-z0-9])-(?i:%s)-" % _HOME_NAMES,          # tire-kodlu geçici dizin adı
    "(?i:file:)" + "[/\\\\／]",                          # dosya URL'si (harf duyarsız; ters/tam genişlikli bölü)
    r"(?<![\w.:/\\-])/[^\s/\"'`]+/[^\s/\"'`]+",         # herhangi mutlak yol (en az iki bölüm)
    r"(?<![\w.:/\\-])\\+(?i:%s)\\+" % _HOME_NAMES,       # sürücüsüz ters bölülü ev yolu
    "%%2[fF](?i:%s)%%2[fF]" % _HOME_NAMES,              # yüzde-kodlu ev yolu
    "／(?i:%s)／" % _HOME_NAMES,                         # tam genişlikli bölülü ev yolu
)))
_PERSONAL_RE = re.compile(r"[\w.+-]+(?:@|%40)(?![1-9]x\.)[\w-]+(?:\.[\w-]+)*\.[A-Za-z]{2,}\b|(?<![0-9A-Fa-f])[0-9A-Fa-f]{8}-[0-9A-Fa-f]{16}(?![0-9A-Fa-f])")
_IGNORED_FILES = frozenset((".DS_Store",))
_GENERIC_NAMES = frozenset(("root", "runner", "admin", "localhost", "ubuntu", "github", "docker"))
_SHA_RE = re.compile(r"[0-9a-f]{40}")
_PROTOCOL_RE = re.compile(r"(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)")  # üç parça, yalnız ASCII rakam
_LABEL_RE = re.compile(r"[A-Za-z0-9][A-Za-z0-9 ._()+,-]{0,63}")  # cihaz/sürüm etiketi: yol/ayraç karakteri yok
_OS_RE = re.compile(r"(?:Android|iOS|iPadOS) [0-9]+(?:\.[0-9]+){0,2}(?: \(API [0-9]+\))?")


class InputError(Exception):
    """Girdi okunamadı/boş/bozuk (ileti değer içermez)."""


def _unique_keys(pairs):
    if len({key for key, _ in pairs}) != len(pairs):
        raise InputError("aynı alan iki kez yazılmış")  # ilk değer okunmadan gizlenirdi
    return dict(pairs)


def strict_json(text):
    """json.loads + yinelenen alan ve aşırı iç içelik kırmızı (denetim özyinelidir; çökme yerine neden)."""
    value = json.loads(text, object_pairs_hook=_unique_keys)
    level, depth = [value], 0
    while level:
        depth += 1
        if depth > MAX_JSON_DEPTH:
            raise InputError("JSON çok derin iç içe")
        level = [child for node in level if isinstance(node, (dict, list))
                 for child in (node.values() if isinstance(node, dict) else node)]
    return value


def parse_jsonl(text):
    events = []
    for number, line in enumerate(text.split("\n"), 1):  # splitlines() JSON metnindeki U+2028'i de satır sayardı
        if not line.strip():
            continue
        try:
            event = strict_json(line)
        except InputError as error:
            raise InputError(f"satır {number}: {error}") from None
        except (ValueError, RecursionError):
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


def privacy_errors(events, meta):
    errors = []
    name_re = _machine_name_re()
    for label, node in (("olay", events), ("meta", meta)):
        items = node if (label == "olay" and isinstance(node, list)) else [node]
        path_hits, name_hits, personal_hits, first = 0, 0, 0, None
        for index, item in enumerate(items):
            for text in _strings(item):
                if _ABS_RE.search(text):
                    path_hits += 1
                    first = index if first is None else first
                if _PERSONAL_RE.search(text):
                    personal_hits += 1
                    first = index if first is None else first
                if name_re is not None and name_re.search(text):
                    name_hits += 1
                    first = index if first is None else first
        where = f"{label} #{first + 1}'den başlayarak" if (label == "olay" and first is not None) else label
        if path_hits:
            errors.append(f"gizlilik: mutlak yol, ev dizini ya da dosya URL'si görüldü ({where}; {path_hits} yer) "
                          "— sonuç yazılmadan önce --sanitize ile depo-göreli yapılmalı")
        if personal_hits:
            errors.append(f"gizlilik: e-posta adresi ya da cihaz tanıtıcısı (UDID) görüldü ({where}; {personal_hits} yer)")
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
    if re.search(r"[0-9A-Fa-f]{16,}", re.sub(r"[-.: ]", "", value)):
        return [f"meta {name} cihaz tanıtıcısı (UDID/seri no) gibi görünüyor"]
    if need_digit and not re.search(r"\d", value):
        return [f"meta {name} sürüm numarası içermeli"]
    return []


def _model_errors(value):
    errors = _label_errors("device.model", value)
    if not errors and not value.startswith(DEVICE_MODEL_PREFIXES):
        errors.append("meta device.model bilinen cihaz marka/ailesiyle başlamıyor (kişi adı ya da seri no sızıntısını "
                      "önlemek için izin listesi: DEVICE_MODEL_PREFIXES; yeni aile denetleyiciye eklenir)")
    elif not errors:
        family = max((p for p in DEVICE_MODEL_PREFIXES if value.startswith(p)), key=len)
        for word in re.split(r"[ ._()+,-]+", value[len(family):]):
            if word and word.lower() not in DEVICE_MODEL_WORDS and not (len(word) <= 8 and re.search(r"[0-9]", word)):
                return ["meta device.model resmî model adı değil (tanınmayan sözcük; kişi adı ya da seri no olabilir; "
                        "izin listesi: DEVICE_MODEL_WORDS)"]
    return errors


def _os_errors(value):
    errors = _label_errors("device.os", value, need_digit=True)
    if not errors and not _OS_RE.fullmatch(value):
        errors.append("meta device.os 'Android|iOS|iPadOS <sürüm> [(API n)]' biçiminde olmalı")
    return errors


def meta_errors(meta, expect_commit=None, now=None):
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
        errors += _model_errors(device.get("model"))
        errors += _os_errors(device.get("os"))
    started, finished = _parse_time(meta.get("started")), _parse_time(meta.get("finished"))
    if started is None or finished is None:
        errors.append("meta started/finished saat dilimli ISO-8601 zaman olmalı")
    else:
        if started > finished:
            errors.append("meta started, finished'tan sonra olamaz")
        if now is not None and (finished > now + FUTURE_SLACK or started < EARLIEST_TIME):
            errors.append("meta zamanı makul değil (ileri tarihli finished ya da 2020 öncesi started; H1 saati yanlış olabilir)")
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
        errors.append("tam olarak bir done olayı olmalı" + ("" if finals else " (yok: koşu yarıda kalmış ya da dosya kesilmiş)"))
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
        if (not isinstance(suite, dict) or type(suite.get("id")) is not int
                or not isinstance(suite.get("path"), str)):
            errors.append("bozuk suite olayı (tamsayı id ya da path yok)")
            continue
        if suite["id"] in suites:
            dup_suite = True
        suites[suite["id"]] = suite["path"]
    if dup_suite:
        errors.append("aynı suite kimliği birden çok kez tanımlı")
    if len(set(suites.values())) != len(suites):
        errors.append("aynı suite yolu birden çok suite kimliğiyle tanımlı")
    unlisted = _count(p for p in suites.values() if p not in expected)
    if unlisted:
        errors.append(f"beklenen listede olmayan suite var ({unlisted}) — yeni dosya listeye eklenmeden yeşil sayılmaz")

    tests, start_at, dup_test, skipped_start = {}, {}, False, False
    for index, e in enumerate(events):
        if e.get("type") != "testStart":
            continue
        test = e.get("test")
        if (not isinstance(test, dict) or type(test.get("id")) is not int
                or not isinstance(test.get("name"), str) or not test["name"].strip()):
            errors.append("bozuk testStart olayı (tamsayı test.id ya da boş olmayan test.name yok)")
            continue
        if test["id"] in tests:
            dup_test = True
        tests[test["id"]] = test
        start_at[test["id"]] = index
        metadata = test.get("metadata")
        if not isinstance(metadata, dict) or metadata.get("skip") is not False or metadata.get("skipReason") is not None:
            skipped_start = True  # metadata yok/bozuk de aynı: atlanmadığı KANITLANAMADI
    if dup_test:
        errors.append("aynı test kimliği birden çok kez başlamış")
    if skipped_start:
        errors.append("atlanan (skip) test var ya da test metadata'sı (skip=false, skipReason=null) eksik/bozuk")

    dones, dup_done, unknown_done = {}, False, False
    for index, e in enumerate(events):
        if e.get("type") != "testDone":
            continue
        test_id = e.get("testID")
        if type(test_id) is not int or test_id not in tests or index < start_at[test_id]:
            unknown_done = True  # başlamamış, tamsayı olmayan ya da başlamadan ÖNCE biten test
            continue
        if test_id in dones:
            dup_done = True
        dones[test_id] = e
    if unknown_done:
        errors.append("başlamamış (ya da başlamadan önce biten) bir test için testDone olayı var")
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
    errors += privacy_errors(events, meta)
    try:
        errors += _stream_errors(events, expected if isinstance(expected, (list, tuple)) else ())
    except (TypeError, KeyError, AttributeError, ValueError):  # beklenmedik biçim: çökme değil KIRMIZI
        errors.append("olay akışı beklenmeyen biçimde; denetlenemedi (kırmızı sayılır)")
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


def _pick(node, keys):
    return {k: node[k] for k in keys if k in node} if isinstance(node, dict) else node


def allowed_event(event):
    """Olayı teslim biçimine indirir (izin listesi). `print` iletisi, hata metni, yığın izi, süreç no ve konum
    alanları serbest metindir (cihaz adı, kimlik, adres taşıyabilir): alınmaz. Olayın kendisi ATILMAZ."""
    kind = event.get("type")
    kept = _pick(event, ("type", "time", *(_EVENT_KEYS.get(kind, ()) if isinstance(kind, str) else ())))
    if "suite" in kept:
        kept["suite"] = _pick(kept["suite"], ("id", "platform", "path"))
    if "test" in kept:
        kept["test"] = _pick(kept["test"], ("id", "name", "suiteID", "groupIDs", "metadata"))
        if isinstance(kept["test"], dict) and "metadata" in kept["test"]:
            kept["test"]["metadata"] = _pick(kept["test"]["metadata"], ("skip", "skipReason"))
    return kept


def _fixed_values(event):
    """Teslimde kalan alanların değeri de serbest metin olamaz (suite yolu ve test adı gizlilik kuralındadır)."""
    test, suite = event.get("test"), event.get("suite")
    groups = test.get("groupIDs", []) if isinstance(test, dict) else []
    platform = suite.get("platform", "vm") if isinstance(suite, dict) else "vm"
    return (event.get("type") in _EVENT_TYPES
            and type(event.get("time", 0)) is int
            and isinstance(groups, list) and all(type(g) is int for g in groups)
            and isinstance(platform, str) and re.fullmatch(r"[a-z0-9-]{1,20}", platform) is not None
            and re.fullmatch(r"[0-9]+(\.[0-9]+){1,3}", str(event.get("runnerVersion") or "0.0")) is not None)


def sanitize_text(text, root):
    """Ham jsonl'i depoya girebilir hâle getirir: yalnız izinli alanlar (`allowed_event`), kök yolu depo-göreli.
    Kalan mutlak yollar denetleyicide KIRMIZIdır."""
    root = str(root).rstrip("/\\")
    if not root:
        raise InputError("kök yol boş")
    lines = [json.dumps(_clean(allowed_event(event), root), separators=(",", ":")) for event in parse_jsonl(text)]
    return "\n".join(lines) + "\n"


def _read(path):
    return Path(path).read_text(encoding="utf-8")


def load_file(path, parse):
    """Dosyayı okur; her bozulma türü için AYRI, değer yankılamayan neden verir (O2-100)."""
    try:
        text = _read(path)
    except FileNotFoundError:
        raise InputError(f"{path.name} yok") from None
    except UnicodeDecodeError:
        raise InputError(f"{path.name} bozuk: UTF-8 metin değil") from None
    except OSError:
        raise InputError(f"{path.name} okunamadı") from None
    if not text.strip():
        raise InputError(f"{path.name} boş")
    try:
        return parse(text)
    except InputError as error:
        raise InputError(f"{path.name} bozuk ya da kesilmiş: {error}") from None
    except (ValueError, RecursionError):
        raise InputError(f"{path.name} bozuk ya da kesilmiş: geçerli JSON değil") from None


def extra_files(directory, names):
    return _count(p for p in Path(directory).iterdir() if p.name not in names and p.name not in _IGNORED_FILES)


def audit_dir(directory, expect_commit=None, name_must_match=False):
    directory = Path(directory)
    problems, loaded = [], []
    for name, parse in ((RESULT_FILE, parse_jsonl), (META_FILE, strict_json)):
        try:
            loaded.append(load_file(directory / name, parse))
        except InputError as error:
            problems.append(str(error))
    if problems:
        for problem in problems:
            print(f"FAIL_INTEGRATION_RESULT: {problem} (çıkış 2; yeşil sayılmaz)")
        return 2
    events, meta = loaded
    errors = validate_results(events, meta, expect_commit=expect_commit)
    errors += [e for e in meta_errors(meta, expect_commit, now=datetime.now(timezone.utc)) if "zamanı makul değil" in e]
    if any(allowed_event(event) != event or not _fixed_values(event) for event in events):
        errors.append("sonuçta izinli olmayan alan ya da değer var (serbest metin kişisel veri taşıyabilir); "
                      "tools/h1_integration_run.sh ile üretilmeli")
    extra = extra_files(directory, (RESULT_FILE, META_FILE))
    if extra:
        errors.append(f"sonuç klasöründe fazladan {extra} dosya var; yalnız {RESULT_FILE} ve {META_FILE} aktarılır")
    if name_must_match and not (isinstance(meta, dict) and directory.name == meta.get("commit")):
        errors.append("sonuç klasörünün adı meta commit ile aynı olmalı")
    if errors:
        for error in errors:
            print(f"FAIL_INTEGRATION_RESULT: {error}")
        return 1
    suites, tests = _summary(events)
    print(f"PASS_INTEGRATION_RESULT: suites={suites} tests={tests} commit={meta['commit'][:12]}")
    return 0


def misplaced(root):
    """Kanıt kökünde yanlış yere konmuş sonuç varsa neden metni; yoksa None. Yanlış yerdeki sonuç
    "SONUÇ YOK" diye sessizce geçilmez."""
    root = Path(root)
    if not root.is_dir():
        return "kanıt kökü bir klasör değil" if root.exists() or root.is_symlink() else None
    count = _count(p for p in root.iterdir() if not p.is_dir() and p.suffix in (".json", ".jsonl"))
    return f"kanıt kökünde {count} sonuç dosyası <commit>/ klasörü dışında (sonuç yanlış yerde)" if count else None


def latest_dir(root):
    root = Path(root)
    if not root.is_dir():
        return None
    candidates = [p for p in root.iterdir() if p.is_dir() and not p.name.startswith(".")]
    if not candidates:
        return None

    def rank(path):
        try:
            finished = _parse_time(json.loads(_read(path / META_FILE)).get("finished"))
        except (OSError, ValueError, AttributeError, RecursionError):
            finished = None
        # okunamayan/bozuk meta EN YENİ sayılır: kırmızıyı gizleyemez, denetlenir ve kırmızı olur
        return (1, path.name) if finished is None else (0, finished.timestamp())

    return max(candidates, key=rank)


def _emit_meta(args):
    flag = {"true": True, "false": False}.get(str(args.dirty).lower())
    meta = {"commit": args.commit, "dirty": flag,
            "device": {"model": args.model, "os": args.os},
            "started": args.started, "finished": args.finished, "flutter": args.flutter_version}
    errors = meta_errors(meta) + privacy_errors([], meta)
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
    mode.add_argument("--check-device", action="store_true", help="koşudan ÖNCE --model ve --os değerini denetle")
    parser.add_argument("--evidence-root", type=Path, default=DEFAULT_EVIDENCE_ROOT)
    parser.add_argument("--expect-commit")
    parser.add_argument("--root", type=Path, help="--sanitize: depo kökü (değer yankılanmaz)")
    for name in ("commit", "dirty", "model", "os", "started", "finished", "flutter-version"):
        parser.add_argument("--" + name, default="")
    args = parser.parse_args(argv)

    if args.check_device:
        moment = "2026-01-01T00:00:00Z"
        meta = {"commit": "0" * 40, "dirty": False, "device": {"model": args.model, "os": args.os},
                "started": moment, "finished": moment, "flutter": "0.0.0"}
        errors = meta_errors(meta) + privacy_errors([], meta)
        for error in errors:
            print(f"FAIL_INTEGRATION_RESULT: {error}")
        return 1 if errors else 0
    if args.emit_meta:
        return _emit_meta(args)
    if args.sanitize:
        raw, out = args.sanitize
        try:
            cleaned = load_file(Path(raw), lambda text: sanitize_text(text, args.root if args.root is not None else ""))
        except InputError as error:
            print(f"FAIL_INTEGRATION_RESULT: ham sonuç: {error} (çıkış 2; yeşil sayılmaz)")
            return 2
        Path(out).write_text(cleaned, encoding="utf-8")
        print(f"sanitize tamam: {cleaned.count(chr(10))} olay")
        return 0
    if args.latest:
        stray = misplaced(args.evidence_root)
        if stray:
            print(f"FAIL_INTEGRATION_RESULT: {stray}")
            return 2
        latest = latest_dir(args.evidence_root)
        if latest is None:
            print(NO_RESULT)
            return EXIT_NO_RESULT
        return audit_dir(latest, name_must_match=True)
    return audit_dir(args.result, expect_commit=args.expect_commit)


if __name__ == "__main__":
    sys.exit(main())
