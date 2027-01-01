#!/usr/bin/env python3
"""Gate xcresulttool test tree + summary against exact intended XCTest paths.

Sonuç H1'de (simülatör/cihaz koşusu, K-89) üretilir. İki giriş biçimi vardır:
  --summary-json/--tests-json/--expected : ham xcresulttool dosyaları (yollar yalnız argümanla gelir).
  --result KLASÖR / --latest             : H1 teslim biçimi (O2-100), `tools/h1_xctest_run.sh` üretir:
      docs/evidence/xctest/<commit>/{summary.json,tests.json,meta.json}
Teslim biçimi yalnız izinli alanları taşır (`--sanitize`): sayılar, sonuç, test adları. Cihaz adı/kimliği, hata
metni, yol ve zaman ham çıktıda kalır, depoya girmez. meta.json ve gizlilik kuralı integration sonucuyla AYNIDIR
(tools/check_integration_result.py). Beklenen liste `EXPECTED_TESTS`; öz-test Swift kaynağıyla eşitliğini denetler.

Çıkış: 0 geçti (PASS_NATIVE_TEST_EVIDENCE) · 1 kırmızı (sonuç var ama kural ihlali; ham girişte bozuk/yarım dosya
da 1) · 2 teslim klasöründe dosya eksik, boş, bozuk ya da kesilmiş · 3 KANIT BEKLİYOR (H1 sonucu henüz gelmedi;
yeşil de kırmızı da DEĞİL). Çıkış 3 hiçbir kapıda "geçti" sayılmaz; run_gates öz-testi ve `--latest` denetimini
koşar (`run_evidence`: sonuç yoksa AYRI durum, ⏳).
"""
import argparse
import json
import re
import sys
from datetime import datetime, timezone
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import check_integration_result as handover  # noqa: E402 - ortak meta, gizlilik ve bozuk dosya kuralları

