"""gen_sbom: Gradle ağacı ayrıştırma, POM lisans eşleme, deterministik üretim (OST-076)."""

import tempfile
import unittest
from pathlib import Path

import gen_sbom as g

TREE = """\
releaseRuntimeClasspath - Runtime classpath of '/release'.
+--- org.jetbrains.kotlin:kotlin-stdlib:2.4.10
|    +--- org.jetbrains:annotations:13.0 -> 23.0.0
|    +--- org.jetbrains.kotlin:kotlin-stdlib-jdk8:1.8.0 (c)
|    \\--- org.jetbrains.kotlin:kotlin-stdlib-jdk7:1.8.0 (c)
+--- project ':app_links'
|    +--- org.jetbrains.kotlin:kotlin-stdlib:2.4.10 (*)
|    \\--- androidx.annotation:annotation:1.1.0 -> 1.10.0
|         \\--- org.jetbrains.kotlin:kotlin-stdlib -> 2.4.10 (*)
\\--- com.google.guava:listenablefuture:1.0 -> 9999.0-empty-to-avoid-conflict-with-guava

(*) - Indicates repeated occurrences of a transitive dependency subtree.
"""


class GradleTreeTest(unittest.TestCase):
    def test_parses_resolved_versions_projects_and_skips_constraints(self):
        comps, projects = g.parse_gradle_tree(TREE)
        self.assertEqual(comps[("org.jetbrains.kotlin", "kotlin-stdlib")], "2.4.10")
        self.assertEqual(comps[("org.jetbrains", "annotations")], "23.0.0")  # "A -> B": çözümlenen sürüm
        self.assertEqual(comps[("androidx.annotation", "annotation")], "1.10.0")
        self.assertEqual(comps[("com.google.guava", "listenablefuture")], "9999.0-empty-to-avoid-conflict-with-guava")
        self.assertNotIn(("org.jetbrains.kotlin", "kotlin-stdlib-jdk8"), comps)  # (c) = kısıt
        self.assertEqual(projects, [":app_links"])

    def test_missing_section_is_an_error_not_an_empty_sbom(self):
        with self.assertRaises(ValueError):
            g.parse_gradle_tree("BUILD SUCCESSFUL\n")


class GradleStrictTest(unittest.TestCase):
    def tree(self, line):
        return "releaseRuntimeClasspath - x\n" + line + "\n\n"

    def test_strictly_and_require_versions_are_read(self):
        c, _ = g.parse_gradle_tree(self.tree("+--- g:guava:{strictly 31.1-android} -> 31.1-android"))
        self.assertEqual(c[("g", "guava")], "31.1-android")
        c, _ = g.parse_gradle_tree(self.tree("+--- g:a:{require 1.0; reject 1.1}"))
        self.assertEqual(c[("g", "a")], "1.0")

    def test_unresolved_or_unparsable_node_raises_instead_of_dropping(self):
        for line in ("+--- g:a:1.0 FAILED", "+--- g:a", "+--- some weird node text"):
            with self.assertRaises(ValueError, msg=line):
                g.parse_gradle_tree(self.tree(line))

    def test_real_shapes_still_parse(self):
        c, _ = g.parse_gradle_tree(TREE)
        self.assertEqual(len(c), 4)


class PomRestrictionTest(unittest.TestCase):
    def test_restricted_wording_is_not_laundered_into_permissive_ids(self):
        for name in ("Apache License 2.0 - non-commercial use only", "MIT License + Commons Clause",
                     "Free for non-commercial use, MIT for others"):
            out = g.pom_to_spdx([(name, "")])
            self.assertEqual(out, {"LicenseRef-restricted-text"}, name)
        self.assertEqual(g.pom_to_spdx([("Server Side Public License", "")]), {"SSPL-1.0"})


