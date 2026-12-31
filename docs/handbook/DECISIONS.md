# Decision index

Written 2026-12-16 against `main` `aec50ee2`. The repo cites many decisions by a short code. Most of the code families come from an earlier ledger that is not in this repo. This index lists, for each code, what the citing line says it decided and where it is cited (`path:line`, first one or two citations, found by search over `lib/`, `packages/`, `rust/src`, `tool/`, `tools/`, `docs/`, `config/`, `.github/`, `test/` and the root notes).

Reading the "source" column:
- **in repo**: the decision text (or a record of it) is a file in this repo.
- **text not in the repo**: only the citations exist; the "decided" cell is a reading of the citing line, not a quote of the decision. Treat it as a pointer, and ask a person for the original.

The longer decision records that ARE in the repo: `docs/yula-execution/DECISIONS.md` (ADR-001 to ADR-007 and ADR-009; ADR-008 is a separate file), `docs/yula-execution/design/ADR-008-veli-izni-akisi.md`, `docs/yula-execution/design/04-design.md` (ADR-UX-001).

## 1. ADR records (in repo)

| Code | Decided | Recorded at | Source |
|---|---|---|---|
| ADR-001 | Guitar and ear training are kept and developed; cello camera coach is P2 research; piano stays closed | `docs/yula-execution/DECISIONS.md:6` | in repo |
| ADR-002 | Files and lessons are counted separately; the "690 lessons" claim was a file count | `docs/yula-execution/DECISIONS.md:15` | in repo |
| ADR-003 | `README.md` and `docs/ostinato-plan.md` count as old when they disagree with code; hierarchy: signed build > active source and CI > config > `CLAUDE.md`/`AGENTS.md` > README > old plan | `docs/yula-execution/DECISIONS.md:24` | in repo |
| ADR-004 | Version source and fix flow: fixes land on main first, then are cherry-picked to `release/*` | `docs/yula-execution/DECISIONS.md:33` | in repo |
| ADR-005 | Own recordings are ephemeral only; durable or encrypted storage and export deferred. **Superseded by ADR-009** (`docs/yula-execution/DECISIONS.md:85`) | `docs/yula-execution/DECISIONS.md:42` | in repo |
| ADR-006 | Ghost screen: guides fade with measured success; the flag is gone since O2-073 | `docs/yula-execution/DECISIONS.md:59` | in repo |
| ADR-007 | Encrypted on-device take store with `cryptography` + `flutter_secure_storage`; retention closed. **Superseded by ADR-009, code removed**: a recording is a plain temporary WAV and `lib/app/practice/own_recording/` holds no such store (`docs/yula-execution/DECISIONS.md:85`) | `docs/yula-execution/DECISIONS.md:69` | in repo |
| ADR-008 | Under-13 parental consent flow, closed in every build (no switch, O2-091) | `docs/yula-execution/design/ADR-008-veli-izni-akisi.md:1`; cited `lib/app/motion_account_bootstrap.dart:168` | in repo |
| ADR-009 | "My own recording" (OST-024): plain temporary WAV; lifetime, crash limit and honest text | `docs/yula-execution/DECISIONS.md:83` | in repo |
| ADR-UX-001 | Design choice: "single stage" spine with a limited hybrid | `docs/yula-execution/design/04-design.md:9`; cited `lib/app/stage/stage_home_screen.dart:70` | in repo |
| ADR-001 (draft, second) | A DIFFERENT document also named ADR-001: boundary line between the instrument-independent core and the cello module, status "draft" (2026-07-26) | `docs/g2-prep/adr-001-cekirdek-modul-sinir-cizgisi.md:1` | in repo; name clash with the first row |

## 2. Founder-level and product decisions (codes `D-`, `K-`, `M-F-19`)

