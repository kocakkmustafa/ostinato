#!/usr/bin/env python3
"""Birleşik (merged) Android manifestinde CAMERA izni ve zorunlu kamera
özelliği olmadığını doğrular. Kaynak manifestin `tools:node="remove"`
direktifi eklentilerin geri getirmesini engeller; bu betik BİRLEŞİK sonucu
okur.

Kullanım (önce manifesti üret):
  (cd android && ./gradlew :app:processReleaseMainManifest)
  python3 tools/verify_merged_manifest_no_camera.py [manifest-yolu]
Varsayılan yol: release varyantı. Yol yoksa hata verir (sessiz geçmez).
"""
import re
import sys
from pathlib import Path

DEFAULT = ("build/app/intermediates/merged_manifest/release/"
           "processReleaseMainManifest/AndroidManifest.xml")


# OST-057: TAM beyaz liste. Birleşik release manifestindeki `uses-permission`
# ve `uses-feature` kümesi BUNLARLA BİREBİR eşleşmeli: yeni (eklentiden gelen)
# izin KIRMIZI, kaybolan izin KIRMIZI. Yeni izin eklemek bilinçli commit ister;
# kapıyı gevşetmek için başka yol yok (ortam bayrağı/muafiyet yok).
# Küme gerçek birleşik release manifestinden okundu (processReleaseMainManifest).
ALLOWED_PERMISSIONS = frozenset({
    "android.permission.INTERNET",
    "android.permission.RECORD_AUDIO",
    "android.permission.ACCESS_NETWORK_STATE",
    "android.permission.WAKE_LOCK",
    "com.android.vending.BILLING",
})
# Uygulama kimliğine bağlı izin (androidx.core): `<paket>.<sonek>`.
PACKAGE_PERMISSION_SUFFIXES = ("DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION",)
# Özellik adı → `android:required` değeri (kamera zorunlu OLAMAZ).
ALLOWED_FEATURES = {
    "android.hardware.camera.any": "false",
    "android.hardware.camera": "false",
}


def _attr(el: str, name: str):
    m = re.search(rf'{name}="([^"]*)"', el)
    return m.group(1) if m else None


def manifest_violations(xml: str) -> list:
    """Birleşik manifest metninin beyaz listeye uymayan her şeyini döndürür;
    boş liste = uyuyor."""
    xml = re.sub(r"<!--.*?-->", "", xml, flags=re.S)
    m = re.search(r'<manifest\b[^>]*?\bpackage="([^"]*)"', xml, re.S)
    pkg = m.group(1) if m else None
    allowed = set(ALLOWED_PERMISSIONS)
    if pkg:
        allowed |= {f"{pkg}.{s}" for s in PACKAGE_PERMISSION_SUFFIXES}
    bad = []
    perms = set()
    features = {}
    for el in re.findall(r"<uses-(?:permission|feature)\b[^>]*>", xml, re.S):
        name = _attr(el, "android:name")
        flat = " ".join(el.split())
        if el.startswith("<uses-permission"):
            if name is None:
                bad.append(f"adsız uses-permission: {flat}")
                continue
            perms.add(name)
            if name not in allowed:
                bad.append(f"izin beyaz listede değil: {name}")
        else:
            if name is None:
                bad.append(f"adsız uses-feature: {flat}")
                continue
            features[name] = _attr(el, "android:required")
            if name not in ALLOWED_FEATURES:
                bad.append(f"özellik beyaz listede değil: {name}")
            elif features[name] != ALLOWED_FEATURES[name]:
                bad.append(f"özellik zorunlu olmamalı: {flat}")
    for name in sorted(allowed - perms):
        bad.append(f"beklenen izin yok: {name}")
    for name in sorted(set(ALLOWED_FEATURES) - set(features)):
        bad.append(f"beklenen özellik yok: {name}")
    return bad


def main() -> int:
    path = Path(sys.argv[1] if len(sys.argv) > 1 else DEFAULT)
    if not path.exists():
        print(f"❌ birleşik manifest yok: {path} — önce gradle görevini koş")
        return 2
    bad = manifest_violations(path.read_text(encoding="utf-8"))
    if bad:
        print(f"❌ {path}")
        for b in bad:
            print("  -", b)
        return 1
    print(f"✅ {path}: CAMERA yok, zorunlu kamera özelliği yok, "
          f"RECORD_AUDIO var")
    return 0


if __name__ == "__main__":
    sys.exit(main())