EXIT_AWAITING_EVIDENCE = 3  # KANIT BEKLİYOR: asla geçti değil (OST-211 kalıbı)
DEFAULT_EVIDENCE_ROOT = Path(__file__).resolve().parent.parent / "docs" / "evidence" / "xctest"
SUMMARY_FILE, TESTS_FILE, META_FILE = "summary.json", "tests.json", handover.META_FILE
# ios/RunnerTests içindeki her XCTest; yeni test buraya eklenmeden öz-test kırmızıdır.
_TESTS_BY_CLASS = (
    ("RunnerTests", (
        "testHungStartFencesStopAndLateCompletionRequiresExplicitRetry",
        "testMicrophoneStartIsGivenLongerThanItsClose",
        "testDeactivationFailureKeepsProcessLatchUntilExplicitSecondStop",
        "testImplicitNilCancelTombstonesPreviousSinkBeforeLateStart",
        "testHungStopRepliesOnceAndLateReleaseStaysLatchedAcrossHandler",
        "testEngineReplacementFencesRunningAttemptAndOnlyNewExplicitRetryClearsLatch",
        "testEngineReplacementWhileStartBlockedKeepsLateStartFenced",
        "testExplicitRetryOnClearOnlyAcknowledgesPreviouslyTombstonedId",
        "testVersionComesFromTheBundle",
    )),
    ("PracticeAudioArbiterTests", (
        "testOutputReservationBlocksLegacyMicrophoneStartAndCanCloseWithoutHardware",
        "testInputReservationAndCaptureBlockOutputReservation",
        "testReplacedEngineCannotReadOrStopNewCapture",
        "testStagedReferencePlaysOnlyThroughOutputReservation",
        "testOutputSetupAndReleaseFailuresRemainStickyUntilExplicitRetry",
        "testFailedInputDeactivationCannotYieldAllClear",
        "testCloseWhileOutputSetupIsBlockedFencesLateStartAndRepliesOnce",
        "testCancelledEventSinkRetainsAuthorityForExplicitInputCloseRetry",
        "testNewOutputRouteFencesReservedInputBeforeCaptureStarts",
        "testLegacyMicrophoneRequiresCurrentThreeFieldContextClaim",
        "testMicrophoneAndReferenceOutputTakeTurnsInOneProcess",
        "testReservedReferenceOutputRefusesMicrophoneAndKeepsItsLease",
        "testPlayingAndClosingReferenceOutputRefuseMicrophoneUntilReleased",
        "testRefusedOldContextLeavesNoReservationBesideReferenceOutput",
        "testRetryMarkAfterEngineReplacementRefusesMicrophoneUntilRecovered",
        "testProcessArbiterAdmitsThreeFieldMicrophoneClaim",
        "testVideoReservationIsDisabledByDefaultAndDisposeAcknowledgementExcludesCapture",
        "testHostVideoBridgeRejectsForeignPermitAndReleasesOnlyRetiredExactClaim",
        "testVideoCreationGateRejectsStalePermitAndReentrantFenceKeepsExactClaim",
        "testReentrantExactReleaseDuringVideoCreationCannotReportSuccessBeforeDartAck",
        "testThrowingVideoCreationGateKeepsClaimUntilExactRelease",
        "testVideoContextFenceRequiresExactReleaseForTimeoutRecovery",
        "testEngineReplacementCancelsUnclaimedVideoButClaimedVideoNeedsOldRelease",
        "testEarlyDisposeAcknowledgementWaitsForNativeRelease",
        "testVideoCancelAndReusedPlayerIdRequireExactLease",
        "testLostVideoReserveCancellationFencesLateCallAndStaleRevision",
        "testUnclaimedVideoFailureCanCancelButClaimedAndNewLeaseStayHeld",
        "testUnclaimedVideoTimeoutAllowsExactLostReceiptCancellation",
        "testEarlyVideoAckEngineReplacementLateReleaseAllowsEmptyRetry",
        "testVideoFenceDispatchesExactNativeCloseWithoutDartAck",
        "testVideoClosePortFailureDoesNotProduceReleaseReceipt",
        "testRetiredVideoAckReadbackRequiresSameEngineAndBothExactReceipts",
        "testQuiescentBridgeRebindUsesStableNativeHandoff",
        "testQuiescentBridgeRebindRejectsForeignAndSkippedOwners",
        "testQuiescentBridgeRebindRejectsHeldCancelledAndBackgroundOwners",
        "testExactVideoBridgeRebindRequiresOwnSettledClaimAndReplaysItsReceipt",
        "testVideoBridgeRebindKeepsCapturedClaimWhenGlobalReceiptChanges",
        "testBridgeRebindRejectsChangedCallbacksFailedPortsAndStaleHandlers",
        "testExactRetiredUserRetryDispatchesCloseThenSettlesOnlyAfterReadback",
    )),
    ("TransparencySettingTests", (
        "testReadsTheSettingAndTellsEveryChangeUntilItGoes",
    )),
    ("PracticeDuplexSessionTests", (
        "testSessionModeConfigurationsAndWire",
        "testOverlapTrackerCoversScheduledCuesPlusTail",
        "testRecordOnlyStartKeepsLegacyChunkAndRefusesCue",
        "testDuplexStartReportsOverlapAndPlaysValidatedCues",
        "testShortStallOfTheMainThreadKeepsEveryBuffer",
        "testWaitingBuffersStayBoundedAndAreFreedOneByOne",
        "testRemovedDeviceStillEndsADuplexCapture",
        "testLeavingTheForegroundEndsADuplexCaptureAndComingBackDoesNotReopenIt",
        "testDuplexOnRecordOnlyHardwareFailsClosed",
    )),
    ("MidiInputTests", (
        "testNotesArriveInOrderWithTheirOwnTime",
        "testPulledSourceIsLostAndTheNextOneIsNew",
        "testRefusedSourceIsLostAndARefusingSystemIsAnError",
        "testBackgroundClosesAndReturnConnectsAgain",
        "testListeningWhileHiddenWaitsForTheReturn",
        "testClockComesFourTimesASecondAtMostAndHidesNoNote",
        "testCancelEndsEverything",
        "testWhichSourcesAreKeyboards",
        "testRealSystemOpensClosesAndOpensAgain",
        "testOnlyKeyMessagesAreKept",
    )),
    ("MidiBluetoothTests", (
        "testNothingIsOpenedBeforeDartAsks",
        "testTheTimeForTheAnswerStartsAfterTheQuestion",
        "testAKeyboardOutOfReachStaysKnownWhenAnotherIsAdded",
        "testTheQuestionIsWaitedForAndEveryStateHasItsAnswer",
        "testASystemWithoutAnAnswerIsAnErrorAfterAWhile",
        "testChoosingIsTrueOnlyForANewKeyboard",
        "testLostKeyboardsAreAskedForAgainOnlyWhileTheInputWorks",
        "testAKeyboardDisconnectedInTheListIsLeftAlone",
        "testMidiInputReadsBluetoothOnlyWhenDartAsksForIt",
    )),
    ("CaptureRouteReasonTests", (
        "testNoticeOfTheOwnStartKeepsTheRecording",
        "testRemovedDeviceEndsTheRecordingOnce",
        "testNewDeviceAndEveryOtherReasonEndTheRecording",
        "testNoticeWithoutAReasonEndsTheRecording",
        "testOwnReasonWithAnotherInputOrNoneEndsTheRecording",
    )),
    ("CameraSummaryFolderTests", (
        "testFolderIsCreatedAndLeftOutOfTheBackup",
    )),
    ("CaptureEngineSlotTests", (
        "testTheOldEngineIsGoneBeforeClosedIsSaidAndNoStartWaitsForIt",
        "testARecordOnlyEngineIsKeptAndASecondCloseGivesNothingBackTwice",
    )),
    ("MetronomeStreamSpecTests", (
        "testEveryQuarterWithoutAPattern",
        "testBarsOfThreeFourAndSixEight",
        "testPatternsThatDoNotFillABarAreRefused",
    )),
)
EXPECTED_TESTS = tuple(f"RunnerTests/{owner}/{test}" for owner, tests in _TESTS_BY_CLASS for test in tests)
_SUMMARY_KEYS = ("result", "totalTestCount", "passedTests", "failedTests", "skippedTests", "expectedFailures")
_NODE_KINDS = ("Test Plan", "Unit test bundle", "Test Suite", "Test Case")
_RESULTS = ("Passed", "Failed", "Skipped", "Expected Failure", "unknown")
_NODE_NAME_RE = re.compile(r"[A-Za-z0-9_][A-Za-z0-9_.() -]{0,199}")