| Code | Decided (reading of the citing line) | Cited at | Source |
|---|---|---|---|
| D-5 | Crash record is consent-gated; consent stays off and nothing is sent until the production sender is approved (`ostinatoCrashReportSenderConfigured`) | `lib/app/crash_report/crash_report_release.dart` | text not in the repo |
| D-6 | Licence policy: GPL/AGPL/LGPL family, SSPL and non-commercial licences banned; exceptions only as package@version with reason and date | `tools/license_policy.v1.json:3`, `tools/check_licenses.py:2`, `.github/workflows/licenses.yml:3` | policy in `tools/license_policy.v1.json`; the decision record itself is not in the repo |
| M-F-19 | Teacher and B2B start leg removed; B2C first; teacher interviews no longer block any phase | `docs/PRD.md:25`, `docs/ostinato-roadmap.md:54`, `docs/g1/DAVET-PAKETI.md:3`, `CLAUDE.md:13` | consequence stated at `docs/ostinato-roadmap.md:54`; the decision text is not in the repo |
| K-6 | 14 store locales checked by the limits gate | `tools/validate_store_listing_limits.py:26` | text not in the repo |
| K-70 | Site text lives in the `yulalab-com` repo, not here | `tools/validate_store_listing_counts.py:18` | text not in the repo |
| K-75 / K-78 | Lessons are Core lesson envelopes with a `music` extension; the strict Core decoder rejects duplicate keys and oversize | `lib/app/curriculum/v1_lesson.dart:112` | text not in the repo |
| K-81 | No new promise words in the refund-guide and new-version texts | `tools/test_l10n_ost230_iade_rehberi.py:55` | text not in the repo |
| K-86 | Pilot approval is a joint decision, not a lane message | `docs/yula-execution/OST-P1-05-PILOT-PROTOKOL.md:205` | text not in the repo |
| K-87 | Rust DSP port; the Rust analyser wrapper waits for a later wiring PR | `tools/dead_code_exempt.v1.json:40,47` (stale reason: the flag it names no longer exists, see `HANDOVER.md`) | text not in the repo |
| K-89 | Native iOS test result and recordings are device-day work only | `tools/check_native_xctest_result.py:4`, `docs/device-day/CORPUS-PROTOKOL.md:136` | text not in the repo |
| K-122 | Spaced-review scheduling and sync merge logic live in Rust | `lib/app/course/rust_ear_review_scheduler.dart:2`, `rust/src/sync/mod.rs:1` | text not in the repo |
| K-144 | Generated bridge files are counted by a special rule in the coverage tool | `tools/check_coverage.py:340,377` | text not in the repo |
| K-1, K-2 | Not decisions: labels inside a chord-evaluation comment | `packages/ostinato_audio/tool/chord_eval.dart:15` | n/a |

## 3. `H-` codes (orchestration rulings; text not in the repo for all)

| Code | Decided (reading of the citing line) | First cited at |
|---|---|---|
| H-1 | A screen-candidate predicate corrected a second time (one-step jump) | `tools/gen_screen_candidates.py:134` |
| H-6 (a) | Account page gets a shortcut to the store's own subscription management | `lib/app/ostinato_membership_page.dart:33` |
| H-8 | Coverage floor ("taban") must not drop; run counts toward the weekly goal | `.github/workflows/checks.yml:159`, `lib/app/stage/stage_home_screen.dart:338` |
| H-9 | A tool saying "no device" is not proof; a profile must include the device UDID | `tools/device_day_preflight.py:151`, `docs/device-day/RECIPE.md:91` |
| H-10 | Persistence honesty: the claim about what is kept must be checked in app text and in the iOS declaration; one file is not enough | `tools/validate_persistence.py:89,537` |
| H-11 | "Could not hear" is its own measure; the threshold is written by Orchestration when device data exists | `docs/device-day/OST-026-ANALIZ-PLANI.md:45` |
| H-12 | (c) one-time explanation for a learner in the first-minutes flow; also device builds must clean before a simulator run | `lib/app/first_minutes/first_minutes_copy.dart:200`, `tools/run_gates.sh:56` |
| H-13 | Wiring the Rust analyser is stage R2 | `lib/src/dsp/audio_analyzer.dart:3` |
| H-15 | A practice run pauses when the app goes away; the microphone stops listening | `lib/app/practice/loop/practice_pause_copy.dart:3` |
| H-17 | An open "My path" row opens the guitar lesson list | `lib/app/stage/stage_home_screen.dart:933` |
| H-19 | One lesson count from the repo: "N lessons and M level tests", never one summed total | `tool/count_lessons.py:1`, `lib/app/practice/loop/v1_course_copy.dart:20` |
| H-20 | An absent card is a real state, not an unknown value | `lib/app/screens/review_screen.dart:192,353` |
| H-21 | Unknown schema is not a corrupt file; catching `FormatException` is not enough | `lib/app/session_store.dart:38,79` |
| H-23 | Release method: release builds and submission are done centrally, from a clean tree, with a receipt; old release scripts are not taken into the repo | `docs/release/YAYIN-DUZENI.md:1` |
| H-26 | No new promises in user text | `tools/test_l10n_ost230_iade_rehberi.py:55` |
| H-28 | Account deletion: "1 + minimal marker" for personal files in the support root | `lib/app/account_root_files.dart:6`, `lib/app/account_data_directory.dart:50` |
| H-29 | Changed-line coverage handles the message-id map and fixed-text files | `tools/check_coverage.py:329` |
| H-31 | Runner inventory reader must not be fooled by comments | `tools/validate_runner_inventory.py:47` |
| H-34 | Privacy declaration (`PrivacyInfo.xcprivacy`) and manifest validator | `docs/store/STORE-LISTING-TASLAK.md:70`, `docs/evidence/production-line/ci-privacy-signing-gate.json:32` |
| H-36 | Size budget gate; l10n and pose/camera stack frozen at +0 % | `docs/gates/BOYUT-BUTCE.md:1`, `tools/test_check_size_budget.py:90` |
| H-40 | Ear-course term consistency (direction X) | `test/ear_term_consistency_test.dart:40` |
| H-41 | Visible check name equals the job key | `.github/workflows/checks.yml:16`, `tools/check_workflow_hardening.py:311` |
| H-42 | Store read-back record is committed (release version guard) | `tools/check_release_version.py:48` |
| H-44 | Review screen "item to download" (share/export) | `lib/app/screens/review_screen.dart:568` |
| H-45 | Review screen "last session" and its own store | `lib/app/screens/review_screen.dart:350,194` |
| H-46 | Simulator screenshots are taken directly with `xcrun simctl io` | `docs/store/screenshots/ostinato-hatti-iphone17pro/README.md:26` |
| H-48 | Message catalog format: one message per line, no indent | `tool/test_build_message_ids.py:200`, `tools/test_l10n_ost270_yeni_surum.py:95` |
| H-49 | The commit-identity check is intentionally red on Dependabot PRs | `.github/workflows/commit-kimligi.yml:7` |
| H-50 | Surface-honesty gate mirror rule; job-name rule with H-41 | `tools/validate_surface_honesty.py:66` |
| H-51 | Scanner exemption count is exactly 1 with fixed fields | `tools/check_workflow_hardening.py:39` |
| H-52 | Validity text says "valid until"; no auto-renew promise | `tools/test_l10n_ost077_gecerlilik.py:7` |
| H-53 | Size baseline: language floor rise recorded | `tools/size_baseline.v1.json:131` |
| H-54 | Commit identity gate: every commit's author and committer must be on the allowed no-reply list (exception: the author of a merge made by GitHub may be any personal GitHub no-reply address) | `tools/check_commit_identity.py:2`, `.github/workflows/commit-kimligi.yml:3` |
| H-56 | Renewal record for `android.l10n_total` | `docs/gates/BOYUT-BUTCE.md:43` |
| H-58 | Scope declaration of the surface-honesty gate | `tools/validate_surface_honesty.py:62` |
| H-78 / H-82 | Store listing mechanical limits gate (length, presence, `$` contract); Ostinato was ordered to build it | `tools/validate_store_listing_limits.py:2,9`, `tools/run_gates.sh:196` |
| H-83 | `supportUrl` and `privacyPolicyUrl` are the two fields Apple requires | `tools/validate_store_listing_limits.py:50` |
| H-85 | The shared page value is the founder's decision | `tools/validate_store_listing_limits.py:51` |

