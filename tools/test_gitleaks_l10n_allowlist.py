"""OST-272 (KARAR H-48 + H-51): gitleaks, sıkışık l10n katalog biçimini yanlış pozitif saymasın — AMA gerçek bir sırrı da saklamasın.

Sorun (gözlem): H-48 biçiminde (`"<kimlik>":"<metin>",` satır başına bir mesaj, girintisiz) bir metin satırı `key`/`api`
gibi bir sözcükle biterse, bir SONRAKİ satırın 16 haneli onaltılık mesaj kimliği `generic-api-key` kuralınca "sır" sanılır.
Çare yalnız `.gitleaks.toml`daki tek, dar muafiyettir: yalnız `generic-api-key`, yalnız `assets/l10n/<tag>.json`, VE yakalanan
değerin TAMAMI `^[0-9a-f]{16}$` (iki koşul birlikte, condition = AND).

Bu test gerçek gitleaks ikilisini (CI ile aynı 8.30.1) GEÇİCİ git depolarında koşturur; depoya sır benzeri hiçbir değer
yazılmaz: sahte değerler burada, çalışma anında, sabit tohumlu üreteçle üretilir (bu dosya kendisi gitleaks'e takılmaz).

  (i)   gerçek 14 katalog: generic-api-key bulgusu 0
  (ii)  çeviri metninin İÇİNE konmuş sahte anahtar YİNE yakalanır
  (iii) kimlik biçimine uymayan değer (büyük harf 16 hane · 17 hane · karışık harf) "key" sonrasında YİNE yakalanır
  (iv)  yol sabit: alt dizin ve başka klasör muaf DEĞİL
  (v)   pozitif ikiz: aynı fikstürler muafiyetsiz (yalnız varsayılan kurallar) yapılandırmada HEPSİ yakalanır → testin kendisi kör değil
  (vi)  mutasyon: muafiyet silinirse / regex uçları ya da yol uçları (^ $) kalkarsa / yol genişlerse / condition kalkarsa /
        alt dizine izin verilirse test KIRMIZI olur. (`targetRules` ve `regexTarget` alanlarını DAVRANIŞ olarak bu test sınamaz
        — başka kural 16 haneli onaltılık bir değer yakalamıyor; o alanları `tools/check_workflow_hardening.py` birebir sabitler.)

İkili: GITLEAKS_BIN ortam değişkeni, yoksa PATH'teki `gitleaks`. Yoksa yerelde ATLANIR; CI'da (security.yml `gitleaks` işi)
GITLEAKS_REQUIRED=1 verilir ve ikili yoksa ATLANMAZ, KIRMIZIDIR.
"""
import json
import math
import os
import random
import re
import shutil
import signal
import subprocess
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CONFIG_TEXT = (ROOT / ".gitleaks.toml").read_text(encoding="utf-8")
DEFAULT_ONLY = '[extend]\nuseDefault = true\n'
GITLEAKS = None


def find_gitleaks():
    env = os.environ.get("GITLEAKS_BIN")
    if env:
        p = Path(env)
        return str(p.resolve()) if p.is_file() else None
    return shutil.which("gitleaks")


def setUpModule():
    global GITLEAKS
    GITLEAKS = find_gitleaks()
    if GITLEAKS is None:
        if os.environ.get("GITLEAKS_REQUIRED") == "1":
            raise AssertionError("gitleaks ikilisi yok ama GITLEAKS_REQUIRED=1: bu test CI'da ATLANAMAZ")
        raise unittest.SkipTest("gitleaks ikilisi yok (yerel koşu); CI'da security.yml `gitleaks` işi koşturur")


# --- sahte değer üreteçleri (çalışma anında; kaynakta sabit sır benzeri metin YOK) -------------------------------

def entropy(s):
    return -sum(s.count(c) / len(s) * math.log2(s.count(c) / len(s)) for c in set(s))


def make(rng, alphabet, n, min_entropy=3.6):
    """`alphabet`ten n karakter; Shannon entropisi `min_entropy` altındaysa yeniden dener (kural eşiği 3.5)."""
    while True:
        v = "".join(rng.choice(alphabet) for _ in range(n))
        if entropy(v) >= min_entropy:
            return v


