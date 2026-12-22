"""Regression checks for the privacy gate's measured PASS declaration."""

import contextlib
import copy
import io
import plistlib
import shutil
import tempfile
import unittest
from pathlib import Path
from unittest.mock import Mock, patch

import validate_privacy_manifest as validator

REPO = Path(__file__).resolve().parent.parent
#: The binary evidence of the real tree (read once, before any test patches reads).
REAL_BINARY_USE = validator._binary_use(REPO)
FILE_TIMESTAMP = "NSPrivacyAccessedAPICategoryFileTimestamp"
BOOT_TIME = "NSPrivacyAccessedAPICategorySystemBootTime"
USER_DEFAULTS = "NSPrivacyAccessedAPICategoryUserDefaults"


class PrivacyManifestSummaryTest(unittest.TestCase):
    def setUp(self):
        manifest = Path(__file__).resolve().parent.parent / "ios/Runner/PrivacyInfo.xcprivacy"
        self.current_manifest = plistlib.loads(manifest.read_bytes())
        # OST-058: these tests assume a base manifest WITHOUT required-reason
        # categories ("undeclared", "empty collection", "benign code"). The real
        # manifest now declares UserDefaults (CA92.1), so the base is made
        # explicitly category-less here. Only the test base is isolated; the
        # gate, its patterns and every assertion are unchanged. The real tree is
        # still checked by `validate_privacy_manifest.py` itself.
        self.real_manifest = copy.deepcopy(self.current_manifest)
        self.current_manifest["NSPrivacyAccessedAPITypes"] = []

    def run_gate(self, manifest, source="final x = 1;", binary_use=({}, [])):
        # O2-114: the source-scan tests run with no binary evidence, so that each
        # of them still measures the source rules alone. BinaryUseTest covers
        # the binary rules, with the real table and lock files too.
        in_memory_manifest = Mock()
        in_memory_manifest.exists.return_value = True
        in_memory_manifest.read_bytes.return_value = plistlib.dumps(manifest)
        shipped_source = Mock()
        shipped_source.read_text.return_value = source
        output = io.StringIO()
        with patch.object(validator, "MANIFEST", in_memory_manifest), \
                patch.object(validator, "_shipped_sources", return_value=[shipped_source] * 20) as source_scan, \
                patch.object(validator.Path, "read_text", return_value="dependencies:\n"), \
                patch.object(validator, "_binary_use", return_value=binary_use), \
                contextlib.redirect_stdout(output):
            result = validator.main()
        self.source_scan_called = source_scan.called
        return result, output.getvalue()

    def assert_schema_rejected(self, manifest, field):
        result, output = self.run_gate(manifest)
        self.assertEqual(result, 1)
        self.assertIn("ŞEMA", output)
        self.assertIn(field, output)
        self.assertNotIn("✅ gizlilik manifesti", output)
        self.assertFalse(self.source_scan_called)

    def accessed_entry(self):
        return {
            "NSPrivacyAccessedAPIType": "NSPrivacyAccessedAPICategoryUserDefaults",
            "NSPrivacyAccessedAPITypeReasons": ["CA92.1"],
        }

    def test_account_manifest_reports_all_nine_collected_types(self):
        # Six account/provider types plus PurchaseHistory since subscription
        # sales opened (2026-10-23 founder decision), plus DeviceID and
        # ProductInteraction for the v1 store submission (2026-11-02).
        types = [entry["NSPrivacyCollectedDataType"]
                 for entry in self.current_manifest["NSPrivacyCollectedDataTypes"]]
        self.assertEqual(len(types), 9)
        self.assertIn("NSPrivacyCollectedDataTypeDeviceID", types)
        self.assertIn("NSPrivacyCollectedDataTypeProductInteraction", types)
        result, output = self.run_gate(self.current_manifest)
        self.assertEqual(result, 0)
        self.assertIn("toplama 9 veri türü", output)
        self.assertNotIn("toplama yok", output)

    def test_empty_collection_is_reported_as_zero(self):
        manifest = copy.deepcopy(self.current_manifest)
        manifest["NSPrivacyCollectedDataTypes"] = []
        result, output = self.run_gate(manifest)
        self.assertEqual(result, 0)
        self.assertIn("toplama 0 veri türü", output)

    def test_used_declared_api_is_reported_as_one_category(self):
        manifest = copy.deepcopy(self.current_manifest)
        manifest["NSPrivacyAccessedAPITypes"] = [{
            "NSPrivacyAccessedAPIType": "NSPrivacyAccessedAPICategoryUserDefaults",
            "NSPrivacyAccessedAPITypeReasons": ["CA92.1"],
        }]
        result, output = self.run_gate(manifest, "UserDefaults.standard")
        self.assertEqual(result, 0)
        self.assertIn("required-reason API 1 kategori", output)
        self.assertNotIn("required-reason API yok", output)

    def test_tracking_declaration_is_not_reported_as_absent(self):
        manifest = copy.deepcopy(self.current_manifest)
        manifest["NSPrivacyTracking"] = True
        result, output = self.run_gate(manifest)
        self.assertEqual(result, 0)
        self.assertIn("beyan: izleme var", output)
        self.assertNotIn("beyan: izleme yok", output)

    def test_undeclared_api_still_rejects_without_pass_summary(self):
        result, output = self.run_gate(self.current_manifest, "UserDefaults.standard")
        self.assertEqual(result, 1)
        self.assertIn("NSPrivacyAccessedAPICategoryUserDefaults", output)
        self.assertNotIn("✅ gizlilik manifesti", output)

    def test_top_level_must_be_a_dictionary(self):
        for value in ("abcdef", [], 1):
            with self.subTest(value=value):
                self.assert_schema_rejected(value, "üst düzey")

    def test_missing_required_top_level_fields_reject_before_scan(self):
        for field in self.current_manifest:
            with self.subTest(field=field):
                manifest = copy.deepcopy(self.current_manifest)
                del manifest[field]
                self.assert_schema_rejected(manifest, field)

    def test_tracking_requires_an_exact_boolean(self):
        for value in ("false", 0, 1):
            with self.subTest(value=value):
                manifest = copy.deepcopy(self.current_manifest)
                manifest["NSPrivacyTracking"] = value
                self.assert_schema_rejected(manifest, "NSPrivacyTracking")

    def test_array_fields_reject_scalar_and_dictionary_values(self):
        for field in ("NSPrivacyTrackingDomains", "NSPrivacyCollectedDataTypes",
                      "NSPrivacyAccessedAPITypes"):
            for value in ("abcdef", {}, 1):
                with self.subTest(field=field, value=value):
                    manifest = copy.deepcopy(self.current_manifest)
                    manifest[field] = value
                    self.assert_schema_rejected(manifest, field)

    def test_tracking_domains_require_nonempty_strings(self):
        for value in ([""], [" "], [7]):
            with self.subTest(value=value):
                manifest = copy.deepcopy(self.current_manifest)
                manifest["NSPrivacyTrackingDomains"] = value
                self.assert_schema_rejected(manifest, "NSPrivacyTrackingDomains")

    def test_collected_entries_require_complete_dictionaries(self):
        for value in ([{}], ["abcdef"], [[]]):
            with self.subTest(value=value):
                manifest = copy.deepcopy(self.current_manifest)
                manifest["NSPrivacyCollectedDataTypes"] = value
                self.assert_schema_rejected(manifest, "NSPrivacyCollectedDataTypes")

    def test_collected_type_requires_a_nonempty_string(self):
        for value in ("", " ", 7, []):
            with self.subTest(value=value):
                manifest = copy.deepcopy(self.current_manifest)
                manifest["NSPrivacyCollectedDataTypes"][0]["NSPrivacyCollectedDataType"] = value
                self.assert_schema_rejected(manifest, "NSPrivacyCollectedDataType")

    def test_collected_flags_require_exact_booleans(self):
        for field in ("NSPrivacyCollectedDataTypeLinked", "NSPrivacyCollectedDataTypeTracking"):
            for value in ("false", 0, 1):
                with self.subTest(field=field, value=value):
                    manifest = copy.deepcopy(self.current_manifest)
                    manifest["NSPrivacyCollectedDataTypes"][0][field] = value
                    self.assert_schema_rejected(manifest, field)

    def test_collected_purposes_require_a_nonempty_string_array(self):
        for value in ("AppFunctionality", [], [""], [" "], [7], ["purpose", ""]):
            with self.subTest(value=value):
                manifest = copy.deepcopy(self.current_manifest)
                manifest["NSPrivacyCollectedDataTypes"][0]["NSPrivacyCollectedDataTypePurposes"] = value
                self.assert_schema_rejected(manifest, "NSPrivacyCollectedDataTypePurposes")

    def test_duplicate_collected_types_reject(self):
        manifest = copy.deepcopy(self.current_manifest)
        manifest["NSPrivacyCollectedDataTypes"].append(
            copy.deepcopy(manifest["NSPrivacyCollectedDataTypes"][0]))
        self.assert_schema_rejected(manifest, "NSPrivacyCollectedDataType")

    def test_accessed_entries_require_complete_dictionaries(self):
        for value in ([{}], ["abcdef"], [[]]):
            with self.subTest(value=value):
                manifest = copy.deepcopy(self.current_manifest)
                manifest["NSPrivacyAccessedAPITypes"] = value
                self.assert_schema_rejected(manifest, "NSPrivacyAccessedAPITypes")

    def test_accessed_type_requires_a_nonempty_string(self):
        for value in ("", " ", 7, []):
            with self.subTest(value=value):
                manifest = copy.deepcopy(self.current_manifest)
                entry = self.accessed_entry()
                entry["NSPrivacyAccessedAPIType"] = value
                manifest["NSPrivacyAccessedAPITypes"] = [entry]
                self.assert_schema_rejected(manifest, "NSPrivacyAccessedAPIType")

    def test_accessed_reasons_require_a_nonempty_string_array(self):
        for value in ("CA92.1", [], [""], [" "], [7], ["CA92.1", ""]):
            with self.subTest(value=value):
                manifest = copy.deepcopy(self.current_manifest)
                entry = self.accessed_entry()
                entry["NSPrivacyAccessedAPITypeReasons"] = value
                manifest["NSPrivacyAccessedAPITypes"] = [entry]
                self.assert_schema_rejected(manifest, "NSPrivacyAccessedAPITypeReasons")

    def test_duplicate_accessed_types_reject(self):
        manifest = copy.deepcopy(self.current_manifest)
        manifest["NSPrivacyAccessedAPITypes"] = [self.accessed_entry(), self.accessed_entry()]
        self.assert_schema_rejected(manifest, "NSPrivacyAccessedAPIType")


