"""validate_layout_tokens: ham aralık/yazı/yarıçap sayısı TAVANI (ratchet) — OST-108.

Kabul: tavanı aşan sentetik girdi → çıkış ≠ 0; tavanın altı/eşiti → 0;
tavan dosyası yok/bozuk → ≠ 0; tarayıcı kör (vakum) → ≠ 0.
"""

import contextlib
import io
import json
import tempfile
import unittest
from pathlib import Path

import validate_layout_tokens as v

SRC = """\
class A {
  void f() {
    final a = const EdgeInsets.all(12);
    final b = const EdgeInsets.symmetric(horizontal: 16, vertical: 8);
    final c = BorderRadius.circular(8);
    final d = const SizedBox(height: 12);
    final e = hankenText(size: 14);
    final f = TextStyle(fontSize: 13);
    final g = const EdgeInsets.all(OstinatoSpace.md);
    final h = BorderRadius.circular(OstinatoRadius.sm);
    final i = const EdgeInsets.all(0);
  }
}
"""


def write_lib(root, files):
    lib = Path(root) / "lib"
    for name, text in files.items():
        p = lib / name
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_text(text, encoding="utf-8")
    return lib


def run_main(lib, ceiling):
    out = io.StringIO()
    with contextlib.redirect_stdout(out):
        code = v.main(lib, ceiling)
    return code, out.getvalue()


def write_ceiling(root, spacing, typography, radius):
    p = Path(root) / "ceiling.json"
    p.write_text(json.dumps({"spacing": spacing, "typography": typography,
                             "radius": radius}), encoding="utf-8")
    return p


