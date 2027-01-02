# Ostinato architecture map

Written 2026-12-16 against app `main` `aec50ee2` and Motion Core `main` `a844e43` (the app pins Core at an older commit, see section 2). Every line points to a file you can open. "Not verified" means the author did not check it. Paths without a prefix are in this repo; `core:` paths are in `kocakkmustafa/motion-core`.

Documents in this folder: `README.md` (index), `SETUP-FROM-ZERO.md`, `DECISIONS.md`, `HANDOVER.md`.

## 1. Module map

The app is a thin shell over three parts: the shell in `lib/`, two sub-packages, a Rust crate, and the shared Motion Core. The shell comment says so: `lib/main.dart:33-35` ("the shell is wiring only"), and `test/architecture_boundary_test.dart:1-20` fixes the allowed import directions.

### 1.1 `lib/app/` (one line per top folder)

| Folder | What it owns |
|---|---|
| `audio/` | Microphone capture channel to native code, route and interruption state, audio arbiter, mic permission gate (`audio/audio_capture_channel.dart`, `audio/mic_permission_gate.dart`) |
| `course/` | Ear-course review scheduling and weak-point store (`course/rust_ear_review_scheduler.dart`) |
| `crash_report/` | Consent of one signed-in adult, crash record, filter, restriction check and sender (`crash_report/crash_report.dart`, `account_crash_report_consent.dart`) |
| `usage_events/` | The four usage events of one consenting adult (closed, not in a release build) |
| `curriculum/` | Lesson file model (`curriculum/v1_lesson.dart`) |
| `design/` | Theme, tokens, app scope (`design/ostinato_tokens.dart`) |
| `drill/` | Ear and chord drill generation and screens (`drill/drill_generator.dart`) |
| `first_minutes/` | "First three minutes" flow, shown once after the welcome |
| `licenses/` | In-app licence page and generated third-party list (`licenses/ostinato_licenses.dart`) |
| `parental_consent/` | Under-13 consent screens, controller, wait-token file (`parental_consent/consent_token_store.dart`) |
| `piano/` | The piano course: the page of a written line with its judge, the tuning check, reading lines, the hand observer |
| `practice/` | Practice loop, setup wizard, display preferences, camera lessons, own recording (`practice/loop/`, `practice/camera/`, `practice/own_recording/`, `practice/setup/`) |
| `retention/` | Weekly goal card and store |
| `screens/` | Library, course, lesson, review, onboarding and settings screens |
| `sensitive_screen/` | Screen-capture guard for sensitive pages (`sensitive_screen/sensitive_screen_guard.dart`) |
| `session/` | Supabase session kept in Keychain / Keystore-backed storage (`session/keychain_session_storage.dart:5-6`) |
| `stage/` | The "stage" home shell and its layers (flag closed) |
| `test_flow/` | Level test flow |
| `tuner/` | Tuner controller and analysis on top of `ostinato_audio` (`tuner/tuner_analysis.dart:1`) |

Loose files in `lib/app/` cover the account connection and its bootstrap (`motion_account_bootstrap.dart`, `account_connection.dart`, `ostinato_membership_page.dart`, `ostinato_paid_access.dart`), local account data (`account_data_*.dart`, `account_root_files.dart`), locale and theme preferences, the 14-language catalog glue (`app_translation_catalog.dart`, `app_message_ids.dart`) and the release flags (`ostinato_release_policy.dart`). `lib/main.dart` starts the crash hooks, the account runtime and the widget tree (`lib/main.dart:36-97`).

### 1.2 Sub-packages under `packages/`

| Package | Role | Pointer |
|---|---|---|
| `packages/ostinato_audio` | Pure-Dart musical audio analysis (pitch, onset, chord). No Flutter dependency; Core only as a dev dependency for a clock-contract test | `packages/ostinato_audio/pubspec.yaml:1-3`, `:13-25` |
| `packages/ostinato_posture` | Decision layer for the posture surface (bands, honest states). No Flutter dependency; imports `motion_core` | `packages/ostinato_posture/pubspec.yaml:1-8`, `:11-15` |

The boundary test forbids packages from importing the app or each other and from depending on Flutter (`test/architecture_boundary_test.dart:13-20`). The shell may import only five Core packages: account, camera, content, core, entitlements (same file, rule K-A).

