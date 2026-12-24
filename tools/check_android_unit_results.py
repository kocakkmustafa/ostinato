#!/usr/bin/env python3
"""OST-129 — Android JVM birim testi (Gradle `testDebugUnitTest`) sonuç denetleyicisi. Ağsız, Gradle'sız, yalnız stdlib.

Neden var: Gradle test kaynağını bulamazsa/filtrelenirse "NO-SOURCE" ile BAŞARIYLA biter ve hiç XML üretmez; 189 testin
sessizce 0'a düşmesi yeşil görünürdü. Bu denetleyici CI'da Gradle adımından SONRA koşar ve üç eşliği zorlar:

  kaynak (src/test/**/*.kt `@Test` sayısı)  ==  PİN (EXPECTED_TESTS)  ==  JUnit XML (testcase sayısı)

Modlar (en az biri şart; varsayılan sonuç konumu YOK, yol argümanla verilir):
  --results-dir <dizin>   JUnit XML dizini (CI: build/app/test-results/testDebugUnitTest)
  --check-sources         kaynak ↔ pin eşliği (run_gates py kümesi; Gradle gerekmez)
  --check-workflow        checks.yml `android-release-build` işinde iki adımın bağlı olduğunu ve gevşetilmediğini denetler

Çıkış: 0 yeşil · 1 kırmızı (kural ihlali; bozuk XML dahil) · 2 girdi yok (dizin yok / hiç XML yok: YEŞİL SAYILMAZ).
Çıktı mutlak yol yankılamaz (yalnız dosya/sınıf adı).

Yeni test eklemek/silmek: EXPECTED_TESTS'i AYNI değişiklikte güncelle (gevşetme değil, bilinçli sayım: kırmızı ileti hangi sınıf olduğunu söyler).
"""
import argparse
import re
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PACKAGE = "com.yulalab.ostinato"
TEST_SOURCE_DIR = "android/app/src/test/kotlin/com/yulalab/ostinato"
WORKFLOW = ".github/workflows/checks.yml"
JOB = "android-release-build"
# android/build.gradle.kts kök build dizinini `../../build` (= <depo>/build) yapar, :app → <depo>/build/app
# (CI'ın appbundle yolu da build/app/outputs/...). Bu yüzden sonuçlar android/app/build altında DEĞİL.
RESULTS_DIR_IN_CI = "build/app/test-results/testDebugUnitTest"

# PİN (kodda sabit; JSON değil): sınıf → test sayısı. Toplam 189 (2026-12-24, O2-116; O2-065 ile 187 idi).
EXPECTED_TESTS = {
    "PracticeAudioArbiterTest": 53,
    "AndroidVideoPermitBridgeCoreTest": 21,
    "AudioCaptureCloseTest": 21,
    "PracticeDuplexCaptureTest": 23,
    "CaptureClockTest": 19,
    "CaptureClockReplayTest": 8,
    "RecordBufferTest": 2,
    "RoutedDeviceWatchTest": 4,
    "EngineChannelHandlerOwnershipTest": 6,
    "PracticeAudioArbiterChannelVendorIntegrationTest": 2,
    "MidiInputTest": 22,
    "BluetoothKeyboardsTest": 6,
    "AppVersionChannelTest": 2,
    "MetronomeStreamTest": 4,
}


def _fq(cls):
    return f"{PACKAGE}.{cls}"


