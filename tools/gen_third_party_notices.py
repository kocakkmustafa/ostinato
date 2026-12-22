#!/usr/bin/env python3
"""Üçüncü taraf bildirimleri üreticisi (OST-076). SBOM -> NOTICE (üretilen blok) + uygulama içi Dart kaydı.

Kullanım:
  python3 tools/gen_third_party_notices.py            # NOTICE bloğunu ve third_party_notices.g.dart'ı yazar
  python3 tools/gen_third_party_notices.py --check    # yazmaz; bayatsa 1 ile çıkar (CI)

Kaynak YALNIZ depoya işlenmiş dosyalardır (sbom/ostinato.cdx.json, tools/license_policy.v1.json,
tools/notice_texts/* [MediaPipe içindekiler: inside-mediapipe/parts.json], rust/third_party_licenses.json [Rust crate metinleri]): CI'da pub/pod/Gradle önbelleği gerekmez. NOTICE'in elle yazılan kısmı bu betiğe
dokunmaz; yalnız BEGIN/END işaretçileri arası üretilir. pub paketlerinin tam metinlerini Flutter kendi
LicenseRegistry'sine (NOTICES.Z) koyar; burada yalnız yerel (Maven/Pod) bileşen metinleri üretilir.
Hukuki görüş değildir: 'listelendi ve metni uygulamadadır' bir ölçümdür.
"""
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
BEGIN = "<!-- BEGIN GENERATED THIRD-PARTY (tools/gen_third_party_notices.py) -->"
END = "<!-- END GENERATED THIRD-PARTY -->"
DART_OUT = ROOT / "lib" / "app" / "licenses" / "third_party_notices.g.dart"
FIRST_PARTY_REF = "LicenseRef-YulaLab-AllRightsReserved"
ECOS = ("pub", "cocoapods", "maven", "cargo", "font")
PARTS_DIR = ROOT / "tools" / "notice_texts" / "inside-mediapipe"
MEDIAPIPE = {"ios": ("cocoapods", "MediaPipeTasksVision"), "android": ("maven", "tasks-vision")}

# Lisans sayfası metni İngilizcedir (lisans metinleri gibi); yüzey dürüstlüğü kapısı 'en' bekler.
GOOGLE_TERMS_TEXT = (
    "These components are distributed under Google's own SDK terms (Android Software Development Kit "
    "License, or Google Play Core Software Development Kit Terms of Service). Google publishes those "
    "terms and distributes the binaries; this app does not modify them. Terms: "
    "https://developer.android.com/studio/terms and https://developer.android.com/guide/playcore/license"
)


def _prop(c, key):
    for p in c.get("properties", []):
        if p["name"] == f"ostinato:{key}":
            return p["value"]
    return ""


def _ids(c):
    return sorted((x["license"].get("id") or x["license"].get("name", "")) for x in c.get("licenses", []))


def bundled(sbom, policy):
    """İkiliye giren (scope=required) üçüncü taraf bileşenler; çift lisansta gerekçeli seçim uygulanır."""
    denied = ("GPL-", "AGPL-", "LGPL-", "SSPL-")
    exceptions = {(e["package"], e["version"]) for e in policy.get("exceptions", [])}
    out = []
    for c in sbom.get("components", []):
        eco = _prop(c, "ecosystem")
        if eco not in ECOS or c.get("scope") != "required":
            continue
        ids = _ids(c)
        if (c["name"], c["version"]) in exceptions:
            ids = [i for i in ids if not i.startswith(denied)]
        ids = [i for i in ids if i != FIRST_PARTY_REF]
        if not ids:
            continue
        name = f"{c['group']}:{c['name']}" if c.get("group") else c["name"]
        out.append({"name": name, "version": c["version"], "eco": eco, "ids": ids})
    return sorted(out, key=lambda i: (i["name"], i["version"], i["eco"]))


def render_block(items):
    groups = {}
    for i in items:
        for lid in i["ids"]:
            groups.setdefault(lid, []).append(f"{i['name']} {i['version']} ({i['eco']})")
    lines = []
    for lid in sorted(groups):
        lines += [f"## {lid}", ""] + [f"- {x}" for x in sorted(groups[lid])] + [""]
    return "\n".join(lines).rstrip("\n") + "\n"


