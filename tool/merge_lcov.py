#!/usr/bin/env python3
"""Merge lcov files from test shards into one (CI `gates-coverage`).

    python3 tool/merge_lcov.py OUT.info SHARD1.info [SHARD2.info ...]

Per SF file and per DA line the hit counts are summed, so a line is covered when any shard covered
it. LF/LH are recomputed from the merged DA lines. Fail-closed: a missing, empty,
damaged, truncated or record-less input exits 2 (no silent green). Only SF/DA/LF/LH are used by tools/check_coverage.py; other record types
(FN*, BRDA*) are not produced by `flutter test --coverage` and are not carried over.
"""
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "tools"))
from check_coverage import lcov_damage  # noqa: E402 - one damage rule for both coverage gates


def parse(text):
    """{SF: {line: hits}} — a file seen several times (or in several inputs) accumulates."""
    files, cur = {}, None
    for raw in text.splitlines():
        line = raw.strip()
        if line.startswith("SF:"):
            cur = files.setdefault(line[3:], {})
        elif line.startswith("DA:") and cur is not None:
            fields = line[3:].split(",")
            n, hits = int(fields[0]), int(fields[1])
            cur[n] = cur.get(n, 0) + hits
        elif line == "end_of_record":
            cur = None
    return files


def merge(texts):
    out = {}
    for text in texts:
        for sf, lines in parse(text).items():
            dst = out.setdefault(sf, {})
            for n, hits in lines.items():
                dst[n] = dst.get(n, 0) + hits
    return out


def render(files):
    parts = []
    for sf in sorted(files):
        lines = files[sf]
        parts.append(f"SF:{sf}")
        parts += [f"DA:{n},{lines[n]}" for n in sorted(lines)]
        parts += [f"LF:{len(lines)}", f"LH:{sum(1 for h in lines.values() if h > 0)}", "end_of_record"]
    return "\n".join(parts) + "\n"


def main(argv):
    if len(argv) < 3:
        print(__doc__)
        return 2
    texts = []
    for p in argv[2:]:
        path = Path(p)
        if not path.is_file() or not path.read_text(encoding="utf-8", errors="replace").strip():
            print(f"merge_lcov: {p} is missing or empty")
            return 2
        text = path.read_text(encoding="utf-8", errors="replace")
        damage = lcov_damage(text, need_lines=True)
        if damage:
            print(f"merge_lcov: {p} is damaged or truncated: {damage}")
            return 2
        if not parse(text):
            print(f"merge_lcov: {p} has no SF record")
            return 2
        texts.append(text)
    merged = merge(texts)
    if not merged:
        print("merge_lcov: no SF records in any input")
        return 2
    Path(argv[1]).write_text(render(merged), encoding="utf-8")
    total = sum(len(v) for v in merged.values())
    print(f"merge_lcov: {len(argv) - 2} inputs, {len(merged)} files, {total} lines -> {argv[1]}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
