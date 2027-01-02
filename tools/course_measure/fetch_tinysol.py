#!/usr/bin/env python3
"""Fetches the flute and contrabass notes of TinySOL (CC BY 4.0).

    python3 -I tools/course_measure/fetch_tinysol.py DIRECTORY

The archive is about 1 GB. DIRECTORY must be outside the repository: no audio
is committed.
"""

import hashlib
import json
import pathlib
import sys
import tarfile
import urllib.request

URL = "https://zenodo.org/records/3685367/files/TinySOL.tar.gz?download=1"
MD5 = "36030a7fe389da86c3419e5ee48e3b7f"
HERE = pathlib.Path(__file__).resolve().parent


def wanted(name):
    """The instrument of an archive member that is measured, else None."""
    parts = pathlib.PurePosixPath(name).parts
    if not name.endswith(".wav") or "ordinario" not in parts:
        return None
    for folder, instrument in (("Flute", "flute"), ("Contrabass", "contrabass")):
        if folder in parts:
            return instrument
    return None


def allowed():
    record = json.loads((HERE / "datasets.json").read_text())
    entry = next(s for s in record["sets"] if s["id"] == "tinysol")
    return entry["commercialUse"] and entry["use"] == "measured"


def md5_of(path):
    digest = hashlib.md5()
    with open(path, "rb") as handle:
        for block in iter(lambda: handle.read(1 << 20), b""):
            digest.update(block)
    return digest.hexdigest()


def main(argv):
    if len(argv) != 2:
        print(__doc__)
        return 64
    if not allowed():
        print("datasets.json does not allow this set")
        return 1
    target = pathlib.Path(argv[1]).resolve()
    if target.is_relative_to(HERE.parents[1]):
        print("choose a directory outside the repository")
        return 64
    target.mkdir(parents=True, exist_ok=True)
    archive = target / "TinySOL.tar.gz"
    if not archive.exists():
        urllib.request.urlretrieve(URL, archive)
    if md5_of(archive) != MD5:
        print(f"wrong checksum, delete {archive} and try again")
        return 1
    count = {}
    with tarfile.open(archive) as tar:
        for member in tar:
            instrument = wanted(member.name)
            if instrument is None or not member.isfile():
                continue
            folder = target / instrument
            folder.mkdir(exist_ok=True)
            # Only the base name is used, so no member can leave the folder.
            name = pathlib.PurePosixPath(member.name).name
            (folder / name).write_bytes(tar.extractfile(member).read())
            count[instrument] = count.get(instrument, 0) + 1
    print(json.dumps(count))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