class LayoutTokenRatchetTest(unittest.TestCase):
    def test_counts_raw_literals_not_tokens(self):
        with tempfile.TemporaryDirectory() as d:
            lib = write_lib(d, {"a.dart": SRC})
            c = v.count_literals(lib)
        # spacing: all(12) + 16 + 8 + SizedBox 12 = 4; sıfır ve token sayılmaz
        self.assertEqual(c, {"spacing": 4, "typography": 2, "radius": 1})

    def test_counts_wrap_gaps_square_boxes_and_plain_radius(self):
        got = v.count_source(
            "Wrap(spacing: 8, runSpacing: 4); SizedBox.square(dimension: 48);"
            "GlassCard(borderRadius: 18);")
        self.assertEqual(got, {"spacing": 3, "typography": 0, "radius": 1})
        clean = v.count_source(
            "Wrap(spacing: OstinatoSpace.sm, runSpacing: 0);"
            "SizedBox.square(dimension: OstinatoSize.touch);"
            "GlassCard(borderRadius: OstinatoRadius.lgPlus);"
            "Card(borderRadius: BorderRadius.circular(9));")
        self.assertEqual(clean, {"spacing": 0, "typography": 0, "radius": 1})

    def test_counts_offsets_dividers_helpers_and_defaults(self):
        got = v.count_source(
            "PositionedDirectional(start: 16, top: 0); Divider(height: 28);"
            "_gap(14); G({this.borderRadius = 22});")
        self.assertEqual(got, {"spacing": 3, "typography": 0, "radius": 1})

    def test_box_counts_only_its_own_arguments(self):
        got = v.count_source(
            "SizedBox(width: OstinatoSize.icon, child: Text(s,"
            " style: hankenText(height: 1.4)));"
            "SizedBox(child: SizedBox(height: 9));")
        self.assertEqual(got["spacing"], 1)

    def test_whole_value_is_read(self):
        """Brackets, a choice and a line break inside a value hide nothing."""
        for src, want in (
            ("SizedBox(height: math.max(8, h));", 1),
            ("SizedBox(height: (compact ? 8 : 12));", 2),
            ("Positioned(left: center -\n 11 + (w - 8) / 2);", 2),
            ("Positioned(top: (box - dot) / 2);", 0),
            ("Positioned(top: (box - dot) / 20);", 1),
            ("SizedBox(height: h / 2);", 1),
            ("Wrap(spacing: wide ? f(a, 9) : 4);", 2),
            ("SizedBox(child: Text(':('), height: 8);", 1),
            ("SizedBox(height: s == ']' ? 8 : 12);", 2),
        ):
            self.assertEqual(v.count_source(src)["spacing"], want, src)
        got = v.count_source("G(borderRadius: compact ? 8 : 12);"
                             "hankenText(size: math.min(\n15, s));")
        self.assertEqual(got, {"spacing": 0, "typography": 1, "radius": 2})
        for src, want in (
            ("G(borderRadius: (compact ? 8 : 12));", 2),
            ("G(borderRadius: math.max(8, r));", 1),
            ("G(borderRadius: a ? BorderRadius.circular(9) : f(7));", 2),
        ):
            self.assertEqual(v.count_source(src)["radius"], want, src)

    def test_every_pattern_is_in_the_synthetic_control(self):
        """A single dead pattern is noticed, not only all of them at once."""
        dead = v.re.compile(r"(?!x)(x)")
        for name in ("SIZEDBOX", "POSITIONED", "NAMED_SIDE", "GAP_CALL",
                     "NAMED_GAP", "NAMED_RADIUS", "FONT_SIZE", "NAMED_SIZE",
                     "NAMED_WH"):
            saved = getattr(v, name)
            try:
                setattr(v, name, dead)
                self.assertTrue(v.synthetic_control(), name)
            finally:
                setattr(v, name, saved)
        for key, saved in v.PATTERNS.items():
            try:
                v.PATTERNS[key] = dead
                self.assertTrue(v.synthetic_control(), key)
            finally:
                v.PATTERNS[key] = saved

    def test_real_tree_that_is_not_read_is_red(self):
        """With a ceiling of 0 the token uses show that the tree was read."""
        saved = v.LIB
        with tempfile.TemporaryDirectory() as d:
            lib = write_lib(d, {"a.dart": "final x = 1;\n"})
            try:
                v.LIB = lib.resolve()
                code, out = run_main(lib, write_ceiling(d, 0, 0, 0))
            finally:
                v.LIB = saved
        self.assertEqual(code, 1, out)
        self.assertIn("VAKUM", out)

    def test_committed_ceiling_is_zero(self):
        """O2-080: no raw spacing, type or radius number in the scanned forms."""
        root = Path(__file__).resolve().parent.parent
        self.assertEqual(
            v.load_ceiling(root / "tools" / "layout_token_ceiling.v1.json"),
            {"spacing": 0, "typography": 0, "radius": 0})

    def test_over_ceiling_is_red(self):
        with tempfile.TemporaryDirectory() as d:
            lib = write_lib(d, {"a.dart": SRC})
            ceil = write_ceiling(d, 3, 2, 1)
            code, out = run_main(lib, ceil)
        self.assertEqual(code, 1, out)
        self.assertIn("spacing", out)

    def test_each_category_over_ceiling_is_red(self):
        for cat, vals in (("typography", (4, 1, 1)), ("radius", (4, 2, 0))):
            with tempfile.TemporaryDirectory() as d:
                lib = write_lib(d, {"a.dart": SRC})
                code, out = run_main(lib, write_ceiling(d, *vals))
            self.assertEqual(code, 1, f"{cat}: {out}")
            self.assertIn(cat, out)

    def test_at_ceiling_is_green(self):
        with tempfile.TemporaryDirectory() as d:
            lib = write_lib(d, {"a.dart": SRC})
            code, out = run_main(lib, write_ceiling(d, 4, 2, 1))
        self.assertEqual(code, 0, out)

    def test_below_ceiling_is_green_and_hints_lowering(self):
        with tempfile.TemporaryDirectory() as d:
            lib = write_lib(d, {"a.dart": SRC})
            code, out = run_main(lib, write_ceiling(d, 9, 9, 9))
        self.assertEqual(code, 0, out)
        self.assertIn("düşür", out)

    def test_new_literal_added_to_clean_baseline_is_red(self):
        with tempfile.TemporaryDirectory() as d:
            lib = write_lib(d, {"a.dart": SRC})
            ceil = write_ceiling(d, 4, 2, 1)
            self.assertEqual(run_main(lib, ceil)[0], 0)
            write_lib(d, {"b.dart": "final x = EdgeInsets.all(20);\n"})
            code, _ = run_main(lib, ceil)
        self.assertEqual(code, 1)

    def test_tokens_file_is_exempt(self):
        with tempfile.TemporaryDirectory() as d:
            lib = write_lib(d, {"a.dart": SRC,
                                "app/design/ostinato_tokens.dart":
                                "static const double md = 12;\n"
                                "final r = BorderRadius.circular(99);\n"})
            c = v.count_literals(lib)
        self.assertEqual(c["radius"], 1)

    def test_comments_are_ignored(self):
        with tempfile.TemporaryDirectory() as d:
            lib = write_lib(d, {"a.dart": "// EdgeInsets.all(12)\nfinal x = 1;\n"})
            c = v.count_literals(lib)
        self.assertEqual(c["spacing"], 0)

    def test_missing_or_broken_ceiling_is_red(self):
        with tempfile.TemporaryDirectory() as d:
            lib = write_lib(d, {"a.dart": SRC})
            code, _ = run_main(lib, Path(d) / "yok.json")
            self.assertEqual(code, 1)
            bad = Path(d) / "bad.json"
            bad.write_text('{"spacing": 4}', encoding="utf-8")
            code, _ = run_main(lib, bad)
            self.assertEqual(code, 1)

    def test_vacuum_empty_tree_is_red(self):
        with tempfile.TemporaryDirectory() as d:
            code, out = run_main(Path(d) / "yok" / "lib", write_ceiling(d, 0, 0, 0))
        self.assertEqual(code, 1, out)
        self.assertIn("VAKUM", out)

    def test_blind_scanner_is_red(self):
        saved = v.PATTERNS
        try:
            v.PATTERNS = {k: v.re.compile(r"(?!x)x") for k in saved}
            self.assertTrue(v.synthetic_control())
        finally:
            v.PATTERNS = saved

    def test_selftest_clean(self):
        self.assertEqual(v.selftest(), 0)

    def test_real_tree_within_committed_ceiling(self):
        root = Path(__file__).resolve().parent.parent
        code, out = run_main(root / "lib", root / "tools" / "layout_token_ceiling.v1.json")
        self.assertEqual(code, 0, out)


if __name__ == "__main__":
    unittest.main()