# OST-168: önceki `\b…\b` desenleri bu gerçek ad biçimlerini KAÇIRIYORDU
# (kapı yeşil, beyan sessizce yalan). Her örnek ESKİ desenlerle KIRMIZI,
# yenilerle YEŞİL olmalı; (kategori, örnek kaynak).
MISSED_BEFORE = [
    ("FileTimestamp", "final t = f.lastModifiedSync();"),
    ("FileTimestamp", "final t = f.lastAccessedSync();"),
    ("FileTimestamp", "let d = attrs[.NSFileModificationDate]"),
    ("FileTimestamp", "keys: [.contentModificationDateKey]"),
    ("FileTimestamp", "var st = stat(); lstat(path, &st)"),
    ("UserDefaults", "final p = SharedPreferencesAsync();"),
    ("UserDefaults", "final p = await SharedPreferencesWithCache.create();"),
    ("SystemBootTime", "let t = clock_gettime_nsec_np(CLOCK_UPTIME_RAW)"),
    ("SystemBootTime", "let t = mach_continuous_time()"),
    ("DiskSpace", "keys: [.volumeAvailableCapacityForImportantUsageKey]"),
    ("DiskSpace", "var s = statvfs(); statvfs(path, &s)"),
    ("DiskSpace", "attrs[.NSFileSystemFreeSize]"),
    ("ActiveKeyboards", "let m = UITextInputMode.activeInputModes"),
]