HEX = "0123456789abcdef"
ALNUM = "abcdefghijklmnopqrstuvwxyz0123456789"
MIXED = "ghijklmnopqrstuvwxyz0123456789abcdef"   # onaltılık dışı harfler de içerir


def catalog(*pairs):
    """assets/l10n/<tag>.json'ın gerçek biçimi (tool/build_message_ids.py `dump_catalog`: indent=0, sıkışık)."""
    data = {"schemaVersion": 1, "locale": "en", "messages": dict(pairs)}
    return json.dumps(data, ensure_ascii=False, indent=0, separators=(",", ":")) + "\n"


def fixtures():
    """{depo içi yol: (metin, beklenen: 'muaf' | 'yakalanir')}. Her dosya TEK bir durumu sınar."""
    rng = random.Random(20261204)
    # kimlikler sabit sayıda 16 hane; metin "key." ile biter → sonraki satırın kimliği tetikleyici
    lead = make(rng, HEX, 16)
    out = {}
    # POZİTİF: asıl yanlış pozitif — 16 haneli küçük onaltılık kimlik, "key." sonrası
    out["assets/l10n/pos.json"] = (catalog((lead, "Play one chord per key."), (make(rng, HEX, 16), "Next line")), "muaf")
    # (ii) çeviri metninin içinde sahte anahtar (32 karakter alfasayısal) — kimlikler normal
    secret = make(rng, ALNUM, 32)
    out["assets/l10n/neg_text.json"] = (
        catalog((make(rng, HEX, 16), f"Set api_key: {secret} to continue"), (make(rng, HEX, 16), "Next line")), "yakalanir")
    # (iii) kimlik biçimine uymayan değer "key." sonrasında
    out["assets/l10n/neg_upper.json"] = (   # 16 hane ama BÜYÜK harf
        catalog((lead, "Play one chord per key."), (make(rng, HEX.upper(), 16), "Next line")), "yakalanir")
    out["assets/l10n/neg_17.json"] = (      # 17 hane küçük onaltılık
        catalog((lead, "Play one chord per key."), (make(rng, HEX, 17), "Next line")), "yakalanir")
    out["assets/l10n/neg_mixed.json"] = (   # 16 karakter ama onaltılık olmayan harfler
        catalog((lead, "Play one chord per key."), (make(rng, MIXED, 16), "Next line")), "yakalanir")
    # (iv) yol sabit: aynı muaf içerik, ama alt dizinde / başka klasörde
    pos_text = catalog((lead, "Play one chord per key."), (make(rng, HEX, 16), "Next line"))
    out["assets/l10n/sub/pos.json"] = (pos_text, "yakalanir")
    out["assets/other/pos.json"] = (pos_text, "yakalanir")
    out["lib/pos.json"] = (pos_text, "yakalanir")
    out["assets/l10n/pos.json.bak"] = (pos_text, "yakalanir")      # yol sonu ($) sabit: başka uzantı muaf değil
    out["vendor/assets/l10n/pos.json"] = (pos_text, "yakalanir")   # yol başı (^) sabit: ön ek muaf değil
    return out


# --- gitleaks çalıştırıcı ------------------------------------------------------------------------------------------

#: Alt süreç ortamı: git'in arka plana geçebilen işleri (otomatik bakım/gc, fsmonitor) KAPALI; komut istemi yok.
#: (CI olayı #291 e225706b: test geçti ama iş "orphan processes" sonrası takıldı.) gitleaks'in kendi `git log` çocukları da bunu miras alır.
GIT_ENV = {**os.environ, "GIT_CONFIG_GLOBAL": os.devnull, "GIT_CONFIG_SYSTEM": os.devnull,
           "GIT_TERMINAL_PROMPT": "0", "GIT_CONFIG_COUNT": "3",
           "GIT_CONFIG_KEY_0": "gc.auto", "GIT_CONFIG_VALUE_0": "0",
           "GIT_CONFIG_KEY_1": "maintenance.auto", "GIT_CONFIG_VALUE_1": "false",
           "GIT_CONFIG_KEY_2": "core.fsmonitor", "GIT_CONFIG_VALUE_2": "false"}
TIMEOUT = 120          # sn; her alt süreç için
TMP_PREFIX = "ostinato-gl-l10n-"   # bu testin geçici dizinleri: artık süreç taramasının benzersiz işareti


