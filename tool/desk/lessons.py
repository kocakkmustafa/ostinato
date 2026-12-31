"""lessons.py <build command>: runs it with the lessons and words of the closed courses in pubspec.yaml.

Started by desk.py behind the house's door for heavy commands, so the file is changed only while the
build runs. It is put back byte for byte, also when the build fails or the terminal is closed.
"""
import re
import signal
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent.parent


def with_lessons(spec):
    folder = "    - content/v1/ear/\n"
    words = re.compile(r"    - path: (assets/l10n/[\w-]+)\.ear\.json\n      transformers:\n        - package: l10n_compact\n")
    if spec.count(folder) != 1 or not words.search(spec):
        raise ValueError("pubspec.yaml: the place for the lessons was not found")
    # A course that opened stands in the file already and is not added a second time.
    closed = [c for c in ("voc", "pno") if f"    - content/v1/{c}/\n" not in spec]
    spec = spec.replace(folder, folder + "".join(f"    - content/v1/{c}/\n" for c in closed))
    return words.sub(lambda m: m[0] + "".join(m[0].replace(".ear.json", f".{c}.json") for c in closed), spec)


def run(command, root=ROOT):
    file = root / "pubspec.yaml"
    before = file.read_bytes()
    try:
        file.write_bytes(with_lessons(before.decode()).encode())
        return subprocess.run(command, cwd=root).returncode
    finally:
        file.write_bytes(before)


def _stop(*_):
    raise KeyboardInterrupt


if __name__ == "__main__":
    for s in (signal.SIGTERM, signal.SIGHUP):
        signal.signal(s, _stop)
    sys.exit(run(sys.argv[1:]))
