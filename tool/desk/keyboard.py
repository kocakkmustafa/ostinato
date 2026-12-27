"""keyboard.py <build command>: runs it with the virtual keyboard of the debug build in the profile build.

The piano pilot needs that keyboard, and a debug build is slower than what a user has. The shipped
source sets stay as they are: started by desk.py behind the house's door for heavy commands, this puts
the debug build's own files into android/app/src/profile only while the build runs, and takes them out
again, also when the build fails or the terminal is closed. After a crash of the Mac
`git status` shows what is left there: the manifest is the one of the last commit, the rest is not ours.
"""
import signal
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent.parent
SETS = "android/app/src"
# The debug manifest is the one of the profile build (INTERNET) and the keyboard.
FILES = ("AndroidManifest.xml", "kotlin/com/yulalab/ostinato/VirtualKeyboard.kt", "res/xml/virtual_keyboard.xml")


def run(command, root=ROOT):
    debug, profile = root / SETS / "debug", root / SETS / "profile"
    new = {profile / f: (debug / f).read_bytes() for f in FILES}
    before = {f: f.read_bytes() if f.exists() else None for f in new}
    made = []
    try:
        for file, text in new.items():
            for folder in reversed([p for p in file.parents if not p.exists()]):
                made.append(folder)
                folder.mkdir()
            file.write_bytes(text)
        return subprocess.run(command, cwd=root).returncode
    finally:
        for file, text in before.items():
            if text is None:
                file.unlink(missing_ok=True)
            else:
                file.write_bytes(text)
        for folder in reversed(made):
            if folder.exists():
                folder.rmdir()


SIGNALS = (signal.SIGINT, signal.SIGTERM, signal.SIGHUP)


def _stop(*_):
    for s in SIGNALS:
        signal.signal(s, signal.SIG_IGN)  # a second one must not stop the giving back
    raise KeyboardInterrupt


if __name__ == "__main__":
    for s in SIGNALS:
        signal.signal(s, _stop)
    sys.exit(run(sys.argv[1:]))
