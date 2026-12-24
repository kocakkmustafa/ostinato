# Ostinato 2.0 feature inventory

Read at commit `48828b3684c22770e0fb9e46332538850567bbc6` (main, `pubspec.yaml:19` version 2.0.0+13), on 2026-12-17. Nothing was run on a device or against the live backend; every row was read from the code at this commit.

How to refresh this document:

- `git rev-parse HEAD`
- `grep -nE "^const" lib/app/ostinato_release_policy.dart`
- `grep -rnE "(bool|String|int)\.fromEnvironment" lib`
- `grep -rnE "dart-define|DEVDAY|OSTINATO_FAKE|MOTION_SUPABASE" .github tool tools ios android docs/release` (found no build script or workflow that passes a define; the release build command is not in the repo, see `docs/operations/PROD-CONFIG-INVENTORY.md:75`)
- `python3 tool/count_lessons.py` (output at this commit: `gtr: 258 ders + 5 test`, `ear: 65 ders + 2 test`, `toplam: 323 ders + 7 test`)

## Table A: release flags

Counts at this commit: 12 policy declarations in `lib/app/ostinato_release_policy.dart` (10 booleans, 1 set, 1 enum value) plus 3 defines elsewhere in `lib/`. Of the 10 booleans, 8 are closed in the release build and 2 are open. The set and the enum value are fixed values, not switches that wait to open. Update 2026-12-22 (O2-072, O2-073, O2-074): the stage, the fading guides and the first three minutes are open and their three switches and device-day defines are deleted, so 5 of these booleans remain closed; `test/devday_defines_test.dart` keeps the old names out. Line numbers below are those of the commit the table was written at.