def native_groups(items, texts):
    """Uygulama içi sayfa için Flutter kaydının karşılamadığı yerel (Maven/Pod) bileşenler."""
    native = [i for i in items if i["eco"] in ("maven", "cocoapods")]
    label = lambda i: f"{i['name']} {i['version']}"  # noqa: E731
    apache = sorted(label(i) for i in native if "Apache-2.0" in i["ids"])
    proto = sorted(label(i) for i in native if i["eco"] == "maven" and "protobuf" in i["name"]
                   and "BSD-3-Clause" in i["ids"])
    google = sorted(label(i) for i in native if any(x.startswith("LicenseRef-") for x in i["ids"]))
    mit = sorted(label(i) for i in native if i["eco"] == "maven" and "MIT" in i["ids"])
    groups = []
    if mit:
        groups.append({"key": "MIT", "packages": mit, "text": texts["MIT"]})
    if apache:
        groups.append({"key": "Apache-2.0", "packages": apache, "text": texts["Apache-2.0"]})
    if proto:
        groups.append({"key": "protobuf", "packages": proto, "text": texts["protobuf"]})
    if google:
        groups.append({"key": "google-terms", "packages": google, "text": GOOGLE_TERMS_TEXT})
    return groups


def rust_notice_groups(about, items):
    """Uygulama içi sayfa için Rust crate'leri (OST-152): Flutter kaydı Cargo'yu karşılamaz. Metinler
    rust/third_party_licenses.json'daki cargo-about çıktısından (crate'in kendi telif satırıyla); aynı metin tek
    grupta birleşir. İkiliye giren (SBOM'da `required`) her crate'in METNİ olmalı: eksik ya da boş metin HATA."""
    cargo = {(i["name"], i["version"]) for i in items if i["eco"] == "cargo"}
    groups, seen = {}, set()
    for lic in about.get("licenses", []):
        # \r\n → \n: read_text satır sonlarını çevirir; aksi hâlde yazılan dosya --check'te hep "bayat" olurdu.
        text = (lic.get("text") or "").replace("\r\n", "\n").replace("\r", "\n")
        for u in lic.get("used_by", []):
            key = (u["crate"]["name"], u["crate"]["version"])
            if key not in cargo:
                continue
            if not text.strip():
                raise ValueError(f"cargo-about lisans metni boş: {key[0]} {key[1]}")
            groups.setdefault((lic["id"], text), set()).add(f"{key[0]} {key[1]}")
            seen.add(key)
    missing = sorted(cargo - seen)
    if missing:
        raise ValueError("cargo-about çıktısında lisans metni yok: " + ", ".join(f"{n} {v}" for n, v in missing))
    out, counter = [], {}
    for (lid, text), pk in sorted(groups.items()):
        counter[lid] = counter.get(lid, 0) + 1
        out.append({"key": f"cargo-{lid}-{counter[lid]}", "packages": sorted(pk), "text": text})
    return out


def mediapipe_parts(doc, items):
    """MediaPipe'ın hazır ikililerine derlenmiş üçüncü taraf parçalar (O2-114).
    SBOM bunları göremez; liste ikililerden okundu ve okunan sürüme bağlıdır."""
    for platform, (eco, name) in MEDIAPIPE.items():
        found = sorted({i["version"] for i in items
                        if i["eco"] == eco and i["name"].split(":")[-1] == name})
        if found != [doc["measured"][platform]]:
            raise ValueError(
                f"MediaPipe {platform} sürümü {', '.join(found) or 'yok'}; içindekiler listesi "
                f"{doc['measured'][platform]} için okundu — kütüphaneyi yeniden oku, "
                f"tools/notice_texts/inside-mediapipe/parts.json'u güncelle")
    return sorted(doc["parts"], key=lambda p: p["name"].lower())


def render_inside(parts, measured):
    """NOTICE'in üretilen bloğundaki MediaPipe içindekiler listesi."""
    lines = [f"## MediaPipe ikililerinin içinde (iOS {measured['ios']} ve Android "
             f"{measured['android']} dosyalarından okundu; eksiksiz olduğu kanıtlanamaz)", ""]
    lines += [f"- {p['name']} · {p['license']} · {', '.join(p['platforms'])} · {p['source']}"
              for p in parts]
    return "\n".join(lines) + "\n"


