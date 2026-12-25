"""`tool/desk/desk.py` with made-up tools and made-up logs. No device is started, nothing is built."""
import contextlib
import hashlib
import importlib.util
import io
import json
import os
import plistlib
import re
import shutil
import signal
import subprocess
import sys
import tempfile
import time
import unittest
from pathlib import Path
from unittest import mock

ROOT = Path(__file__).resolve().parent.parent
spec = importlib.util.spec_from_file_location("desk", ROOT / "tool/desk/desk.py")
desk = importlib.util.module_from_spec(spec)
sys.modules["desk"] = desk
spec.loader.exec_module(desk)
spec = importlib.util.spec_from_file_location("lessons", ROOT / "tool/desk/lessons.py")
lessons = importlib.util.module_from_spec(spec)
spec.loader.exec_module(lessons)

UDID = "0A1B2C3D-0000-4000-8000-0A1B2C3D4E5F"
NOTES = {"k": "notes", "pending": 0, "correct": 40, "differentNote": 9, "couldNotHear": 7}
RESULT = {"k": "result", "phase": "finished", "heard": 7}


def lesson(notes=NOTES, result=RESULT, end=True, **more):
    records = [{**notes, **more}, {**result, **more}] + [{"k": "end"}] * end
    return "".join(f"     1.0 I flutter : OSTINATO_LESSON {json.dumps(r, separators=(',', ':'))}\n" for r in records)


def heard(half=None, whole=None, end=True):
    records = [{"k": "half", "phase": "finished", "correct": 4, "differentNote": 0, "couldNotHear": 4,
                "accuracy": "Accuracy Not measured", "why": "Too little was heard.", "card": False, **(half or {})},
               {"k": "clean", "phase": "finished", "correct": 8, "differentNote": 0, "couldNotHear": 0,
                "accuracy": "Accuracy 100%", "why": None, "card": False, **(whole or {})}]
    return "".join(f"OSTINATO_HEARD {json.dumps(r, separators=(',', ':'))}\n" for r in records + [{"k": "end"}] * end)


def runs(change=(), end=True):
    records = [{"k": "run", "n": n, "held": 60, "phase": "running", "why": None, "notJudged": 0} for n in (1, 2, 3)] + [
        {"k": "leave", "phase": "running"}, {"k": "back", "phase": "paused", "why": None},
        {"k": "on", "held": 60, "phase": "running", "why": None, "notJudged": 0}]
    for at, new in change:
        records[at] = {**records[at], **new}
    return "".join(f"OSTINATO_RUNS {json.dumps(r, separators=(',', ':'))}\n" for r in records + [{"k": "end"}] * end)


