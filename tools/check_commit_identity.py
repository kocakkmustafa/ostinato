#!/usr/bin/env python3
"""Commit kimliği kapısı (OST-280 · KARAR H-54).

    python3 tools/check_commit_identity.py --base <base.sha> --head <head.sha>

Kural: PR'ın GETİRDİĞİ her commit'in (`base..head`) yazar VE işleyen e-posta adresi izinli listede
olmalı; değilse çıkış 1 (KIRMIZI). Liste: `.github/commit-kimligi-izinli.txt`
    # yorum
    <rol> <adres>        rol = yazar | isleyen | ikisi
Liste kişisel adres taşıyamaz: her adres `…@users.noreply.github.com`, tam `noreply@github.com` ya da tam
`noreply@anthropic.com` olmalı; başka biçim listeyi geçersiz kılar (KIRMIZI).
One case passes without a list entry: the AUTHOR of a merge commit that GitHub itself made (committer
`noreply@github.com`, for example "Update branch") may be a personal GitHub no-reply address,
`<login>@users.noreply.github.com` or `<id>+<login>@users.noreply.github.com`. Bot logins (`name[bot]`) are not of
this form. The same author on any other commit needs the list.

Tasarım (bilinçli):
  * VAR OLAN GEÇMİŞE BAKMAZ: yalnız `base..head` (PR tabanından erişilebilen commit'ler dışarıda).
  * Liste PR TABANINDAN okunur (`git show <base>:<liste>`): PR kendi listesini gevşetemez. Tabanda
    dosya YOKSA (önyükleme: kapının eklendiği PR) çalışma ağacındaki liste kullanılır ve günlüğe
    "ÖNYÜKLEME" yazılır.
  * Birleşim commit'leri (PR içinde main birleşimi) aralığa girer ve KENDİ yazar/işleyeniyle denetlenir.
  * `Co-Authored-By` satırları okunmaz (kimlik sayılmaz).
  * Hata (çözülemeyen ref, git hatası, geçersiz liste) sessiz geçmez: çıkış 1.
BİLİNEN SINIR: pull_request işinde iş akışı ve betik PR başından koşar; PR kapıyı kendi içinde değiştirebilir.
Bunu kural seti (zorunlu kontrol) ve gözden geçiren karşılar; burada denetlenmez.
"""
import argparse
import re
import subprocess
import sys

LIST_PATH = ".github/commit-kimligi-izinli.txt"
ROLES = ("yazar", "isleyen", "ikisi")
ADDR_OK = re.compile(r"^[^@\s]+@users\.noreply\.github\.com$|^noreply@github\.com$|^noreply@anthropic\.com$")
GITHUB_COMMITTER = "noreply@github.com"
# Whole-address match only (fullmatch). A GitHub login is letters, digits and hyphens, at most 39, no leading hyphen.
PERSONAL_NOREPLY = re.compile(r"(?:[0-9]+\+)?[a-z0-9][a-z0-9-]{0,38}@users\.noreply\.github\.com")
REF_OK = re.compile(r"^[0-9A-Za-z][0-9A-Za-z._/^~@{}-]*$")


class Kirmizi(Exception):
    """Kapı KIRMIZI: ileti kullanıcıya gösterilir."""


def parse_list(text):
    """Liste metni → {adres: {'yazar'?, 'isleyen'?}}. Geçersiz satır/adres → Kirmizi."""
    allowed = {}
    problems = []
    for no, raw in enumerate(text.splitlines(), 1):
        line = raw.split("#", 1)[0].strip()
        if not line:
            continue
        parts = line.split()
        if len(parts) != 2 or parts[0] not in ROLES:
            problems.append(f"satır {no}: `<rol> <adres>` bekleniyor (rol: {'|'.join(ROLES)})")
            continue
        role, addr = parts[0], parts[1].lower()
        if not ADDR_OK.match(addr):
            problems.append(f"satır {no}: adres noreply biçiminde değil (kişisel adres yasak)")
            continue
        roles = allowed.setdefault(addr, set())
        roles.update(("yazar", "isleyen") if role == "ikisi" else (role,))
    if problems:
        raise Kirmizi("izinli liste geçersiz: " + "; ".join(problems))
    if not allowed:
        raise Kirmizi("izinli liste boş: hiçbir kimlik izinli değil")
    return allowed


def git(args, cwd):
    p = subprocess.run(["git", *args], cwd=cwd, capture_output=True, text=True)
    if p.returncode != 0:
        raise Kirmizi(f"git {' '.join(args[:2])} hata verdi: {p.stderr.strip().splitlines()[-1] if p.stderr.strip() else p.returncode}")
    return p.stdout


def read_list(base, cwd, list_path=LIST_PATH):
    """Listeyi PR TABANINDAN oku; tabanda yoksa ÖNYÜKLEME (çalışma ağacı)."""
    p = subprocess.run(["git", "cat-file", "-e", f"{base}:{list_path}"], cwd=cwd, capture_output=True, text=True)
    if p.returncode == 0:
        return git(["show", f"{base}:{list_path}"], cwd), "taban"
    try:
        with open(f"{cwd}/{list_path}", encoding="utf-8") as f:
            return f.read(), "ÖNYÜKLEME"
    except OSError:
        raise Kirmizi(f"izinli liste ne tabanda ne çalışma ağacında var: {list_path}")


def commits_in_range(base, head, cwd):
    for name, ref in (("base", base), ("head", head)):
        if not REF_OK.match(ref or ""):
            raise Kirmizi(f"{name} geçersiz: {ref!r}")
        git(["rev-parse", "--verify", "--quiet", f"{ref}^{{commit}}"], cwd)
    out = git(["log", "--format=%H%x09%ae%x09%ce%x09%P", f"{base}..{head}"], cwd)
    rows = []
    for line in out.splitlines():
        sha, ae, ce, parents = line.split("\t")
        rows.append((sha, ae.strip().lower(), ce.strip().lower(), len(parents.split()) > 1))
    return rows


def violations(rows, allowed):
    bad = []
    for sha, ae, ce, *merge in rows:
        github_merge = merge == [True] and ce == GITHUB_COMMITTER and PERSONAL_NOREPLY.fullmatch(ae)
        if "yazar" not in allowed.get(ae, ()) and not github_merge:
            bad.append((sha, "yazar", ae))
        if "isleyen" not in allowed.get(ce, ()):
            bad.append((sha, "işleyen", ce))
    return bad


def run(base, head, cwd="."):
    text, kaynak = read_list(base, cwd)
    allowed = parse_list(text)
    rows = commits_in_range(base, head, cwd)
    print(f"commit-kimligi: liste kaynağı = {kaynak} · {len(allowed)} izinli adres · {len(rows)} commit ({base[:12]}..{head[:12]})")
    bad = violations(rows, allowed)
    for sha, rol, addr in bad:
        print(f"⛔ {sha[:12]} {rol} adresi izinli listede değil: {addr}")
    if bad:
        print(f"⛔ commit kimliği KIRMIZI: {len({b[0] for b in bad})} commit, {len(bad)} ihlal")
        return 1
    print("✅ commit kimliği TEMİZ")
    return 0


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--base", required=True)
    ap.add_argument("--head", required=True)
    ap.add_argument("--repo", default=".")
    a = ap.parse_args(argv)
    try:
        return run(a.base, a.head, a.repo)
    except Kirmizi as e:
        print(f"⛔ commit kimliği KIRMIZI: {e}")
        return 1


if __name__ == "__main__":
    sys.exit(main())
