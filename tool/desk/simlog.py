"""The lines of our own app from the system log of ONE simulator, beside its console.

On iOS 27 `simctl launch --console-pty` no longer passes on what Flutter prints; the same lines stand
in the simulator's system log (seen by the desk on 2026-12-27). Used by desk.py and by
tool/speed_check/run.py. Stdlib only.
"""
import json
import re
import select
import subprocess
import sys
import time
from collections import Counter
from datetime import datetime

OURS = re.compile(r"OSTINATO_[A-Z]+ \{|PIANO_PILOT ")
PREDICATE = ('processImagePath ENDSWITH "/Runner" AND '
             '(eventMessage CONTAINS "OSTINATO_" OR eventMessage CONTAINS "PIANO_PILOT ")')
CUT = "<…>"  # `log` ends a message with this after about 1,000 letters
READY = 10  # s until the log is followed; without it the console alone counts


def ours(line):
    """The part of a line that our app said, or None."""
    found = OURS.search(line)
    return line[found.start():].rstrip() if found else None


def end(process, wait=5):
    """One process that we started, by its own number."""
    if process.poll() is None:
        process.terminate()
        try:
            process.wait(wait)
        except subprocess.TimeoutExpired:
            process.kill()
            process.wait(wait)


def both(console, system):
    """Whole lines of the console and of the system log as one list, in their order. A line that both have
    counts once; a line that one of them has twice was said twice."""
    said = [x for x in console if ours(x)]
    free, theirs = Counter(map(ours, said)), []
    for line in system:
        key = ours(line)
        if key.endswith(CUT):  # the console may have it whole
            key = next((k for k, n in free.items() if n and k.startswith(key[:-len(CUT)])), key)
        free[key] -= 1
        theirs.append((key, line))

    def numbered(keys):
        seen = Counter()
        for key in keys:
            seen[key] += 1
            yield key, seen[key]
    out = list(zip(numbered(map(ours, said)), said))
    place, at = {name: i for i, (name, _) in enumerate(out)}, 0
    more = [[] for _ in range(len(out) + 1)]  # what only the system log has, before line i of the console
    for name, (_, line) in zip(numbered(k for k, _ in theirs), theirs):
        if name in place:
            at = place[name] + 1
        else:
            more[at].append(line)
    merged = list(more[0])
    for i, (_, line) in enumerate(out):
        merged += [line, *more[i + 1]]
    return merged


class SystemLog:
    """Follows the log while the `with` lasts. [file]: what `log` said, kept beside the result.
    Start the app only inside the `with`, and call [now] just before: older lines do not count."""

    def __init__(self, udid, file, simctl=("xcrun", "simctl")):
        self.udid, self.file, self.since = udid, file, time.time()
        # The timeout is only a net, should the log inside the simulator outlive the simctl we end.
        self.command = [*simctl, "spawn", udid, "log", "stream", "--style", "ndjson", "--timeout", "60m",
                        "--predicate", PREDICATE]
        self._found, self._rest, self._ready, self._other = [], b"", False, ""

    def __enter__(self):
        with open(self.file, "wb") as f:
            self._read = open(self.file, "rb")
            # Not the log itself but a small guard (below): it ends the log also when we are killed.
            # In a session of its own, so that Ctrl-C does not end the guard before the log.
            self._guard = subprocess.Popen([sys.executable, __file__, *self.command], stdin=subprocess.PIPE,
                                           stdout=f, stderr=subprocess.STDOUT, start_new_session=True)
        try:
            until = time.time() + READY
            while not self._ready and self._guard.poll() is None and time.time() < until:
                time.sleep(.05)
                self.lines()
            time.sleep(.5)  # the first line of `log` comes just before it listens
        except BaseException:
            self.__exit__()
            raise
        return self

    def __exit__(self, *_):
        self._guard.stdin.close()
        try:
            self._guard.wait(15)
        except subprocess.TimeoutExpired:
            end(self._guard)
        self._read.close()

    def now(self):
        self.since, self._found = time.time(), []

    def lines(self):
        """(time in s, line) of everything our app has said in this run up to now."""
        *full, self._rest = (self._rest + self._read.read()).split(b"\n")
        for raw in full:
            text = raw.decode(errors="replace").strip()
            try:
                r = json.loads(text)
                at = datetime.strptime(r["timestamp"], "%Y-%m-%d %H:%M:%S.%f%z").timestamp()
                path, message = r["processImagePath"], r["eventMessage"]
            except (ValueError, KeyError, TypeError):
                if text.startswith("Filtering the log data"):
                    self._ready = True
                elif text and not text.startswith("{"):
                    self._other = text
                continue
            device = re.search(r"/Devices/([0-9A-F-]{36})/", path)
            if at < self.since or device and device[1] != self.udid:
                continue
            self._found += [(at, x) for x in message.splitlines() if ours(x)]
        return self._found

    def trouble(self):
        """Why the log was not followed to the end, or nothing."""
        self.lines()
        return "" if self._guard.poll() is None else f"; the system log was not followed: {self._other or 'it ended'}"


def guard(command):
    """Runs the log until our caller closes this process's input: when it is done, and when it is gone."""
    log = subprocess.Popen(command, stdin=subprocess.DEVNULL)
    try:
        while log.poll() is None and not select.select([sys.stdin], [], [], .5)[0]:
            pass
    finally:
        end(log)
    return log.returncode


if __name__ == "__main__":
    sys.exit(guard(sys.argv[1:]))
