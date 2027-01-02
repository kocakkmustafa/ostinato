#!/usr/bin/env python3
"""Fetches the sounds listed in sounds.json. Run as: python3 -I fetch_sounds.py DIR"""
import hashlib
import json
import pathlib
import sys
import urllib.request
import zipfile


def main() -> int:
    if len(sys.argv) != 2:
        print("usage: fetch_sounds.py DIR", file=sys.stderr)
        return 64
    record = json.loads(pathlib.Path(__file__).with_name("sounds.json").read_text())
    folder = pathlib.Path(sys.argv[1])
    folder.mkdir(parents=True, exist_ok=True)
    archive = folder / record["file"]
    if not archive.exists():
        url = f"{record['source'].replace('/records/', '/api/records/')}/files/{record['file']}/content"
        urllib.request.urlretrieve(url, archive)
    digest = hashlib.md5(archive.read_bytes()).hexdigest()
    if digest != record["md5"]:
        print(f"{archive}: md5 {digest}, expected {record['md5']}", file=sys.stderr)
        return 1
    wanted = {s["id"] for s in record["sounds"]}
    with zipfile.ZipFile(archive) as z:
        for member in z.namelist():
            name = member.rsplit("/", 1)[-1]
            if name.endswith(".wav") and name[:-4] in wanted:
                (folder / name).write_bytes(z.read(member))
                wanted.discard(name[:-4])
    if wanted:
        print(f"not in the archive: {sorted(wanted)}", file=sys.stderr)
        return 1
    print(f"{len(record['sounds'])} sounds in {folder}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
