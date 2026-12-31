#!/usr/bin/env python3
"""O2-145: runs the judge measurement in the CI and keeps its log.

Usage: ci.py --log <file> [--minutes N] -- <command that starts app.dart>

The command (`flutter run`) does not end by itself: it is stopped at the last
line of the measurement. Exit: 0 = the log holds a whole run (judge it with
`report.py`), 2 = the run failed, ended early or took too long. Stdlib only.
"""
import argparse
import os
import re
import signal
import subprocess
import sys
import threading

LAST = re.compile(r'OSTINATO_JUDGE \{"k":"(end|failed)"')


def stop(process):
    """The command and everything it started."""
    try:
        os.killpg(process.pid, signal.SIGKILL)
    except ProcessLookupError:
        pass


def main(argv):
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--log", required=True)
    p.add_argument("--minutes", type=float, default=20)
    p.add_argument("command", nargs="+")
    a = p.parse_args(argv)
    seen = None
    with open(a.log, "w", encoding="utf-8") as log:
        process = subprocess.Popen(a.command, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
                                   stderr=subprocess.STDOUT, encoding="utf-8", errors="replace",
                                   start_new_session=True)
        watch = threading.Timer(a.minutes * 60, stop, [process])
        watch.start()
        try:
            for line in process.stdout:
                log.write(line)
                print(line, end="", flush=True)
                if found := LAST.search(line):
                    seen = found.group(1)
                    break
        finally:
            watch.cancel()
            stop(process)
            process.wait()
    if seen != "end":
        why = "the app says it failed" if seen else "no last line: ended early or took too long"
        print(f"NOT MEASURED: {why}", file=sys.stderr)
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
