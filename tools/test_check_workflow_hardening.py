"""OST-089: CI sertleştirme bekçisi — yeşil (sertleşmiş mini ağaç + gerçek ağaç) ve her kural için sabotajda kırmızı."""
import datetime
import tempfile
import unittest
from pathlib import Path

import check_workflow_hardening as g

#: bugünden 90 gün sonrası: muafiyet süresi "bugüne göre" sınanır, takvim geçince test bayatlamaz.
UNTIL = (datetime.date.today() + datetime.timedelta(days=10)).isoformat()
SHA ="11bd71901bbe5b1630ceea73d27597364c9af683"

GOOD_CHECKS = f"""name: checks
on:
  pull_request:
permissions:
  contents: read
jobs:
  gates:
    name: gates
    runs-on: ubuntu-24.04
    env:
      MOTION_CORE_RO_TOKEN: ${{{{ secrets.MOTION_CORE_RO_TOKEN }}}}
    steps:
      # actions/checkout v4.2.2
      - uses: actions/checkout@{SHA}
      - name: erişim
        if: ${{{{ env.MOTION_CORE_RO_TOKEN != '' }}}}
        run: echo ok
"""

GOOD_SECURITY = f"""name: security
on:
  pull_request:
permissions:
  contents: read
jobs:
  scan:
    name: scan
    runs-on: ubuntu-24.04
    steps:
      - uses: actions/checkout@{SHA}
        with:
          fetch-depth: 0
      - name: osv-scanner
        run: |
          curl -o osv-scanner x
          echo "abc  osv-scanner" | sha256sum -c -
          ./osv-scanner scan -r .
      - name: gitleaks
        run: gitleaks git .
      - name: l10n muafiyet testi
        env:
          GITLEAKS_BIN: ./gitleaks
          GITLEAKS_REQUIRED: "1"
        run: python3 tools/test_gitleaks_l10n_allowlist.py
"""

#: OST-272 (KARAR H-48 + H-51): .gitleaks.toml'daki TEK izinli muafiyet (l10n katalog kimliği yanlış pozitifi).
F_BLOCK = """[[allowlists]]
description = "l10n katalogları: sıkışık biçimde bir sonraki mesaj kimliği generic-api-key sanılıyor (OST-272, H-51)"
condition = "AND"
targetRules = ["generic-api-key"]
paths = ['''^assets/l10n/[^/]+\\.json$''']
regexTarget = "secret"
regexes = ['''^[0-9a-f]{16}$''']
"""
GITLEAKS_TOML = '[extend]\nuseDefault = true\n' + F_BLOCK

GOOD_FILES = {
    ".github/workflows/checks.yml": GOOD_CHECKS,
    ".github/workflows/security.yml": GOOD_SECURITY,
    ".github/dependabot.yml": 'version: 2\nupdates:\n  - package-ecosystem: "github-actions"\n    directory: "/"\n    schedule:\n      interval: "weekly"\n',
    ".github/CODEOWNERS": "* @owner\n",
    "SECURITY.md": "# Güvenlik\nGitHub üzerinden bildirin.\n",
    ".gitleaks.toml": GITLEAKS_TOML,
    "osv-scanner.toml": ('[[IgnoredVulns]]\nid = "GHSA-aaaa-bbbb-cccc"\neffectiveUntil = ' + UNTIL + '\n'
                         'reason = "paket=com.example:lib@1.2.3; bilet=OST-186; geçişli bağımlılık. '
                         'Kanıtlanmış erişilemez değil: uygulama kodunda saldırganın girdi verebileceği yol bulunmadı; '
                         'kütüphane içi yollar doğrulanmadı."\n'),
    "sbom/ostinato.cdx.json": '{"components": [{"purl": "pkg:maven/com.example/lib@1.2.3"}]}',
}


def tree(files):
    d = tempfile.TemporaryDirectory()
    root = Path(d.name)
    for rel, text in files.items():
        p = root / rel
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_text(text, encoding="utf-8")
    return d, root


def run(files):
    d, root = tree(files)
    with d:
        problems, _ = g.scan(root)
    return [f"{w}: {m}" for w, m in problems]


def sabotage(rel, old, new):
    files = dict(GOOD_FILES)
    assert old in files[rel], (rel, old)
    files[rel] = files[rel].replace(old, new)
    return run(files)


