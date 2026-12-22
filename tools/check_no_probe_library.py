#!/usr/bin/env python3
"""The test-only Rust library `ostinato_probe` is in no app package (O2-086).

    python3 tools/check_no_probe_library.py android build/app/outputs/bundle/release/app-release.aab
    python3 tools/check_no_probe_library.py ios     build/ios/iphoneos/Runner.app

`hook/build.dart` builds `rust/probe` only for the test host. This reads the built package, so a fault in the
hook turns the release job red. It compares names, not contents.
Exit: 0 not there, 1 found, 2 not readable, or the app's own library `ostinato_native` is missing (wrong package).
"""
import os
import sys
import zipfile

PROBE = "ostinato_probe"
NATIVE = {"android": "base/lib/arm64-v8a/libostinato_native.so",
          "ios": "Frameworks/ostinato_native.framework/ostinato_native"}


def names(platform, path):
    if platform == "android":
        with zipfile.ZipFile(path) as package:
            return package.namelist()

    def refuse(error):
        raise error

    return [os.path.relpath(os.path.join(folder, name), path).replace(os.sep, "/")
            for folder, folders, files in os.walk(path, onerror=refuse) for name in folders + files]


def main(argv):
    if len(argv) != 2 or argv[0] not in NATIVE:
        print(__doc__, file=sys.stderr)
        return 2
    platform, path = argv
    try:
        found = names(platform, path)
    except (OSError, zipfile.BadZipFile) as error:
        print(f"NOT READABLE: {type(error).__name__}", file=sys.stderr)
        return 2
    if NATIVE[platform] not in found:
        print(f"NOT READABLE: no {NATIVE[platform]} in the package", file=sys.stderr)
        return 2
    probe = [name for name in found if PROBE in name.lower()]
    for name in probe:
        print(f"RED: test-only library in the {platform} package: {name}")
    if not probe:
        print(f"ok: {len(found)} names read in the {platform} package, no {PROBE}")
    return 1 if probe else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
