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
spec = importlib.util.spec_from_file_location("keyboard", ROOT / "tool/desk/keyboard.py")
keyboard = importlib.util.module_from_spec(spec)
spec.loader.exec_module(keyboard)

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


def runs(change=(), end=True, made_up=False):
    records = [{"k": "microphone", "madeUp": made_up}] if made_up is not None else []
    records += [{"k": "run", "n": n, "held": 60, "phase": "running", "why": None, "notJudged": 0} for n in (1, 2, 3)] + [
        {"k": "leave", "phase": "running"}, {"k": "back", "phase": "paused", "why": None},
        {"k": "on", "held": 60, "phase": "running", "why": None, "notJudged": 0}]
    for at, new in change:
        at += made_up is not None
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

    def test_a_made_up_microphone_is_named_with_every_verdict(self):
        ended = [(1, {"held": 12, "phase": "failed", "why": "x"})]
        for how, wanted in (({}, desk.PASS), ({"change": ended}, desk.FAIL), ({"end": False}, desk.INCOMPLETE)):
            code, seen = desk.runs_verdict(runs(**how, made_up=True))
            self.assertEqual(code, wanted)
            self.assertIn("MADE-UP MICROPHONE: this says nothing about the real one", seen)
            self.assertNotIn("MADE-UP", desk.runs_verdict(runs(**how))[1])
            code, seen = desk.runs_verdict(runs(**how, made_up=None))
            self.assertEqual(code, wanted)
            self.assertIn("does not say which microphone", seen)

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
        # Which build it was decides what the number means: the wrong one is no result, passed or failed.
        for built, end in (("debug", "failed=0"), ("profile", "failed=0"), ("profile", "failed=1")):
            for mode in ("debug", "profile"):
                code = desk.INCOMPLETE if mode != built else desk.PASS if end == "failed=0" else desk.FAIL
                text = f"x PIANO_PILOT BUILD {built}\nx PIANO_PILOT DONE passed=9 {end}\n"
                self.assertEqual(desk.piano_verdict(text, mode)[0], code, (text, mode))
        self.assertEqual(desk.piano_verdict("PIANO_PILOT DONE passed=9 failed=0\n", "profile")[0], desk.INCOMPLETE)
        bare = ("PIANO_PILOT BUILD profile\nPIANO_PILOT FAIL no fault · MissingPluginException(No implementation found for method "
                "unplug on channel com.yulalab.ostinato/debug_virtual_keyboard)\nPIANO_PILOT DONE passed=0 failed=1\n")
        self.assertEqual(desk.piano_verdict(bare, "profile")[0], desk.INCOMPLETE)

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
        # Every course is open: nothing is left to add.
        self.assertEqual(lessons.with_lessons(before), before)
        closed = self.without_courses(before)
        after = lessons.with_lessons(closed)
        languages = re.findall(r"- path: (assets/l10n/\S+)\.ear\.json\n", closed)
        self.assertEqual(len(languages), 12)
        added = [f"    - content/v1/{c}/" for c in lessons.COURSES]
        added += [f"    - path: {x}.{c}.json" for x in languages for c in lessons.COURSES]
        for line in added:
            self.assertEqual(after.count(line + "\n"), 1, line)
            self.assertTrue((ROOT / line.split("- ")[1].removeprefix("path: ")).exists(), line)
        self.assertEqual(self.without_courses(after), closed)
        with self.assertRaises(ValueError):
            lessons.with_lessons(before.replace("content/v1/ear/", "content/v1/oor/"))

    def without_courses(self, spec):
        """The file as it was while both courses were closed."""
        for c in lessons.COURSES:
            self.assertIn(f"content/v1/{c}/", spec)
            spec = spec.replace(f"    - content/v1/{c}/\n", "")
            spec = re.sub(rf"    - path: assets/l10n/\S+\.{c}\.json\n      transformers:\n        - package: l10n_compact\n", "", spec)
        return spec

    def test_the_pubspec_comes_back_after_a_failure(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            file = root / "pubspec.yaml"
            closed = self.without_courses((ROOT / "pubspec.yaml").read_text(encoding="utf-8")).encode()
            file.write_bytes(closed)
            look = [sys.executable, "-c", "import sys; sys.exit(7 if 'content/v1/voc/' in open('pubspec.yaml').read() else 0)"]
            self.assertEqual(lessons.run(look, root), 7)
            self.assertEqual(file.read_bytes(), closed)
            with self.assertRaises(FileNotFoundError):
                lessons.run(["/no/such/tool"], root)
            self.assertEqual(file.read_bytes(), closed)

    def test_the_pubspec_comes_back_when_the_terminal_closes(self):
        for signal_ in (signal.SIGTERM, signal.SIGHUP):
            with tempfile.TemporaryDirectory() as folder:
                root = Path(folder)
                (root / "tool/desk").mkdir(parents=True)
                shutil.copy(ROOT / "tool/desk/lessons.py", root / "tool/desk")
                file = root / "pubspec.yaml"
                closed = self.without_courses((ROOT / "pubspec.yaml").read_text(encoding="utf-8")).encode()
                file.write_bytes(closed)
                p = subprocess.Popen([sys.executable, root / "tool/desk/lessons.py", "sleep", "5"], stderr=subprocess.DEVNULL)
                until = time.time() + 20
                while "content/v1/voc/" not in file.read_text() and time.time() < until:
                    time.sleep(.05)
                self.assertIn("content/v1/voc/", file.read_text())
                time.sleep(.3)
                p.send_signal(signal_)
                self.assertNotEqual(p.wait(20), 0)
                self.assertEqual(file.read_bytes(), closed)

    def sources(self, root):
        for name in ("debug", "profile"):
            shutil.copytree(ROOT / "android/app/src" / name, root / "android/app/src" / name)
        return lambda: {str(f.relative_to(root)): f.read_bytes() if f.is_file() else None
                        for f in sorted((root / "android").rglob("*"))}

    def test_the_profile_build_borrows_the_keyboard_and_gives_it_back(self):
        """Only for the time of the build: the shipped source sets never hold it."""
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            state = self.sources(root)
            before, asked = state(), []

            def look(command, cwd):
                asked.append((command, cwd))
                now = state()
                for file in keyboard.FILES:
                    self.assertEqual(now[f"android/app/src/profile/{file}"], before[f"android/app/src/debug/{file}"])
                return mock.Mock(returncode=7)
            with mock.patch.object(keyboard.subprocess, "run", look):
                self.assertEqual(keyboard.run(["build"], root), 7)
            self.assertEqual(asked, [(["build"], root)])
            self.assertEqual(state(), before)
            with self.assertRaises(FileNotFoundError):
                keyboard.run(["/no/such/tool"], root)
            self.assertEqual(state(), before)
        everything = {str(f.relative_to(ROOT / "android/app/src/debug")) for f in (ROOT / "android/app/src/debug").rglob("*") if f.is_file()}
        self.assertEqual(set(keyboard.FILES), everything, "the debug build got a file the helper does not know")
        manifest = {k: (ROOT / f"android/app/src/{k}/AndroidManifest.xml").read_text() for k in ("debug", "profile", "main")}
        for line in re.findall(r"<uses-permission[^>]*>", manifest["profile"]):
            self.assertIn(line, manifest["debug"])
        for shipped in ("profile", "main"):
            self.assertNotIn("VirtualKeyboard", manifest[shipped])

    def test_the_keyboard_goes_when_the_terminal_closes(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            state = self.sources(root)
            before = state()
            (root / "tool/desk").mkdir(parents=True)
            shutil.copy(ROOT / "tool/desk/keyboard.py", root / "tool/desk")
            p = subprocess.Popen([sys.executable, root / "tool/desk/keyboard.py", "sleep", "5"], stderr=subprocess.DEVNULL)
            until = time.time() + 20
            while (now := state()) == before or len(now) < len(before) + 8:
                self.assertLess(time.time(), until, "the keyboard never came")
                time.sleep(.05)
            time.sleep(.3)
            p.send_signal(signal.SIGHUP)
            self.assertNotEqual(p.wait(20), 0)
            self.assertEqual(state(), before)

    def test_who_is_built_with_help_and_only_behind_the_door(self):
        for name, at, wanted in (("trial", 0, "lessons.py"), ("piano", 0, None), ("piano", 1, "keyboard.py")):
            part = desk.PARTS[name][at]
            with tempfile.TemporaryDirectory() as folder:
                root, asked = Path(folder), []
                made = root / desk.APK.format(part.mode)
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
                    self.assertEqual(desk.build(part, "emulator-5554", root), made)
                    with mock.patch.object(desk.subprocess, "run", lambda c, **k: ran(c, said="nothing", **k)):
                        with self.assertRaisesRegex(desk.Stop, "the build failed"):
                            desk.build(part, "emulator-5554", root)
                self.assertEqual(asked[0][0], "door")
                helped = [Path(x).name for x in asked[0] if str(x).endswith(".py")]
                self.assertEqual(helped, [wanted] if wanted else [])
                self.assertIn(f"--{part.mode}", asked[0])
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
    PROFILE = "PIANO_PILOT BUILD profile\n" + PIANO

    def test_the_piano_round(self):
        app = self.log("a.apk", self.PIANO)
        self.assertEqual(self.round("piano", "--only", "android-piano", "--android", "emulator-5554", "--app", f"android-piano={app}"), 0)
        self.assertIn("| android-piano | PASSED | 9 passed, 0 failed | 5.0, 5.0, 5.0 |", self.result())
        self.assertIn(hashlib.sha256(self.PIANO.encode()).hexdigest(), self.result())
        self.assertIn("no phone", self.result())
        self.assertIn("adb shell svc power stayon true", self.calls())
        self.assertEqual(self.calls()[-2:], ["adb shell am force-stop com.yulalab.ostinato",
                                             "adb shell settings put global stay_on_while_plugged_in 3"])
        self.assertIn("**Not tried:** iOS.", self.result())
        self.assertIn("**Left out with --only:** android-piano-profile.", self.result())

    def test_both_builds_of_the_piano(self):
        """A failed debug number stays a failed number beside a passed profile one."""
        slow = self.log("d.apk", "PIANO_PILOT BUILD debug\nPIANO_PILOT FAIL key to finished frame\nPIANO_PILOT DONE passed=8 failed=1\n")
        fast = self.log("p.apk", self.PROFILE)
        args = ("piano", "--android", "emulator-5554", "--app", f"android-piano-profile={fast}")
        self.assertEqual(self.round(*args, "--app", f"android-piano={slow}"), 1)
        self.assertIn("| android-piano | FAILED | 8 passed, 1 failed", self.result())
        self.assertIn("| android-piano-profile | PASSED | 9 passed, 0 failed", self.result())
        self.assertNotIn("Left out", self.result())
        self.assertEqual(self.round(*args, "--only", "android-piano-profile", "--wipe", out="two"), 0)
        self.assertIn("**Left out with --only:** android-piano.", self.result("two"))
        self.assertNotIn("| android-piano |", self.result("two"))
        self.assertEqual(self.round("piano", "--only", "android-pianos", "--android", "emulator-5554", out="three"), 2)
        for other in ("judge", "voice"):
            with self.assertRaises(SystemExit):
                self.round(other, "--only", "android-bench", "--android", "emulator-5554", "--data", "x", out="four")

    def test_a_busy_mac_does_not_count(self):
        app = self.log("a.apk", self.PIANO)
        self.load = 40.0
        args = ("piano", "--only", "android-piano", "--android", "emulator-5554", "--app", f"android-piano={app}")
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
        args = ("piano", "--only", "android-piano", "--android", "emulator-5554", "--app", f"android-piano={app}")
        self.assertEqual(self.round(*args), 2)
        self.assertEqual((self.dir / "installed").read_text(), "the desk's own app")
        self.assertEqual(self.round(*args, "--wipe", out="two"), 0)

    def test_an_app_that_ends_by_itself_is_no_result(self):
        app = self.log("a.apk", "PIANO_PILOT PASS pairs\n")
        (self.dir / "dead").touch()
        self.assertEqual(self.round("piano", "--only", "android-piano", "--android", "emulator-5554", "--app", f"android-piano={app}"), 2)
        self.assertIn("the app ended by itself", self.result())
        self.assertIn("adb shell am force-stop com.yulalab.ostinato", self.calls())

    def test_a_wrong_package_or_a_fault_of_the_script_is_no_failed_limit(self):
        self.assertEqual(desk.lesson_verdict(lesson(), new=True)[0], desk.INCOMPLETE)
        with mock.patch.object(desk, "piano_verdict", side_effect=KeyError("x")):
            app = self.log("p.apk", self.PIANO)
            self.assertEqual(self.round("piano", "--only", "android-piano", "--android", "emulator-5554", "--app", f"android-piano={app}"), 2)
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

    def test_runs_that_break_off_say_why(self):
        app = self.log("a.apk", 'OSTINATO_RUNS {"k":"failed","error":"not reached: the run; the practice is starting"}\n')
        self.assertEqual(self.round("runs", "--android", "emulator-5554", "--app", f"android-runs={app}"), 2)
        self.assertIn("the runs broke off: not reached: the run; the practice is starting", self.result())

    def test_the_made_up_microphone_is_built_in_only_when_asked(self):
        def defines(*more):
            o = mock.Mock(app=[], round="runs", android="a", ios="b", out=str(self.dir), made_up_mic=bool(more), only=None)
            return [p.defines for p in desk.Round(o).parts()]
        self.assertEqual(defines(), [(), ()])
        self.assertEqual(defines("made up"), [desk.FAKE, desk.FAKE])
        with self.assertRaises(SystemExit), contextlib.redirect_stderr(io.StringIO()):
            desk.main(["heard", "--android", "emulator-5554", "--made-up-mic", "--out", str(self.dir / "x")])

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
        self.assertIn("{'k': 'microphone', 'madeUp': ", text["tool/practice_runs/runs.dart"])
        self.assertRegex(text["tool/guitar/app.dart"], ends["guitar"])
        self.assertIn("heardTag = 'OSTINATO_HEARD'", text["tool/heard_check/run.dart"])
        self.assertIn("{'k': 'end'}", text["tool/heard_check/run.dart"])
        self.assertIn("lessonTag = 'OSTINATO_LESSON'", text["tool/judge_compare/lesson_run.dart"])
        self.assertIn("{'k': 'end'}", text["tool/judge_compare/lesson_run.dart"])
        self.assertIn("'k': 'end'", text["tool/judge_compare/bench.dart"])
        self.assertIn("DONE passed=$passed failed=$failed", text["tool/piano_pilot/pilot.dart"])
        self.assertIn("print('PIANO_PILOT $line')", text["tool/piano_pilot_probe.dart"])
        self.assertIn("say('BUILD ${stage.build}')", text["tool/piano_pilot_probe.dart"])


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


XCRUN = r"""#!{python}
import datetime, json, os, sys, time
from pathlib import Path
state = Path(os.environ["FAKE"])
args = sys.argv[2:]
with open(state / "calls", "a") as f:
    f.write(" ".join(args) + "\n")
if args[0] == "launch" and "--console-pty" in args:
    (state / "launched").touch()
    sys.stdout.write((state / "console").read_text())
    sys.stdout.flush()
    time.sleep(60)
elif args[0] == "spawn":
    (state / "log.pid").write_text(str(os.getpid()))
    if (state / "deaf").exists():
        sys.exit("log: Could not connect")
    print('getpwuid_r did not find a match for uid 501\nFiltering the log data using "..."', flush=True)
    said = json.loads((state / "system").read_text())
    for r in [r for r in said if r["ago"]] + [None] + [r for r in said if not r["ago"]]:
        while r is None and not (state / "launched").exists():
            time.sleep(.01)
        if r:
            at = datetime.datetime.now().astimezone() - datetime.timedelta(seconds=r["ago"])
            print(json.dumps({"timestamp": at.strftime("%Y-%m-%d %H:%M:%S.%f%z"), "eventType": "logEvent", "processID": 14420,
                              "processImagePath": r["path"], "eventMessage": r["text"]}, ensure_ascii=False), flush=True)
    time.sleep(60)
elif args[0] == "terminate":
    (state / "launched").unlink(missing_ok=True)
elif args[0] == "io":
    Path(args[-1]).write_text("picture")
"""
# What the desk's console file held on iOS 27 on 2026-12-27 while the app played both rounds.
IOS27 = ("2026-12-27 03:24:35.365 Runner[14420:13869491] Warning: Unable to create restoration in progress marker file\n"
         "objc[14420]: Class UIAccessibilityLoaderWebShared is implemented in both WebKit and WebCore.\n")


def device_path(udid):
    return f"/private/var/CoreSimulator/Devices/{udid}/data/Containers/Bundle/Application/1/Runner.app/Runner"


class SystemLogTest(unittest.TestCase):
    """iOS 27: the app's lines stand in the simulator's system log, not on the console."""

    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.dir = Path(folder.name).resolve()
        (self.dir / "bin").mkdir()
        (self.dir / "bin/xcrun").write_text(XCRUN.replace("{python}", sys.executable))
        (self.dir / "bin/xcrun").chmod(0o755)
        (self.dir / "Runner.app").mkdir()
        (self.dir / "Runner.app/Info.plist").write_bytes(plistlib.dumps({"CFBundleIdentifier": desk.PACKAGE}))
        sleep = time.sleep
        for patch in (mock.patch.dict(os.environ, {"FAKE": str(self.dir), "PATH": f"{self.dir / 'bin'}:{os.environ['PATH']}"}),
                      mock.patch.object(desk, "load", lambda: 5.0),
                      mock.patch.object(desk.time, "sleep", lambda s: sleep(min(s, .05)))):
            patch.start()
            self.addCleanup(patch.stop)

    def says(self, console="", system="", ago=0, udid=UDID, more=()):
        (self.dir / "console").write_text(console, encoding="utf-8")
        rows = [{"text": x, "ago": ago, "path": device_path(udid)} for x in system.splitlines()]
        (self.dir / "system").write_text(json.dumps([*more, *rows]))

    def round(self, name="heard", *parts, limit=20):
        for file in ("launched", "log.pid"):
            (self.dir / file).unlink(missing_ok=True)
        shutil.rmtree(self.dir / "out", ignore_errors=True)
        given = sum((["--app", f"{p}={self.dir / 'Runner.app'}"] for p in parts or [f"ios-{name}"]), [])
        ends = {k: (end, min(limit, most)) for k, (end, most) in desk.ENDS.items()}
        with mock.patch.object(desk, "ENDS", ends), mock.patch.object(desk, "allow_keyboard", lambda app, out: app), \
                contextlib.redirect_stdout(io.StringIO()), contextlib.redirect_stderr(io.StringIO()):
            code = desk.main([name, "--ios", UDID, *given, "--out", str(self.dir / "out")])
        self.result = (self.dir / "out/RESULT.md").read_text(encoding="utf-8")
        return code

    def assertGone(self, pid):
        until = time.time() + 15
        while time.time() < until:
            try:
                os.kill(pid, 0)
            except ProcessLookupError:
                return
            time.sleep(.05)
        self.fail(f"process {pid} still runs")

    def flutter(self, text):
        return "".join(f"flutter: {x}\n" for x in text.splitlines())

    def test_only_the_console(self):
        self.says(console=self.flutter(heard()))
        self.assertEqual(self.round(), desk.PASS)

    def test_only_the_system_log(self):
        self.says(console=IOS27, system=self.flutter(heard()))
        self.assertEqual(self.round(), desk.PASS)
        self.assertIn("Accuracy 100%", self.result)
        for name in ("half", "whole"):
            self.assertEqual((self.dir / f"out/ios-heard-{name}.png").read_text(), "picture")
        log = (self.dir / "out/ios-heard.log").read_text(encoding="utf-8")
        self.assertIn("restoration in progress", log)
        self.assertEqual(log.count("OSTINATO_HEARD"), 3)
        asked = next(c for c in (self.dir / "calls").read_text().splitlines() if c.startswith("spawn"))
        self.assertTrue(asked.startswith(f"spawn {UDID} log stream "), asked)
        self.assertGone(int((self.dir / "log.pid").read_text()))

    def test_the_same_line_from_both_counts_once(self):
        text = self.flutter(RoundTest.PIANO)
        self.says(console=text, system=text)
        self.assertEqual(self.round("piano"), desk.PASS)
        self.assertIn("9 passed, 0 failed", self.result)
        # Said twice by the app is still twice: the piano's own rule.
        self.says(console=IOS27, system=text + text)
        self.assertEqual(self.round("piano"), desk.INCOMPLETE)

    def test_the_judge_round(self):
        text = self.flutter(lesson())
        self.says(console=IOS27, system=text + self.flutter('OSTINATO_JUDGE {"k":"start"}\nOSTINATO_JUDGE {"k":"end"}\n'))
        asked = []
        with mock.patch.object(desk, "verdict_of", lambda *c, out: asked.append([str(x) for x in c]) or 0):
            self.round("judge", "ios-bench", "ios-lesson", "ios-new")
        self.assertIn("| ios-bench | PASSED |", self.result)
        self.assertIn("| ios-lesson | PASSED | 49 notes heard", self.result)
        self.assertIn("this package judges in the old way", self.result)
        # The decision reads the files, so the lines have to stand in them.
        for file in asked[-1][2:]:
            self.assertIn("OSTINATO_LESSON", Path(file).read_text(encoding="utf-8"))

    def test_no_line_at_all_ends_by_itself_and_says_why(self):
        self.says(console=IOS27)
        self.assertEqual(self.round(limit=1), desk.INCOMPLETE)
        self.assertIn("| ios-heard | NOT MEASURED | no line of the app in 1 s", self.result)
        self.assertIn("neither on the console nor in the system log", self.result)
        self.assertGone(int((self.dir / "log.pid").read_text()))

    def test_old_lines_and_other_simulators_do_not_count(self):
        for wrong in ({"ago": 3600}, {"udid": UDID.replace("0A1B2C3D-", "FFFFFFFF-", 1)}):
            self.says(console=IOS27, system=self.flutter(heard()), **wrong)
            self.assertEqual(self.round(limit=1), desk.INCOMPLETE)
            self.assertIn("no line of the app", self.result)
        # An old round before the new one: only the new one is judged.
        old = [{"text": x, "ago": 60, "path": device_path(UDID)} for x in heard(half={"accuracy": "Accuracy 50%"}).splitlines()]
        self.says(console=IOS27, system=heard(), more=old)
        self.assertEqual(self.round(), desk.PASS)

    def test_a_line_said_while_the_log_was_opened_does_not_count(self):
        """The app of another round, still talking until the new start."""
        said = [{"text": heard().strip(), "ago": .001, "path": device_path(UDID)}]
        self.says(more=said)
        simctl = (str(self.dir / "bin/xcrun"), "simctl")
        with desk.simlog.SystemLog(UDID, self.dir / "s.log", simctl) as log:
            until = time.time() + 10
            log.since = 0
            while not log.lines() and time.time() < until:
                time.sleep(.05)
            self.assertEqual(len(log.lines()), 3)
            log.now()
            self.assertEqual(log.lines(), [])

    def test_a_system_log_that_cannot_be_read(self):
        (self.dir / "deaf").touch()
        self.says(console=heard())
        self.assertEqual(self.round(), desk.PASS)  # the console alone is enough
        self.says(console=IOS27)
        self.assertEqual(self.round(limit=1), desk.INCOMPLETE)
        self.assertIn("Could not connect", self.result)

    def test_a_line_the_system_log_cuts(self):
        """`log` cuts a message at about 1,000 letters and ends it with <…>."""
        whole = 'OSTINATO_LESSON ' + json.dumps({**NOTES, "more": "x" * 1200})
        rest = "\n".join(lesson().splitlines()[1:])
        cut = whole[:1000] + "<…>"
        self.says(console=f"flutter: {whole}\n{rest}\n", system=f"flutter: {cut}\n{rest}\n")
        self.round("judge", "ios-bench", "ios-lesson", "ios-new", limit=1)
        self.assertIn("| ios-lesson | PASSED |", self.result)
        self.says(console=IOS27, system=f"flutter: {cut}\n{rest}\n")
        self.round("judge", "ios-bench", "ios-lesson", "ios-new", limit=1)
        self.assertIn("| ios-lesson | NOT MEASURED | cut line", self.result)

    def test_the_log_process_ends_however_the_tool_ends(self):
        """Closed terminal, Ctrl-C and also kill -9."""
        self.says(console=IOS27)
        for signal_ in (signal.SIGTERM, signal.SIGHUP, signal.SIGINT, signal.SIGKILL):
            for file in ("launched", "log.pid"):
                (self.dir / file).unlink(missing_ok=True)
            tool = subprocess.Popen([sys.executable, ROOT / "tool/desk/desk.py", "heard", "--ios", UDID, "--app",
                                     f"ios-heard={self.dir / 'Runner.app'}", "--out", self.dir / signal_.name],
                                    stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            until = time.time() + 20
            while not (self.dir / "launched").exists() and time.time() < until:
                time.sleep(.05)
            self.assertTrue((self.dir / "launched").exists())
            tool.send_signal(signal_)
            self.assertNotEqual(tool.wait(30), 0)
            self.assertGone(int((self.dir / "log.pid").read_text()))

    def test_speed_reads_the_system_log_too(self):
        """The first starts of the real tool/speed_check/run.py; its lines carry the time of the system log."""
        spec = importlib.util.spec_from_file_location("speed_run", ROOT / "tool/speed_check/run.py")
        run = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(run)
        starts = run.ios(UDID, str(self.dir / "Runner.app"))
        for start in range(3):
            (self.dir / "launched").unlink(missing_ok=True)
            lines = [{"k": "stage", "start": start}, {"k": "device", "os": "ios"}, {"k": "end", "start": start}]
            text = "".join(f"flutter: OSTINATO_SPEED {json.dumps(r, separators=(',', ':'))}\n" for r in lines)
            # The line of the start before is still in the log; start 2 comes from both.
            self.says(console=text if start == 2 else IOS27, system=text,
                      more=[{"text": 'OSTINATO_SPEED {"k":"end","start":9}', "ago": 60, "path": device_path(UDID)}])
            found = next(starts)
            self.assertEqual([r["k"] for r in found], ["device", "open"] if start else ["device"])
            if start:
                self.assertTrue(0 <= found[-1]["ms"] < 20000, found)
            self.assertGone(int((self.dir / "log.pid").read_text()))
        starts.close()


if __name__ == "__main__":
    unittest.main()