class WorkflowHardeningTests(unittest.TestCase):
    def setUp(self):
        # Sert tavan (H-21) gerçek takvime bağlıdır; mini ağaç testleri "bugün+10" kullanır → tavanı kapat.
        # Tavanın kendisi ayrı testte (test_hard_cap_*) açık sınanır.
        self._cap = g.EXEMPTION_HARD_CAP
        g.EXEMPTION_HARD_CAP = None

    def tearDown(self):
        g.EXEMPTION_HARD_CAP = self._cap

    def assertRed(self, problems, needle):
        self.assertTrue(any(needle in p for p in problems), (needle, problems))

    def test_hardened_mini_tree_is_green(self):
        self.assertEqual(run(GOOD_FILES), [])

    def test_real_tree_is_green(self):
        problems, files = g.scan(g.ROOT)
        self.assertEqual(problems, [])
        self.assertIn(".github/workflows/security.yml", files)

    def test_missing_top_level_permissions_is_red(self):
        self.assertRed(sabotage(".github/workflows/checks.yml", "permissions:\n  contents: read\n", ""),
                       "`permissions:` yok")

    def test_write_permission_is_red(self):
        self.assertRed(sabotage(".github/workflows/checks.yml", "  contents: read\n", "  contents: write\n"),
                       "yalnız read/none")
        self.assertRed(sabotage(".github/workflows/checks.yml", "    runs-on: ubuntu-24.04\n",
                                "    runs-on: ubuntu-24.04\n    permissions:\n      issues: write\n"),
                       "yazma izni")

    def test_tag_instead_of_sha_is_red(self):
        self.assertRed(sabotage(".github/workflows/checks.yml", f"actions/checkout@{SHA}", "actions/checkout@v4"),
                       "40 karakterli SHA")

    def test_short_or_uppercase_sha_is_red(self):
        self.assertRed(sabotage(".github/workflows/checks.yml", f"@{SHA}", f"@{SHA[:39]}"), "40 karakterli SHA")
        self.assertRed(sabotage(".github/workflows/checks.yml", f"@{SHA}", f"@{SHA.upper().replace('B', 'Z')}"),
                       "40 karakterli SHA")

    def test_commented_out_tag_does_not_count(self):
        files = dict(GOOD_FILES)
        files[".github/workflows/checks.yml"] += "      # - uses: actions/checkout@v4\n"
        self.assertEqual(run(files), [])

    def test_latest_runner_is_red(self):
        self.assertRed(sabotage(".github/workflows/checks.yml", "ubuntu-24.04", "ubuntu-latest"),
                       "`*-latest` koşucu etiketi")

    def test_step_env_not_visible_to_own_if_is_red(self):
        broken = GOOD_CHECKS.replace(
            "    env:\n      MOTION_CORE_RO_TOKEN: ${{ secrets.MOTION_CORE_RO_TOKEN }}\n", "").replace(
            "        run: echo ok\n",
            "        env:\n          MOTION_CORE_RO_TOKEN: ${{ secrets.MOTION_CORE_RO_TOKEN }}\n        run: echo ok\n")
        files = dict(GOOD_FILES)
        files[".github/workflows/checks.yml"] = broken
        self.assertRed(run(files), "adımın `env:`inde")

    def test_job_level_env_with_if_is_green(self):
        self.assertEqual(run(GOOD_FILES), [])

    def test_missing_repo_files_are_red(self):
        for rel in (".github/dependabot.yml", ".github/CODEOWNERS", "SECURITY.md", ".gitleaks.toml",
                    "osv-scanner.toml", ".github/workflows/security.yml"):
            files = {k: v for k, v in GOOD_FILES.items() if k != rel}
            self.assertRed(run(files), rel)

    def test_dependabot_without_actions_or_schedule_is_red(self):
        self.assertRed(sabotage(".github/dependabot.yml", "github-actions", "npm"), "github-actions")
        self.assertRed(sabotage(".github/dependabot.yml", "    schedule:\n      interval: \"weekly\"\n", ""),
                       "schedule")

    def test_email_in_security_or_codeowners_is_red(self):
        self.assertRed(sabotage("SECURITY.md", "GitHub üzerinden", "kisi@example.com ya da GitHub üzerinden"),
                       "e-posta")
        self.assertRed(sabotage(".github/CODEOWNERS", "@owner", "kisi@example.com"), "@tutamaç")

    def test_osv_exemption_without_reason_or_expiry_is_red(self):
        files = dict(GOOD_FILES)
        files["osv-scanner.toml"] = "\n".join(
            'reason = "x"' if l.startswith("reason") else l for l in files["osv-scanner.toml"].splitlines()) + "\n"
        self.assertRed(run(files), "reason")
        self.assertRed(sabotage("osv-scanner.toml", f"effectiveUntil = {UNTIL}\n", ""), "effectiveUntil")
        self.assertRed(sabotage("osv-scanner.toml", f"effectiveUntil = {UNTIL}\n", "effectiveUntil = 2099-01-01\n"),
                       "günden uzak")
        self.assertRed(sabotage("osv-scanner.toml", "effectiveUntil", "ignoreUntil"), "ignoreUntil")

    def test_osv_expired_exemption_is_red(self):
        # H-21 md.2 "tarih geçince adım KIRMIZI": bekçi dolmuş girişi reddeder (osv-scanner'ın kendisi de
        # tarih geçince açığı yeniden bildirir; yerel kanıt: ost-089/osv-sure-dolunca.txt).
        past = (datetime.date.today() - datetime.timedelta(days=1)).isoformat()
        self.assertRed(sabotage("osv-scanner.toml", f"effectiveUntil = {UNTIL}\n", f"effectiveUntil = {past}\n"),
                       "DOLDU")

    def test_hard_cap_is_enforced_and_real_cap_is_h21(self):
        self.assertEqual(self._cap, datetime.date(2026, 12, 17))
        g.EXEMPTION_HARD_CAP = datetime.date.today() + datetime.timedelta(days=5)
        self.assertRed(sabotage("osv-scanner.toml", f"effectiveUntil = {UNTIL}\n",
                                f"effectiveUntil = {UNTIL}\n"), "sert tavanı")

    def test_osv_exemption_is_bound_to_one_advisory_one_package_one_version(self):
        for bad in ("GHSA-*", "GHSA-aaaa", "CVE-*", "*"):
            self.assertRed(sabotage("osv-scanner.toml", "GHSA-aaaa-bbbb-cccc", bad), "tek tek danışma kimliği")
        # paket@sürüm SBOM'da yoksa (sürüm yükseldi/bayat) kırmızı:
        self.assertRed(sabotage("osv-scanner.toml", "lib@1.2.3", "lib@9.9.9"), "SBOM'da yok")
        self.assertRed(sabotage("osv-scanner.toml", "paket=com.example:lib@1.2.3; ", ""), "paket=<grup:ad>@<sürüm>")
        self.assertRed(sabotage("osv-scanner.toml", "bilet=OST-186; ", ""), "bilet=OST")
        self.assertRed(sabotage("osv-scanner.toml", "Kanıtlanmış erişilemez değil", "Erişilemez"), "zorunlu açıklama")

    def test_osv_package_overrides_and_gitleaksignore_are_red(self):
        self.assertRed(sabotage("osv-scanner.toml", "[[IgnoredVulns]]",
                                '[[PackageOverrides]]\nname = "x"\nignore = true\n\n[[IgnoredVulns]]'),
                       "PackageOverrides")
        files = dict(GOOD_FILES)
        files[".gitleaksignore"] = "abc:def:1\n"
        self.assertRed(run(files), ".gitleaksignore")

    def test_allowlist_needs_its_own_description_not_a_neighbours(self):
        base = 'title = "Başka bir description gibi görünen ama muafiyete ait olmayan başlık"\n'
        bad = base + '[extend]\nuseDefault = true\n[[allowlists]]\npaths = ["x"]\n'
        self.assertRed(sabotage(".gitleaks.toml", "[extend]\nuseDefault = true\n", bad), "description")

    def test_invalid_yaml_unquoted_colon_in_name_is_red(self):
        self.assertRed(sabotage(".github/workflows/security.yml", "- name: osv-scanner\n",
                                "- name: osv: tarama\n"), "`: `")

    def test_runs_on_non_plain_forms_are_red(self):
        for bad in ("[ubuntu-24.04]", "${{ matrix.os }}", "{ labels: x }", "[ubuntu-latest]"):
            self.assertRed(sabotage(".github/workflows/checks.yml", "runs-on: ubuntu-24.04", f"runs-on: {bad}"),
                           "runs-on")
        self.assertRed(sabotage(".github/workflows/checks.yml", "    runs-on: ubuntu-24.04\n",
                                "    runs-on: ubuntu-24.04\n    strategy:\n      matrix:\n        os: [ubuntu-latest]\n"),
                       "-latest")

    def test_write_permission_flow_and_quoted_forms_are_red(self):
        for bad in ("{ contents: write }", '"write"', "write-all"):
            self.assertRed(sabotage(".github/workflows/checks.yml", "    runs-on: ubuntu-24.04\n",
                                    f"    runs-on: ubuntu-24.04\n    permissions: {bad}\n"), "")
        self.assertRed(sabotage(".github/workflows/checks.yml", "    runs-on: ubuntu-24.04\n",
                                '    runs-on: ubuntu-24.04\n    permissions:\n      "contents": "write"\n'),
                       "yazma izni")

    def test_flow_style_uses_with_tag_is_red(self):
        self.assertRed(sabotage(".github/workflows/checks.yml", "      - name: erişim\n",
                                "      - { uses: actions/setup-node@v4 }\n      - name: erişim\n"),
                       "40 karakterli SHA")

    def test_forbidden_patterns_are_red(self):
        for add, needle in (("on:\n  pull_request_target:\n", "pull_request_target"),):
            self.assertRed(sabotage(".github/workflows/checks.yml", "on:\n  pull_request:\n", add), needle)
        for line, needle in (("        continue-on-error: true\n", "continue-on-error"),
                             ("        run: echo ok || true\n", "|| true"),
                             ("        run: curl -s https://x | bash\n", "kabuğa")):
            self.assertRed(sabotage(".github/workflows/security.yml", "      - name: gitleaks\n",
                                    "      - name: ekstra\n" + line + "      - name: gitleaks\n"), needle)
        files = dict(GOOD_FILES)
        files[".github/workflows/security.yml"] = GOOD_SECURITY.replace(
            "sha256sum -c -", "sha256sum -c - || true")
        self.assertRed(run(files), "|| true")

    def test_gitleaks_allowlist_without_description_is_red(self):
        bad = '[extend]\nuseDefault = true\n[[allowlists]]\npaths = ["x"]\n'
        self.assertRed(sabotage(".gitleaks.toml", "[extend]\nuseDefault = true\n", bad), "gerekçe")
        # gerekçeli ikinci muafiyet de KIRMIZI: sayı tam 1 (OST-272, H-51) — gerekçe tek başına yetmez
        ok = bad + 'description = "Sahte anahtar örneği içeren test verisi"\n'
        self.assertRed(sabotage(".gitleaks.toml", "[extend]\nuseDefault = true\n", ok), "tam 1")

    # --- OST-272 (H-51): l10n muafiyeti TEK ve DAR; genişletilirse KIRMIZI (testler iletiye bağlı, kural numarasına değil) ---
    def toml(self, text):
        files = dict(GOOD_FILES)
        files[".gitleaks.toml"] = text
        return run(files)

    def test_gitleaks_l10n_exemption_exact_form_is_green(self):
        self.assertEqual(self.toml(GITLEAKS_TOML), [])

    def test_gitleaks_exemption_count_must_be_exactly_one(self):
        self.assertRed(self.toml('[extend]\nuseDefault = true\n'), "tam 1")            # sıfır
        self.assertRed(self.toml(GITLEAKS_TOML + "\n" + F_BLOCK), "tam 1")             # iki (aynı)
        second = F_BLOCK.replace("^assets/l10n", "^other")
        self.assertRed(self.toml(GITLEAKS_TOML + "\n" + second), "tam 1")              # iki (farklı)
        self.assertRed(self.toml(GITLEAKS_TOML + '\n[allowlist]\ndescription = "küresel muafiyet gerekçesi"\npaths = ["x"]\n'),
                       "tam 1")                                                         # küresel [allowlist]

    def test_gitleaks_exemption_must_be_root_allowlists_table(self):
        nested = ('[extend]\nuseDefault = true\n[[rules]]\nid = "x"\nregex = "y"\n[[rules.allowlists]]\n'
                  + F_BLOCK.split("\n", 1)[1])
        problems = self.toml(nested)
        self.assertTrue(any("kök" in p or "beklenmeyen üst düzey" in p for p in problems), problems)

    def test_every_field_of_the_exemption_is_pinned(self):
        cases = {
            "`paths`": [("^assets/l10n/[^/]+\\.json$", ".*"),                  # her yol
                        ("^assets/l10n/[^/]+\\.json$", "^assets/l10n/.+\\.json$"),  # alt dizin
                        ("^assets/l10n/[^/]+\\.json$", "assets/l10n/[^/]+\\.json")],  # uçlar kalktı
            "`regexes`": [("^[0-9a-f]{16}$", "[0-9a-f]{16}"),                  # uçlar kalktı
                          ("^[0-9a-f]{16}$", "^[0-9a-f]{16,}$"),               # 17+ hane
                          ("^[0-9a-f]{16}$", "^[0-9a-fA-F]{16}$"),             # büyük harf
                          ("^[0-9a-f]{16}$", ".*")],
            "`targetRules`": [('["generic-api-key"]', '["generic-api-key", "aws-access-token"]'),
                              ('["generic-api-key"]', '[]')],
            "`condition`": [('condition = "AND"', 'condition = "OR"'), ('condition = "AND"\n', "")],
            "`regexTarget`": [('regexTarget = "secret"', 'regexTarget = "line"'), ('regexTarget = "secret"\n', "")],
        }
        for needle, edits in cases.items():
            for old, new in edits:
                self.assertIn(old, GITLEAKS_TOML, old)
                self.assertRed(self.toml(GITLEAKS_TOML.replace(old, new)), needle)

    def test_gitleaks_exemption_extra_fields_and_sections_are_red(self):
        for extra in ('commits = ["abc"]\n', 'stopwords = ["x"]\n', 'foo = 1\n'):
            self.assertRed(self.toml(GITLEAKS_TOML + extra), "beklenmeyen alan")
        self.assertRed(self.toml(GITLEAKS_TOML.replace("useDefault = true", "useDefault = true\ndisabledRules = ['generic-api-key']")),
                       "extend")
        self.assertRed(self.toml(GITLEAKS_TOML.replace("useDefault = true", "useDefault = false")), "extend")
        self.assertRed(self.toml(GITLEAKS_TOML + '\n[[rules]]\nid = "x"\nregex = "y"\n'), "üst düzey")

    # --- OST-272 (H-51): l10n muafiyet testi CI'da ATLANMADAN koşar (gitleaks ikilisi yalnız security.yml `gitleaks` işinde) ---
    STEP = ("      - name: l10n muafiyet testi\n        env:\n          GITLEAKS_BIN: ./gitleaks\n"
            "          GITLEAKS_REQUIRED: \"1\"\n        run: python3 tools/test_gitleaks_l10n_allowlist.py\n")

    def test_gitleaks_l10n_test_step_is_required_in_ci(self):
        self.assertRed(sabotage(".github/workflows/security.yml", self.STEP, ""), "muafiyet testi")

    def test_gitleaks_l10n_test_step_must_come_after_the_scan(self):
        scan_step = "      - name: gitleaks\n        run: gitleaks git .\n"
        self.assertRed(sabotage(".github/workflows/security.yml", scan_step + self.STEP, self.STEP + scan_step), "SONRA")

    def test_gitleaks_l10n_test_step_must_fail_when_binary_is_missing(self):
        self.assertRed(sabotage(".github/workflows/security.yml", "          GITLEAKS_REQUIRED: \"1\"\n", ""),
                       "GITLEAKS_REQUIRED")
        self.assertRed(sabotage(".github/workflows/security.yml", "GITLEAKS_REQUIRED: \"1\"", "GITLEAKS_REQUIRED: \"0\""),
                       "GITLEAKS_REQUIRED")
        self.assertRed(sabotage(".github/workflows/security.yml", "          GITLEAKS_BIN: ./gitleaks\n", ""), "GITLEAKS_BIN")

    def test_gitleaks_l10n_test_step_cannot_be_swallowed(self):
        run_line = "        run: python3 tools/test_gitleaks_l10n_allowlist.py\n"
        self.assertRed(sabotage(".github/workflows/security.yml", run_line, run_line.rstrip("\n") + " || true\n"), "|| true")
        self.assertRed(sabotage(".github/workflows/security.yml", run_line, "        continue-on-error: true\n" + run_line),
                       "continue-on-error")

    def test_gitleaks_l10n_test_step_cannot_be_neutralised(self):
        """Gözden geçiren bulgusu (orta): adım var ama fiilen etkisiz (koşul, yankı, geçersiz ikili yolu) → KIRMIZI."""
        sec = ".github/workflows/security.yml"
        run_line = "        run: python3 tools/test_gitleaks_l10n_allowlist.py\n"
        self.assertRed(sabotage(sec, run_line, "        if: ${{ false }}\n" + run_line), "`if:`")
        self.assertRed(sabotage(sec, run_line, "        if: github.event_name == 'push'\n" + run_line), "`if:`")
        self.assertRed(sabotage(sec, run_line, "        run: echo tools/test_gitleaks_l10n_allowlist.py\n"), "`run`")
        self.assertRed(sabotage(sec, run_line, "        run: python3 -c pass # tools/test_gitleaks_l10n_allowlist.py\n"), "`run`")
        self.assertRed(sabotage(sec, "GITLEAKS_BIN: ./gitleaks", "GITLEAKS_BIN: /nonexistent/gitleaks"), "GITLEAKS_BIN")

    def test_commented_out_gitleaks_l10n_test_step_does_not_count(self):
        commented = "".join("      # " + l.lstrip() + "\n" if i == 0 else "      # " + l.lstrip() + "\n"
                            for i, l in enumerate(self.STEP.splitlines()))
        self.assertRed(sabotage(".github/workflows/security.yml", self.STEP, commented), "muafiyet testi")

    # --- OST-269 (H-45): pub önbelleği adımında `restore-keys` yedeği YASAK -------------------------------
    # Core (motion-core) git pin'i değişince önek yedeği eski ~/.pub-cache'i geri yükler; yeni pin orada yoksa
    # `flutter pub get --enforce-lockfile` çıkış 65 verir (#274 tanılaması). Yalnız kilit özetleri birebir aynıysa
    # geri yükleme (tam anahtar) güvenlidir. Pub'la ilgisiz önbelleklerde (rust-hook-*) yedek bu bilette serbest.
    PUB_STEP = (
        "      - name: Pub önbelleği\n"
        "        uses: actions/cache@{sha}\n"
        "        with:\n"
        "          path: ~/.pub-cache\n"
        "          key: pub-${{{{ runner.os }}}}-${{{{ hashFiles('**/pubspec.lock') }}}}\n"
    )
    PUB_FALLBACK = "          restore-keys: |\n            pub-${{ runner.os }}-\n"
    RUST_STEP = (
        "      - name: Rust hook önbelleği\n"
        "        uses: actions/cache@{sha}\n"
        "        with:\n"
        "          path: .dart_tool/hooks_runner/shared/ostinato\n"
        "          key: rust-hook-gates-${{{{ runner.os }}}}-${{{{ hashFiles('rust/Cargo.lock') }}}}\n"
        "          restore-keys: |\n"
        "            rust-hook-gates-${{{{ runner.os }}}}-\n"
    )

    def _with_steps(self, *steps):
        files = dict(GOOD_FILES)
        files[".github/workflows/checks.yml"] = GOOD_CHECKS + "".join(s.format(sha=SHA) for s in steps)
        return files

    def test_pub_cache_exact_key_without_fallback_is_green(self):
        self.assertEqual(run(self._with_steps(self.PUB_STEP)), [])

    def test_pub_cache_with_restore_keys_is_red(self):
        files = self._with_steps(self.PUB_STEP + self.PUB_FALLBACK.replace("{", "{{").replace("}", "}}"))
        problems = run(files)
        self.assertRed(problems, "pub önbelleği")
        self.assertRed(problems, "restore-keys")

    def test_pub_cache_restore_keys_is_red_in_every_path_spelling(self):
        fallback = self.PUB_FALLBACK.replace("{", "{{").replace("}", "}}")
        for old in ("path: ~/.pub-cache\n", "path: '~/.pub-cache'\n", 'path: "~/.pub-cache/"\n',
                    "path: |\n            ~/.pub-cache\n            ~/.cargo/registry\n"):
            step = self.PUB_STEP.replace("path: ~/.pub-cache\n", old)
            self.assertRed(run(self._with_steps(step + fallback)), "restore-keys")

    def test_pub_cache_restore_keys_before_path_is_red(self):
        step = (
            "      - name: Pub önbelleği\n"
            "        uses: actions/cache@{sha}\n"
            "        with:\n"
            "          restore-keys: pub-linux-\n"
            "          key: pub-x\n"
            "          path: ~/.pub-cache\n"
        )
        self.assertRed(run(self._with_steps(step)), "restore-keys")

    def test_restore_keys_of_other_caches_stays_green(self):
        self.assertEqual(run(self._with_steps(self.RUST_STEP)), [])
        # bitişik adım: pub adımı yedeksiz, hemen ardındaki Rust adımı yedekli → yedek pub'a SAYILMAZ
        self.assertEqual(run(self._with_steps(self.PUB_STEP, self.RUST_STEP)), [])

    def test_commented_out_pub_restore_keys_does_not_count(self):
        step = self.PUB_STEP + "          # restore-keys: |\n          #   pub-${{{{ runner.os }}}}-\n"
        self.assertEqual(run(self._with_steps(step)), [])

    def test_real_tree_pub_caches_have_no_restore_keys(self):
        for p in sorted((g.ROOT / ".github" / "workflows").glob("*.yml")):
            rel = p.relative_to(g.ROOT).as_posix()
            hits = [m for m in g.check_workflow(rel, p.read_text(encoding="utf-8")) if "restore-keys" in m[1]]
            self.assertEqual(hits, [], rel)

    # --- OST-267: Gradle önbelleği (kural 9) ve ağ yeniden denemesi YALNIZ ön-çözme adımında (kural 10) ---------
    # Önbellek: tam anahtar (restore-keys YOK; OST-269/H-45 dersi: önek yedeği bayat bağımlılık geri yükler), anahtar
    # Gradle sarmalayıcı sürümü + kilit + .kts + Flutter sürümünü kapsar. Yeniden deneme: derleme/test komutu SARILMAZ;
    # yalnız `ciResolveAll` ön-çözme adımında (test/derleme kırmızısı yeşile dönemesin).
    GRADLE_STEP = (
        "      - name: Gradle önbelleği\n"
        "        uses: actions/cache@{sha}\n"
        "        with:\n"
        "          path: |\n"
        "            ~/.gradle/caches/modules-2\n"
        "            ~/.gradle/wrapper/dists\n"
        "          key: gradle-${{{{ runner.os }}}}-flutter-3.47.9-${{{{ hashFiles('android/gradle/wrapper/gradle-wrapper.properties', "
        "'android/**/*.gradle.kts', 'android/gradle.properties', '**/pubspec.lock') }}}}\n"
    )
    FLUTTER_STEP = (
        "      - uses: subosito/flutter-action@{sha}\n"
        "        with:\n"
        "          flutter-version: 3.47.9\n"
        "          channel: stable\n"
    )
    RESOLVE_STEP = (
        "      - name: Gradle bağımlılıkları ön-çözme\n"
        "        run: |\n"
        "          python3 tools/ci_net_retry.py -- android/gradlew -p android -I ../tools/ci_resolve_all.init.gradle.kts ciResolveAll --console=plain\n"
    )

    def _gradle(self, *extra, step=None):
        return run(self._with_steps(self.FLUTTER_STEP, step or self.GRADLE_STEP, *extra))

    def test_gradle_cache_exact_key_is_green(self):
        self.assertEqual(self._gradle(), [])

    def test_gradle_cache_with_restore_keys_is_red(self):
        fallback = "          restore-keys: |\n            gradle-${{{{ runner.os }}}}-\n"
        for path_spelling in ("~/.gradle/caches/modules-2", "~/.gradle/wrapper/dists", "~/.gradle"):
            step = self.GRADLE_STEP.replace("~/.gradle/caches/modules-2", path_spelling) + fallback
            problems = self._gradle(step=step)
            self.assertRed(problems, "Gradle önbelleği")
            self.assertRed(problems, "restore-keys")

    def test_gradle_cache_key_must_cover_wrapper_lock_kts_and_flutter_version(self):
        for drop in ("android/gradle/wrapper/gradle-wrapper.properties", "**/pubspec.lock", "android/**/*.gradle.kts",
                     "flutter-3.47.9"):
            step = self.GRADLE_STEP.replace(drop, "x")
            self.assertRed(self._gradle(step=step), drop.split("/")[-1].replace("flutter-", ""))

    def test_android_job_without_gradle_cache_step_is_red(self):
        files = dict(GOOD_FILES)
        files[".github/workflows/checks.yml"] = GOOD_CHECKS + (
            "  android-release-build:\n    name: android-release-build\n    runs-on: ubuntu-24.04\n    steps:\n"
            "      - uses: actions/checkout@" + SHA + "\n")
        self.assertRed(run(files), "android-release-build")
        files[".github/workflows/checks.yml"] += self.GRADLE_STEP.format(sha=SHA)
        self.assertEqual(run(files), [])

    def test_real_tree_gradle_cache_is_exact_key_only(self):
        text = (g.ROOT / ".github/workflows/checks.yml").read_text(encoding="utf-8")
        self.assertIn(".gradle/caches/modules-2", text, "android işinde Gradle önbellek adımı yok")
        self.assertEqual([m for m in g.check_workflow(".github/workflows/checks.yml", text) if "Gradle" in m[1]], [])

    def test_ci_net_retry_on_the_resolve_step_is_green(self):
        self.assertEqual(run(self._with_steps(self.RESOLVE_STEP)), [])

    def test_ci_net_retry_on_build_or_test_steps_is_red(self):
        for cmd in ("flutter build appbundle --release -PallowDebugSigning=true",
                    "cd android; ./gradlew :app:testDebugUnitTest --console=plain",
                    "flutter test", "./gradlew assembleRelease", "./gradlew :app:bundleRelease"):
            step = ("      - name: ekstra\n        run: python3 tools/ci_net_retry.py -- " + cmd + "\n")
            self.assertRed(run(self._with_steps(step)), "ön-çözme")

    def test_ci_net_retry_wrapping_resolve_plus_build_in_one_step_is_red(self):
        step = self.RESOLVE_STEP + "          flutter build appbundle --release\n"
        self.assertRed(run(self._with_steps(step)), "ön-çözme")

    def test_ci_net_retry_is_allow_listed_to_the_exact_resolve_command(self):
        # Hakem bulgusu: kara liste `ciResolveAll build` / `dart test` / sahte echo'yu kaçırırdı.
        base = "python3 tools/ci_net_retry.py -- android/gradlew -p android -I ../tools/ci_resolve_all.init.gradle.kts ciResolveAll --console=plain"
        for bad in (base + " build", base + " test", base + " lint", base + " --continue",
                    "python3 tools/ci_net_retry.py -- gradle build ciResolveAll",
                    "python3 tools/ci_net_retry.py -- dart test # ciResolveAll\n          echo ciResolveAll",
                    base.replace("android/gradlew", "./gradlew")):
            step = "      - name: ekstra\n        run: |\n          " + bad + "\n"
            self.assertRed(run(self._with_steps(step)), "ön-çözme")

    def test_ci_net_retry_without_resolve_task_is_red(self):
        step = ("      - name: ekstra\n        run: python3 tools/ci_net_retry.py -- android/gradlew -p android tasks\n")
        self.assertRed(run(self._with_steps(step)), "ciResolveAll")

    def test_ci_net_retry_in_a_comment_does_not_count(self):
        step = "      - name: ekstra\n        run: |\n          # python3 tools/ci_net_retry.py -- flutter build appbundle\n          echo ok\n"
        self.assertEqual(run(self._with_steps(step)), [])

    def test_real_tree_ci_net_retry_only_in_pre_resolve(self):
        text = (g.ROOT / ".github/workflows/checks.yml").read_text(encoding="utf-8")
        self.assertIn("ci_net_retry.py", text, "ön-çözme adımı yok")
        self.assertEqual([m for m in g.check_workflow(".github/workflows/checks.yml", text) if "ön-çözme" in m[1]], [])

    def test_security_workflow_must_scan_verify_and_see_history(self):
        self.assertRed(sabotage(".github/workflows/security.yml", "gitleaks git .", "echo skip"), "gitleaks")
        self.assertRed(sabotage(".github/workflows/security.yml", "osv-scanner", "tarayici"), "osv-scanner")
        self.assertRed(sabotage(".github/workflows/security.yml", "sha256sum -c", "echo"), "SHA-256")
        self.assertRed(sabotage(".github/workflows/security.yml", "fetch-depth: 0", "fetch-depth: 1"), "fetch-depth")

    # --- OST-256 (a), KARAR H-41/H-50: her işin görünen adı = iş anahtarı, sabit kısa ad (kural "iş adı") -----------
    # Neden: görünen ad bilet/sürüm numarası taşırsa ad değişince zorunlu-kontrol bağlamı kırılır. Ad = iş anahtarı:
    # küçük harf, ASCII, en çok 24 karakter, tırnaksız tek biçim. Kural TÜM işlere uygulanır (PR'da koşmayan `mut-a` dahil).
    # Testler kural numarasına değil iletiye (`iş adı:`) bağlıdır (OST-267 ile numara çakışması: kim önce birleşirse).
    EXPECTED_JOBS = {
        ".github/workflows/checks.yml": {"gates", "gates-static", "gates-surface", "gates-packages", "gates-app", "gates-coverage",
                                         "gates-py", "android-release-build", "ios-release-build", "rust-r0", "rust-r0-check", "rust-r0-cov"},
        ".github/workflows/commit-kimligi.yml": {"commit-kimligi"},
        ".github/workflows/licenses.yml": {"licenses"},
        ".github/workflows/security.yml": {"osv", "gitleaks"},
        ".github/workflows/dead-code.yml": {"dead-code"},
        ".github/workflows/gates-heavy.yml": {"mut-a"},
        ".github/workflows/ios-runner-tests.yml": {"ios-tests-scope", "ios-runner-tests"},
        ".github/workflows/player-packages.yml": {"player-dart", "player-android"},
        ".github/workflows/screen-tests.yml": {"screen-scope", "screen-tests-android", "screen-tests-ios"},
        ".github/workflows/screen-impeller.yml": {"screen-impeller-android"},
        ".github/workflows/judge-compare.yml": {"judge-scope", "judge-compare-android", "judge-compare-ios"},
    }

    def _named(self, old, new):
        return sabotage(".github/workflows/checks.yml", old, new)

    def test_real_tree_every_job_has_its_key_as_name(self):
        # Ne eksik ne fazla iş: boş tarama yeşil sayılmasın (25 iş / 10 dosya).
        seen = {}
        for p in sorted((g.ROOT / ".github" / "workflows").glob("*.yml")):
            rel = p.relative_to(g.ROOT).as_posix()
            text = p.read_text(encoding="utf-8")
            self.assertEqual(g.job_name_problems(rel, text), [], rel)
            seen[rel] = set(g.job_names(text))
        self.assertEqual(seen, self.EXPECTED_JOBS)
        for rel in self.EXPECTED_JOBS:
            names = g.job_names((g.ROOT / rel).read_text(encoding="utf-8"))
            for key, values in names.items():
                self.assertEqual(values, [key], (rel, key))

    def test_job_without_name_is_red(self):
        self.assertRed(self._named("  gates:\n    name: gates\n", "  gates:\n"), "iş adı:")

    def test_job_name_with_ticket_version_or_text_is_red(self):
        for bad in ("gates (OST-123)", "gates 4.4.5", "analyze + testler", "Gates", "gates_",
                    "g" * 25, "-gates", "gates: x"):
            problems = self._named("    name: gates\n", f"    name: {bad}\n")
            self.assertRed(problems, "iş adı:")

    def test_job_key_itself_must_be_a_short_lowercase_name(self):
        # Ad = anahtar olsa bile biçim kuralı geçerli: büyük harf, alt çizgi, 25+ karakter anahtar kırmızı.
        for key in ("Gates", "gates_py", "g" * 25, "-gates"):
            problems = self._named("  gates:\n    name: gates\n", f"  {key}:\n    name: {key}\n")
            self.assertRed(problems, "iş adı:")
        self.assertEqual(self._named("  gates:\n    name: gates\n", "  " + "g" * 24 + ":\n    name: " + "g" * 24 + "\n"), [])

    def test_job_name_must_equal_the_job_key(self):
        self.assertRed(self._named("    name: gates\n", "    name: gates-py\n"), "iş adı:")
        self.assertRed(self._named("    name: gates\n", "    name: kapilar\n"), "iş adı:")

    def test_job_name_matching_its_key_is_green(self):
        self.assertEqual(self._named("    name: gates\n", "    name: gates   # açıklama\n"), [])

    def test_quoted_job_name_is_red(self):
        # Tek biçim: tırnaksız. Tırnaklı ad (eşit olsa bile) ihlal: iki yazım iki ayrı denetim yolu demek.
        for quoted in ('"gates"', "'gates'"):
            self.assertRed(self._named("    name: gates\n", f"    name: {quoted}\n"), "iş adı:")

    def test_duplicate_job_name_line_is_red(self):
        self.assertRed(self._named("    name: gates\n", "    name: gates\n    name: gates\n"), "iş adı:")

    def test_step_level_name_is_not_a_job_name(self):
        # Adım düzeyi `- name:` (6 boşluk) iş adı SAYILMAZ: adsız işe adım adı eklemek kuralı karşılamaz.
        problems = self._named("  gates:\n    name: gates\n    runs-on: ubuntu-24.04\n",
                               "  gates:\n    runs-on: ubuntu-24.04\n")
        self.assertRed(problems, "iş adı:")
        files = dict(GOOD_FILES)
        files[".github/workflows/checks.yml"] = GOOD_CHECKS.replace("    name: gates\n", "") \
            + "      - name: gates\n        run: echo ok\n"
        self.assertRed(run(files), "iş adı:")

    def test_name_inside_nested_block_is_not_a_job_name(self):
        nested = GOOD_CHECKS.replace("    name: gates\n", "") + "    strategy:\n      name: gates\n"
        files = dict(GOOD_FILES)
        files[".github/workflows/checks.yml"] = nested
        self.assertRed(run(files), "iş adı:")

    def test_commented_out_job_name_does_not_count(self):
        self.assertRed(self._named("    name: gates\n", "    # name: gates\n"), "iş adı:")

    def test_unrecognised_job_key_form_is_red(self):
        # Tırnaklı iş anahtarı satır kalıbının dışında kalıp sessizce atlanamaz.
        self.assertRed(self._named("  gates:\n    name: gates\n", '  "gates":\n    name: gates\n'), "iş adı:")

    def test_rule_applies_to_every_job_in_every_workflow_file(self):
        # İkinci iş adsız → yalnız o iş kırmızı; iş akışı dosyasındaki ilk iş yeşil kalır.
        files = dict(GOOD_FILES)
        files[".github/workflows/checks.yml"] = GOOD_CHECKS + "  ek-is:\n    runs-on: ubuntu-24.04\n    steps:\n      - run: echo\n"
        problems = run(files)
        self.assertRed(problems, "iş adı: `ek-is`")
        self.assertFalse(any("iş adı: `gates`" in p for p in problems), problems)
        files = dict(GOOD_FILES)
        files[".github/workflows/security.yml"] = GOOD_SECURITY.replace("    name: scan\n", "")
        self.assertRed(run(files), "security.yml")


if __name__ == "__main__":
    unittest.main()
