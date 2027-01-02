#!/usr/bin/env python3
"""Birleşik (merged) Android manifestinin izin ve özellik kümesini tam
beyaz listeyle karşılaştırır. O2-078: CAMERA beklenen izindir (yedi gitar
dersinin isteğe bağlı kamera bölümü); kamera özelliği zorunlu OLAMAZ. Dosya
adı eski hâliyle kalır (CI adımı onu çağırır).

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
    "android.permission.CAMERA",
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
# O2-162: Bluetooth klavyenin izinleri ve özellikleri. Yalnız
# `ostinatoMidiBluetoothAvailable` açıkken beklenir (android/app/build.gradle.kts
# aynı satırı okur); kapalıyken herhangi biri KIRMIZI. Konum ve BLUETOOTH_SCAN
# hiçbir durumda yoktur. Değer: beklenen `android:maxSdkVersion`.
KEYBOARD_PERMISSIONS = {
    "android.permission.BLUETOOTH": "30",
    "android.permission.BLUETOOTH_CONNECT": None,
}
KEYBOARD_FEATURES = {
    "android.hardware.bluetooth": "false",
    "android.hardware.bluetooth_le": "false",
    "android.software.companion_device_setup": "false",
}
POLICY = Path(__file__).resolve().parents[1] / "lib/app/ostinato_release_policy.dart"
# O2-078: Google'ın kamera kütüphanesi ve Play Billing kullanım istatistiğini
# yalnız bu servis kaydı üzerinden saklar ve gönderir; kayıt geri gelirse KIRMIZI.
FORBIDDEN_SERVICES = (
    "com.google.android.datatransport.runtime.backends.TransportBackendDiscovery",
)


def _attr(el: str, name: str):
    m = re.search(rf'{name}="([^"]*)"', el)
    return m.group(1) if m else None


def bluetooth_open(policy: str) -> bool:
    """Bluetooth klavye anahtarı açık mı; satır okunamazsa hata (sessiz geçmez)."""
    found = re.findall(
        r"(?m)^const bool ostinatoMidiBluetoothAvailable = (true|false);", policy)
    if len(found) != 1:
        raise ValueError(f"ostinatoMidiBluetoothAvailable satırı {len(found)} kez bulundu")
    return found[0] == "true"


def manifest_violations(xml: str, bluetooth: bool = False) -> list:
    """Birleşik manifest metninin beyaz listeye uymayan her şeyini döndürür;
    boş liste = uyuyor. bluetooth: Bluetooth klavye bu sürümde açık."""
    xml = re.sub(r"<!--.*?-->", "", xml, flags=re.S)
    m = re.search(r'<manifest\b[^>]*?\bpackage="([^"]*)"', xml, re.S)
    pkg = m.group(1) if m else None
    allowed = set(ALLOWED_PERMISSIONS)
    allowed_features = dict(ALLOWED_FEATURES)
    if bluetooth:
        allowed |= set(KEYBOARD_PERMISSIONS)
        allowed_features |= KEYBOARD_FEATURES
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
            elif _attr(el, "android:maxSdkVersion") != KEYBOARD_PERMISSIONS.get(
                    name, _attr(el, "android:maxSdkVersion")):
                bad.append(f"izin sınırı beklenen değil: {flat}")
        else:
            if name is None:
                bad.append(f"adsız uses-feature: {flat}")
                continue
            features[name] = _attr(el, "android:required")
            if name not in allowed_features:
                bad.append(f"özellik beyaz listede değil: {name}")
            elif features[name] != allowed_features[name]:
                bad.append(f"özellik zorunlu olmamalı: {flat}")
    for name in FORBIDDEN_SERVICES:
        if f'"{name}"' in xml:
            bad.append(f"servis birleşik manifestte olmamalı: {name}")
    for name in sorted(allowed - perms):
        bad.append(f"beklenen izin yok: {name}")
    for name in sorted(set(allowed_features) - set(features)):
        bad.append(f"beklenen özellik yok: {name}")
    return bad


def main() -> int:
    path = Path(sys.argv[1] if len(sys.argv) > 1 else DEFAULT)
    if not path.exists():
        print(f"❌ birleşik manifest yok: {path} — önce gradle görevini koş")
        return 2
    bluetooth = bluetooth_open(POLICY.read_text(encoding="utf-8"))
    bad = manifest_violations(path.read_text(encoding="utf-8"), bluetooth)
    if bad:
        print(f"❌ {path}")
        for b in bad:
            print("  -", b)
        return 1
    print(f"✅ {path}: izinler beyaz listeyle birebir, zorunlu "
          f"kamera özelliği yok (Bluetooth klavye {'açık' if bluetooth else 'kapalı'})")
    return 0


if __name__ == "__main__":
    sys.exit(main())
