#!/usr/bin/env python3
"""Lisans denetimi (OST-076; karar D-6, Kılavuz §4 K11). Yalnız stdlib, AĞSIZ.

İki iş:
  1. SBOM'daki (CycloneDX) her dağıtılan bileşenin lisansı `tools/license_policy.v1.json`a
     karşı denetlenir: yasak aile (GPL/AGPL/LGPL/SSPL/CC-*-NC), sınıflanamayan metin
     ("bilinmiyor") ve gerekçesiz istisna KIRMIZI. İstisna yalnız paket@sürüm + gerekçe + tarih.
  2. SBOM'un girdi özetleri (`metadata.properties` → `ostinato:input-sha256:<yol>`) depodaki
     dosyalarla eşleşmeli; eşleşmezse "SBOM bayat: tools/gen_sbom.sh".
  3. Yerel yol kapısı (OST-181/OST-182): `git ls-files` ile izlenen TÜM metin dosyalarında ev dizini kalıbı
     (unix, Windows, tire-kodlu geçici dizin adı) KIRMIZI; çıktı yalnız dosya:satır + sayı, değer yankılanmaz.
     Muafiyet yok. BİLİNEN SINIR: paket kimliği içindeki ad genel desenle yakalanamaz (ayrıntı: aşağıdaki bölüm).
Boş ya da okunamayan SBOM yeşil SAYILMAZ (çıkış 2).

Bileşen biçimi: CycloneDX `components[]`; lisans ya `licenses: [{license: {id|name}}]` /
`[{expression}]` ya da (üretim ve test için) `licenseText` (LICENSE dosyasının metni; metin
tabanlı sınıflandırma). Bu bir ÖLÇÜMDÜR, hukuki görüş değildir: "yasak aile 0, şu kapsamda".

Kullanım:
  python3 tools/check_licenses.py [--sbom sbom/ostinato.cdx.json] [--policy tools/license_policy.v1.json] [--root .]
  python3 tools/check_licenses.py --inventory   # pubspec.lock × pub önbelleği LICENSE metni → tablo (JSON)
"""
import fnmatch
import hashlib
import json
import os
import re
import subprocess
import sys
from collections import Counter
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DIGEST_PREFIX = "ostinato:input-sha256:"
HINT = "SBOM bayat: tools/gen_sbom.sh"
RUST_DIGEST_INPUTS = ("rust/Cargo.lock", "rust/third_party_licenses.json")


# ── Metin tabanlı SPDX sınıflandırması ────────────────────────────────────────
def _norm(text):
    return re.sub(r"\s+", " ", text.lower())


_RESTRICTION = re.compile(
    r"non-?commercial|commons clause|general public license|affero|\b[la]?gpl(?:v?\d|\b)|server side public")