### 1.3 Rust crate `rust/` and how Dart reaches it

- One crate, `ostinato_native`, `staticlib` + `cdylib` (`rust/Cargo.toml:5`, `:12-15`); toolchain pinned to a concrete version in `rust/rust-toolchain.toml:5`.
- Modules: `api` (the only surface exposed to Dart), and pure logic that Dart reaches only through `api`, if at all: `dsp`, `sync`, `progress`, `srs`, `practice`, `retention`, `drill` (`rust/src/lib.rs`).
- Exposed functions today: `srs_schedule`, `merge_progress`, `delete_progress`, `restart_progress` (`rust/src/api/mod.rs`). `rust/src/progress.rs` checks every progress record from Dart; a wrong or newer one is a `ProgressError`.
- Test-only functions (`add`, `dft_magnitude`, `panic_probe`) are in their own crate `rust/probe`. `hook/build.dart` builds it only for the test host, never for iOS or Android.
- Bridge: `flutter_rust_bridge` 2.13.0 on both sides (`pubspec.yaml`, `rust/Cargo.toml:18`). Codegen config `rust/flutter_rust_bridge.yaml` writes `lib/src/rust/api.dart`, `lib/src/rust/frb_generated.dart`, `lib/src/rust/frb_generated.io.dart`; the Rust side is `rust/src/frb_generated.rs`.
- Build: `hook/build.dart` compiles the crate through Flutter native assets (no Cargokit); CI installs the toolchain before `flutter test` and builds (`.github/workflows/checks.yml:90-93`).
- Callers in the shell: `lib/app/course/rust_ear_review_scheduler.dart:19` (`RustLib.init`, ear review scheduling). The only other `RustLib.init` call, `lib/src/dsp/rust_audio_analyzer.dart:22`, is present but not wired to any product caller (`lib/src/dsp/audio_analyzer.dart:3`, `tools/dead_code_exempt.v1.json:47`).

### 1.4 Motion Core pin

- Pin: full 40-character commit `663af469c2ea125b2ef1cb37b50062bb560ceb33`, written once per dependency in `pubspec.yaml` (motion_account, motion_core, motion_content, motion_camera, motion_entitlements, all `git:` with `url: https://github.com/kocakkmustafa/motion-core.git`) and in both sub-packages (`packages/ostinato_audio/pubspec.yaml:24`, `packages/ostinato_posture/pubspec.yaml:14`) and in `tools/dart_pilot/pubspec.yaml:13`. The comment at `pubspec.yaml:59-62` explains why all refs must be identical (Pub treats different ref strings as different sources). A test checks the pins: `test/dependency_pin_test.dart`.
- The pin is the merge commit of core #151 on Core `main` (`663af46`); since the pin before it (`2f66ab6`) only `motion_camera` changed under `packages/` (0.4.1, core #150): MediaPipe Tasks 0.10.33 on iOS and 0.10.35 on Android (OS-14). Nothing on the server has to be live because of it. The pin before it (`2f66ab6`), a direct child of `9dfa71b` (the merge commit of core #149), changed one thing in `motion_account`: the five seconds for clearing the last confirmation before a deletion count only while the app runs, so a phone that stands still no longer stops the deletion. Nothing on the server has to be live because of this move. The test in the app: `test/integration_host/account_deletion_standstill_test.dart`. From the pin before that, since `072ec32` (core #144), only `motion_account` changed under `packages/`: clearer Turkish and Hindi sentences for the age question, the two under-13 blocks and a refused approval (core #147), and the Turkish sentence for an account that waits for a parent (core #149); text only, no string id or behaviour. Core #145 changes server functions and their tests, core #146 documents, core #148 when the core's own checks run; there is no new migration and nothing on the server has to be live because of this move. From the pin before that, since `6e31d3d` (core #140), only `motion_account` changed under `packages/`: a start without a network for the person confirmed last, for seven days, and the password before the account deletion (core #143, O2-116); that record is cleared before a deletion is sent, so a deletion whose answer is lost does not leave the account open on this phone (core #144; its limits stand in the changelog of `motion_account`); two texts that only a host with the open parent path shows (core #142). Core #141 lets the server functions read the platform's new key names first and still accepts the old ones. Nothing on the server has to be live because of this move; the condition from core #122 below still holds. The app code that goes with it is in `lib/app/membership_record_store.dart` and `lib/app/motion_account_bootstrap.dart`. From the pin before that, since `9105c2d`, only `motion_account` changed under `packages/`: room between text, fields and buttons on the account page (core #139); the rest is server, tools, tests and documents, and nothing on the server has to be live because of this move. From the pin before that (core #138), since `f48b17c`, only `motion_account` changed under `packages/`: a confirmed person stays signed in without a network, and session restore ordering with one new optional interface, `MotionSignOutNote` (core #137), and the legal pages of the shared account and membership pages in the reader's language (core #138; both O2-116). The app code that goes with it is in `lib/app/account_ownership_epoch.dart`, `lib/app/session/ostinato_session_storage.dart` and `lib/app/account_removal/account_removal.dart`. The rest of that range is server, tools, tests and documents; no server change has to be live because of this move. Still valid from an earlier pin (core #122, O2-057): new ages for Denmark (15) and for unknown or unlisted countries (18) are behind no switch of the app, so Core migration `20261222180000` must be live before any build with this pin is published. `motion_account` and `motion_entitlements` pin `supabase_flutter` exactly, so the app's own line in `pubspec.yaml` moves in the same change (2.18.5). `git log 2f66ab6..origin/main` in the Core clone lists what the pin does not have.
- Core packages the app imports in `lib/`: `motion_account`, `motion_entitlements`, `motion_content`, `motion_camera`, `motion_core` (import counts from `grep` over `lib/`; the rule is in `test/architecture_boundary_test.dart:13-16`).
- Core packages present in Core but not used by the app: `motion_audio`, `motion_feedback`, `motion_media`, `motion_platform_signals`, `motion_store`, `motion_telemetry` (`core:packages/`); some are transitive (not verified which).

