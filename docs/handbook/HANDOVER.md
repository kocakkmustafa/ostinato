# Hand-over sheet

Written 2026-12-16 against app `main` `aec50ee2`. It links to documents instead of repeating them. "Not in the repo" means a newcomer must ask a person.

## 1. Repos

| Repo | What lives there |
|---|---|
| `kocakkmustafa/ostinato` (public, this repo) | The app shell (`lib/`), the two sub-packages (`packages/ostinato_audio`, `packages/ostinato_posture`), the Rust crate (`rust/`), lesson content (`content/v1/`, `assets/content/`), the 14 language catalogs (`assets/l10n/`), store drafts (`docs/store/`), gates and CI (`tools/`, `tool/`, `.github/workflows/`), Android and iOS projects |
| `kocakkmustafa/motion-core` (public) | Shared Motion packages (`packages/motion_*`), Supabase migrations, edge functions and SQL tests (`supabase/`), Core docs (`docs/`). The app uses it through one pinned commit (see `ARCHITECTURE.md` section 1.4) |

The Core doc `docs/00-AILE-MIMARISI.md` is called the binding family contract (`README.md:10`). Changing the Core pin is only done on a task order, and a Core PR is merged with a normal merge commit, never squash (`AGENTS.md`, "Dokunulmaz" section).

## 2. Environments

- Production Supabase: the repo names one project, "Motion Supabase project", with its reference at `docs/sync/K16-ilerleme-senkronu.md:34`. The reference is not repeated here.
- Test environment: none shown in the repo. Core has a local stack description (`core:docs/80-YEREL-SUPABASE.md`) and a CI workflow that runs migrations and SQL tests (`core:.github/workflows/rls.yml`, not read in detail). A separate cloud test project does not exist yet; what is needed: a project and its keys, created by the founder.
- App configuration: the Supabase URL and publishable key are build-time defines named `MOTION_SUPABASE_URL` and `MOTION_SUPABASE_PUBLISHABLE_KEY` (`lib/app/motion_account_bootstrap.dart:37-40`). Other defines: `OSTINATO_FAKE_MIC` (`lib/app/practice/practice_audio_input.dart:13`) and the three device-day defines in `lib/app/ostinato_release_policy.dart`. Values are not in the repo.
- Server settings used by Core functions (names only): `SUPABASE_URL`, `SUPABASE_ANON_KEY`, `SUPABASE_SERVICE_ROLE_KEY`, `MOTION_CONSENT_PAGE_URL`, and `MOTION_SMTP_*` (`core:supabase/functions/motion-verify-purchase/index.ts:47-52`, `core:supabase/functions/motion-parental-consent/index.ts:82-91`, `:30-33`). A complete inventory of production configuration is not in the repo.
- Whether the production database equals the repo migrations: not verified, no comparison exists in the repo.

## 3. The three version lines

| Line | Where it is defined | Value at this main |
|---|---|---|
| App version and build on `main` | `pubspec.yaml:19` (`version:`) | `2.0.0+13` |
| Version string used by the update check and crash record | `lib/app/recommended_update.dart:12` (`ostinatoAppVersion`) | `2.0.0` (kept by hand; a version guard for it is not verified) |
| Release branches and store builds | `release/<X.Y.Z>` branches (rule in `docs/release/YAYIN-DUZENI.md:10-19`); store read-back record `docs/release/store-builds.v1.json` | `origin/release/1.0.2` is `1.0.2+11`, `origin/release/1.0.3` is `1.0.3+12`; store record read 2026-12-03: iOS builds 7, 8, 9, 11, Android 11 |

Rule: the build number only rises, and `main` carries a build above every `release/*` branch; the guard is `tools/check_release_version.py` (`docs/release/YAYIN-DUZENI.md:21-`, section 4). No `release/2.0.0` branch exists yet.

## 4. Release path

Read `docs/release/YAYIN-DUZENI.md` (rule; no scripts or credentials in the repo) and the device-day folder `docs/device-day/README.md` (file map and day plan; builds in `PROFIL-DERLEME.md`). Summary of facts only: release builds and submissions are done by one central session from a clean tree with a receipt (`YAYIN-DUZENI.md:1-5`); CI builds unsigned release artifacts as a code-path proof (`checks.yml:206`, `:352`); making 2.0 public and any price or subscription change need the founder's word (`YAYIN-DUZENI.md`, section 5). No receipt, rollback rehearsal record, staged rollout plan or release-notes text for 2.0 exists in this repo (not found by file name).

## 5. Content and lessons

