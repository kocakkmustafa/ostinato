#!/usr/bin/env python3
"""Her yerel kapı CI'da bir işe bağlı mı? (OST-117, DEN-KT-01 · "çağrılmayan kapı yeşil görünür")

    python3 tools/check_gate_ci_coverage.py            # kapı: bağsız kapı / gevşetme = kırmızı
    python3 tools/check_gate_ci_coverage.py --table    # iş × kapı tablosu (markdown)
    python3 tools/check_gate_ci_coverage.py --selftest

Kaynak: `bash tools/run_gates.sh --list` (ad<TAB>küme). Eşleme:
  · py kümesi    → checks.yml `gates-py` işi `run_gates.sh --set py` koşar (her PR + main push)
  · heavy kümesi → gates-heavy.yml `run_gates.sh --set heavy` koşar (main push + gecelik)
  · dart kümesi  → checks.yml `gates-*` parça işlerinin adlı adımları (aşağıdaki DART_STEPS; her biri
                   adım adıyla VE komut parçasıyla doğrulanır); zorunlu kontrol olan son `gates` işi
                   her parçayı `needs` ile bekler, `if: always()` ile koşar ve hepsi `success` değilse
                   kırmızıdır (FINAL_JOBS: GATES_NEEDS; bir parça `needs`ten düşerse bu araç kırmızı)
                   `rust-r0` son işi de aynı kuralla iki parçasını (RUST_R0_NEEDS) bekler
Ayrıca üç iş akışı dosyasında kapı gevşetme kalıpları (`continue-on-error`, `|| true`,
`if: false`) YASAK: bulunursa kırmızı.
"""
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
WORKFLOWS = ROOT / ".github" / "workflows"
CHECKS = WORKFLOWS / "checks.yml"
HEAVY = WORKFLOWS / "gates-heavy.yml"

#: dart kümesi kapısı → (checks.yml adım adı, adımın komutunda bulunması gereken parça)
DART_STEPS = {
    "gitar yolu paket bütünlüğü": ("Gitar kursu paket bütünlüğü",
                                   "dart run tool/build_guitar_integrity_manifest.dart --check"),
    "ostinato_posture testleri": ("ostinato_posture test süiti",
                                  "cd packages/ostinato_posture && flutter test"),
    "kabuk widget testleri": ("app test süiti", "flutter test --coverage"),
    "ostinato_audio testleri": ("ostinato_audio test süiti",
                                "cd packages/ostinato_audio && flutter test"),
    "dart analyze (audio+postür)": ("Alt paket dart analyze",
                                    "dart analyze"),
    "flutter analyze (kabuk)": ("flutter analyze", "flutter analyze"),
}

#: `gates` kontrolü paralel parçalara bölündü; dart adımı bu işlerden birinde aranır (adım adı + komut parçası aynen).
GATES_PARTS = ("gates-static", "gates-packages", "gates-app")

#: Zorunlu kontrol `gates` son iştir ve BU parçaların hepsini bekler. Bir parça `needs`ten düşerse o parçanın
#: adımları birleştirmeyi artık durdurmaz: bu yüzden liste, `if: always()` ve sonuç denetimi burada sabittir.
GATES_NEEDS = ("gates-static", "gates-surface", "gates-packages", "gates-app", "gates-coverage")
#: `rust-r0` aynı desenle bölündü: zorunlu kontrol son `rust-r0` işidir ve iki parçayı bekler.
RUST_R0_NEEDS = ("rust-r0-check", "rust-r0-cov")
#: Son iş -> beklemesi gereken parçalar (tek tablo; yeni bir bölünmüş iş buraya eklenir).
FINAL_JOBS = {"gates": GATES_NEEDS, "rust-r0": RUST_R0_NEEDS}


def final_fragments(parts):
    """Son işin sonuç denetimi: her parçanın sonucu okunur, sayı tam olmalı, her biri `success` olmalı."""
    return ("join(needs.*.result, ' ')",
            f'-eq {len(parts)} ] || exit 1',
            '[ "$r" = "success" ] || exit 1')

#: py ve heavy işlerinin çağırması gereken komutlar.
PY_COMMAND = "bash tools/run_gates.sh --set py"
HEAVY_COMMAND = "bash tools/run_gates.sh --set heavy"

LOOSENING = (
    (re.compile(r"continue-on-error\s*:\s*(?!false\b)\S"), "continue-on-error"),
    (re.compile(r"\|\|\s*true\b"), "|| true"),
    (re.compile(r"^\s*if\s*:\s*false\s*$", re.M), "if: false"),
)


def gate_list():
    out = subprocess.run(["bash", "tools/run_gates.sh", "--list"], cwd=ROOT,
                         capture_output=True, text=True, check=True).stdout
    rows = [l.split("\t") for l in out.splitlines() if "\t" in l]
    return [(n, g) for n, g in rows]