def classify(text):
    """LICENSE metni → bulunan SPDX kimlikleri kümesi. Boş küme = SINIFLANAMADI ("bilinmiyor")."""
    t = _norm(text)
    # MPL-2.0 "Secondary License" tanımı GPL/LGPL/AGPL'yi ANAR; bu bir lisans değil atıftır.
    t = re.sub(r'"secondary license" means either the gnu general public license.*?or any later versions '
               r'of those licenses\.', " ", t)
    found = set()
    for m in re.finditer(
            r"gnu (lesser |library |affero )?general public license,? (?:\(?\w+\)? )?version (\d(?:\.\d)?)", t):
        kind, ver = (m.group(1) or "").strip(), m.group(2)
        if kind == "affero":
            found.add(f"AGPL-{ver}" if "." in ver else f"AGPL-{ver}.0")
        elif kind in ("lesser", "library"):
            if ver == "2" and kind == "library":
                found.add("LGPL-2.0")
            else:
                found.add(f"LGPL-{ver}" if "." in ver else f"LGPL-{ver}.0")
        else:
            found.add(f"GPL-{ver}" if "." in ver else f"GPL-{ver}.0")
    if "server side public license" in t:
        found.add("SSPL-1.0")
    if "creative commons" in t and ("noncommercial" in t or "non-commercial" in t):
        found.add("CC-BY-NC-4.0")
    if "mozilla public license" in t and "version 2.0" in t:
        found.add("MPL-2.0")
    if "apache license" in t and "version 2.0" in t:
        found.add("Apache-2.0")
    if "permission is hereby granted, free of charge" in t:
        found.add("MIT")
    if "redistribution and use in source and binary forms" in t:
        if "neither the name" in t or "names of its contributors" in t or "the name of the copyright holder" in t:
            found.add("BSD-3-Clause")
        else:
            found.add("BSD-2-Clause")
    if "permission to use, copy, modify, and/or distribute this software for any purpose with or without fee" in t:
        found.add("ISC")
    if "free and unencumbered software released into the public domain" in t:
        found.add("Unlicense")
    if "cc0 1.0 universal" in t or "creative commons zero" in t:
        found.add("CC0-1.0")
    if "sil open font license" in t:
        found.add("OFL-1.1")
        found.discard("MIT")  # OFL izin cümlesi ("...copy of the Font Software") MIT değildir
    if "altered source versions must be plainly marked" in t:
        found.add("Zlib")
    if "boost software license" in t:
        found.add("BSL-1.0")
    if "creative commons attribution 4.0" in t and "noncommercial" not in t:
        found.add("CC-BY-4.0")
    already_denied = any(i.startswith(("GPL-", "AGPL-", "LGPL-", "SSPL-", "CC-BY-NC")) for i in found)
    if _RESTRICTION.search(t) and not already_denied:
        # İzinli bir metnin yanında ek kısıt/ikinci lisans (ticari değil, Commons Clause, "or GPL"…):
        # sessizce MIT/Apache sayılmaz; kabul edilmemiş LicenseRef olarak KIRMIZI verir.
        found.add("LicenseRef-restricted-text")
    return found


# ── Politika ─────────────────────────────────────────────────────────────────
def _spdx_tokens(expr):
    return [x for x in re.split(r"[\s()]+|\bAND\b|\bOR\b|\bWITH\b", expr) if x and x not in ("AND", "OR", "WITH")]


def declared_ids(comp):
    ids = set()
    for entry in comp.get("licenses") or []:
        if "expression" in entry:
            ids.update(_spdx_tokens(entry["expression"]))
        lic = entry.get("license") or {}
        for key in ("id", "name"):
            if lic.get(key):
                ids.add(lic[key])
    return ids


def _denied(spdx_id, policy):
    return any(fnmatch.fnmatch(spdx_id.lower(), pat.lower()) for pat in policy.get("deny", []))


def _exception_for(comp, policy):
    for ex in policy.get("exceptions", []):
        if ex.get("package") == comp.get("name") and ex.get("version") == comp.get("version"):
            if ex.get("reason") and ex.get("date"):
                return ex
    return None


def component_ids(comp, policy=None):
    ids = declared_ids(comp)
    if comp.get("licenseText"):
        ids |= classify(comp["licenseText"])
    fp = (policy or {}).get("first_party") or {}
    if comp.get("name") in fp.get("packages", []) and fp.get("spdx"):
        ids.add(fp["spdx"])  # birinci taraf: "tüm hakları saklıdır" bildirimi (LICENSE yoksa da)
    return ids


def violations(components, policy):
    out = []
    for comp in components:
        who = f"{comp.get('name')}@{comp.get('version')}"
        if _exception_for(comp, policy):
            continue
        ids = component_ids(comp, policy)
        # LicenseRef-* yalnız birinci taraf ya da politikada GEREKÇEYLE kabul edilmişse geçerlidir;
        # eşlenemeyen ad ("LicenseRef-unmapped:…") sessizce geçmez.
        fp_ref = (policy.get("first_party") or {}).get("spdx")
        accepted = set(policy.get("accepted_licenserefs", {})) | ({fp_ref} if fp_ref else set())
        refs = {i for i in ids if i.startswith("LicenseRef")}
        rejected = refs - accepted
        if rejected:
            out.append(f"bilinmiyor: {who} kabul edilmemiş/eşlenemeyen lisans adı: {', '.join(sorted(rejected))}")
        spdx_ids = ids - refs
        if not ids:
            if policy.get("unknown_denied", True):
                out.append(f"bilinmiyor: {who} lisansı sınıflanamadı (yasak; istisna paket@sürüm + gerekçe + tarih ister)")
            continue
        bad = sorted(i for i in spdx_ids if _denied(i, policy) or _RESTRICTION.search(i.lower()))
        if bad:
            out.append(f"yasak lisans: {who} → {', '.join(bad)}")
    return out


