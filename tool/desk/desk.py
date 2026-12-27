#!/usr/bin/env python3
"""The device desk's rounds, one command each. Never for a store, never on a real phone.

  desk.py speed --android emulator-5554 --ios <simulator id> --out <new folder>   O2-113
  desk.py judge --android emulator-5554 --ios <simulator id> --out <new folder>   O2-145, O2-168
  desk.py piano --android emulator-5554 --ios <simulator id> --out <new folder>   O2-165
  desk.py voice --data vocadito.zip --out <new folder>                            O2-157, no device
  desk.py runs --android emulator-5554 --ios <simulator id> --out <new folder>    O2-067, O2-065
  desk.py heard --android emulator-5554 --ios <simulator id> --out <new folder>   O2-070
  desk.py guitar --android emulator-5554 --ios <simulator id> --out <new folder>  O2-079, 096, 143, by hand
  desk.py trial --android emulator-5554 --ios <simulator id> --out <new folder>   O2-155, 158, 162, 164

It builds (or takes a package: --app <part>=<path>), installs, starts, follows the log and holds the
numbers against the limits that stand beside each measurement; it has no limit of its own. The result
is <new folder>/RESULT.md. README.md: parts, what is changed for a build and put back, what each round
cannot show. Stdlib only.

Exit: 0 = every part that gives a verdict passed (RESULT.md names in its first lines what gave none
and which system was not tried), 1 = a limit or an answer failed, 2 = something was not measured,
3 = complete, but nothing with a verdict, 4 = the Mac was too busy: the number does not count.
"""
import argparse
import contextlib
import hashlib
import json
import os
import plistlib
import re
import shutil
import signal
import subprocess
import sys
import threading
import time
import traceback
from dataclasses import dataclass, field, replace
from pathlib import Path

sys.path.append(str(Path(__file__).resolve().parent))
import simlog  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
PACKAGE = "com.yulalab.ostinato"
LEAST_DISK_GB = 25
MAX_LOAD = 25  # O2-113 (tool/speed_check/README.md) and O2-165: at the start and at the end
PASS, FAIL, INCOMPLETE, NO_VERDICT, BUSY = range(5)
WORD = {PASS: "PASSED", FAIL: "FAILED", INCOMPLETE: "NOT MEASURED", NO_VERDICT: "complete, no verdict",
        BUSY: "DOES NOT COUNT, the Mac was too busy"}
APK = "build/app/outputs/flutter-apk/app-{}.apk"
VOCADITO = "e0d6b99d3f9c594afe5ae5c4d7bdacebe569e53b809e90b89d1c771c4f9990e3"  # vocadito 1.0, Zenodo 5578807
# The same recordings after prep.py: `prepared()` below. 40 recordings, 2237 notes.
PREPARED = "51cd780b596c3decf70aa740bb8a0c4c17578b80061e130ea9e1c8c3574103b1"
RUNNER = "build/ios/iphonesimulator/Runner.app"


class Stop(Exception):
    def __init__(self, text, code=INCOMPLETE):
        super().__init__(text)
        self.code = code


@dataclass(frozen=True)
class Part:
    """One package on one system."""
    name: str
    system: str
    mode: str
    entry: str
    defines: tuple = ()
    lessons: bool = False  # the closed courses go into the package
    keyboard: bool = False  # the virtual keyboard is put in: iOS wants the background mode "audio", Android has it in debug only


@dataclass
class Result:
    name: str
    code: int
    seen: str
    load: list = field(default_factory=list)


