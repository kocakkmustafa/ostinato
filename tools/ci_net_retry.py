#!/usr/bin/env python3
"""OST-267 — CI'da paket sunucusu (429/5xx/zaman aşımı) için sınırlı yeniden deneme sarmalayıcısı.

TASLAK (KIRMIZI aşama): yalnız API iskeleti. Komutu BİR kez koşturur, sınıflandırma ve yeniden deneme YOK.
"""
import subprocess
import sys
import time

MAX_RETRIES = 2
DELAYS = (20, 60)


def classify(text):
    """(yeniden_denenebilir_mi, neden) — taslak: hiçbir şey yeniden denenmez."""
    return False, ""


def run(cmd, retries=MAX_RETRIES, delays=DELAYS, sleep=time.sleep, out=None, timeout=None):
    out = out if out is not None else sys.stdout
    try:
        proc = subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, errors="replace")
    except OSError as e:
        out.write(f"ci_net_retry: komut başlatılamadı: {e}\n")
        return 127
    out.write(proc.stdout)
    return proc.returncode


def main(argv=None):
    argv = list(sys.argv[1:] if argv is None else argv)
    if "--" not in argv or not argv[argv.index("--") + 1:]:
        print("kullanım: ci_net_retry.py [--retries N] -- <komut…>", file=sys.stderr)
        return 2
    return run(argv[argv.index("--") + 1:])


if __name__ == "__main__":
    raise SystemExit(main())