def inside_groups(groups, parts, read_text):
    """Uygulama içi sayfa: ortak metinli parça mevcut gruba eklenir ('@' ile
    işaretli); kendi telif satırı olan her parça kendi metniyle ayrı grup olur."""
    by_key = {g["key"]: dict(g, packages=list(g["packages"])) for g in groups}
    own = []
    for p in parts:
        label = f"{p['name']} (inside MediaPipe)"
        if p["text"].startswith("@"):
            key = p["text"][1:]
            if key not in by_key:
                raise ValueError(f"ortak metin grubu yok: {p['text']} ({p['name']})")
            by_key[key]["packages"].append(label)
            continue
        text = read_text(p["text"])
        if not text.strip():
            raise ValueError(f"lisans metni boş: {p['text']}")
        own.append({"key": f"mediapipe-{p['text']}", "packages": [label], "text": text})
    return [by_key[g["key"]] for g in groups] + own


def render_dart(groups):
    for g in groups:
        if "'''" in g["text"]:
            raise ValueError(f"metin ''' içeriyor: {g['key']}")
    out = [
        "// GENERATED by tools/gen_third_party_notices.py — elle düzenlenmez (--check bayatlığı yakalar).",
        "// Kaynak: sbom/ostinato.cdx.json + tools/notice_texts/* + rust/third_party_licenses.json. © 2026 Yula Lab. Tüm hakları saklıdır.",
        "",
        "class ThirdPartyNotice {",
        "  const ThirdPartyNotice({required this.packages, required this.text});",
        "  final List<String> packages;",
        "  final String text;",
        "}",
        "",
        "const List<ThirdPartyNotice> kThirdPartyNotices = <ThirdPartyNotice>[",
    ]
    for g in groups:
        pk = ", ".join("'" + p.replace("'", "\\'").replace("$", "\\$") + "'" for p in g["packages"])
        out += ["  ThirdPartyNotice(", f"    packages: <String>[{pk}],", "    text: r'''" + g["text"].rstrip("\n") + "''',", "  ),"]
    out.append("];")
    return "\n".join(out) + "\n"


def replace_block(body, generated):
    pat = re.compile(re.escape(BEGIN) + r".*?" + re.escape(END), re.S)
    if not pat.search(body):
        raise ValueError("NOTICE'te BEGIN/END işaretçileri yok")
    return pat.sub(lambda _m: BEGIN + "\n\n" + generated.rstrip("\n") + "\n\n" + END, body, count=1)


def main(argv):
    check = "--check" in argv
    sbom = json.loads((ROOT / "sbom" / "ostinato.cdx.json").read_text(encoding="utf-8"))
    policy = json.loads((ROOT / "tools" / "license_policy.v1.json").read_text(encoding="utf-8"))
    texts = {"Apache-2.0": (ROOT / "tools" / "notice_texts" / "Apache-2.0.txt").read_text(encoding="utf-8"),
             "protobuf": (ROOT / "tools" / "notice_texts" / "BSD-3-Clause-protobuf.txt").read_text(encoding="utf-8"),
             "MIT": (ROOT / "tools" / "notice_texts" / "MIT-checker-framework.txt").read_text(encoding="utf-8")}
    items = bundled(sbom, policy)
    inside = json.loads((PARTS_DIR / "parts.json").read_text(encoding="utf-8"))
    parts = mediapipe_parts(inside, items)
    notice_path = ROOT / "NOTICE"
    want_notice = replace_block(notice_path.read_text(encoding="utf-8"),
                                render_block(items) + "\n" + render_inside(parts, inside["measured"]))
    about = json.loads((ROOT / "rust" / "third_party_licenses.json").read_text(encoding="utf-8"))
    native = inside_groups(native_groups(items, texts), parts,
                           lambda name: (PARTS_DIR / name).read_text(encoding="utf-8"))
    want_dart = render_dart(native + rust_notice_groups(about, items))
    stale = []
    if notice_path.read_text(encoding="utf-8") != want_notice:
        stale.append("NOTICE")
    if not DART_OUT.is_file() or DART_OUT.read_text(encoding="utf-8") != want_dart:
        stale.append(str(DART_OUT.relative_to(ROOT)))
    if check:
        if stale:
            print("⛔ bayat: " + ", ".join(stale) + " — `python3 tools/gen_third_party_notices.py` koş ve işle")
            return 1
        print(f"✅ NOTICE ve {DART_OUT.relative_to(ROOT)} SBOM ile uyumlu ({len(items)} bileşen)")
        return 0
    notice_path.write_text(want_notice, encoding="utf-8")
    DART_OUT.parent.mkdir(parents=True, exist_ok=True)
    DART_OUT.write_text(want_dart, encoding="utf-8")
    print(f"✅ yazıldı: NOTICE, {DART_OUT.relative_to(ROOT)} ({len(items)} bileşen)")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