## 2. Data flows

### 2.1 Microphone audio (no upload found in the Dart code; protected by a test; not measured on a phone)

1. The user starts a practice or tuner attempt; the shell checks the permission (`audio/mic_permission_gate.dart`).
2. Dart calls the native channel `com.yulalab.ostinato/audio_capture`, method `start` (`audio/audio_capture_channel.dart:367-370`, `:506`).
3. Android records with `AudioRecord` (`android/.../AudioCaptureStreamer.kt:102`); iOS uses `AVAudioEngine` (`ios/Runner/AudioCaptureStreamer.swift:123`).
4. Samples come back to Dart as a `Stream<RawAudioEvent>` (`audio/audio_capture_channel.dart:200`, `:389`) and go to the analysers in `packages/ostinato_audio` (`tuner/tuner_analysis.dart:1`) and the practice loop. Results are note observations. No network client was found in this path in the Dart code (step 5); native code and plugins were not checked.
5. Evidence, and its limit: the files in `lib/` that import a network-capable library are `account_ownership_epoch.dart`, `motion_account_bootstrap.dart`, `ostinato_membership_page.dart` and three under `session/` (grep for `package:http`, `HttpClient`, `supabase_flutter`); none is in `audio/`, `tuner/` or `practice/`. `test/ost_p0_02_egress_test.dart:1-24` records zero HTTP clients and zero sockets during fake-mic capture and states its own limit: the native (Swift/Kotlin) layer and third-party plugins' own traffic are out of scope, and it is a claim of "protected by a test", not "proven" (`test/ost_p0_02_egress_test.dart:21-24`). The Android manifest holds `INTERNET` (step 7). The on-phone capture (`docs/device-day/SEC-OST-01-YAKALAMA.md`) has not been done (not verified).
6. Optional own recording: a temporary WAV in the temp directory, deleted on the next run or at launch sweep (`practice/own_recording/own_recording.dart:15`, `:61`; `main.dart:49`; ADR-009, `docs/yula-execution/DECISIONS.md:83-87`, which replaces ADR-005 and ADR-007). Whether this feature is reachable in the release build was not checked.
7. The Android manifest holds `INTERNET` and `RECORD_AUDIO` (`android/app/src/main/AndroidManifest.xml:3-4`); the egress test pins that state.

### 2.2 Camera frames (seven guitar lessons, always optional)