class RuntimeScopeTest(unittest.TestCase):
    def test_dev_labelled_package_reached_from_runtime_dependency_is_runtime(self):
        graph = {"camera": ({"android", "ios"}, {"camera_platform_interface"}),
                 "camera_platform_interface": (None, set()),
                 "flutter_test": (None, set())}
        rt = g.mobile_reach(graph, {"camera"})
        self.assertIn("camera_platform_interface", rt)
        self.assertNotIn("flutter_test", rt)


class PomMappingTest(unittest.TestCase):
    def test_forbidden_families_map_to_denied_ids(self):
        self.assertEqual(g.pom_to_spdx([("GNU General Public License, version 2 (GPL2), with the classpath exception", "")]),
                         {"GPL-2.0-with-classpath-exception"})
        self.assertEqual(g.pom_to_spdx([("GNU Lesser General Public License", "")]), {"LGPL-2.1"})
        self.assertEqual(g.pom_to_spdx([("GNU Affero General Public License", "")]), {"AGPL-3.0"})

    def test_permissive_and_google_names(self):
        self.assertEqual(g.pom_to_spdx([("The Apache Software License, Version 2.0", "")]), {"Apache-2.0"})
        self.assertEqual(g.pom_to_spdx([("MIT License", "")]), {"MIT"})
        self.assertEqual(g.pom_to_spdx([("Android Software Development Kit License", "")]),
                         {"LicenseRef-Android-SDK-License"})

    def test_unmapped_name_is_visible_not_silent(self):
        out = g.pom_to_spdx([("Totally Custom Terms", "")])
        self.assertEqual(len(out), 1)
        self.assertTrue(next(iter(out)).startswith("LicenseRef-unmapped:"))


APP_LINKS_LINUX = """\
name: app_links_linux
dependencies:
  flutter:
    sdk: flutter
  app_links_platform_interface: ^2.0.0
  # https://pub.dev/packages/gtk
  gtk: ^2.1.0
dev_dependencies:
  flutter_lints: ^4.0.0
flutter:
  plugin:
    implements: app_links
    platforms:
      linux:
        dartPluginClass: AppLinksPluginLinux
"""

MULTI = """\
name: app_links
dependencies:
  app_links_linux: ^1.0.0
flutter:
  plugin:
    platforms:
      android:
        package: x
      ios:
        pluginClass: Y
      linux:
        default_package: app_links_linux
"""


class MobileReachTest(unittest.TestCase):
    def test_pubspec_deps_ignore_comments_and_dev(self):
        self.assertEqual(g.pubspec_deps(APP_LINKS_LINUX),
                         {"flutter", "app_links_platform_interface", "gtk"})

    def test_plugin_platforms(self):
        self.assertEqual(g.plugin_platforms(APP_LINKS_LINUX), {"linux"})
        self.assertEqual(g.plugin_platforms(MULTI), {"android", "ios", "linux"})
        self.assertIsNone(g.plugin_platforms("name: gtk\ndependencies:\n  ffi: ^2.0.0\n"))

    def test_desktop_only_plugin_and_its_private_dependency_are_not_mobile(self):
        graph = {
            "app_links": ({"android", "ios", "linux"}, {"app_links_linux"}),
            "app_links_linux": ({"linux"}, {"gtk"}),
            "gtk": (None, {"ffi"}),
            "ffi": (None, set()),
        }
        out = g.desktop_only(graph, roots={"app_links"})
        self.assertEqual(out, {"app_links_linux": "linux", "gtk": "linux", "ffi": "linux"})

    def test_package_also_reached_from_mobile_stays_in(self):
        graph = {
            "app": (None, {"a", "b"}),
            "a": ({"linux"}, {"shared"}),
            "b": ({"android"}, {"shared"}),
            "shared": (None, set()),
        }
        self.assertEqual(g.desktop_only(graph, roots={"app"}), {"a": "linux"})


