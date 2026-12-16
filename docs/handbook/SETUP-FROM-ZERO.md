# Setup from zero: empty machine to green `flutter analyze` and `flutter test`

Written 2026-12-16 from the repo sources at `main` `aec50ee2`. Nobody has followed these steps on a clean machine yet; the `## Trial record` at the end is for that. Where a result is only expected from reading the sources, it says "expected". This document covers the host checks only (analyze, tests, gates). It does not cover signing, store builds or device builds; for those see `docs/release/YAYIN-DUZENI.md` and `docs/device-day/PROFIL-DERLEME.md`.

## What CI installs (the reference)

| Item | Version | Source |
|---|---|---|
| Flutter | 3.47.9, stable channel (Dart `^3.11.0`) | `.fvmrc`, `.github/workflows/checks.yml:62-65`, `pubspec.yaml:21-22` |
| Rust | 1.100.1 with clippy and rustfmt, plus 9 targets | `rust/rust-toolchain.toml:4-7`, installed by `(cd rust && rustup toolchain install)` at `checks.yml:90-93` |
| Python 3 | not pinned; CI uses the runner default (the author's machine had 3.14.7) | no `setup-python` step in `.github/workflows/` |
| `flutter_rust_bridge` | 2.13.0 (Dart and Rust equal) | `pubspec.yaml`, `rust/Cargo.toml:21` |
| Runner | `ubuntu-26.04` for tests; `macos-26` for the iOS build | `checks.yml:35`, `:354` |

You need a Mac or Linux machine, `git`, `curl`, `shasum` (the fetch script calls `shasum -a 256`, `tool/fetch_pose_model.sh:41`), `python3` and `bash`. Android SDK and Xcode are NOT needed for analyze and test (the Android and iOS builds are separate CI jobs, `checks.yml:206`, `:352`).

## Steps

1. Install Flutter 3.47.9. Either with FVM (the repo has `.fvmrc` with `"flutter": "3.47.9"`) or by checking out that version of the Flutter SDK. Expected: `flutter --version` prints Flutter 3.47.9 and a Dart 3.11 line. If your Flutter is another version, `flutter pub get` may fail on `pubspec.lock` (not verified).

2. Install Rust with rustup (https://rustup.rs). Expected: `rustup --version` works.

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
   This reads `rust/rust-toolchain.toml`. Expected: rustup downloads 1.100.1 and the nine targets (iOS, Android, macOS, Linux). It is a large download; `flutter test` builds the Rust crate for the host through `hook/build.dart` and needs the host target to be listed there (`rust-toolchain.toml:16-22` comment).

5. Fetch the pose model (git-ignored, so a fresh clone does not have it).
   ```
   bash tool/fetch_pose_model.sh
   ```
   Where it comes from: the script downloads `pose_landmarker_full/float16/1/pose_landmarker_full.task` from `storage.googleapis.com/mediapipe-models` (`tool/fetch_pose_model.sh:20-24`) and stops unless the SHA-256 equals the value pinned in the script (`:22`, `:39-44`). The file lands at `assets/models/pose_landmarker_full.v1.task`, which `pubspec.yaml:289` lists as an asset, so analyze and tests need it. Before downloading, the script copies the file from a Core checkout under `$HOME/Documents/YULAlab-AI/ventures/motion-core/lib/tools/fixture_pipeline/models/` if that exists (`:48`); on a clean machine it does not, so it downloads. Expected last lines: `SHA doğrulandı: 5134a3aa...` and `-> assets/models/pose_landmarker_full.v1.task` (the messages are in Turkish).

6. Resolve dependencies exactly as CI does.
   ```
   flutter pub get --enforce-lockfile
   (cd packages/ostinato_audio && dart pub get --enforce-lockfile)
   (cd packages/ostinato_posture && dart pub get --enforce-lockfile)
   (cd tools/dart_pilot && dart pub get --enforce-lockfile)
   ```
   (`checks.yml:88`, `:142-147`). Expected: "Got dependencies" without lockfile changes. How Motion Core resolves: all Core packages are `git:` dependencies on `https://github.com/kocakkmustafa/motion-core.git` at one pinned commit (`pubspec.yaml`, `ref: d8d63cc9...`), so a machine without a sibling Core folder fetches them from GitHub; no local Core checkout is needed. `pubspec_overrides.yaml` (root and in both sub-packages) is committed; the root one only redirects `video_player` and three platform packages to `third_party/video_player_permit/` (inside this repo), and the two sub-package ones are empty (`dependency_overrides:` with nothing). CI has an optional read-only token step for Core that is skipped when the secret is absent, because Core is public (`checks.yml:70-89`).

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
   Expected: all tests pass ("All tests passed!"). The author did not run the suite; the number of tests on main is not verified. CI adds `--coverage` and coverage floors (`checks.yml:158-172`, `tools/coverage_floor.v1.json`); these are not needed for a green local run.

9. Run the fast Python gates (optional but the same set CI runs in `gates-py`).
   ```
   bash tools/run_gates.sh --set py --ci
   ```
   Expected: every gate prints a pass line and the script exits 0. `--set` takes `all`, `fast` (py + dart), `py`, `dart`, `heavy` (`tools/run_gates.sh:21-23`). `heavy` is the nightly mutation gate (`.github/workflows/gates-heavy.yml`, cron 02:17).

10. Install the commit hook (once per clone).
    ```
    bash tool/install_hooks.sh
    ```
    It sets `core.hooksPath` to `tools/git-hooks` and makes each commit run `tools/run_gates.sh --set fast`; the only documented bypass is `SKIP_PRE_COMMIT_GATE=1` for emergencies (`tool/install_hooks.sh:3-5`, `tools/git-hooks/pre-commit:9-13`; `AGENTS.md` forbids `--no-verify`). Expected: `core.hooksPath -> tools/git-hooks`.

11. Rust checks, only if you change `rust/` (CI job `rust-r0`, `checks.yml:449-456`).
    ```
    cd rust
    cargo fmt --check
    cargo clippy --locked --workspace --all-targets -- -D warnings
    cargo test --locked --workspace
    ```
    `cargo deny` also runs in CI (`checks.yml:456`); installing it locally is not described in the repo.

## Common failures (from what the repo documents)

- `Failure writing output to destination` (curl exit 23) in the pose-model step: the `assets/models/` folder did not exist. The script now creates it (`tool/fetch_pose_model.sh:37` `mkdir -p`).
- `SHA UYUŞMUYOR` from the fetch script: the downloaded file differs from the pin. Never switch the URL to `latest`; the `latest` and `1` models differ with the same size (`tool/fetch_pose_model.sh:8-12`).
- Dangling `build` symlink on another machine made `flutter test` crash in the past; `build` is now untracked and the gate script repairs it (`tools/run_gates.sh:48-52`, `.gitignore:3-8`). Do not commit a `build` link.
- A Rust target missing in `rust-toolchain.toml` breaks `flutter test` through `native_toolchain_rust` (`rust/rust-toolchain.toml:16-20` comment). Run step 4 again.
- Two pins of the same Core package with different ref strings are two sources for Pub (`pubspec.yaml:46-50`). Change all pins together, and only on a task order (`AGENTS.md`).
- `flutter pub get --enforce-lockfile` fails when `pubspec.lock` and `pubspec.yaml` disagree; fix the lockfile in a normal commit, do not drop the flag (not documented beyond CI use; not verified).
- Pre-commit hook fails: it runs the same gates as CI; read the failing gate name and fix the cause. `check_gate_ci_coverage.py` forbids loosening a gate (`AGENTS.md`).

## Not covered / not verified

- A clean-machine run of any step above.
- Windows.
- Which Python version CI uses (default of the runner, not pinned).
- Android and iOS release builds, signing, and `cargo deny` installation.

## Trial record

To be filled by a session that did not write this document.