def module_env():
    return GIT_ENV


def kill_group(pgid):
    try:
        os.killpg(pgid, signal.SIGKILL)
    except (ProcessLookupError, PermissionError):
        pass


def run_cmd(cmd):
    """Alt süreç: stdin kapalı, kendi süreç grubunda, ZAMAN AŞIMLI; bitince (ve aşımda) grubun kalanı öldürülür.
    Dönüş: (çıkış kodu, stdout, stderr). Aşımda sessizce asılmaz: AssertionError."""
    p = subprocess.Popen(cmd, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True,
                         env=GIT_ENV, start_new_session=True)
    try:
        out, err = p.communicate(timeout=TIMEOUT)
    except subprocess.TimeoutExpired:
        kill_group(p.pid)
        p.communicate()
        raise AssertionError(f"alt süreç {TIMEOUT} sn içinde bitmedi (öldürüldü): {' '.join(map(str, cmd[:6]))}")
    finally:
        kill_group(p.pid)
    return p.returncode, out, err


def stray_processes(marker):
    """Komut satırında ya da çalışma dizininde `marker` geçen canlı süreçler [(pid, komut)] (bu süreç hariç).
    Linux'ta /proc (cwd + cmdline), her yerde `ps`; arka plana kaçmış süreçler de görünür."""
    me = os.getpid()
    found = {}
    proc = Path("/proc")
    if proc.is_dir():
        for d in proc.iterdir():
            if not d.name.isdigit() or int(d.name) == me:
                continue
            try:
                cwd = os.readlink(d / "cwd")
                cmd = (d / "cmdline").read_bytes().replace(b"\0", b" ").decode(errors="replace").strip()
            except OSError:
                continue
            if marker in cwd or marker in cmd:
                found[int(d.name)] = cmd or f"(cwd {cwd})"
    try:
        r = subprocess.run(["ps", "-A", "-o", "pid=,command="], capture_output=True, text=True, timeout=30,
                           stdin=subprocess.DEVNULL)
        for line in r.stdout.splitlines():
            pid, _, cmd = line.strip().partition(" ")
            if pid.isdigit() and int(pid) != me and marker in cmd and not cmd.startswith("ps -A -o"):
                found.setdefault(int(pid), cmd.strip())
    except (OSError, subprocess.SubprocessError):
        pass
    return sorted(found.items())


def git(repo, *args):
    code, _, err = run_cmd(["git", "-c", "user.name=test", "-c", "user.email=test@example.invalid", "-c", "commit.gpgsign=false",
                            "-C", str(repo), *args])
    if code != 0:
        raise AssertionError(f"git {' '.join(args[:2])} çıkış {code}: {err[-300:]}")


def scan(files, config_text):
    """`files` {yol: metin} → geçici git deposu (tek commit) → gitleaks git → [(RuleID, File)].
    Çıkışta temp dizinine bağlı artık süreç kalmışsa öldürülür VE test KIRMIZI olur (işi sessizce asmasın)."""
    with tempfile.TemporaryDirectory(prefix=TMP_PREFIX) as tmp:
        repo = Path(tmp) / "repo"
        repo.mkdir()
        git(repo, "init", "-q")
        for rel, text in files.items():
            p = repo / rel
            p.parent.mkdir(parents=True, exist_ok=True)
            p.write_text(text, encoding="utf-8")
        git(repo, "add", "--", ".")
        git(repo, "commit", "-q", "-m", "fikstur")
        cfg = Path(tmp) / "gitleaks.toml"
        cfg.write_text(config_text, encoding="utf-8")
        report = Path(tmp) / "rapor.json"
        code, _, err = run_cmd([GITLEAKS, "git", "--no-banner", "--redact", "--exit-code", "0", "--config", str(cfg),
                                "--report-format", "json", "--report-path", str(report), str(repo)])
        if code != 0:
            raise AssertionError(f"gitleaks çalışamadı (çıkış {code}): {err[-400:]}")
        findings = json.loads(report.read_text(encoding="utf-8")) if report.is_file() else []
        stray = stray_processes(os.path.realpath(tmp))
        for pid, _ in stray:
            try:
                os.kill(pid, signal.SIGKILL)
            except OSError:
                pass
        if stray:
            raise AssertionError(f"tarama sonrası temp dizinine bağlı artık süreç kaldı (öldürüldü): {stray}")
        return [(f["RuleID"], f["File"]) for f in findings]


