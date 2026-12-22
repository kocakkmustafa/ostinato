import contextlib
import io
import os
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, os.path.dirname(__file__))
import merge_lcov  # noqa: E402

TOOLS = Path(__file__).resolve().parent.parent / "tools"
sys.path.insert(0, str(TOOLS))
import check_coverage  # noqa: E402

A = "SF:lib/a.dart\nDA:1,1\nDA:2,0\nDA:3,0\nLF:3\nLH:1\nend_of_record\n"
B = "SF:lib/a.dart\nDA:1,0\nDA:2,2\nDA:3,0\nLF:3\nLH:1\nend_of_record\nSF:lib/b.dart\nDA:5,4\nLF:1\nLH:1\nend_of_record\n"
WHOLE = "SF:lib/a.dart\nDA:1,1\nDA:2,2\nDA:3,0\nLF:3\nLH:2\nend_of_record\nSF:lib/b.dart\nDA:5,4\nLF:1\nLH:1\nend_of_record\n"


class MergeLcovTest(unittest.TestCase):
    def test_union_sums_hits_and_recomputes_totals(self):
        merged = merge_lcov.render(merge_lcov.merge([A, B]))
        self.assertEqual(merge_lcov.parse(merged), merge_lcov.parse(WHOLE))
        self.assertEqual(check_coverage.parse_lcov(merged), {"lib/a.dart": [3, 2], "lib/b.dart": [1, 1]})

    def test_merged_equals_unsharded_for_checker(self):
        merged = merge_lcov.render(merge_lcov.merge([A, B]))
        self.assertEqual(check_coverage.percent(check_coverage.parse_lcov(merged), "lib/"),
                         check_coverage.percent(check_coverage.parse_lcov(WHOLE), "lib/"))
        self.assertEqual(check_coverage.parse_da(merged), check_coverage.parse_da(WHOLE))

    def test_order_independent(self):
        self.assertEqual(merge_lcov.render(merge_lcov.merge([A, B])), merge_lcov.render(merge_lcov.merge([B, A])))

    def test_cli_fail_closed(self):
        with tempfile.TemporaryDirectory() as d:
            out, empty, ok = Path(d, "o.info"), Path(d, "e.info"), Path(d, "a.info")
            empty.write_text("")
            ok.write_text(A)
            self.assertEqual(merge_lcov.main(["m", str(out), str(ok), str(Path(d, "nope.info"))]), 2)
            self.assertEqual(merge_lcov.main(["m", str(out), str(ok), str(empty)]), 2)
            junk = Path(d, "j.info")
            junk.write_text("TN:\nnot an lcov record\n")
            self.assertEqual(merge_lcov.main(["m", str(out), str(ok), str(junk)]), 2)
            self.assertEqual(merge_lcov.main(["m", str(out), str(ok)]), 0)
            self.assertTrue(out.is_file())

    def test_cli_stops_on_a_damaged_or_truncated_shard(self):
        broken = {
            "no end": A.replace("end_of_record\n", ""),
            "cut in the middle of a line": B[:B.index("DA:2") + 4],
            "record left open": A.replace("end_of_record\n", "") + B,
            "lines lost": A.replace("DA:2,0\n", ""),
            "unreadable number": A.replace("DA:2,0", "DA:2,x"),
            "all lines lost": "SF:lib/a.dart\nLF:3\nLH:0\nend_of_record\n",
            "file name lost": A.replace("lib/a.dart", ""),
            "totals lost": A.replace("LH:1\n", ""),
        }
        with tempfile.TemporaryDirectory() as d:
            out, ok, bad = Path(d, "o.info"), Path(d, "a.info"), Path(d, "bad.info")
            ok.write_text(A)
            for name, text in broken.items():
                with self.subTest(name=name):
                    bad.write_text(text)
                    printed = io.StringIO()
                    with contextlib.redirect_stdout(printed):
                        code = merge_lcov.main(["m", str(out), str(ok), str(bad)])
                    self.assertEqual(code, 2)
                    self.assertIn("damaged or truncated", printed.getvalue())
                    self.assertFalse(out.exists())


if __name__ == "__main__":
    unittest.main()
