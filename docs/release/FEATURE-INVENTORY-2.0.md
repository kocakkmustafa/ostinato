# Ostinato 2.0 feature inventory

Read at commit `48828b3684c22770e0fb9e46332538850567bbc6` (main, `pubspec.yaml:19` version 2.0.0+13), on 2026-12-17. Nothing was run on a device or against the live backend; every row was read from the code at this commit.

How to refresh this document:

- `git rev-parse HEAD`
- `grep -nE "^const" lib/app/ostinato_release_policy.dart`
- `grep -rnE "(bool|String|int)\.fromEnvironment" lib`
- `grep -rnE "dart-define|DEVDAY|OSTINATO_FAKE|MOTION_SUPABASE" .github tool tools ios android docs/release` (found no build script or workflow that passes a define; the release build command is not in the repo, see `docs/operations/PROD-CONFIG-INVENTORY.md:75`)
- `python3 tool/count_lessons.py` (output at this commit: `gtr: 258 ders + 5 test`, `ear: 65 ders + 2 test`, `toplam: 323 ders + 7 test`)

## Table A: release flags

Counts at this commit: 12 policy declarations in `lib/app/ostinato_release_policy.dart` (10 booleans, 1 set, 1 enum value) plus 3 defines elsewhere in `lib/`. Of the 10 booleans, 8 are closed in the release build and 2 are open. The set and the enum value are fixed values, not switches that wait to open. The three device-day defines default to false and the repo has no build script or workflow that passes them; `test/devday_defines_test.dart` scans `.github/workflows`, `docs/store`, build scripts and native files for them.

| Flag | file:line | Value in release build | User gets when closed | To open or remove for 2.0 | Test that pins the closed state |
|---|---|---|---|---|---|
| `ostinatoPaidFeaturesAvailable` | `lib/app/ostinato_release_policy.dart:6` | `true` (open) | n/a (open). Closed would remove the membership page and the paid gate | Stays open; sandbox purchase proof on a device (`device`) | none found that pins the value; `test/motion_account_consumer_test.dart` runs with sales open |
| `ostinatoOpenInstruments` | `:14` | `{'guitar'}` | Voice and piano have no entry | Stays; not a switch (`none`) | `test/v1_store_scope_test.dart` ("... route renders no page, no lessons"), `test/two_courses_only_test.dart` ("app policy opens the same list") |
| `ostinatoEarTrainingOpen` | `:21` | `true` (open) | n/a (open) | Stays open; the comment at `:17` says 48 lessons, the tree has 65 (`none`) | `test/v1_store_scope_test.dart` ("ear training ships: bundled, opened by the release flag"), `test/two_courses_only_test.dart` |
| `ostinatoCameraPracticeAvailable` | `:24` | `false` | No live camera practice; Core camera coaching stays off (`motion_account_bootstrap.dart:350`) | Remove the live path or open after a phone network capture (`device`) | `test/ux_05f_camera_zero_test.dart` ("05f-3a: the camera flags ship closed"), `test/k8_camera_lesson_test.dart` ("release gates are closed") |
| `ostinatoCameraLessonsOpen` | `:36` | `false` | Camera lessons stay checklist-only, no mirror card | Device capture, iOS permission, Android `CAMERA` permission is removed in `android/app/src/main/AndroidManifest.xml:16-18` and must be declared again, Privacy Report (`device`, `Motion direction` for scope) | `test/ost_074_camera_lessons_test.dart` ("the real flag is false"), `test/ux_05f_camera_zero_test.dart`, `test/k8_camera_lesson_test.dart` |
| `ostinatoListenTryFixRepeatOpen` | `:46` | `false` | Practice result as before, no correction card | Open only with measured false-accept evidence, else remove (`device`) | `test/listen_try_fix_test.dart` ("bayrak varsayılan KAPALI") |
| `ostinatoGhostScreenOpen` | `:60` | `bool.fromEnvironment('OSTINATO_DEVDAY_GHOST_SCREEN')`, false | No guide-fading switch on the practice screen | Open with the stage pack after a device scenario, then delete flag and define (`device`) | `test/ghost_screen_test.dart` ("bayrak varsayılan KAPALI"), `test/devday_defines_test.dart` |
| `ostinatoTeenPurchasePolicy` | `:70` | `MotionTeenPurchasePolicy.storeFamilyControls` | n/a (policy value) | Stays (`none`) | `test/teen_purchase_policy_test.dart` ("Ostinato selects store family controls, not the Core default") |
| `ostinatoProgressSyncAvailable` | `:77` | `false` | Progress stays on the device; onboarding copy says local (`lib/app/screens/onboarding_screen.dart:276`) | Remove `lib/app/sync/` or open under a new sync design (`Motion direction`, `live`) | `test/progress_sync_test.dart` ("sync stays closed in this release") |
| `ostinatoFirstThreeMinutesOpen` | `:91` | `bool.fromEnvironment('OSTINATO_DEVDAY_FIRST_MINUTES')`, false | Welcome pages, then the root screen | Open with the stage pack after a device scenario, then delete (`device`) | `test/first_three_minutes_screen_test.dart` ("the flag ships closed"), `test/devday_defines_test.dart` |
| `ostinatoStageHomeEnabled` | `:106` | `bool.fromEnvironment('OSTINATO_DEVDAY_STAGE_HOME')`, false | Root after welcome is the library | Open after a device scenario, then delete (`device`) | `test/stage_home_test.dart` ("the flag ships closed"), `test/devday_defines_test.dart` ("all three device-day flags are false without a --dart-define") |
| `ostinatoParentalConsentEnabled` | `:118` | `false` | Under-13 gets the permanent age block, no consent call | Founder approval, store declarations, Core server side live, mail sending secret (`founder`, `live`, `secret`) | `test/parental_consent_test.dart` ("flag is false") |
| `MOTION_SUPABASE_URL` | `lib/app/motion_account_bootstrap.dart:38` | build define, value not in repo | Empty means the account cannot start | The release command that supplies it is not in the repo (`secret` handling, `live`) | none found |
| `MOTION_SUPABASE_PUBLISHABLE_KEY` | `lib/app/motion_account_bootstrap.dart:39-41` | build define, value not in repo | as above | as above | none found |
| `OSTINATO_FAKE_MIC` | `lib/app/practice/practice_audio_input.dart:13` | unset; also requires `kDebugMode` (`:20-21`), false in profile and release | no fake microphone | none; debug only | `test/debug_fake_mic_test.dart` (name not read; not verified) |

## Table B: features

Filled in the next commit.