def _name(value):
    if not isinstance(value, str):
        return ""
    return value.removesuffix("()").removesuffix(".xctest")


def validate_results(summary, tests, expected):
    errors = []
    if not expected or len(set(expected)) != len(expected):
        return ["expected test paths must be nonempty and unique"]
    if not isinstance(summary, dict) or not isinstance(tests, dict):
        return ["xcresult summary and test tree must be objects"]
    for key in ("totalTestCount", "passedTests", "failedTests"):
        value = summary.get(key)
        if type(value) is not int or value < 0:
            errors.append(f"summary {key} must be a nonnegative integer")
    if errors:
        return errors
    if summary["totalTestCount"] < len(expected) or summary["passedTests"] < len(expected):
        errors.append("zero or insufficient executed/passed tests")
    if summary["failedTests"] != 0 or summary.get("result") != "Passed":
        errors.append("the overall test action must be Passed with zero failures")
    skipped = summary.get("skippedTests", 0)
    if type(skipped) is not int or skipped < 0:
        errors.append("summary skippedTests must be a nonnegative integer")
    elif summary["passedTests"] + summary["failedTests"] + skipped != summary["totalTestCount"]:
        errors.append("summary passed/failed/skipped counts must equal totalTestCount")

    paths = []

    def visit(node, parents):
        if not isinstance(node, dict):
            return
        kind = str(node.get("nodeType", "")).lower().replace(" ", "")
        path = [*parents, (kind, _name(node.get("name")))]
        if node.get("nodeType") == "Test Case":
            paths.append((path, node.get("result")))
        children = node.get("children", [])
        if isinstance(children, list):
            for child in children:
                visit(child, path)

    nodes = tests.get("testNodes")
    if not isinstance(nodes, list):
        return [*errors, "testNodes must be a list"]
    for node in nodes:
        visit(node, [])
    for identifier in expected:
        names = [_name(part) for part in identifier.split("/")]
        if len(names) != 3 or any(not part for part in names):
            errors.append(f"expected path must be bundle/class/method: {identifier}")
            continue
        wanted = list(zip(("unittestbundle", "testsuite", "testcase"), names))
        matches = [result for path, result in paths if path[-3:] == wanted]
        if matches != ["Passed"]:
            errors.append(f"expected exactly one Passed test case: {identifier}; observed={matches}")
    return errors


