#!/usr/bin/env python3
"""Answers the system's own permission windows while the app runs a trial.

Usage: host.py android APP.apk OUTPUT_DIR case:answer ...
       host.py ios UDID Runner.app OUTPUT_DIR case:answer ...

Each case is a fresh install, so the system has not been asked before. The
app side is support.dart. On the iPhone simulator the windows are tapped by
the XCUITest of tapper.swift, which this script builds and starts. On the
Android emulator they are found with uiautomator and tapped with input.
"""

import os
import pathlib
import re
import shutil
import subprocess
import sys
import time
import xml.etree.ElementTree as ET

HERE = pathlib.Path(__file__).resolve().parent
STEP_TIMEOUT = 420


def run(*args, check=True, binary=False, **kwargs):
    text = {} if binary else {"text": True, "errors": "replace"}
    done = subprocess.run(list(args), capture_output=True, **text, **kwargs)
    if check and done.returncode != 0:
        raise SystemExit(
            f"::error::{' '.join(args)} ended with {done.returncode}: "
            f"{done.stderr if not binary else done.stderr.decode(errors='replace')}"
        )
    return done.stdout if binary else done.stdout.strip()


class Android:
    DOCUMENTS = "app_flutter"
    ALLOW_IDS = (
        "permission_allow_foreground_only_button",
        "permission_allow_button",
        "permission_allow_one_time_button",
    )
    DENY_IDS = ("permission_deny_button", "permission_deny_and_dont_ask_again_button")

    def __init__(self, args):
        self.apk, out = args[0], args[1]
        self.out = pathlib.Path(out)
        self.package = os.environ["TRIAL_APP_ID"]
        self.cases = args[2:]

    def adb(self, *args, **kwargs):
        return run("adb", *args, **kwargs)

    def as_app(self, command):
        return self.adb("shell", f"run-as {self.package} sh -c '{command}'", check=False)

    def setup(self):
        pass

    def start(self, trial_case):
        # A fresh install: every permission is as never asked.
        self.adb("uninstall", self.package, check=False)
        self.adb("install", "-t", self.apk)
        self.write("trial_case", trial_case)
        self.adb("logcat", "-c", check=False)
        self.adb("shell", "am", "start", "-W", "-n", f"{self.package}/.MainActivity")

    def read(self, name):
        return self.as_app(f"cat {self.DOCUMENTS}/{name} 2>/dev/null")

    def write(self, name, text, append=False):
        arrow = ">>" if append else ">"
        safe = re.sub(r"[^A-Za-z0-9 :._-]", "", text)
        self.as_app(
            f'mkdir -p {self.DOCUMENTS} && echo "{safe}" {arrow} {self.DOCUMENTS}/{name}'
        )

    def remove(self, name):
        self.as_app(f"rm -f {self.DOCUMENTS}/{name}")

    def screenshot(self, name):
        (self.out / f"{name}.png").write_bytes(
            self.adb("exec-out", "screencap", "-p", binary=True, check=False)
        )

    def window(self):
        self.adb("shell", "rm", "-f", "/sdcard/trial_ui.xml", check=False)
        self.adb("shell", "uiautomator", "dump", "/sdcard/trial_ui.xml", check=False)
        xml = self.adb("shell", "cat", "/sdcard/trial_ui.xml", check=False)
        try:
            return xml, list(ET.fromstring(xml).iter("node"))
        except ET.ParseError:
            return xml, []

    def tap(self, node):
        x1, y1, x2, y2 = map(int, re.findall(r"\d+", node.get("bounds")))
        self.adb("shell", "input", "tap", str((x1 + x2) // 2), str((y1 + y2) // 2))

    def answer(self, word):
        """Answers the window in front, if it is one. Returns its words."""
        xml, nodes = self.window()
        if not nodes:
            return None
        texts = " | ".join(n.get("text") for n in nodes if n.get("text"))
        packages = {n.get("package") for n in nodes}
        # A slow runner's own "isn't responding" window covers the question:
        # it is the emulator's, not the app's, and is told to wait.
        if "isn't responding" in texts or "isn’t responding" in texts:
            for node in nodes:
                if node.get("text") == "Wait":
                    print(f"     emulator window, wait: {texts[:120]}")
                    self.tap(node)
                    return None
        if any("permissioncontroller" in p for p in packages):
            for wanted in self.ALLOW_IDS if word == "allow" else self.DENY_IDS:
                for node in nodes:
                    if node.get("resource-id", "").endswith(":id/" + wanted):
                        (self.out / f"window-{int(time.time())}.xml").write_text(xml)
                        self.tap(node)
                        return f"permission window: {texts}"
        # Health Connect has its own screen, with switches and two buttons.
        if any("healthconnect" in p or "health.connect" in p for p in packages):
            (self.out / f"health-{int(time.time())}.xml").write_text(xml)
            by_text = {(n.get("text") or "").lower(): n for n in nodes}
            if word == "allow":
                if "allow all" in by_text and not self.health_all:
                    self.tap(by_text["allow all"])
                    self.health_all = True
                    return None
                node = by_text.get("allow")
            else:
                # A node without children counts as false: no `or` here.
                node = next(
                    (by_text[w] for w in ("don’t allow", "don't allow", "cancel")
                     if w in by_text),
                    None,
                )
            if node is not None:
                self.tap(node)
                return f"health screen: {texts}"
        return None

    def leave_other_app(self):
        """The system camera or picker stays in front: go back to the app."""
        focus = self.adb("shell", "dumpsys", "activity", "activities", check=False)
        top = next(
            (l for l in focus.splitlines() if "topResumedActivity" in l), ""
        )
        if "camera" in top.lower() or "photopicker" in top.lower():
            print(f"     another app in front, back: {top.strip()}")
            self.adb("shell", "input", "keyevent", "4")

    def log(self):
        tags = ("flutter:*", "AndroidRuntime:E", "FLUTTER_HEALTH:*")
        everything = self.adb("logcat", "-d", check=False)
        (self.out / f"logcat-{int(time.time())}.txt").write_text(everything)
        return self.adb("logcat", "-d", "-s", *tags, check=False)

    def stop(self):
        self.adb("shell", "am", "force-stop", self.package)

    def close(self):
        pass


class Ios:
    def __init__(self, args):
        self.udid, self.app, out = args[0], args[1], args[2]
        self.out = pathlib.Path(out).resolve()
        self.bundle = os.environ["TRIAL_APP_ID"]
        self.cases = args[3:]
        self.bridge = self.out / "bridge"
        self.documents = None
        self.tapper = None

    def simctl(self, *args, **kwargs):
        return run("xcrun", "simctl", *args, **kwargs)

    def setup(self):
        shutil.rmtree(self.bridge, ignore_errors=True)
        self.bridge.mkdir(parents=True)
        project = self.out / "tapper"
        run("ruby", str(HERE / "make_tapper.rb"), str(project), str(HERE / "tapper.swift"))
        log = (self.out / "tapper.log").open("w")
        env = dict(
            os.environ,
            TEST_RUNNER_TAPPER_DIR=str(self.bridge),
            TEST_RUNNER_TAPPER_APP=self.bundle,
        )
        self.tapper = subprocess.Popen(
            [
                "xcodebuild", "test",
                "-project", str(project / "Tapper.xcodeproj"),
                "-scheme", "Tapper",
                "-destination", f"id={self.udid}",
                "-parallel-testing-enabled", "NO",
                "CODE_SIGNING_ALLOWED=NO",
            ],
            stdout=log, stderr=subprocess.STDOUT, env=env,
        )
        deadline = time.monotonic() + 600
        while not (self.bridge / "ready").exists():
            if self.tapper.poll() is not None or time.monotonic() > deadline:
                print((self.out / "tapper.log").read_text()[-6000:])
                raise SystemExit("::error::the tapper did not start")
            time.sleep(2)

    def start(self, trial_case):
        self.simctl("terminate", self.udid, self.bundle, check=False)
        self.simctl("uninstall", self.udid, self.bundle, check=False)
        self.simctl("privacy", self.udid, "reset", "all", self.bundle, check=False)
        self.simctl("install", self.udid, self.app)
        data = self.simctl("get_app_container", self.udid, self.bundle, "data")
        self.documents = pathlib.Path(data) / "Documents"
        self.documents.mkdir(parents=True, exist_ok=True)
        self.write("trial_case", trial_case)
        self.simctl("launch", self.udid, self.bundle)

    def read(self, name):
        try:
            return (self.documents / name).read_text(errors="replace").strip()
        except OSError:
            return ""

    def write(self, name, text, append=False):
        with (self.documents / name).open("a" if append else "w") as file:
            file.write(text + "\n")

    def remove(self, name):
        (self.documents / name).unlink(missing_ok=True)

    def screenshot(self, name):
        self.simctl(
            "io", self.udid, "screenshot", str(self.out / f"{name}.png"), check=False
        )

    def answer(self, word):
        """The tapper taps; this hands it the word and reads what it did."""
        if self.tapper.poll() is not None:
            print((self.out / "tapper.log").read_text()[-6000:])
            raise SystemExit("::error::the tapper ended while a window was expected")
        done = self.bridge / "answered"
        if done.exists():
            text = done.read_text().strip()
            done.unlink()
            return text
        request = self.bridge / "request"
        if not request.exists():
            request.write_text(word)
        return None

    def leave_other_app(self):
        pass

    def idle(self):
        (self.bridge / "request").unlink(missing_ok=True)

    def log(self):
        return self.simctl(
            "spawn", self.udid, "log", "show", "--last", "5m", "--style", "compact",
            "--predicate", 'process == "Runner"', check=False,
        )

    def stop(self):
        self.idle()
        self.simctl("terminate", self.udid, self.bundle, check=False)

    def close(self):
        if self.tapper is None:
            return
        (self.bridge / "stop").write_text("stop")
        try:
            self.tapper.wait(timeout=120)
        except subprocess.TimeoutExpired:
            self.tapper.kill()


def trial(device, spec):
    name, word = spec.split(":")
    label = f"{name}-{word}"
    print(f"--- {label}", flush=True)
    device.health_all = False
    device.start(f"{name} {word}")
    deadline = time.monotonic() + STEP_TIMEOUT
    windows = []
    try:
        while time.monotonic() < deadline:
            shot = device.read("trial_shot")
            if shot:
                time.sleep(1)
                device.screenshot(shot)
                device.remove("trial_shot")
            asked = device.read("trial_dialog")
            if asked:
                words = asked.split(",")
                asked = words[min(len(windows), len(words) - 1)]
                said = device.answer(asked)
                if said:
                    windows.append(said)
                    print(f"     answered {asked}: {said[:300]}", flush=True)
                    device.write("trial_answered", said[:200], append=True)
                else:
                    device.leave_other_app()
            elif isinstance(device, Ios):
                device.idle()
            result = device.read("trial_result")
            if result == "PASS":
                print(f"ok   {label}")
                return "PASS", windows
            if result.startswith("FAIL"):
                print(f"::error::{label}: {result}")
                return "FAIL", windows
            time.sleep(1)
        device.screenshot(f"timeout-{label}")
        print(f"::error::{label}: no result within {STEP_TIMEOUT} s")
        return "NO RESULT", windows
    finally:
        log = device.log()
        (device.out / f"{label}-{int(time.time())}.log").write_text(log)
        since = [l for l in log.splitlines() if "TUNERTRACE" in l]
        print("\n".join(l[:260] for l in since[-6:]))
        if device.read("trial_result") != "PASS":
            print(f"--- end of the app log, {label}")
            print("\n".join(log.splitlines()[-120:]))
        device.stop()


def main():
    device = {"android": Android, "ios": Ios}[sys.argv[1]](sys.argv[2:])
    device.out.mkdir(parents=True, exist_ok=True)
    rows = []
    try:
        device.setup()
        for spec in device.cases:
            rows.append((spec, *trial(device, spec)))
    finally:
        device.close()
    table = "| case | result | system windows answered |\n|---|---|---|\n" + "".join(
        f"| {spec} | {result} | {len(windows)} |\n" for spec, result, windows in rows
    )
    print(table)
    summary = os.environ.get("GITHUB_STEP_SUMMARY")
    if summary:
        with open(summary, "a") as file:
            file.write(table)
    return 0 if rows and all(result == "PASS" for _, result, _ in rows) else 1


if __name__ == "__main__":
    sys.exit(main())