def job_block(text, job):
    """`  <job>:` ile bir sonraki iş başlığı arasındaki metin."""
    m = re.search(rf"^  {re.escape(job)}:\n(.*?)(?=^  [A-Za-z0-9_-]+:\n|\Z)", text, re.M | re.S)
    return m.group(1) if m else None


def step_block(job_text, step_name):
    """`- name: <ad>` adımı (aynı girinti düzeyindeki bir sonraki `- ` öğesine dek)."""
    pat = rf"^      - name: {re.escape(step_name)}\s*\n(.*?)(?=^      - |\Z)"
    m = re.search(pat, job_text, re.M | re.S)
    if m:
        return m.group(0)
    pat2 = rf"^      - (?:uses|run): .*{re.escape(step_name)}.*\n"
    m = re.search(pat2, job_text, re.M)
    return m.group(0) if m else None


def final_problems(name, job, parts):
    """Son `<name>` işi her parçayı bekliyor, hep koşuyor ve hepsi `success` değilse kırmızı mı?"""
    if job is None:
        return [f"checks.yml son `{name}` işi yok (zorunlu kontrol)"]
    out = []
    m = re.search(r"^    needs:\s*\[([^\]\n]*)\]\s*$", job, re.M)
    needs = {n.strip() for n in m.group(1).split(",")} if m else set()
    missing = [j for j in parts if j not in needs]
    if missing:
        out.append(f"son `{name}` işinin `needs` listesinde eksik parça: {', '.join(missing)}")
    if not re.search(r"^    if:\s*always\(\)\s*$", job, re.M):
        out.append(f"son `{name}` işinde `if: always()` yok (bir parça kırmızıyken atlanır, kırmızı görünmez)")
    for frag in final_fragments(parts):
        if frag not in job:
            out.append(f"son `{name}` işinin sonuç denetiminde `{frag}` yok")
    return out


def uncomment(text):
    """YAML yorum satırları komut SAYILMAZ: yorumlanmış bir
    "bash tools/run_gates.sh --set py" satırı kapıyı bağlamış görünmesin."""
    if text is None:
        return None
    return "\n".join(ln for ln in text.splitlines()
                     if not ln.lstrip().startswith("#")) + "\n"


def evaluate(gates, checks_text, heavy_text):
    """Saf işlev: (sorunlar, tablo_satırları[(ad, küme, iş, adım)])."""
    problems, table = [], []
    checks_text, heavy_text = uncomment(checks_text), uncomment(heavy_text)
    py_job = job_block(checks_text, "gates-py") if checks_text else None
    parts = {j: (job_block(checks_text, j) if checks_text else None) or "" for j in GATES_PARTS}
    if py_job is None or PY_COMMAND not in py_job:
        problems.append(f"checks.yml `gates-py` işi yok ya da `{PY_COMMAND}` koşmuyor")
    if not heavy_text or HEAVY_COMMAND not in heavy_text:
        problems.append(f"gates-heavy.yml yok ya da `{HEAVY_COMMAND}` koşmuyor")
    for final, final_parts in FINAL_JOBS.items():
        problems += final_problems(final, job_block(checks_text, final) if checks_text else None, final_parts)
    for name, grp in gates:
        if grp == "py":
            table.append((name, grp, "gates-py", "run_gates.sh --set py"))
        elif grp == "heavy":
            table.append((name, grp, "gates-heavy.yml", "run_gates.sh --set heavy"))
        elif grp == "dart":
            spec = DART_STEPS.get(name)
            if spec is None:
                problems.append(f"dart kapısı {name!r} için CI adımı eşlemesi YOK (DART_STEPS)")
                continue
            step, frag = spec
            job, block = next(((j, b) for j, jb in parts.items()
                               for b in [step_block(jb, step)] if b is not None), ("gates", None))
            if block is None:
                problems.append(f"`gates` parçalarında ({', '.join(GATES_PARTS)}) {step!r} adımı yok ({name!r} bağsız)")
            elif frag not in block:
                problems.append(f"{step!r} adımı `{frag}` koşmuyor ({name!r})")
            table.append((name, grp, job, step))
        else:
            problems.append(f"{name!r}: bilinmeyen küme {grp!r}")
    stale = set(DART_STEPS) - {n for n, g in gates if g == "dart"}
    for n in sorted(stale):
        problems.append(f"DART_STEPS'te {n!r} var ama run_gates.sh'ta o dart kapısı yok (eşleme bayat)")
    return problems, table


def loosening(texts):
    bad = []
    for label, text in texts.items():
        if text is None:
            continue
        for rx, what in LOOSENING:
            for m in rx.finditer(text):
                line = text.count("\n", 0, m.start()) + 1
                bad.append(f"{label}:{line}: kapı gevşetme kalıbı `{what}`")
    return bad