CARGO_LOCK = """\
# This file is automatically @generated by Cargo.
version = 4

[[package]]
name = "addr2line"
version = "0.27.1"
source = "registry+https://github.com/rust-lang/crates.io-index"
checksum = "aaaa"
dependencies = [
 "gimli",
]

[[package]]
name = "ostinato_native"
version = "0.0.0"
dependencies = [
 "addr2line",
]

[[package]]
name = "r-efi"
version = "6.0.0"
source = "registry+https://github.com/rust-lang/crates.io-index"
checksum = "bbbb"
"""

ABOUT = {"licenses": [{"id": "MIT", "used_by": [{"crate": {"name": "addr2line", "version": "0.27.1"}}]}],
         "crates": []}
ALLOW = {"MIT", "Apache-2.0", "Apache-2.0 WITH LLVM-exception", "Unicode-3.0"}
POLICY = {"first_party": {"spdx": "LicenseRef-YulaLab-AllRightsReserved", "packages": ["ostinato_native"]}}


class CargoLockTest(unittest.TestCase):
    def test_parses_registry_and_path_crates(self):
        pk = g.cargo_lock_packages(CARGO_LOCK)
        self.assertEqual([(p["name"], p["version"]) for p in pk],
                         [("addr2line", "0.27.1"), ("ostinato_native", "0.0.0"), ("r-efi", "6.0.0")])
        self.assertEqual(pk[0]["checksum"], "aaaa")
        self.assertIsNone(pk[1]["source"])
        self.assertIsNone(pk[1]["checksum"])

    def test_empty_lock_is_an_error_not_an_empty_list(self):
        with self.assertRaises(ValueError):
            g.cargo_lock_packages("version = 4\n")


class SpdxChoiceTest(unittest.TestCase):
    def test_permissive_alternatives_are_chosen_and_denied_alternative_is_dropped(self):
        self.assertEqual(g.choose_spdx("MIT OR Apache-2.0", ALLOW), {"MIT", "Apache-2.0"})
        self.assertEqual(g.choose_spdx("MIT/Apache-2.0", ALLOW), {"MIT", "Apache-2.0"})
        # r-efi: üçüncü seçenek LGPL; izinli seçenekler kalır, LGPL kimliği SBOM'a GİRMEZ
        self.assertEqual(g.choose_spdx("MIT OR Apache-2.0 OR LGPL-2.1-or-later", ALLOW), {"MIT", "Apache-2.0"})
        self.assertEqual(g.choose_spdx("Apache-2.0 WITH LLVM-exception OR MIT", ALLOW),
                         {"Apache-2.0 WITH LLVM-exception", "MIT"})

    def test_and_needs_every_part_allowed(self):
        self.assertEqual(g.choose_spdx("(MIT OR Apache-2.0) AND Unicode-3.0", ALLOW),
                         {"MIT", "Apache-2.0", "Unicode-3.0"})
        self.assertEqual(g.choose_spdx("MIT AND GPL-3.0-only", ALLOW), {"MIT", "GPL-3.0-only"})

    def test_no_allowed_alternative_keeps_the_denied_id_visible(self):
        self.assertEqual(g.choose_spdx("GPL-3.0-only", ALLOW), {"GPL-3.0-only"})
        self.assertEqual(g.choose_spdx("GPL-2.0-only OR LGPL-2.1-only", ALLOW), {"GPL-2.0-only", "LGPL-2.1-only"})

    def test_deny_toml_allow_list_is_read(self):
        toml = '[licenses]\nversion = 2\nallow = [\n  "MIT",\n  "Apache-2.0 WITH LLVM-exception", # not\n]\n'
        self.assertEqual(g.deny_toml_allow(toml), {"MIT", "Apache-2.0 WITH LLVM-exception"})
        with self.assertRaises(ValueError):
            g.deny_toml_allow("[advisories]\nyanked = 'deny'\n")