BENIGN = [
    "setState(() { _stat = 1; });",
    "final status = response.status(); final stateful = true;",
    "final lastModifiedBy = 'x'; final volumeLabel = 'y';",
    "final shared = 'shared preferences are not used';",
    "final mode = 'UITextInputModeX'.length;",
]


class RequiredReasonPatternTest(unittest.TestCase):
    """Eksik desen = sessiz yalan beyan; kapı bu adlarda ÖTMELİ, zararsız kodda ÖTMEMELİ."""

    setUp = PrivacyManifestSummaryTest.setUp
    run_gate = PrivacyManifestSummaryTest.run_gate

    def test_previously_missed_name_forms_now_fire_when_undeclared(self):
        for category, source in MISSED_BEFORE:
            with self.subTest(category=category, source=source):
                result, output = self.run_gate(self.current_manifest, source=source)
                self.assertEqual(result, 1, output)
                self.assertIn("P2 (YALAN)", output)
                self.assertIn(f"NSPrivacyAccessedAPICategory{category}", output)

    def test_declared_category_with_matching_trace_passes(self):
        for category, source in MISSED_BEFORE:
            with self.subTest(category=category, source=source):
                manifest = copy.deepcopy(self.current_manifest)
                manifest["NSPrivacyAccessedAPITypes"] = [{
                    "NSPrivacyAccessedAPIType": f"NSPrivacyAccessedAPICategory{category}",
                    "NSPrivacyAccessedAPITypeReasons": ["CA92.1"],
                }]
                result, output = self.run_gate(manifest, source=source)
                self.assertEqual(result, 0, output)

    def test_benign_code_does_not_fire(self):
        for source in BENIGN:
            with self.subTest(source=source):
                result, output = self.run_gate(self.current_manifest, source=source)
                self.assertEqual(result, 0, output)

    def test_trace_in_comment_does_not_fire(self):
        result, output = self.run_gate(
            self.current_manifest,
            source="// f.lastModifiedSync() burada KULLANILMIYOR\nvar x = 1;")
        self.assertEqual(result, 0, output)

    def test_every_category_keeps_at_least_one_trace(self):
        for category, traces in validator.API_TRACES.items():
            with self.subTest(category=category):
                self.assertTrue(traces)