PENDING = ROOT / "tools" / "ci_pending_gates.tsv"
TICKET_RE = re.compile(r"^OST-\d+$")
#: Bekleyen (biletli kırmızı) kapı sayısı için ÜST SINIR: liste büyüyerek gizli bir
#: atlama listesine dönmesin. Yükseltmek bilinçli bir karardır (kurucu/Yönetim), sessiz değil.
MAX_PENDING = 3


def pending_list(text):
    """tools/ci_pending_gates.tsv → [(ad, bilet, neden)]; biçimsiz satır ValueError."""
    out = []
    for i, ln in enumerate((text or "").splitlines(), 1):
        if not ln.strip():
            continue
        p = ln.split("\t")
        if len(p) != 3 or not p[0].strip() or not p[2].strip():
            raise ValueError(f"ci_pending_gates.tsv:{i}: ad<TAB>bilet<TAB>neden bekleniyordu")
        out.append((p[0], p[1], p[2]))
    return out


def pending_problems(gates, text):
    """Bekleyen liste: bilet biçimi, kapı gerçekten var, tekrar yok, üst sınır."""
    try:
        rows = pending_list(text)
    except ValueError as e:
        return [str(e)], []
    names = {n for n, _g in gates}
    bad, seen = [], set()
    for ad, ticket, _why in rows:
        if ad not in names:
            bad.append(f"bekleyen listede olmayan kapı: {ad!r} (run_gates.sh'ta yok)")
        if not TICKET_RE.match(ticket):
            bad.append(f"bekleyen {ad!r}: bilet {ticket!r} OST-<sayı> biçiminde değil")
        if ad in seen:
            bad.append(f"bekleyen {ad!r} iki kez yazılmış")
        seen.add(ad)
    if len(rows) > MAX_PENDING:
        bad.append(f"bekleyen kapı sayısı {len(rows)} > {MAX_PENDING}: liste gizli atlama "
                   f"listesine dönüşüyor — MAX_PENDING'i yükseltmek bilinçli karar ister")
    return bad, rows


def read(p):
    return p.read_text(encoding="utf-8") if p.exists() else None


