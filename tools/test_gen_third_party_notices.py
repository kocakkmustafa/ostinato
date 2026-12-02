"""gen_third_party_notices: SBOM -> NOTICE üretilen blok + uygulama içi Dart kaydı (OST-076)."""

import unittest

import gen_third_party_notices as n

POLICY = {
    "first_party": {"spdx": "LicenseRef-YulaLab-AllRightsReserved", "packages": ["motion_core"]},
    "exceptions": [{"package": "checker-compat-qual", "version": "2.5.3", "reason": "çift lisans", "date": "2026-12-02"}],
}


def comp(name, ver, eco, ids, scope="required", group=None):
    c = {"type": "library", "name": name, "version": ver, "scope": scope,
         "purl": f"pkg:{eco}/{name}@{ver}",
         "properties": [{"name": "ostinato:ecosystem", "value": eco}],
         "licenses": [{"license": {"id": i}} for i in ids]}
    if group:
        c["group"] = group
    return c


SBOM = {"components": [
    comp("zeta", "1.0", "pub", ["MIT"]),
    comp("alpha", "2.0", "pub", ["BSD-3-Clause"]),
    comp("gtk", "2.2.0", "pub", ["MPL-2.0"], scope="excluded"),
    comp("dev_only", "1.0", "pub", ["MIT"], scope="optional"),
    comp("motion_core", "0.1.0", "pub", ["LicenseRef-YulaLab-AllRightsReserved"]),
    comp("checker-compat-qual", "2.5.3", "maven", ["GPL-2.0-with-classpath-exception", "MIT"], group="org.checkerframework"),
    comp("annotation", "1.10.0", "maven", ["Apache-2.0"], group="androidx.annotation"),
    comp("protobuf-javalite", "4.26.1", "maven", ["BSD-3-Clause"], group="com.google.protobuf"),
    comp("billing", "8.0.0", "maven", ["LicenseRef-Android-SDK-License"], group="com.android.billingclient"),
    comp("MediaPipeTasksVision", "0.10.21", "cocoapods", ["Apache-2.0"]),
]}


class BundledTest(unittest.TestCase):
    def test_excludes_excluded_optional_and_first_party(self):
        names = [i["name"] for i in n.bundled(SBOM, POLICY)]
        self.assertNotIn("gtk", names)
        self.assertNotIn("dev_only", names)
        self.assertNotIn("motion_core", names)
        self.assertIn("zeta", names)

    def test_dual_license_exception_keeps_only_the_chosen_non_denied_id(self):
        item = next(i for i in n.bundled(SBOM, POLICY) if i["name"] == "org.checkerframework:checker-compat-qual")
        self.assertEqual(item["ids"], ["MIT"])

    def test_sorted_and_deterministic(self):
        a = n.bundled(SBOM, POLICY)
        b = n.bundled(dict(components=list(reversed(SBOM["components"]))), POLICY)
        self.assertEqual(a, b)


class RenderTest(unittest.TestCase):
    def test_block_groups_by_license_and_lists_versions(self):
        text = n.render_block(n.bundled(SBOM, POLICY))
        self.assertIn("## MIT", text)
        self.assertIn("zeta 1.0 (pub)", text)
        self.assertIn("androidx.annotation:annotation 1.10.0 (maven)", text)
        self.assertNotIn("gtk", text)
        self.assertEqual(text, n.render_block(n.bundled(SBOM, POLICY)))

    def test_native_groups_cover_apache_protobuf_and_google_terms(self):
        groups = n.native_groups(n.bundled(SBOM, POLICY), {"Apache-2.0": "APACHE", "protobuf": "PROTO", "MIT": "MIT-TXT"})
        by = {g["key"]: g for g in groups}
        self.assertEqual(by["MIT"]["packages"], ["org.checkerframework:checker-compat-qual 2.5.3"])
        self.assertEqual(by["MIT"]["text"], "MIT-TXT")
        self.assertEqual(by["Apache-2.0"]["packages"], ["MediaPipeTasksVision 0.10.21", "androidx.annotation:annotation 1.10.0"])
        self.assertEqual(by["Apache-2.0"]["text"], "APACHE")
        self.assertEqual(by["protobuf"]["packages"], ["com.google.protobuf:protobuf-javalite 4.26.1"])
        self.assertIn("com.android.billingclient:billing 8.0.0", by["google-terms"]["packages"])
        self.assertNotIn("zeta 1.0", sum((g["packages"] for g in groups), []))  # pub: Flutter kaydı karşılar

    def test_dart_has_no_unescaped_triple_quote_and_check_detects_drift(self):
        groups = n.native_groups(n.bundled(SBOM, POLICY), {"Apache-2.0": "A", "protobuf": "P", "MIT": "M"})
        dart = n.render_dart(groups)
        self.assertIn("const List<ThirdPartyNotice> kThirdPartyNotices", dart)
        with self.assertRaises(ValueError):
            n.render_dart([{"key": "x", "packages": ["p 1"], "text": "bad ''' text"}])

    def test_notice_block_replacement_and_drift(self):
        body = "head\n" + n.BEGIN + "\nold\n" + n.END + "\ntail\n"
        new = n.replace_block(body, "NEW")
        self.assertIn("NEW", new)
        self.assertTrue(new.startswith("head\n") and new.endswith("tail\n"))
        with self.assertRaises(ValueError):
            n.replace_block("işaretçi yok", "NEW")


if __name__ == "__main__":
    unittest.main()
