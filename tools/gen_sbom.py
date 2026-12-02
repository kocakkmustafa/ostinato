#!/usr/bin/env python3
"""CycloneDX SBOM üreticisi (OST-076; karar D-6, Kılavuz §4 K11). Yalnız stdlib, deterministik, AĞSIZ.

Neden kendi üreticimiz (cdxgen yerine): cdxgen 12.9.3 yoklaması (2026-12-02): `-t dart` depodaki alt
projelerin kilitlerini de tarayıp 195 bileşen (174 benzersiz ad; kilitte olmayanlar: analyzer,
flutter_midi_command*…) üretti ve HİÇBİRİNDE lisans alanı yok; `-t cocoa` TypeError ile çöktü. Bu betik
kapsamı tam olarak dağıtılan ikilinin girdileriyle sınırlar ve lisansı kilit sürümünün metninden okur.

Kapsam: pub kilidinin TAMAMI (hosted, git, path, sdk) · iOS CocoaPods (Podfile.lock) · Android Maven
bileşenleri (Gradle `:app:dependencies --configuration releaseRuntimeClasspath` çıktısı) · Rust (Cargo)
crate'leri (rust/Cargo.lock'un tamamı; mobil hedefe girenler rust/third_party_licenses.json'daki cargo-about
seçimiyle `required`, geri kalanı `excluded` ve lisansı yerel cargo kaynağından; OST-152) · MediaPipe model
dosyası (SHA-256) · yazı tipleri (OFL). Girdi özetleri `metadata.properties`e yazılır; `check_licenses.py`
SBOM'un bayatlığını bu özetlerle denetler.

Kullanım (tools/gen_sbom.sh sarar):
  python3 tools/gen_sbom.py --gradle-deps <gradle çıktısı> [--out sbom/ostinato.cdx.json]
Önkoşul: `flutter pub get --enforce-lockfile` (.dart_tool/package_config.json), `pod install` (ios/Pods).
"""
import glob
import hashlib
import json
import plistlib
import re
import sys
import tomllib
import uuid
import xml.etree.ElementTree as ET
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import check_licenses as cl  # noqa: E402

ROOT = Path(__file__).resolve().parent.parent
GRADLE_CACHE = Path.home() / ".gradle" / "caches" / "modules-2" / "files-2.1"
INPUTS = ["pubspec.lock", "ios/Podfile.lock", "android/app/build.gradle.kts", "android/build.gradle.kts",
          "android/settings.gradle.kts", "android/gradle.properties",
          # OST-152: Rust (Cargo) girdileri; lisans seçimi cargo-about çıktısından, izin listesi deny.toml'dan
          "rust/Cargo.lock", "rust/third_party_licenses.json", "rust/about.toml", "rust/deny.toml"]


def input_files(root):
    """Girdi dosyaları: sabit liste + depoda tutulan yerel Android eklentilerinin Gradle dosyaları
    (örn. third_party/video_player_permit/*/android/build.gradle.kts media3 sürümünü belirler)."""
    extra = sorted(str(p.relative_to(root)) for p in Path(root).glob("third_party/*/*/android/build.gradle*"))
    return INPUTS + extra

POM_NAME_TO_SPDX = [
    # Yasak aileler ÖNCE eşlenir (sessizce LicenseRef'e düşüp kaçmasın).
    (re.compile(r"server side public|\bsspl", re.I), "SSPL-1.0"),
    (re.compile(r"non-?commercial|commons clause", re.I), "LicenseRef-restricted-text"),
    (re.compile(r"affero|agpl", re.I), "AGPL-3.0"),
    (re.compile(r"lesser general public|lgpl", re.I), "LGPL-2.1"),
    (re.compile(r"general public license.*classpath exception|gpl.*classpath exception", re.I),
     "GPL-2.0-with-classpath-exception"),
    (re.compile(r"general public license|\bgpl", re.I), "GPL-2.0"),
    (re.compile(r"android software development kit license", re.I), "LicenseRef-Android-SDK-License"),
    (re.compile(r"play core software development kit terms of service", re.I), "LicenseRef-Play-Core-SDK-ToS"),
    (re.compile(r"apache", re.I), "Apache-2.0"),
    (re.compile(r"\bmit\b", re.I), "MIT"),
    (re.compile(r"eclipse public license.*2", re.I), "EPL-2.0"),
    (re.compile(r"eclipse public license", re.I), "EPL-1.0"),
    (re.compile(r"bsd.*3|3.*bsd|new bsd|revised bsd", re.I), "BSD-3-Clause"),
    (re.compile(r"bsd.*2|2.*bsd|simplified bsd", re.I), "BSD-2-Clause"),
]


