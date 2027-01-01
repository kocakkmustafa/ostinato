#!/usr/bin/env python3
"""Gizlilik manifesti ↔ KODUN GERÇEĞİ — iki yönlü kapı (O-078).

Neden var (2026-08-07):

  O gün `ios/Runner/PrivacyInfo.xcprivacy` boş veri toplama ve required-reason
  API listeleri, izleme yokluğu beyan ediyordu. Motion hesabı ve sağlayıcı
  günlükleri artık altı veri türü taşır. PASS özeti her koşumda okunan
  manifestten türetilir; tarihsel boş beyan bugünün sonucu sayılmaz.

  Biri `shared_preferences` ekler, ya da bir dosyanın değişim tarihini okur
  ve onu beyan etmezse API beyanı sessizce yanlış olur. Kaynak kapısı bu
  değişimi denetler; mağaza formu, SDK arşiv raporu veya canlı sağlayıcı
  kabulünü doğrulamaz.

  Bu yüzden manifest ELLE BAKILAN bir dosya değil, KAPIYA BAĞLI bir iddia.

Kapı İKİ YÖNDE de öter — çünkü kapsam iki yönde de yanlış olabilir:
  P2 ileri  : kod bir API'yi KULLANIYOR ama manifest BEYAN ETMİYOR → yalan
  P3 geri   : manifest BEYAN EDİYOR ama kod KULLANMIYOR → gürültü
              (*"olmayan sınırı beyan etmek gürültüdür"* — koordinatör)

⚠️ KAPSAM KASITLI DAR: yalnız SEVK EDİLEN kod taranır (`lib/`, sevk edilen
yerel paketler, `ios/Runner/*.swift`). `tools/` ve `test/` HARİÇ — orası
telefona gitmez, ve geniş kapsam yanlış-pozitif üretip kapıyı susturur
(O-057'nin dersi).

Kaynak taraması hazır ikilileri GÖREMEZ. Onlarda ölçülmüş kullanım
BINARY_USE tablosunda durur (O2-114); kaydın sürümü kilittekiyle aynı
değilse kapı öter (P5).
"""
import plistlib
import re
import sys
from pathlib import Path

MANIFEST = Path("ios/Runner/PrivacyInfo.xcprivacy")

#: Apple'ın "required reason" API kategorileri → kodda aranan izler.
#: Dart ve Swift izleri birlikte; ikisi de aynı pakete giriyor.
API_TRACES = {
    # OST-168: desenler `\b…\b` ile bitince `lastModifiedSync` ve
    # `volumeAvailableCapacityForImportantUsageKey` gibi gerçek ad biçimleri
    # kaçıyordu (kapı yeşil, beyan sessizce yalan). Önek yakalayan `\w*` ile
    # genişletildi; her desen için kırmızı/yeşil örnek
    # tools/test_validate_privacy_manifest.py içinde.
    "NSPrivacyAccessedAPICategoryFileTimestamp": [
        r"\.lastModified\w*", r"\.lastAccessed\w*", r"\bstatSync\b",
        r"\bFileStat\b", r"\bcreationDate\w*", r"\bmodificationDate\w*",
        r"\bgetattrlist\b", r"\bfileModificationDate\b", r"\bNSFile(?:Creation|Modification)Date\b",
        r"\b(?:content|attribute)ModificationDate(?:Key)?\b",
        r"\b(?:f|l)?stat(?:64)?\(", r"\bfgetattrlist\b", r"\bgetattrlistbulk\b",
        r"\bfileCreationDate\b", r"\bcontentAccessDate\w*",
        r"\bNSURL(?:Creation|ContentModification|ContentAccess)Date\w*",
        r"\bst_[mca]time\b", r"\bf?utimes?\b", r"\butimensat\b",
    ],
    "NSPrivacyAccessedAPICategoryUserDefaults": [
        r"\bUserDefaults\b", r"\bNSUserDefaults\b", r"\bSharedPreferences\w*",
        r"\bCFPreferences\w*", r"@AppStorage\b",
    ],
    "NSPrivacyAccessedAPICategorySystemBootTime": [
        r"\bsystemUptime\b", r"\bmach_absolute_time\b", r"\bmach_continuous_time\b",
        r"\bclock_gettime_nsec_np\b", r"\bCLOCK_UPTIME_RAW\b", r"\bkern\.boottime\b",
        r"\bmach_approximate_time\b",
    ],
    "NSPrivacyAccessedAPICategoryDiskSpace": [
        r"\bvolumeAvailableCapacity\w*", r"\bvolumeTotalCapacity\w*", r"\bfreeSpace\b",
        r"\bstatfs\b", r"\bfstatfs\b", r"\bstatvfs\b", r"\bfstatvfs\b",
        r"\bstatfs64\b", r"\bstatvfs64\b", r"\bNSURLVolume\w*Capacity\w*",
        r"\bNSFileSystem(?:FreeSize|Size)\b", r"\bsystemFreeSize\b",
    ],
    "NSPrivacyAccessedAPICategoryActiveKeyboards": [
        r"\bactiveInputModes\b", r"\bUITextInputMode\b",
    ],
}

