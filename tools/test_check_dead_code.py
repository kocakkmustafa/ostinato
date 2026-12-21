"""OST-123: ölü kod kapısı — yeşil (erişilebilir + gerekçeli muaf) ve sabotajda kırmızı.

Kasıtlı ölü dosya (yalnız testte kullanılan örnek) muaf listede yoksa kapı KIRMIZI olur; K2 kabulü
"CI'da tarama adımı kasıtlı ölü dosyada kırmızı". Ağaçlar geçici dizinde kurulur; gerçek ağaç testi
(`test_real_tree_*`) depodaki muaf listesini sınar.
"""
import json
import re
import tempfile
import unittest
from pathlib import Path
from unittest import mock

import check_dead_code as g

TOOL_VERSION = "4.4.5"


def tree(files):
    d = tempfile.TemporaryDirectory()
    root = Path(d.name)
    for rel, text in files.items():
        p = root / rel
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_text(text, encoding="utf-8")
    return d, root


def entry(path, kategori="2x", gerekce="2.x için kalır (H-8/6)", bilet="OST-123", sona="2.x sürümü", **over):
    e = {"yol": path, "kategori": kategori, "gerekce": gerekce, "bilet": bilet, "sona_erme": sona}
    e.update(over)
    return e


def exempt_file(root, *entries, surum=TOOL_VERSION):
    p = root / "tools" / "dead_code_exempt.v1.json"
    p.parent.mkdir(parents=True, exist_ok=True)
    p.write_text(json.dumps({
        "surum": 1,
        "arac": {"ad": "dart_code_linter", "surum": surum},
        "muaf": list(entries),
    }), encoding="utf-8")
    return p


MAIN = "import 'package:ostinato/app/a.dart';\nvoid main() {}\n"
BASE = {"lib/main.dart": MAIN, "lib/app/a.dart": "class A {}\n"}


def run(files, *entries, surum=TOOL_VERSION):
    d, root = tree({**BASE, **files})
    with d:
        p = exempt_file(root, *entries, surum=surum)
        return g.check(root, p)


class ReachabilityTests(unittest.TestCase):
    def test_chain_from_main_is_green(self):
        problems, summary = run({"lib/app/b.dart": "class B {}\n",
                                 "lib/app/a.dart": "import 'b.dart';\nclass A {}\n"})
        self.assertEqual(problems, [])
        self.assertEqual(summary["erisilebilir"], 3)

    def test_export_part_and_conditional_import_edges_are_followed(self):
        files = {
            "lib/app/a.dart": ("export 'b.dart';\npart 'c.dart';\n"
                               "import 'io.dart' if (dart.library.js_interop) 'web.dart';\n"),
            "lib/app/b.dart": "class B {}\n",
            "lib/app/c.dart": "part of 'a.dart';\n",
            "lib/app/io.dart": "class Io {}\n",
            "lib/app/web.dart": "class Web {}\n",
        }
        problems, summary = run(files)
        self.assertEqual(problems, [])
        self.assertEqual(summary["erisilebilir"], 6)

    def test_package_and_relative_imports_both_resolve(self):
        problems, _ = run({"lib/app/a.dart": "import '../x/y.dart';\n",
                           "lib/x/y.dart": "import 'package:ostinato/x/z.dart';\n",
                           "lib/x/z.dart": "class Z {}\n"})
        self.assertEqual(problems, [])


class ParsingTests(unittest.TestCase):
    """Gerçek Dart içe aktarma biçimleri izlenir; yorum/dize içindeki sahte içe aktarma SAYILMAZ."""

    def test_real_import_forms_are_followed(self):
        files = {
            "lib/app/a.dart": (
                "import 'package:ostinato/app/b.dart' show B;\n"
                "import \"package:ostinato/app/c.dart\" hide Hidden;\n"
                "import 'd.dart' as d;\n"
                "import 'e.dart'\n    deferred as e;\n"
                "import 'package:ostinato/app/f.dart'\n    show\n        F,\n        G;\n"
                "export 'g.dart' show G;\n"
            ),
            **{f"lib/app/{n}.dart": "class X {}\n" for n in "bcdefg"},
        }
        problems, summary = run(files)
        self.assertEqual(problems, [])
        self.assertEqual(summary["erisilebilir"], 8)

    def test_import_in_line_comment_does_not_count(self):
        problems, _ = run({"lib/app/a.dart": "// import 'dead.dart';\n/// import 'dead.dart';\nclass A {}\n",
                           "lib/app/dead.dart": "class D {}\n"})
        self.assertEqual(len(problems), 1)
        self.assertIn("lib/app/dead.dart", problems[0])

    def test_import_in_block_comment_does_not_count(self):
        problems, _ = run({"lib/app/a.dart": "/*\nimport 'dead.dart';\n*/\nclass A {}\n",
                           "lib/app/dead.dart": "class D {}\n"})
        self.assertEqual(len(problems), 1)
        self.assertIn("lib/app/dead.dart", problems[0])

    def test_import_in_triple_quoted_string_does_not_count(self):
        src = "const s = '''\nimport 'dead.dart';\n''';\nconst t = \"\"\"\nimport 'dead.dart';\n\"\"\";\nclass A {}\n"
        problems, _ = run({"lib/app/a.dart": src, "lib/app/dead.dart": "class D {}\n"})
        self.assertEqual(len(problems), 1)
        self.assertIn("lib/app/dead.dart", problems[0])

    def test_an_import_after_a_comment_still_counts(self):
        problems, _ = run({"lib/app/a.dart": "// ilk\nimport 'b.dart'; // sonra\n", "lib/app/b.dart": "class B {}\n"})
        self.assertEqual(problems, [])


