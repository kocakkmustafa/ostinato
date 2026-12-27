#!/usr/bin/env python3
"""O2-113: starts the measuring app 24 times and writes one complete log.

  run.py android --serial emulator-5554 --app app-profile.apk --out speed.log
  run.py ios --serial <simulator id> --app Runner.app --out speed-ios.log

The app is built with OSTINATO_SPEED_CHECK (README.md). It must not be on the
device yet: with --wipe an app that is there is removed WITH ITS DATA. Only an
emulator or simulator is accepted, named by its own id.
Then: report.py <log>. Stdlib only.
"""
import argparse
import hashlib
import json
import os
import plistlib
import re
import subprocess
import sys
import tempfile
import time

sys.path.append(os.path.join(os.path.dirname(os.path.abspath(__file__)), "../desk"))
import simlog  # noqa: E402

PACKAGE = "com.yulalab.ostinato"
TAG = "OSTINATO_SPEED "
STARTS, WARMUPS = 24, 2  # start 0 prepares, 1-2 warm up, 3-22 count, 23 is the long one
MAX_LOAD = 25


class Stop(Exception):
    pass


def lines(text):
    """(time in s or None, record) of every line of the app"""
    out = []
    for line in text.splitlines():
        at = line.find(TAG)
        if at < 0:
            continue
        stamp = re.match(r"\s*(\d+\.\d+)\s", line)
        try:
            record = json.JSONDecoder().raw_decode(line[at + len(TAG):])[0]
        except ValueError:
            raise Stop(f"cut line: {line[at:at + 60]}") from None
        out.append((float(stamp[1]) if stamp else None, record))
    return out


def join_parts(found):
    """Whole records; a missing or doubled part stops the run."""
    whole, parts = [], {}
    for r in found:
        if r["k"] == "part":
            parts.setdefault((r["of"], r["n"]), []).append(r)
        else:
            whole.append(r)
    for (name, n), ps in parts.items():
        if [p["i"] for p in ps] != list(range(n)):
            raise Stop(f"{name}: {len(ps)} of {n} parts in the device log")
        whole.append(json.loads("".join(p["d"] for p in ps)))
    return whole


def start_time(text):
    """Android's own line for the start of the app, in the same device clock."""
    m = re.findall(rf"^\s*(\d+\.\d+)\s.*ActivityTaskManager: START u0 .*{re.escape(PACKAGE)}/",
                   text, re.M)
    if len(m) != 1:
        raise Stop(f"{len(m)} start lines in the device log, 1 is needed")
    return float(m[0])


def one_start(text, start, began=None):
    """The records of one start. [began]: host time of the start (iOS only)."""
    found = lines(text)
    kinds = [r["k"] for _, r in found]
    if "failed" in kinds:
        raise Stop(f"start {start}: {next(r for _, r in found if r['k'] == 'failed')['error']}")
    if kinds.count("stage") != 1 or kinds.count("end") != 1:
        raise Stop(f"start {start}: no single stage and end line")
    stamp, stage = next((t, r) for t, r in found if r["k"] == "stage")
    if stage["start"] != start:
        raise Stop(f"the app counts start {stage['start']}, this is start {start}")
    out = [r for r in join_parts([r for _, r in found]) if r["k"] not in ("stage", "end")]
    if 0 < start < STARTS - 1:
        if stamp is None:
            raise Stop(f"start {start}: the stage line has no time")
        ms = (stamp - (start_time(text) if began is None else began)) * 1000
        out.append({"k": "open", "run": start, "warmup": start <= WARMUPS, "ms": round(ms, 1)})
    return out


def load():
    value = round(os.getloadavg()[0], 1)
    if value > MAX_LOAD:
        raise Stop(f"load of the Mac {value}, at most {MAX_LOAD} is allowed: wait and start again")
    return {"k": "load", "load": value}


def sh(*cmd, timeout=120):
    r = subprocess.run(cmd, capture_output=True, text=True, errors="replace", timeout=timeout)
    if r.returncode:
        raise Stop(f"{' '.join(cmd[:6])}: {r.stderr.strip()[-300:]}")
    return r.stdout


def named(app):
    """Which build was measured: the hash of its program file and the commit of this folder."""
    file = os.path.join(app, "Frameworks/App.framework/App") if os.path.isdir(app) else app
    with open(file, "rb") as f:
        digest = hashlib.sha256(f.read()).hexdigest()
    here = os.path.dirname(os.path.abspath(__file__))
    return {"k": "app", "sha256": digest, "commit": sh("git", "-C", here, "rev-parse", "HEAD").strip()}


