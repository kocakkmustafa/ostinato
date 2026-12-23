"""Tests of `tool/check_undefined_symbols.sh` (OST-062; the four maths symbols of O2-145).

No compiler, NDK or real library: a made-up file with the right first bytes and a
stand-in `nm` that prints a given symbol list. Both formats go through the script itself.
"""
import os
import re
import stat
import subprocess
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SCRIPT = ROOT / "tool" / "check_undefined_symbols.sh"
MATHS = ("cos", "exp2", "log", "sin")
MAGIC = {"elf": bytes.fromhex("7f454c46"), "macho": bytes.fromhex("cffaedfe")}


def run_check(fmt, symbols):
    """Runs the script on a made-up binary that imports exactly [symbols]."""
    with tempfile.TemporaryDirectory() as tmp:
        folder = Path(tmp)
        binary = folder / "library"
        binary.write_bytes(MAGIC[fmt] + bytes(12))
        # Mach-O names carry one leading underscore, which the script takes off.
        prefix = "_" if fmt == "macho" else ""
        listing = folder / "symbols.txt"
        listing.write_text("".join(f"{prefix}{s}\n" for s in symbols))
        nm = folder / "nm"
        nm.write_text(f'#!/bin/sh\ncat "{listing}"\n')
        nm.chmod(nm.stat().st_mode | stat.S_IXUSR)
        env = dict(os.environ, LLVM_NM=str(nm), PATH=f"{folder}{os.pathsep}{os.environ['PATH']}")
        return subprocess.run(["bash", str(SCRIPT), str(binary)], env=env,
                              capture_output=True, text=True)


def allowed(name):
    text = SCRIPT.read_text(encoding="utf-8")
    return re.search(rf"^{name}='\n(.*?)^'", text, re.M | re.S).group(1).split()


class UndefinedSymbolsTest(unittest.TestCase):
    def test_the_four_maths_symbols_pass_on_both_platforms(self):
        for fmt in MAGIC:
            with self.subTest(fmt):
                result = run_check(fmt, ["malloc", *MATHS])
                self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
                self.assertIn("PASS", result.stdout)

    def test_neighbouring_maths_symbols_stay_unlisted(self):
        # Exact names only: `log` must not let `log2` through, nor `sin` `sinf`.
        for fmt in MAGIC:
            for symbol in ("log2", "log10", "exp", "sinf", "cosf", "tan"):
                with self.subTest(f"{fmt} {symbol}"):
                    result = run_check(fmt, ["malloc", symbol])
                    self.assertEqual(result.returncode, 1)
                    self.assertRegex(result.stdout, rf"(?m)^FAIL beyaz liste dışı: {symbol}\b")

    def test_a_network_symbol_is_refused_next_to_them(self):
        for fmt in MAGIC:
            with self.subTest(fmt):
                result = run_check(fmt, [*MATHS, "connect"])
                self.assertEqual(result.returncode, 1)
                self.assertRegex(result.stdout, r"(?m)^FAIL yasak \(ağ/soket\) sembol: connect\b")

    def test_an_empty_symbol_list_is_a_tool_error(self):
        for fmt in MAGIC:
            with self.subTest(fmt):
                self.assertEqual(run_check(fmt, []).returncode, 2)

    def test_the_lists_hold_each_name_once(self):
        for name in ("ALLOWED_ELF", "ALLOWED_MACHO"):
            symbols = allowed(name)
            self.assertEqual(len(symbols), len(set(symbols)), name)
            self.assertLessEqual(set(MATHS), set(symbols), name)


if __name__ == "__main__":
    unittest.main()
