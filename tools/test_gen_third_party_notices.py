"""gen_third_party_notices: SBOM -> NOTICE üretilen blok + uygulama içi Dart kaydı (OST-076)."""

import json
import unittest
from pathlib import Path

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


REPO = Path(__file__).resolve().parent.parent


def real_inputs():
    sbom = json.loads((REPO / "sbom" / "ostinato.cdx.json").read_text(encoding="utf-8"))
    policy = json.loads((REPO / "tools" / "license_policy.v1.json").read_text(encoding="utf-8"))
    doc = json.loads((n.PARTS_DIR / "parts.json").read_text(encoding="utf-8"))
    return doc, n.bundled(sbom, policy)


def items_with(ios="0.10.21", android="0.10.29"):
    return [{"name": "MediaPipeTasksVision", "version": ios, "eco": "cocoapods", "ids": ["Apache-2.0"]},
            {"name": "com.google.mediapipe:tasks-vision", "version": android, "eco": "maven",
             "ids": ["Apache-2.0"]}]


PARTS = {"measured": {"ios": "0.10.21", "android": "0.10.29"}, "parts": [
    {"name": "zeta", "license": "MIT", "platforms": ["ios"], "text": "zeta.txt", "source": "https://e/z"},
    {"name": "Alpha", "license": "Apache-2.0", "platforms": ["ios"], "text": "@Apache-2.0", "source": "https://e/a"},
]}


class InsideMediaPipeTest(unittest.TestCase):
    """O2-114: third-party code compiled into the prebuilt MediaPipe binaries."""

    def test_the_real_list_matches_the_locked_mediapipe_versions_and_has_every_text(self):
        doc, items = real_inputs()
        parts = n.mediapipe_parts(doc, items)
        names = [p["name"] for p in parts]
        self.assertEqual(len(names), len(set(names)))
        for part in parts:
            with self.subTest(part=part["name"]):
                self.assertTrue(part["source"].startswith(("https://", "http://")))
                self.assertTrue(set(part["platforms"]) <= {"android", "ios"} and part["platforms"])
                if part["text"].startswith("@"):
                    self.assertIn(part["text"], ("@Apache-2.0", "@protobuf"))
                else:
                    self.assertTrue((n.PARTS_DIR / part["text"]).read_text(encoding="utf-8").strip())

    def test_no_text_file_is_left_without_a_part(self):
        doc, _ = real_inputs()
        used = {p["text"] for p in doc["parts"]}
        self.assertEqual({f.name for f in n.PARTS_DIR.glob("*.txt")}, used - {"@Apache-2.0", "@protobuf"})

    def test_eigen_names_where_its_source_is(self):
        text = (n.PARTS_DIR / "eigen-mpl2.txt").read_text(encoding="utf-8")
        self.assertIn("Mozilla Public License", text)
        self.assertIn("https://gitlab.com/libeigen/eigen", text)

    def test_another_mediapipe_version_is_an_error_on_either_platform(self):
        for items in (items_with(ios="0.10.22"), items_with(android="1.0.1"), items_with()[:1], []):
            with self.subTest(items=items), self.assertRaises(ValueError):
                n.mediapipe_parts(PARTS, items)
        self.assertEqual([p["name"] for p in n.mediapipe_parts(PARTS, items_with())], ["Alpha", "zeta"])

    def test_shared_texts_join_their_group_and_own_texts_get_one_each(self):
        groups = [{"key": "Apache-2.0", "packages": ["native 1"], "text": "APACHE"}]
        out = n.inside_groups(groups, PARTS["parts"], lambda name: "TEXT OF " + name)
        self.assertEqual(out[0]["packages"], ["native 1", "Alpha (inside MediaPipe)"])
        self.assertEqual(out[1], {"key": "mediapipe-zeta.txt", "packages": ["zeta (inside MediaPipe)"],
                                  "text": "TEXT OF zeta.txt"})
        self.assertEqual(groups[0]["packages"], ["native 1"])  # input is not changed

    def test_a_missing_shared_group_or_an_empty_text_is_an_error(self):
        with self.assertRaises(ValueError):
            n.inside_groups([], PARTS["parts"], lambda name: "T")
        groups = [{"key": "Apache-2.0", "packages": [], "text": "APACHE"}]
        with self.assertRaises(ValueError):
            n.inside_groups(groups, PARTS["parts"], lambda name: "  \n")

    def test_notice_lists_each_part_with_licence_and_source(self):
        text = n.render_inside(n.mediapipe_parts(PARTS, items_with()), PARTS["measured"])
        self.assertIn("- zeta · MIT · ios · https://e/z", text)
        self.assertIn("iOS 0.10.21 ve Android 0.10.29", text)


if __name__ == "__main__":
    unittest.main()