JUDGE = ("OSTINATO_JUDGE_COMPARE=true",)
FAKE = ("OSTINATO_FAKE_MIC=1",)
PARTS = {
    "speed": [Part("android-speed", "android", "profile", "tool/speed_check/app.dart", ("OSTINATO_SPEED_CHECK=true",)),
              Part("ios-speed", "ios", "debug", "tool/speed_check/app.dart", ("OSTINATO_SPEED_CHECK=true",))],
    "judge": [Part("android-bench", "android", "profile", "tool/judge_compare/app.dart", JUDGE),
              Part("android-lesson", "android", "debug", "tool/judge_compare/lesson.dart", JUDGE + FAKE),
              Part("android-new", "android", "debug", "tool/judge_compare/lesson.dart",
                   ("OSTINATO_RUST_JUDGE=true",) + FAKE),
              Part("ios-bench", "ios", "debug", "tool/judge_compare/app.dart", JUDGE),
              Part("ios-lesson", "ios", "debug", "tool/judge_compare/lesson.dart", JUDGE + FAKE),
              Part("ios-new", "ios", "debug", "tool/judge_compare/lesson.dart",
                   ("OSTINATO_RUST_JUDGE=true",) + FAKE)],
    "piano": [Part("android-piano", "android", "debug", "tool/piano_pilot_probe.dart"),
              Part("android-piano-profile", "android", "profile", "tool/piano_pilot_probe.dart", keyboard=True),
              Part("ios-piano", "ios", "debug", "tool/piano_pilot_probe.dart", keyboard=True)],
    "runs": [Part("android-runs", "android", "debug", "tool/practice_runs/app.dart"),
             Part("ios-runs", "ios", "debug", "tool/practice_runs/app.dart")],
    "heard": [Part("android-heard", "android", "debug", "tool/heard_check/app.dart", FAKE),
              Part("ios-heard", "ios", "debug", "tool/heard_check/app.dart", FAKE)],
    "guitar": [Part("android-guitar", "android", "debug", "tool/guitar/app.dart", FAKE),
               Part("ios-guitar", "ios", "debug", "tool/guitar/app.dart", FAKE)],
    "trial": [Part("android-trial", "android", "debug", "tool/course_trial/app.dart",
                   ("OSTINATO_COURSE_TRIAL=true",), lessons=True),
              Part("ios-trial", "ios", "debug", "tool/course_trial/app.dart",
                   ("OSTINATO_COURSE_TRIAL=true",), lessons=True, keyboard=True)],
}
# The last line of a part, in the app's own words, and how long it may take (s).
ENDS = {
    "bench": (r'OSTINATO_JUDGE \{"k":"(end|failed)"', 1800),
    "lesson": (r'OSTINATO_LESSON \{"k":"(end|failed)"', 1800),
    "new": (r'OSTINATO_LESSON \{"k":"(end|failed)"', 1800),
    "piano": (r"PIANO_PILOT DONE passed=\d+ failed=\d+", 1500),
    "runs": (r'OSTINATO_RUNS \{"k":"(end|failed)"', 900),
    "heard": (r'OSTINATO_HEARD \{"k":"(end|failed)"', 900),
    "guitar": (r'OSTINATO_GUITAR \{"k":"ready"', 300),
    "trial": (r'OSTINATO_TRIAL \{"k":"ready"', 300),
}


def sh(*cmd, timeout=120, cwd=None, binary=False):
    r = subprocess.run([str(c) for c in cmd], capture_output=True, timeout=timeout, cwd=cwd)
    if r.returncode:
        raise Stop(f"{' '.join(map(str, cmd[:6]))}: {r.stderr.decode(errors='replace').strip()[-300:]}")
    return r.stdout if binary else r.stdout.decode(errors="replace")


# ---- the Mac -------------------------------------------------------------------------------------

def load():
    return round(os.getloadavg()[0], 1)


def calm(minutes):
    """Waits for a quiet Mac: a build of our own has just made it busy."""
    until = time.time() + 60 * minutes
    while (now := load()) > MAX_LOAD:
        if time.time() > until:
            raise Stop(f"load of the Mac {now}, at most {MAX_LOAD} is allowed: nothing was measured", BUSY)
        print(f"  load {now}, waiting for {MAX_LOAD} or less", flush=True)
        time.sleep(30)


class LoadWatch:
    """Start, highest and end load of one measurement."""

    def __enter__(self):
        self.seen, self._stop = [load()], threading.Event()
        self._thread = threading.Thread(target=self._run, daemon=True)
        self._thread.start()
        return self

    def _run(self):
        while not self._stop.wait(5):
            self.seen.append(load())

    def __exit__(self, *_):
        self._stop.set()
        self._thread.join()
        self.seen.append(load())

    @property
    def busy(self):
        return self.seen[0] > MAX_LOAD or self.seen[-1] > MAX_LOAD


# ---- the package ---------------------------------------------------------------------------------

def dirty():
    return sh("git", "status", "--porcelain", cwd=ROOT).strip()


def unprepared(root=ROOT):
    """What git does not hold and every build needs; without it the build stops only after minutes."""
    needs = ((".dart_tool/package_config.json", "flutter pub get --enforce-lockfile"),
             ("assets/models/pose_landmarker_full.v1.task", "tool/fetch_pose_model.sh"))
    return [command for file, command in needs if not (root / file).exists()]


def queue():
    """The house's one door for heavy commands, if this checkout stands in the house."""
    for folder in ROOT.parents:
        door = folder / "holding/bin/yula-is.py"
        if door.exists():
            return [sys.executable, str(door), "agir", "--"]
    return []


def stop_gradle():
    """Frees the memory of our own build, unless somebody else is building."""
    status = subprocess.run(["./gradlew", "--status"], cwd=ROOT / "android", capture_output=True, text=True)
    if re.search(r"\bBUSY\b", status.stdout):
        print("  another Gradle build is running: its service is left alone")
        return
    subprocess.run(["./gradlew", "--stop"], cwd=ROOT / "android", capture_output=True)


def build_command(part, abi=None):
    if part.mode not in ("debug", "profile"):
        raise Stop("only debug and profile builds")
    kind = ["apk", "--target-platform", abi] if part.system == "android" else ["ios", "--simulator"]
    return ["flutter", "build", *kind, f"--{part.mode}", *(f"--dart-define={d}" for d in part.defines), "-t", part.entry]


def helper(part):
    """Changes files for the time of the build, only once the house's door has let it in, and in a process
    of its own: it puts them back also when this script or its terminal is closed."""
    name = "lessons.py" if part.lessons else "keyboard.py" if part.keyboard and part.system == "android" else None
    return [sys.executable, str(ROOT / "tool/desk" / name)] if name else []


