#!/usr/bin/env python3
"""Lisans denetimi (OST-076) — İSKELET: her girdiyi kabul eder (KIRMIZI adım).

Sonraki commit gerçek sınıflandırıcıyı ve politikayı yazar; bu iskelet yalnız
`tools/test_check_licenses.py`nin KIRMIZI olduğunu kanıtlamak içindir.
"""
import sys


def classify(text):
    return {"MIT"}


def violations(components, policy):
    return []


def stale(sbom, root):
    return []


def main(argv):
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