- Lesson files: `content/v1/<course>/<id>.json`; guitar `gtr`, ear `ear` are bundled; `voc` and `pno` stay in the repo as 2.1 source, not bundled (`lib/app/ostinato_release_policy.dart:8-14`). The "My path" journey is `assets/content/guitar_journey.v1.json`; a library file is `assets/content/library.json`.
- Counting: `python3 tool/count_lessons.py` (decision H-19: lessons and level tests are counted separately, `tool/count_lessons.py:1-9`), checked by `test/lesson_counts_test.dart` and by the store-text gate. At this main it prints `gtr: 258 lessons + 5 tests`, `ear: 65 lessons + 2 tests`, total 323 + 7.
- Lesson tools and lint: `tool/lesson_tool.py`, `tool/curriculum_lint.py` (run in CI at `checks.yml:113-123`). UI texts: `assets/l10n/<language>.json`, 14 catalogs, ids by `python3 tool/build_message_ids.py --check` (`AGENTS.md`).
- Store texts per language: `docs/store/listing*.json`.

## 6. CI workflows and required checks

| Workflow file | Jobs (visible check names) | Runs on |
|---|---|---|
| `checks.yml` | `gates`, `gates-py`, `android-release-build`, `ios-release-build`, `rust-r0` | push to main and every PR |
| `security.yml` | `osv`, `gitleaks` | push, PR, weekly cron (`:15`) |
| `licenses.yml` | `licenses` | push, PR |
| `dead-code.yml` | `dead-code` | push, PR |
| `commit-kimligi.yml` | `commit-kimligi` | PR |
| `gates-heavy.yml` | `mut-a` | main push, nightly cron `17 2 * * *`, manual; not on PRs |

- Rule: each job's visible name equals its job key (H-41; `tools/check_workflow_hardening.py:311`). Actions are pinned to full SHAs and workflows are hardened by `tools/check_workflow_hardening.py`. Gate to job mapping: `python3 tools/check_gate_ci_coverage.py --table`.
- Required checks: the list is set in the GitHub ruleset, which is NOT in the repo. The last recorded list, what each check really proves and what no check runs: `docs/gates/REQUIRED-CHECKS.md`. For today's list read the repo settings.

## 7. Licences, notices and rights

| What | Where |
|---|---|
| App licence (all rights reserved) | `LICENSE` |
| Third-party notices | `NOTICE` (generated list between markers; `tools/gen_third_party_notices.py`) |
| SBOM | `sbom/ostinato.cdx.json` (CycloneDX; `tools/gen_sbom.py`) |
| Licence policy | `tools/license_policy.v1.json`, checked by `tools/check_licenses.py` in the `licenses` workflow (decision D-6) |
| Patched `video_player` copies | `third_party/video_player_permit/` |
| Rust crate licences | `rust/deny.toml`, `rust/third_party_licenses.json` |
| In-app licence page (Settings, Licenses) | `lib/app/licenses/ostinato_licenses.dart`, generated `third_party_notices.g.dart`, test `test/licenses/ostinato_licenses_test.dart` |
| Pose model licence text | in the app licence page (`ostinato_licenses.dart:41-47`) |
| Security reports | `SECURITY.md`; public summary `docs/security/OST-045-masvs-ve-bagimlilik-2026-12.md` |

Content rights (who owns or licenses the lesson texts, images, fonts, audio, store screenshots): there is no rights table in the repo. `NOTICE:439` marks one copyright line "not verified". Say "not in the repo".

## 8. Known gaps (a newcomer would still have to ask a person)

1. Whether the recorded list of required checks (`docs/gates/REQUIRED-CHECKS.md`) still equals the repo settings (section 6).
2. Content and asset rights table (section 7), and any revenue or cost table: not in the repo.
3. Production Supabase: current state of policies, migrations and settings versus the repo (section 2); the production configuration inventory.
4. Whether the live store listings match this build: live text is not read by anything in the repo; `docs/store/*` are drafts.
5. Who may flip each closed release flag and what evidence is needed: flags are in `ARCHITECTURE.md` section 4; the thresholds and device records are not in the repo (`docs/device-day/CIHAZ-TABLOSU.md` is an empty template).
6. The meaning of the `H-`, `K-`, `M-` and `O-` codes beyond the citing line (`DECISIONS.md`).
7. The 2.0 release path in practice: receipt format, symbol archive, signing owner, rollback and rollout plan (section 4).
8. How Motion Core is changed and released (Core PR, new pin) beyond the rule in `AGENTS.md`.
9. Where the work queue and status for this app are kept now: the repo has an older status file `docs/yula-execution/STATUS.md` (measured at `dfd61146`, old); the current notes live outside the repo.
10. Stale text newcomers will trip over: `README.md` (last line names an old holding name; there is no setup section, use `SETUP-FROM-ZERO.md`), `rust/README.md:3-5` (says no screen calls Rust), `docs/store/listing.json:3,18` (draft label and instrument list), `tools/dead_code_exempt.v1.json:40,47` (a flag that was removed).
