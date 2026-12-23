"""O2-113: the reader of the speed check, on made-up logs (no device)."""
import importlib.util
import json
import pathlib
import unittest

PATH = pathlib.Path(__file__).resolve().parent.parent / "tool/speed_check/report.py"
spec = importlib.util.spec_from_file_location("speed_report", PATH)
m = importlib.util.module_from_spec(spec)
spec.loader.exec_module(m)


def log(build="profile", load=8.0, open_ms=1200, frame=(4.0, 6.0), opens=20):
    rs = [{"k": "device", "build": build}, {"k": "load", "load": load}]
    rs += [{"k": "open", "warmup": True, "ms": 9000}] * 2
    rs += [{"k": "open", "warmup": False, "ms": open_ms}] * opens
    rs += [{"k": "list_first", "warmup": False, "ms": 400}] * 20
    rs += [{"k": "list_again", "warmup": False, "ms": 90}] * 20
    for k in ("scroll", "practice"):
        rs += [{"k": k, "warmup": False, "frames": [list(frame)] * 50}] * 5
    rs.append({"k": "load", "load": load})
    return "\n".join("I flutter : " + m.TAG + json.dumps(r) for r in rs)


class SpeedReportTest(unittest.TestCase):
    def run_log(self, **kw):
        return m.report(m.records(log(**kw)))

    def test_inside_and_warmup_not_counted(self):
        table, good = self.run_log()
        self.assertTrue(good)
        self.assertNotIn("9000", table)

    def test_over_a_limit(self):
        self.assertFalse(self.run_log(open_ms=2501)[1])
        self.assertFalse(self.run_log(frame=(4.0, 16.8))[1])
        self.assertTrue(self.run_log(open_ms=2500)[1])

    def test_one_frozen_frame_is_over(self):
        self.assertEqual(m.verdict(5, 5, 701, 16.7, 33.3, 700), "over")
        self.assertEqual(m.verdict(5, 5, 5000, 2500, None, 5000), "over")

    def test_debug_build_gets_no_verdict(self):
        table, good = self.run_log(build="debug", open_ms=9999)
        self.assertTrue(good)
        self.assertIn("no verdict (debug)", table)

    def test_not_complete(self):
        for kw in ({"opens": 19}, {"load": 26.0}):
            with self.assertRaises(m.Incomplete):
                self.run_log(**kw)
        with self.assertRaises(m.Incomplete):
            m.records("x " + m.TAG + '{"k": "op')

    def test_nearest_rank(self):
        self.assertEqual(m.rank(range(1, 21), .9), 18)


if __name__ == "__main__":
    unittest.main()