1. There is no camera flag and no free live camera practice any more (O2-078). The lessons are listed in `practice/camera/camera_lesson.dart`: the sitting lesson (a hint), the hand lesson (mirror) and five mirror rehearsals.
2. The camera opens only on a tap in the lesson; the permission is asked at that moment. Without it the learner ticks the checklist.
3. Frames are read on the device: `camera_session.dart` owns the camera through `motion_camera`; `camera_pose_source.dart` feeds the pose model file `assets/models/pose_landmarker_full.v1.task` and `packages/ostinato_posture` decides on the result. The mirror uses the `camera` plugin for a live preview only (the sitting lesson also lists the lenses through it, only to see whether a camera exists, before it asks for permission) (`pubspec.yaml` comment above `camera: 0.12.2`).
4. Only the sitting lesson saves something: a seven-field summary in `camera_summaries/` (`session_store.dart`), on the phone, not synced, excluded from the device backup by rule (exceptions: `docs/store/PRIVACY-DECLARATIONS-2.0.md` row 11; not tried on a phone). Settings removes it: "Delete camera summaries" alone, "Reset lesson progress" with the rest.
5. "Raw video stays on the device" is a design rule (`CLAUDE.md:10`), not a measured result, so no public text says it: the camera network capture is not done (`docs/device-day/SEC-OST-01-YAKALAMA.md`, not verified).
6. The Android source manifest declares `CAMERA`; both camera features are optional. The CI check on the merged release manifest (`tools/verify_merged_manifest_no_camera.py`) expects `CAMERA`.

### 2.3 Purchase and entitlement verification

1. The app starts one purchase listener at launch (`main.dart:59`, wired at `motion_account_bootstrap.dart:309`, gated by `ostinatoPaidFeaturesAvailable`, `ostinato_release_policy.dart:6`). It reports each store update through `membership_purchase_hub.dart`. It tells the server whether the person pressed "Restore purchases": only then does the subscription of a deleted account move to the signed-in one. Without the press the server answers 409 `purchase_restore_required`; the hub remembers that for the account and the membership page names the button.
2. Core's entitlement adapter calls the Supabase edge function `motion-verify-purchase` with the store evidence (`core:packages/motion_entitlements/lib/src/supabase_server_adapter.dart:27-28`).
3. The function requires a Bearer token and resolves the user (`core:supabase/functions/motion-verify-purchase/index.ts:47-48`, `:74`), applies a per-user rate limit (`:85`), then verifies with Apple or Google (`:95-96`, provider code in `core:supabase/functions/_shared/motion_store_provider.ts`).
4. It writes the result to table `motion_entitlements` with the service role (`index.ts:148`, `:164`, `:169`). The table has row-level security with a select-own policy (`core:supabase/migrations/20260924230933_motion_foundation.sql:11`, `:30`, `:43-45`).
5. Access checks later read membership through `motion-check-membership` (`core:packages/motion_account/lib/src/motion_account_client.dart:1056-1057`).
6. Store server notifications arrive at `core:supabase/functions/motion-store-notifications` (not read in detail; not verified).
7. A sandbox purchase has not been run end to end (no record in the repo; see `HANDOVER.md` Known gaps).

### 2.4 Parental consent e-mail (under 13 closed)

