"""O2-113: `tool/speed_check/run.py` reads a made-up device log. No device is started."""
import contextlib
import hashlib
import importlib.util
import io
import json
import plistlib
import tempfile
import unittest
from pathlib import Path
from unittest import mock

ROOT = Path(__file__).resolve().parent.parent


def load(name):
    spec = importlib.util.spec_from_file_location(f"speed_{name}", ROOT / f"tool/speed_check/{name}.py")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


run = load("run")
report = load("report")

BEGAN = 1766500000.0
START = ("ActivityTaskManager: START u0 {act=android.intent.action.MAIN flg=0x10000000 "
         "cmp=com.yulalab.ostinato/.MainActivity} with LAUNCH_SINGLE_TOP from uid 2000")


def row(at, text, tag="I flutter : "):
    return f"        {BEGAN + at:.3f}  4711  4742 {tag}{text}\n"


def speed(at, record):
    return row(at, run.TAG + json.dumps(record, separators=(",", ":")))


def parts(at, record, count=3):
    """The same cut as `speedLines` in scenes.dart."""
    text = json.dumps(record)
    size = -(-len(text) // count)
    return [speed(at, {"k": "part", "of": f"{record['k']}-{record['run']}", "i": i, "n": count,
                       "d": text[i * size:(i + 1) * size]}) for i in range(count)]


def device_log(start, body=(), took=1.25):
    return "".join([
        row(0, START, "I "),
        row(0.4, "Displayed com.yulalab.ostinato/.MainActivity for user 0: +412ms", "I ActivityTaskManager: "),
        speed(took, {"k": "stage", "start": start}),
        speed(took, {"k": "device", "build": "profile", "os": "android"}),
        *body,
        speed(9, {"k": "end", "start": start}),
    ])


class OneStartTest(unittest.TestCase):
    def test_opening_runs_from_the_system_line_to_the_stage_line(self):
        got = run.one_start(device_log(3, [speed(3, {"k": "list_first", "run": 3, "warmup": False, "ms": 90.5})]), 3)
        self.assertEqual(got[-1], {"k": "open", "run": 3, "warmup": False, "ms": 1250.0})
        self.assertEqual([r["k"] for r in got], ["device", "list_first", "open"])

    def test_first_and_last_start_give_no_opening_and_two_warm_up(self):
        opens = {i: [r for r in run.one_start(device_log(i), i) if r["k"] == "open"] for i in (0, 1, 2, 3, 22, 23)}
        self.assertEqual({i: [r["warmup"] for r in found] for i, found in opens.items()},
                         {0: [], 1: [True], 2: [True], 3: [False], 22: [False], 23: []})

    def test_parts_join_to_the_record(self):
        scene = {"k": "scroll", "run": 1, "warmup": False, "frames": [[1.5, 2.25]] * 40}
        self.assertIn(scene, run.one_start(device_log(23, parts(4, scene)), 23))

    def test_a_missing_doubled_or_swapped_part_stops(self):
        scene = {"k": "scroll", "run": 1, "warmup": False, "frames": [[1.5, 2.25]] * 40}
        a, b, c = parts(4, scene)
        for body in ([a, c], [b, c], [a, b], [a, b, b, c], [b, a, c]):
            with self.assertRaisesRegex(run.Stop, "parts in the device log"):
                run.one_start(device_log(23, body), 23)

    def test_a_cut_line_stops(self):
        with self.assertRaisesRegex(run.Stop, "cut line"):
            run.one_start(device_log(3, [row(4, run.TAG + '{"k":"list_first","ru')]), 3)

    def test_a_wrong_start_number_stops(self):
        with self.assertRaisesRegex(run.Stop, "the app counts start 2, this is start 3"):
            run.one_start(device_log(2), 3)

    def test_a_failed_scene_stops_with_its_reason(self):
        text = device_log(23, [speed(5, {"k": "failed", "start": 23, "error": "not reached: practice runs"})])
        with self.assertRaisesRegex(run.Stop, "start 23: not reached: practice runs"):
            run.one_start(text, 23)

    def test_no_or_two_start_lines_of_the_system_stop(self):
        text = device_log(3)
        for broken, count in ((text.replace(START, "other"), 0), (row(0, START, "I ") + text, 2)):
            with self.assertRaisesRegex(run.Stop, f"{count} start lines"):
                run.one_start(broken, 3)

    def test_no_or_two_stage_lines_stop(self):
        text = device_log(3)
        for broken in (text.replace('"stage"', '"other"'), text + speed(10, {"k": "stage", "start": 3})):
            with self.assertRaisesRegex(run.Stop, "no single stage and end line"):
                run.one_start(broken, 3)

    def test_the_simulator_counts_from_the_given_time(self):
        text = "".join(line.strip() + "\n" for line in device_log(3).splitlines())
        self.assertEqual(run.one_start(text, 3, BEGAN + 0.25)[-1]["ms"], 1000.0)


class WholeRunTest(unittest.TestCase):
    def device(self, serial, app, wipe):
        for start in range(run.STARTS):
            body = []
            if 2 < start < 23:
                body.append(speed(3, {"k": "list_first", "run": start, "warmup": False, "ms": 100}))
            if start == 23:
                body += [speed(3, {"k": "list_again", "run": i, "warmup": i < 2, "ms": 50}) for i in range(22)]
                for k in ("scroll", "practice"):
                    for i in range(6):
                        body += parts(4, {"k": k, "run": i, "warmup": i == 0, "frames": [[4.0, 5.0, 16.0 * n] for n in range(600)]})
            yield run.one_start(device_log(start, body), start)

    def go(self, folder, loads):
        out = Path(folder) / "speed.log"
        app = Path(folder) / "x.apk"
        app.write_bytes(b"made up")
        said = io.StringIO()
        with mock.patch.object(run, "android", self.device), \
                mock.patch.object(run.os, "getloadavg", side_effect=[(v, 0, 0) for v in loads]), \
                mock.patch.object(run.sys, "argv", ["run.py", "android", "--serial", "emulator-5554",
                                                    "--app", str(app), "--out", str(out)]), \
                contextlib.redirect_stdout(said), contextlib.redirect_stderr(said):
            return run.main(), out.read_text(encoding="utf-8")

    def test_24_starts_make_a_log_the_report_accepts(self):
        with tempfile.TemporaryDirectory() as folder:
            code, text = self.go(folder, [3.0, 4.0])
        self.assertEqual(code, 0)
        table, good = report.report(report.records(text))
        self.assertTrue(good)
        self.assertIn("| open | 20 | 1250.0 |", table)
        self.assertIn("| practice | 3000 | 5.0 |", table)
        named = next(r for r in report.records(text) if r["k"] == "app")
        self.assertEqual(named["sha256"], hashlib.sha256(b"made up").hexdigest())
        self.assertRegex(named["commit"], "^[0-9a-f]{40}$")

    def test_a_busy_mac_at_the_end_is_no_result(self):
        with tempfile.TemporaryDirectory() as folder:
            code, text = self.go(folder, [3.0, 40.0])
        self.assertEqual(code, 2)
        with self.assertRaises(report.Incomplete):
            report.report(report.records(text))

    def test_a_real_phone_is_refused_before_anything_is_cleared(self):
        with mock.patch.object(run, "sh") as sh, self.assertRaisesRegex(run.Stop, "only an emulator"):
            next(run.android("R5CT10ABCDE", "x.apk"))
        sh.assert_not_called()

    def test_an_app_already_on_the_emulator_is_not_removed_unasked(self):
        for wipe, uninstalled in ((False, 0), (True, 1)):
            calls = []

            def sh(*cmd, **_):
                calls.append(cmd)
                if "install" in cmd:
                    raise run.Stop("enough")
                return f"package:{run.PACKAGE}\n" if "packages" in cmd else ""

            with mock.patch.object(run, "sh", sh), self.assertRaisesRegex(run.Stop, "enough" if wipe else "--wipe"):
                next(run.android("emulator-5554", "x.apk", wipe))
            self.assertEqual(sum("uninstall" in c for c in calls), uninstalled)

    def test_the_simulator_needs_its_full_id_and_our_app_before_anything_is_removed(self):
        udid = "0A1B2C3D-0A1B-0A1B-0A1B-0A1B2C3D4E5F"
        with tempfile.TemporaryDirectory() as folder, \
                mock.patch.object(run.subprocess, "run") as started:
            for name in ("booted", "iPhone 17"):
                with self.assertRaisesRegex(run.Stop, "full id"):
                    next(run.ios(name, folder, True))
            with self.assertRaises(OSError):
                next(run.ios(udid, folder, True))
            (Path(folder) / "Info.plist").write_bytes(plistlib.dumps({"CFBundleIdentifier": "other"}))
            with self.assertRaisesRegex(run.Stop, "not the Ostinato app"):
                next(run.ios(udid, folder, True))
            started.assert_not_called()

    def test_a_simulator_that_cannot_be_asked_or_holds_the_app_is_left_alone(self):
        udid = "0A1B2C3D-0A1B-0A1B-0A1B-0A1B2C3D4E5F"
        with tempfile.TemporaryDirectory() as folder:
            (Path(folder) / "Info.plist").write_bytes(plistlib.dumps({"CFBundleIdentifier": run.PACKAGE}))
            for answer, reason in (({"side_effect": run.Stop("simctl: no such device")}, "no such device"),
                                   ({"return_value": run.PACKAGE}, "--wipe")):
                with mock.patch.object(run, "sh", **answer) as sh, self.assertRaisesRegex(run.Stop, reason):
                    next(run.ios(udid, folder))
                self.assertEqual([c.args[2] for c in sh.call_args_list], ["listapps"])


if __name__ == "__main__":
    unittest.main()