class VerdictTest(unittest.TestCase):
    def test_practices_that_go_on(self):
        self.assertEqual(desk.runs_verdict(runs()), (
            desk.PASS, "60, 60, 60 s, background: paused, then 60 s; notes not judged: 0, 0, 0"))
        ended = {"held": 12, "phase": "failed", "why": "clock_jump"}
        for text, wanted, words in [
                (runs(end=False), desk.INCOMPLETE, "no whole log"),
                ('OSTINATO_RUNS {"k":"failed","error":"x"}\n', desk.INCOMPLETE, "broke off: x"),
                (runs([(3, {"phase": "failed"})]), desk.INCOMPLETE, "over before"),
                (runs([(1, ended)]), desk.FAIL, "run 2 ended by itself after 12 s (failed, clock_jump)"),
                (runs([(4, {"phase": "running"})]), desk.FAIL, "it is running"),
                (runs([(5, ended)]), desk.FAIL, "after the background ended by itself")]:
            code, seen = desk.runs_verdict(text)
            self.assertEqual(code, wanted, seen)
            self.assertIn(words, seen)

    def test_half_heard_and_whole(self):
        code, seen = desk.heard_verdict(heard())
        self.assertEqual(code, desk.PASS)
        self.assertIn("Accuracy 100%", seen)
        for text, wanted, words in [
                (heard(end=False), desk.INCOMPLETE, "no whole log"),
                ('OSTINATO_HEARD {"k":"failed","error":"x"}\n', desk.INCOMPLETE, "broke off: x"),
                (heard(half={"couldNotHear": 0}), desk.INCOMPLETE, "did not play it as planned"),
                (heard(whole={"couldNotHear": 1}), desk.INCOMPLETE, "did not play it as planned"),
                (heard(half={"accuracy": "Accuracy 50%"}), desk.FAIL, "50%"),
                (heard(half={"accuracy": None}), desk.FAIL, "half heard shows"),
                (heard(half={"why": None}), desk.FAIL, "does not say"),
                (heard(half={"couldNotHear": 1, "correct": 7}), desk.INCOMPLETE, "did not play it as planned"),
                (heard(half={"card": True}), desk.FAIL, "closed card"),
                (heard(whole={"accuracy": "Accuracy Not measured"}), desk.FAIL, "has no result"),
                (heard(whole={"card": True}), desk.FAIL, "closed card")]:
            code, seen = desk.heard_verdict(text)
            self.assertEqual(code, wanted, seen)
            self.assertIn(words, seen)

    def test_a_lesson(self):
        self.assertEqual(desk.lesson_verdict(lesson(), new=False), (desk.PASS, "49 notes heard, last run finished"))
        self.assertEqual(desk.lesson_verdict(lesson(end=False), new=False)[0], desk.INCOMPLETE)
        self.assertEqual(desk.lesson_verdict(lesson(result={**RESULT, "phase": "failed"}), new=False)[0], desk.FAIL)
        broke = 'OSTINATO_LESSON {"k":"failed","error":"Bad state: no made-up microphone"}\n'
        self.assertEqual(desk.lesson_verdict(broke, new=True),
                         (desk.INCOMPLETE, "the lesson broke off: Bad state: no made-up microphone"))
        with self.assertRaisesRegex(desk.Stop, "cut line"):
            desk.lesson_verdict('OSTINATO_LESSON {"k":"no', new=False)

    def test_in_the_new_way_dart_may_not_have_answered(self):
        self.assertEqual(desk.lesson_verdict(lesson(fallbacks=0), new=True)[0], desk.PASS)
        code, seen = desk.lesson_verdict(lesson(fallbacks=1), new=True)
        self.assertEqual(code, desk.FAIL)
        self.assertIn("1 answered by Dart instead", seen)

    def test_the_piano(self):
        self.assertEqual(desk.piano_verdict("x PIANO_PILOT PASS pairs\nx PIANO_PILOT DONE passed=9 failed=0\n"),
                         (desk.PASS, "9 passed, 0 failed"))
        for text, code in [("PIANO_PILOT PASS a\n", desk.INCOMPLETE),
                           ("PIANO_PILOT DONE passed=0 failed=0\n", desk.FAIL),
                           ("PIANO_PILOT FAIL lost keys\nPIANO_PILOT DONE passed=8 failed=1\n", desk.FAIL),
                           ("PIANO_PILOT FAIL lost keys\nPIANO_PILOT DONE passed=8 failed=0\n", desk.FAIL),
                           ("PIANO_PILOT DONE passed=8 failed=0\n" * 2, desk.INCOMPLETE),
                           ("PIANO_PILOT FAIL keyboard found · CoreMIDI -10844\nPIANO_PILOT DONE passed=0 failed=1\n",
                            desk.INCOMPLETE)]:
            self.assertEqual(desk.piano_verdict(text)[0], code, text)

    def test_the_voice_table(self):
        """The three endings of metrics.py, and nothing else, are understood."""
        metrics = (ROOT / "tool/voice_pilot/metrics.py").read_text(encoding="utf-8")
        for text, code in [("limits 1 to 3 hold in the shown classes", desk.PASS),
                           ("at least one limit fails", desk.FAIL),
                           ("nothing shown, too few notes", desk.INCOMPLETE)]:
            self.assertIn(f"'{text}'", metrics)
            self.assertEqual(desk.voice_verdict(f"table\nnot shown: none\nRESULT: {text}\n")[0], code)
        self.assertEqual(desk.voice_verdict("")[0], desk.INCOMPLETE)