# OST-168 kapı hijyeni: validator'daki HER izleme deseninin kanıt örneği olmalı.
# Desen sessizce silinirse (örnek eşleşmez ya da küme eşitliği bozulur) ya da
# örneksiz eklenirse (doğrulanmamış desen) bu test düşer. Anahtar = desenin kendisi.
TRACE_SAMPLES = {
    r"\.lastModified\w*": "f.lastModifiedSync()",
    r"\.lastAccessed\w*": "f.lastAccessedSync()",
    r"\bstatSync\b": "f.statSync()",
    r"\bFileStat\b": "final FileStat s = x;",
    r"\bcreationDate\w*": "keys: [.creationDateKey]",
    r"\bmodificationDate\w*": "keys: [.modificationDateKey]",
    r"\bgetattrlist\b": "getattrlist(p, &l, &b, n, 0)",
    r"\bfileModificationDate\b": "item.fileModificationDate",
    r"\bNSFile(?:Creation|Modification)Date\b": "attrs[.NSFileCreationDate]",
    r"\b(?:content|attribute)ModificationDate(?:Key)?\b": "keys: [.contentModificationDateKey]",
    r"\b(?:f|l)?stat(?:64)?\(": "await f.stat(); fstat(fd, &st)",
    r"\bfgetattrlist\b": "fgetattrlist(fd, &l, &b, n, 0)",
    r"\bgetattrlistbulk\b": "getattrlistbulk(fd, &l, &b, n, 0)",
    r"\bfileCreationDate\b": "item.fileCreationDate",
    r"\bcontentAccessDate\w*": "keys: [.contentAccessDateKey]",
    r"\bNSURL(?:Creation|ContentModification|ContentAccess)Date\w*": "NSURLCreationDateKey",
    r"\bst_[mca]time\b": "let t = st.st_mtime",
    r"\bf?utimes?\b": "utimes(path, &times)",
    r"\butimensat\b": "utimensat(AT_FDCWD, path, ts, 0)",
    r"\bUserDefaults\b": "UserDefaults.standard",
    r"\bNSUserDefaults\b": "NSUserDefaults.standardUserDefaults",
    r"\bSharedPreferences\w*": "final p = SharedPreferencesAsync();",
    r"\bCFPreferences\w*": "CFPreferencesCopyAppValue(key, app)",
    r"@AppStorage\b": "@AppStorage(\"k\") var v = 0",
    r"\bsystemUptime\b": "ProcessInfo.processInfo.systemUptime",
    r"\bmach_absolute_time\b": "let t = mach_absolute_time()",
    r"\bmach_continuous_time\b": "let t = mach_continuous_time()",
    r"\bclock_gettime_nsec_np\b": "clock_gettime_nsec_np(CLOCK_MONOTONIC)",
    r"\bCLOCK_UPTIME_RAW\b": "let c = CLOCK_UPTIME_RAW",
    r"\bmach_approximate_time\b": "let t = mach_approximate_time()",
    r"\bkern\.boottime\b": 'sysctlbyname("kern.boottime", nil, nil, nil, 0)',
    r"\bvolumeAvailableCapacity\w*": "keys: [.volumeAvailableCapacityForImportantUsageKey]",
    r"\bvolumeTotalCapacity\w*": "keys: [.volumeTotalCapacityKey]",
    r"\bfreeSpace\b": "final n = disk.freeSpace;",
    r"\bstatfs\b": "statfs(path, &s)",
    r"\bfstatfs\b": "fstatfs(fd, &s)",
    r"\bstatvfs\b": "statvfs(path, &s)",
    r"\bfstatvfs\b": "fstatvfs(fd, &s)",
    r"\bstatfs64\b": "statfs64(path, &s)",
    r"\bstatvfs64\b": "statvfs64(path, &s)",
    r"\bNSURLVolume\w*Capacity\w*": "NSURLVolumeAvailableCapacityKey",
    r"\bNSFileSystem(?:FreeSize|Size)\b": "attrs[.NSFileSystemSize]",
    r"\bsystemFreeSize\b": "attrs.systemFreeSize",
    r"\bactiveInputModes\b": "let m = keyboard.activeInputModes",
    r"\bUITextInputMode\b": "let m: UITextInputMode? = nil",
}