def evaluate(config_text):
    """Fikstürleri verilen yapılandırmayla tarar; beklentiyi bozan her durum için bir sorun metni döndürür."""
    fx = fixtures()
    hits = scan({rel: text for rel, (text, _) in fx.items()}, config_text)
    problems = []
    for rel, (_, expect) in fx.items():
        caught = [rule for rule, f in hits if f == rel]
        if expect == "muaf" and caught:
            problems.append(f"{rel}: muaf olmalıydı ama yakalandı ({caught})")
        if expect == "yakalanir" and "generic-api-key" not in caught:
            problems.append(f"{rel}: yakalanmalıydı ama KAÇTI ({caught})")
    return problems


class RealCatalogs(unittest.TestCase):
    def test_real_catalogs_have_no_generic_api_key_finding(self):
        """(i) Paketteki 14 katalog (CI taramasının gördüğü biçimde): bugün KIRMIZI, muafiyetle YEŞİL."""
        cats = sorted((ROOT / "assets" / "l10n").glob("*.json"))
        self.assertEqual(len(cats), 14, "paketteki dil kataloğu sayısı 14 olmalı")
        files = {f"assets/l10n/{p.name}": p.read_text(encoding="utf-8") for p in cats}
        hits = [(rule, f) for rule, f in scan(files, CONFIG_TEXT)]
        self.assertEqual([h for h in hits if h[0] == "generic-api-key"], [], f"katalogda generic-api-key bulgusu: {hits}")
        self.assertEqual(hits, [], f"katalogda başka kuraldan bulgu (sır olabilir; DUR): {hits}")


class Fixtures(unittest.TestCase):
    def test_fixtures_are_well_formed(self):
        """Üreteç kuralı: kimlikler gerçekten istenen biçimde, entropi eşiğin üstünde (fikstür kör değil)."""
        rng = random.Random(1)
        self.assertRegex(make(rng, HEX, 16), r"^[0-9a-f]{16}$")
        self.assertRegex(make(rng, HEX, 17), r"^[0-9a-f]{17}$")
        self.assertRegex(make(rng, HEX.upper(), 16), r"^[0-9A-F]{16}$")
        fx = fixtures()
        # "karışık" fikstürün son kimliği (tetikleyici) gerçekten onaltılık-dışı karakter taşımalı
        ids = list(json.loads(fx["assets/l10n/neg_mixed.json"][0])["messages"])
        self.assertIsNone(re.fullmatch(r"[0-9a-f]{16}", ids[-1]), "karışık fikstür aslında 16 hane onaltılık")
        for text, _ in fx.values():
            self.assertNotIn("\n  ", text, "katalog fikstürü girintisiz (H-48 biçimi) olmalı")

    def test_without_any_exemption_every_fixture_is_caught(self):
        """(v) Pozitif ikiz: muafiyetsiz yapılandırmada HER fikstür yakalanır (muaf beklenenler dahil) → test kör değil."""
        fx = fixtures()
        hits = scan({rel: text for rel, (text, _) in fx.items()}, DEFAULT_ONLY)
        for rel in fx:
            self.assertIn(("generic-api-key", rel), hits, f"{rel}: varsayılan kurallar bile yakalamıyor (fikstür kör)")


class RepoConfig(unittest.TestCase):
    def test_repo_config_exempts_only_the_catalog_id_pattern(self):
        """(i)-(iv) Depodaki .gitleaks.toml: pozitif muaf; (ii)(iii)(iv) yakalanır."""
        self.assertEqual(evaluate(CONFIG_TEXT), [])