def build(part, device, out):
    free = shutil.disk_usage(ROOT).free / 1e9
    if free < LEAST_DISK_GB:
        raise Stop(f"{free:.0f} GB free, a full build needs {LEAST_DISK_GB}: make room, or give --app {part.name}=<package>")
    if left := dirty():
        raise Stop(f"the worktree is not clean, the package would not be the commit:\n{left}")
    if missing := unprepared():
        raise Stop("a fresh worktree has to be prepared once, run here: " + " && ".join(missing))
    abi = None
    if part.system == "android":
        cpu = sh("adb", "-s", device, "shell", "getprop", "ro.product.cpu.abi").strip()
        abi = {"arm64-v8a": "android-arm64", "x86_64": "android-x64"}.get(cpu)
        if abi is None:
            raise Stop(f"emulator with an unknown processor: {cpu}")
    made = ROOT / (APK.format(part.mode) if part.system == "android" else RUNNER)
    print(f"  building {part.name} ({part.mode})", flush=True)
    told = out / f"{part.name}-build.log"
    with open(told, "wb") as log:
        code = subprocess.run(queue() + helper(part) + build_command(part, abi), cwd=ROOT, stdout=log, stderr=subprocess.STDOUT).returncode
    if part.system == "android":
        stop_gradle()
    if left := dirty():
        raise Stop(f"the build changed the worktree:\n{left}")
    program = made / "Frameworks/App.framework/App" if part.system == "ios" else made
    # Not the time of the file: Flutter leaves a package alone that is already up to date.
    if code or not program.exists() or "Built " not in told.read_text(encoding="utf-8", errors="replace"):
        raise Stop(f"the build failed ({code}): {part.name}-build.log")
    return made


def digest(app):
    """Of an iOS app every file: in a debug build the Dart code is not in `App`, which is always the same."""
    if not app.is_dir():
        return hashlib.sha256(app.read_bytes()).hexdigest()
    all_ = hashlib.sha256()
    for file in sorted(f for f in app.rglob("*") if f.is_file()):
        all_.update(f"{file.relative_to(app)}\0{hashlib.sha256(file.read_bytes()).hexdigest()}\n".encode())
    return all_.hexdigest()


def allow_keyboard(app, out):
    """A copy with the background mode "audio": without it iOS refuses the virtual keyboard (-10844).
    Never in ios/Runner/Info.plist, the shipped app must not get it for this."""
    copy = out / "Runner.app"
    if copy.exists():
        raise Stop(f"{copy} exists")
    shutil.copytree(app, copy, symlinks=True)
    info = plistlib.loads((copy / "Info.plist").read_bytes())
    info["UIBackgroundModes"] = sorted({*info.get("UIBackgroundModes", []), "audio"})
    (copy / "Info.plist").write_bytes(plistlib.dumps(info, fmt=plistlib.FMT_BINARY))
    sh("codesign", "--force", "--sign", "-", "--preserve-metadata=entitlements", copy)
    return copy


# ---- the device ----------------------------------------------------------------------------------

class Android:
    where = "in the device log"

    def __init__(self, serial):
        if not re.fullmatch(r"emulator-\d+", serial):
            raise Stop("only an emulator: the app's data is cleared")
        self.adb = ("adb", "-s", serial)
        self.id = serial

    def install(self, app, wipe):
        if f"package:{PACKAGE}\n" in sh(*self.adb, "shell", "pm", "list", "packages", PACKAGE).replace("\r", ""):
            if not wipe:
                raise Stop("the app is on this emulator already: --wipe removes it with its data")
            sh(*self.adb, "uninstall", PACKAGE)
        sh(*self.adb, "install", app, timeout=600)
        sh(*self.adb, "logcat", "-G", "16M")

    @contextlib.contextmanager
    def started(self, log):
        awake = sh(*self.adb, "shell", "settings", "get", "global", "stay_on_while_plugged_in").strip()
        sh(*self.adb, "logcat", "-c")

        def text():
            now = sh(*self.adb, "logcat", "-d", "-v", "epoch", "-s", "flutter")
            log.write_text(now, encoding="utf-8")
            return now
        try:
            sh(*self.adb, "shell", "svc", "power", "stayon", "true")
            sh(*self.adb, "shell", "am", "start", "-W", "-n", f"{PACKAGE}/.MainActivity")
            yield text
        finally:  # also after a failure: the app may hold the microphone
            self.stop()
            subprocess.run([*self.adb, "shell", "settings", "put", "global", "stay_on_while_plugged_in",
                            awake if awake.isdigit() else "0"], capture_output=True)

    def alive(self):
        return subprocess.run([*self.adb, "shell", "pidof", PACKAGE], capture_output=True).returncode == 0

    def allow_microphone(self):
        sh(*self.adb, "shell", "pm", "grant", PACKAGE, "android.permission.RECORD_AUDIO")

    def leave(self):
        sh(*self.adb, "shell", "input", "keyevent", "KEYCODE_HOME")

    def facts(self):
        """What STEPS 4 of O2-067 asks to be written down; no limit exists for it."""
        shell = lambda *cmd: sh(*self.adb, "shell", *cmd)
        first = lambda pattern, text: (re.search(pattern, text) or [None, "?"])[1]
        return (f"{shell('nproc').strip()} cores, {first(r'MemTotal: *([0-9]+ kB)', shell('cat', '/proc/meminfo'))}; "
                f"app {first(r'TOTAL(?: PSS:)? +([0-9]+)', shell('dumpsys', 'meminfo', PACKAGE))} kB, "
                f"janky frames {first(r'Janky frames: *(.+)', shell('dumpsys', 'gfxinfo', PACKAGE)).strip()}")

    def picture(self, file):
        file.write_bytes(sh(*self.adb, "exec-out", "screencap", "-p", binary=True))

    def stop(self):
        subprocess.run([*self.adb, "shell", "am", "force-stop", PACKAGE], capture_output=True)

    def open(self):
        sh(*self.adb, "shell", "am", "start", "-n", f"{PACKAGE}/.MainActivity")