# ── JUnit XML ────────────────────────────────────────────────────────────────
def _collect(results_dir):
    """(hatalar, girdi_yok_mu, toplam_testcase). Girdi yok = dizin yok ya da hiç XML yok."""
    results_dir = Path(results_dir)
    if not results_dir.is_dir():
        return ["sonuç dizini yok (Gradle testleri koşmadı mı?)"], True, 0
    files = sorted(results_dir.glob("*.xml"))
    if not files:
        return ["hiç JUnit XML yok: Gradle 0 test koşmuş (NO-SOURCE) ya da hiç koşmamış"], True, 0
    errors = []
    counts = {}            # sınıf (tam ad) → testcase sayısı
    bad_cases = {}         # sınıf → [failure/error/skipped açıklamaları]
    seen_suites = {}
    seen_cases = set()
    for path in files:
        try:
            root = ET.parse(path).getroot()
        except (ET.ParseError, OSError) as error:
            errors.append(f"{path.name}: XML okunamadı/bozuk ({type(error).__name__})")
            continue
        suites = [root] if root.tag == "testsuite" else list(root.iter("testsuite"))
        if not suites:
            errors.append(f"{path.name}: <testsuite> yok")
            continue
        for suite in suites:
            name = suite.get("name") or ""
            if name in seen_suites:
                errors.append(f"{name}: aynı sınıf iki XML'de ({seen_suites[name]}, {path.name}); pine çift sayılamaz")
            seen_suites[name] = path.name
            cases = suite.findall("testcase")
            nfail = sum(len(c.findall("failure")) > 0 for c in cases)
            nerr = sum(len(c.findall("error")) > 0 for c in cases)
            nskip = sum(len(c.findall("skipped")) > 0 for c in cases)
            for attr, actual in (("tests", len(cases)), ("failures", nfail), ("errors", nerr), ("skipped", nskip)):
                declared = suite.get(attr)
                if declared is None or not declared.isdigit() or int(declared) != actual:
                    errors.append(f"{name}: <testsuite {attr}=…> ({declared!r}) testcase içeriğiyle ({actual}) uyuşmuyor")
            for case in cases:
                cls = case.get("classname") or ""
                key = (cls, case.get("name") or "")
                if key in seen_cases:
                    errors.append(f"{cls}: aynı test adı iki kez raporlanmış ({key[1]})")
                seen_cases.add(key)
                counts[cls] = counts.get(cls, 0) + 1
                for kind, tag in (("failure", "failure"), ("error", "error"), ("skipped", "skipped")):
                    if case.find(tag) is not None:
                        bad_cases.setdefault(cls, []).append(f"{kind}: {key[1]}")
    for cls, items in sorted(bad_cases.items()):
        errors.append(f"{cls}: {len(items)} test düşük/atlanmış ({'; '.join(items[:3])}{' …' if len(items) > 3 else ''})")
    expected = {_fq(c): n for c, n in EXPECTED_TESTS.items()}
    for cls, want in expected.items():
        got = counts.get(cls)
        if got is None:
            errors.append(f"{cls}: sonuçta YOK (pin {want} test)")
        elif got != want:
            errors.append(f"{cls}: {got} test koştu, pin {want} (sayım kaydı: pini bilinçli güncelle)")
    for cls in sorted(set(counts) - set(expected)):
        errors.append(f"{cls}: pinde olmayan sınıf ({counts[cls]} test); EXPECTED_TESTS'e eklenmeli")
    return errors, False, sum(counts.values())


def check_results(results_dir):
    return _collect(results_dir)[0]


# ── Kaynak ↔ pin ─────────────────────────────────────────────────────────────
_BLOCK_COMMENT = re.compile(r"/\*.*?\*/", re.S)
_LINE_COMMENT = re.compile(r"//[^\n]*")
_TEST = re.compile(r"(?<![\w@])@(?:org\.junit\.)?Test\b")
_SKIP_ANNOTATION = re.compile(r"(?<![\w@])@(Ignore|Disabled)\b")


def _code(text):
    return _LINE_COMMENT.sub("", _BLOCK_COMMENT.sub("", text))


def check_sources(test_dir):
    test_dir = Path(test_dir)
    if not test_dir.is_dir():
        return ["test kaynak dizini yok"]
    errors = []
    found = {}
    for path in sorted(test_dir.rglob("*.kt")):
        code = _code(path.read_text(encoding="utf-8"))
        n = len(_TEST.findall(code))
        stem = path.stem
        if _SKIP_ANNOTATION.search(code):
            errors.append(f"{stem}: @Ignore/@Disabled var (atlanan test yasak)")
        if n == 0 and not stem.endswith("Test"):
            continue
        found[stem] = n
        if stem not in EXPECTED_TESTS:
            errors.append(f"{stem}: pinde olmayan test dosyası ({n} @Test); EXPECTED_TESTS'e eklenmeli")
            continue
        if not re.search(rf"\bclass\s+{re.escape(stem)}\b", code):
            errors.append(f"{stem}: dosya kendi adındaki sınıfı tanımlamıyor (JUnit sınıf adı ↔ pin eşleşmez)")
        if n != EXPECTED_TESTS[stem]:
            errors.append(f"{stem}: kaynakta {n} @Test, pin {EXPECTED_TESTS[stem]}")
    for cls in EXPECTED_TESTS:
        if cls not in found:
            errors.append(f"{cls}: pinde var ama kaynak dosyası yok")
    return errors


# ── Workflow bağlantısı ──────────────────────────────────────────────────────
def _uncomment(text):
    return "\n".join(ln for ln in text.splitlines() if not ln.lstrip().startswith("#")) + "\n"


def _job_block(text, job):
    m = re.search(rf"^  {re.escape(job)}:\n(.*?)(?=^  [A-Za-z0-9_-]+:\n|\Z)", text, re.M | re.S)
    return m.group(1) if m else None