class RedFixtureTests(unittest.TestCase):
    """Kasıtlı ölü dosya → KIRMIZI (kabul: tarama adımı ölü dosyada kırmızı)."""

    def test_test_only_file_is_red_and_named(self):
        files = {"lib/app/dead.dart": "class Dead {}\n",
                 "test/dead_test.dart": "import 'package:ostinato/app/dead.dart';\n"}
        problems, summary = run(files)
        self.assertEqual(len(problems), 1)
        self.assertIn("lib/app/dead.dart", problems[0])
        self.assertIn("yalnız-test", problems[0])
        self.assertEqual(summary["muafsiz"], ["lib/app/dead.dart"])

    def test_file_used_by_nobody_is_red(self):
        problems, _ = run({"lib/app/orphan.dart": "class O {}\n"})
        self.assertEqual(len(problems), 1)
        self.assertIn("lib/app/orphan.dart", problems[0])
        self.assertIn("hiçbir yerden", problems[0])

    def test_tool_only_file_is_red_and_says_so(self):
        problems, _ = run({"lib/app/t.dart": "class T {}\n",
                           "tool/x.dart": "import 'package:ostinato/app/t.dart';\n"})
        self.assertEqual(len(problems), 1)
        self.assertIn("yalnız-araç", problems[0])

    def test_dead_file_is_green_once_exempted_with_reason(self):
        files = {"lib/app/dead.dart": "class Dead {}\n",
                 "test/dead_test.dart": "import 'package:ostinato/app/dead.dart';\n"}
        problems, summary = run(files, entry("lib/app/dead.dart"))
        self.assertEqual(problems, [])
        self.assertEqual(summary["muaf_2x"], 1)

    def test_main_itself_is_never_dead(self):
        problems, _ = run({})
        self.assertEqual(problems, [])


