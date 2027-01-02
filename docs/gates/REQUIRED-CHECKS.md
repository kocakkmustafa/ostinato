# Required checks, one by one (O2-016 · OST-256c, YENİ-45)

Read 2026-12-22 from the workflow files at app main `57d0a4dc` and core main `abc338f0`. For each CI check: what its name suggests, what it proves, and the gap between the two. Nothing here changes a gate. Updated the same day by O2-016-GA (founder's decision
2026-12-22): Rust floor, two Python test files, the XCTest line and the Kotlin count. Updated again by O2-114: the
`player-dart`, `player-android` and `ios-runner-tests` jobs, the 16 KB checks, and the privacy and licence gates.
Updated 2026-12-25 by O2-116 (K22): the "required" columns, and the core table read again from the workflow files at core `ba069824`.
How long the jobs take and which ones were run twice: [CI-RUN-READINGS.md](CI-RUN-READINGS.md).

**How sure is the "required" column?** The list lives in the GitHub ruleset, not in a repo. Both rulesets are called `zorunlu-ci` and cover only the default branch. The Git manager read them on 2026-12-22: the app has the same nine names as before; core had twelve, then five were added the same day and the list of **17** was read back. **Read again on 2026-12-26** from the public API, without signing in (`https://api.github.com/repos/kocakkmustafa/ostinato/rulesets/26211905` and `.../motion-core/rulesets/26211908`): both are active, the app list has exactly the nine names marked "yes" below, the core list exactly the 17, and every name is tied to GitHub Actions. O2-116 changed nothing there. The twelve older core names were never written down one by one: they are the 17 names below minus the five that were added.

## App (`ostinato`)

| Check | Required | Name suggests | Really proves | Gap |
|---|---|---|---|---|
| `gates` | yes | all gates | the five parts below all ended in `success` (skipped or cancelled is red) | proves nothing itself; the parts are not required by name and do not need to be |
| `gates-static` | through `gates` | static analysis | guitar pack integrity, curriculum lint, lesson sources, message ids, privacy manifest, `dart analyze` of two packages, `flutter analyze` | the new-lesson evidence step runs only on a PR |
| `gates-surface` | through `gates` | UI | promise, retention, language and network wording rules; reads files only | renders no screen |
| `gates-packages` | through `gates` | all packages | tests and coverage floors of `ostinato_audio` and `ostinato_posture` | the patched `third_party/video_player_permit` packages are not here: `player-dart` and `player-android` run their Dart and Android tests (not iOS) |
| `gates-app` | through `gates` | the app works | every `test/**/*_test.dart`, in 6 shards, on a Linux host | no device, camera, microphone or store |
| `gates-coverage` | through `gates` | all code is covered | Dart line floors for the app; 80 % of changed Dart lines on a PR | Dart only: Kotlin, Swift, Python and Rust are not counted |
| `gates-py` | yes | Python tests | the `py` set of `tools/run_gates.sh` | one Python test file is in no set (see "Work no check runs"). A device-result gate without a result prints "KANIT BEKLİYOR" and the job stays green; on a release candidate (`release/*` or `OSTINATO_RELEASE_CANDIDATE=1`) it is red |
| `android-release-build` | yes | a store-ready build | the release code path builds; 16 KB pages of every native library and their place inside the phone packages, symbols of the Rust library, no camera in the merged manifest, no test-only Rust library in the package, size budget, 179 Kotlin unit tests | debug-signed on purpose; no emulator or instrumented test |
| `ios-release-build` | yes | a store-ready build | the release code path builds unsigned; symbols of the Rust framework, no test-only Rust library in the package, size budget | runs no test: `ios-runner-tests` runs `ios/RunnerTests` |
| `rust-r0` | yes | a trial from phase R0 | `rust-r0-check` and `rust-r0-cov` both succeeded | the name is historic: this crate now ships and answers the ear review schedule |
| `rust-r0-check` | through `rust-r0` | Rust check | fmt, clippy, all workspace tests, the same three for the test-only crate `rust/probe`, `cargo deny`, Dart bridge smoke and parity tests | the platform difference report fails on structure, not on numbers |
| `rust-r0-cov` | through `rust-r0` | Rust coverage | 90 % line coverage of `ostinato_parity` (test helper) and, from the same run, of the shipped crate `ostinato_native`: 95 % of all hand-written code, 98 % of `api` + `srs` | the floor is a total: one small untested file can hide in it. First run on Linux is the PR of O2-016-GA |
| `licenses` | yes | licences are fine | policy, SBOM and NOTICE agree with the committed files and lock hashes | does not resolve dependencies again |
| `osv` | yes | no vulnerability | no known advisory for the versions in the lock files and the SBOM | only published advisories; runs weekly without a code change too |
| `gitleaks` | yes | no secret | no rule match in the full git history | rule-based; one narrow, tested exemption |
| `dead-code` | yes | no dead code | the pinned tool finds no unused **file** in `lib/` outside the exemption list | unused code inside a file is printed only; packages and Rust are not scanned |
| `player-dart`, `player-android` | no, not yet | the player packages work | Dart analyze and tests of the four patched packages, 130 Android unit tests | iOS (92 tests) stays by hand; the packages have no lock file, so their test tools resolve fresh; make it required after several green runs |
| `ios-runner-tests` | no, not yet | the iOS code is tested | every XCTest of `ios/RunnerTests` on a simulator, on `main`, on pull requests into `release/**`, and on a pull request into `main` that changes `ios/**`, `pubspec.lock` or the workflow, or has `[ios-tests]` in its title | a simulator, not a phone; a release branch needs the workflow file added to it; make it required after several green runs |
| `screen-tests-android`, `screen-tests-ios` | no, ready to be | the critical journeys work on a device | the journeys on an Android emulator (Impeller off) and an iPhone simulator (iOS 27), and an unsigned iPhone release build with Xcode 27; skipped on a pull request that changes nothing they cover (`screen-scope`) | made-up account server and microphone; not a phone; the ruleset takes these two names, not `screen-scope` |
| `judge-compare-android`, `judge-compare-ios` | no, ready to be | both note judges answer the same | recorded notes on an emulator and a simulator; skipped when nothing they cover changed (`judge-scope`) | debug builds, no times |
| `screen-impeller-android` | no, not to be | the journeys with Impeller | the emulator is lost now and then | stays advisory |
| `commit-kimligi` | not in the recorded list | commit identity | every commit of the PR uses an allowed noreply address | red on purpose for Dependabot, so making it required would block those PRs |
| `mut-a` | no, cannot be | - | the gates themselves turn red when sabotaged | runs after the merge and nightly, never on a PR |

