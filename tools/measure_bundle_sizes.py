#!/usr/bin/env python3
"""Boyut ölçüm çıkarıcısı (OST-127). Yalnız stdlib, AĞSIZ, ek derleme YOK.

CI'da zaten üretilen artefaktları okur ve tools/check_size_budget.py'nin beklediği ölçüm
JSON'unu yazar:
  android <app-release.aab> : sıkışık bayt = zip `compress_size` (unzip -v ile aynı sayı)
  ios <Runner.app>          : görünür bayt = `find -type f` ile aynı (düz dosyalar, bağlar yok)

Kullanım:
  python3 tools/measure_bundle_sizes.py android <aab> --out <ölçüm.json>
  python3 tools/measure_bundle_sizes.py ios <Runner.app> --out <ölçüm.json>
Çıkış: 0 yazıldı · 2 girdi okunamadı (çıktı dosyası yazılmaz; çıktıda yol yok).
"""
import argparse
import json
import os
import sys
import zipfile

SCHEMA = 1
ARM64 = "base/lib/arm64-v8a/"
L10N_DIR = "base/assets/flutter_assets/assets/l10n/"
MODEL = "base/assets/flutter_assets/assets/models/pose_landmarker_full.v1.task"
IOS_NATIVE_FRAMEWORK = os.path.join("Frameworks", "ostinato_native.framework")


class Unreadable(Exception):
    """Girdi yok/bozuk/eksik: ölçüm üretilmez (çıkış 2)."""


def _compressed(zf, entry):
    try:
        return zf.getinfo(entry).compress_size
    except KeyError:
        raise Unreadable(f"AAB içinde beklenen girdi yok: {entry}")


def measure_aab(path):
    """AAB → ölçüm (android.* satırları). Eksik girdi → Unreadable."""
    try:
        total = os.path.getsize(path)
        zf = zipfile.ZipFile(path)
    except (OSError, zipfile.BadZipFile):
        raise Unreadable("AAB okunamadı (yok ya da geçerli zip değil)")
    with zf:
        l10n = [i.compress_size for i in zf.infolist()
                if i.filename.startswith(L10N_DIR) and i.filename.endswith(".json")]
        if not l10n:
            raise Unreadable("AAB içinde l10n kataloğu yok")
        rows = {
            "android.aab_total": total,
            "android.libapp_arm64": _compressed(zf, ARM64 + "libapp.so"),
            "android.libflutter_arm64": _compressed(zf, ARM64 + "libflutter.so"),
            "android.libostinato_native_arm64": _compressed(zf, ARM64 + "libostinato_native.so"),
            "android.l10n_total": sum(l10n),
            "android.pose_camera_stack": (
                _compressed(zf, ARM64 + "libmediapipe_tasks_vision_jni.so")
                + _compressed(zf, MODEL)),
        }
    return {"schema": SCHEMA, "platform": "android", "rows": rows}


def _walk_error(error):
    raise Unreadable("Runner.app içinde okunamayan dizin var (ölçüm eksik olurdu)")


def _regular_file_bytes(root):
    total = 0
    for directory, _, files in os.walk(root, onerror=_walk_error):
        for name in files:
            full = os.path.join(directory, name)
            if os.path.islink(full):
                continue
            total += os.lstat(full).st_size
    return total


def measure_ios_app(path):
    """Runner.app → ölçüm (ios.* satırları). Eksik dizin → Unreadable."""
    if not os.path.isdir(path):
        raise Unreadable("Runner.app dizini yok")
    framework = os.path.join(path, IOS_NATIVE_FRAMEWORK)
    if not os.path.isdir(framework):
        raise Unreadable("Runner.app içinde ostinato_native.framework yok")
    rows = {
        "ios.runner_app_total": _regular_file_bytes(path),
        "ios.ostinato_native_framework": _regular_file_bytes(framework),
    }
    return {"schema": SCHEMA, "platform": "ios", "rows": rows}


def main(argv=None):
    parser = argparse.ArgumentParser(description="Boyut ölçüm çıkarıcısı (OST-127)")
    parser.add_argument("platform", choices=("android", "ios"))
    parser.add_argument("source")
    parser.add_argument("--out", required=True)
    args = parser.parse_args(argv)
    try:
        measurement = (measure_aab(args.source) if args.platform == "android"
                       else measure_ios_app(args.source))
    except Unreadable as error:
        print(f"OKUNAMADI: {error} (ölçüm yazılmadı)", file=sys.stderr)
        return 2
    with open(args.out, "w", encoding="utf-8") as handle:
        json.dump(measurement, handle, sort_keys=True, indent=2)
        handle.write("\n")
    print(f"ÖLÇÜM YAZILDI: {args.platform}, {len(measurement['rows'])} satır")
    return 0


if __name__ == "__main__":
    sys.exit(main())