class ExemptionRulesTests(unittest.TestCase):
    def setUp(self):
        self.dead = {"lib/app/dead.dart": "class Dead {}\n"}

    def test_stale_entry_for_missing_file_is_red(self):
        problems, _ = run({}, entry("lib/app/gone.dart"))
        self.assertEqual(len(problems), 1)
        self.assertIn("lib/app/gone.dart", problems[0])
        self.assertIn("dosya yok", problems[0])

    def test_stale_entry_for_reachable_file_is_red(self):
        problems, _ = run({}, entry("lib/app/a.dart"))
        self.assertEqual(len(problems), 1)
        self.assertIn("main'den erişilebilir", problems[0])

    def test_every_field_is_required(self):
        for field in ("gerekce", "bilet", "sona_erme", "kategori"):
            e = entry("lib/app/dead.dart")
            e[field] = "  "
            problems, _ = run(self.dead, e)
            self.assertTrue(any(field in p for p in problems), (field, problems))

    def test_ticket_must_look_like_a_ticket(self):
        problems, _ = run(self.dead, entry("lib/app/dead.dart", bilet="bir gün"))
        self.assertTrue(any("bilet" in p for p in problems), problems)

    def test_unknown_category_is_red(self):
        problems, _ = run(self.dead, entry("lib/app/dead.dart", kategori="belki"))
        self.assertTrue(any("kategori" in p for p in problems), problems)

    def test_duplicate_entry_is_red(self):
        problems, _ = run(self.dead, entry("lib/app/dead.dart"), entry("lib/app/dead.dart"))
        self.assertTrue(any("birden çok" in p for p in problems), problems)

    def test_tool_version_missing_is_red(self):
        problems, _ = run(self.dead, entry("lib/app/dead.dart"), surum="")
        self.assertTrue(any("araç sürümü" in p for p in problems), problems)

    def test_list_only_shrinks_ceiling(self):
        files = {"lib/app/d1.dart": "class A {}\n", "lib/app/d2.dart": "class B {}\n"}
        d, root = tree({**BASE, **files})
        with d:
            p = exempt_file(root, entry("lib/app/d1.dart"), entry("lib/app/d2.dart"))
            with mock.patch.object(g, "MUAF_TAVAN", 2):
                problems, _ = g.check(root, p)
                self.assertEqual(problems, [])
            with mock.patch.object(g, "MUAF_TAVAN", 1):
                problems, _ = g.check(root, p)
                self.assertTrue(any("tavan" in x for x in problems), problems)

    def test_real_ceiling_equals_the_committed_list_length(self):
        data = json.loads(g.EXEMPT.read_text(encoding="utf-8"))
        # O2-018: eşitlik (≤ değil); silinen girdinin boş yuvası yeni muafa kapı açık bırakmaz.
        self.assertEqual(len(data["muaf"]), g.MUAF_TAVAN)

    def test_o2_018_gate_is_red_when_the_real_list_leaves_a_free_slot(self):
        # Kapının kendisi de zorlar: gerçek muaf dosyası tavanın altındaysa kırmızı.
        with mock.patch.object(g, "MUAF_TAVAN", g.MUAF_TAVAN + 1):
            problems = g.check(g.ROOT, g.EXEMPT)[0]
        self.assertTrue(any("tavanın altında" in x for x in problems), problems)

    def test_unreadable_exemption_file_is_exit_2_not_green(self):
        d, root = tree(dict(BASE))
        with d:
            self.assertEqual(g.main(["--root", str(root), "--exempt", str(root / "yok.json")]), 2)


def tool_out(*paths, total=None):
    """dart_code_linter `check-unused-files` konsol çıktısı biçimi (bulgu satırları + toplam)."""
    lines = [f"⚠ unused file: {p}" for p in paths]
    lines.append(f"✖ total unused files - {len(paths) if total is None else total}")
    return "\n".join(lines) + "\n"


class ToolCrossCheckTests(unittest.TestCase):
    """Araç bulgusu ⊆ muaf listesi: iki bağımsız ölçüm birbirini denetler (#240 CI düzeltmesi)."""

    def setUp(self):
        self.files = {"lib/app/dead.dart": "class Dead {}\n", "lib/app/other.dart": "class O {}\n"}

    def run_cross(self, text, *entries):
        d, root = tree({**BASE, **self.files})
        with d:
            p = exempt_file(root, *entries)
            return g.check_tool_output(root, p, text)

    def test_tool_findings_inside_the_exemption_list_are_green(self):
        problems = self.run_cross(tool_out("lib/app/dead.dart"), entry("lib/app/dead.dart"))
        self.assertEqual(problems, [])

    def test_tool_finding_without_an_exemption_is_red_and_named(self):
        problems = self.run_cross(tool_out("lib/app/dead.dart"))
        self.assertEqual(len(problems), 1)
        self.assertIn("lib/app/dead.dart", problems[0])
        self.assertIn("muaf listede yok", problems[0])

    def test_tool_finding_on_a_reachable_file_is_red_too(self):
        problems = self.run_cross(tool_out("lib/app/a.dart"), entry("lib/app/dead.dart"))
        self.assertEqual(len(problems), 1)
        self.assertIn("lib/app/a.dart", problems[0])

    def test_absolute_runner_paths_are_normalised(self):
        problems = self.run_cross(tool_out("/srv/ci/work/ostinato/lib/app/dead.dart"),
                                  entry("lib/app/dead.dart"))
        self.assertEqual(problems, [])

    def test_real_ci_log_shape_with_spinner_and_ansi(self):
        # #240 CI günlüğünden birebir biçim: ilerleme göstergesi + ANSI + ⚠/✖ satırları.
        real = ("⠙ Checking unused files...\x1b[2K\r⠹ Checking unused files... 4.0s\x1b[2K\n"
                "✔ Analysis is completed. Preparing the results: 19.3s\n\n"
                "⚠ unused file: /srv/ci/work/ostinato/lib/app/dead.dart\n\n"
                "✖ total unused files - 1\n")
        self.assertEqual(self.run_cross(real, entry("lib/app/dead.dart")), [])

    def test_zero_findings_is_green(self):
        self.assertEqual(self.run_cross(tool_out()), [])

    def test_count_mismatch_is_red_not_silently_green(self):
        # Araç 2 dosya dedi ama çıktıdan yalnız biri ayrıştırıldı: biçim değişmiş olabilir.
        problems = self.run_cross(tool_out("lib/app/dead.dart", total=2), entry("lib/app/dead.dart"))
        self.assertTrue(any("ayrıştırıl" in p for p in problems), problems)

    def test_output_without_the_total_line_is_unparseable(self):
        with self.assertRaises(g.ToolOutputError):
            self.run_cross("⚠ unused file: lib/app/dead.dart\n", entry("lib/app/dead.dart"))

    def test_cli_exit_codes_for_the_cross_check(self):
        d, root = tree({**BASE, **self.files})
        with d:
            p = exempt_file(root, entry("lib/app/dead.dart"), entry("lib/app/other.dart"))
            ok, bad, junk = root / "ok.txt", root / "bad.txt", root / "junk.txt"
            ok.write_text(tool_out("lib/app/dead.dart"), encoding="utf-8")
            bad.write_text(tool_out("lib/app/a.dart"), encoding="utf-8")
            junk.write_text("beklenmeyen çıktı\n", encoding="utf-8")
            argv = ["--root", str(root), "--exempt", str(p), "--arac-cikti"]
            self.assertEqual(g.main(argv + [str(ok)]), 0)
            self.assertEqual(g.main(argv + [str(bad)]), 1)
            self.assertEqual(g.main(argv + [str(junk)]), 2)
            self.assertEqual(g.main(argv + [str(root / "yok.txt")]), 2)


