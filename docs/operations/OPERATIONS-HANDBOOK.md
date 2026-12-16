# Operations handbook (Ostinato 2.0)

Status: first version, 2026-12-16, app `main` `aec50ee2`. Written by one AI session from files; no live system was read. "Session" means an AI session the founder starts; nothing runs unless someone starts it. Incident work is in `docs/operations/INCIDENT-RUNBOOK.md`.

## 1. What runs by itself

All of this is GitHub Actions in this repo (`.github/workflows/`). Cron times in GitHub are UTC. None of it looks at the live app, Supabase or the stores.

| Workflow | When | What | Pointer |
|---|---|---|---|
| `checks` | every push to `main`, every pull request | jobs `gates`, `gates-py`, `android-release-build`, `ios-release-build`, `rust-r0` (the release builds are unsigned code-path proofs) | `.github/workflows/checks.yml:3-6`, jobs at `:17`, `:189`, `:206`, `:352`, `:418` |
| `security` | push to `main`, pull request, weekly Monday 03:41 UTC | dependency scan (`osv`) and secret scan (`gitleaks`) | `.github/workflows/security.yml:9-15`, jobs `:22`, `:42` |
| `gates-heavy` | push to `main`, nightly 02:17 UTC, by hand | MUT-A mutation gate (`run_gates.sh --set heavy`) | `.github/workflows/gates-heavy.yml:7-11`, `:35` |
| `licenses` | push to `main`, pull request | licence and SBOM freshness | `.github/workflows/licenses.yml:8-10`, job `:18` |
| `dead-code` | push to `main`, pull request | dead-code check | `.github/workflows/dead-code.yml:12-14`, job `:22` |
| `commit-kimligi` | pull request | commit identity check | `.github/workflows/commit-kimligi.yml:10-11`, job `:17` |
| Dependabot | weekly | version-update pull requests for actions, cargo, pub (limits 2 or 3 open per folder) | `.github/dependabot.yml` |

Which local gate is wired to which job: `python3 tools/check_gate_ci_coverage.py --table`. A workflow that never starts (bad YAML, `[skip ci]`) shows nothing: a red or missing check must be read, not assumed green (`core:docs/85-GERIYE-UYUM-KAPISI.md`, "Bilinen sınırlar" 2).

## 2. What a session reads each week

Ask a session for this once a week, and before any release day. All commands are read-only.

| # | Command or place | What it tells |
|---|---|---|
| 1 | `gh run list -R kocakkmustafa/ostinato --branch main --workflow security -L 3` and the same with `--workflow gates-heavy` and `--workflow checks` | latest `main` run of each workflow; the Monday scan and the nightly mutation run must be there and green |
| 2 | `gh run list -R kocakkmustafa/motion-core --branch main -L 10` | same for core |
| 3 | `gh pr list -R kocakkmustafa/ostinato --state open` and the same for core | open pull requests, including Dependabot ones, and how old they are |
| 4 | `git fetch origin && git log --oneline -15 origin/main` | what merged |
| 5 | `python3 tool/count_lessons.py` | the one lesson count (section 5) |
| 6 | `python3 tools/check_release_version.py` (add `--ci` only where the clone has all `release/*` branches) | `main` build number is above every `release/*` build |
| 7 | `bash tools/run_gates.sh --set py --ci` | the fast Python gates on the current tree |
| 8 | `git show origin/main:docs/release/store-builds.v1.json` | date of the last store read-back (`read_date`) and the builds it lists; on a release branch it may be at most 7 days old (`docs/release/YAYIN-DUZENI.md:32`) |
| 9 | `osv-scanner.toml` header | whether any exemption exists and until when |

Evidence is kept in the internal record (one line with date, commands, result); longer output stays outside the repository. A weekly check that nobody runs leaves no evidence: the weekly read is a convention, not a scheduled job.

## 3. Release day

The rules are in `docs/release/YAYIN-DUZENI.md`; this section only sequences them.

1. Branch and version: `release/<X.Y.Z>`, build number strictly above every other branch and above the stores (`docs/release/YAYIN-DUZENI.md:11-19`, `:21-33`).
2. Store read-back: the founder (or a session under the rollout read rule in `docs/operations/STAGED-ROLLOUT-PLAN.md` section 7) refreshes `docs/release/store-builds.v1.json` (build numbers and a UTC date only). Older than 7 days is red on a release branch.
3. Gates: CI green on the exact commit; `python3 tools/check_release_version.py --release-candidate` with the record.
4. Device-day flags are off in store builds: the three `OSTINATO_DEVDAY_*` defines must not be passed (code: `lib/app/ostinato_release_policy.dart:56-58`, `:87-89`, `:102-104`; `docs/device-day/README.md` speaks of only two of them as opened by define, so the README is out of date; `docs/operations/PROD-CONFIG-INVENTORY.md` section 1). A check that a built binary has them off does not exist yet.
5. The release build and the submission are prepared in the central session (the project's top session on the founder's machine), from a clean tree, with a receipt, and only after the founder's build word; a lane session never builds, writes to a store or submits. Every store panel action, the phased-release controls and the public release are the founder's. The build command and the production defines are not in the repo (`docs/release/YAYIN-DUZENI.md:3`).
6. Store URL check (section 6), then the founder submits. Rollout stages: `docs/operations/STAGED-ROLLOUT-PLAN.md`.
7. After release: note the build, store state and date in the internal record.

Device-day work (real-device evidence for closed flags) is a separate day: `docs/device-day/README.md`, profile builds in `docs/device-day/PROFIL-DERLEME.md`.