def _steps(job_text):
    parts = re.split(r"(?m)^(?=      - )", job_text)
    return [p for p in parts if p.startswith("      - ")]


_IF_KEY = re.compile(r"(?m)^\s*(?:-\s+)?['\"]?if['\"]?\s*:")
_COE = re.compile(r"continue-on-error\s*:\s*(?!false\b)\S")
_SWALLOW = (
    (re.compile(r"\|\|"), "`||` (|| true / hata yutma)"),
    (re.compile(r";\s*(?:true|exit\s+0|:)(?=\s|$)"), "`; true` / `; exit 0` (hata yutma)"),
    (re.compile(r"\bset\s+\+e\b"), "`set +e` (hata yutma)"),
    (re.compile(r"\|\s*(?:cat|tee|true)\b"), "boru ile çıkış kodu maskeleme (| cat / | tee / | true)"),
    (re.compile(r"(?m)^\s*(?:-\s+)?shell\s*:"), "özel `shell:` (-e/pipefail kalkabilir)"),
    (re.compile(r"(?<![\w-])-x\s+\S+"), "Gradle `-x` ile görev dışlama"),
    (re.compile(r"--exclude-task|--dry-run|--tests\b|--offline"), "Gradle filtre/dışlama/kuru koşu bayrağı"),
)


_BUILD_OR_TEST = re.compile(r"flutter\s+(?:build|test)\b|appbundle|:app:|\bassemble\w*|\bbundle\w*|testDebugUnitTest")
INIT_SCRIPT = "tools/ci_resolve_all.init.gradle.kts"
_INIT_FORBIDDEN = (
    (re.compile(r"\brunCatching\b"), "`runCatching` (hata yutma)"),
    (re.compile(r"\btry\b|\bcatch\b"), "`try`/`catch` (hata yutma)"),
    (re.compile(r"(?i)lenient"), "`lenient` çözme (çözülemeyeni sessizce atlar)"),
    (re.compile(r"isTransitive\s*=\s*false"), "`isTransitive = false` (geçişli bağımlılıklar çözülmez)"),
    # İzin listesi yerine: görev derleme/test koşturmasın (başka göreve bağlanma, süreç başlatma yok).
    (re.compile(r"\b(?:dependsOn|finalizedBy|mustRunAfter|shouldRunAfter)\b"), "başka göreve bağlanma (derleme/test koşturabilir)"),
    (re.compile(r"\bexec\b|\bExec\b|ProcessBuilder|Runtime\.getRuntime"), "süreç başlatma (derleme/test koşturabilir)"),
)


def check_init_script(text):
    """`ciResolveAll` init betiği: yalnız çözme; hata yutmaz, gevşek çözme yok."""
    code = _code(text)
    problems = []
    if "ciResolveAll" not in code:
        problems.append("init betiği `ciResolveAll` görevini tanımlamıyor")
    for rx, what in _INIT_FORBIDDEN:
        if rx.search(code):
            problems.append(f"init betiği: {what}")
    return problems