class Ios:
    def __init__(self, udid):
        if not re.fullmatch(r"[0-9A-F]{8}(-[0-9A-F]{4}){3}-[0-9A-F]{12}", udid):
            raise Stop("the full id of one simulator is needed, not 'booted' or a name")
        self.simctl = ("xcrun", "simctl")
        self.id = udid
        self.console = self.system = None

    @property
    def where(self):
        return "neither on the console nor in the system log" + self.system.trouble()

    def install(self, app, wipe):
        if plistlib.loads((app / "Info.plist").read_bytes()).get("CFBundleIdentifier") != PACKAGE:
            raise Stop("this is not the Ostinato app")
        if PACKAGE in sh(*self.simctl, "listapps", self.id):
            if not wipe:
                raise Stop("the app is on this simulator already: --wipe removes it with its data")
            sh(*self.simctl, "uninstall", self.id, PACKAGE)
        sh(*self.simctl, "install", self.id, app, timeout=600)

    @contextlib.contextmanager
    def started(self, log):
        """The app's lines from the console and, since iOS 27, from the system log: [log] holds both."""
        said = log.with_name(f"{log.stem}-console.log")
        self.stop()  # an app that is still there would speak into this run

        def text():
            console = said.read_text(encoding="utf-8", errors="replace")
            if system := [line for _, line in self.system.lines()]:
                whole = console[:console.rfind("\n") + 1].splitlines()
                console = "".join(f"{x}\n" for x in [*(x for x in whole if not simlog.ours(x)), *simlog.both(whole, system)])
            log.write_text(console, encoding="utf-8")
            return console
        with simlog.SystemLog(self.id, log.with_name(f"{log.stem}-system.log"), self.simctl) as self.system, \
                open(said, "wb") as f:
            self.system.now()
            self.console = subprocess.Popen(
                [*self.simctl, "launch", "--console-pty", "--terminate-running-process", self.id, PACKAGE],
                stdout=f, stderr=subprocess.STDOUT, stdin=subprocess.DEVNULL)
            try:
                yield text
            finally:
                try:
                    self.stop()
                finally:
                    simlog.end(self.console)  # the simctl process started above

    def alive(self):
        return self.console.poll() is None

    def allow_microphone(self):
        sh(*self.simctl, "privacy", self.id, "grant", "microphone", PACKAGE)

    def leave(self):
        sh(*self.simctl, "launch", self.id, "com.apple.Preferences")

    def facts(self):
        return ""

    def picture(self, file):
        sh(*self.simctl, "io", self.id, "screenshot", file)

    def stop(self):
        subprocess.run([*self.simctl, "terminate", self.id, PACKAGE], capture_output=True, timeout=60)

    def open(self):
        sh(*self.simctl, "launch", self.id, PACKAGE)


def away(device):
    """The app goes to the background for ten seconds."""
    device.leave()
    time.sleep(10)
    device.open()


def follow(device, log, end, limit, moments=(), step=3, last=lambda: None):
    """The whole log up to the app's last line. [moments]: (line it waits for, what is done then) each.
    [last]: done after the last line, while the app is still there."""
    with device.started(log) as text:
        until, waiting, now = time.time() + limit, list(moments), ""
        while time.time() < until:
            time.sleep(step)
            alive = device.alive()
            now = text()
            while waiting and re.search(waiting[0][0], now):
                waiting.pop(0)[1]()
            if re.search(end, now):
                if waiting and '"k":"failed"' not in now:  # a broken-off run says why: the verdict reads it
                    raise Stop("the app ended before its picture was taken or it was taken away")
                last()
                return now
            if not alive:
                raise Stop(f"the app ended by itself: {log.name}")
        if not simlog.OURS.search(now):
            raise Stop(f"no line of the app in {limit} s, {device.where}: {log.name}")
    raise Stop(f"not finished after {limit} s: {log.name}")


# ---- the verdicts: always the measurement's own --------------------------------------------------

def said(text, tag):
    """The records of our own lines. A cut line is no record: the round is not complete."""
    out = []
    for line in text.splitlines():
        if (at := line.find(tag + " {")) >= 0:
            try:
                out.append(json.JSONDecoder().raw_decode(line[at + len(tag) + 1:])[0])
            except ValueError:
                raise Stop(f"cut line in the log: {line[at:at + 60]}") from None
    return out


