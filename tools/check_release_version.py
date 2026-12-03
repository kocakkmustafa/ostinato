#!/usr/bin/env python3
"""Sürüm bekçisi (OST-010, KARAR H-23, H-8). Yalnız stdlib, AĞSIZ; mağazaya YAZMAZ, MCP çağırmaz.

Kurallar (pubspec.yaml `version: X.Y.Z+B`):
  1. Sürüm+build ÇİFTİ benzersiz: başka bir `release/*` dalındaki pubspec ile aynı sürüm+build olamaz.
  2. Build numarası, DİĞER `release/*` dallarındaki en yüksek build'den KESİN büyük olmalı.
  3. Mağaza son build'i dışarıdan verilirse (`--store-builds <json>`): build onun KESİN üstünde olmalı.
     JSON biçimi: {"ios": [<build>, ...], "android": [<build>, ...]} (herhangi biri boş olabilir; tümü sayı/metin).
     Dosyayı salt-okur mağaza okumasından (apple_list_builds / google_list_bundles) sürüm adayı zamanında
     Orchestration üretir; bu araç ağa çıkmaz.
  4. `--release-candidate`: sürüm adayında mağaza geri okuma kanıtı ZORUNLU (K10: mağaza = depo = makbuz);
     `--store-builds` yoksa ya da iki mağazadan biri hiç build içermiyorsa KIRMIZI.
  5. (OST-219) Build ≥ 1: pubspec build 0 KIRMIZI; mağaza/--release-versions girdisinde 0 ya da negatif
     build, ya da mağaza değeri liste değil (metin "99" gibi) → okunamadı (çıkış 2).
  6. (OST-219) `--ci`: release/* listesi BOŞSA çıkış 2 (sığ klon/eksik fetch; "kontrol edilecek bir şey yok" değil).
  7. (OST-219) HEAD ile aynı uçlu BAŞKA release dalı sayılır; yalnız HEAD'in kendi dalı atlanır.
  8. (OST-219) `--auto-candidate`: dal (ya da CI'ın GITHUB_REF_NAME / GITHUB_BASE_REF'i) `release/*` ise
     (ya da OSTINATO_RELEASE_CANDIDATE=1) kural 3-4 kendiliğinden: `--release-candidate` + mağaza dosyası
     `STORE_BUILDS_JSON` ortam değişkeninden; değişken yoksa KIRMIZI (kanıt şart), dosya okunamazsa 2.
     release/* olmayan dalda görünür "sürüm adayı değil" satırıyla atlanır (çıkış 0).
Bu bir kapıdır: değeri yalnız sürüm numaralarıdır, kişisel bilgi yazmaz.

Kullanım:
  python3 tools/check_release_version.py [--root .] [--store-builds yol.json] [--release-candidate]
                                         [--release-versions yol.json]   # test/çevrimdışı: [{"ref","version"}]
                                         [--ci] [--auto-candidate]
Çıkış: 0 temiz · 1 ihlal · 2 okunamadı (yeşil SAYILMAZ).
"""
import json
import os
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
VERSION_RE = re.compile(r"^version:\s*(\d+\.\d+\.\d+)\+(\d+)\s*$", re.M)
_GIT_ENV_DROP = ("GIT_DIR", "GIT_WORK_TREE", "GIT_INDEX_FILE", "GIT_COMMON_DIR")


class Unreadable(Exception):
    pass


def parse_version(text, where="pubspec.yaml"):
    """pubspec metni → (sürüm, build:int). Bulunamazsa Unreadable."""
    m = VERSION_RE.search(text)
    if not m:
        raise Unreadable(f"{where}: `version: X.Y.Z+B` satırı okunamadı")
    return m.group(1), int(m.group(2))


def _git(root, *args):
    env = {k: v for k, v in os.environ.items() if k not in _GIT_ENV_DROP}
    try:
        res = subprocess.run(["git", "-C", str(root), *args], capture_output=True, env=env, timeout=60)
    except (OSError, subprocess.SubprocessError) as e:
        raise Unreadable(f"git çalıştırılamadı ({e.__class__.__name__})")
    if res.returncode != 0:
        raise Unreadable(f"git {args[0]} başarısız")
    return res.stdout.decode("utf-8", errors="replace")


