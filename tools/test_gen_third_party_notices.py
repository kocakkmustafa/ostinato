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


CARGO_SBOM = {"components": [
    comp("addr2line", "0.27.1", "cargo", ["MIT"]),
    comp("log", "0.4.35", "cargo", ["MIT"]),
    comp("unicode-ident", "1.0.27", "cargo", ["Unicode-3.0"]),
    comp("r-efi", "6.0.0", "cargo", ["Apache-2.0", "MIT"], scope="excluded"),
    comp("ostinato_native", "0.0.0", "cargo", ["LicenseRef-YulaLab-AllRightsReserved"]),
]}


def lic(ident, text, *crates):
    return {"id": ident, "text": text, "used_by": [{"crate": {"name": c, "version": v}} for c, v in crates]}


ABOUT = {"licenses": [
    lic("MIT", "Copyright (c) A\nMIT TEXT", ("addr2line", "0.27.1")),
    lic("MIT", "Copyright (c) A\nMIT TEXT", ("log", "0.4.35")),  # aynı metin: tek grupta birleşir
    lic("Unicode-3.0", "UNICODE TEXT", ("unicode-ident", "1.0.27")),
    lic("Apache-2.0", "APACHE TEXT", ("r-efi", "6.0.0")),  # SBOM'da excluded: sayfaya girmez
]}


class CargoNoticeTest(unittest.TestCase):
    """OST-152: Rust crate'leri NOTICE'a ve uygulama içi lisans kaydına girer."""

    def test_bundled_cargo_crates_are_listed_and_excluded_or_first_party_are_not(self):
        names = [i["name"] for i in n.bundled(CARGO_SBOM, POLICY)]
        self.assertEqual(names, ["addr2line", "log", "unicode-ident"])
        text = n.render_block(n.bundled(CARGO_SBOM, POLICY))
        self.assertIn("addr2line 0.27.1 (cargo)", text)
        self.assertIn("## Unicode-3.0", text)
        self.assertNotIn("r-efi", text)

    def test_rust_groups_carry_the_cargo_about_texts_merged_by_text(self):
        groups = n.rust_notice_groups(ABOUT, n.bundled(CARGO_SBOM, POLICY))
        by = {g["key"]: g for g in groups}
        self.assertEqual(by["cargo-MIT-1"]["packages"], ["addr2line 0.27.1", "log 0.4.35"])
        self.assertEqual(by["cargo-MIT-1"]["text"], "Copyright (c) A\nMIT TEXT")
        self.assertEqual(by["cargo-Unicode-3.0-1"]["packages"], ["unicode-ident 1.0.27"])
        self.assertNotIn("r-efi 6.0.0", sum((g["packages"] for g in groups), []))

    def test_bundled_crate_without_a_text_in_the_about_file_is_an_error(self):
        about = {"licenses": [lic("MIT", "T", ("addr2line", "0.27.1"))]}
        with self.assertRaises(ValueError) as cm:
            n.rust_notice_groups(about, n.bundled(CARGO_SBOM, POLICY))
        self.assertIn("log 0.4.35", str(cm.exception))

    def test_empty_text_is_an_error_not_a_blank_notice(self):
        about = {"licenses": [lic("MIT", "  ", ("addr2line", "0.27.1"), ("log", "0.4.35")),
                              lic("Unicode-3.0", "U", ("unicode-ident", "1.0.27"))]}
        with self.assertRaises(ValueError):
            n.rust_notice_groups(about, n.bundled(CARGO_SBOM, POLICY))

    def test_crlf_texts_are_normalised_so_write_and_check_agree(self):
        # cargo-about metinlerinde \r\n olabilir; read_text bunu \n'e çevirir → --check hep "bayat" derdi.
        about = {"licenses": [lic("MIT", "line1\r\nline2\rline3", ("addr2line", "0.27.1"), ("log", "0.4.35")),
                              lic("Unicode-3.0", "U", ("unicode-ident", "1.0.27"))]}
        groups = n.rust_notice_groups(about, n.bundled(CARGO_SBOM, POLICY))
        self.assertTrue(all("\r" not in g["text"] for g in groups))
        self.assertEqual(groups[0]["text"], "line1\nline2\nline3")

    def test_native_groups_do_not_swallow_cargo(self):
        groups = n.native_groups(n.bundled(CARGO_SBOM, POLICY), {"Apache-2.0": "A", "protobuf": "P", "MIT": "M"})
        self.assertEqual(groups, [])


if __name__ == "__main__":
    unittest.main()