class PackageTest(unittest.TestCase):
    def test_the_voice_data_has_to_be_there(self):
        with tempfile.TemporaryDirectory() as folder:
            round_ = desk.Round(mock.Mock(data=str(Path(folder) / "gone.zip"), out=folder, app=[]))
            with mock.patch.object(desk, "dirty", return_value=""), mock.patch.object(desk, "sh"):
                with self.assertRaisesRegex(desk.Stop, "neither vocadito.zip"):
                    round_.voice()

    def test_never_a_release_build(self):
        for parts in desk.PARTS.values():
            for part in parts:
                command = desk.build_command(part, "android-arm64")
                self.assertIn(f"--{part.mode}", command)
                self.assertNotIn("--release", command)
                self.assertTrue((ROOT / part.entry).exists(), part.entry)
                self.assertNotIn("lib/", part.entry)
        with self.assertRaisesRegex(desk.Stop, "only debug and profile"):
            desk.build_command(desk.Part("x", "android", "release", "tool/speed_check/app.dart"), "android-arm64")

    def test_the_made_up_microphone_only_in_debug_builds(self):
        for part in sum(desk.PARTS.values(), []):
            if desk.FAKE[0] in part.defines:
                self.assertEqual(part.mode, "debug")

    def test_the_lessons_of_the_real_pubspec(self):
        before = (ROOT / "pubspec.yaml").read_text(encoding="utf-8")
        after = lessons.with_lessons(before)
        languages = re.findall(r"- path: (assets/l10n/\S+)\.ear\.json\n", before)
        self.assertEqual(len(languages), 12)
        added = [f"    - content/v1/{c}/" for c in ("voc", "pno")]
        added += [f"    - path: {x}.{c}.json" for x in languages for c in ("voc", "pno")]
        for line in added:
            self.assertEqual(after.count(line + "\n"), 1, line)
            self.assertTrue((ROOT / line.split("- ")[1].removeprefix("path: ")).exists(), line)
        left = after
        for line in added:
            tail = "" if line.endswith("/") else "\n      transformers:\n        - package: l10n_compact"
            left = left.replace(line + tail + "\n", "")
        self.assertEqual(left, before)
        with self.assertRaises(ValueError):
            lessons.with_lessons(before.replace("content/v1/ear/", "content/v1/oor/"))

    def test_the_pubspec_comes_back_after_a_failure(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            file = root / "pubspec.yaml"
            file.write_bytes((ROOT / "pubspec.yaml").read_bytes())
            look = [sys.executable, "-c", "import sys; sys.exit(7 if 'content/v1/voc/' in open('pubspec.yaml').read() else 0)"]
            self.assertEqual(lessons.run(look, root), 7)
            self.assertEqual(file.read_bytes(), (ROOT / "pubspec.yaml").read_bytes())
            with self.assertRaises(FileNotFoundError):
                lessons.run(["/no/such/tool"], root)
            self.assertEqual(file.read_bytes(), (ROOT / "pubspec.yaml").read_bytes())

    def test_the_pubspec_comes_back_when_the_terminal_closes(self):
        for signal_ in (signal.SIGTERM, signal.SIGHUP):
            with tempfile.TemporaryDirectory() as folder:
                root = Path(folder)
                (root / "tool/desk").mkdir(parents=True)
                shutil.copy(ROOT / "tool/desk/lessons.py", root / "tool/desk")
                shutil.copy(ROOT / "pubspec.yaml", root)
                file = root / "pubspec.yaml"
                p = subprocess.Popen([sys.executable, root / "tool/desk/lessons.py", "sleep", "5"], stderr=subprocess.DEVNULL)
                until = time.time() + 20
                while "content/v1/voc/" not in file.read_text() and time.time() < until:
                    time.sleep(.05)
                self.assertIn("content/v1/voc/", file.read_text())
                time.sleep(.3)
                p.send_signal(signal_)
                self.assertNotEqual(p.wait(20), 0)
                self.assertEqual(file.read_bytes(), (ROOT / "pubspec.yaml").read_bytes())

    def test_only_the_trial_is_built_with_the_lessons_and_only_behind_the_door(self):
        for name, wanted in (("trial", True), ("piano", False)):
            with tempfile.TemporaryDirectory() as folder:
                root, asked = Path(folder), []
                made = root / desk.APK.format("debug")
                made.parent.mkdir(parents=True)
                made.write_text("package")
                os.utime(made, (1, 1))  # up to date since long: no fault

                def ran(cmd, stdout, said="Built build/app\n", **_):
                    asked.append(cmd)
                    stdout.write(said.encode())
                    return mock.Mock(returncode=0)
                with mock.patch.object(desk, "ROOT", root), mock.patch.object(desk, "dirty", return_value=""), \
                        mock.patch.object(desk, "unprepared", return_value=[]), mock.patch.object(desk, "stop_gradle"), \
                        mock.patch.object(desk, "queue", return_value=["door"]), \
                        mock.patch.object(desk, "sh", return_value="arm64-v8a"), \
                        mock.patch.object(desk.shutil, "disk_usage", return_value=mock.Mock(free=30e9)), \
                        mock.patch.object(desk.subprocess, "run", ran), contextlib.redirect_stdout(io.StringIO()):
                    self.assertEqual(desk.build(desk.PARTS[name][0], "emulator-5554", root), made)
                    with mock.patch.object(desk.subprocess, "run", lambda c, **k: ran(c, said="nothing", **k)):
                        with self.assertRaisesRegex(desk.Stop, "the build failed"):
                            desk.build(desk.PARTS[name][0], "emulator-5554", root)
                self.assertEqual(asked[0][0], "door")
                self.assertEqual("lessons.py" in str(asked[0][2]), wanted)
                self.assertIn("flutter", asked[0])

    def test_the_number_of_an_ios_app_holds_its_dart_code(self):
        with tempfile.TemporaryDirectory() as folder:
            app = Path(folder) / "Runner.app"
            code = app / "Frameworks/App.framework/flutter_assets/kernel_blob.bin"
            code.parent.mkdir(parents=True)
            (app / "Frameworks/App.framework/App").write_text("always the same")
            code.write_text("one")
            first = desk.digest(app)
            self.assertEqual(desk.digest(app), first)
            code.write_text("two")
            self.assertNotEqual(desk.digest(app), first)

    def test_a_voice_measurement_has_to_be_whole(self):
        tracks = [{"id": str(i), "notes": [0, 0]} for i in range(40)]
        rows = [{"kind": "note", "condition": c, "track": str(t), "note": n}
                for c in ("clean", "phone") for t in range(40) for n in range(2)]
        rows += [{"kind": "noise", "noise": n, "level": v} for n in "abcde" for v in (-50, -35, -20)]
        gaps = lambda r, t=tracks: desk.voice_gaps("\n".join(map(json.dumps, r)), t)
        self.assertEqual(gaps(rows), "")
        self.assertIn("1 notes missing", gaps(rows[1:]))
        self.assertIn("14 of 15 noises", gaps(rows[:-1]))
        self.assertIn("2 of 40 recordings", gaps(rows, tracks[:2]))

    def test_the_keyboard_goes_into_a_copy(self):
        with tempfile.TemporaryDirectory() as folder:
            app = Path(folder) / "built/Runner.app"
            app.mkdir(parents=True)
            (app / "Info.plist").write_bytes(plistlib.dumps({"CFBundleIdentifier": desk.PACKAGE}))
            signed = []
            with mock.patch.object(desk, "sh", lambda *c, **k: signed.append(c)):
                copy = desk.allow_keyboard(app, Path(folder))
            self.assertEqual(plistlib.loads((copy / "Info.plist").read_bytes())["UIBackgroundModes"], ["audio"])
            self.assertNotIn("UIBackgroundModes", plistlib.loads((app / "Info.plist").read_bytes()))
            self.assertEqual(signed[0][0], "codesign")
            self.assertEqual(signed[0][-1], copy)
        shipped = plistlib.loads((ROOT / "ios/Runner/Info.plist").read_bytes())
        self.assertNotIn("audio", shipped.get("UIBackgroundModes", []))

    def test_no_build_from_a_dirty_worktree_or_a_full_disk(self):
        part = desk.PARTS["piano"][0]
        room = mock.Mock(free=30e9)
        with mock.patch.object(desk.shutil, "disk_usage", return_value=room), \
                mock.patch.object(desk, "dirty", return_value=" M lib/main.dart"):
            with self.assertRaisesRegex(desk.Stop, "not clean"):
                desk.build(part, "emulator-5554", Path("/nowhere"))
            room.free = 20e9
            with self.assertRaisesRegex(desk.Stop, "20 GB free"):
                desk.build(part, "emulator-5554", Path("/nowhere"))

    def test_a_fresh_worktree_hears_at_once_what_it_needs(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            self.assertEqual(desk.unprepared(root), ["flutter pub get --enforce-lockfile", "tool/fetch_pose_model.sh"])
            for file in (".dart_tool/package_config.json", "assets/models/pose_landmarker_full.v1.task"):
                (root / file).parent.mkdir(parents=True)
                (root / file).touch()
            self.assertEqual(desk.unprepared(root), [])
        self.assertIn("assets/models/pose_landmarker_full.v1.task", (ROOT / "pubspec.yaml").read_text())
        self.assertTrue((ROOT / "tool/fetch_pose_model.sh").exists())
        with mock.patch.object(desk.shutil, "disk_usage", return_value=mock.Mock(free=30e9)), \
                mock.patch.object(desk, "dirty", return_value=""), \
                mock.patch.object(desk, "unprepared", return_value=["tool/fetch_pose_model.sh"]):
            with self.assertRaisesRegex(desk.Stop, "fetch_pose_model"):
                desk.build(desk.PARTS["piano"][0], "emulator-5554", Path("/nowhere"))


ADB = r"""#!{python}
import os, sys
from pathlib import Path
state = Path(os.environ["FAKE"])
args = sys.argv[3:]
with open(state / "calls", "a") as f:
    f.write("adb " + " ".join(args) + "\n")
here = state / "installed"
if args[:4] == ["shell", "pm", "list", "packages"]:
    print("package:com.yulalab.ostinato" if here.exists() else "")
elif args[0] == "install":
    here.write_text(args[1])
elif args[0] == "uninstall":
    here.unlink()
elif args[:2] == ["shell", "pidof"]:
    sys.exit(0 if not (state / "dead").exists() else 1)
elif args[:2] == ["shell", "nproc"]:
    print(2)
elif args[:2] == ["shell", "cat"]:
    print("MemTotal:        2048000 kB")
elif args[:3] == ["shell", "dumpsys", "meminfo"]:
    print("           TOTAL PSS:   312345            TOTAL RSS:   400000")
elif args[:3] == ["shell", "dumpsys", "gfxinfo"]:
    print("Janky frames: 12 (3.00%)")
elif args[:3] == ["shell", "settings", "get"]:
    print(3)
elif args[0] == "exec-out":
    sys.stdout.write("picture")
elif args[:2] == ["logcat", "-d"]:
    sys.stdout.write(Path(here.read_text()).read_text())
"""


class RoundTest(unittest.TestCase):
    """Whole rounds: the package given with --app is the made-up device log itself."""

    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.dir = Path(folder.name).resolve()
        tools = self.dir / "bin"
        tools.mkdir()
        (tools / "adb").write_text(ADB.replace("{python}", sys.executable))
        (tools / "adb").chmod(0o755)
        self.load = 5.0
        for patch in (mock.patch.dict(os.environ, {"FAKE": str(self.dir), "PATH": f"{tools}:{os.environ['PATH']}"}),
                      mock.patch.object(desk, "load", lambda: self.load),
                      mock.patch.object(desk.time, "sleep")):
            patch.start()
            self.addCleanup(patch.stop)

    def log(self, name, text):
        file = self.dir / name
        file.write_text(text, encoding="utf-8")
        return str(file)

    def round(self, *args, out="out"):
        said = io.StringIO()
        with contextlib.redirect_stdout(said), contextlib.redirect_stderr(said):
            code = desk.main([*args, "--out", str(self.dir / out)])
        self.said = said.getvalue()
        return code

    def result(self, out="out"):
        return (self.dir / out / "RESULT.md").read_text(encoding="utf-8")

    def calls(self):
        return (self.dir / "calls").read_text().splitlines()

    PIANO = "PIANO_PILOT PASS pairs\nPIANO_PILOT DONE passed=9 failed=0\n"

    def test_the_piano_round(self):
        app = self.log("a.apk", self.PIANO)
        self.assertEqual(self.round("piano", "--android", "emulator-5554", "--app", f"android-piano={app}"), 0)
        self.assertIn("| android-piano | PASSED | 9 passed, 0 failed | 5.0, 5.0, 5.0 |", self.result())
        self.assertIn(hashlib.sha256(self.PIANO.encode()).hexdigest(), self.result())
        self.assertIn("no phone", self.result())
        self.assertIn("adb shell svc power stayon true", self.calls())
        self.assertEqual(self.calls()[-2:], ["adb shell am force-stop com.yulalab.ostinato",
                                             "adb shell settings put global stay_on_while_plugged_in 3"])
        self.assertIn("**Not tried:** iOS.", self.result())

    def test_a_busy_mac_does_not_count(self):
        app = self.log("a.apk", self.PIANO)
        self.load = 40.0
        args = ("piano", "--android", "emulator-5554", "--app", f"android-piano={app}")
        self.assertEqual(self.round(*args, "--wait", "0"), 4)
        self.assertIn("DOES NOT COUNT, the Mac was too busy", self.result())
        self.assertNotIn("adb install", "\n".join(self.calls()) if (self.dir / "calls").exists() else "")
        # Calm at the start, busy at the end: the pass does not count either.
        loads = iter([5.0, 5.0])
        with mock.patch.object(desk, "load", lambda: next(loads, 31.5)):
            self.assertEqual(self.round(*args, out="two"), 4)
        self.assertIn("load 5.0 at the start, 31.5 at the end, at most 25 is allowed. Seen: 9 passed", self.result("two"))

    def test_an_app_that_is_there_is_only_removed_with_wipe(self):
        app = self.log("a.apk", self.PIANO)
        (self.dir / "installed").write_text("the desk's own app")
        args = ("piano", "--android", "emulator-5554", "--app", f"android-piano={app}")
        self.assertEqual(self.round(*args), 2)
        self.assertEqual((self.dir / "installed").read_text(), "the desk's own app")
        self.assertEqual(self.round(*args, "--wipe", out="two"), 0)

    def test_an_app_that_ends_by_itself_is_no_result(self):
        app = self.log("a.apk", "PIANO_PILOT PASS pairs\n")
        (self.dir / "dead").touch()
        self.assertEqual(self.round("piano", "--android", "emulator-5554", "--app", f"android-piano={app}"), 2)
        self.assertIn("the app ended by itself", self.result())
        self.assertIn("adb shell am force-stop com.yulalab.ostinato", self.calls())

    def test_a_wrong_package_or_a_fault_of_the_script_is_no_failed_limit(self):
        self.assertEqual(desk.lesson_verdict(lesson(), new=True)[0], desk.INCOMPLETE)
        with mock.patch.object(desk, "piano_verdict", side_effect=KeyError("x")):
            app = self.log("p.apk", self.PIANO)
            self.assertEqual(self.round("piano", "--android", "emulator-5554", "--app", f"android-piano={app}"), 2)
        self.assertIn("fault in the desk script: KeyError", self.result())

    def test_the_first_lines_name_what_gave_no_verdict(self):
        (self.dir / "out").mkdir()
        round_ = desk.Round(mock.Mock(app=[], round="speed", android="a", ios="b", out=str(self.dir / "out")))
        round_.results = [desk.Result("android-speed", desk.PASS, ""), desk.Result("ios-speed", desk.NO_VERDICT, "")]
        with contextlib.redirect_stdout(io.StringIO()):
            self.assertEqual(round_.write(), desk.PASS)
            self.assertIn("**Without a verdict:** ios-speed.", self.result())
            self.assertNotIn("Not tried", self.result())
            round_.results += [desk.Result("x", desk.BUSY, ""), desk.Result("y", desk.INCOMPLETE, "")]
            self.assertEqual(round_.write(), desk.INCOMPLETE)

    def test_the_judge_round_ends_with_the_decision(self):
        apps = [("bench", 'OSTINATO_JUDGE {"k":"start"}\nOSTINATO_JUDGE {"k":"end"}\n'), ("lesson", lesson()),
                ("new", lesson(fallbacks=0))]
        given = sum((["--app", f"android-{n}={self.log(n, text)}"] for n, text in apps), [])
        asked = []

        def verdict(*cmd, out):
            asked.append([str(c) for c in cmd])
            return 1 if "decide.py" in str(cmd[0]) else 0
        with mock.patch.object(desk, "verdict_of", verdict):
            self.assertEqual(self.round("judge", "--android", "emulator-5554", *given), 1)
        out = self.dir / "out"
        self.assertEqual(asked[-1][1:], ["--android", str(out / "android-bench.log"), str(out / "android-lesson.log")])
        self.assertIn("| decision | FAILED | NO: the Dart judge stays first |", self.result())
        self.assertEqual((out / "android-new.png").read_text(), "picture")
        # The second and third part replace the app of this round without --wipe.
        self.assertEqual(sum("uninstall" in c for c in self.calls()), 2)

    def test_the_real_decision_script_without_ios_decides_nothing(self):
        apps = [("bench", 'OSTINATO_JUDGE {"k":"start"}\nOSTINATO_JUDGE {"k":"end"}\n'), ("lesson", lesson()),
                ("new", lesson(fallbacks=0))]
        given = sum((["--app", f"android-{n}={self.log(n, text)}"] for n, text in apps), [])
        self.assertEqual(self.round("judge", "--android", "emulator-5554", *given), 2)
        self.assertIn("NOT DECIDED", (self.dir / "out/decision.md").read_text(encoding="utf-8"))

    def test_the_trial_leaves_the_app_open(self):
        app = self.log("a.apk", 'OSTINATO_TRIAL {"k":"ready"}\n')
        self.assertEqual(self.round("trial", "--android", "emulator-5554", "--app", f"android-trial={app}"), 3)
        self.assertEqual(self.calls()[-1], "adb shell am start -n com.yulalab.ostinato/.MainActivity")

    def test_the_made_up_guitar_leaves_the_normal_app_open(self):
        app = self.log("a.apk", 'OSTINATO_GUITAR {"k":"ready"}\n')
        self.assertEqual(self.round("guitar", "--android", "emulator-5554", "--app", f"android-guitar={app}"), 3)
        self.assertEqual(self.calls()[-1], "adb shell am start -n com.yulalab.ostinato/.MainActivity")

    def test_the_app_is_taken_away_and_brought_back(self):
        app = self.log("a.apk", runs())
        self.assertEqual(self.round("runs", "--android", "emulator-5554", "--app", f"android-runs={app}"), 0)
        calls = self.calls()
        grant = calls.index("adb shell pm grant com.yulalab.ostinato android.permission.RECORD_AUDIO")
        start = "com.yulalab.ostinato/.MainActivity"
        first, gone = calls.index(f"adb shell am start -W -n {start}"), calls.index("adb shell input keyevent KEYCODE_HOME")
        self.assertLess(grant, first)
        self.assertLess(gone, calls.index(f"adb shell am start -n {start}"))
        self.assertIn("2 cores, 2048000 kB; app 312345 kB, janky frames 12 (3.00%)", self.result())
        self.assertEqual((self.dir / "out/android-runs-back.png").read_text(), "picture")

    def test_half_and_whole_with_a_picture_each(self):
        app = self.log("a.apk", heard())
        self.assertEqual(self.round("heard", "--android", "emulator-5554", "--app", f"android-heard={app}"), 0)
        for name in ("half", "whole"):
            self.assertEqual((self.dir / f"out/android-heard-{name}.png").read_text(), "picture")

    def test_speed_uses_the_scripts_that_are_there(self):
        app = self.log("a.apk", "")
        ran = mock.Mock(returncode=0, stderr="")
        for verdict, code in ((0, 0), (1, 1), (2, 2), (3, 3)):
            with mock.patch.object(desk.subprocess, "run", return_value=ran) as run, \
                    mock.patch.object(desk, "verdict_of", return_value=verdict):
                got = self.round("speed", "--android", "emulator-5554", "--app", f"android-speed={app}", out=f"s{verdict}")
            self.assertEqual(got, code)
            self.assertIn("tool/speed_check/run.py", run.call_args.args[0][1])
        ran = mock.Mock(returncode=2, stderr="STOPPED, no result: load of the Mac 44, at most 25 is allowed")
        with mock.patch.object(desk.subprocess, "run", return_value=ran):
            self.assertEqual(self.round("speed", "--android", "emulator-5554", "--app", f"android-speed={app}", out="b"), 4)

    def test_no_phone_no_name_no_old_folder(self):
        app = self.log("a.apk", self.PIANO)
        self.assertEqual(self.round("piano", "--android", "R58N12345", "--app", f"android-piano={app}"), 2)
        self.assertIn("only an emulator", self.result())
        self.assertEqual(self.round("piano", "--ios", "booted", "--app", f"ios-piano={app}", out="two"), 2)
        self.assertIn("full id of one simulator", self.result("two"))
        for bad in (["piano", "--android", "emulator-5554"], ["piano"], ["voice"]):
            with self.assertRaises(SystemExit):
                self.round(*bad)  # the folder is there already, no device, no data
        with self.assertRaises(SystemExit), contextlib.redirect_stderr(io.StringIO()):
            desk.main(["piano", "--android", "emulator-5554", "--out", str(ROOT / "desk-out")])
        self.assertEqual(self.round("piano", "--android", "emulator-5554", "--app", f"ios-piano={app}", out="three"), 2)

    def test_the_words_the_apps_say_are_the_words_waited_for(self):
        """A renamed line in an app would let the script wait for nothing."""
        ends = {k: v[0] for k, v in desk.ENDS.items()}
        text = {k: (ROOT / k).read_text(encoding="utf-8") for k in (
            "tool/course_trial/panel.dart", "tool/guitar/app.dart", "tool/heard_check/run.dart", "tool/practice_runs/runs.dart", "tool/judge_compare/lesson_run.dart", "tool/judge_compare/bench.dart",
            "tool/piano_pilot/pilot.dart", "tool/piano_pilot_probe.dart")}
        ready = re.search(r"trialReady = '(.*)';", text["tool/course_trial/panel.dart"])[1]
        self.assertRegex(ready, ends["trial"])
        self.assertIn("runsTag = 'OSTINATO_RUNS'", text["tool/practice_runs/runs.dart"])
        self.assertIn("{'k': 'end'}", text["tool/practice_runs/runs.dart"])
        self.assertRegex(text["tool/guitar/app.dart"], ends["guitar"])
        self.assertIn("heardTag = 'OSTINATO_HEARD'", text["tool/heard_check/run.dart"])
        self.assertIn("{'k': 'end'}", text["tool/heard_check/run.dart"])
        self.assertIn("lessonTag = 'OSTINATO_LESSON'", text["tool/judge_compare/lesson_run.dart"])
        self.assertIn("{'k': 'end'}", text["tool/judge_compare/lesson_run.dart"])
        self.assertIn("'k': 'end'", text["tool/judge_compare/bench.dart"])
        self.assertIn("DONE passed=$passed failed=$failed", text["tool/piano_pilot/pilot.dart"])
        self.assertIn("print('PIANO_PILOT $line')", text["tool/piano_pilot_probe.dart"])


class IosTest(unittest.TestCase):
    def test_the_console_is_followed_and_its_process_ended(self):
        with tempfile.TemporaryDirectory() as folder:
            log = Path(folder) / "ios.log"
            device = desk.Ios(UDID)
            device.simctl = (sys.executable, "-c",
                             "import sys, time\n"
                             "if sys.argv[1] == 'launch':\n"
                             "    print('flutter: ' + sys.argv[-1] + ' PIANO_PILOT DONE passed=3 failed=0', flush=True)\n"
                             "    time.sleep(60)")
            text = desk.follow(device, log, desk.ENDS["piano"][0], 30, step=0.1)
            self.assertIn(desk.PACKAGE, text)
            self.assertIsNotNone(device.console.returncode)


if __name__ == "__main__":
    unittest.main()
