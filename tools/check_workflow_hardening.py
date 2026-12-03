#!/usr/bin/env python3
"""CI sertleştirme bekçisi (OST-089 · DEN-GV-21/22/23/24/34).

    python3 tools/check_workflow_hardening.py            # kapı: gevşeme = KIRMIZI
    python3 tools/check_workflow_hardening.py --root DIR  # başka bir ağaç (sabotaj/öz-test)

Neden: `.github/workflows/` bir kez sertleştirilip sonra sessizce gevşeyebilir (yeni iş akışı
`permissions:` yazmaz, bir eylem etikete döner, çalışmayan bir `if:` eklenir). Bu bekçi kuralı
YAZIYLA sabitler; her PR'da `run_gates.sh --set py` içinde koşar.

KURALLAR (her `.github/workflows/*.yml` için; yorum satırları sayılmaz):
  1. Dosya düzeyinde `permissions:` bloğu var ve YALNIZ `: read` değerleri taşır (varsayılan en az
     yetki). Hiçbir yerde (iş düzeyi dahil) `: write` / `write-all` yok.
  2. Her `uses:` yerel (`./…`) ya da `sahip/depo[/yol]@<40 karakterli küçük harfli onaltılık SHA>`
     (etiket ve dal KABUL EDİLMEZ: etiket sonradan başka commit'e taşınabilir; kaynak sürümü
     satır sonu yorumuna yazılır).
  3. `runs-on:` değeri `-latest` ile bitmez (koşucu görüntüsü sürüme sabit).
  4. Adım düzeyinde `if:` içinde `env.X` varsa X iş (ya da dosya) düzeyi `env:`de tanımlıdır:
     aynı adımın kendi `env:`i kendi `if:`inde GÖRÜNMEZ (adım hiç koşmaz, sessizce atlanır).
Depo dosyaları:
  5. `.github/dependabot.yml` (version 2, `github-actions` ekosistemi, her giriş `schedule`lı),
     `.github/CODEOWNERS` (yalnız `@tutamaç` sahipleri; e-posta yok), `SECURITY.md` (e-posta yok),
     `.gitleaks.toml`, `osv-scanner.toml`.
  6. `.gitleaks.toml`: her muafiyet (`allowlist`) bir `description` taşır (gerekçesiz muafiyet yok).
     `osv-scanner.toml`: her `[[IgnoredVulns]]` `id` + `effectiveUntil` + dolu `reason` taşır
     (süresiz ve gerekçesiz muafiyet yok).
  7. `.github/workflows/security.yml`: osv-scanner ve gitleaks koşar, indirilen ikili SHA-256 ile
     doğrulanır (`sha256sum -c`), gitleaks tam geçmişi görür (`fetch-depth: 0`).

BİLİNEN SINIR (bilinçli kabul): bekçi YAML'ı satır kalıbıyla okur (PyYAML bağımlılığı yok);
alışılmadık biçimlendirme (akış-stili `{}` eşlemeler, çok satırlı `uses:`) tanınmayabilir ve bu
durumda kural KIRMIZI verir (sessiz geçmez). Depo AYARLARI (dal koruması, özel güvenlik bildirimi,
Dependabot güvenlik güncellemeleri) bu dosyada denetlenemez; bunlar depo sahibinin işidir.
"""
import argparse
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

SHA40 = re.compile(r"^[0-9a-f]{40}$")
USES = re.compile(r"^\s*(?:-\s+)?uses:\s*(\S+)")
ENV_REF = re.compile(r"\benv\.([A-Za-z_][A-Za-z0-9_]*)")
EMAIL = re.compile(r"[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+\.[A-Za-z0-9.-]+")
OWNER = re.compile(r"^@[A-Za-z0-9-]+(/[A-Za-z0-9_-]+)?$")


def code_lines(text):
    """(satır_no, satır) — tam yorum satırları atılır (komut sayılmaz)."""
    return [(i, l) for i, l in enumerate(text.splitlines(), 1)
            if l.strip() and not l.lstrip().startswith("#")]