def sha256_file(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


# ── Gradle ───────────────────────────────────────────────────────────────────
_GRADLE_LINE = re.compile(
    r"^[| ]*[+\\]--- (?P<g>[^:\s']+):(?P<a>[^:\s']+)(?::(?P<v>\{[^}]*\}|[^\s{]+?))?(?: -> (?P<r>\S+))?"
    r"(?P<m>(?: \((?:c|\*|n)\)| FAILED)*)$")
_TREE_NODE = re.compile(r"^[| ]*[+\\]--- ")


def parse_gradle_tree(text):
    """`:app:dependencies --configuration releaseRuntimeClasspath` çıktısı → ({(grup, ad): sürüm}, [proje])."""
    lines = text.splitlines()
    start = next((i for i, l in enumerate(lines) if l.startswith("releaseRuntimeClasspath -")), None)
    if start is None:
        raise ValueError("releaseRuntimeClasspath bölümü yok")
    comps, projects = {}, []
    for line in lines[start + 1:]:
        if not line.strip():
            break
        pm = re.search(r"--- project ('?:[\w.\-]+'?)", line)
        if pm:
            projects.append(pm.group(1).strip("'"))
            continue
        m = _GRADLE_LINE.match(line)
        if not m:
            if _TREE_NODE.match(line):
                # Ağaç düğümü ama ayrıştırılamadı: SESSİZCE düşmek SBOM'dan bağımlılık kaçırır.
                raise ValueError(f"Gradle ağaç satırı ayrıştırılamadı: {line.strip()!r}")
            continue
        if "FAILED" in m.group("m"):
            raise ValueError(f"Gradle bağımlılığı ÇÖZÜLEMEDİ: {line.strip()!r}")
        if "(c)" in m.group("m"):
            continue  # (c) = kısıt satırı, gerçek bağımlılık değil
        version = m.group("r") or m.group("v")
        if version and version.startswith("{"):
            vm = re.search(r"(?:strictly|require|prefer)\s+([^\s;}]+)", version)
            version = vm.group(1) if vm else None
        if not version:
            raise ValueError(f"Gradle satırında sürüm yok: {line.strip()!r}")
        comps[(m.group("g"), m.group("a"))] = version
    return comps, sorted(set(projects))


def _pom_path(g, a, v):
    hits = glob.glob(str(GRADLE_CACHE / g / a / v / "*" / f"{a}-{v}.pom"))
    return Path(hits[0]) if hits else None


def pom_licenses(g, a, v, depth=0):
    """POM'daki lisanslar (yoksa üst POM'a bak). → [(ad, url)] ya da None (POM bulunamadı)."""
    p = _pom_path(g, a, v)
    if p is None:
        return None
    root = ET.parse(p).getroot()
    ns = {"m": root.tag.split("}")[0].strip("{")} if root.tag.startswith("{") else {}
    q = (lambda t: f"m:{t}") if ns else (lambda t: t)
    out = []
    for lic in root.findall(f"./{q('licenses')}/{q('license')}", ns):
        name = (lic.findtext(q("name"), default="", namespaces=ns) or "").strip()
        url = (lic.findtext(q("url"), default="", namespaces=ns) or "").strip()
        out.append((name, url))
    if out or depth >= 3:
        return out
    par = root.find(f"./{q('parent')}", ns)
    if par is not None:
        pg, pa, pv = (par.findtext(q(t), default="", namespaces=ns) for t in ("groupId", "artifactId", "version"))
        return pom_licenses(pg, pa, pv, depth + 1)
    return out


def pom_to_spdx(entries):
    ids = set()
    for name, url in entries:
        for rx, spdx in POM_NAME_TO_SPDX:
            if rx.search(name) or rx.search(url):
                ids.add(spdx)
                break
        else:
            ids.add(f"LicenseRef-unmapped:{name or url}")
    return ids


# ── Yardımcılar ──────────────────────────────────────────────────────────────
def lic_entries(ids):
    out = []
    for i in sorted(ids):
        if i.startswith("LicenseRef") or ":" in i:
            out.append({"license": {"name": i}})
        else:
            out.append({"license": {"id": i}})
    return out


def prop(name, value):
    return {"name": f"ostinato:{name}", "value": str(value)}


def lock_details(lock_path):
    """pubspec.lock → {ad: {dependency, sha256, url, resolved-ref}} (yalnız gereken alanlar)."""
    info, name = {}, None
    for line in Path(lock_path).read_text(encoding="utf-8").splitlines():
        m = re.match(r"^  ([A-Za-z0-9_]+):$", line)
        if m:
            name = m.group(1)
            info[name] = {}
        elif name:
            for key in ("dependency", "sha256", "url", "resolved-ref", "path"):
                mm = re.match(rf"^\s+{key}: (.*)$", line)
                if mm and key not in info[name]:
                    info[name][key] = mm.group(1).strip().strip('"')
    return info


MOBILE = {"android", "ios"}


def _top_block(text, key):
    """Üst düzey `key:` bloğunun (2 boşluk girintili) doğrudan alt anahtarları."""
    names, inside = set(), False
    for line in text.splitlines():
        if re.match(r"^\S", line):
            inside = line.rstrip() == f"{key}:"
            continue
        if inside:
            m = re.match(r"^  ([A-Za-z0-9_]+):", line)
            if m:
                names.add(m.group(1))
    return names


def pubspec_deps(text):
    """Paketin çalışma zamanı bağımlılıkları (dev_dependencies hariç)."""
    return _top_block(text, "dependencies")


def plugin_platforms(text):
    """flutter.plugin.platforms anahtarları; eklenti değilse None."""
    in_flutter = in_plugin = in_platforms = False
    found, plats = False, set()
    for line in text.splitlines():
        if re.match(r"^\S", line):
            in_flutter = line.rstrip() == "flutter:"
            in_plugin = in_platforms = False
            continue
        if not in_flutter:
            continue
        if re.match(r"^  \S", line):
            in_plugin = line.rstrip() == "  plugin:"
            in_platforms = False
            found = found or in_plugin
            continue
        if in_plugin and re.match(r"^    \S", line):
            in_platforms = line.rstrip() == "    platforms:"
            continue
        if in_platforms:
            m = re.match(r"^      ([a-z]+):", line)
            if m:
                plats.add(m.group(1))
    return plats if found and plats else None


def mobile_reach(graph, roots):
    """roots'tan mobil yoldan ulaşılan paketler (yalnız masaüstü/web eklentisinden içeri geçilmez)."""
    reach, todo = set(), list(roots)
    while todo:
        n = todo.pop()
        if n in reach or n not in graph:
            continue
        plats, deps = graph[n]
        if plats and not (plats & MOBILE):
            continue
        reach.add(n)
        todo.extend(deps)
    return reach


def desktop_only(graph, roots):
    """{ad: (platformlar|None, bağımlılıklar)} → mobil ikiliye ulaşılamayan paketler {ad: 'linux,…'}.

    Eklenti yalnız masaüstü/web platformları bildiriyorsa (android/ios yok) o düğümden içeri
    GEÇİLMEZ; mobil bir yoldan da erişilen paket mobilde kalır.
    """
    reach = mobile_reach(graph, roots)
    out = {}
    for n, (plats, _deps) in graph.items():
        if n in reach or n in roots:
            continue
        # sebep: masaüstü eklentinin kendisiyse kendi platformları, değilse ona bağlı olduğu için masaüstü
        out[n] = ",".join(sorted(plats)) if plats else None
    # bağımlılık düğümlerine sebep olarak en yakın masaüstü atasının platformunu yaz
    pending = [k for k, v in out.items() if v is None]
    while pending:
        progressed = False
        for n in list(pending):
            plats = _ancestor_platforms(graph, n, out)
            if plats:
                out[n] = plats
                pending.remove(n)
                progressed = True
        if not progressed:
            for n in pending:
                out[n] = "desktop"
            break
    return out


def _ancestor_platforms(graph, node, out):
    for a, (_p, deps) in graph.items():
        if node in deps and out.get(a):
            return out[a]
    return None


def package_graph(root):
    """Kilitteki paketlerin pubspec.yaml'larından {ad: (platformlar, bağımlılıklar)} + kök bağımlılıklar."""
    root = Path(root)
    cfg = root / ".dart_tool" / "package_config.json"
    dirs = {}
    for p in json.loads(cfg.read_text(encoding="utf-8")).get("packages", []):
        uri = p.get("rootUri", "")
        dirs[p["name"]] = (Path(re.sub(r"^file://", "", uri)) if uri.startswith("file://")
                           else (cfg.parent / uri).resolve())
    graph = {}
    for name, _ver, _src in cl._lock_packages(root / "pubspec.lock"):
        spec = dirs.get(name, Path("/nonexistent")) / "pubspec.yaml"
        if spec.is_file():
            text = spec.read_text(encoding="utf-8", errors="replace")
            graph[name] = (plugin_platforms(text), pubspec_deps(text))
        else:
            graph[name] = (None, set())
    own = (root / "pubspec.yaml").read_text(encoding="utf-8")
    runtime_roots = pubspec_deps(own)
    roots = runtime_roots | _top_block(own, "dev_dependencies")
    return graph, roots, runtime_roots


def read_ios_pods(root):
    """Podfile.lock PODS → [(ad, sürüm)], acknowledgements.plist → {ad: metin}."""
    pods = []
    text = (root / "ios" / "Podfile.lock").read_text(encoding="utf-8")
    in_pods = False
    for line in text.splitlines():
        if line.startswith("PODS:"):
            in_pods = True
            continue
        if in_pods and not line.startswith(" "):
            break
        m = re.match(r"^  - ([A-Za-z0-9_+.\-]+) \(([^)]+)\)", line)
        if m and in_pods:
            pods.append((m.group(1), m.group(2)))
    ack = {}
    plist = root / "ios" / "Pods" / "Target Support Files" / "Pods-Runner" / "Pods-Runner-acknowledgements.plist"
    if plist.is_file():
        with open(plist, "rb") as f:
            data = plistlib.load(f)
        for spec in data.get("PreferenceSpecifiers", []):
            if spec.get("Title") and spec.get("FooterText"):
                ack[spec["Title"]] = spec["FooterText"]
    return sorted(pods), ack


# ── Cargo (Rust; OST-152) ────────────────────────────────────────────────────
deny_toml_allow = cl.deny_toml_allow
CARGO_ABOUT_HINT = cl.RUST_JSON_HINT


def cargo_lock_packages(text):
    """rust/Cargo.lock → [{name, version, source|None, checksum|None}] (biçim sabit; TOML ayrıştırıcısı gerekmez).

    `source` yok = yol (path) crate'i, yani kendi crate'imiz."""
    pkgs = []
    for block in text.split("[[package]]")[1:]:
        found = {k: re.search(rf'^{k} = "([^"]*)"', block, re.M) for k in ("name", "version", "source", "checksum")}
        if not found["name"] or not found["version"]:
            raise ValueError("Cargo.lock paketi ad/sürüm taşımıyor")
        pkgs.append({k: (m.group(1) if m else None) for k, m in found.items()})
    if not pkgs:
        raise ValueError("Cargo.lock'ta paket yok")
    return pkgs


def about_choices(about):
    """cargo-about JSON → {(crate, sürüm): {SPDX}}: cargo-about'un crate başına SEÇTİĞİ lisanslar (`licenses[].used_by`)."""
    out = {}
    for lic in about.get("licenses", []):
        for u in lic.get("used_by", []):
            out.setdefault((u["crate"]["name"], u["crate"]["version"]), set()).add(lic["id"])
    return out


def _spdx_alternatives(expr):
    """SPDX ifadesi → en üst düzey OR seçenekleri; her seçenek = içindeki tüm kimlikler ('X WITH Y' tek kimlik)."""
    expr = expr.replace("/", " OR ")
    alts, depth, cur = [], 0, []
    for tok in re.findall(r"\(|\)|[^\s()]+", expr):
        if tok == "(":
            depth += 1
        elif tok == ")":
            depth -= 1
        if tok == "OR" and depth == 0:
            alts.append(cur)
            cur = []
        else:
            cur.append(tok)
    alts.append(cur)
    out = []
    for toks in alts:
        ids, i = [], 0
        toks = [t for t in toks if t not in ("(", ")", "AND", "OR")]
        while i < len(toks):
            if i + 2 < len(toks) and toks[i + 1] == "WITH":
                ids.append(f"{toks[i]} WITH {toks[i + 2]}")
                i += 3
            else:
                ids.append(toks[i])
                i += 1
        out.append(ids)
    return out


def choose_spdx(expr, allow):
    """Çift/çok lisanslı ifadeden İZİNLİ (rust/deny.toml allow) seçenekleri seç; izinli seçenek yoksa TÜM
    kimlikler kalır (yasak aile SBOM'da görünür, sessizce izinliye döndürülmez)."""
    alts = _spdx_alternatives(expr)
    ok = [a for a in alts if a and all(i in allow for i in a)]
    return {i for a in (ok or alts) for i in a}


def _registry_dirs():
    return sorted(Path(p) for p in glob.glob(str(Path.home() / ".cargo" / "registry" / "src" / "*")))


def cargo_source_licenses(name, version, allow, src_dirs):
    """Kilit sürümünün kaynağından (yerel cargo kayıt defteri, ağsız) lisans: Cargo.toml `license` ifadesi, yoksa
    LICENSE dosyası metni. → (kimlikler, bulundu_mu)."""
    for d in src_dirs:
        crate_dir = Path(d) / f"{name}-{version}"
        manifest = crate_dir / "Cargo.toml"
        if not manifest.is_file():
            continue
        pkg = tomllib.loads(manifest.read_text(encoding="utf-8")).get("package", {})
        if pkg.get("license"):
            return choose_spdx(pkg["license"], allow), True
        text = cl.read_license_text(crate_dir)
        return (cl.classify(text) if text else set()), True
    return set(), False


def cargo_components(lock_text, about, allow, policy, src_dirs):
    """Cargo.lock'un TAMAMI → CycloneDX bileşenleri + sorunlar.

    Mobil ikiliye girenler cargo-about JSON'unun (rust/about.toml hedefleri) seçtiği lisansla `required`; JSON'da
    olmayanlar (derleme/host/başka hedef) `excluded` ve lisansı kaynaktan okunur. JSON'daki crate sürümü kilitte
    yoksa dosya BAYAT'tır (sorun)."""
    pkgs = cargo_lock_packages(lock_text)
    chosen = about_choices(about)
    versions = {}
    for p in pkgs:
        versions.setdefault(p["name"], set()).add(p["version"])
    problems = [f"rust/third_party_licenses.json bayat: {n}@{v} Cargo.lock'ta yok "
                f"(kilit: {', '.join(sorted(versions.get(n, set()))) or 'yok'}) — {CARGO_ABOUT_HINT}"
                for (n, v) in sorted(chosen) if v not in versions.get(n, set())]
    fp = policy.get("first_party") or {}
    components = []
    for p in sorted(pkgs, key=lambda x: (x["name"], x["version"])):
        name, ver = p["name"], p["version"]
        ref = f"pkg:cargo/{name}@{ver}"
        c = {"type": "library", "bom-ref": ref, "name": name, "version": ver, "purl": ref, "scope": "required",
             "properties": [prop("ecosystem", "cargo"), prop("source", p["source"] or "path")]}
        if p["checksum"]:
            c["hashes"] = [{"alg": "SHA-256", "content": p["checksum"]}]
        if p["source"] is None:
            ids = {fp["spdx"]} if name in fp.get("packages", []) and fp.get("spdx") else set()
        elif (name, ver) in chosen:
            ids = chosen[(name, ver)]
        else:
            c["scope"] = "excluded"
            c["properties"] += [prop("mobile-bundle", "not-included"),
                                prop("excluded-reason", "cargo-about hedef grafında yok (derleme/host/başka hedef)")]
            ids, found = cargo_source_licenses(name, ver, allow, src_dirs)
            if not found:
                problems.append(f"Cargo kaynağı bulunamadı (cargo fetch): {name}@{ver}")
        if ids:
            c["licenses"] = lic_entries(ids)
        components.append(c)
    return components, problems


def build(root, gradle_text, flutter_license_text=""):
    root = Path(root)
    policy = json.loads((root / "tools" / "license_policy.v1.json").read_text(encoding="utf-8"))
    inv = {r["name"]: r for r in cl.inventory(root)}
    details = lock_details(root / "pubspec.lock")
    graph, graph_roots, runtime_roots = package_graph(root)
    no_mobile = desktop_only(graph, graph_roots)
    runtime = mobile_reach(graph, runtime_roots)
    components, problems = [], []

    # 1) pub kilidi
    for name in sorted(inv):
        r, d = inv[name], details.get(name, {})
        kind = d.get("dependency", "")
        # 'direct dev' etiketi YETMEZ: çalışma-anı bağımlılığından da ulaşılan paket ikiliye girer
        # (örn. camera_platform_interface, http). Yalnız çalışma-anı köklerinden ULAŞILAMAYAN dev'dir.
        scope = "optional" if ("dev" in kind and name not in runtime) else "required"
        c = {"type": "library", "bom-ref": f"pkg:pub/{name}@{r['version']}", "name": name,
             "version": r["version"], "purl": f"pkg:pub/{name}@{r['version']}", "scope": scope,
             "properties": [prop("ecosystem", "pub"), prop("source", r["source"]),
                            prop("dependency-kind", kind or "transitive")]}
        if name in no_mobile:
            # Yalnız masaüstü/web eklentisi ya da yalnız onun bağımlılığı: Android/iOS ikilisine girmez.
            c["scope"] = "excluded"
            c["properties"] += [prop("mobile-bundle", "not-included"),
                                prop("desktop-only-platforms", no_mobile[name])]
        if d.get("sha256"):
            c["hashes"] = [{"alg": "SHA-256", "content": d["sha256"]}]
        ids = set(r["spdx"])
        if r["source"] == "sdk" and flutter_license_text and not ids:
            ids = cl.classify(flutter_license_text)
        if not ids and name in (policy.get("first_party") or {}).get("packages", []):
            ids = {policy["first_party"]["spdx"]}
        if any(e.get("package") == name and e.get("version") == r["version"] and e.get("reason") and e.get("date")
               for e in policy.get("exceptions", [])):
            # Gerekçeli istisna (policy.exceptions): 'kısıtlı metin' işareti kaydedilmez, istisna işaretlenir.
            ids.discard("LicenseRef-restricted-text")
            c["properties"].append(prop("license-exception", "policy.exceptions"))
        if ids:
            c["licenses"] = lic_entries(ids)
        components.append(c)

    # 2) iOS CocoaPods
    pods, ack = read_ios_pods(root)
    for name, ver in pods:
        text = ack.get(name, "")
        ids = cl.classify(text) if text else set()
        if name == "Flutter":
            ids = cl.classify(flutter_license_text) or ids  # Flutter motoru: SDK kökündeki LICENSE
        if not ids and name in inv:
            ids = set(inv[name]["spdx"])
        if not ids and name in (policy.get("first_party") or {}).get("packages", []):
            ids = {policy["first_party"]["spdx"]}
        c = {"type": "library", "bom-ref": f"pkg:cocoapods/{name}@{ver}", "name": name, "version": ver,
             "purl": f"pkg:cocoapods/{name}@{ver}", "scope": "excluded" if name == "integration_test" else "required",
             "properties": [prop("ecosystem", "cocoapods")]}
        if ids:
            c["licenses"] = lic_entries(ids)
        components.append(c)

    # 3) Android Maven
    maven, projects = parse_gradle_tree(gradle_text)
    for (g, a), v in sorted(maven.items()):
        if g == "io.flutter":
            ids = cl.classify(flutter_license_text)  # Flutter motoru (BSD-3-Clause), SDK kökü LICENSE
        else:
            entries = pom_licenses(g, a, v)
            ids = pom_to_spdx(entries) if entries else set()
            if entries is None:
                problems.append(f"POM bulunamadı: {g}:{a}:{v}")
        c = {"type": "library", "bom-ref": f"pkg:maven/{g}/{a}@{v}", "name": a, "group": g, "version": v,
             "purl": f"pkg:maven/{g}/{a}@{v}", "scope": "required",
             "properties": [prop("ecosystem", "maven"), prop("configuration", "releaseRuntimeClasspath")]}
        if ids:
            c["licenses"] = lic_entries(ids)
        components.append(c)

    # 3b) Rust (Cargo): rust/Cargo.lock'un tamamı; mobil hedefe girenler cargo-about çıktısıyla (OST-152)
    cargo, cargo_problems = cargo_components(
        (root / "rust" / "Cargo.lock").read_text(encoding="utf-8"),
        json.loads((root / "rust" / "third_party_licenses.json").read_text(encoding="utf-8")),
        deny_toml_allow((root / "rust" / "deny.toml").read_text(encoding="utf-8")), policy, _registry_dirs())
    components += cargo
    problems += cargo_problems

    # 4) Model + yazı tipleri
    model_sha = re.search(r'^SHA256="([0-9a-f]{64})"', (root / "tool" / "fetch_pose_model.sh").read_text(
        encoding="utf-8"), re.M).group(1)
    components.append({
        "type": "machine-learning-model", "bom-ref": "ostinato:model:pose_landmarker_full:float16/1",
        "name": "pose_landmarker_full", "version": "float16/1",
        "hashes": [{"alg": "SHA-256", "content": model_sha}], "scope": "required",
        "properties": [prop("ecosystem", "model"), prop("file", "assets/models/pose_landmarker_full.v1.task"),
                       prop("source-url", "https://storage.googleapis.com/mediapipe-models/pose_landmarker/"
                                          "pose_landmarker_full/float16/1/pose_landmarker_full.task")]}
    )
    for fam, ofl in (("Hanken Grotesk", "OFL-HankenGrotesk.txt"), ("IBM Plex Mono", "OFL-IBMPlexMono.txt")):
        ids = cl.classify((root / "assets" / "fonts" / ofl).read_text(encoding="utf-8", errors="replace"))
        files = sorted(p.name for p in (root / "assets" / "fonts").glob(f"{fam.replace(' ', '')}-*.ttf"))
        components.append({
            "type": "data", "bom-ref": f"ostinato:font:{fam.replace(' ', '')}", "name": fam, "version": "pinned",
            "scope": "required", "licenses": lic_entries(ids),
            "hashes": [{"alg": "SHA-256", "content": sha256_file(root / "assets" / "fonts" / f)} for f in files][:1],
            "properties": [prop("ecosystem", "font")] + [prop("file", f) for f in files]})

    props = [{"name": f"{cl.DIGEST_PREFIX}{rel}", "value": sha256_file(root / rel)} for rel in input_files(root)]
    props += [{"name": f"{cl.DIGEST_PREFIX}tool/fetch_pose_model.sh", "value": sha256_file(root / "tool" / "fetch_pose_model.sh")}]
    seed = "|".join(p["value"] for p in props)
    sbom = {
        "bomFormat": "CycloneDX", "specVersion": "1.6",
        "serialNumber": f"urn:uuid:{uuid.uuid5(uuid.NAMESPACE_URL, seed)}", "version": 1,
        "metadata": {"component": {"type": "application", "name": "ostinato", "bom-ref": "ostinato:app"},
                     "tools": {"components": [{"type": "application", "name": "tools/gen_sbom.py"}]},
                     "properties": props},
        "components": components,
    }
    return sbom, problems, projects


def main(argv):
    args = list(argv[1:])

    def opt(flag, default=None):
        return args[args.index(flag) + 1] if flag in args else default

    gradle = opt("--gradle-deps")
    if not gradle:
        print("⛔ --gradle-deps <gradle çıktısı> gerekli (tools/gen_sbom.sh üretir)")
        return 2
    out = Path(opt("--out", ROOT / "sbom" / "ostinato.cdx.json"))
    flutter_lic = ""
    cfg = json.loads((ROOT / ".dart_tool" / "package_config.json").read_text(encoding="utf-8"))
    for p in cfg["packages"]:
        if p["name"] == "flutter":
            d = Path(re.sub(r"^file://", "", p["rootUri"]))
            for parent in list(d.parents)[:3]:
                if (parent / "LICENSE").is_file():
                    flutter_lic = (parent / "LICENSE").read_text(encoding="utf-8", errors="replace")
                    break
    sbom, problems, projects = build(ROOT, Path(gradle).read_text(encoding="utf-8"), flutter_lic)
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(json.dumps(sbom, ensure_ascii=False, indent=1, sort_keys=False) + "\n", encoding="utf-8")
    from collections import Counter
    eco = Counter(next((p["value"] for p in c.get("properties", []) if p["name"] == "ostinato:ecosystem"), "?")
                  for c in sbom["components"])
    print(f"✅ {out}: {len(sbom['components'])} bileşen · {dict(eco)} · Gradle projeleri (pub ile kapsanan): {len(projects)}")
    for p in problems:
        print(f"⚠️ {p}")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