def _short(name):
    """`origin/release/1.0.3` ve `release/1.0.3` aynı dalın adıdır."""
    return name[len("origin/"):] if name.startswith("origin/") else name


def release_versions_from_git(root):
    """`release/*` dalları (yerel + origin) → [{"ref", "version", "build"}]; YALNIZ HEAD'in kendi dalı hariç.

    OST-219 (4): eskiden HEAD ile aynı uçlu HER dal atlanıyordu; aynı uçtaki BAŞKA bir release dalı
    (aynı sürüm+build = ihlal) böylece görünmez oluyordu. Şimdi yalnız kendi dalı atlanır:
    bir dalın üzerindeyken o dalın adı; detached HEAD'de uçta TEK ad varsa o "kendisi", iki ya da
    daha çok farklı ad varsa hangisinin kendisi olduğu bilinemez → hepsi sayılır (muhafazakâr).
    """
    head = _git(root, "rev-parse", "HEAD").strip()
    refs = _git(root, "for-each-ref", "--format=%(refname:short) %(objectname)",
                "refs/heads/release", "refs/remotes/origin/release").splitlines()
    rows = [line.partition(" ")[::2] for line in refs]
    try:
        current = _git(root, "symbolic-ref", "--short", "-q", "HEAD").strip()
    except Unreadable:
        current = ""  # detached HEAD
    at_tip = {_short(n) for n, sha in rows if sha == head}
    own = {current} if current else (at_tip if len(at_tip) == 1 else set())
    out, seen = [], set()
    for name, sha in rows:
        if sha == head and _short(name) in own:
            continue  # bir sürüm dalının kendisi kendine karşı sınanmaz
        ver, build = parse_version(_git(root, "show", f"{name}:pubspec.yaml"), f"{name}:pubspec.yaml")
        if build < 1:
            raise Unreadable(f"{name}:pubspec.yaml: build {build} geçersiz (≥ 1 olmalı)")
        key = (name.replace("origin/", "", 1), ver, build)
        if key in seen:
            continue  # yerel ve origin aynı dalı iki kez sayma
        seen.add(key)
        out.append({"ref": name, "version": ver, "build": build})
    return out


def load_release_versions(path):
    try:
        rows = json.loads(Path(path).read_text(encoding="utf-8"))
        out = [{"ref": str(r["ref"]), "version": str(r["version"].split("+")[0]),
                "build": int(r["version"].split("+")[1]) if "+" in str(r["version"]) else int(r["build"])}
               for r in rows]
    except (OSError, ValueError, KeyError, TypeError, IndexError) as e:
        raise Unreadable(f"--release-versions okunamadı ({e.__class__.__name__})")
    for r in out:
        if r["build"] < 1:
            raise Unreadable(f"--release-versions: {r['ref']} build {r['build']} geçersiz (≥ 1 olmalı)")
    return out


def load_store_builds(path):
    """{"ios": [...], "android": [...]} → {"ios": [int], "android": [int]}; bozuk girdi Unreadable.

    OST-219 (1)(2): her mağaza değeri LİSTE olmalı (metin "99" eskiden karakter karakter 9,9 okunuyordu)
    ve her build ≥ 1 olmalı (0/negatif geçersiz); aksi okunamadı sayılır, yeşil olmaz.
    """
    try:
        data = json.loads(Path(path).read_text(encoding="utf-8"))
        if not isinstance(data, dict):
            raise TypeError("kök nesne değil")
        out = {}
        for store in ("ios", "android"):
            raw = data.get(store) or []
            if not isinstance(raw, list):
                raise TypeError(f"{store} liste değil")
            out[store] = [int(str(b).strip()) for b in raw]
            if any(b < 1 for b in out[store]):
                raise ValueError(f"{store} build ≥ 1 olmalı")
        return out
    except (OSError, ValueError, TypeError, AttributeError) as e:
        raise Unreadable(f"--store-builds okunamadı ({e.__class__.__name__}: {e})")