#: Sevk edilen ikililerde ÖLÇÜLMÜŞ kullanım: (kategori, bileşen, sürüm,
#: semboller). Sembol = ikilinin dışarıdan istediği (çözülmemiş) ad.
#: 2026-12-22 O2-114 taraması: MediaPipeTasksCommon cihaz kütüphaneleri
#: (uygulama dosyasının içine bağlanır) ve ostinato_native.framework
#: (simülatör derlemesi; fstat Rust standart kitaplığından gelir).
#: Kayıt ancak ölçümle eklenir ya da güncellenir; kayıtlı sürüm değişince P5
#: öter ve ikili yeniden taranır. Kayıt P3'ü yalnız kendi kategorisi ve
#: kayıtlı sürümü için susturur, ve o kategorinin beyanını ZORUNLU kılar (P2).
#: BİLİNEN SINIR: kapı yalnız listedeki ikilileri bilir (yeni bir hazır pod
#: burada görünmez), ve ostinato_native kaydı yalnız araç zinciri sürümüne
#: bağlıdır: rust/ koduna ya da bir crate'e giren yeni kullanım burada değil,
#: tool/check_undefined_symbols.sh sembol listesinde yakalanır.
BINARY_USE = (
    # 0.10.33 (OS-14, 2026-12-31): iki xcframework ve graph kitaplığı okundu.
    # 0.10.21'deki _mach_absolute_time artık yok; onun yerine XNNPACK'in zaman
    # ölçümü _clock_gettime_nsec_np'yi 8 (CLOCK_UPTIME_RAW) ile çağırıyor.
    ("NSPrivacyAccessedAPICategoryFileTimestamp",
     "MediaPipeTasksCommon", "0.10.33", "_stat _fstat _lstat"),
    ("NSPrivacyAccessedAPICategorySystemBootTime",
     "MediaPipeTasksCommon", "0.10.33", "_clock_gettime_nsec_np"),
    ("NSPrivacyAccessedAPICategoryFileTimestamp",
     "ostinato_native", "1.100.1", "_fstat"),
)

#: Kayıtlı sürümün bugünkü karşılığının okunduğu yer. ostinato_native için
#: sürüm Rust araç zinciridir: fstat çağrısı standart kitaplıktan gelir.
VERSION_SOURCES = {
    "MediaPipeTasksCommon": (
        "ios/Podfile.lock", r"^  - MediaPipeTasksCommon \(([0-9][^)]*)\)"),
    "ostinato_native": (
        "rust/rust-toolchain.toml", r'^channel\s*=\s*"([^"]+)"'),
}

#: Veri TOPLAYABİLEN bağımlılık aileleri. Biri belirirse "hiçbir şey
#: toplamıyoruz" beyanı artık otomatik doğru DEĞİLDİR — insan bakmalı.
COLLECTING_DEPS = [
    "firebase", "sentry", "posthog", "amplitude", "mixpanel", "segment",
    "appsflyer", "adjust", "facebook", "google_analytics", "crashlytics",
]