## 4. Other code families (citations only; text not in the repo)

These come from the earlier ledger and are cited as reasons in comments, tests and tools. Counts are distinct codes found.

- `M-F-nnn`: 71 codes besides M-F-19. First citation of each: `M-F-01` `docs/g1/DAVET-PAKETI.md:69`; `M-F-04` `lib/app/screens/review_screen.dart:15`; `M-F-30` `packages/ostinato_posture/test/camera_posture_adapter_test.dart:87`; `M-F-82` `test/dependency_pin_test.dart:231`; `M-F-125` `tools/validate_library.py:130`; `M-F-186` `lib/app/screens/lesson_scored_screen.dart:153`; `M-F-232` `tools/validate_library.py:226`; `M-F-263` `lib/app/camera_pose_source.dart:22`; `M-F-265` `test/dependency_pin_test.dart:20` (Pub treats different ref strings of one Git package as separate sources, per `pubspec.yaml:54-57`); `M-F-444` `tools/run_gates.sh:80`; `M-F-634` `test/audio_buffer_privacy_test.dart:374`. The full list is reproducible with `grep -rEo 'M-F-[0-9]+' lib packages tool tools docs test config`.
- `M-L-nn` (2 codes) and `M-O-nn` (38 codes): same ledger, mostly in `tools/dart_pilot/`, `tools/validate_ruleset.py` and `docs/g4-prep/`; for example `M-O-03` `packages/ostinato_audio/pubspec.yaml:16` (pin core by tag, never by path), `M-L-01` `lib/app/pose_model.dart:9`.
- `O-nnn` (ledger entries, for example `O-099`, `O-116`), `J-nnn` (`J-028`), `YENİ-nn` (`YENİ-13`), `DEN-xx-nn` (`DEN-KT-01`), `OST-nnn` (tickets): ticket or finding codes, not decisions as such. Their text is in the earlier vault notes, not in this repo.

## 5. Gaps

- No file in this repo explains the `H-`, `D-`, `K-` and `M-` families as a whole. The earlier vault notes (read through the vault's git tag `pre-simplify-2026-12-15`) hold the guide the `K-` and "Kılavuz §4" citations point to.
- `docs/yula-execution/DECISIONS.md:4` states its measurement base as `origin/main dfd61146`, so ADR-004's "main is 1.0.1+10" is old; main is 2.0.0+13 (`pubspec.yaml:19`).
- ADR-003 says README is old and "README gets an age banner as separate work"; that banner does not exist.