| Flag | file:line | Value in release build | User gets when closed | To open or remove for 2.0 | Test that pins the closed state |
|---|---|---|---|---|---|
| `ostinatoPaidFeaturesAvailable` | `lib/app/ostinato_release_policy.dart:6` | `true` (open) | n/a (open). Closed would remove the membership page and the paid gate | Stays open; sandbox purchase proof on a device (`device`) | none found that pins the value; `test/motion_account_consumer_test.dart` runs with sales open |
| `ostinatoOpenInstruments` | `:14` | `{'guitar'}` | Voice and piano have no entry | Stays; not a switch (`none`) | `test/v1_store_scope_test.dart` ("... route renders no page, no lessons"), `test/two_courses_only_test.dart` ("app policy opens the same list") |
| `ostinatoEarTrainingOpen` | `:21` | `true` (open) | n/a (open) | Stays open; the comment at `:17` says 48 lessons, the tree has 65 (`none`) | `test/v1_store_scope_test.dart` ("ear training ships: bundled, opened by the release flag"), `test/two_courses_only_test.dart` |
| `ostinatoCameraPracticeAvailable` | `:24` | `false` | No live camera practice; Core camera coaching stays off (`motion_account_bootstrap.dart:350`) | Remove the live path or open after a phone network capture (`device`) | `test/ux_05f_camera_zero_test.dart` ("05f-3a: the camera flags ship closed"), `test/k8_camera_lesson_test.dart` ("release gates are closed") |
| `ostinatoCameraLessonsOpen` | `:36` | `false` | Camera lessons stay checklist-only, no mirror card | Device capture, iOS permission, Android `CAMERA` permission is removed in `android/app/src/main/AndroidManifest.xml:16-18` and comes back with the flag through `android/app/src/cameraLessons/AndroidManifest.xml`, Privacy Report (`device`, `Motion direction` for scope) | `test/ost_074_camera_lessons_test.dart` ("the real flag is false"), `test/ux_05f_camera_zero_test.dart`, `test/k8_camera_lesson_test.dart` |
| `ostinatoListenTryFixRepeatOpen` | `:46` | `false` | Practice result as before, no correction card | Open only with measured false-accept evidence, else remove (`device`) | `test/listen_try_fix_test.dart` ("bayrak varsayılan KAPALI") |
| `ostinatoTeenPurchasePolicy` | `:70` | `MotionTeenPurchasePolicy.storeFamilyControls` | n/a (policy value) | Stays (`none`) | `test/teen_purchase_policy_test.dart` ("Ostinato selects store family controls, not the Core default") |
| `ostinatoProgressSyncAvailable` | `:77` | `false` | Progress stays on the device; onboarding copy says local (`lib/app/screens/onboarding_screen.dart:276`) | Built (O2-088, O2-089), switched off; open after the live steps, then remove the flag (`Motion direction`, `live`); the old `lib/app/sync/` engine is removed (O2-091) | `test/onboarding_test.dart` (the progress card says local while the flag is false) |
| `ostinatoMidiKeyboardAvailable` | `:79` | `false` | No keyboard input and no Music keyboard row in Settings; the phone's MIDI system is not touched | A lesson that uses the notes (O2-164), then a round with a real keyboard (`device`) | `test/o2_161_midi_keyboard_test.dart` ("ships closed") |
| `ostinatoMidiBluetoothAvailable` | `:88` | `false` | Keyboards by cable only; the app never asks for Bluetooth and the Android build has no Bluetooth permission (`android/app/src/bluetoothMidi/AndroidManifest.xml` is merged only while it is `true`) | Needs the flag above; a round with a real Bluetooth keyboard on both systems, the store privacy forms, and the permission lists of `tools/verify_merged_manifest_no_camera.py` and `test/camera_permissions_absent_test.dart` (`device`) | `test/o2_162_midi_bluetooth_test.dart` ("ships closed") |
| `ostinatoParentalConsentEnabled` | `:118` | `false` | Under-13 gets the permanent age block, no consent call | Founder approval, store declarations, Core server side live, mail sending secret (`founder`, `live`, `secret`) | `test/parental_consent_test.dart` ("flag is false") |
| `ostinatoAgeQuestionAtOpening` | after the row above | `false` | An account without a stated age is asked only on the account and membership pages | Core age table live (`live`); that migration is needed before ANY build with Core `81ce82b` or newer is published, with this switch off too | `test/o2_057_age_question_test.dart` ("both are switched off in the app") |
| `ostinatoRustNoteJudge` | end of `lib/app/ostinato_release_policy.dart` | `false` | Notes are judged by the Dart judge, as today; no Rust judge is asked | A yes of `tool/judge_compare/decide.py` on measured logs (O2-168), then the founder's word on the release (`device`, `founder`); the Dart judge stays as fallback for one release | `test/rust_first_judge_test.dart` ("the live controller keeps its own Dart judge") |
| `MOTION_SUPABASE_URL` | `lib/app/motion_account_bootstrap.dart:38` | build define, value not in repo | Empty means the account cannot start | The release command that supplies it is not in the repo (`secret` handling, `live`) | none found |
| `MOTION_SUPABASE_PUBLISHABLE_KEY` | `lib/app/motion_account_bootstrap.dart:39-41` | build define, value not in repo | as above | as above | none found |
| `OSTINATO_FAKE_MIC` | `lib/app/practice/practice_audio_input.dart:13` | unset; also requires `kDebugMode` (`:19-20`), false in profile and release | no fake microphone | none; debug only | `test/debug_fake_mic_test.dart` (name not read; not verified) |
| `OSTINATO_RUST_JUDGE` | `lib/app/practice/loop/rust_first_judge.dart` | unset; a release build ignores it | nothing | none; our own debug and profile builds only | `test/rust_first_judge_test.dart` |

## Table B: features

32 rows at this commit: 26 `open`, 5 `closed by flag`, 1 `partly`, 0 `not built`. "Left for 2.0" uses the reason classes `device`, `secret`, `live`, `Motion direction`, `founder`, `none`. iOS and Android: "same" means no platform check was found in the code for that row (search: `grep -rnE "Platform\.(isIOS|isAndroid)|TargetPlatform\." lib`; the hits are in the platform notes below).