def lesson_verdict(text, new):
    """The played lesson. In the new way Dart may not have answered for Rust."""
    records = {r["k"]: r for r in said(text, "OSTINATO_LESSON")}
    if "failed" in records:
        return INCOMPLETE, f"the lesson broke off: {records['failed']['error']}"
    if not {"notes", "result", "end"} <= records.keys():
        return INCOMPLETE, "the lesson has no whole log"
    notes, result = records["notes"], records["result"]
    heard = notes["correct"] + notes["differentNote"]
    seen = f"{heard} notes heard, last run {result['phase']}"
    if result["phase"] != "finished" or not result["heard"]:
        return FAIL, seen
    if new:
        if "fallbacks" not in result:
            return INCOMPLETE, "this package judges in the old way: not the one for this part"
        seen += f", {result['fallbacks']} answered by Dart instead"
        return (FAIL if result["fallbacks"] else PASS), seen
    return PASS, seen


def runs_verdict(text):
    """O2-067: no practice ends by itself; after the background it waits for the learner and then goes on."""
    records = said(text, "OSTINATO_RUNS")
    code, seen = runs_held(records)
    made_up = next((r["madeUp"] for r in records if r["k"] == "microphone"), None)
    if made_up is None:
        seen += ". The log does not say which microphone it was (an older package)"
    if made_up:
        seen += (". MADE-UP MICROPHONE: this says nothing about the real one. The real microphone and its click, and a "
                 "changed sound input, need a phone or an emulator with sound")
    return code, seen


def runs_held(records):
    by = {r["k"]: r for r in records}
    if "failed" in by:
        return INCOMPLETE, f"the runs broke off: {by['failed']['error']}"
    runs = [r for r in records if r["k"] == "run"]
    if len(runs) != 3 or not {"leave", "back", "on", "end"} <= by.keys():
        return INCOMPLETE, "the runs have no whole log"
    if by["leave"]["phase"] != "running":
        return INCOMPLETE, "the practice was over before the app was taken away"
    wrong = [f"{name} ended by itself after {r['held']} s ({r['phase']}, {r['why']})"
             for name, r in [*((f"run {r['n']}", r) for r in runs), ("the run after the background", by["on"])]
             if r["phase"] != "running"]
    if by["back"]["phase"] != "paused":
        wrong.append(f"back from the background it is {by['back']['phase']} ({by['back']['why']}), not paused")
    seen = (f"{', '.join(str(r['held']) for r in runs)} s, background: paused, then {by['on']['held']} s; "
            f"notes not judged: {', '.join(str(r['notJudged']) for r in runs)}")
    return (FAIL, "; ".join(wrong)) if wrong else (PASS, seen)


def heard_verdict(text):
    """O2-070: half heard gives no accuracy and says why, the whole line gives one; the closed card is nowhere."""
    records = {r["k"]: r for r in said(text, "OSTINATO_HEARD")}
    if "failed" in records:
        return INCOMPLETE, f"the lesson broke off: {records['failed']['error']}"
    if not {"half", "clean", "end"} <= records.keys():
        return INCOMPLETE, "the two runs have no whole log"
    half, full = records["half"], records["clean"]
    if not half["couldNotHear"] or half["couldNotHear"] + 1 < half["correct"] + half["differentNote"] or full["couldNotHear"] or not full["correct"]:
        return INCOMPLETE, (f"the Mac did not play it as planned: {half['couldNotHear']} notes missing in the half run, "
                            f"{full['couldNotHear']} in the whole one. No result about the page")
    wrong = []
    if re.search(r"\d", half["accuracy"] or "") or not half["accuracy"]:
        wrong.append(f"half heard shows \"{half['accuracy']}\"")
    if not half["why"]:
        wrong.append("half heard does not say that too little was heard")
    if not re.search(r"\d", full["accuracy"] or ""):
        wrong.append(f"the whole line has no result: \"{full['accuracy']}\"")
    if half["card"] or full["card"]:
        wrong.append("the closed card \"listen, try, fix, repeat\" is there")
    seen = f"half: \"{half['accuracy']}\", \"{half['why']}\"; whole: \"{full['accuracy']}\""
    return (FAIL, "; ".join(wrong)) if wrong else (PASS, seen)


def piano_verdict(text, mode="debug"):
    lines = [x[x.index("PIANO_PILOT"):].strip() for x in text.splitlines() if "PIANO_PILOT" in x]
    # A package from before 2026-12-27 does not name its build; those were all debug.
    built = next((x.split()[-1] for x in lines if x.startswith("PIANO_PILOT BUILD ")), "debug")
    if built != mode:
        return INCOMPLETE, f"this package is a {built} build, this part measures {mode}: not the one for it"
    done = [m for x in lines if (m := re.fullmatch(r"PIANO_PILOT DONE passed=(\d+) failed=(\d+)", x))]
    if len(done) != 1:
        return INCOMPLETE, f"{len(done)} last lines in the log, 1 is needed"
    if "MissingPluginException" in text and "debug_virtual_keyboard" in text:
        return INCOMPLETE, "this package was built without the virtual keyboard (keyboard.py). No result about the piano"
    if "-10844" in text:
        return INCOMPLETE, "iOS refused the virtual keyboard: the background mode did not arrive. No result about the piano"
    passed, failed = map(int, done[0].groups())
    bad = [x[len("PIANO_PILOT "):] for x in lines if x.startswith("PIANO_PILOT FAIL")]
    if failed or not passed or bad:
        return FAIL, f"{passed} passed, {failed} failed: " + "; ".join(bad)
    return PASS, f"{passed} passed, 0 failed"