# ── Tazelik ──────────────────────────────────────────────────────────────────
def stale(sbom, root):
    props = (sbom.get("metadata") or {}).get("properties") or []
    digests = {p["name"][len(DIGEST_PREFIX):]: p.get("value") for p in props
               if str(p.get("name", "")).startswith(DIGEST_PREFIX)}
    if not digests:
        return [f"{HINT} — SBOM'da girdi özeti yok"]
    out = []
    # Rust girdileri depoda varsa SBOM onların özetini TAŞIMALI (yoksa SBOM Cargo bileşenlerinden önce üretilmiştir).
    for rel in RUST_DIGEST_INPUTS:
        if (Path(root) / rel).is_file() and rel not in digests:
            out.append(f"{rel}: SBOM'da girdi özeti yok (Cargo bileşenleri eksik) — {HINT}")
    for rel, want in sorted(digests.items()):
        path = Path(root) / rel
        if not path.is_file():
            out.append(f"{rel}: girdi dosyası yok — {HINT}")
            continue
        have = hashlib.sha256(path.read_bytes()).hexdigest()
        if have != want:
            out.append(f"{rel}: özet SBOM'dakiyle EŞLEŞMİYOR — {HINT}")
    return out


# ── Yerel yol sızıntısı (OST-181, OST-182) ───────────────────────────────────
# Herkese açık depoda hiçbir izlenen dosya üretici/geliştirici makinenin ev dizini yolunu (ve onunla kullanıcı
# adını) taşıyamaz. Kapı `git ls-files` ile TÜM izlenen metin dosyalarını (ikili atlanır) tarar; muafiyet listesi
# YOKTUR: eşleşen satır yeniden yazılır (yer tutucu / göreli yol).
#
# KENDİNİ YAKALAMAMA: desen tanımı, mesajlar ve testlerin sentetik yolları bu dosyalarda DÜZ YAZILMAZ; çalışma
# anında PARÇALARDAN kurulur (aksi halde kapı kendi kaynağında kırmızı verirdi). Kullanıcı adı ya da makine adı
# hiçbir yerde desen olarak yazılmaz; yalnız genel desenler vardır.
#
# BİLİNEN SINIR: adı içeren PAKET KİMLİĞİ (ör. bir uygulama/paket kimliğinin içinde geçen ad) genel desenle
# YAKALANAMAZ; bu kapı yalnız ev dizini kalıplarını (unix, Windows, tire-kodlu geçici dizin adı) bulur. Böyle bir
# sızıntıyı elle gözden geçirme yakalar. Harf biçimi (OST-196): kanonik yazım her zaman; kanonik olmayan yazım
# yalnız ev dizini kanıtıyla (BÜYÜK HARF kök ya da tipik ev alt dizini). Kanonik olmayan kök + sıradan ad segmenti
# ("/<kök küçük/Başlık harfli>/<ad>" ve başka kanıt yok) web/REST yolundan ayrılamaz: kapıdan GEÇER (commit-msg
# kancası `-i` ile daha sıkıdır). Ayrıca: NUL içeren dosyalar (UTF-16 dahil) ikili sayılıp atlanır; kapı
# indeksi değil ÇALIŞMA AĞACINI okur (CI'da tam checkout); çok kez kaçışlanmış yollar (dört ters bölü) taranmaz.
#
# Kapı değeri YANKILAMAZ: çıktı yalnız `dosya:satır[,satır…]` + sayıdır.
LOCAL_PATH_FILES = ("rust/third_party_licenses.json", "sbom/ostinato.cdx.json")  # izlenmiyorsa bile taranır
_HOME_DIR_NAMES = ("Us" + "ers", "ho" + "me")  # ev dizini kök adları; parçalı yazım kapıyı kendinden korur


