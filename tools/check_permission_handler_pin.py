#!/usr/bin/env python3
"""İzin eklentisi sürüm kapısı (OST-223). Yalnız stdlib, AĞSIZ, salt-okur.

Neden: permission_handler_android 14.1.0, Android'de `Permission.status`'un hiç
`permanentlyDenied` dönmemesini sağlar (yalnız `request()` sonucu döner); Android'de
"Her seferinde sor" seçiminden sonra kullanıcının ayarlara hapsolmasını (#1206) önler.
Mikrofon izni gizlilik-kritik yoldur: sürüm sessizce geriye düşmemeli ya da
kayarak 13.0.2 dışına çıkmamalıdır.

Kurallar:
  1. pubspec.yaml `permission_handler:` kısıtı TAM sabit `13.0.2` (şapka/aralık yok).
  2. pubspec.lock `permission_handler` sürümü 13.0.2.
  3. pubspec.lock `permission_handler_android` >= 14.1.0 (Android davranış düzeltmesi).
  4. pubspec.lock `permission_handler_apple` >= 9.5.0 (13.0.2'nin istediği taban).

Çıkış: 0 temiz · 1 ihlal · 2 okunamadı (yeşil SAYILMAZ).
"""
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PINNED = "13.0.2"
MIN_ANDROID = (14, 1, 0)
MIN_APPLE = (9, 5, 0)
_YAML_RE = re.compile(r"^\s{2}permission_handler:\s*(\S+)\s*(?:#.*)?$", re.M)


class Unreadable(Exception):
    pass


def _tuple(version):
    m = re.match(r"^(\d+)\.(\d+)\.(\d+)", version)
    if not m:
        raise Unreadable(f"sürüm okunamadı: {version!r}")
    return tuple(int(x) for x in m.groups())


def lock_version(lock_text, package):
    """pubspec.lock metninden `package` sürümü. Bulunamazsa Unreadable."""
    m = re.search(
        rf"^  {re.escape(package)}:\n(?:    .*\n)*?    version: \"?([^\"\n]+)\"?\n",
        lock_text,
        re.M,
    )
    if not m:
        raise Unreadable(f"pubspec.lock: {package} sürümü okunamadı")
    return m.group(1)


def violations(pubspec_text, lock_text):
    out = []
    m = _YAML_RE.search(pubspec_text)
    if not m:
        raise Unreadable("pubspec.yaml: `permission_handler:` satırı okunamadı")
    if m.group(1).strip("'\"") != PINNED:
        out.append(
            f"pubspec.yaml permission_handler kısıtı {m.group(1)!r}; TAM sabit {PINNED!r} olmalı"
        )
    ph = lock_version(lock_text, "permission_handler")
    if ph != PINNED:
        out.append(f"pubspec.lock permission_handler {ph}; {PINNED} olmalı")
    android = lock_version(lock_text, "permission_handler_android")
    if _tuple(android) < MIN_ANDROID:
        out.append(
            f"pubspec.lock permission_handler_android {android}; en az "
            f"{'.'.join(map(str, MIN_ANDROID))} olmalı (status artık permanentlyDenied vermez)"
        )
    apple = lock_version(lock_text, "permission_handler_apple")
    if _tuple(apple) < MIN_APPLE:
        out.append(
            f"pubspec.lock permission_handler_apple {apple}; en az "
            f"{'.'.join(map(str, MIN_APPLE))} olmalı"
        )
    return out


def main(argv=None):
    root = Path((argv or sys.argv[1:] or [ROOT])[0])
    try:
        pub = (root / "pubspec.yaml").read_text(encoding="utf-8")
        lock = (root / "pubspec.lock").read_text(encoding="utf-8")
        found = violations(pub, lock)
    except (OSError, Unreadable) as e:
        print(f"UNREADABLE_PERMISSION_HANDLER_PIN: {e}")
        return 2
    if found:
        for line in found:
            print(f"FAIL_PERMISSION_HANDLER_PIN: {line}")
        return 1
    print(f"PASS_PERMISSION_HANDLER_PIN: permission_handler {PINNED} (tam sabit)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
