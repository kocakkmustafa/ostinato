#!/usr/bin/env python3
"""verify_merged_manifest_no_camera.py öz-testi (OST-057).

Birleşik release manifestinin TÜM izin ve özellik kümesi beyaz listeyle
birebir eşleşmeli: yeni izin KIRMIZI, kaldırılan izin KIRMIZI, kamera
izni/zorunlu kamera özelliği KIRMIZI. Örnek XML, gerçek birleşik release
manifestinin izin/özellik bölümünün yapısını taşır (yerel yol yok).
"""
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import verify_merged_manifest_no_camera as v  # noqa: E402

PKG = "com.yulalab.ostinato"

PERMS = [
    "android.permission.INTERNET",
    "android.permission.RECORD_AUDIO",
    "android.permission.CAMERA",
    "android.permission.ACCESS_NETWORK_STATE",
    "android.permission.WAKE_LOCK",
    "com.android.vending.BILLING",
    f"{PKG}.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION",
]
FEATURES = [
    ("android.hardware.camera.any", "false"),
    ("android.hardware.camera", "false"),
]


def manifest(perms=None, features=None, pkg=PKG, extra="") -> str:
    perms = PERMS if perms is None else perms
    features = FEATURES if features is None else features
    body = "".join(
        f'<uses-permission android:name="{p}" />\n' for p in perms)
    body += "".join(
        f'<uses-feature android:name="{n}" android:required="{r}" />\n'
        for n, r in features)
    return (f'<manifest xmlns:android="http://schemas.android.com/apk/res/'
            f'android" package="{pkg}">\n{body}{extra}</manifest>')


class AllowList(unittest.TestCase):
    def test_current_merged_set_is_clean(self):
        self.assertEqual(v.manifest_violations(manifest()), [])

    def test_statistics_service_is_red(self):
        name = v.FORBIDDEN_SERVICES[0]
        out = v.manifest_violations(
            manifest(extra=f'<service android:name="{name}" />'))
        self.assertEqual(out, [f"servis birleşik manifestte olmamalı: {name}"])

    def test_new_permission_is_red(self):
        out = v.manifest_violations(
            manifest(perms=PERMS + ["android.permission.ACCESS_FINE_LOCATION"]))
        self.assertTrue(any("ACCESS_FINE_LOCATION" in b for b in out), out)

    def test_removed_permission_is_red(self):
        out = v.manifest_violations(
            manifest(perms=[p for p in PERMS if "WAKE_LOCK" not in p]))
        self.assertTrue(any("WAKE_LOCK" in b for b in out), out)

    def test_missing_record_audio_is_red(self):
        out = v.manifest_violations(
            manifest(perms=[p for p in PERMS if "RECORD_AUDIO" not in p]))
        self.assertTrue(any("RECORD_AUDIO" in b for b in out), out)

    def test_missing_camera_permission_is_red(self):
        out = v.manifest_violations(
            manifest(perms=[p for p in PERMS if "CAMERA" not in p]))
        self.assertTrue(any("CAMERA" in b for b in out), out)

    def test_storage_permission_is_red(self):
        out = v.manifest_violations(manifest(
            perms=PERMS + ["android.permission.WRITE_EXTERNAL_STORAGE"]))
        self.assertTrue(any("WRITE_EXTERNAL" in b for b in out), out)

    def test_required_camera_feature_is_red(self):
        out = v.manifest_violations(manifest(features=[
            ("android.hardware.camera.any", "false"),
            ("android.hardware.camera", "true"),
        ]))
        self.assertTrue(any("android.hardware.camera" in b for b in out), out)

    def test_unknown_feature_is_red(self):
        out = v.manifest_violations(manifest(
            features=FEATURES + [("android.hardware.location.gps", "false")]))
        self.assertTrue(any("location.gps" in b for b in out), out)

    def test_other_package_receiver_permission_is_red(self):
        out = v.manifest_violations(manifest(perms=[
            p.replace(PKG, "com.example.other") for p in PERMS]))
        self.assertTrue(out, out)

    def test_comments_do_not_count(self):
        xml = manifest(extra='<!-- <uses-permission android:name='
                       '"android.permission.READ_CONTACTS" /> -->')
        self.assertEqual(v.manifest_violations(xml), [])


if __name__ == "__main__":
    unittest.main()