## Core (`motion-core`)

| Check | Required | Really proves | Gap |
|---|---|---|---|
| `App-özgü kelime taraması (core API sızıntı kapısı)` | yes | no app name in shipped package code; also migration notes, harvest safety, capture intake and capture schema | the name covers only the first of these |
| `motion_core`, `motion_content`, `motion_media` `(dart test)` | yes (3) | licence gate, analyze and tests per package | coverage is counted in `Line coverage of all packages`, not here; `motion_core` has a committed lock (used, not enforced), the others resolve dependencies fresh |
| `motion_camera`, `motion_feedback`, `motion_audio`, `motion_store`, `motion_entitlements`, `motion_account`, `motion_telemetry` `(flutter test)` | yes (7) | the same | no committed lock, no device |
| `Motion account and purchase server (Deno)` | yes | format, type check and 23 **listed** test files; a step is red when a test file is missing from the list | the files in `tests/local/` need a stack and are not run here |
| `motion_platform_signals (flutter test)` | yes, since 2026-12-22 | the same as the other packages | no committed lock, no device |
| `Geriye uyum kapısı (donuk dört uygulama, OST-CORE-004)` | yes, since 2026-12-22 | the four frozen apps still find every type, table, function and migration they use | names only: signatures, enum members and behaviour are out of scope (core `docs/85-GERIYE-UYUM-KAPISI.md`) |
| `SQL testleri (yerel Supabase yığını)` | yes, since 2026-12-22 | the SQL test files, and the password, observation and health alarm tests, against a real local stack | a new name for this job would block every PR until the ruleset is changed first |
| `osv-scanner (pub ve npm kilitleri)` | yes, since 2026-12-22 | no known advisory in the committed locks | only two locks are committed (`motion_core` and one npm tool); the other ten packages have none |
| `gitleaks (tüm git geçmişi)` | yes, since 2026-12-22 | no rule match in the full history | rule-based |
| `Line coverage of all packages` | no | the line rate of all packages together; from core branch `claude/116-gates` (O2-116, K5) on it is red below 92 %, and red for a `lib/` file that no test loads. Before that branch it only prints the number | one total for all packages: a weak package can hide in it |
| `Çevrimdışı araç testleri (hasat kuralları, yerel yığın koşucusu)` | no | the tools that need no network: harvest rules, local stack runner, account clean-up, health alarm watch, load run; from the same branch on also `tools/live_update` and `tools/trial_project` | the parts that need a stack, OpenCV or NumPy are left out |
| `Göç sırası kanıtının testleri` | no | the rules of the migration order proof and of the last rehearsal | the proof on a real stack is run by hand |

`Health alarm` and `rehearsal …` are not checks of a pull request: the first watches the live service, the second is started by hand.

## Rust coverage: `ostinato_parity` next to `ostinato_native`

Measured 2026-12-22 on macOS arm64 with Rust 1.100.1 and `cargo-llvm-cov` 0.9.2 (the CI versions). CI runs on Linux and may differ by a few lines. The first, third and fourth rows were measured again the same day after O2-084 and O2-085 (O2-016-GA); the second row is the earlier reading.

