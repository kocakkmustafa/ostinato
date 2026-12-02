"""gen_sbom: Gradle ağacı ayrıştırma, POM lisans eşleme, deterministik üretim (OST-076)."""

import unittest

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


if __name__ == "__main__":
    unittest.main()