def _local_path_re():
    names = "|".join(_HOME_DIR_NAMES)
    unix = "/(?:%s)/" % names  # kanonik yazım: HER ZAMAN (eskisi gibi; gevşeme yok)
    # OST-196 — kanonik olmayan harf biçimi yalnız ev dizini KANITIYLA yakalanır (düz harf duyarsızlık web/REST
    # yolu "/<kök>/<sıradan segment>" için yanlış alarm verirdi):
    #   (a) BÜYÜK HARF kök + ad bölümü; (b) herhangi harf biçiminde kök + ad bölümü + tipik ev alt dizini.
    caps = "/(?:%s)/[^/\\s]" % "|".join(n.upper() for n in _HOME_DIR_NAMES)
    home_subdirs = r"Library|Documents|Desktop|Downloads|Developer|AppData|Applications|\.[a-z]"
    # kök harf duyarsız; alt dizin adı BÜYÜK/Başlık harfiyle (REST "/<kök>/42/documents" yolu geçsin)
    variant = "(?i:/(?:%s)/)[^/\\s\"'`]+/(?:%s)" % (names, home_subdirs)
    windows = r"(?i:[A-Za-z]:\\{1,2}" + _HOME_DIR_NAMES[0] + r"\\{1,2})"  # Windows yolları büyük/küçük harf duyarsız
    # tire-kodlu geçici dizin adı (yolun "/" işaretleri "-" yapılmış hâli); önünde harf/rakam yoksa
    # (kebab-case ad ikinci tireyle "x-home-y" eşleşmesin)
    dashed = "(?<![A-Za-z0-9])-(?:%s)-" % names
    return re.compile("|".join((unix, caps, variant, windows, dashed))), re.compile(dashed)


# İçerik taraması üç kalıpla; dosya ADI yalnız tire-kodlu kalıpla (adda "/<kök>/" yasal bir dizin adı olabilir).
LOCAL_PATH_RE, LOCAL_NAME_RE = _local_path_re()
LOCAL_PATH_HINT = "(cd rust && cargo about generate --locked about.json.hbs -o third_party_licenses.json)"
LOCAL_PATH_SHOW = 8  # bir dosya için en çok kaç satır numarası yazılır
_GIT_ENV_DROP = ("GIT_DIR", "GIT_WORK_TREE", "GIT_INDEX_FILE", "GIT_COMMON_DIR")


def _tracked_files(root):
    """`git ls-files -z` → göreli yol listesi. Kökte `.git` varsa git ZORUNLU (hata = None, yeşil sayılmaz)."""
    root = Path(root)
    if not (root / ".git").exists():
        return []  # git deposu değil (kaynak arşivi/test dizini): izlenen küme yok; yalnız LOCAL_PATH_FILES taranır
    env = {k: v for k, v in os.environ.items() if k not in _GIT_ENV_DROP}
    try:
        res = subprocess.run(["git", "-C", str(root), "ls-files", "-z"], capture_output=True, env=env, timeout=60)
    except (OSError, subprocess.SubprocessError):
        return None
    if res.returncode != 0:
        return None
    return [p for p in res.stdout.decode("utf-8", errors="replace").split("\0") if p]


def local_path_leaks(root):
    """İzlenen her metin dosyasında ev dizini yolu varsa dosya başına TEK satır (`dosya:satırlar` + sayı).

    Değeri ASLA yazmaz. git listesi alınamazsa KIRMIZI (sessizce yeşil olmaz)."""
    root = Path(root)
    tracked = _tracked_files(root)
    out = []
    if tracked is None:
        out.append("yerel yol kapısı: `git ls-files` okunamadı — izlenen dosyalar taranamadı, yeşil SAYILMAZ")
        tracked = []
    for idx, rel in enumerate(sorted(set(tracked) | set(LOCAL_PATH_FILES)), 1):
        path = root / rel
        # Dosya ADI kalıp taşıyorsa adı yankılamayız: yalnız sıra numarası yazılır.
        shown_name = f"<ad kalıbı #{idx}>" if LOCAL_NAME_RE.search(rel) else rel
        try:
            if path.is_symlink():
                data = os.readlink(path).encode("utf-8", errors="replace")  # git'e giren şey: hedef yol metni
            elif path.is_file():
                data = path.read_bytes()
            else:
                data = b""
        except OSError:
            data = b""
        if b"\0" in data[:8192]:
            data = b""  # ikili dosya
        # Yalnız "\n" böler (splitlines \x0c, \x85, U+2028'de de böler; satır numarası editörle kayardı).
        hits = {i: len(LOCAL_PATH_RE.findall(line))
                for i, line in enumerate(data.decode("utf-8", errors="replace").split("\n"), 1)
                if LOCAL_PATH_RE.search(line)}
        if shown_name != rel and not hits:
            hits = {0: 1}  # yalnız ad sızıntısı: satır yok, 1 kalıp
        if not hits:
            continue
        lines, n = sorted(hits), sum(hits.values())
        shown = ",".join(str(i) for i in lines[:LOCAL_PATH_SHOW]) + ("…" if len(lines) > LOCAL_PATH_SHOW else "")
        out.append(f"{shown_name}:{shown}: {n} yerel yol (ev dizini kalıbı) — izlenen dosya yol taşıyamaz; "
                   f"yer tutucu/göreli yol yaz; üretilmiş dosyaysa üreticiyle yeniden üret "
                   f"(rust JSON: {LOCAL_PATH_HINT})")
    return out