| What | Lines | Coverage |
|---|---|---|
| `ostinato_parity`, the exact CI command (floor 90 %) | 303 / 315 | **96.19 %** |
| `ostinato_native`, as the tool prints it with `--workspace` or `-p ostinato_native` | 1171 / 4164 | 28.12 % |
| `ostinato_native`, hand-written code, all Rust tests | 3091 / 3181 | **97.17 %** |
| `ostinato_native`, hand-written code, only the crate's own tests | 523 / 3181 | 16.44 % |
| `frb_generated.rs` (generated bridge) | 0 / 264 | 0 % in Rust; used only through the Dart bridge tests |

**Why the tool prints 28 %.** The parity tests compile `rust/src/**` through `#[path]`. The tool reports that copy as `parity/tests/../../src/…` and hides it by default because the path contains `tests/`. The DSP, practice and weekly-goal files then look untested although the golden-vector tests run them. The third row adds both copies together per source line and leaves out inline test code and the generated file. The first two rows use the tool's own line count, so their totals are not comparable with the third.

| Module | Coverage | Tested by |
|---|---|---|
| `api` (bridge functions) | 19 / 19 = 100 % | own tests |
| `srs` (review schedule) | 189 / 189 = 100 % | own tests |
| `sync` | 86 / 86 = 100 % | own tests and parity tests |
| `drill` | 237 / 244 = 97.13 % | own tests |
| `dsp` | 1378 / 1446 = 95.30 % | parity tests only |
| `practice` | 946 / 959 = 98.64 % | parity tests only |
| `retention` | 236 / 238 = 99.16 % | parity tests only |

What this means:
- The shipped crate is well covered today, and `rust-r0-cov` now holds it: `tools/check_rust_native_coverage.py`, 95 % for all hand-written code and 98 % for `api` + `srs`. The margin is for the Linux run; raise the floors to the CI numbers after the first run. 90 % on `ostinato_parity` is not evidence for the shipped crate.
- Of these modules the app uses `api` and `srs` (the ear review schedule). The others are not opened to Dart yet.
- Before this task no Rust test converted the grades 2 (hard) and 4 (easy) from the number the bridge sends. Swapping them would have stayed green. The app sends only 1 and 3 today, so no user was affected. `rating_from_u8_maps_every_grade_and_rejects_the_rest` now pins them.
- The remaining uncovered lines are mostly error texts, simple getters and guard branches.

To repeat the numbers:
```sh
cd rust
cargo llvm-cov clean --locked --workspace
cargo llvm-cov --locked --workspace --no-report
cargo llvm-cov report -p ostinato_parity --summary-only
cargo llvm-cov report --no-default-ignore-filename-regex --lcov --output-path target/native.lcov
python3 ../tools/check_rust_native_coverage.py target/native.lcov   # adds up both copies per source line
```

## Work no check runs

| Missing work | State on 2026-12-22 | Row that owns it |
|---|---|---|
| `tool/test_de_gtr_b_h.py` | green by hand, 2 of 2 (it was red earlier that day); still in no set | gate request, not part of the decision for O2-016-GA |
| `integration_test/` (3 files) on a device | the same test bodies run without a device in `gates-app` (`test/integration_host/`); no device result committed | device result, H1 |
| `ios/RunnerTests` on a real phone | the `ios-runner-tests` job uses a simulator; no device result committed (`gates-py` shows it as its own waiting line; script `tools/h1_xctest_run.sh`) | device result, H1 |
| iOS tests of the patched video player packages | by hand; see `third_party/video_player_permit/NOTICE.md` | open |
| Core: `test_rig.py`, `test_analyze_d2.py`, `test_measures_frames.py` | not run here (need `cv2` or `numpy`) | core request |

## Old versions keep their contract

- PRs into `release/*` run the workflow of that branch. `release/1.0.2` and `release/1.0.3` have three jobs with long names: `analyze + app/audio/posture tests (OST-P0-004)`, `Android release build — kod yolu kanıtı, İMZALI YAYIN DEĞİL (OST-P0-004)` and `iOS release build, no-codesign (OST-P0-004)`. They stay as they are.
- The ruleset covers only the default branch (read 2026-12-22). Do not extend the nine main names to `release/*`: those checks do not exist there and every fix would be blocked. A rule for `release/*` needs the three names above.
- In core, the frozen consumer contract job and its pinned copy (`CI_JOB` in `tools/consumer_contract/contract_check.py`) stay untouched. The frozen `ContentLesson` contract and the additive music extension are not affected by anything in this document.

## When a check is added or renamed

1. A required name must exist on every PR before it is put in the ruleset, and must leave the ruleset before it is renamed.
2. A new part of `gates` or `rust-r0` goes into the `needs` list of the last job, into the part count that job checks (`-eq 5`, `-eq 2`) and into `tools/check_gate_ci_coverage.py`.
3. "Not run" is not green: before a merge, see the check on the exact head commit.
