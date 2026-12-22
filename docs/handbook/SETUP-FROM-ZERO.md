# Setup from zero: empty machine to green `flutter analyze` and `flutter test`

Written 2026-12-16 from the repo sources at `main` `aec50ee2`. Nobody has followed these steps on a clean machine yet; the `## Trial record` at the end is for that. Where a result is only expected from reading the sources, it says "expected". This document covers the host checks only (analyze, tests, gates). It does not cover signing, store builds or device builds; for those see `docs/release/YAYIN-DUZENI.md` and `docs/device-day/PROFIL-DERLEME.md`.

## What CI installs (the reference)

| Item | Version | Source |
|---|---|---|
| Flutter | 3.47.9, stable channel (Dart `^3.11.0`) | `.fvmrc`, `.github/workflows/checks.yml:62-65`, `pubspec.yaml:21-22` |
| Rust | 1.100.1 with clippy and rustfmt, plus 9 targets | `rust/rust-toolchain.toml:5-7` (`:4` is the `[toolchain]` header; version on `:5`), installed by `(cd rust && rustup toolchain install)` at `checks.yml:90-93` |
| Python 3 | not pinned; CI uses the runner default (the author's machine had 3.14.7) | no `setup-python` step in `.github/workflows/` |
| `flutter_rust_bridge` | 2.13.0 (Dart and Rust equal) | `pubspec.yaml:104`, `rust/Cargo.toml:18` |
| Runner | `ubuntu-26.04` for tests; `macos-26` for the iOS build | `checks.yml:35`, `:354` |

You need a Mac or Linux machine, `git`, `curl`, `shasum` (the fetch script calls `shasum -a 256`, `tool/fetch_pose_model.sh:41`), `python3` and `bash`. Android SDK and Xcode are not needed for analyze and test according to the CI layout (the Android and iOS builds are separate CI jobs, `checks.yml:206`, `:352`). A C toolchain or linker for the host is LIKELY needed, not confirmed: `flutter test` builds the Rust crate for the host through `hook/build.dart` (`cratePath: 'rust'`), and a Rust build normally links with the system linker. The trial machine already had Xcode and its tools, so a machine without a C toolchain was NOT tried; nothing in the repo says what is minimally required.

The pinned Flutter is 3.47.9. The trial (below) ran with Flutter 3.47.5, not the pinned version, and everything passed; the pinned version itself was not tried.

## Steps

1. Install Flutter 3.47.9. Either with FVM (the repo has `.fvmrc` with `"flutter": "3.47.9"`) or by checking out that version of the Flutter SDK. Expected: `flutter --version` prints Flutter 3.47.9 and a Dart 3.11 line. If your Flutter is another version, `flutter pub get` may fail on `pubspec.lock` (trial 2026-12-16: with Flutter 3.47.5 / Dart 3.13.4, `pub get`, analyze and all tests still passed; other versions not verified).

2. Install Rust with rustup (https://rustup.rs). Expected: `rustup --version` works. After installing, make sure `~/.cargo/bin` is on your `PATH` (open a new shell); on the trial machine rustup was installed but not on `PATH`, so `rustup` was "command not found" until `export PATH=$HOME/.cargo/bin:$PATH`.

3. Clone the repo. The repo is public, no token needed.
   ```
   git clone https://github.com/kocakkmustafa/ostinato.git
   cd ostinato
   ```
   Expected: the folder has `pubspec.yaml`, `rust/`, `packages/`, `tools/`.

4. Install the pinned Rust toolchain.
   ```
   (cd rust && rustup toolchain install)
   ```
   This reads `rust/rust-toolchain.toml`. Expected: rustup downloads 1.100.1 and the nine targets (iOS, Android, macOS, Linux). It is expected to be a large download (not tried: the trial machine already had the toolchain, see the trial record); `flutter test` builds the Rust crate for the host through `hook/build.dart` and needs the host target to be listed there (`rust/rust-toolchain.toml:19-21` comment).

5. Fetch the pose model (git-ignored, so a fresh clone does not have it).
   ```
   bash tool/fetch_pose_model.sh
   ```
   Where it comes from: the script downloads `pose_landmarker_full/float16/1/pose_landmarker_full.task` from `storage.googleapis.com/mediapipe-models` (`tool/fetch_pose_model.sh:20-24`) and stops unless the SHA-256 equals the value pinned in the script (`:22`, `:39-44`). The file lands at `assets/models/pose_landmarker_full.v1.task`, which `pubspec.yaml:289` lists as an asset, so analyze and tests need it. Before downloading, the script copies the file from a Core checkout under `$HOME/Documents/YULAlab-AI/ventures/motion-core/lib/tools/fixture_pipeline/models/` if that exists (`:48`, `:52-54`); otherwise it downloads (`:55-57`). The download branch was read, not tried: the trial machine had the local copy (see the trial record). Expected last lines (`tool/fetch_pose_model.sh:43`, `:60`): `✓ SHA doğrulandı: ` followed by the full 64-character SHA-256 (it starts `5134a3aa`), then `→ assets/models/pose_landmarker_full.v1.task` (the messages are in Turkish; the arrow is `→`).

6. Resolve dependencies exactly as CI does.
   ```
   flutter pub get --enforce-lockfile
   (cd packages/ostinato_audio && dart pub get --enforce-lockfile)
   (cd packages/ostinato_posture && dart pub get --enforce-lockfile)
   (cd tools/dart_pilot && dart pub get --enforce-lockfile)
   ```
   (`checks.yml:88`, `:142-147`). Expected: "Got dependencies" without lockfile changes. How Motion Core resolves: all Core packages are `git:` dependencies on `https://github.com/kocakkmustafa/motion-core.git` at one pinned commit (`pubspec.yaml`, `ref: d8d63cc9...`), so a machine without a sibling Core folder fetches them from GitHub; no local Core checkout is needed. `pubspec_overrides.yaml` is committed in the root and in both sub-packages, and also in `tools/dart_pilot/` (`tools/dart_pilot/pubspec_overrides.yaml`, one line `dependency_overrides:`, empty); the root one only redirects `video_player` and three platform packages to `third_party/video_player_permit/` (inside this repo), and the sub-package ones are empty (`dependency_overrides:` with nothing). CI has an optional read-only token step for Core that is skipped when the secret is absent, because Core is public (`checks.yml:70-89`).

7. Run the analyzers.
   ```
   (cd packages/ostinato_audio && dart analyze)
   (cd packages/ostinato_posture && dart analyze)
   flutter analyze
   ```
   Expected: "No issues found!" for each (CI step names at `checks.yml:149-157`).

8. Run the app tests. The first run compiles the Rust crate (cold, slow).
   ```
   flutter test
   (cd packages/ostinato_audio && flutter test)
   (cd packages/ostinato_posture && flutter test)
   ```
   Expected: all tests pass ("All tests passed!"). Trial 2026-12-16 (branch commit `5a3dd61d`): 6723 tests in the root package (about 5 minutes warm), 204 in `ostinato_audio`, 30 in `ostinato_posture`, all passing; the count on a cold machine is not verified. CI adds `--coverage` and coverage floors (`checks.yml:158-172`, `tools/coverage_floor.v1.json`); these are not needed for a green local run.

9. Run the fast Python gates (optional but the same set CI runs in `gates-py`).
   ```
   bash tools/run_gates.sh --set py --ci
   ```
   Without `--ci` the script has a side effect on your home directory: if `build` in the repo root is a symlink with a missing target it creates the folder `$HOME/ostinato_buildout/app`; if `build` does not exist it creates that folder and a symlink `build` pointing to it; if `build` is a real directory or file it prints a warning and skips this (`tools/run_gates.sh:74-90`). With `--ci` (or `--list`) nothing is written to `$HOME` and no link is made (`:75-76`); the environment variable `CI=true` switches the same mode on (`:30`). The command shown uses `--ci`. Expected: the script exits 0 (the trial saw one gate reported as "KANIT BEKLİYOR" rather than passed, see the trial record). `--set` takes `all`, `fast` (py + dart), `py`, `dart`, `heavy` (`tools/run_gates.sh:21-23`). `heavy` is the nightly mutation gate (`.github/workflows/gates-heavy.yml`, cron 02:17).

10. Install the commit hook (once per clone).
    ```
    bash tool/install_hooks.sh
    ```
    It sets `core.hooksPath` to `tools/git-hooks` and makes each commit run `tools/run_gates.sh --set fast`; the only documented bypass is `SKIP_PRE_COMMIT_GATE=1` for emergencies (`tool/install_hooks.sh:3-5`, `tools/git-hooks/pre-commit:9-13`; `AGENTS.md` forbids `--no-verify`). Expected: `core.hooksPath -> tools/git-hooks`.

11. Rust checks, only if you change `rust/` (CI job `rust-r0-check`, `checks.yml:614-625`).
    ```
    cd rust
    cargo fmt --check
    cargo clippy --locked --workspace --all-targets -- -D warnings
    cargo test --locked --workspace
    ```
    `cargo deny` also runs in CI (`checks.yml:625`); installing it locally is not described in the repo. The `rust-r0-check` and `rust-r0-cov` jobs run more than this (`checks.yml:583-741`): the Rust toolchain install (`:608`), the Pose model fetch (`:641`), `flutter pub get --enforce-lockfile` (`:649`), the Dart-to-Rust smoke test `flutter test test/rust_smoke_test.dart` (`:660`), the parity tests `flutter test test/rust_parity` (`:664`), the golden-vector report `dart run tool/rust_parity_export.dart --check rust/parity/golden --report` (`:669`), the `ostinato_parity` measure test and the R2 reports for fft, yin, gate and aligner (`cargo test --locked -p ostinato_parity --test <measure|r2_fft|r2_yin|r2_gate|r2_aligner>`, `:673-689`), installing `cargo-llvm-cov` 0.9.2 (`:712-724`), the parity-crate line coverage floor of 90 percent (`:726-733`) and the floors of the shipped crate (`:735-741`). None of these extra steps were run in the trial.

## Common failures (from what the repo documents)

- `Failure writing output to destination` (curl exit 23) in the pose-model step: the `assets/models/` folder did not exist. The script now creates it (`tool/fetch_pose_model.sh:37` `mkdir -p`).
- `SHA UYUŞMUYOR` from the fetch script: the downloaded file differs from the pin. Never switch the URL to `latest`; the `latest` and `1` models differ with the same size (`tool/fetch_pose_model.sh:8-12`).
- Dangling `build` symlink on another machine made `flutter test` crash in the past; `build` is now untracked and the gate script repairs it (`tools/run_gates.sh:48-52`, `.gitignore:3-8`). Do not commit a `build` link.
- A Rust target missing in `rust-toolchain.toml` breaks `flutter test` through `native_toolchain_rust` (`rust/rust-toolchain.toml:19-21` comment). Run step 4 again.
- Two pins of the same Core package with different ref strings are two sources for Pub (`pubspec.yaml:54-57`). Change all pins together, and only on a task order (`AGENTS.md`).
- `flutter pub get --enforce-lockfile` fails when `pubspec.lock` and `pubspec.yaml` disagree; fix the lockfile in a normal commit, do not drop the flag (not documented beyond CI use; not verified).
- Pre-commit hook fails: it runs the same gates as CI; read the failing gate name and fix the cause. `check_gate_ci_coverage.py` forbids loosening a gate (`AGENTS.md`).

## Not covered / not verified

- A clean-machine run of any step above.
- Windows.
- Which Python version CI uses (default of the runner, not pinned).
- Android and iOS release builds, signing, and `cargo deny` installation.

## Trial record

**Run by:** an AI session (Claude) that did not write this document, on 2026-12-16, started 14:01 (+03). Load average at start 3.39.
**Machine:** macOS 27.2.1 (Darwin 27.2.0), arm64. This is NOT an empty machine: Flutter, Dart, Rust, Python, Xcode were already installed, and the pub cache and cargo registry were warm.
**Clone:** `git clone --branch docs/area-11-handbook https://github.com/kocakkmustafa/ostinato.git` into `/tmp/yula/ostinato/setup-trial/ostinato`, commit `5a3dd61dbf78d8915c290ef1ab9a77ca39420ac4`. No sibling working tree was used by hand.

| Tool | Document asks | Found |
|---|---|---|
| Flutter | 3.47.9 | 3.47.5 stable (not tried: would install 3.47.9; ran with 3.47.5) |
| Dart | 3.11 line | 3.13.4 |
| Rust | 1.100.1 pinned in `rust/rust-toolchain.toml` | 1.100.1 already installed as a rustup toolchain; default `rustc` is 1.97.0 (stable); `rustup` was not on `PATH` |
| Python | not pinned | 3.14.7 |

| Step | Result | Time | Note |
|---|---|---|---|
| 1 Flutter 3.47.9 | not tried | - | would install; 3.47.5 used, everything below still passed |
| 2 rustup | worked after a fix | - | `rustup` not found until `~/.cargo/bin` was put on `PATH` |
| 3 clone | worked | 64 s | has `pubspec.yaml`, `rust/`, `packages/`, `tools/` |
| 4 `rustup toolchain install` | worked | 1 s | "using existing install"; no download happened, so the large-download claim is not tested |
| 5 `fetch_pose_model.sh` | worked, but not as described | <1 s | it copied the file from `$HOME/Documents/YULAlab-AI/ventures/motion-core/...` because that folder exists on this machine; SHA `5134a3aa...` verified; the download branch was NOT exercised |
| 6 `pub get --enforce-lockfile` x4 | worked | 1 s each | "Got dependencies!"; Core git packages and packages came from caches, no network cost visible |
| 7 analyze x3 | worked | 2 s, 1 s, 8 s | "No issues found!" in all three |
| 8 `flutter test` x3 | worked | 293 s, 48 s, 1 s | root 6723 passed, 0 failed; audio 204 passed; posture 30 passed; "All tests passed!" each |
| 9 `run_gates.sh --set py --ci` | worked | 60 s | exit 0; output said "1 kapı KANIT BEKLİYOR (D-KT1 bekleniyor)", counted as not green, not a failure; at the time of the trial step 9 said "every gate prints a pass line", which was not exactly true (step 9 was reworded afterwards, see below) |
| 10 `install_hooks.sh` | worked | <1 s | `core.hooksPath -> tools/git-hooks` |
| 11 Rust checks | not tried | - | only needed when `rust/` changes |

**Totals:** `flutter analyze` (root): 0 issues; both package analyzers 0 issues. Tests: 6723 + 204 + 30 = 6957 passed, 0 failed. The root run was started in the foreground and the tool moved it to the background after 180 s; it finished in 293 s.

**Corrected after the trial:** (1) step 2 now says to put `~/.cargo/bin` on `PATH`; (2) step 1 now records that Flutter 3.47.5 worked; (3) step 8 now gives the test counts instead of "not verified". 

**Changed after the trial record was written (review fixes, by reading the sources; none of these was run again):** the tool table and the paragraph under it (pointer corrections, the host linker marked likely and not confirmed, the Flutter version the trial used); step 4 and step 5 (what was read and not tried, the script's real last lines); step 6 (the fourth overrides file); step 9 (the old "every gate prints a pass line" wording is gone: it now gives the exit code and the "KANIT BEKLİYOR" line the trial saw, and describes the `build` symlink of the non-CI mode); step 11 (the other `rust-r0` steps); "Common failures" (pointer corrections).

**Served from caches / local copies:** the pose model came from the local Core folder, not the internet; the Rust 1.100.1 toolchain and its targets were already installed; Dart packages (including the Core git dependencies) resolved in about 1 s each, so they came from `~/.pub-cache`; the cargo registry (`~/.cargo/registry`) was present, so the Rust crate build during `flutter test` probably used it. These could not be measured separately.

**What this trial does not show:** an empty machine (nothing was installed from scratch: no Flutter, no rustup, no first download of the toolchain targets, no first pub or cargo download, no model download); Linux or Windows; a machine without access to the caches and the local Core copy listed above; Flutter exactly 3.47.9; the cold test time (the 293 s run was warm); steps 11 and the commit hook in use; device builds and signing (excluded by order).