## 4. Dependency and licence upkeep

- Dependabot opens pull requests weekly; each must pass `checks`, `security`, `licenses` (a changed lock file without a regenerated SBOM turns `licenses` red; the SBOM is regenerated locally with `tools/gen_sbom.sh`, see the header of `.github/workflows/licenses.yml`).
- A vulnerability exemption is allowed only per advisory id, with a ticket and an end date (`osv-scanner.toml:3-11`); there are none today (`osv-scanner.toml:13-18`). `docs/security/OST-045-masvs-ve-bagimlilik-2026-12.md:31` still says two high findings were under exemption: the file and the note disagree; the toml is newer (see section 9).
- Core pin: `pubspec.yaml:45` (and the other pins) point to one core commit. Raising it needs the consumer-matrix evidence in the pull request (`core:docs/85-GERIYE-UYUM-KAPISI.md`, "Kural").
- Third-party notices: `tools/gen_third_party_notices.py` (regenerated, checked by `licenses`).

## 5. Lesson count rule

One definition: a lesson is a course-catalogue lesson file under `content/v1/<course>/`, level tests counted separately; only courses listed in `pubspec.yaml` assets count (`tool/count_lessons.py:1-20`). Run `python3 tool/count_lessons.py` (add `--json` or `--practicable`). The store text, `README.md` and `docs/store/listing.json` must carry the same number; the gate `validate_store_listing_counts.py` and `test/lesson_counts_test.dart` enforce it. Whoever changes a lesson file or the listing re-runs the count and the gate in the same pull request.

## 6. Store URL check (OST-109)

- What: every address the stores show must answer, and the visible text must match the app. HTTP 200 alone is not enough, the page text is read back.
- Which addresses: `supportUrl` and `privacyPolicyUrl` in `docs/store/listing.json:56-57` and the 13 language files `docs/store/listing.*.json` (the `/terms` and privacy links in their descriptions), the account-deletion target on the Motion privacy page (`docs/store/account-data-safety-draft.md:199-205`), the parental-consent page default (`core:supabase/functions/motion-parental-consent/index.ts:92`). The addresses typed into the two store panels themselves are only visible in the panels (founder): not verified.
- How: read-only HTTP requests, for example `curl -sS -o /dev/null -w '%{http_code}' <url>`, plus reading the body for the expected text. There is no script for it in the repo: does not exist yet.
- When: on each submission day, and before any store text change. Last checked 2026-12-16 (internal record).
- Evidence kept: a dated list (url, code, text matched yes/no) kept outside the repository, and one line in the internal record.

## 7. How a content correction ships

Lesson files are packaged into the app (`pubspec.yaml:150`, `:277`, `:280`), so a correction reaches users only with a new store build.
1. Edit `content/v1/<course>/<id>.json`; keep the id equal to the file name.
2. Run `python3 tool/curriculum_lint.py` and `python3 tool/count_lessons.py`, then the py gates.
3. Pull request, CI green, merge to `main`.
4. If it must reach users before 2.0: it goes onto the current `release/*` branch as a new build (`docs/release/YAYIN-DUZENI.md:11-19`); otherwise it ships with the next build.
5. Record the lesson id and the build number in the internal record.
No server-side or remote content fix exists.

## 8. Task table

| Task | How often | Who | Command or place | Evidence kept |
|---|---|---|---|---|
| CI on push and pull request | every change | automatic | `checks`, `security`, `licenses`, `dead-code`, `commit-kimligi` | GitHub Actions run page |
| Dependency and secret scan | weekly (Mon 03:41 UTC) and on push | automatic | `security.yml` | Actions run page |
| Nightly mutation gate | nightly 02:17 UTC | automatic | `gates-heavy.yml` | Actions run page |
| Dependency update pull requests | weekly | Dependabot, session reviews, founder merges | `.github/dependabot.yml` | pull request |
| Weekly read (section 2) | weekly | session on the founder's request | commands 1 to 9 | line in the internal record |
| Store read-back record | each release candidate, at most 7 days old | founder; a session only under the rollout read rule in `docs/operations/STAGED-ROLLOUT-PLAN.md` section 7 | `docs/release/store-builds.v1.json` | the committed file |
| Store URL check | each submission day | session; founder for the panel addresses | section 6 | dated list kept outside the repo, line in the internal record |
| Lesson count | each content or listing change | the author of the change | `python3 tool/count_lessons.py` | pull request text |
| Content correction | when reported | session writes, founder ships | section 7 | pull request, status line |
| Release build, receipt, submission | each release | central session after the founder's build word (build, receipt); founder (every store action); lane session (checks) | `docs/release/YAYIN-DUZENI.md` | the receipt file |
| Backup of live data | not scheduled | founder | `core:docs/89-YEDEK-POLITIKASI.md` | summary line only; the dump is never stored in a repo |
| Secrets rotation | not scheduled; on a leak | founder | `docs/operations/INCIDENT-RUNBOOK.md` 3.6 | date in the internal record |
| Local Supabase rehearsal | after each large schema change | session | `core:docs/80-YEREL-SUPABASE.md` | log directory, summary in pull request |

## 9. Gaps seen while writing

1. Nothing schedules the weekly read (section 2); it depends on a session being asked.
2. The store URL check has no script and the 2026-12-16 evidence is outside the repo.
3. `docs/security/OST-045-masvs-ve-bagimlilik-2026-12.md:31` and `osv-scanner.toml:13-18` disagree about exemptions (the exemptions were removed; the note was not updated).