def violations(version, build, releases, store=None, candidate=False):
    """Saf karar: (sürüm, build) ↔ release dalları ↔ mağaza → ihlal metinleri listesi."""
    out = []
    if build < 1:
        out.append(f"build {build} geçersiz: build ≥ 1 olmalı")
    for r in releases:
        if r["version"] == version and r["build"] == build:
            out.append(f"sürüm+build çifti {version}+{build} zaten {r['ref']} dalında var (çift benzersiz olmalı)")
    top = max((r["build"] for r in releases), default=None)
    if top is not None and build <= top:
        who = ", ".join(sorted(r["ref"] for r in releases if r["build"] == top))
        out.append(f"build {build} ≤ release/* en yüksek build {top} ({who}); build KESİN büyük olmalı")
    if store is None:
        if candidate:
            out.append("sürüm adayında mağaza geri okuma kanıtı yok (--store-builds ZORUNLU; K10: mağaza = depo = makbuz)")
    else:
        for name in ("ios", "android"):
            builds = store.get(name) or []
            if not builds:
                if candidate:
                    out.append(f"mağaza geri okuması {name} için build içermiyor (sürüm adayında ZORUNLU)")
                continue
            if build <= max(builds):
                out.append(f"build {build} ≤ mağaza {name} son build {max(builds)}; build KESİN büyük olmalı")
    return out


def auto_candidate_branch(root):
    """Sürüm adayı bağlamı: dal adı (ya da CI'ın dal değişkenleri) `release/*` ise o ad; değilse ''.

    `OSTINATO_RELEASE_CANDIDATE=1` herhangi bir dalda adayı zorlar (ad: "zorla").
    """
    forced = os.environ.get("OSTINATO_RELEASE_CANDIDATE", "")
    if forced not in ("", "0", "1"):
        raise Unreadable(f"OSTINATO_RELEASE_CANDIDATE={forced!r} geçersiz (yalnız 1 ya da 0)")
    if forced == "1":
        return "zorla"
    names = []
    try:
        names.append(_git(root, "symbolic-ref", "--short", "-q", "HEAD").strip())
    except Unreadable:
        pass  # detached HEAD ya da git yok: CI değişkenlerine bak
    names += [os.environ.get("GITHUB_REF_NAME", ""), os.environ.get("GITHUB_BASE_REF", "")]
    return next((n for n in names if n.startswith("release/")), "")


def main(argv):
    args = list(argv[1:])

    def opt(flag, default=None):
        return args[args.index(flag) + 1] if flag in args and args.index(flag) + 1 < len(args) else default

    root = Path(opt("--root", ROOT))
    candidate = "--release-candidate" in args
    auto = "--auto-candidate" in args
    if auto:
        try:
            branch = auto_candidate_branch(root)
        except Unreadable as e:
            print(f"⛔ sürüm bekçisi okunamadı: {e} — yeşil SAYILMAZ")
            return 2
        if not branch:
            print("ℹ️ sürüm adayı değil: aday kuralları (mağaza geri okuma kanıtı) atlandı — release/* dalı değil")
            return 0
        candidate = True
    try:
        version, build = parse_version((root / "pubspec.yaml").read_text(encoding="utf-8"))
        rel_path = opt("--release-versions")
        releases = load_release_versions(rel_path) if rel_path else release_versions_from_git(root)
        if "--ci" in args and not releases:
            # OST-219 (3): CI'da boş release/* listesi "kontrol edilecek bir şey yok" DEĞİL, sığ klon/eksik
            # fetch olabilir → yeşil SAYILMAZ (CI klonu fetch-depth 0 olmalı).
            raise Unreadable("--ci: release/* dalı bulunamadı (sığ klon ya da fetch eksik olabilir)")
        sb_path = opt("--store-builds") or ((os.environ.get("STORE_BUILDS_JSON") or None) if auto else None)
        store = load_store_builds(sb_path) if sb_path else None
    except (Unreadable, OSError) as e:
        print(f"⛔ sürüm bekçisi okunamadı: {e} — yeşil SAYILMAZ")
        return 2
    bad = violations(version, build, releases, store, candidate=candidate)
    for line in bad:
        print(f"⛔ {line}")
    if bad:
        print(f"⛔ sürüm bekçisi KIRMIZI: {len(bad)} ihlal (pubspec {version}+{build})")
        return 1
    note = "" if store is not None else " (mağaza okuması verilmedi; aday zamanı zorunlu)"
    print(f"✅ sürüm bekçisi TEMİZ: pubspec {version}+{build}, {len(releases)} release dalı{note}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