def verdict_of(*cmd, out):
    """Runs a measurement's own verdict script and keeps its table."""
    r = subprocess.run([sys.executable, *map(str, cmd)], capture_output=True, text=True, cwd=ROOT)
    out.write_text(r.stdout + r.stderr, encoding="utf-8")
    print(r.stdout + r.stderr, end="")
    return r.returncode


# ---- the rounds ----------------------------------------------------------------------------------

class Round:
    def __init__(self, o):
        self.o, self.out, self.results = o, Path(o.out).resolve(), []
        self.apps = dict(x.split("=", 1) for x in o.app)
        self.packages, self.installed, self.left = [], set(), []

    def parts(self):
        found = [p for p in PARTS[self.o.round] if getattr(self.o, p.system)]
        if self.o.made_up_mic:
            found = [replace(p, defines=p.defines + FAKE) for p in found]
        if self.o.only:
            if self.o.only not in {p.name for p in found}:
                raise Stop(f"--only {self.o.only}: the parts of this round are {', '.join(p.name for p in found)}")
            self.left = [p.name for p in found if p.name != self.o.only]
            found = [p for p in found if p.name == self.o.only]
        if unknown := self.apps.keys() - {p.name for p in found}:
            raise Stop(f"--app {', '.join(sorted(unknown))}: the parts of this round are {', '.join(p.name for p in found)}")
        return found

    def package(self, part, device):
        if part.name in self.apps:
            app = Path(self.apps[part.name]).resolve()
            if not app.exists():
                raise Stop(f"{app} is not there")
            made = "given, its commit is not known to this script"
        else:
            app = build(part, device.id, self.out)
            made = "commit " + sh("git", "rev-parse", "HEAD", cwd=ROOT).strip()
        self.packages.append(f"{part.name}: {digest(app)} ({made})")
        return allow_keyboard(app, self.out) if part.keyboard and part.system == "ios" else app

    def run(self):
        if self.o.round == "voice":
            self.voice()
        else:
            for part in self.parts():
                print(f"{part.name}", flush=True)
                self.guarded(part.name, lambda: self.one(part))
            if self.o.round == "judge":
                self.guarded("decision", self.decide)
        return self.write()

    def guarded(self, name, work):
        """One broken part, also by a fault of this script, is "not measured": never the exit of a failed limit."""
        try:
            work()
        except Exception as e:
            known = isinstance(e, (Stop, OSError, subprocess.TimeoutExpired))
            if not known:
                traceback.print_exc()
            self.results.append(Result(name, getattr(e, "code", INCOMPLETE) if known else INCOMPLETE,
                                       str(e) if known else f"fault in the desk script: {type(e).__name__}: {e}"))

    def one(self, part):
        device = (Android if part.system == "android" else Ios)(getattr(self.o, part.system))
        app = self.package(part, device)
        timed = self.o.round in ("speed", "piano")
        if timed:
            calm(self.o.wait)
        if self.o.round == "speed":
            with LoadWatch() as watch:
                code, seen = self.speed(part, device, app)
        else:
            # The app on the device may be the one an earlier part of this round put there.
            device.install(app, self.o.wipe or part.system in self.installed)
            self.installed.add(part.system)
            what = part.name.split("-")[1]
            end, limit = ENDS[what]
            log = self.out / f"{part.name}.log"
            if what == "runs":
                device.allow_microphone()

            def picture(name):
                return lambda: device.picture(self.out / f"{name}.png")
            moments = {
                "lesson": [(r'OSTINATO_LESSON \{"k":"result"', picture(part.name))],
                "new": [(r'OSTINATO_LESSON \{"k":"result"', picture(part.name))],
                "heard": [(r'OSTINATO_HEARD \{"k":"half"', picture(f"{part.name}-half")),
                          (r'OSTINATO_HEARD \{"k":"clean"', picture(f"{part.name}-whole"))],
                "runs": [(r'OSTINATO_RUNS \{"k":"leave"', lambda: away(device)),
                         (r'OSTINATO_RUNS \{"k":"back"', picture(f"{part.name}-back"))],
            }.get(what, [])
            facts = []
            with LoadWatch() as watch:
                text = follow(device, log, end, limit, moments,
                              last=lambda: facts.append(device.facts()) if what == "runs" else None)
            code, seen = self.judged(what, text, part.mode)
            seen = ". ".join([seen, *filter(None, facts)])
            if what in ("trial", "guitar"):
                device.open()
        if timed and watch.busy and code != INCOMPLETE:
            seen = f"load {watch.seen[0]} at the start, {watch.seen[-1]} at the end, at most {MAX_LOAD} is allowed. Seen: {seen}"
            code = BUSY
        self.results.append(Result(part.name, code, seen, watch.seen))

    def judged(self, what, text, mode):
        if what in ("lesson", "new"):
            return lesson_verdict(text, new=what == "new")
        if what == "piano":
            return piano_verdict(text, mode)
        if what == "runs":
            return runs_verdict(text)
        if what == "heard":
            return heard_verdict(text)
        if what == "guitar":
            return NO_VERDICT, "the app stands and stays open: the made-up guitar plays whatever timed lesson is started, a bar of yesterday waits"
        if what == "trial":
            return NO_VERDICT, "the app stands and stays open: the button TRIAL opens the lessons"
        if '"k":"failed"' in text:
            return INCOMPLETE, "the bench broke off"
        return PASS, "whole run, judged below"

    def speed(self, part, device, app):
        log = self.out / f"{part.name}.log"
        cmd = [sys.executable, ROOT / "tool/speed_check/run.py", part.system, "--serial", device.id, "--app", app, "--out", log]
        r = subprocess.run([str(c) for c in cmd + ["--wipe"] * self.o.wipe], stderr=subprocess.PIPE, text=True)
        if r.returncode:
            raise Stop(r.stderr.strip(), BUSY if "load of the Mac" in r.stderr else INCOMPLETE)
        code = verdict_of(ROOT / "tool/speed_check/report.py", log, out=self.out / f"{part.name}-table.md")
        return {0: (PASS, "inside every limit"), 1: (FAIL, "over a limit, see the table"),
                3: (NO_VERDICT, "every scene ends; a debug build gives no times to judge")}.get(
                    code, (INCOMPLETE, "the log is not whole"))

    def decide(self):
        cmd, bench = [ROOT / "tool/judge_compare/decide.py"], {}
        for system in ("android", "ios"):
            logs = [f for p in ("bench", "lesson") if (f := self.out / f"{system}-{p}.log").exists()]
            cmd += [f"--{system}", *logs] if logs else []
            bench[system] = self.out / f"{system}-bench.log"
        for system, log in bench.items():  # O2-145 wants the tables
            if log.exists():
                verdict_of(ROOT / "tool/judge_compare/report.py", log, out=self.out / f"{system}-bench-table.md")
        code = verdict_of(*cmd, out=self.out / "decision.md")
        self.results.append(Result("decision", {0: PASS, 1: FAIL}.get(code, INCOMPLETE), {
            0: "YES: the Rust judge may go first", 1: "NO: the Dart judge stays first"}.get(code, "NOT DECIDED")))

    def voice(self):
        """Recordings through the app's own reader, on this Mac: no device, and the load changes no number."""
        here = ROOT / "tool/voice_pilot"
        if left := dirty():
            raise Stop(f"the worktree is not clean:\n{left}")
        sh("shasum", "-a", "256", "-c", "LIMITS.sha256", cwd=here)
        data, prep = Path(self.o.data).resolve(), self.out / "prep"
        if (data / "tracks.json").is_file() and (data / "vocadito.sha256").is_file():
            if prepared(data) != PREPARED:
                raise Stop("this folder is not what prep.py makes from vocadito 1.0")
            prep = data
        elif data.is_file():
            sh(sys.executable, "-I", here / "prep.py", data, prep, timeout=1800)
        else:
            raise Stop(f"--data {data}: neither vocadito.zip nor the folder prep.py made from it")
        if (prep / "vocadito.sha256").read_text().strip() != VOCADITO:
            raise Stop("these are not the recordings the limits were written for (vocadito 1.0)")
        rows = self.out / "voice-rows.jsonl"
        env = {**os.environ, "O2157_DATA": str(prep), "O2157_OUT": str(rows)}
        env.pop("O2157_TRACKS", None)  # a trial with a few recordings is no result
        with open(self.out / "voice.log", "wb") as log:
            code = subprocess.run([*queue(), "flutter", "test", "--no-pub", "-j", "1", "tool/voice_pilot/pilot.dart"],
                                  cwd=ROOT, env=env, stdout=log, stderr=subprocess.STDOUT).returncode
        if code:
            raise Stop("the pilot did not run to its end: voice.log")
        if gone := voice_gaps(rows.read_text(encoding="utf-8"), json.loads((prep / "tracks.json").read_text())):
            raise Stop(f"the measurement is not whole: {gone}")
        table = self.out / "voice-table.txt"
        if verdict_of("-I", here / "metrics.py", rows, out=table):
            raise Stop("the table could not be made: voice-table.txt")
        self.results.append(Result("voice", *voice_verdict(table.read_text(encoding="utf-8"))))
        self.packages.append("the reader of commit " + sh("git", "rev-parse", "HEAD", cwd=ROOT).strip())
        if prep == data:
            self.packages.append("The recordings came from a folder prepared earlier; the archive itself was not read in this round.")

    def write(self):
        codes = [r.code for r in self.results]
        code = next((c for c in (FAIL, INCOMPLETE, BUSY, PASS) if c in codes), NO_VERDICT) if codes else INCOMPLETE
        rows = [f"# {self.o.round}: {WORD[code]}", ""]
        if code == PASS and (without := [r.name for r in self.results if r.code == NO_VERDICT]):
            rows += [f"**Without a verdict:** {', '.join(without)}.", ""]
        if self.o.round != "voice" and (untried := [n for s, n in (("android", "Android"), ("ios", "iOS")) if not getattr(self.o, s)]):
            rows += [f"**Not tried:** {untried[0]}.", ""]
        if self.left:
            rows += [f"**Left out with --only:** {', '.join(self.left)}.", ""]
        rows += ["| Part | Result | Seen | Load at the start, highest, end |",
                "|---|---|---|---|"]
        for r in self.results:
            at = f"{r.load[0]}, {max(r.load)}, {r.load[-1]}" if r.load else ""
            rows.append(f"| {r.name} | {WORD[r.code]} | {' '.join(r.seen.split())} | {at} |")
        rows += ["", *self.packages, "", "An emulator and a simulator are no phone; no outside person took part.", ""]
        (self.out / "RESULT.md").write_text("\n".join(rows), encoding="utf-8")
        print("\n" + "\n".join(rows))
        if self.packages and self.o.round != "voice":
            print("Before anything is archived in Xcode: one ordinary `flutter build`; Flutter keeps the last entry file.")
        return code