class ReleaseCandidateModeTests(unittest.TestCase):
    def test_to_delete_entries_block_a_release_candidate(self):
        files = {"lib/app/dead.dart": "class Dead {}\n"}
        d, root = tree({**BASE, **files})
        with d:
            p = exempt_file(root, entry("lib/app/dead.dart", kategori="silinecek", sona="OST-012 birleşince"))
            self.assertEqual(g.main(["--root", str(root), "--exempt", str(p)]), 0)
            self.assertEqual(g.main(["--root", str(root), "--exempt", str(p), "--surum-adayi"]), 1)

    def test_2x_exemptions_do_not_block_a_release_candidate(self):
        d, root = tree({**BASE, "lib/app/dead.dart": "class Dead {}\n"})
        with d:
            p = exempt_file(root, entry("lib/app/dead.dart"))
            self.assertEqual(g.main(["--root", str(root), "--exempt", str(p), "--surum-adayi"]), 0)


class CliTests(unittest.TestCase):
    def test_exit_codes(self):
        d, root = tree({**BASE, "lib/app/dead.dart": "class Dead {}\n"})
        with d:
            p = exempt_file(root)
            self.assertEqual(g.main(["--root", str(root), "--exempt", str(p)]), 1)
            p = exempt_file(root, entry("lib/app/dead.dart"))
            self.assertEqual(g.main(["--root", str(root), "--exempt", str(p)]), 0)

    def test_no_main_dart_is_exit_2_not_green(self):
        d, root = tree({"README.md": "x\n"})
        with d:
            self.assertEqual(g.main(["--root", str(root)]), 2)


class RealTreeTests(unittest.TestCase):
    def test_real_tree_is_green_with_the_committed_exemptions(self):
        problems, summary = g.check(g.ROOT, g.EXEMPT)
        self.assertEqual(problems, [])
        self.assertGreater(summary["erisilebilir"], 100)

    def test_real_exemption_list_names_the_pinned_tool_version(self):
        data = json.loads(g.EXEMPT.read_text(encoding="utf-8"))
        self.assertEqual(data["arac"]["ad"], "dart_code_linter")
        workflow = (g.ROOT / ".github" / "workflows" / "dead-code.yml").read_text(encoding="utf-8")
        self.assertRegex(
            workflow,
            rf"(?m)^\s*run:\s*dart pub global activate dart_code_linter {re.escape(data['arac']['surum'])}\s*$")

    def test_real_exemptions_all_carry_reason_ticket_and_end_condition(self):
        data = json.loads(g.EXEMPT.read_text(encoding="utf-8"))
        self.assertTrue(data["muaf"])
        for e in data["muaf"]:
            for field in ("gerekce", "bilet", "sona_erme", "kategori"):
                self.assertTrue(str(e.get(field, "")).strip(), (e.get("yol"), field))


if __name__ == "__main__":
    unittest.main()
