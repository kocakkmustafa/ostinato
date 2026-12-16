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
  8. (OST-269, karar H-45) Pub önbelleği (`actions/cache`, `path`inde `.pub-cache`/`PUB_CACHE`) adımında
     `restore-keys` YOK: önek yedeği eski önbelleği geri yükler; Core (motion-core) git pin'i değişince
     yeni pin orada bulunmaz ve `flutter pub get --enforce-lockfile` çıkış 65 verir. Yalnız kilit özetleri
     birebir aynıysa (tam anahtar) geri yüklenir. Pub'la ilgisiz önbellekler (ör. rust-hook-*) bu kuralın dışındadır.
  9. (OST-267) Gradle önbelleği (`actions/cache`, `path`inde `.gradle`) adımında `restore-keys` YOK (aynı ders: önek
     yedeği bayat bağımlılık geri yükler); `key` Gradle sarmalayıcı özelliklerini, `pubspec.lock`'u, `*.gradle.kts`'yi ve
     (iş akışında varsa) Flutter sürümünü kapsar; `android-release-build` işi böyle bir adım taşır.
 10. (OST-267 + EK ŞART) `tools/ci_net_retry.py` YALNIZ salt bağımlılık çözme (ön-çözme, `ciResolveAll`) adımında kullanılır;
     appbundle/derleme/test komutları (flutter build/test, :app:…, assemble*, bundle*) bu sarmalayıcıyla SARILMAZ:
     yeniden deneme test ya da derleme kırmızısını yeşile çeviremesin.
 11. (OST-256 a, KARAR H-41/H-50) HER işin (PR'da koşmayan `mut-a` dahil) iş düzeyinde TEK `name:` satırı var; değeri
     tırnaksız, iş anahtarına EŞİT ve `[a-z0-9][a-z0-9-]{0,23}` biçimli: görünen kontrol adı bilet/sürüm/boşluk
     taşımaz, ad değişince zorunlu-kontrol bağlamı kırılmaz. Adım düzeyi `- name:` iş adı SAYILMAZ; `jobs:` altında
     tanınmayan iş anahtarı biçimi (ör. tırnaklı) kırmızıdır. Açıklayıcı metin iş üstüne YAML yorumu olarak yazılır.
Depo dosyaları:
  5. `.github/dependabot.yml` (version 2, `github-actions` ekosistemi, her giriş `schedule`lı),
     `.github/CODEOWNERS` (yalnız `@tutamaç` sahipleri; e-posta yok), `SECURITY.md` (e-posta yok),
     `.gitleaks.toml`, `osv-scanner.toml`.
  6. `.gitleaks.toml`: her muafiyet (`allowlist`) bir `description` taşır (gerekçesiz muafiyet yok).
     (OST-272, H-51) Muafiyet sayısı TAM 1 ve alanları sabit: kök `[[allowlists]]`, `condition = "AND"`,
     `targetRules = ["generic-api-key"]`, `paths = ['^assets/l10n/[^/]+\\.json$']`, `regexTarget = "secret"`,
     `regexes = ['^[0-9a-f]{16}$']`; başka alan/bölüm yok, `extend` yalnız `useDefault = true`. Genişletme = KIRMIZI.
     `osv-scanner.toml`: her `[[IgnoredVulns]]` `id` + `effectiveUntil` + dolu `reason` taşır
     (süresiz ve gerekçesiz muafiyet yok).
  7. `.github/workflows/security.yml`: osv-scanner ve gitleaks koşar, indirilen ikili SHA-256 ile
     doğrulanır (`sha256sum -c`), gitleaks tam geçmişi görür (`fetch-depth: 0`).

Her iş akışında ayrıca YASAK kalıplar (FORBIDDEN): `pull_request_target`, `continue-on-error`,
`|| true`, `if: false`, `| sh`, `*-latest`, herhangi bir `: write`. `runs-on` düz ve sürüme sabit bir
etiket olmalı (liste/matris/ifade yok). TOML muafiyetleri gerçek TOML ayrıştırmasıyla okunur;
`PackageOverrides` ve `.gitleaksignore` yasak; muafiyet süresi en çok MAX_EXEMPTION_DAYS gün.
YAML geçerliliği: PyYAML kuruluysa gerçek ayrıştırma, her durumda tırnaksız `name:` içinde `: `
sezgisi (GitHub geçersiz YAML'ı reddeder ve iş akışı hiç koşmaz).

BİLİNEN SINIR (bilinçli kabul): iş akışı yapısı (adım `if:` ↔ `env:`, `permissions:` bloğu) satır
kalıbıyla okunur, tam YAML ağacıyla değil; PyYAML yoksa yalnız yukarıdaki sezgiler geçerliliği sınar.
`# gitleaks:allow` satır içi yorumları ve `curl` ile indirilen ikilinin SHA-256'sının DOĞRU olup
olmadığı burada denetlenmez (özet, yükseltmede elle tazelenir). Depo AYARLARI (dal koruması, özel
güvenlik bildirimi, Dependabot güvenlik güncellemeleri) denetlenemez; bunlar depo sahibinin işidir.
"""
import argparse
import datetime
import json
import re
import sys
import tomllib
from pathlib import Path

try:  # PyYAML varsa iş akışları gerçekten ayrıştırılır; yoksa aşağıdaki sezgiler yine koşar.
    import yaml
except ImportError:  # pragma: no cover - ortam bağımlı
    yaml = None

ROOT = Path(__file__).resolve().parent.parent

#: muafiyet süresi üst sınırı (gün): "süreli" muafiyet fiilen süresiz olmasın (karar H-21: ≤ 14 gün).
MAX_EXEMPTION_DAYS = 14
#: SERT TAVAN (karar H-21, Orchestration): hiçbir osv muafiyeti bu tarihten sonrasına yazılamaz.
#: Uzatma YALNIZ Orchestration kararıyla; o zaman bu sabit (ve gerekçesi) değişir.
EXEMPTION_HARD_CAP = datetime.date(2026, 12, 17)
#: tek tek danışma kimliği: GHSA-xxxx-xxxx-xxxx ya da CVE-YYYY-N (joker/önek yok).
ADVISORY_ID = re.compile(r"^(GHSA(-[0-9a-z]{4}){3}|CVE-\d{4}-\d{4,})$")
REASON_PKG = re.compile(r"\bpaket=([A-Za-z0-9_.-]+):([A-Za-z0-9_.-]+)@([A-Za-z0-9_.+-]+)")
REASON_TICKET = re.compile(r"\bbilet=(OST-\d+)\b")

SHA40 = re.compile(r"^[0-9a-f]{40}$")
#: `uses:` anahtarı satır başında (`- uses:`) ya da akış eşlemesinde (`{ uses: … }`), tırnaklı da olabilir.
USES = re.compile(r"""(?:^\s*(?:-\s+)?|[{,]\s*)['"]?uses['"]?\s*:\s*['"]?([^\s'",}]+)""")
#: tüm iş akışlarında YASAK kalıplar (kapıyı yumuşatma / ek saldırı yüzeyi).
FORBIDDEN = (
    (re.compile(r"\bpull_request_target\b"), "`pull_request_target` (güvenilmeyen PR koduna yazma yetkisi)"),
    (re.compile(r"continue-on-error\s*:\s*(?!false\b)\S"), "`continue-on-error`"),
    (re.compile(r"\|\|\s*true\b"), "`|| true`"),
    (re.compile(r"^\s*if\s*:\s*false\s*$"), "`if: false`"),
    (re.compile(r"\|\s*(ba|z)?sh\b"), "boru ile kabuğa (`| sh`) komut besleme"),
    (re.compile(r"\b[a-z0-9]+-latest\b"), "`*-latest` koşucu etiketi"),
    (re.compile(r"""(?:^|[\s{,])['"]?[a-z-]+['"]?\s*:\s*['"]?write(?:-all)?['"]?\s*(?:[,}#]|$)"""), "yazma izni (`: write`)"),
)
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


#: pub önbelleği yolu: `~/.pub-cache`, `~/.pub-cache/`, `$PUB_CACHE` (büyük/küçük harf fark etmez).
PUB_CACHE_PATH = re.compile(r"pub[-_]cache", re.IGNORECASE)
PATH_KEY = re.compile(r"""(?:^|[\s{,])['"]?path['"]?\s*:\s*(.*)$""")
RESTORE_KEYS_KEY = re.compile(r"""(?:^|[\s{,])['"]?restore-keys['"]?\s*:""")


def steps_of(lines):
    """Her `steps:` listesinin adımları: [[(no, satır), …], …] (yorum satırları `lines`ta zaten yok)."""
    out = []
    for k, (n, l) in enumerate(lines):
        if re.match(r"^\s*steps\s*:\s*$", l):
            base = indent_of(l)
            item_indent, step = None, None
            for m, s in block_after(lines, k, base):
                if item_indent is None and s.lstrip().startswith("- "):
                    item_indent = indent_of(s)
                if item_indent is not None and indent_of(s) == item_indent and s.lstrip().startswith("- "):
                    step = []
                    out.append(step)
                if step is not None:
                    step.append((m, s))
    return out


def pub_cache_restore_keys(rel, lines):
    """Kural 8: pub önbelleği adımında `restore-keys` → [(yer, ileti)]."""
    problems = []
    for step in steps_of(lines):
        if not any(re.search(r"\buses\s*:\s*['\"]?actions/cache\b", s) for _, s in step):
            continue
        pub = False
        for k, (_, s) in enumerate(step):
            m = PATH_KEY.search(s)
            if not m:
                continue
            value = [m.group(1)]
            value += [t for _, t in block_after(step, k, indent_of(s))]  # `path: |` blok değeri
            if PUB_CACHE_PATH.search("\n".join(value)):
                pub = True
        if not pub:
            continue
        for n, s in step:
            if RESTORE_KEYS_KEY.search(re.sub(r"\s#.*$", "", s)):
                problems.append((f"{rel}:{n}",
                                 "pub önbelleği adımında `restore-keys` yedeği yasak (OST-269/H-45): önek yedeği eski "
                                 "~/.pub-cache'i geri yükler, Core git pin'i değişince `pub get --enforce-lockfile` "
                                 "çıkış 65 verir; yalnız tam anahtar (kilit özetleri birebir aynı) geri yükler"))
    return problems


GRADLE_PATH = re.compile(r"\.gradle\b")
FLUTTER_VERSION = re.compile(r"""flutter-version\s*:\s*['"]?([0-9][^\s'"#]*)""")
KEY_KEY = re.compile(r"""(?:^|[\s{,])['"]?key['"]?\s*:\s*(.*)$""")


def _cache_steps(lines, path_rx):
    """`actions/cache` adımları (yolu path_rx'e uyan): [[(no, satır), …], …]."""
    out = []
    for step in steps_of(lines):
        if not any(re.search(r"\buses\s*:\s*['\"]?actions/cache\b", s) for _, s in step):
            continue
        for k, (_, s) in enumerate(step):
            m = PATH_KEY.search(s)
            if m and path_rx.search("\n".join([m.group(1)] + [t for _, t in block_after(step, k, indent_of(s))])):
                out.append(step)
                break
    return out


def gradle_cache(rel, lines):
    """Kural 9: Gradle önbelleği — yedek yok, anahtar kapsamı tam, android işinde var → [(yer, ileti)]."""
    problems = []
    versions = [m.group(1) for _, l in lines for m in [FLUTTER_VERSION.search(l)] if m]
    for step in _cache_steps(lines, GRADLE_PATH):
        for n, s in step:
            if RESTORE_KEYS_KEY.search(re.sub(r"\s#.*$", "", s)):
                problems.append((f"{rel}:{n}", "Gradle önbelleği adımında `restore-keys` yedeği yasak (OST-267): önek "
                                 "yedeği bayat bağımlılık geri yükler; yalnız tam anahtar geri yükler"))
        key = " ".join(m.group(1) for _, s in step for m in [KEY_KEY.search(s)] if m)
        where = f"{rel}:{step[0][0]}"
        for need, why in (("gradle-wrapper.properties", "Gradle sürümü"), ("pubspec.lock", "bağımlılık kilidi"),
                          (".gradle.kts", "`*.gradle.kts` derleme betikleri")):
            if need not in key:
                problems.append((where, f"Gradle önbelleği `key`i `{need}` ({why}) kapsamıyor: bayat önbellek yeni "
                                 "sürümde yanlış geri yüklenir"))
        for v in versions[:1]:
            if v not in key:
                problems.append((where, f"Gradle önbelleği `key`i Flutter sürümünü (`{v}`) içermiyor: SDK değişince "
                                 "önbellek tazelenmez"))
    for k, (n, l) in enumerate(lines):
        if re.match(r"^  android-release-build:\s*$", l):
            if not _cache_steps(block_after(lines, k, 2), GRADLE_PATH):
                problems.append((f"{rel}:{n}", "`android-release-build` işinde Gradle önbellek adımı yok (OST-267)"))
    return problems


#: Derleme/test komut kalıpları: `ci_net_retry` ile AYNI adımda bulunamaz.
BUILD_OR_TEST = re.compile(r"flutter\s+(?:build|test)\b|appbundle|:app:|\bassemble\w*|\bbundle\w*|testDebugUnitTest|"
                           r"\bconnectedAndroidTest\b")


RESOLVE_COMMAND = re.compile(r"python3 tools/ci_net_retry\.py -- android/gradlew -p android "
                             r"-I \.\./tools/ci_resolve_all\.init\.gradle\.kts ciResolveAll --console=plain")


def ci_net_retry_scope(rel, lines):
    """Kural 10: `ci_net_retry` yalnız `ciResolveAll` ön-çözme adımında; derleme/test adımında YOK → [(yer, ileti)]."""
    problems = []
    for step in steps_of(lines):
        body = "\n".join(re.sub(r"\s#.*$", "", s) for _, s in step)
        if "ci_net_retry" not in body:
            continue
        where = f"{rel}:{step[0][0]}"
        # İzin listesi: sarılan komut TAM bu çözme komutudur (ek hedef/sözcük yok: `ciResolveAll build` vb. geçmez).
        for line in body.splitlines():
            if "ci_net_retry" in line and not RESOLVE_COMMAND.fullmatch(line.strip()):
                problems.append((where, "`ci_net_retry` yalnız ön-çözme komutunu sarar: tam olarak "
                                 "`python3 tools/ci_net_retry.py -- android/gradlew -p android -I "
                                 "../tools/ci_resolve_all.init.gradle.kts ciResolveAll --console=plain` (ek hedef/sözcük yok)"))
        if "ciResolveAll" not in body:
            problems.append((where, "`ci_net_retry` yalnız ön-çözme adımında (`ciResolveAll`) kullanılır; bu adım "
                             "ön-çözme değil (yeniden deneme derleme/test kırmızısını yeşile çevirmemeli)"))
        if BUILD_OR_TEST.search(body):
            problems.append((where, "`ci_net_retry` appbundle/derleme/test komutunu SARAMAZ; yalnız ön-çözme adımında "
                             "kullanılır (yeniden deneme kırmızıyı yeşile çevirmemeli)"))
    return problems


#: Sabit kısa iş adı: küçük harf/rakam/tire, en çok 24 karakter (görünen ad = iş anahtarı; bilet/sürüm/boşluk yok).
JOB_NAME = re.compile(r"^[a-z0-9][a-z0-9-]{0,23}$")
JOB_KEY_LINE = re.compile(r"^  ([A-Za-z0-9_-]+):\s*$")
JOB_NAME_LINE = re.compile(r"^    name:(?:\s+(.*))?$")


def _job_blocks(lines):
    """`jobs:` altındaki işler: ([(anahtar, [(no, satır)])], [(no, tanınmayan iş düzeyi satırı)])."""
    start = next((k for k, (_, l) in enumerate(lines) if re.match(r"^jobs:\s*$", l)), None)
    jobs, unknown, cur = [], [], None
    if start is None:
        return jobs, unknown
    for n, l in lines[start + 1:]:
        if indent_of(l) == 0:
            break  # `jobs:` bitti (sonraki üst düzey anahtar)
        if indent_of(l) == 2:
            m = JOB_KEY_LINE.match(l)
            if m:
                cur = (m.group(1), [])
                jobs.append(cur)
            else:
                cur = None
                unknown.append((n, l.strip()))
        elif cur is not None:
            cur[1].append((n, l))
    return jobs, unknown


def job_names(text):
    """{iş_anahtarı: [ham `name:` değerleri]} — yalnız iş düzeyi (4 boşluk) `name:`; adım/iç içe `name:` sayılmaz."""
    out = {}
    jobs, _ = _job_blocks(code_lines(text))
    for key, body in jobs:
        out[key] = [re.sub(r"\s#.*$", "", m.group(1) or "").strip()
                    for _, l in body if indent_of(l) == 4 for m in [JOB_NAME_LINE.match(l)] if m]
    return out


def job_name_problems(rel, text):
    """Kural 11 (OST-256 a, H-41/H-50): her işte iş düzeyi TEK `name:`; değer tırnaksız, iş anahtarına EŞİT ve
    `JOB_NAME` biçiminde (bilet/sürüm/boşluk/büyük harf yok) → [(yer, ileti)]."""
    problems = []
    _, unknown = _job_blocks(code_lines(text))
    for n, shown in unknown:
        problems.append((f"{rel}:{n}", f"iş adı: iş anahtarı satırı tanınmadı (`{shown}`): `jobs:` altında tırnaksız "
                         f"`anahtar:` biçimi gerekir (aksi hâlde iş adı denetimi atlanır)"))
    for key, values in job_names(text).items():
        if len(values) != 1:
            problems.append((rel, f"iş adı: `{key}` işinde iş düzeyi `name:` "
                             f"{'yok' if not values else 'birden çok'} (tam bir tane gerekir; görünen ad iş anahtarına "
                             f"eşit olmalı: `name: {key}`)"))
            continue
        value = values[0]
        if not JOB_NAME.fullmatch(value) or value != key:
            problems.append((rel, f"iş adı: `{key}` işinin `name: {value}` değeri iş anahtarına eşit, tırnaksız ve "
                             f"`[a-z0-9][a-z0-9-]{{0,23}}` biçiminde olmalı (bilet/sürüm/boşluk/büyük harf/tırnak yok; "
                             f"beklenen `name: {key}`)"))
    return problems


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
        bare = re.sub(r"\s#.*$", "", l)
        for rx, what in FORBIDDEN:
            if rx.search(bare):
                problems.append((f"{rel}:{n}", f"yasak kalıp {what} (muafiyet yok)"))

    problems += pub_cache_restore_keys(rel, lines)
    problems += gradle_cache(rel, lines)
    problems += ci_net_retry_scope(rel, lines)
    problems += job_name_problems(rel, text)

    # (ayrıştırma) PyYAML varsa gerçek YAML; her durumda: tırnaksız `name:` değerinde `: ` yok
    # (GitHub bunu geçersiz sayar ve tüm iş akışı hiç koşmaz — security.yml'de yakalandı).
    if yaml is not None:
        try:
            yaml.safe_load(text)
        except yaml.YAMLError as e:
            problems.append((rel, f"geçersiz YAML: {str(e).splitlines()[0]}"))
    for n, l in lines:
        m = re.match(r"^\s*(?:-\s+)?name:\s+([^'\"\s].*)$", l)
        if m and re.search(r":(\s|$)", re.sub(r"\s#.*$", "", m.group(1))):
            problems.append((f"{rel}:{n}", "tırnaksız `name:` değeri `: ` içeriyor (YAML geçersiz; değeri tırnağa al)"))

    for n, l in lines:
        m = USES.search(l)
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
        m = re.match(r"^\s*runs-on:\s*(.*?)\s*(?:#.*)?$", l)
        if m and not re.fullmatch(r"[a-z0-9.-]+", m.group(1).strip("'\"")):
            problems.append((f"{rel}:{n}", f"`runs-on: {m.group(1)}` düz, sürüme sabit bir etiket değil (liste/matris/ifade yok)"))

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


def today():
    """Test için değiştirilebilir bugün."""
    return datetime.date.today()


def allowlist_tables(node, path=""):
    """gitleaks yapılandırmasında (iç içe de olsa) her `allowlist`/`allowlists` tablosu: (yol, tablo)."""
    out = []
    if isinstance(node, dict):
        for k, v in node.items():
            here = f"{path}.{k}" if path else k
            if k in ("allowlist", "allowlists"):
                for t in (v if isinstance(v, list) else [v]):
                    if isinstance(t, dict):
                        out.append((here, t))
            out += allowlist_tables(v, here)
    elif isinstance(node, list):
        for i, v in enumerate(node):
            out += allowlist_tables(v, f"{path}[{i}]")
    return out


#: OST-272 (KARAR H-48 + H-51): `.gitleaks.toml`daki TEK izinli muafiyet (description hariç her alan SABİT). Sıkışık l10n
#: katalogunda bir sonraki mesaj kimliği (16 haneli onaltılık) `generic-api-key`e takılıyordu; muafiyet iki koşulun BİRLİKTE
#: sağlanmasıdır: yol yalnız `assets/l10n/<tag>.json` VE yakalanan değerin TAMAMI `^[0-9a-f]{16}$`.
GITLEAKS_L10N_EXEMPTION = {
    "condition": "AND",
    "targetRules": ["generic-api-key"],
    "paths": [r"^assets/l10n/[^/]+\.json$"],
    "regexTarget": "secret",
    "regexes": ["^[0-9a-f]{16}$"],
}


def gitleaks_l10n_exemption_problems(gl, tables):
    """`.gitleaks.toml`: muafiyet sayısı tam 1; kök `[[allowlists]]`; alanlar `GITLEAKS_L10N_EXEMPTION` ile birebir;
    başka alan/bölüm yok; `extend` yalnız `useDefault = true` (kural kapatma yok). Genişletme = KIRMIZI."""
    out = []
    if len(tables) != 1:
        out.append((".gitleaks.toml", f"gitleaks muafiyet sayısı tam 1 olmalı (l10n kimlik muafiyeti, OST-272/H-51); bulunan: {len(tables)}"))
    for where, table in tables:
        if where != "allowlists":
            out.append((".gitleaks.toml", f"gitleaks l10n muafiyeti kök `[[allowlists]]` tablosu olmalı; bulunan: `{where}`"))
            continue
        for key, want in GITLEAKS_L10N_EXEMPTION.items():
            if table.get(key) != want:
                out.append((".gitleaks.toml", f"gitleaks l10n muafiyeti `{key}` beklenen değerden farklı "
                                              f"(beklenen {want!r}, bulunan {table.get(key)!r})"))
        extra = sorted(set(table) - set(GITLEAKS_L10N_EXEMPTION) - {"description"})
        if extra:
            out.append((".gitleaks.toml", f"gitleaks l10n muafiyetinde beklenmeyen alan: {', '.join(extra)}"))
    if gl.get("extend") != {"useDefault": True}:
        out.append((".gitleaks.toml", "`extend` yalnız `useDefault = true` olmalı (disabledRules/path/useDefault=false yok: kural kapatma yasak)"))
    extra_top = sorted(set(gl) - {"title", "extend", "allowlists"})
    if extra_top:
        out.append((".gitleaks.toml", f"beklenmeyen üst düzey bölüm: {', '.join(extra_top)} (özel kural/küresel muafiyet yok)"))
    return out


def check_toml_exemptions(root, today):
    """`.gitleaks.toml` ve `osv-scanner.toml` muafiyetleri: GERÇEK TOML ayrıştırması (regex değil)."""
    problems = []

    def load(rel):
        p = root / rel
        if not p.is_file():
            problems.append((rel, "yok"))
            return None
        try:
            return tomllib.loads(p.read_text(encoding="utf-8"))
        except tomllib.TOMLDecodeError as e:
            problems.append((rel, f"geçersiz TOML: {e}"))
            return None

    gl = load(".gitleaks.toml")
    if gl is not None:
        tables = allowlist_tables(gl)
        for where, table in tables:
            desc = table.get("description")
            if not (isinstance(desc, str) and len(desc.strip()) >= 8):
                problems.append((".gitleaks.toml", f"muafiyet `{where}` kendi `description` gerekçesini taşımıyor"))
        problems += gitleaks_l10n_exemption_problems(gl, tables)
    if (root / ".gitleaksignore").exists():
        problems.append((".gitleaksignore", "var: parmak izi muafiyeti gerekçesiz ve sınırsızdır; `.gitleaks.toml` allowlist (gerekçeli) kullan"))

    osv = load("osv-scanner.toml")
    if osv is not None:
        if osv.get("PackageOverrides"):
            problems.append(("osv-scanner.toml", "`PackageOverrides` yasak (paket tümden muaf tutulamaz; `IgnoredVulns` gerekçeli kullan)"))
        limit = today + datetime.timedelta(days=MAX_EXEMPTION_DAYS)
        if osv.get("IgnoredVulns"):
            sbom_path = root / "sbom" / "ostinato.cdx.json"
            try:
                purls = {c.get("purl", "") for c in json.loads(sbom_path.read_text(encoding="utf-8")).get("components", [])}
            except (OSError, ValueError):
                purls = None
                problems.append(("osv-scanner.toml", "sbom/ostinato.cdx.json okunamadı: muafiyetin paket@sürüm bağı doğrulanamaz"))
        for e in osv.get("IgnoredVulns", []):
            who = e.get("id", "?")
            if "id" not in e:
                problems.append(("osv-scanner.toml", "IgnoredVulns girişinde `id` yok"))
            elif not ADVISORY_ID.match(str(who)):
                problems.append(("osv-scanner.toml", f"{who}: tek tek danışma kimliği (GHSA-…/CVE-…) olmalı; joker/önek yok"))
            until = e.get("effectiveUntil")
            if "ignoreUntil" in e and until is None:
                problems.append(("osv-scanner.toml", f"{who}: kullanımdan kalkmış `ignoreUntil`; `effectiveUntil` kullan"))
            elif not isinstance(until, (datetime.date, datetime.datetime)):
                problems.append(("osv-scanner.toml", f"{who}: `effectiveUntil` (süreli muafiyet) yok"))
            else:
                d = until.date() if isinstance(until, datetime.datetime) else until
                if d < today:
                    problems.append(("osv-scanner.toml", f"{who}: muafiyet {d} tarihinde DOLDU; girişi sil (düzelt) ya da Orchestration kararıyla uzat"))
                if d > limit:
                    problems.append(("osv-scanner.toml", f"{who}: `effectiveUntil` {d} bugünden {MAX_EXEMPTION_DAYS} günden uzak"))
                if EXEMPTION_HARD_CAP is not None and d > EXEMPTION_HARD_CAP:
                    problems.append(("osv-scanner.toml", f"{who}: `effectiveUntil` {d} sert tavanı ({EXEMPTION_HARD_CAP}) aşıyor"))
            reason = e.get("reason")
            if not (isinstance(reason, str) and len(reason.strip()) >= 20):
                problems.append(("osv-scanner.toml", f"{who}: dolu `reason` (≥20 karakter) yok"))
                continue
            if not re.search(r"[Kk]anıtlanmış [Ee]rişilemez [Dd]eğil|KANITLANMIŞ ERİŞİLEMEZ DEĞİL", reason):
                problems.append(("osv-scanner.toml", f"{who}: gerekçede zorunlu açıklama yok "
                                 f"(\"kanıtlanmış erişilemez değil: uygulama kodunda … yol bulunmadı; kütüphane içi yollar doğrulanmadı\")"))
            if not REASON_TICKET.search(reason):
                problems.append(("osv-scanner.toml", f"{who}: gerekçede `bilet=OST-…` yok"))
            pk = REASON_PKG.search(reason)
            if not pk:
                problems.append(("osv-scanner.toml", f"{who}: gerekçede `paket=<grup:ad>@<sürüm>` yok (muafiyet pakete+sürüme bağlı olmalı)"))
            elif purls is not None and f"pkg:maven/{pk.group(1)}/{pk.group(2)}@{pk.group(3)}" not in purls:
                problems.append(("osv-scanner.toml", f"{who}: `paket={pk.group(1)}:{pk.group(2)}@{pk.group(3)}` SBOM'da yok "
                                 f"(sürüm değişti ya da bayat muafiyet; yeniden değerlendir)"))
    return problems


GITLEAKS_L10N_TEST = "tools/test_gitleaks_l10n_allowlist.py"


def gitleaks_l10n_test_step_problems(live):
    """OST-272 (H-51): l10n muafiyetini sınayan test CI'da ATLANMADAN koşar. gitleaks ikilisi yalnız security.yml
    `gitleaks` işinde vardır (gates-py'de yoktur; orada test atlanır) → yetkili koşu burasıdır: taramadan SONRA ayrı adım,
    `GITLEAKS_BIN` (indirilen ikili) ve `GITLEAKS_REQUIRED: "1"` (ikili yoksa KIRMIZI, atlama yok). `live` = yorumsuz metin."""
    where = ".github/workflows/security.yml"
    lines = live.splitlines()
    idx = next((i for i, l in enumerate(lines) if GITLEAKS_L10N_TEST in l), None)
    if idx is None:
        return [(where, f"gitleaks l10n muafiyet testi CI'da koşmuyor (`{GITLEAKS_L10N_TEST}` adımı yok)")]
    start = idx
    while start > 0 and not re.match(r"^\s*-\s", lines[start]):
        start -= 1
    end = idx + 1
    while end < len(lines) and not re.match(r"^\s*-\s", lines[end]):
        end += 1
    step = "\n".join(lines[start:end])
    out = []
    scan_at = next((i for i, l in enumerate(lines) if re.search(r"gitleaks\s+(git|detect)\b", l)), None)
    if scan_at is not None and start < scan_at:
        out.append((where, "gitleaks l10n muafiyet testi gitleaks taramasından SONRA ayrı adım olarak koşmalı"))
    if not re.search(r"GITLEAKS_REQUIRED:\s*[\"']?1[\"']?\s*$", step, re.M):
        out.append((where, "gitleaks l10n muafiyet testi adımında `GITLEAKS_REQUIRED: \"1\"` yok (ikili yoksa ATLAR, KIRMIZI olmaz)"))
    if not re.search(r"GITLEAKS_BIN:\s*[\"']?\./gitleaks[\"']?\s*$", step, re.M):
        out.append((where, "gitleaks l10n muafiyet testi adımında `GITLEAKS_BIN: ./gitleaks` (indirilen ikili) yok"))
    # Adım var ama fiilen etkisiz olmasın (gözden geçiren bulgusu): koşul yok, `run` tam bu komut.
    if re.search(r"^\s*(?:-\s+)?if\s*:", step, re.M):
        out.append((where, "gitleaks l10n muafiyet testi adımında `if:` koşulu olamaz (adım her koşuda çalışmalı)"))
    if not re.search(rf"^\s*run:\s*python3 {re.escape(GITLEAKS_L10N_TEST)}\s*$", step, re.M):
        out.append((where, f"gitleaks l10n muafiyet testi adımının `run` satırı tam `python3 {GITLEAKS_L10N_TEST}` olmalı"))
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
        if yaml is not None:
            try:
                yaml.safe_load(dep)
            except yaml.YAMLError as e:
                problems.append((".github/dependabot.yml", f"geçersiz YAML: {str(e).splitlines()[0]}"))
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

    problems += check_toml_exemptions(root, today())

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
        problems += gitleaks_l10n_test_step_problems(live)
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