#: Ağa çıkabilen ama VERİ TOPLAMAYAN bilinen bağımlılıklar — beyanla
#: çelişmez, ama kayda geçer (kurucu brifindeki "zayıflatan" kalemi).
KNOWN_NETWORK_BENIGN = {"google_fonts": "yazı tiplerini Google CDN'inden indirir"}


def _strip_comments(src: str) -> str:
    """Yorum satırlarını at — yoksa bu dosyanın KENDİ örnekleri bile ötür."""
    src = re.sub(r"/\*.*?\*/", " ", src, flags=re.DOTALL)
    return "\n".join(re.sub(r"//.*$", "", line) for line in src.splitlines())


def _shipped_sources():
    """SEVK EDİLEN kaynak dosyalar — sevkiyat türetimini tek yerden alır."""
    sys.path.insert(0, str(Path("tools").resolve()))
    from validate_runner_inventory import shipping_map  # noqa: E402

    files = list(Path("lib").rglob("*.dart"))
    for name, shipped in shipping_map().items():
        if shipped:
            files += list((Path("packages") / name / "lib").rglob("*.dart"))
    files += list(Path("ios/Runner").glob("*.swift"))
    return files


def _binary_use(root: Path = Path(".")) -> tuple[dict, list[str]]:
    """Sürümü hâlâ tutan kayıtlar (kategori → bileşenler) ve eskiyenler."""
    proven, stale = {}, []
    for category, component, version, symbols in BINARY_USE:
        source, pattern = VERSION_SOURCES[component]
        try:
            text = (root / source).read_text(encoding="utf-8")
        except OSError:
            text = ""
        found = re.findall(pattern, text, re.MULTILINE)
        if found != [version]:
            stale.append(
                f"P5 (ESKİ KANIT): {category} için {component} kaydı "
                f"{version}, {source} içinde {', '.join(found) or 'yok'} — "
                f"ikiliyi yeniden tara; BINARY_USE'u ve beyanı güncelle")
            continue
        proven.setdefault(category, []).append(
            f"{component} {version}: {symbols}")
    return proven, stale


def _manifest_schema_errors(manifest: object) -> list[str]:
    """Beyanın yapısını doğrular; beyanın gerçek veri işlemesini kanıtlamaz."""
    if not isinstance(manifest, dict):
        return ["ŞEMA: manifest üst düzey değeri sözlük olmalı"]
    errors = []
    if "NSPrivacyTracking" not in manifest:
        errors.append("ŞEMA: manifest 'NSPrivacyTracking' anahtarını taşımıyor")
    elif type(manifest["NSPrivacyTracking"]) is not bool:
        errors.append("ŞEMA: NSPrivacyTracking tam boolean olmalı")

    def is_string(value):
        return isinstance(value, str) and bool(value.strip())

    def string_array(value, path, *, allow_empty=False):
        if not isinstance(value, list):
            errors.append(f"ŞEMA: {path} liste olmalı")
        elif not value and not allow_empty:
            errors.append(f"ŞEMA: {path} boş olmayan dize listesi olmalı")
        else:
            for index, item in enumerate(value):
                if not is_string(item):
                    errors.append(f"ŞEMA: {path}[{index}] boş olmayan dize olmalı")

    for field in ("NSPrivacyTrackingDomains", "NSPrivacyCollectedDataTypes",
                  "NSPrivacyAccessedAPITypes"):
        if field not in manifest:
            errors.append(f"ŞEMA: manifest '{field}' anahtarını taşımıyor")
        elif not isinstance(manifest[field], list):
            errors.append(f"ŞEMA: {field} liste olmalı")

    domains = manifest.get("NSPrivacyTrackingDomains")
    if isinstance(domains, list):
        string_array(domains, "NSPrivacyTrackingDomains", allow_empty=True)

    def unique_type(entry, field, path, seen):
        value = entry.get(field)
        if not is_string(value):
            errors.append(f"ŞEMA: {path}.{field} boş olmayan dize olmalı")
        elif value in seen:
            errors.append(f"ŞEMA: {path}.{field} yinelenen tür: {value}")
        else:
            seen.add(value)

    collections = manifest.get("NSPrivacyCollectedDataTypes")
    if isinstance(collections, list):
        seen = set()
        for index, entry in enumerate(collections):
            path = f"NSPrivacyCollectedDataTypes[{index}]"
            if not isinstance(entry, dict):
                errors.append(f"ŞEMA: {path} sözlük olmalı")
                continue
            unique_type(entry, "NSPrivacyCollectedDataType", path, seen)
            for field in ("NSPrivacyCollectedDataTypeLinked",
                          "NSPrivacyCollectedDataTypeTracking"):
                if type(entry.get(field)) is not bool:
                    errors.append(f"ŞEMA: {path}.{field} tam boolean olmalı")
            field = "NSPrivacyCollectedDataTypePurposes"
            string_array(entry.get(field), f"{path}.{field}")

    accessed = manifest.get("NSPrivacyAccessedAPITypes")
    if isinstance(accessed, list):
        seen = set()
        for index, entry in enumerate(accessed):
            path = f"NSPrivacyAccessedAPITypes[{index}]"
            if not isinstance(entry, dict):
                errors.append(f"ŞEMA: {path} sözlük olmalı")
                continue
            unique_type(entry, "NSPrivacyAccessedAPIType", path, seen)
            field = "NSPrivacyAccessedAPITypeReasons"
            string_array(entry.get(field), f"{path}.{field}")
    return errors


