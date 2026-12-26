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
  8. (OST-219) `--auto-candidate`: dal (ya da CI'ın GITHUB_REF_NAME / GITHUB_HEAD_REF / GITHUB_BASE_REF'i) `release/*` ise
     (ya da OSTINATO_RELEASE_CANDIDATE=1) kural 3-4 kendiliğinden: `--release-candidate` + mağaza kaydı.
     Kayıt yoksa KIRMIZI (kanıt şart; bugünkü sözleşme), okunamıyorsa 2. release/* olmayan dalda görünür
     "sürüm adayı değil" satırıyla atlanır (çıkış 0).
  9. (OST-219, KARAR H-42) Mağaza kaydının kaynağı: depoya commit'li `docs/release/store-builds.v1.json`
     (BİRİNCİL; CI'da bunu okur) — `{"read_date": "YYYY-MM-DD", "ios": [...], "android": [...]}`.
     `STORE_BUILDS_JSON` (ortam değişkeni) İKİNCİL: kayıt dosyası varsa o da okunur ve YALNIZ build çıtasını
     YÜKSELTEBİLİR (en sıkı değer); kayıt kendi başına TAMAM olmalıdır (iki mağaza da dolu; eksiği env doldurmaz);
     env kaydı zayıflatamaz, daha yeni bir kayıt da sessizce ezilmez; kayıt yoksa env tek başına geçerli.
     Kopuk symlink/dizin "kayıt yok" sayılmaz (okunamadı, çıkış 2); env'e düşülmez.
     `read_date` (UTC) aday kipte ZORUNLU: yok/biçimsiz/GELECEK tarihli → çıkış 2; bugünden 7 günden eskiyse KIRMIZI (1).
     Tarih ve 7 gün kuralı kayıttan gelir (kayıt varsa env'in tarihi kural belirlemez). Bozuk kayıt env'e DÜŞMEZ (2).
     Açık `--store-builds` bayrağı eski sözleşmede kalır (tarih istemez; CI bayrak vermez). Tarih denetimi yalnız
     `--auto-candidate` ile aday olunan kipte; aday olmayan dalda kayıt okunmaz.
Bu bir kapıdır: değeri yalnız sürüm numaraları ve okuma tarihidir, kişisel bilgi yazmaz.

Kullanım:
  python3 tools/check_release_version.py [--root .] [--store-builds yol.json] [--release-candidate]
                                         [--release-versions yol.json]   # test/çevrimdışı: [{"ref","version"}]
                                         [--ci] [--auto-candidate]
Çıkış: 0 temiz · 1 ihlal · 2 okunamadı (yeşil SAYILMAZ).
"""
import datetime
import json
import os
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
#: depoya commit'li mağaza geri okuma kaydı (OST-219, H-42); `--root`a göre.
STORE_RECORD_REL = "docs/release/store-builds.v1.json"
#: aday kipte kaydın en çok bu kadar gün eski olmasına izin verilir (7 gün YEŞİL, 8 gün KIRMIZI).
MAX_READ_AGE_DAYS = 7
READ_DATE_RE = re.compile(r"^\d{4}-\d{2}-\d{2}$")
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


def _parse_store(path, label):
    """Mağaza JSON'u → (data, {"ios": [int], "android": [int]}); bozuk girdi Unreadable.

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
        return data, out
    except (OSError, ValueError, TypeError, AttributeError) as e:
        raise Unreadable(f"{label} okunamadı ({e.__class__.__name__}: {e})")


def load_store_builds(path):
    """{"ios": [...], "android": [...]} → {"ios": [int], "android": [int]} (açık `--store-builds`; tarih istemez)."""
    return _parse_store(path, "--store-builds")[1]


def today():
    """Bugün (UTC). Testte değiştirilebilir."""
    return datetime.datetime.now(datetime.timezone.utc).date()


def parse_read_date(data, label):
    """Kaydın `read_date`'i (YYYY-MM-DD) → date. Yok/biçimsiz/GELECEK tarihli → Unreadable (yeşil sayılmaz)."""
    raw = data.get("read_date")
    if not isinstance(raw, str) or not READ_DATE_RE.match(raw):
        raise Unreadable(f"{label}: `read_date` (YYYY-MM-DD) yok ya da biçimsiz — aday kipte zorunlu")
    try:
        d = datetime.date.fromisoformat(raw)
    except ValueError:
        raise Unreadable(f"{label}: `read_date` {raw!r} geçerli bir tarih değil")
    if d > today():
        raise Unreadable(f"{label}: `read_date` {raw} gelecekte (bugün {today().isoformat()}) — saat/biçim hatası olabilir")
    return d


def read_store_source(root, env):
    """Aday kipte mağaza kaynağı → (birincil, ikincil_liste, read_date, notlar); kaynak yoksa (None, [], None, []).

    OST-219 (H-42): depodaki kayıt BİRİNCİL; `STORE_BUILDS_JSON` (env) İKİNCİL. Birincil kendi başına TAMAM olmalı
    (iki mağaza da dolu; eksiği env kapatamaz); ikincil yalnız build çıtasını YÜKSELTEBİLİR (en sıkı değer).
    Tarih/7 gün kuralı kayıttan gelir. Bozuk kayıt env'e düşmez (Unreadable); kopuk bağlantı "yok" sayılmaz.
    """
    record = Path(root) / STORE_RECORD_REL
    env_path = (env.get("STORE_BUILDS_JSON") or "").strip()
    notes = []
    if os.path.lexists(record):  # kopuk symlink da "var" (okunamaz → 2); `exists()` onu "yok" sayıp env'e düşürürdü
        rdata, store = _parse_store(record, STORE_RECORD_REL)
        read_date = parse_read_date(rdata, STORE_RECORD_REL)
        secondary = []
        if env_path:
            _, env_store = _parse_store(env_path, "STORE_BUILDS_JSON")
            secondary.append(env_store)
            notes.append("ℹ️ mağaza kaydı: kayıt birincil + STORE_BUILDS_JSON da okundu, en sıkı değer kullanıldı "
                         "(tarih ve 7 gün kuralı kayıttan; eksik mağazayı env doldurmaz)")
        return store, secondary, read_date, notes
    if env_path:
        edata, store = _parse_store(env_path, "STORE_BUILDS_JSON")
        notes.append(f"ℹ️ mağaza kaydı: {STORE_RECORD_REL} yok; ikincil kaynak STORE_BUILDS_JSON kullanıldı")
        return store, [], parse_read_date(edata, "STORE_BUILDS_JSON"), notes
    return None, [], None, notes


def freshness_violation(read_date):
    """Kayıt 7 günden eskiyse ihlal metni, değilse None."""
    age = (today() - read_date).days
    if age > MAX_READ_AGE_DAYS:
        return (f"mağaza okuması {age} gün önce ({read_date.isoformat()}): {MAX_READ_AGE_DAYS} günden eski; "
                f"mağazayı salt-okur yeniden okut ve kaydı tazele")
    return None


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
            out.append(f"sürüm adayında mağaza geri okuma kanıtı yok ({STORE_RECORD_REL} ya da --store-builds ZORUNLU; "
                       f"K10: mağaza = depo = makbuz)")
    else:
        out += store_violations(build, store, candidate)
    return out


def store_violations(build, store, candidate):
    """Bir mağaza kaynağına karşı build kuralı (kesin büyük); aday kipte iki mağaza da dolu olmalı."""
    out = []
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
    names += [os.environ.get(k, "") for k in ("GITHUB_REF_NAME", "GITHUB_HEAD_REF", "GITHUB_BASE_REF")]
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
        # Kaynak (OST-219, H-42): açık bayrak eski sözleşmede (tarih istemez); aday kipte depodaki kayıt BİRİNCİL,
        # STORE_BUILDS_JSON İKİNCİL (ikisi de varsa en sıkı değer; tarih/7 gün kuralı kayıttan).
        flag_path = opt("--store-builds")
        store, secondary, read_date, notes = None, [], None, []
        if flag_path:
            store = load_store_builds(flag_path)
            if auto and os.path.lexists(root / STORE_RECORD_REL):
                notes.append(f"ℹ️ açık --store-builds verildi (eski sözleşme, tarih istemez): {STORE_RECORD_REL} "
                             f"ağaçta var ama kayıt okunmadı")
        elif auto:
            store, secondary, read_date, notes = read_store_source(root, os.environ)
    except (Unreadable, OSError) as e:
        print(f"⛔ sürüm bekçisi okunamadı: {e} — yeşil SAYILMAZ")
        return 2
    for line in notes:
        print(line)
    bad = violations(version, build, releases, store, candidate=candidate)
    for extra in secondary:  # ikincil kaynak yalnız çıtayı yükseltir; eksikliği tamamlamak onun işi değil
        bad += [m for m in store_violations(build, extra, False) if m not in bad]
    if read_date is not None:
        stale = freshness_violation(read_date)
        if stale:
            bad.append(stale)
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