def clean_summary(raw):
    """Yalnız izinli sayılar ve sonuç; cihaz, zaman, ortam ve hata metni alınmaz."""
    if not isinstance(raw, dict):
        raise handover.InputError("özet bir JSON nesnesi olmalı")
    summary = {key: raw[key] for key in _SUMMARY_KEYS if key in raw}
    if summary.get("result") not in _RESULTS:
        raise handover.InputError("özetin result değeri bilinmiyor")
    if any(type(value) is not int for key, value in summary.items() if key != "result"):
        raise handover.InputError("özet sayıları tam sayı olmalı")
    return summary


def clean_tests(raw):
    """Test ağacını izinli düğüm türü, ad, sonuç ve çocuklara indirir. Tanınmayan düğüm sessizce ATILMAZ."""
    def visit(node):
        if not isinstance(node, dict) or node.get("nodeType") not in _NODE_KINDS:
            raise handover.InputError("test ağacında tanınmayan düğüm türü var")
        name, result = node.get("name"), node.get("result")
        if not isinstance(name, str) or not _NODE_NAME_RE.fullmatch(name):
            raise handover.InputError("test ağacında beklenmeyen düğüm adı var")
        kept = {"nodeType": node["nodeType"], "name": name}
        if result is not None:
            if result not in _RESULTS:
                raise handover.InputError("test ağacında bilinmeyen sonuç değeri var")
            kept["result"] = result
        if node["nodeType"] != "Test Case":  # testin altındaki hata metni/ek/tekrar satırları alınmaz
            children = node.get("children", [])
            if not isinstance(children, list):
                raise handover.InputError("test ağacında children bir liste olmalı")
            kept["children"] = [visit(child) for child in children]
        return kept

    if not isinstance(raw, dict) or not isinstance(raw.get("testNodes"), list):
        raise handover.InputError("test ağacında testNodes listesi yok")
    return {"testNodes": [visit(node) for node in raw["testNodes"]]}


def _case_count(nodes):
    return sum(1 if node["nodeType"] == "Test Case" else _case_count(node["children"]) for node in nodes)


def _load_all(files):
    """({ad: veri}, [neden]) — her dosyanın kendi nedeni; değer ve yol yankılanmaz."""
    loaded, problems = [], []
    for path, parse in files:
        try:
            loaded.append(handover.load_file(path, parse))
        except handover.InputError as error:
            problems.append(str(error))
    return loaded, problems


def _fail(reasons, code, suffix=""):
    for reason in reasons:
        print(f"FAIL_NATIVE_TEST_EVIDENCE: {reason}{suffix}")
    return code


def sanitize(summary_path, tests_path, out):
    loaded, problems = _load_all((
        (summary_path, lambda text: clean_summary(handover.strict_json(text))),
        (tests_path, lambda text: clean_tests(handover.strict_json(text)))))
    if problems:
        return _fail([f"ham sonuç: {p}" for p in problems], 2, " (çıkış 2; yeşil sayılmaz)")
    for name, value in zip((SUMMARY_FILE, TESTS_FILE), loaded):
        (Path(out) / name).write_text(json.dumps(value, indent=1) + "\n", encoding="utf-8")
    print("XCTest sonucu izinli alanlara indirildi")
    return 0


