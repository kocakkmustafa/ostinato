"""O2-113: the reader of the speed check, on made-up logs (no device)."""
import importlib.util
import json
import pathlib
import unittest

PATH = pathlib.Path(__file__).resolve().parent.parent / "tool/speed_check/report.py"
spec = importlib.util.spec_from_file_location("speed_report", PATH)
m = importlib.util.module_from_spec(spec)
spec.loader.exec_module(m)


def log(build="profile", load=8.0, open_ms=1200, frame=(4.0, 6.0), opens=20, frames=600):
    rs = [{"k": "load", "load": load}, {"k": "device", "build": build, "os": "android"}]
    rs += [{"k": "open", "run": i, "warmup": True, "ms": 9000} for i in (1, 2)]
    rs += [{"k": "open", "run": i + 3, "warmup": False, "ms": open_ms} for i in range(opens)]
    rs += [{"k": "list_first", "run": i + 3, "warmup": False, "ms": 400} for i in range(20)]
    rs += [{"k": "list_again", "run": i + 2, "warmup": False, "ms": 90} for i in range(20)]
    for k in ("scroll", "practice"):
        rs += [{"k": k, "run": i + 1, "warmup": False,
                "frames": [[*frame, 16.0 * n] for n in range(frames)]} for i in range(5)]
    rs.append({"k": "load", "load": load})
    rs.append({"k": "complete", "starts": 24})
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
        self.assertIsNone(good)
        self.assertIn("no verdict (debug)", table)

    def test_not_complete(self):
        for kw in ({"opens": 19}, {"load": 26.0}, {"frames": 599}, {"open_ms": -3}):
            with self.assertRaises(m.Incomplete):
                self.run_log(**kw)
        with self.assertRaises(m.Incomplete):
            m.records("x " + m.TAG + '{"k": "op')

    def test_two_logs_never_make_one_result(self):
        # Each half is refused; before, both together were accepted.
        rs = m.records(log())
        no_end_load = [r for i, r in enumerate(rs) if i != len(rs) - 2]
        stopped = [{"k": "load", "load": 8.0}]
        for found in (no_end_load, stopped, no_end_load + stopped, stopped + no_end_load,
                      rs[:-1], rs + rs, rs + stopped):
            with self.assertRaises(m.Incomplete):
                m.report(found)
        self.assertEqual(m.main(["a.log", "b.log"]), 2)

    def test_a_doubled_run_does_not_stand_in_for_a_missing_one(self):
        rs = m.records(log())
        for r in rs:
            if r["k"] == "open" and r["run"] == 22:
                r["run"] = 21
        with self.assertRaisesRegex(m.Incomplete, "open: runs"):
            m.report(rs)

    def test_a_profile_build_of_another_system_is_no_result(self):
        rs = m.records(log())
        rs[1]["os"] = "ios"
        with self.assertRaises(m.Incomplete):
            m.report(rs)

    def test_a_late_frame_is_named_without_a_limit(self):
        rs = m.records(log())
        for r in rs:
            if r["k"] == "practice" and r["run"] == 5:
                r["frames"][-1][2] += 484
        table, good = m.report(rs)
        self.assertTrue(good)
        self.assertIn("practice: at least 600 frames in a run, longest time from one frame to the next 500 ms", table)

    def test_nearest_rank(self):
        self.assertEqual(m.rank(range(1, 21), .9), 18)


if __name__ == "__main__":
    unittest.main()