# ── Rust (OST-152/OST-175) ───────────────────────────────────────────────────
RUST_JSON_HINT = LOCAL_PATH_HINT  # tek üretici komutu (OST-181: yol yazmayan şablon)


def deny_toml_allow(text):
    """rust/deny.toml `[licenses] allow = [...]` → izinli SPDX kümesi. Liste yoksa HATA (boş küme sayılmaz)."""
    m = re.search(r"^\[licenses\]\s*$(.*?)(?=^\[|\Z)", text, re.S | re.M)
    a = re.search(r"^allow\s*=\s*\[(.*?)\]", m.group(1), re.S | re.M) if m else None
    if not a:
        raise ValueError("deny.toml [licenses] allow listesi okunamadı")
    body = re.sub(r"#[^\n]*", "", a.group(1))
    ids = set(re.findall(r'"([^"]+)"', body))
    if not ids:
        raise ValueError("deny.toml [licenses] allow listesi boş")
    return ids


def rust_licenses_stale(root):
    """rust/third_party_licenses.json (cargo-about çıktısı) ↔ rust/Cargo.lock sürüm eşliği (OST-175).

    JSON'daki her crate@sürüm kilitte olmalı. Rust ağacı yoksa (rust/Cargo.lock yok) denetlenecek şey yoktur;
    kilit var da JSON yok/okunamıyorsa KIRMIZI. Yalnız eksik (hedef dışı) crate'ler bayatlık sayılmaz: cargo-about
    yalnız mobil hedef grafını yazar (rust/about.toml)."""
    root = Path(root)
    lock = root / "rust" / "Cargo.lock"
    if not lock.is_file():
        return []
    path = root / "rust" / "third_party_licenses.json"
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
        used = {(u["crate"]["name"], u["crate"]["version"])
                for lic in data["licenses"] for u in lic["used_by"]}
    except (OSError, ValueError, KeyError, TypeError) as e:
        return [f"rust/third_party_licenses.json okunamadı ({e.__class__.__name__}) — {RUST_JSON_HINT}"]
    if not used:
        return [f"rust/third_party_licenses.json'da crate yok — {RUST_JSON_HINT}"]
    have = {}
    for block in lock.read_text(encoding="utf-8").split("[[package]]")[1:]:
        n, v = re.search(r'^name = "([^"]+)"', block, re.M), re.search(r'^version = "([^"]+)"', block, re.M)
        if n and v:
            have.setdefault(n.group(1), set()).add(v.group(1))
    out = []
    for name, ver in sorted(used):
        if ver not in have.get(name, set()):
            now = ", ".join(sorted(have.get(name, set()))) or "kilitte yok"
            out.append(f"rust/third_party_licenses.json bayat: {name} {ver} ↔ rust/Cargo.lock: {now} — "
                       f"{RUST_JSON_HINT}")
    return out


# ── Envanter (pubspec.lock × pub önbelleği; ağsız) ───────────────────────────
def _lock_packages(lock_path):
    """pubspec.lock → [(ad, sürüm, kaynak)] (YAML ayrıştırıcısı gerekmez: biçim sabit)."""
    pkgs, name, src, ver = [], None, None, None
    for line in Path(lock_path).read_text(encoding="utf-8").splitlines():
        m = re.match(r"^  ([A-Za-z0-9_]+):$", line)
        if m:
            if name:
                pkgs.append((name, ver, src))
            name, src, ver = m.group(1), None, None
        elif re.match(r"^    source: ", line):
            src = line.split(": ", 1)[1].strip()
        elif re.match(r'^    version: ', line):
            ver = line.split(": ", 1)[1].strip().strip('"')
    if name:
        pkgs.append((name, ver, src))
    return pkgs