class RealTreeCargoTest(unittest.TestCase):
    def test_every_path_crate_of_the_real_lock_is_first_party_in_the_policy(self):
        import json
        lock = (g.ROOT / "rust" / "Cargo.lock").read_text(encoding="utf-8")
        policy = json.loads((g.ROOT / "tools" / "license_policy.v1.json").read_text(encoding="utf-8"))
        own = {p["name"] for p in g.cargo_lock_packages(lock) if p["source"] is None}
        self.assertTrue(own)
        self.assertEqual(sorted(own - set(policy["first_party"]["packages"])), [])


class CargoComponentsTest(unittest.TestCase):
    def registry(self, files):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        for rel, text in files.items():
            p = Path(tmp.name) / rel
            p.parent.mkdir(parents=True, exist_ok=True)
            p.write_text(text, encoding="utf-8")
        return [Path(tmp.name)]

    def build(self, lock=CARGO_LOCK, about=ABOUT, files=None):
        files = {"r-efi-6.0.0/Cargo.toml": '[package]\nname = "r-efi"\nlicense = "MIT OR Apache-2.0 OR LGPL-2.1-or-later"\n'} \
            if files is None else files
        return g.cargo_components(lock, about, ALLOW, POLICY, self.registry(files))

    def test_bundled_crate_takes_the_cargo_about_choice_and_the_lock_checksum(self):
        comps, problems = self.build()
        c = next(x for x in comps if x["name"] == "addr2line")
        self.assertEqual(problems, [])
        self.assertEqual(c["purl"], "pkg:cargo/addr2line@0.27.1")
        self.assertEqual(c["scope"], "required")
        self.assertEqual(c["licenses"], [{"license": {"id": "MIT"}}])
        self.assertEqual(c["hashes"], [{"alg": "SHA-256", "content": "aaaa"}])
        self.assertIn({"name": "ostinato:ecosystem", "value": "cargo"}, c["properties"])

    def test_crate_outside_the_mobile_graph_is_excluded_and_its_license_comes_from_the_source(self):
        comps, _ = self.build()
        c = next(x for x in comps if x["name"] == "r-efi")
        self.assertEqual(c["scope"], "excluded")
        self.assertIn({"name": "ostinato:mobile-bundle", "value": "not-included"}, c["properties"])
        self.assertEqual(sorted(e["license"]["id"] for e in c["licenses"]), ["Apache-2.0", "MIT"])

    def test_own_path_crate_is_first_party(self):
        comps, _ = self.build()
        c = next(x for x in comps if x["name"] == "ostinato_native")
        self.assertEqual(c["scope"], "required")
        self.assertEqual(c["licenses"], [{"license": {"name": "LicenseRef-YulaLab-AllRightsReserved"}}])
        self.assertNotIn("hashes", c)

    def test_missing_source_for_an_excluded_crate_is_a_problem_not_a_silent_blank(self):
        comps, problems = self.build(files={})
        self.assertTrue(any("r-efi@6.0.0" in p for p in problems), problems)
        self.assertNotIn("licenses", next(x for x in comps if x["name"] == "r-efi"))

    def test_license_file_only_crate_is_classified_from_the_file(self):
        mit = ("Permission is hereby granted, free of charge, to any person obtaining a copy of this "
               "software and associated documentation files")
        comps, problems = self.build(files={"r-efi-6.0.0/Cargo.toml": '[package]\nname = "r-efi"\n',
                                            "r-efi-6.0.0/LICENSE": mit})
        self.assertEqual(problems, [])
        self.assertEqual(next(x for x in comps if x["name"] == "r-efi")["licenses"], [{"license": {"id": "MIT"}}])

    def test_stale_about_file_is_a_problem(self):
        stale = {"licenses": [{"id": "MIT", "used_by": [{"crate": {"name": "addr2line", "version": "0.27.0"}}]}],
                 "crates": []}
        _, problems = self.build(about=stale)
        self.assertTrue(any("third_party_licenses.json" in p and "addr2line@0.27.0" in p for p in problems), problems)


if __name__ == "__main__":
    unittest.main()
