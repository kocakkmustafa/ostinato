#!/usr/bin/env python3
"""Boyut ölçüm çıkarıcısı (OST-127). Yalnız stdlib, AĞSIZ, ek derleme YOK.

RED STUB: gerçek çıkarıcı sonraki işlemde yazılır; sözleşme testleri
(tools/test_measure_bundle_sizes.py) önce kırmızıdır.
"""
import sys


class Unreadable(Exception):
    pass


def measure_aab(path):
    return {"schema": 1, "platform": "android", "rows": {}}


def measure_ios_app(path):
    return {"schema": 1, "platform": "ios", "rows": {}}


def main(argv=None):
    return 0


if __name__ == "__main__":
    sys.exit(main())