class TraceSampleHygieneTest(unittest.TestCase):
    """Her desenin kanıt örneği var; örneksiz desen = doğrulanmamış kapı."""

    setUp = PrivacyManifestSummaryTest.setUp
    run_gate = PrivacyManifestSummaryTest.run_gate

    def all_patterns(self):
        return {p: c for c, ps in validator.API_TRACES.items() for p in ps}

    def test_every_pattern_has_a_sample_and_no_sample_is_stale(self):
        patterns = set(self.all_patterns())
        samples = set(TRACE_SAMPLES)
        self.assertEqual(patterns - samples, set(), "örneksiz desen (kanıt ekle)")
        self.assertEqual(samples - patterns, set(), "bayat örnek (desen silinmiş)")

    def test_each_sample_matches_its_own_pattern(self):
        import re
        for pattern, sample in TRACE_SAMPLES.items():
            with self.subTest(pattern=pattern):
                self.assertTrue(re.search(pattern, sample), sample)

    def test_each_sample_fires_the_gate_in_its_category_when_undeclared(self):
        owners = self.all_patterns()
        for pattern, sample in TRACE_SAMPLES.items():
            with self.subTest(pattern=pattern):
                result, output = self.run_gate(self.current_manifest, source=sample)
                self.assertEqual(result, 1, output)
                self.assertIn(owners[pattern], output)

    def test_removing_any_pattern_is_detected_by_its_sample(self):
        """Mutasyon: deseni listeden çıkar → örneği o kategoride artık ötmüyor
        (başka desen yakalıyorsa örnek ya da desen gereksizdir, test söyler)."""
        import re
        every = [p for ps in validator.API_TRACES.values() for p in ps]
        for category, patterns in validator.API_TRACES.items():
            for victim in patterns:
                with self.subTest(removed=victim):
                    rest = [p for p in every if p != victim]
                    sample = TRACE_SAMPLES[victim]
                    still_caught = any(re.search(p, sample) for p in rest)
                    self.assertFalse(
                        still_caught,
                        f"{victim!r} örneği başka desenle de yakalanıyor: desen gereksiz "
                        f"ya da örnek ayırt edici değil")


class RealManifestUserDefaultsDeclarationTest(unittest.TestCase):
    """OST-058: the FILLED state is pinned too. The shipped manifest declares
    UserDefaults with CA92.1 because the app's own Dart code names
    `SharedPreferencesLocalStorage`; if the declaration or the code trace
    silently goes away, one of these two fails."""

    setUp = PrivacyManifestSummaryTest.setUp
    run_gate = PrivacyManifestSummaryTest.run_gate

    CATEGORY = "NSPrivacyAccessedAPICategoryUserDefaults"

    def test_real_manifest_declares_each_category_with_its_reason(self):
        entries = {
            e["NSPrivacyAccessedAPIType"]: e["NSPrivacyAccessedAPITypeReasons"]
            for e in self.real_manifest["NSPrivacyAccessedAPITypes"]
        }
        self.assertEqual(entries, {
            self.CATEGORY: ["CA92.1"],
            FILE_TIMESTAMP: ["C617.1"],   # O2-114: used inside binaries
            BOOT_TIME: ["35F9.1"],        # O2-114: used inside MediaPipe
        })

    def test_declaration_plus_code_trace_is_consistent(self):
        result, output = self.run_gate(
            self.real_manifest,
            source="final s = SharedPreferencesLocalStorage(persistSessionKey: k);",
            binary_use=REAL_BINARY_USE,
        )
        self.assertEqual(result, 0, output)
        self.assertIn("TUTARLI", output)

    def test_declaration_without_code_trace_is_noise_p3(self):
        result, output = self.run_gate(
            self.real_manifest, source="final x = 1;", binary_use=REAL_BINARY_USE)
        self.assertEqual(result, 1, output)
        self.assertIn("P3", output)
        self.assertIn(self.CATEGORY, output)
        # The two categories that binaries prove are not noise.
        self.assertNotIn(FILE_TIMESTAMP, output)
        self.assertNotIn(BOOT_TIME, output)