def audit_dir(directory, expect_commit=None, name_must_match=False, expected=EXPECTED_TESTS):
    """H1 teslim klasörünü denetler: 0 geçti, 1 kural ihlali, 2 dosya eksik/boş/bozuk/kesik."""
    directory = Path(directory)
    names = (SUMMARY_FILE, TESTS_FILE, META_FILE)
    loaded, problems = _load_all((directory / name, handover.strict_json) for name in names)
    if problems:
        return _fail(problems, 2, " (çıkış 2; yeşil sayılmaz)")
    summary, tests, meta = loaded
    try:
        if clean_summary(summary) != summary or clean_tests(tests) != tests:
            return _fail(["sonuçta izinli olmayan alan var; tools/h1_xctest_run.sh ile üretilmeli"], 1)
    except handover.InputError as error:
        return _fail([str(error)], 1)
    errors = validate_results(summary, tests, list(expected))
    if summary.get("totalTestCount") != len(expected) or _case_count(tests["testNodes"]) != len(expected):
        errors.append(f"koşan test sayısı beklenen listeyle aynı olmalı ({len(expected)})")
    errors += handover.meta_errors(meta, expect_commit, now=datetime.now(timezone.utc))
    errors += handover.privacy_errors([summary, tests], meta)
    if isinstance(meta, dict) and not str((meta.get("device") or {}).get("os", "")
                                          if isinstance(meta.get("device"), dict) else "").startswith(("iOS ", "iPadOS ")):
        errors.append("XCTest sonucu yalnız iOS/iPadOS cihazından gelir")
    extra = handover.extra_files(directory, names)
    if extra:
        errors.append(f"sonuç klasöründe fazladan {extra} öğe var")
    if name_must_match and not (isinstance(meta, dict) and directory.name == meta.get("commit")):
        errors.append("sonuç klasörünün adı meta commit ile aynı olmalı")
    if errors:
        return _fail(errors, 1)
    print(f"PASS_NATIVE_TEST_EVIDENCE: total={summary['totalTestCount']} passed={summary['passedTests']} "
          f"intended={len(expected)}")
    return 0


def audit_latest(root):
    stray = handover.misplaced(root)
    if stray:
        return _fail([stray], 2)
    latest = handover.latest_dir(root)
    if latest is None:
        print("KANIT BEKLİYOR — H1 XCTest sonucu yok (geçti sayılmaz)")
        return EXIT_AWAITING_EVIDENCE
    return audit_dir(latest, name_must_match=True)


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--result", type=Path, help="H1 teslim klasörünü denetle")
    mode.add_argument("--latest", action="store_true", help="en yeni H1 teslimini denetle; yoksa çıkış 3")
    mode.add_argument("--sanitize", nargs=3, type=Path, metavar=("ÖZET", "TESTLER", "KLASÖR"),
                      help="ham xcresulttool çıktısını izinli alanlara indir")
    parser.add_argument("--evidence-root", type=Path, default=DEFAULT_EVIDENCE_ROOT)
    parser.add_argument("--expect-commit")
    parser.add_argument("--summary-json", type=Path)
    parser.add_argument("--tests-json", type=Path)
    parser.add_argument("--expected", action="append")
    args = parser.parse_args(argv)
    raw_args = (args.summary_json, args.tests_json, args.expected)
    if args.result or args.latest or args.sanitize:
        if any(value is not None for value in raw_args):
            parser.error("ham dosya argümanları teslim klasörü kipiyle birlikte verilemez")
        if args.sanitize:
            return sanitize(*args.sanitize)
        return audit_latest(args.evidence_root) if args.latest else audit_dir(args.result, args.expect_commit)
    if any(value is None for value in raw_args):
        parser.error("--summary-json, --tests-json ve --expected birlikte gerekir")
    if not args.summary_json.exists() and not args.tests_json.exists():
        print("KANIT BEKLİYOR — H1 XCTest sonucu yok (geçti sayılmaz)")
        return EXIT_AWAITING_EVIDENCE
    loaded, problems = _load_all(((args.summary_json, handover.strict_json), (args.tests_json, handover.strict_json)))
    if problems:
        return _fail(problems, 1)
    summary, tests = loaded
    errors = validate_results(summary, tests, args.expected)
    if errors:
        for error in errors:
            print(f"FAIL_NATIVE_TEST_EVIDENCE: {error}")
        return 1
    print(f"PASS_NATIVE_TEST_EVIDENCE: total={summary['totalTestCount']} "
          f"passed={summary['passedTests']} intended={len(args.expected)}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