1. The under-13 device path is closed in every build and has no flag any more (O2-091): it makes no consent request or status call, and an under-13 result is the permanent age block. The account path (13 to the country's consent age) has no flag: Core's account page can send a parent e-mail (`docs/store/PRIVACY-DECLARATIONS-2.0.md`, table 1 row 5).
2. Only tests open it (`parentalConsentEnabled` of `bindMotionAccountRuntime`). Then the app keeps only a random wait token in one file (`parental_consent/consent_token_store.dart:5-12`); the page and controller are in `parental_consent/`, opened from `openParentalConsent` in `motion_account_bootstrap.dart`.
3. Core client calls `motion-parental-consent` (`core:packages/motion_account/lib/src/motion_account_client.dart:775-776`, `:870-871`, `:911-912`).
4. The function mails one approval link to the parent over SMTP configured by `MOTION_SMTP_*` settings; without a complete configuration it fails closed with `mail_unavailable` (`core:supabase/functions/motion-parental-consent/index.ts:30-33`, `:116`). Key names only are listed here; the SMTP values are not in any repo.
5. The server stores only a digest of the wait token (`consent_token_store.dart:6-9`); tables `motion_parental_consents`, `motion_device_consents`, `motion_consent_decisions` (`core:supabase/migrations/`).
6. Design record: `docs/yula-execution/design/ADR-008-veli-izni-akisi.md`.

### 2.5 Progress storage on the device

1. Practice progress is one JSON file `v1_practice_progress.v1.json` in the application support directory (`practice/loop/practice_progress_store.dart:263`, `:281`); a file written by a newer app (an integer schema version above 1) is left untouched and is not treated as damage (`:132-136`, `:155-157`); quarantine is only for corrupt files (`:169-174`, `:186-193`).
2. Camera summaries are lines in `camera_summaries/<account id or local>.jsonl` in the support directory, outside the account folder, because Android's backup rules know no wildcards (`account_data_directory.dart`, `cameraSummaryFolder`). `device_only/` (`deviceOnlyFolder`) is kept out of the backup too: the setup results, the copies of damaged files, with one empty mark for each such file until a screen has told it (`damaged/<account id or local>/`) and who the server confirmed last on this phone, and when (`ostinato.confirmed.v1.json`, `membership_record_store.dart`).
3. Account-scoped data sits under a per-account folder with an ownership epoch (`account_data_directory.dart`, `account_ownership_epoch.dart`).
4. No server copy: progress sync is closed (`ostinatoProgressSyncAvailable`, read only by the account start). The old Dart engine was removed (O2-091). Behind that switch, `lib/app/sync/progress_sync.dart` pulls, merges (`rust/src/sync/`) and pushes the account's lessons; rules: `docs/sync/O2-088-D-phone-sync.md`.
5. The Supabase session is the only credential stored, in Keychain / Keystore-backed storage (`session/keychain_session_storage.dart:5-6`).

### 2.6 Crash record (wired off in release)

1. `main.dart` builds the reporter through `buildReleaseCrashReporter` (`crash_report/crash_report_release.dart`): while `ostinatoCrashReportSenderConfigured` is false it holds `DeniedCrashReportConsent`, `NoNetworkCrashReportSender` and an empty address, so nothing is asked and nothing is sent (decision D-5).
2. The yes belongs to one signed-in account (`crash_report/account_crash_report_consent.dart`, O2-098): one small file in `accounts/<uuid>/`, default no. Only an account with a declared age of 18 or older can give it, on a device without an age limit. Sign-out and a change of account take it back at once in memory and then delete the file; the first look at the account after a start deletes what an ended session or a stopped clean-up left. A server that cannot be reached is not a sign-out. Until it is known who is signed in the answer is no, so a failed start is not reported. Account deletion removes it with the folder.
3. When the flag is open, the record is class name plus the app's own stack frames only (`crash_report.dart`), under the same rules as Core's validator, and goes once to Core's `motion-observe` (table `motion_observations`). `FunctionCrashReportSender` (`crash_report_release.dart`) has its own client with the publishable key and never the session; no repeat, no queue, ten seconds at most.
4. The settings row is hidden while the flag is false, so no user can say yes. The live state of the server function is not verified.
5. The four usage events (`usage_events/`, O2-131) go the same way with a yes of their own. `usage_moment.dart` is the only file the rest of the app calls: `noteUsage` carries no data. `UsageEventReporter` decides whether it is one of the four events and sends it once, without a queue. `ostinatoUsageEventsInBuild` leaves the code out of a release build (the three texts stay in the catalogs) while `ostinatoUsageEventsAvailable` is false.

### 2.7 Account deletion

1. The account page in Core asks for the password and checks it (`confirmPassword`). Then the record that allows a start without a network is cleared, and `motion-delete-account` is called (`deleteCommonAccount`; both in `core:packages/motion_account/lib/src/motion_account_client.dart`).
2. The function checks the Bearer token, rate-limits per user, then deletes the auth user with the service role (`core:supabase/functions/motion-delete-account/index.ts:20`, `:58`, `:72-78`). A receipt table exists (`core:supabase/migrations/20260924230952_motion_deleted_account_receipts.sql`).
3. The app callback `onDeletedAccount` (`motion_account_bootstrap.dart:47`, `:91`) erases local files: personal files in the support root first, then the account's camera summaries, then the account directory (`deleteAccountData`, `AccountDataOperations.delete`).
4. Run end to end against a live server: not verified.

## 3. Trust boundaries

```mermaid
flowchart LR
  D[Device: app, local files, mic, camera] -- "HTTPS, user JWT" --> S[(Supabase: auth, edge functions, Postgres + RLS)]
  D -- "store SDK, receipt" --> ST[Apple / Google store]
  S -- "server API, signed" --> ST
  D -- "opens in browser" --> W[yulalab.com pages]
  S -- "SMTP" --> P[Parent mailbox]
```

| Boundary | What crosses | What authenticates it |
|---|---|---|
| Device to Supabase | Sign-in, session refresh, purchase evidence, membership check, delete request, consent calls, crash record (off) | Publishable key plus the user's JWT (`motion_account_bootstrap.dart:37-40`); the consent `request_device`, `status` and `withdraw` calls ignore the Authorization header and use a device wait token (`core:.../motion-parental-consent/index.ts:615`) |
| Device to store | Purchase, restore, Ask-to-Buy results | The platform store account (store SDK; policy `ostinatoTeenPurchasePolicy`, `ostinato_release_policy.dart:66`) |
| Supabase to store | Receipt verification, store notifications | Provider credentials held as function secrets (names in `core:supabase/functions/_shared/motion_store_provider.ts`; values not in any repo) |
| Supabase internal | Edge function to database | Service-role key inside the function; clients are limited by RLS policies (`core:supabase/migrations/20260924230933_motion_foundation.sql:29-45`) |
| Device to yulalab.com | Terms and privacy links opened in the browser; nothing is sent by the app (`ostinato_membership_page.dart:769`, `:776`) | None (public pages) |
| Supabase to parent | One consent e-mail | SMTP credentials as function settings (under 13: path closed) |
| Device to Google model host | Build-time download of the pose model, not runtime (`tool/fetch_pose_model.sh:24`) | SHA-256 check in the script (`:22`) |

Whether production policies equal the repo's migrations was never compared (see `HANDOVER.md`).

## 4. Release flag table

File `lib/app/ostinato_release_policy.dart` at this main. A "device-day define" is a `bool.fromEnvironment`, false unless a device build passes `--dart-define`.

| Flag | Line | Value | What it gates |
|---|---|---|---|
| `ostinatoPaidFeaturesAvailable` | 6 | `true` | Subscriptions: account page, paid-access gate, membership page, purchase listener |
| `ostinatoOpenInstruments` | 14 | `{'guitar', 'voice', 'piano'}` | Which instrument courses open |
| `ostinatoEarTrainingOpen` | 21 | `true` | Ear-training course |
| `ostinatoListenTryFixRepeatOpen` | 31 | `false` | Listen, try, fix, repeat loop in the practice result; opens only when the phone measurement passes both main cells (`docs/device-day/verdict/OST-009-VERDICT.md`), never on the computer runs |
| `ostinatoTeenPurchasePolicy` | 39 | `storeFamilyControls` | 13-17 accounts waiting for consent see offers; the store family controls decide the purchase |
| `ostinatoProgressSyncAvailable` | 46 | `false` | Lesson progress between two phones; while false there is no card, no state file and no network call |

The stage (root), the fading guides and the first three minutes have no switch any more (O2-072, O2-073, O2-074). Closed, all literal `false`: the ones of the table above that say so, and `ostinatoCrashReportSenderConfigured`. The age question at the opening (`ostinatoAgeQuestionAtOpening`) is on since 2.0. The voice course, the piano course and the keyboard by cable and over Bluetooth are open since 2026-12-31. Open: 2 (`ostinatoPaidFeaturesAvailable`, `ostinatoEarTrainingOpen`); two more are values, not switches. Comment drift: the ear-training comment still says "48 lessons + 2 level tests" (`:17`) while the tree counts 65 + 2 (`python3 tool/count_lessons.py`).

## 5. Known gaps in this map

- Native code (Kotlin and Swift) was read only at the capture entry points.
- Core `motion-store-notifications`, `motion-offer-eligibility` and `_shared` helpers were not read in detail.
- Production configuration and live behaviour were not read (no live system was touched).