Platform notes found by that search: store product ids and store links differ (`lib/app/ostinato_membership_page.dart:23-45`); the session store runs on iOS and Android only (`lib/app/session/ostinato_session_storage.dart:35`); the native audio arbiter has an iOS-only field in one recovery call (`lib/app/audio/native_audio_arbiter_channel.dart:429`); recommended-update version is read per platform (`lib/app/recommended_update.dart:39-40`); the mic health and setup screens treat an unknown audio environment differently on iOS (`lib/app/practice/setup/setup_wizard_screen.dart:346`, `mic_health_screen.dart:144`). Native code exists on both sides (Swift in `ios/Runner/`, Kotlin in `android/app/src/main/kotlin/com/yulalab/ostinato/`). Android declares `RECORD_AUDIO` and strips `CAMERA`; iOS carries both usage strings (`ios/Runner/Info.plist:49,51`).

| Feature | State in release build | iOS / Android difference | Where it lives | Main tests | Left for 2.0 |
|---|---|---|---|---|---|
| **First run and setup** | | | | | |
| Welcome pages | open | same | `lib/app/screens/onboarding_screen.dart`, `lib/app/onboarding_store.dart` | `test/onboarding_test.dart`, `test/yeni_20_first_run_taps_test.dart` | none |
| First three minutes flow | open, once after the welcome (O2-074) | same | `lib/app/first_minutes/` | `test/first_three_minutes_screen_test.dart`, `test/first_minutes_analysis_test.dart` | device (scenario run) |
| Setup wizard and room calibration | open | iOS: unknown audio environment handled separately (`setup_wizard_screen.dart:346`) | `lib/app/practice/setup/` | `test/setup_wizard_test.dart`, `test/setup_calibration_test.dart` | device |
| Microphone health screen | open (from Settings) | iOS: same unknown-environment rule (`mic_health_screen.dart:144`) | `lib/app/practice/setup/mic_health_screen.dart` | `test/mic_health_screen_test.dart` | device |
| Music keyboard (MIDI) by cable and over Bluetooth, with its delay measured by tapping | closed by flags `ostinatoMidiKeyboardAvailable`, `ostinatoMidiBluetoothAvailable` | iOS: the system's Bluetooth MIDI list; Android 8+: the system's companion device list | `lib/app/midi/`, `ios/Runner/MidiInput.swift`, `ios/Runner/MidiBluetooth.swift`, `MidiInput.kt`, `BluetoothKeyboards.kt` | `test/o2_161_midi_keyboard_test.dart`, `test/o2_162_midi_bluetooth_test.dart`, `test/o2_162_midi_keyboard_screen_test.dart` | device |
| **Tuner** | | | | | |
| Tuner (free, from home, stage shelf, wizard, lessons) | open | same Dart; native capture on both sides | `lib/app/tuner/` | `test/tuner_screen_test.dart`, `test/tuner_guidance_test.dart` | device |
| **Guitar course and practice loop** | | | | | |
| Guitar course, 258 lessons + 5 level tests (`python3 tool/count_lessons.py`); level 1 free, other levels need membership (`lib/app/course_access.dart:15-18`) | open | same | `content/v1/gtr/`, `lib/app/practice/loop/v1_*`, `lib/app/screens/course_screen.dart` | `test/v1_course_catalog_test.dart`, `test/v1_course_screen_test.dart` | device (purchase proof) |
| Measured practice loop (microphone, count-in, metronome, result) | open | native audio on both sides | `lib/app/practice/loop/`, `lib/app/audio/` | `test/practice_controls_semantics_test.dart`, `test/practice_progress_corrupt_test.dart` | device |
| Level tests (part by part) | open | same | `lib/app/test_flow/` | `test/test_flow_test.dart` | none |
| Listen, try, fix, repeat | closed by flag `ostinatoListenTryFixRepeatOpen` | same | `lib/app/practice/loop/listen_try_fix*.dart` | `test/listen_try_fix_test.dart` | device (recordings), else remove |
| Ghost screen (fading guides) | open, off until the learner turns it on (O2-073) | same | `lib/app/practice/loop/ghost_screen*.dart`, `lib/app/stage/ghost_*.dart` | `test/ghost_screen_test.dart`, `test/ux_05g_ghost_policy_test.dart` | device |
| **Ear course and drills** | | | | | |
| Ear course, 65 lessons + 2 level tests (`python3 tool/count_lessons.py`), on-screen drills, clapping lessons; level 1 free | open | same | `content/v1/ear/`, `lib/app/drill/`, `lib/app/screens/library_screen.dart:234` | `test/ear_course_open_test.dart`, `test/drill_screen_test.dart`, `test/ear_clap_practice_test.dart` | device (clapping measurement) |
| Ear weak points and review due | open | same | `lib/app/course/`, `lib/app/practice/loop/ear_*` | `test/ear_weak_points_test.dart`, `test/ear_review_schedule_test.dart` | none |
| **Camera lessons** | | | | | |
| Camera lessons: 2 mapped lessons and 5 mirror rehearsals (`lib/app/practice/camera/camera_lesson.dart:26,69`) | closed by flag `ostinatoCameraLessonsOpen` | iOS has the camera usage string; Android manifest removes `CAMERA` (`AndroidManifest.xml:16-18`) | `lib/app/practice/camera/`, `packages/ostinato_posture/` | `test/k8_camera_lesson_test.dart`, `test/ost_074_camera_lessons_test.dart`, `test/ost_074_mirror_rehearsal_test.dart` | device, founder (scope), Android permission |
| Live camera practice, live and review screens | closed by flag `ostinatoCameraPracticeAvailable` | same | `lib/app/screens/live_screen.dart`, `review_screen.dart` | `test/ux_05f_camera_zero_test.dart` | device (network capture), or remove |
| **Stage pack** | | | | | |
| Stage home (one Play, handles, path, setup, other practice, tool shelf) | open, the root of the app (O2-072) | same | `lib/app/stage/` | `test/stage_home_test.dart`, `test/stage_layer_semantics_test.dart` | device (scenario) |
| **Account and sign-in** | | | | | |
| Email and password sign-up and sign-in, confirmation resend, password reset, password change, sign-out | open (Core package pinned at `d8d63cc9`) | same; session kept in Keychain or Keystore store | `lib/app/motion_account_bootstrap.dart`, `lib/app/session/` | `test/motion_account_consumer_test.dart`, `test/keychain_session_storage_test.dart` | live, secret (build defines) |
| Account deletion | open | same | Core `deleteCommonAccount`, `lib/app/account_data_*.dart` | `test/account_delete_*_test.dart` | live |
| Choice at sign-out to remove the account's data from the phone; receipt after it and after an account deletion | open | same | `lib/app/account_removal/` | `test/o2_060_*_test.dart` | device |
| Answer when the server asks for a recent sign-in before a new password | open; heard only once the live setting is on | same | `lib/app/ownership_guarded_account_client.dart` | `test/o2_060_removal_receipt_view_test.dart` | live |
| **Age gate and parental consent** | | | | | |
| Age gate (under-13 sign-up blocked, only the fact kept on device) | open | same | `lib/app/age_gate_store.dart` | `test/age_gate_store_test.dart`, `test/age_gate_binding_test.dart` | none |
| Parental consent for under-13 | closed by flag `ostinatoParentalConsentEnabled` | same | `lib/app/parental_consent/` | `test/parental_consent_test.dart` | founder, live, secret |
| **Membership and purchase** | | | | | |
| One subscription, monthly and yearly; store manage and refund links; terms and privacy links; teen purchase left to store family controls | open | product ids and links differ (`ostinato_membership_page.dart:23-45`) | `lib/app/ostinato_membership_page.dart`, `membership_purchase_hub.dart`, `ostinato_paid_access.dart` | `test/ostinato_membership_test.dart`, `test/ost_119_membership_session_test.dart`, `test/teen_purchase_policy_test.dart`, `test/o2_059_membership_panel_test.dart`, `test/o2_059_purchase_hub_test.dart`, `test/o2_059_member_unchecked_test.dart` | device (sandbox purchase, family approval, refund), live |
| **Progress and weekly goal** | | | | | |
| Practice records and history on device | open | same | `lib/app/session_store.dart`, `lib/app/practice/loop/practice_progress_store.dart` | `test/practice_progress_corrupt_test.dart`, `test/practice_progress_newer_schema_test.dart` | none |
| Weekly goal and weekly streak (local) | open | same | `lib/app/retention/` | `test/weekly_goal_test.dart`, `test/weekly_goal_store_test.dart` | none |
| Progress copy as text (JSON, clipboard; no import) | open (Settings) | same | `lib/app/progress_export.dart`, `lib/app/screens/progress_export_card.dart` | `test/o2_087_progress_export_test.dart` | device look |
| Progress reset | open (Settings) | same | `lib/app/screens/settings_screen.dart:506` | `test/settings_progress_reset_test.dart` | none |
| **Sync** | | | | | |
| Progress sync | closed by flag `ostinatoProgressSyncAvailable` | same | `lib/app/sync/` (service, state, wire format), `lib/app/screens/progress_sync_card.dart`, `rust/src/sync/` (merge rule) | `test/o2_088_progress_sync_test.dart`, `test/o2_088_progress_wire_test.dart`, `test/o2_089_progress_sync_card_test.dart`, `rust/parity/tests/sync_fields.rs`, `rust/parity/tests/sync_deletion.rs` | Motion direction, live |
| **Settings and accessibility** | | | | | |
| Settings: appearance, language, microphone health, account, membership, own-recording switch, left-handed and colour-blind display, progress reset | open | same | `lib/app/screens/settings_screen.dart` | `test/practice_display_test.dart`, `test/app_theme_preferences_test.dart` | none |
| Accessibility (large text, screen reader labels, reduced motion, high contrast, RTL) | open; covered by widget tests only | same | across `lib/app/` | `test/a11y_guideline_*_test.dart`, `test/a11y_reduced_motion_test.dart`, `test/theme_high_contrast_test.dart` | device (screen reader and large text on a phone) |
| Recommended-update banner | open | per-platform version (`recommended_update.dart:39-40`) | `lib/app/recommended_update.dart` | none found | live |
| **Languages** | | | | | |
| 14 languages (ar, de, en, es-419, fr, hi, id, it, ja, ko, pl, pt-BR, tr, zh-Hans; counted from `pubspec.yaml` asset list), course text per language | open | same; iOS has 14 `*.lproj` folders in `ios/Runner/` for system strings | `assets/l10n/`, `lib/app/app_locale*.dart` | `test/app_locale_preferences_test.dart`, `test/locale_smoke_test.dart`, `test/l10n_course_load_test.dart` | none |
| **Licences and legal pages** | | | | | |
| Third-party licences page | open (Settings) | same | `lib/app/licenses/` | `test/licenses/ostinato_licenses_test.dart` | none |
| Terms and privacy links (membership page, Core account page) | open; pages are on yulalab.com | same | `lib/app/ostinato_membership_page.dart:703-713` | none found | live (site text equals app, not checked) |
| **Crash reporting** | | | | | |
| Crash record hooks | built, switched off (`ostinatoCrashReportSenderConfigured`): consent answers no, nothing is sent; consent of one signed-in adult and the real sender exist behind the flag (O2-098) | same (platform name only is added) | `lib/app/crash_report/` | `test/crash_report_test.dart`, `test/ost_007_crash_consent_test.dart`, `test/o2_098_crash_consent_account_test.dart` | live, founder (server switch, store declarations, his word) |
| Four usage events | built, closed (`ostinatoUsageEventsAvailable`) and left out of a release build; own yes of one signed-in adult, nothing queued (O2-131) | same (platform name only is added) | `lib/app/usage_events/` | `test/o2_131_usage_events_test.dart` | live, founder (server mode `all`, store declarations, privacy page, his word) |
| **Recording of own playing** | | | | | |
| Listen to my own take (off by default, one run, temporary file deleted on leaving) | open as a setting | same | `lib/app/practice/own_recording/` | `test/own_recording_test.dart`, `test/recorder_background_guard_test.dart` | device |