def indent_of(line):
    return len(line) - len(line.lstrip(" "))


def block_after(lines, idx, parent_indent):
    """lines[idx] bir `anahtar:` satırıdır; altındaki (daha derin girintili) satırlar."""
    out = []
    for j in range(idx + 1, len(lines)):
        n, l = lines[j]
        if indent_of(l) <= parent_indent:
            break
        out.append((n, l))
    return out


def top_permissions(lines):
    """Dosya düzeyi `permissions:` → (var_mı, [(no, satır)]); satır içi değer de döner."""
    for k, (n, l) in enumerate(lines):
        m = re.match(r"^permissions:\s*(.*)$", l)
        if m:
            inline = m.group(1).split("#")[0].strip()
            return True, inline, block_after(lines, k, 0)
    return False, "", []


def env_names(lines, idx, key_indent):
    """`env:` satırının (idx) altındaki anahtar adları."""
    names = set()
    for _, l in block_after(lines, idx, key_indent):
        m = re.match(r"^\s*([A-Za-z_][A-Za-z0-9_]*)\s*:", l)
        if m and indent_of(l) == key_indent + 2:
            names.add(m.group(1))
    return names


def check_workflow(rel, text):
    """Tek iş akışı dosyası için sorun listesi [(yer, ileti)]."""
    problems = []
    lines = code_lines(text)

    has_perm, inline, body = top_permissions(lines)
    if not has_perm:
        problems.append((rel, "dosya düzeyi `permissions:` yok (varsayılan GITHUB_TOKEN yetkisi geniş kalır)"))
    elif inline and inline not in ("{}",):
        problems.append((rel, f"`permissions: {inline}` satır içi: blok biçimi (`contents: read`) gerekir"))
    else:
        vals = []
        for n, l in body:
            m = re.match(r"^\s*([a-z-]+)\s*:\s*(\S+)", l)
            if m:
                vals.append((n, m.group(1), m.group(2)))
        for n, k, v in vals:
            if v != "read" and v != "none":
                problems.append((f"{rel}:{n}", f"dosya düzeyi izin `{k}: {v}` (yalnız read/none)"))
        if not inline and not any(k == "contents" and v == "read" for _, k, v in vals):
            problems.append((rel, "`permissions:` altında `contents: read` yok"))

    for n, l in lines:
        if re.match(r"^\s+[a-z-]+\s*:\s*write\s*(#.*)?$", l):
            problems.append((f"{rel}:{n}", f"yazma izni `{l.strip()}` (muafiyet yok)"))
        if re.search(r"\bwrite-all\b", l):
            problems.append((f"{rel}:{n}", "`write-all` izni"))

    for n, l in lines:
        m = USES.match(l)
        if not m:
            continue
        spec = m.group(1).strip("'\"").split("#")[0]
        if spec.startswith("./"):
            continue
        if spec.startswith("docker://"):
            if "@sha256:" not in spec:
                problems.append((f"{rel}:{n}", f"`{spec}` özet (sha256) ile sabit değil"))
            continue
        if "@" not in spec or not SHA40.match(spec.rsplit("@", 1)[1]):
            problems.append((f"{rel}:{n}", f"`uses: {spec}` 40 karakterli SHA ile sabit değil (etiket/dal yasak)"))

    for n, l in lines:
        m = re.match(r"^\s*runs-on:\s*(\S+)", l)
        if m and m.group(1).strip("'\"").endswith("-latest"):
            problems.append((f"{rel}:{n}", f"`runs-on: {m.group(1)}` sürüme sabit değil"))

    # (4) adım `if:` ↔ env görünürlüğü
    file_env = set()
    for k, (n, l) in enumerate(lines):
        if re.match(r"^env:\s*$", l):
            file_env |= env_names(lines, k, 0)
    job_start = None
    for k, (n, l) in enumerate(lines):
        if re.match(r"^jobs:\s*$", l):
            job_start = k
            break
    if job_start is not None:
        jobs = []  # (iş_adı, [(no, satır)])
        cur = None
        for n, l in lines[job_start + 1:]:
            if indent_of(l) == 2 and re.match(r"^  [A-Za-z0-9_-]+:\s*$", l):
                cur = (l.strip().rstrip(":"), [])
                jobs.append(cur)
            elif cur is not None:
                cur[1].append((n, l))
        for job, jl in jobs:
            job_env = set(file_env)
            for k, (n, l) in enumerate(jl):
                if indent_of(l) == 4 and re.match(r"^    env:\s*$", l):
                    job_env |= env_names(jl, k, 4)
            steps, step = [], None
            for n, l in jl:
                if indent_of(l) == 6 and l.lstrip().startswith("- "):
                    step = []
                    steps.append(step)
                if step is not None:
                    step.append((n, l))
            for st in steps:
                own_env, cond = set(), None
                for k, (n, l) in enumerate(st):
                    body = l.lstrip()
                    if body.startswith("- "):
                        body = body[2:]
                    if re.match(r"^env:\s*$", body) and indent_of(l) == 8:
                        own_env |= env_names(st, k, 8)
                    if re.match(r"^if:", body):
                        cond = (n, body)
                if cond:
                    for name in ENV_REF.findall(cond[1]):
                        if name in own_env and name not in job_env:
                            problems.append((f"{rel}:{cond[0]}",
                                             f"`if:` `env.{name}` okuyor ama `{name}` yalnız bu adımın `env:`inde "
                                             f"tanımlı (iş/dosya düzeyine taşı; aksi hâlde adım hep atlanır)"))
    return problems