def check_workflow(text):
    job =_job_block(_uncomment(text), JOB)
    if job is None:
        return [f"checks.yml `{JOB}` işi yok"]
    steps = _steps(job)
    problems = []
    head = job.split("\n      - ", 1)[0] if steps else job  # iş düzeyi satırlar (adım listesinden önce)
    if _COE.search(head):
        problems.append("iş düzeyinde continue-on-error (tüm testleri gevşetir)")
    if _IF_KEY.search(head):
        problems.append("iş düzeyinde `if:` (tüm işi atlatabilir)")

    def first(pattern):
        for i, s in enumerate(steps):
            if re.search(pattern, s):
                return i
        return None

    build = first(r"flutter build appbundle")
    gradle = first(r"\./gradlew\s+:app:testDebugUnitTest\b")
    checker = first(r"python3\s+tools/check_android_unit_results\.py\b")
    if build is None:
        problems.append("appbundle derleme adımı yok (testler ondan SONRA koşmalı: gradlew o zaman var)")
    if gradle is None:
        problems.append("gerçek `./gradlew :app:testDebugUnitTest` çağrısı yok (189 Kotlin testi CI'da koşmuyor)")
    if checker is None:
        problems.append("`python3 tools/check_android_unit_results.py` adımı yok (0-test vakumu açık)")
    elif f"--results-dir {RESULTS_DIR_IN_CI}" not in steps[checker]:
        problems.append(f"denetleyici `--results-dir {RESULTS_DIR_IN_CI}` ile çağrılmıyor")
    if build is not None and gradle is not None and gradle <= build:
        problems.append("`testDebugUnitTest` adımı appbundle derlemesinden ÖNCE")
    # OST-267 (+ EK ŞART): ağ yeniden denemesi YALNIZ ayrı ön-çözme adımında; derleme ve test adımları TEK kez koşar.
    resolve = first(r"\bciResolveAll\b")
    if resolve is None:
        problems.append("ön-çözme adımı (`ciResolveAll`) yok (OST-267: paket sunucusu 429'u derleme/testi kırar)")
    else:
        step = steps[resolve]
        if "ci_net_retry" not in step:
            problems.append("ön-çözme adımı `tools/ci_net_retry.py` ile yeniden denemiyor (ci_net_retry yok)")
        if build is not None and resolve >= build:
            problems.append("ön-çözme adımı appbundle derlemesinden ÖNCE olmalı")
        if _BUILD_OR_TEST.search(step):
            problems.append("ön-çözme adımı derleme/test koşturuyor (yalnız `ciResolveAll` çözme görevi olmalı)")
        if _COE.search(step):
            problems.append("ön-çözme adımı: continue-on-error (kapı gevşetme)")
        if _IF_KEY.search(step):
            problems.append("ön-çözme adımı: koşullu `if:` (atlama) yasak")
        for rx, what in _SWALLOW:
            if rx.search(step):
                problems.append(f"ön-çözme adımı: {what}")
    for label, idx in (("appbundle derleme adımı", build), ("Gradle test adımı", gradle)):
        if idx is not None and "ci_net_retry" in steps[idx]:
            problems.append(f"{label} `ci_net_retry` ile SARILAMAZ (yeniden deneme test/derleme kırmızısını yeşile çevirmemeli)")
    if gradle is not None and checker is not None and checker <= gradle:
        problems.append("sonuç denetleyicisi Gradle adımından ÖNCE (ya da aynı adımda)")
    for label, idx in (("Gradle test adımı", gradle), ("sonuç denetleyici adımı", checker)):
        if idx is None:
            continue
        step = steps[idx]
        if _COE.search(step):
            problems.append(f"{label}: continue-on-error (kapı gevşetme)")
        if _IF_KEY.search(step):
            problems.append(f"{label}: koşullu `if:` (atlama) yasak")
        for rx, what in _SWALLOW:
            if rx.search(step):
                problems.append(f"{label}: {what}")
    return problems


# ── CLI ──────────────────────────────────────────────────────────────────────
def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--results-dir", type=Path)
    parser.add_argument("--check-sources", action="store_true")
    parser.add_argument("--check-workflow", action="store_true")
    args = parser.parse_args(argv)
    if not (args.results_dir or args.check_sources or args.check_workflow):
        parser.error("en az bir mod gerekir (--results-dir/--check-sources/--check-workflow); varsayılan konum yok")
    code = 0
    if args.check_sources:
        errors = check_sources(ROOT / TEST_SOURCE_DIR)
        for e in errors:
            print(f"FAIL_ANDROID_UNIT_SOURCES: {e}")
        if not errors:
            print(f"PASS_ANDROID_UNIT_SOURCES: classes={len(EXPECTED_TESTS)} tests={sum(EXPECTED_TESTS.values())}")
        code = max(code, 1 if errors else 0)
    if args.check_workflow:
        path = ROOT / WORKFLOW
        try:
            problems = check_workflow(path.read_text(encoding="utf-8"))
        except OSError:
            problems = ["checks.yml okunamadı"]
        try:
            problems += check_init_script((ROOT / INIT_SCRIPT).read_text(encoding="utf-8"))
        except OSError:
            problems.append(f"{INIT_SCRIPT} okunamadı")
        for e in problems:
            print(f"FAIL_ANDROID_UNIT_WORKFLOW: {e}")
        if not problems:
            print("PASS_ANDROID_UNIT_WORKFLOW: gradle adımı + sonuç denetleyicisi bağlı, gevşetme yok")
        code = max(code, 1 if problems else 0)
    if args.results_dir:
        errors, missing, total = _collect(args.results_dir)
        for e in errors:
            print(f"FAIL_ANDROID_UNIT_EVIDENCE: {e}")
        if not errors:
            print(f"PASS_ANDROID_UNIT_EVIDENCE: classes={len(EXPECTED_TESTS)} tests={total} failures=0 skipped=0")
        code = max(code, 2 if missing else (1 if errors else 0))
    return code


if __name__ == "__main__":
    sys.exit(main())