def selftest():
    gates = [("a", "py"), ("b", "heavy"), ("gitar yolu paket bütünlüğü", "dart")]
    good_checks = (
        "jobs:\n  gates-py:\n    steps:\n      - run: bash tools/run_gates.sh --set py\n"
        "  gates-static:\n    steps:\n      - name: Gitar kursu paket bütünlüğü\n"
        "        run: dart run tool/build_guitar_integrity_manifest.dart --check\n"
        + "".join(
            f"  {final}:\n    needs: [" + ", ".join(parts) + "]\n    if: always()\n    steps:\n"
            "      - env:\n          RESULTS: ${{ join(needs.*.result, ' ') }}\n        run: |\n"
            "          [ \"$(echo \"$RESULTS\" | wc -w)\" -eq " + str(len(parts)) + " ] || exit 1\n"
            "          for r in $RESULTS; do [ \"$r\" = \"success\" ] || exit 1; done\n"
            for final, parts in FINAL_JOBS.items()))
    good_heavy = "jobs:\n  mut:\n    steps:\n      - run: bash tools/run_gates.sh --set heavy\n"
    bad = []
    sub = {k: v for k, v in DART_STEPS.items() if k == "gitar yolu paket bütünlüğü"}
    saved = dict(DART_STEPS)
    try:
        DART_STEPS.clear(); DART_STEPS.update(sub)
        p, _ = evaluate(gates, good_checks, good_heavy)
        if p:
            bad.append(f"iyi örnek kırmızı: {p}")
        p, _ = evaluate(gates, good_checks.replace("--set py", "--set fast"), good_heavy)
        if not p:
            bad.append("py işi yanlış komutla yeşil kaldı")
        p, _ = evaluate(gates, good_checks.replace("--check", ""), good_heavy)
        if not p:
            bad.append("dart adımı komutsuz yeşil kaldı")
        p, _ = evaluate(gates, good_checks, None)
        if not p:
            bad.append("heavy iş akışı yokken yeşil kaldı")
        p, _ = evaluate(gates, good_checks.replace(
            "      - run: bash tools/run_gates.sh --set py",
            "      # - run: bash tools/run_gates.sh --set py"), good_heavy)
        if not p:
            bad.append("YORUM satırındaki py komutu işi bağlamış sayıldı")
        p, _ = evaluate(gates + [("yeni", "dart")], good_checks, good_heavy)
        if not p:
            bad.append("eşlemesiz yeni dart kapısı yeşil kaldı")
        for final, parts in FINAL_JOBS.items():
            head = f"  {final}:\n"
            ok = evaluate(gates, good_checks, good_heavy)[0]
            if ok:
                bad.append(f"iyi örnek kırmızı ({final}): {ok}")
            for part in parts:
                dropped = ", ".join(j for j in parts if j != part)
                p, _ = evaluate(gates, good_checks.replace(", ".join(parts), dropped), good_heavy)
                if not p:
                    bad.append(f"son {final} işi {part} parçasını beklemezken yeşil kaldı")
            seg_start = good_checks.index(head)
            nxt = re.search(r"^  [A-Za-z0-9_-]+:\n", good_checks[seg_start + len(head):], re.M)
            seg = good_checks[seg_start:] if nxt is None else good_checks[seg_start:seg_start + len(head) + nxt.start()]
            for label, old, new in (("`if: always()` olmadan", "    if: always()\n", ""),
                                    ("sonuç denetimi olmadan", '[ \"$r\" = \"success\" ] || exit 1', "true"),
                                    ("sayı denetimi olmadan", f"-eq {len(parts)} ] || exit 1", "-ge 0 ]")):
                p, _ = evaluate(gates, good_checks.replace(seg, seg.replace(old, new)), good_heavy)
                if not p:
                    bad.append(f"son {final} işi {label} yeşil kaldı")
            p, _ = evaluate(gates, good_checks.replace(seg, ""), good_heavy)
            if not p:
                bad.append(f"son {final} işi yokken yeşil kaldı")
    finally:
        DART_STEPS.clear(); DART_STEPS.update(saved)
    for snippet in ("continue-on-error: true", "run: foo || true", "    if: false"):
        if not loosening({"x": snippet + "\n"}):
            bad.append(f"gevşetme kalıbı yakalanmadı: {snippet!r}")
    if loosening({"x": "continue-on-error: false\n"}):
        bad.append("continue-on-error: false yanlış-pozitif")
    # Bekleyen liste: biçimsiz bilet, olmayan kapı, tekrar, üst sınır, iyi örnek.
    g2 = [("a", "py"), ("b", "py")]
    for text, want_bad, note in [
        ("a\tOST-1\tneden\n", False, "iyi satır"),
        ("a\tBILET\tneden\n", True, "biçimsiz bilet"),
        ("yok\tOST-1\tneden\n", True, "olmayan kapı"),
        ("a\tOST-1\tn\na\tOST-2\tn\n", True, "aynı kapı iki kez"),
        ("a\tOST-1\n", True, "eksik alan"),
        ("a\tOST-1\tn\nb\tOST-2\tn\n" + "".join(f"c{i}\tOST-{i}\tn\n" for i in range(MAX_PENDING)), True,
         "üst sınır aşıldı"),
    ]:
        got = bool(pending_problems(g2, text)[0])
        if got != want_bad:
            bad.append(f"bekleyen liste ikizi ({note}): sorun={got}, beklenen={want_bad}")
    if bad:
        print("⛔ öz-test:", *bad, sep="\n  - ")
        return 1
    print("✅ check_gate_ci_coverage öz-testi: bağsız kapı, yanlış komut, eksik iş akışı, gevşetme kalıpları yakalanıyor")
    return 0


def main(argv):
    if "--selftest" in argv:
        return selftest()
    checks, heavy = read(CHECKS), read(HEAVY)
    gates = gate_list()
    problems, table = evaluate(gates, checks, heavy)
    problems += loosening({"checks.yml": checks, "gates-heavy.yml": heavy})
    pend_problems, pend_rows = pending_problems(gates, read(PENDING))
    problems += pend_problems
    pend = {ad: ticket for ad, ticket, _ in pend_rows}
    if "--table" in argv:
        print("| # | kapı | küme | CI işi | adım |\n|---|---|---|---|---|")
        for i, (n, g, j, s) in enumerate(table, 1):
            note = f" · BEKLEYEN ({pend[n]}): kırmızı görünür, CI'ı kırmaz" if n in pend else ""
            print(f"| {i} | {n} | {g} | {j} | {s}{note} |")
        print(f"\n{len(table)}/{len(gates)} kapı bir CI işine bağlı; {len(pend)} bekleyen (biletli kırmızı)")
    if problems:
        print(f"⛔ {len(problems)} CI KAPSAMA SORUNU:")
        for p in problems:
            print(f"   - {p}")
        return 1
    if "--table" not in argv:
        print(f"✅ CI kapsaması: {len(table)}/{len(gates)} kapı bir işe bağlı "
              f"(py→gates-py · dart→gates adımları · heavy→gates-heavy), gevşetme kalıbı 0; "
              f"bekleyen biletli kırmızı: {len(pend)} ({', '.join(f'{k}→{v}' for k, v in sorted(pend.items())) or '—'})")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