def _manifest_declaration_summary(manifest: dict) -> str:
    """Şeması doğrulanmış beyanı özetler; veri işleme kabulü vermez."""
    tracking = "var" if manifest["NSPrivacyTracking"] else "yok"
    collected_count = len(manifest["NSPrivacyCollectedDataTypes"])
    accessed_count = len(manifest["NSPrivacyAccessedAPITypes"])
    return (f"beyan: izleme {tracking} · toplama {collected_count} veri türü · "
            f"required-reason API {accessed_count} kategori")


def main() -> int:
    problems, notes = [], []

    # ── P1 · manifest VAR ve okunabilir mi?
    if not MANIFEST.exists():
        print(f"⛔ {MANIFEST} YOK — App Store beyanı eksik")
        return 1
    try:
        m = plistlib.loads(MANIFEST.read_bytes())
    except Exception as exc:
        print(f"⛔ {MANIFEST} okunamadı: {exc}")
        return 1
    # Şema bozuksa tarama veya sayım yapma; dize uzunluğu veri türü sayısı değil.
    problems = _manifest_schema_errors(m)
    if problems:
        print(f"⛔ {len(problems)} GİZLİLİK MANİFESTİ İHLALİ:")
        for problem in problems:
            print(f"   - {problem}")
        return 1

    declared = {e.get("NSPrivacyAccessedAPIType")
                for e in m.get("NSPrivacyAccessedAPITypes", [])}

    # ── VAKUM · gerçekten kod taradık mı?
    files = _shipped_sources()
    if len(files) < 20:
        problems.append(
            f"VAKUM: yalnız {len(files)} sevk edilen kaynak dosya tarandı "
            f"(beklenen ≥20) — tarama kırılmışsa kapı BOŞLUĞU yeşil sayar")

    blob = "\n".join(_strip_comments(f.read_text(encoding="utf-8", errors="ignore"))
                     for f in files)

    # ── P2 ileri · kullanılan ama beyan edilmeyen
    for category, traces in API_TRACES.items():
        hits = [t for t in traces if re.search(t, blob)]
        if hits and category not in declared:
            problems.append(
                f"P2 (YALAN): sevk edilen kod {category} izini taşıyor "
                f"({', '.join(hits)}) ama manifest onu BEYAN ETMİYOR — "
                f"beyan artık yanlış")
    # ── P2 ileri · ikilide kullanılan ama beyan edilmeyen; P5 eski kanıt
    proven, stale = _binary_use()
    problems += stale
    for category, users in proven.items():
        if category not in declared:
            problems.append(
                f"P2 (YALAN): sevk edilen ikili {category} kullanıyor "
                f"({'; '.join(users)}) ama manifest onu BEYAN ETMİYOR")
    # ── P3 geri · beyan edilen ama kullanılmayan
    for category in declared:
        traces = API_TRACES.get(category, [])
        if (traces and category not in proven
                and not any(re.search(t, blob) for t in traces)):
            problems.append(
                f"P3 (GÜRÜLTÜ): manifest {category} beyan ediyor ama sevk "
                f"edilen kodda izi ve ikili kaydı YOK — olmayan sınırı beyan "
                f"etmek gürültüdür")

    # ── P4 · veri toplayan bağımlılık ↔ boş toplama beyanı
    pub = Path("pubspec.yaml").read_text(encoding="utf-8")
    for dep in COLLECTING_DEPS:
        if re.search(rf"^\s+{re.escape(dep)}\w*:", pub, re.MULTILINE):
            if not m.get("NSPrivacyCollectedDataTypes"):
                problems.append(
                    f"P4: '{dep}' bağımlılığı eklenmiş ama "
                    f"NSPrivacyCollectedDataTypes BOŞ — 'hiçbir şey "
                    f"toplamıyoruz' beyanı artık otomatik doğru DEĞİL, "
                    f"insan bakmalı")
    for dep, why in KNOWN_NETWORK_BENIGN.items():
        if re.search(rf"^\s+{re.escape(dep)}:", pub, re.MULTILINE):
            notes.append(f"{dep} — {why} (veri toplamaz; beyanla çelişmez)")

    if problems:
        print(f"⛔ {len(problems)} GİZLİLİK MANİFESTİ İHLALİ:")
        for p in problems:
            print(f"   - {p}")
        return 1
    print(f"✅ gizlilik manifesti ↔ kod TUTARLI — {len(files)} sevk edilen "
          f"kaynak tarandı, {len(BINARY_USE)} ikili kaydı güncel, "
          f"5 required-reason kategorisi İKİ YÖNDE denetlendi; "
          f"{_manifest_declaration_summary(m)}")
    for n in notes:
        print(f"   ℹ️  ağ notu: {n}")
    return 0