class BinaryUseTest(unittest.TestCase):
    """O2-114: use inside shipped binaries, which the source scan cannot see.
    An entry counts only for the version that was measured."""

    setUp = PrivacyManifestSummaryTest.setUp
    run_gate = PrivacyManifestSummaryTest.run_gate

    APP_SOURCE = "UserDefaults.standard"

    def lock_tree(self, pod="0.10.21", channel="1.100.1"):
        root = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, root)
        (root / "ios").mkdir()
        (root / "rust").mkdir()
        (root / "ios/Podfile.lock").write_text(
            f"PODS:\n  - MediaPipeTasksCommon ({pod})\n"
            f"  - MediaPipeTasksVision (0.10.21):\n"
            f"    - MediaPipeTasksCommon (= {pod})\n", encoding="utf-8")
        (root / "rust/rust-toolchain.toml").write_text(
            f'[toolchain]\nchannel = "{channel}"\n', encoding="utf-8")
        return root

    def test_the_real_entries_match_the_real_lock_files(self):
        proven, stale = REAL_BINARY_USE
        self.assertEqual(stale, [])
        self.assertEqual(set(proven), {FILE_TIMESTAMP, BOOT_TIME})
        self.assertEqual(len(proven[FILE_TIMESTAMP]), 2)

    def test_real_manifest_with_real_evidence_passes(self):
        result, output = self.run_gate(
            self.real_manifest, source=self.APP_SOURCE, binary_use=REAL_BINARY_USE)
        self.assertEqual(result, 0, output)

    def test_removing_a_proven_category_from_the_manifest_fails_p2(self):
        for category in (FILE_TIMESTAMP, BOOT_TIME):
            with self.subTest(category=category):
                manifest = copy.deepcopy(self.real_manifest)
                manifest["NSPrivacyAccessedAPITypes"] = [
                    e for e in manifest["NSPrivacyAccessedAPITypes"]
                    if e["NSPrivacyAccessedAPIType"] != category]
                result, output = self.run_gate(
                    manifest, source=self.APP_SOURCE, binary_use=REAL_BINARY_USE)
                self.assertEqual(result, 1, output)
                self.assertIn("P2 (YALAN): sevk edilen ikili " + category, output)

    def test_a_new_pod_version_turns_red(self):
        binary_use = validator._binary_use(self.lock_tree(pod="0.10.22"))
        result, output = self.run_gate(
            self.real_manifest, source=self.APP_SOURCE, binary_use=binary_use)
        self.assertEqual(result, 1, output)
        self.assertIn("P5 (ESKİ KANIT)", output)
        # Boot time has no other proof: the stale entry no longer covers it.
        self.assertIn("P3 (GÜRÜLTÜ): manifest " + BOOT_TIME, output)

    def test_a_new_rust_toolchain_turns_red(self):
        binary_use = validator._binary_use(self.lock_tree(channel="1.101.0"))
        result, output = self.run_gate(
            self.real_manifest, source=self.APP_SOURCE, binary_use=binary_use)
        self.assertEqual(result, 1, output)
        self.assertIn("ostinato_native kaydı 1.100.1", output)

    def test_the_recorded_versions_give_no_stale_entry(self):
        proven, stale = validator._binary_use(self.lock_tree())
        self.assertEqual(stale, [])
        self.assertEqual(set(proven), {FILE_TIMESTAMP, BOOT_TIME})

    def test_missing_lock_files_prove_nothing(self):
        root = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, root)
        proven, stale = validator._binary_use(root)
        self.assertEqual(proven, {})
        self.assertEqual(len(stale), len(validator.BINARY_USE))

    def test_every_entry_has_a_version_source_and_a_known_category(self):
        for category, component, version, symbols in validator.BINARY_USE:
            with self.subTest(component=component, category=category):
                self.assertIn(category, validator.API_TRACES)
                self.assertIn(component, validator.VERSION_SOURCES)
                self.assertTrue(version and symbols)


if __name__ == "__main__":
    unittest.main()
