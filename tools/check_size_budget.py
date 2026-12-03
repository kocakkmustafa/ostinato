#!/usr/bin/env python3
"""Boyut bütçesi kapısı (OST-127, H-36 + ek 1). Yalnız stdlib, AĞSIZ.

RED STUB: hiçbir şeyi reddetmeyen taslak; sözleşme testleri (tools/test_check_size_budget.py)
önce kırmızıdır, gerçek denetleyici sonraki işlemde yazılır.
"""
import sys


class Unreadable(Exception):
    pass


def rule_ceiling(row):
    return 0


def validate_baseline(baseline):
    return []


def compare_to_base(base_baseline, baseline):
    return []


def evaluate(baseline, measurement):
    return [], []


def main(argv=None):
    return 0


if __name__ == "__main__":
    sys.exit(main())