## Contradictions found

Not fixed in this change.

1. A comment in the library screen says the build has no microphone input and no `NSMicrophoneUsageDescription` or `RECORD_AUDIO` (`lib/app/screens/library_screen.dart:147-149`; the same in `lib/app/screens/settings_screen.dart:161-167`); both exist (`ios/Runner/Info.plist:49`, `android/app/src/main/AndroidManifest.xml:4`) and the measured practice loop uses the microphone.
2. The ear course comment says "48 lessons + 2 level tests" (`lib/app/ostinato_release_policy.dart:17`); the tree has 65 lessons + 2 tests (`python3 tool/count_lessons.py`).
3. Settled by O2-076: the policy comment says mirror rehearsals also run in stages 2 and 3 (`lib/app/ostinato_release_policy.dart:26-33`), and the rehearsal map now has entries for stages 1, 2 and 3 (`lib/app/practice/camera/camera_lesson.dart:69-75`). Open: `gtr-s2-m06-01` is in the map but is a self-check lesson, so its card has no screen to appear on.
4. Tests and the screen generator cite policy lines that moved: `test/reachable_screens_test.dart:627` says `:84` (first three minutes is at `:91`), `:766` says `:29` (camera lessons is at `:36`), `tools/gen_screen_candidates.py:92` and `test/generated/screen_candidates.json:44` say `:103` (parental consent is at `:118`).
5. The Settings camera card says live camera posture practice is closed and the course works without a camera (`lib/app/screens/settings_screen.dart:200-204`); once `ostinatoCameraLessonsOpen` opens, the camera lessons make that text incomplete.
6. `docs/handbook/ARCHITECTURE.md:149` carries a release flag table written at an earlier main; line numbers there may differ from this document.
7. `docs/operations/PROD-CONFIG-INVENTORY.md:75` and `docs/release/YAYIN-DUZENI.md` say the release command is not in the repo; the policy comments say "store/release builds never pass" the device-day defines (`lib/app/ostinato_release_policy.dart:57-59`). Only the test scan backs that claim; no release command was available to read.
8. The policy comment and the handbook say that a closed instrument page (voice, piano) is a "Coming soon" page (`lib/app/ostinato_release_policy.dart:9-11`, `docs/handbook/ARCHITECTURE.md:154`); the test says that page is gone since 1.0.3 and the route renders nothing (`test/v1_store_scope_test.dart:201-207`).

## Not verified

- Nothing was run on a device, in a simulator, or against the live backend. No test was run; test names come from reading the files.
- Test names for the paid flag value (none pins it), the fake microphone flag (file named, test name not read), terms and privacy links, and the recommended-update banner.
- Sign-in methods come from reading the pinned Core copy in the local pub cache (`d8d63cc9`); a search for social sign-in calls found none, but Core pages were not read end to end. Purchase restore exists in Core (`motion_membership_page.dart`); its behaviour was not checked.
- The README claim of 10 posture lessons outside the course count (`README.md:5`) and the claim that the library lists them were not counted.
- Whether the site text, store listing and app agree (the Scope threshold line) was not compared.
- Accessibility is covered by widget tests; no screen reader or large-text run on a phone.
- Network behaviour: the crash path has one sender (`crash_report_release.dart`, built only with the flag open), and `lib/` has no direct HTTP client use; calls through Core's account package were not traced.
