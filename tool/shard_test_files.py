#!/usr/bin/env python3
"""Print the test files of one shard, whole files only (CI `gates-app`).

    python3 tool/shard_test_files.py <total> <index> [test-dir]

The list is what `flutter test` runs with no arguments: every file under `test/` (recursive) whose
name ends in `_test.dart` (flutter_tools `_findTests`). It is sorted; shard `index` (0-based) takes
every `total`-th file, so neighbours spread out. A file always runs whole, as in the unsharded run
(`flutter test --total-shards` splits test by test, which broke order-dependent tests). Fail-closed:
bad arguments or an empty shard exit 2.
"""
import sys
from pathlib import Path


def all_files(test_dir="test"):
    root = Path(test_dir)
    return sorted(p.as_posix() for p in root.rglob("*_test.dart") if p.is_file())


def shard(files, total, index):
    if total < 1 or not 0 <= index < total:
        raise ValueError(f"bad shard {index}/{total}")
    picked = files[index::total]
    if not picked:
        raise ValueError(f"shard {index}/{total} is empty ({len(files)} files)")
    return picked


def main(argv):
    if len(argv) not in (3, 4):
        print(__doc__)
        return 2
    try:
        picked = shard(all_files(*argv[3:]), int(argv[1]), int(argv[2]))
    except ValueError as e:
        print(f"shard_test_files: {e}", file=sys.stderr)
        return 2
    print("\n".join(picked))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