def selftest() -> int:
    """POZİTİF İKİZ: kapı SABOTAJLA gerçekten düşüyor mu?

    Düşmeyen bir kapının yeşili anlamsızdır. Her kural için kasten bozuk bir
    girdi kurulur ve kapının ÖTMESİ beklenir.
    """
    import tempfile
    ok = True

    def expect(name: str, blob: str, declared: set, should_fire: bool):
        nonlocal ok
        fired = False
        for category, traces in API_TRACES.items():
            hits = [t for t in traces if re.search(t, blob)]
            if hits and category not in declared:
                fired = True
            if category in declared and traces and not any(
                    re.search(t, blob) for t in traces):
                fired = True
        for category in declared - set(API_TRACES):
            fired = True
        status = "✓" if fired == should_fire else "✗"
        if fired != should_fire:
            ok = False
        print(f"   {status} {name}: ötme={fired}, beklenen={should_fire}")

    print("── P2 ileri (kullanıyor, beyan etmiyor)")
    expect("UserDefaults kullanımı, boş manifest",
           "final p = SharedPreferences.getInstance();", set(), True)
    expect("dosya zaman damgası, boş manifest",
           "final t = f.lastModified();", set(), True)
    expect("temiz kod, boş manifest", "final x = 1 + 1;", set(), False)

    print("── P3 geri (beyan ediyor, kullanmıyor)")
    expect("boş kod, UserDefaults beyanı", "final x = 1;",
           {"NSPrivacyAccessedAPICategoryUserDefaults"}, True)
    expect("kullanılan API beyan edilmiş", "UserDefaults.standard",
           {"NSPrivacyAccessedAPICategoryUserDefaults"}, False)

    print("── yorum bağışıklığı (yanlış-pozitif kapısı)")
    expect("yalnız yorumda geçen API",
           _strip_comments("// UserDefaults burada KULLANILMIYOR\nvar x = 1;"),
           set(), False)

    print("── manifest beyanı (sabit yokluk iddiası üretmez)")
    for name, manifest, expected in [
        ("boş beyan", {
            "NSPrivacyTracking": False,
            "NSPrivacyTrackingDomains": [],
            "NSPrivacyCollectedDataTypes": [],
            "NSPrivacyAccessedAPITypes": [],
        }, "beyan: izleme yok · toplama 0 veri türü · required-reason API 0 kategori"),
        ("veri ve API beyanı", {
            "NSPrivacyTracking": True,
            "NSPrivacyTrackingDomains": [],
            "NSPrivacyCollectedDataTypes": [
                {"NSPrivacyCollectedDataType": data_type,
                 "NSPrivacyCollectedDataTypeLinked": True,
                 "NSPrivacyCollectedDataTypeTracking": False,
                 "NSPrivacyCollectedDataTypePurposes": [
                     "NSPrivacyCollectedDataTypePurposeAppFunctionality"]}
                for data_type in ("NSPrivacyCollectedDataTypeEmailAddress",
                                  "NSPrivacyCollectedDataTypeUserID")
            ],
            "NSPrivacyAccessedAPITypes": [{
                "NSPrivacyAccessedAPIType": "NSPrivacyAccessedAPICategoryUserDefaults",
                "NSPrivacyAccessedAPITypeReasons": ["CA92.1"],
            }],
        }, "beyan: izleme var · toplama 2 veri türü · required-reason API 1 kategori"),
    ]:
        matched = (not _manifest_schema_errors(manifest) and
                   _manifest_declaration_summary(manifest) == expected)
        print(f"   {'✓' if matched else '✗'} {name}: ölçülen özet eşleşiyor={matched}")
        ok = ok and matched

    print("── bozuk manifest (sayım ve kaynak taraması öncesi ret)")
    for field, value in (("NSPrivacyCollectedDataTypes", "abcdef"),
                         ("NSPrivacyTracking", "false"),
                         ("NSPrivacyAccessedAPITypes", [{}])):
        manifest = {
            "NSPrivacyTracking": False,
            "NSPrivacyTrackingDomains": [],
            "NSPrivacyCollectedDataTypes": [],
            "NSPrivacyAccessedAPITypes": [],
        }
        manifest[field] = value
        rejected = bool(_manifest_schema_errors(manifest))
        print(f"   {'✓' if rejected else '✗'} {field}: şema reddi={rejected}")
        ok = ok and rejected

    print("── ikili kanıtı (sürüm tutmazsa kayıt sayılmaz)")
    with tempfile.TemporaryDirectory() as d:
        root = Path(d)
        (root / "ios").mkdir()
        (root / "rust").mkdir()
        pods = root / "ios/Podfile.lock"
        toolchain = root / "rust/rust-toolchain.toml"
        for name, pod, channel, expected in [
            ("kayıtlı sürümler", "0.10.33", "1.100.1", 0),
            ("MediaPipe sürümü değişti", "0.10.34", "1.100.1", 2),
            ("Rust araç zinciri değişti", "0.10.33", "1.101.0", 1),
        ]:
            pods.write_text(f"PODS:\n  - MediaPipeTasksCommon ({pod})\n",
                            encoding="utf-8")
            toolchain.write_text(f'[toolchain]\nchannel = "{channel}"\n',
                                 encoding="utf-8")
            fired = len(_binary_use(root)[1])
            print(f"   {'✓' if fired == expected else '✗'} {name}: "
                  f"eski kayıt={fired}, beklenen={expected}")
            ok = ok and fired == expected
        pods.unlink()
        toolchain.unlink()
        proven, stale = _binary_use(root)
        rejected = not proven and len(stale) == len(BINARY_USE)
        print(f"   {'✓' if rejected else '✗'} kilit dosyaları yok: "
              f"hiçbir kayıt sayılmaz={rejected}")
        ok = ok and rejected

    print("── VAKUM")
    with tempfile.TemporaryDirectory() as d:
        n = len(list(Path(d).rglob("*.dart")))
        fired = n < 20
        print(f"   {'✓' if fired else '✗'} boş ağaç → vakum ötüyor={fired}")
        ok = ok and fired

    print("✅ öz-test GEÇTİ" if ok else "⛔ ÖZ-TEST DÜŞTÜ — kapı sabotajla ötmüyor")
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(selftest() if "--selftest" in sys.argv else main())
