#!/usr/bin/env python3
"""Ölü kod kapısı (OST-123 · DEN-KT-28 · K2) — KIRMIZI iskele: henüz hiçbir şeyi yakalamaz."""
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
EXEMPT = ROOT / "tools" / "dead_code_exempt.v1.json"


def check(root, exempt_path):
    return [], {"erisilebilir": 0, "muafsiz": [], "muaf_2x": 0, "muaf_silinecek": 0}


def main(argv=None):
    return 0


if __name__ == "__main__":
    sys.exit(main())