def prepared(folder):
    """One number for the prepared recordings, in the order of tracks.json."""
    all_ = hashlib.sha256()
    tracks = json.loads((folder / "tracks.json").read_text())
    for file in (folder / "tracks.json", *(folder / f"{t['id']}.f32" for t in tracks)):
        all_.update(hashlib.sha256(file.read_bytes()).digest())
    return all_.hexdigest()


def voice_gaps(rows, tracks):
    """What a whole measurement has and this one has not: every note in both conditions, 5 noises at 3 levels."""
    rows = [json.loads(x) for x in rows.splitlines()]
    notes = {(r["condition"], r["track"], r["note"]) for r in rows if r["kind"] == "note"}
    noise = {(r["noise"], r["level"]) for r in rows if r["kind"] == "noise"}
    wanted = {(c, t["id"], i) for c in ("clean", "phone") for t in tracks for i in range(len(t["notes"]))}
    gone = [f"{len(tracks)} of 40 recordings"] * (len(tracks) != 40)
    gone += [f"{len(wanted - notes)} notes missing"] * (wanted != notes)
    return ", ".join(gone + [f"{len(noise)} of 15 noises"] * (len(noise) != 15))


def voice_verdict(table):
    lines = table.strip().splitlines()
    last = lines[-1] if lines else ""
    if last == "RESULT: limits 1 to 3 hold in the shown classes":
        unseen = next((x for x in lines if x.startswith("not shown: ")), None)
        return (PASS, f"{last}; {unseen}") if unseen else (INCOMPLETE, "the table does not name what was not shown")
    if last == "RESULT: at least one limit fails":
        return FAIL, last
    return INCOMPLETE, last or "no table"