class Mutations(unittest.TestCase):
    """(vi) Muafiyeti gevşeten her değişiklik, yukarıdaki değerlendirmeyi KIRMIZI yapmalı."""

    def assertCaught(self, mutated, why):
        self.assertNotEqual(mutated, CONFIG_TEXT, f"mutasyon uygulanamadı ({why}): yapılandırmada beklenen satır yok")
        self.assertNotEqual(evaluate(mutated), [], f"mutasyon test tarafından YAKALANMADI: {why}")

    def test_removing_the_exemption_turns_positive_red(self):
        self.assertCaught(DEFAULT_ONLY, "muafiyet silindi → pozitif fikstür yakalanır (yanlış pozitif geri)")

    def test_removing_regex_anchors_lets_wrong_shapes_escape(self):
        self.assertCaught(CONFIG_TEXT.replace("^[0-9a-f]{16}$", "[0-9a-f]{16}"), "regex uçları (^ $) kaldırıldı")

    def test_widening_paths_lets_other_folders_escape(self):
        m = re.search(r"paths\s*=\s*\[\s*'''[^']*'''\s*\]", CONFIG_TEXT)
        self.assertIsNotNone(m, "paths satırı bulunamadı")
        self.assertCaught(CONFIG_TEXT.replace(m.group(0), "paths = ['''.*''']"), "paths genişletildi (her yol)")

    def test_allowing_subdirectories_lets_nested_files_escape(self):
        self.assertCaught(CONFIG_TEXT.replace("[^/]+", ".+"), "alt dizine izin verildi")

    def test_removing_path_end_anchor_lets_other_extensions_escape(self):
        self.assertCaught(CONFIG_TEXT.replace("\\.json$'''", "\\.json'''"), "paths sonundaki $ kaldırıldı")

    def test_removing_path_start_anchor_lets_prefixed_paths_escape(self):
        self.assertCaught(CONFIG_TEXT.replace("'''^assets/l10n", "'''assets/l10n"), "paths başındaki ^ kaldırıldı")

    def test_dropping_condition_and_lets_either_match_exempt(self):
        m = re.search(r'^condition\s*=\s*"AND"\s*\n', CONFIG_TEXT, re.M)
        self.assertIsNotNone(m, "condition = \"AND\" satırı bulunamadı")
        self.assertCaught(CONFIG_TEXT.replace(m.group(0), ""), "condition AND kaldırıldı (varsayılan OR)")


class ProcessHygiene(unittest.TestCase):
    """CI olayı (#291 e225706b): test geçti ama iş "orphan processes" sonrası takıldı ve zaman aşımıyla İPTAL oldu.
    Test, başlattığı hiçbir süreci (git, gitleaks, otomatik bakım/arka plan işleri) arkada BIRAKMAMALI; bırakırsa bulup
    öldürür ve kırmızı olur (işi sessizce asmasın, nedeni görünsün)."""

    def test_subprocess_environment_disables_background_git_work(self):
        env = module_env()
        pairs = {env[f"GIT_CONFIG_KEY_{i}"]: env[f"GIT_CONFIG_VALUE_{i}"] for i in range(int(env["GIT_CONFIG_COUNT"]))}
        self.assertEqual(pairs.get("gc.auto"), "0")
        self.assertEqual(pairs.get("maintenance.auto"), "false")
        self.assertEqual(pairs.get("core.fsmonitor"), "false")
        self.assertEqual(env.get("GIT_TERMINAL_PROMPT"), "0")

    def test_stray_process_detector_sees_a_detached_process_in_the_temp_dir(self):
        """Dedektörün kendisi kör olmasın: temp dizinini komut satırında taşıyan, oturumdan ayrılmış bir süreç bulunmalı."""
        with tempfile.TemporaryDirectory(prefix=TMP_PREFIX) as tmp:
            real = os.path.realpath(tmp)
            p = subprocess.Popen(["python3", "-c", "import time; time.sleep(60)", real], start_new_session=True,
                                 stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            try:
                found = stray_processes(real)
                self.assertIn(p.pid, [pid for pid, _ in found], f"dedektör ayrılmış süreci görmedi: {found}")
            finally:
                p.kill()
                p.wait()
            self.assertEqual([pid for pid, _ in stray_processes(real) if pid == p.pid], [])

    def test_scan_leaves_no_process_behind(self):
        """Gerçek tarama (git init/commit + gitleaks) sonrası temp dizinine bağlı süreç kalmaz."""
        self.assertEqual(scan({"assets/l10n/pos.json": fixtures()["assets/l10n/pos.json"][0]}, CONFIG_TEXT), [])
        left = stray_processes(TMP_PREFIX)   # bu testin benzersiz geçici dizin önekini taşıyan süreç kalmamalı
        self.assertEqual(left, [], f"testten artık süreç kaldı: {left}")


if __name__ == "__main__":
    unittest.main()