LICENSE_NAMES = ("LICENSE", "LICENSE.md", "LICENSE.txt", "LICENCE", "COPYING", "UNLICENSE", "LICENSE-MIT",
                 "LICENSE-APACHE", "license", "License", "license.txt")


def read_license_text(pkg_dir):
    pkg_dir = Path(pkg_dir)
    texts = []
    for name in LICENSE_NAMES:
        p = pkg_dir / name
        if p.is_file():
            texts.append(p.read_text(encoding="utf-8", errors="replace"))
    return "\n".join(texts)


def inventory(root, package_config=None):
    """Kilitteki her paketin LICENSE metnini KİLİT SÜRÜMÜNDEN okur → [{name, version, source, spdx}]."""
    root = Path(root)
    cfg = Path(package_config or root / ".dart_tool" / "package_config.json")
    dirs = {}
    if cfg.is_file():
        data = json.loads(cfg.read_text(encoding="utf-8"))
        base = cfg.parent
        for p in data.get("packages", []):
            uri = p.get("rootUri", "")
            if uri.startswith("file://"):
                path = Path(re.sub(r"^file://", "", uri))
            else:
                path = (base / uri).resolve()
            dirs[p["name"]] = path
    rows = []
    for name, ver, src in _lock_packages(root / "pubspec.lock"):
        path = dirs.get(name)
        text = read_license_text(path) if path and path.is_dir() else ""
        if not text and src == "sdk" and path and path.is_dir():
            # Flutter SDK paketleri kendi LICENSE'ını taşımaz; SDK kökündeki LICENSE (BSD-3-Clause) geçerlidir.
            for parent in list(path.parents)[:4]:
                if (parent / "LICENSE").is_file() and (parent / "bin" / "flutter").exists():
                    text = read_license_text(parent)
                    break
        ids = sorted(classify(text)) if text else []
        rows.append({"name": name, "version": ver, "source": src,
                     "spdx": ids, "hasText": bool(text)})
    return rows


def main(argv):
    args = list(argv[1:])

    def opt(flag, default):
        return args[args.index(flag) + 1] if flag in args else default

    root = Path(opt("--root", ROOT))
    if "--inventory" in args:
        rows = inventory(root)
        print(json.dumps(rows, ensure_ascii=False, indent=1))
        print(json.dumps(dict(Counter(",".join(r["spdx"]) or "bilinmiyor" for r in rows)),
                         ensure_ascii=False), file=sys.stderr)
        return 0
    sbom_path = Path(opt("--sbom", root / "sbom" / "ostinato.cdx.json"))
    policy_path = Path(opt("--policy", ROOT / "tools" / "license_policy.v1.json"))
    try:
        sbom = json.loads(sbom_path.read_text(encoding="utf-8"))
        policy = json.loads(policy_path.read_text(encoding="utf-8"))
    except (OSError, ValueError) as e:
        print(f"⛔ okunamadı ({e.__class__.__name__}): SBOM/politika — yeşil SAYILMAZ; {HINT}")
        return 2
    components = sbom.get("components") or []
    if not components:
        print(f"⛔ SBOM'da bileşen yok — boş SBOM yeşil SAYILMAZ; {HINT}")
        return 2
    bad = violations(components, policy)
    old = stale(sbom, root) + rust_licenses_stale(root) + local_path_leaks(root)
    for line in bad + old:
        print(f"⛔ {line}")
    if bad or old:
        print(f"⛔ lisans denetimi KIRMIZI: {len(bad)} politika ihlali · {len(old)} tazelik sorunu")
        return 1
    n_exc = len(policy.get("exceptions", []))
    print(f"✅ lisans denetimi TEMİZ: {len(components)} bileşen, yasak aile 0, bilinmiyor 0, "
          f"istisna {n_exc} (gerekçeli), SBOM taze")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