def android(serial, app, wipe=False):
    adb = ("adb", "-s", serial)
    if not serial.startswith("emulator-"):
        raise Stop("only an emulator: the app's data is cleared")
    if f"package:{PACKAGE}\n" in sh(*adb, "shell", "pm", "list", "packages", PACKAGE).replace("\r", ""):
        if not wipe:
            raise Stop("the app is on this emulator already: --wipe removes it with its data")
        sh(*adb, "uninstall", PACKAGE)
    sh(*adb, "install", app, timeout=600)
    sh(*adb, "logcat", "-G", "16M")

    def run(start, limit):
        sh(*adb, "shell", "am", "force-stop", PACKAGE)
        time.sleep(2)
        sh(*adb, "logcat", "-c")
        sh(*adb, "shell", "am", "start", "-W", "-n", f"{PACKAGE}/.MainActivity")
        until = time.time() + limit
        while time.time() < until:
            time.sleep(2)
            text = sh(*adb, "logcat", "-d", "-v", "epoch")
            if re.search(TAG + r'\{"k":"(end|failed)"', text):
                return one_start(text, start)
        raise Stop(f"start {start}: not finished after {limit} s")

    try:
        yield from (run(i, 1800 if i == STARTS - 1 else 90) for i in range(STARTS))
    finally:
        sh(*adb, "shell", "am", "force-stop", PACKAGE)


def ios(udid, app, wipe=False):
    """Debug build on a simulator: the scenes must end, no time gets a verdict."""
    simctl = ("xcrun", "simctl")
    if not re.fullmatch(r"[0-9A-F]{8}(-[0-9A-F]{4}){3}-[0-9A-F]{12}", udid):
        raise Stop("the full id of one simulator is needed, not 'booted' or a name")
    with open(os.path.join(app, "Info.plist"), "rb") as f:
        if plistlib.load(f).get("CFBundleIdentifier") != PACKAGE:
            raise Stop("this is not the Ostinato app")
    # A simulator that cannot be asked stops here, it does not count as empty.
    if PACKAGE in sh(*simctl, "listapps", udid):
        if not wipe:
            raise Stop("the app is on this simulator already: --wipe removes it with its data")
        sh(*simctl, "uninstall", udid, PACKAGE)
    sh(*simctl, "install", udid, app, timeout=600)

    def run(start, limit):
        # Since iOS 27 the lines stand in the system log, no longer on the console: both are read.
        subprocess.run([*simctl, "terminate", udid, PACKAGE], capture_output=True, timeout=60)
        with tempfile.TemporaryDirectory() as folder, \
                simlog.SystemLog(udid, os.path.join(folder, "system.log"), simctl) as system:
            return one_run(start, limit, system)

    def one_run(start, limit, system):
        began = time.time()
        system.now()
        p = subprocess.Popen([*simctl, "launch", "--console-pty", "--terminate-running-process",
                              udid, PACKAGE],
                             stdout=subprocess.PIPE, stderr=subprocess.STDOUT, stdin=subprocess.DEVNULL)
        os.set_blocking(p.stdout.fileno(), False)
        console, rest, count, ends = [], b"", 0, re.compile(TAG + r'\{"k":"(end|failed)"')
        try:
            while time.time() < began + limit:
                chunk, now = p.stdout.read(), time.time()
                *full, rest = (rest + (chunk or b"")).split(b"\n")
                console += [f"{now:.3f} {x.decode(errors='replace')}" for x in full]
                said = system.lines()
                fresh = console[len(console) - len(full):] + [x for _, x in said[count:]]
                count = len(said)
                if any(map(ends.search, fresh)):
                    text = simlog.both(console, [f"{at:.3f} {x}" for at, x in said])
                    return one_start("\n".join(text), start, began)
                if not fresh:
                    time.sleep(0.01)
            if not count and not any(map(simlog.ours, console)):
                raise Stop(f"start {start}: no line of the app in {limit} s, neither on the console nor in "
                           f"the system log{system.trouble()}")
            raise Stop(f"start {start}: not finished after {limit} s")
        finally:
            try:
                subprocess.run([*simctl, "terminate", udid, PACKAGE], capture_output=True, timeout=60)
            finally:
                simlog.end(p)  # the simctl process started above
                p.stdout.close()

    yield from (run(i, 1800 if i == STARTS - 1 else 180) for i in range(STARTS))


def main():
    a = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawTextHelpFormatter)
    a.add_argument("platform", choices=("android", "ios"))
    a.add_argument("--serial", required=True)
    a.add_argument("--app", required=True)
    a.add_argument("--out", required=True)
    a.add_argument("--wipe", action="store_true", help="remove an installed app with its data")
    o = a.parse_args()
    if os.path.exists(o.out):
        a.error(f"{o.out} exists: every measurement gets its own file")
    try:
        with open(o.out, "x", encoding="utf-8") as f:
            def write(r):
                f.write(TAG + json.dumps(r) + "\n")
                f.flush()

            write(load())
            write(named(o.app))
            for i, found in enumerate((android if o.platform == "android" else ios)(o.serial, o.app, o.wipe)):
                for r in found:
                    write(r)
                print(f"start {i} of {STARTS - 1} done", flush=True)
            write(load())
            write({"k": "complete", "starts": STARTS})
    except (Stop, subprocess.TimeoutExpired, OSError) as e:
        print(f"STOPPED, no result: {e}", file=sys.stderr)
        return 2
    print(f"complete: {o.out}\nnow: python3 tool/speed_check/report.py {o.out}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