def main(argv=None):
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("round", choices=(*PARTS, "voice"))
    p.add_argument("--android", metavar="SERIAL", help="one emulator")
    p.add_argument("--ios", metavar="ID", help="one simulator, its full id")
    p.add_argument("--out", required=True, help="a new folder outside the worktree")
    p.add_argument("--app", action="append", default=[], metavar="PART=PATH", help="take this package, do not build")
    p.add_argument("--only", metavar="PART", help="this part of the round and no other")
    p.add_argument("--wipe", action="store_true", help="remove an installed app with its data")
    p.add_argument("--wait", type=float, default=30, metavar="MIN", help="how long to wait for a calm Mac")
    p.add_argument("--made-up-mic", action="store_true", help="runs: build with the made-up microphone (no sound needed)")
    p.add_argument("--data", help="voice: vocadito.zip")
    o = p.parse_args(argv)
    if o.only and o.round in ("voice", "judge"):  # judge decides over all its parts
        p.error(f"--only does not go with {o.round}")
    if o.round == "voice" and not o.data:
        p.error("voice needs --data")
    if o.round != "voice" and not (o.android or o.ios):
        p.error("--android or --ios is needed")
    if o.made_up_mic and o.round != "runs":
        p.error("--made-up-mic belongs to runs")
    if any("=" not in x for x in o.app):
        p.error("--app <part>=<path>")
    out = Path(o.out).resolve()
    if out.is_relative_to(ROOT):
        p.error("--out has to lie outside the worktree")
    try:
        out.mkdir(parents=True)
    except FileExistsError:
        p.error(f"{out} exists: every round gets its own folder")
    # A closed terminal ends this script like Ctrl-C: what was started is stopped, what was changed is put back.
    for signal_ in (signal.SIGTERM, signal.SIGHUP):
        signal.signal(signal_, lambda *_: (_ for _ in ()).throw(KeyboardInterrupt()))
    try:
        return Round(o).run()
    except (Stop, OSError, subprocess.TimeoutExpired) as e:
        print(f"STOPPED, no result: {e}", file=sys.stderr)
        return getattr(e, "code", INCOMPLETE)


if __name__ == "__main__":
    sys.exit(main())
