"""validate_color_tokens: imza taraması için POZİTİF KONTROL + HEDEF KAPSAMA (OST-117).

Kapı semantiği (Yönetim kararı 2026-12-02): "renk varsayılanlı imza sayısı > 0"
nüfus boşluğu denetimi yerine sentetik pozitif kontrol + yardımcı imzalarının
(hankenText + monoText) gerçek ağaçta ayrıştırılması. Gevşeme yok: ham-hex
varsayılan, eksik yardımcı, boş/yanlış hedef yol hâlâ KIRMIZI.
"""

import contextlib
import io
import tempfile
import unittest
from pathlib import Path

import validate_color_tokens as v

THEME_OK = """\
TextStyle hankenText({
  double size = 14,
  Color? color,
}) => TextStyle(fontFamily: 'Hanken Grotesk', fontSize: size, color: color);

TextStyle monoText({
  double size = 9.5,
  Color? color,
}) => TextStyle(fontFamily: 'IBM Plex Mono', fontSize: size, color: color);
"""

# >= 30 metin-rengi çağrısı (VAKUM eşiği), hepsi token.
CALLS_OK = "".join(
    f"final a{i} = hankenText(size: 12, color: OstinatoColors.ink);\n" for i in range(32))


def run_main(lib):
    out = io.StringIO()
    with contextlib.redirect_stdout(out):
        code = v.main(lib)
    return code, out.getvalue()


def make_lib(root, files):
    lib = Path(root) / "lib"
    for name, text in files.items():
        p = lib / name
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_text(text, encoding="utf-8")
    return lib


class ColorTokenGateTest(unittest.TestCase):
    def test_synthetic_bad_signature_is_a_violation(self):
        # (i) sentetik ihlal → tarayıcı yakalar.
        _, defaults = v.scan_signatures(v.SYNTHETIC_BAD)
        self.assertEqual([(d[2]) for d in defaults], [True])
        self.assertEqual(v.synthetic_control(), [])

    def test_synthetic_clean_signature_is_not_a_violation(self):
        # (ii) temiz sentetik → ihlal değil.
        _, defaults = v.scan_signatures(v.SYNTHETIC_GOOD)
        self.assertEqual([(d[2]) for d in defaults], [False])

    def test_blind_scanner_makes_synthetic_control_fail(self):
        # Tarayıcı kör olursa (desen hiçbir şey bulmaz) pozitif kontrol KIRMIZI verir.
        saved = v.COLOR_DEFAULT
        try:
            v.COLOR_DEFAULT = v.re.compile(r"(?!x)x")
            self.assertTrue(v.synthetic_control())
            # ... ve kapının kendisi de KIRMIZI: temiz ağaç bile yeşil sayılmaz.
            with tempfile.TemporaryDirectory() as d:
                lib = make_lib(d, {"design/ostinato_theme.dart": THEME_OK, "a.dart": CALLS_OK})
                code, out = run_main(lib)
            self.assertEqual(code, 1, out)
            self.assertIn("SENTETİK POZİTİF KONTROL", out)
        finally:
            v.COLOR_DEFAULT = saved

    def test_clean_tree_with_helpers_and_zero_color_defaults_is_green(self):
        # Gerçek ağacın şekli: yardımcılar `Color? color` (varsayılansız), çağrılar token.
        with tempfile.TemporaryDirectory() as d:
            lib = make_lib(d, {"design/ostinato_theme.dart": THEME_OK, "a.dart": CALLS_OK})
            code, out = run_main(lib)
        self.assertEqual(code, 0, out)
        self.assertIn("hankenText", out)
        self.assertIn("monoText", out)

    def test_hex_default_in_helper_signature_is_red(self):
        theme = THEME_OK.replace("double size = 14,\n  Color? color,",
                                 "double size = 14,\n  Color color = Color(0xFF123456),")
        with tempfile.TemporaryDirectory() as d:
            lib = make_lib(d, {"design/ostinato_theme.dart": theme, "a.dart": CALLS_OK})
            code, out = run_main(lib)
        self.assertEqual(code, 1, out)
        self.assertIn("VARSAYILANI ham hex", out)

    def test_missing_target_path_is_red(self):
        # (iii) hedef yol yok → KIRMIZI.
        with tempfile.TemporaryDirectory() as d:
            code, out = run_main(Path(d) / "yok" / "lib")
        self.assertEqual(code, 1, out)
        self.assertIn("hiç .dart dosyası yok", out)

    def test_zero_helper_signatures_is_red(self):
        # (iii) yardımcı imza 0 → KIRMIZI (çağrılar dolu olsa bile).
        with tempfile.TemporaryDirectory() as d:
            lib = make_lib(d, {"a.dart": CALLS_OK})
            code, out = run_main(lib)
        self.assertEqual(code, 1, out)
        self.assertIn("hankenText, monoText", out)

    def test_one_helper_missing_is_red(self):
        theme = THEME_OK.split("TextStyle monoText")[0]
        with tempfile.TemporaryDirectory() as d:
            lib = make_lib(d, {"design/ostinato_theme.dart": theme, "a.dart": CALLS_OK})
            code, out = run_main(lib)
        self.assertEqual(code, 1, out)
        self.assertIn("monoText", out)

    def test_real_tree_is_green(self):
        # (iv) gerçek ağaç → yeşil.
        lib = Path(__file__).resolve().parent.parent / "lib"
        code, out = run_main(lib)
        self.assertEqual(code, 0, out)

    def test_builtin_selftest_still_passes(self):
        with contextlib.redirect_stdout(io.StringIO()):
            self.assertEqual(v.selftest(), 0)


if __name__ == "__main__":
    unittest.main()