def toml_blocks(text, header):
    """`[[header]]` bloklarının gövdeleri (sonraki `[` satırına dek)."""
    out, cur = [], None
    for l in text.splitlines():
        s = l.strip()
        if s.startswith("#"):
            continue
        if re.match(r"^\[\[?[^\]]+\]\]?$", s):
            cur = [] if s == f"[[{header}]]" else None
            if cur is not None:
                out.append(cur)
            continue
        if cur is not None:
            cur.append(s)
    return out


def check_repo_files(root):
    problems = []

    def read(rel):
        p = root / rel
        return p.read_text(encoding="utf-8") if p.is_file() else None

    dep = read(".github/dependabot.yml")
    if dep is None:
        problems.append((".github/dependabot.yml", "yok"))
    else:
        if not re.search(r"^version:\s*2\s*$", dep, re.M):
            problems.append((".github/dependabot.yml", "`version: 2` yok"))
        if not re.search(r'package-ecosystem:\s*["\']?github-actions["\']?\s*$', dep, re.M):
            problems.append((".github/dependabot.yml", "`github-actions` ekosistemi yok (SHA pinleri çürür)"))
        n_eco = len(re.findall(r"package-ecosystem:", dep))
        n_sched = len(re.findall(r"^\s+schedule:\s*$", dep, re.M))
        if n_sched < n_eco:
            problems.append((".github/dependabot.yml", f"{n_eco} ekosistemin {n_sched} tanesinde `schedule` var"))

    co = read(".github/CODEOWNERS")
    if co is None:
        problems.append((".github/CODEOWNERS", "yok"))
    else:
        rules = [l for l in co.splitlines() if l.strip() and not l.lstrip().startswith("#")]
        if not rules:
            problems.append((".github/CODEOWNERS", "kural satırı yok"))
        for l in rules:
            owners = l.split("#")[0].split()[1:]
            if not owners:
                problems.append((".github/CODEOWNERS", f"sahipsiz kural: `{l.strip()}`"))
            for o in owners:
                if not OWNER.match(o):
                    problems.append((".github/CODEOWNERS", "sahip `@tutamaç` olmalı (e-posta/ad yok)"))

    sec = read("SECURITY.md")
    if sec is None:
        problems.append(("SECURITY.md", "yok"))
    elif EMAIL.search(sec):
        problems.append(("SECURITY.md", "e-posta adresi var (rol/GitHub kanalı kullanılır)"))

    gl = read(".gitleaks.toml")
    if gl is None:
        problems.append((".gitleaks.toml", "yok"))
    else:
        live = "\n".join(l for l in gl.splitlines() if not l.strip().startswith("#"))
        n_allow = len(re.findall(r"^\s*\[\[?[^\]\n]*allowlist[^\]\n]*\]\]?\s*$", live, re.M | re.I))
        n_desc = len(re.findall(r"^\s*description\s*=\s*\"[^\"\n]{8,}\"", live, re.M))
        if n_allow and n_desc < n_allow:
            problems.append((".gitleaks.toml", f"{n_allow} muafiyet tablosundan {n_desc} tanesinde gerekçe (description) var"))

    osv = read("osv-scanner.toml")
    if osv is None:
        problems.append(("osv-scanner.toml", "yok"))
    else:
        for blk in toml_blocks(osv, "IgnoredVulns"):
            body = "\n".join(blk)
            vid = re.search(r'^id\s*=\s*"([^"]+)"', body, re.M)
            who = vid.group(1) if vid else "?"
            if not vid:
                problems.append(("osv-scanner.toml", "IgnoredVulns girişinde `id` yok"))
            if not re.search(r"^effectiveUntil\s*=\s*\d{4}-\d{2}-\d{2}", body, re.M):
                problems.append(("osv-scanner.toml", f"{who}: `effectiveUntil` (süreli muafiyet) yok"))
            if not re.search(r'^reason\s*=\s*"[^"\n]{20,}"', body, re.M):
                problems.append(("osv-scanner.toml", f"{who}: dolu `reason` (≥20 karakter) yok"))

    sy = read(".github/workflows/security.yml")
    if sy is None:
        problems.append((".github/workflows/security.yml", "yok (osv + gitleaks CI'da değil)"))
    else:
        live = "\n".join(l for _, l in code_lines(sy))
        for need, why in ((r"osv-scanner\s+scan\s+(-r|--recursive)\b", "osv-scanner koşmuyor (`osv-scanner scan -r`)"),
                          (r"gitleaks\s+(git|detect)\b", "gitleaks koşmuyor (`gitleaks git`)"),
                          (r"sha256sum\s+-c", "indirilen ikili SHA-256 ile doğrulanmıyor"),
                          (r"fetch-depth:\s*0\b", "gitleaks tam geçmişi görmüyor (fetch-depth: 0 yok)")):
            if not re.search(need, live):
                problems.append((".github/workflows/security.yml", why))
    return problems


def scan(root):
    problems = []
    wf = root / ".github" / "workflows"
    files = sorted(wf.glob("*.yml")) + sorted(wf.glob("*.yaml")) if wf.is_dir() else []
    if not files:
        problems.append((".github/workflows", "iş akışı dosyası yok"))
    for p in files:
        problems += check_workflow(p.relative_to(root).as_posix(), p.read_text(encoding="utf-8"))
    problems += check_repo_files(root)
    return problems, [p.relative_to(root).as_posix() for p in files]


def main(argv):
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--root", type=Path, default=ROOT)
    args = ap.parse_args(argv)
    problems, files = scan(args.root)
    if problems:
        print(f"⛔ CI sertleştirme bekçisi: {len(problems)} sorun")
        for where, msg in problems:
            print(f"  - {where}: {msg}")
        return 1
    print(f"✅ CI sertleştirme bekçisi: {len(files)} iş akışı (permissions read, 40-SHA pin, sürüme sabit koşucu, "
          f"görünür env) + dependabot/CODEOWNERS/SECURITY.md/gitleaks/osv muafiyetleri gerekçeli")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
