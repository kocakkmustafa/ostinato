#!/usr/bin/env python3
"""Says in text where a crash dump of the emulator stopped: signal, library and offset.

Only this line leaves the dump. The dump itself holds memory and is never kept.
"""
import struct
import sys
from pathlib import Path


def summary(data: bytes) -> str:
    magic, _, count, directory = struct.unpack_from("<4sIII", data, 0)
    if magic != b"MDMP":
        return "not a crash dump"
    streams = {}
    for i in range(count):
        kind, _, rva = struct.unpack_from("<III", data, directory + 12 * i)
        streams[kind] = rva
    if 6 not in streams:  # the exception stream
        return "no crash recorded in it"
    rva = streams[6]
    signal = struct.unpack_from("<I", data, rva + 8)[0]
    context = struct.unpack_from("<I", data, rva + 164)[0]
    pc = struct.unpack_from("<Q", data, context + 0xF8)[0]  # RIP, x86-64
    where = "no known library"
    if 4 in streams:  # the module list
        modules = streams[4]
        for i in range(struct.unpack_from("<I", data, modules)[0]):
            entry = modules + 4 + 108 * i
            base, size = struct.unpack_from("<QI", data, entry)
            if base <= pc < base + size:
                name = struct.unpack_from("<I", data, entry + 20)[0]
                length = struct.unpack_from("<I", data, name)[0]
                path = data[name + 4 : name + 4 + length].decode("utf-16-le", "replace")
                where = f"{path.rsplit('/', 1)[-1]} +0x{pc - base:x}"
    return f"signal {signal} in {where}"


if __name__ == "__main__":
    for path in sys.argv[1:]:
        try:
            said = summary(Path(path).read_bytes())
        except (OSError, struct.error) as error:
            said = f"unreadable: {type(error).__name__}"
        print(f"{Path(path).name}: {said}")
