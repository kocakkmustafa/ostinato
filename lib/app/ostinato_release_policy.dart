import 'package:flutter/foundation.dart' show kReleaseMode;
import 'package:motion_account/motion_account.dart';

/// Founder decision 2026-10-23: subscriptions are sold in the first release.
/// Core keeps its own default closed; Ostinato opts in here, in one place, for
/// the account page, the paid-access gate and the membership page it opens.
const bool ostinatoPaidFeaturesAvailable = true;

/// v1 store scope (founder, 2026-11-02; store review screens 38–42): only
/// these instruments open their course in this release. The voice course and the
/// piano course follow their own switches ([ostinatoVoiceAvailable],
/// [ostinatoPianoAvailable]), so that one word opens or closes one course. The
/// lessons of a closed course are not bundled (not in pubspec assets) and not
/// counted by `tool/count_lessons.py`.
const Set<String> ostinatoOpenInstruments = {
  'guitar',
  if (ostinatoVoiceAvailable) 'voice',
  if (ostinatoPianoAvailable) 'piano',
};

/// The v1 courses beside guitar and ear training that this build opens. Their
/// way in (`OtherPracticeLayer`) and their level tests in the progress sync
/// follow this list; their language files are named by hand in
/// `AppTranslationsDelegate.shippedCourseCatalogs`. What else an opening
/// needs (package, texts, stores): `docs/openings/README.md`.
const List<String> ostinatoOpenedCourses = [
  if (ostinatoVoiceAvailable) 'voc',
  if (ostinatoPianoAvailable) 'pno',
];

/// Founder decision 2026-11-03 ("first microphone measurement, then open"):
/// the v1 ear training course (48 lessons + 2 level tests; `tool/count_lessons.py`) opens once its drills,
/// clapping lines and part-by-part tests are measured. Ear training is a course, not
/// an instrument: it has its own home card. Free scope: level 1
/// (`ostinatoV1FreeStages`).
const bool ostinatoEarTrainingOpen = true;

/// OST-P0-06 (founder, 2026-11-08, "Dört ürün ana talimatı" §7.1–§7.4):
/// the "listen → try → fix → repeat" loop inside the existing measured
/// lessons. When true the practice result shows ONE measured correction (or
/// "I could not tell this sound apart with confidence" when the signal is
/// weak), a stepped tempo repeat and a next exercise taken from the kind of
/// difference. Nothing is judged "wrong"; nothing is recorded or sent.
/// While false the practice screen and its result are exactly as before.
/// Rollback: leave this false (or revert the PR); no data depends on it.
const bool ostinatoListenTryFixRepeatOpen = false;

/// OS-38: the correction after a take (what differed said aloud on the phone,
/// the written notes beside the heard ones, the "heard wrong" copy) and the
/// first-use sound check. No language model, no audio leaves the phone. Closed
/// until the founder has read its sentences
/// (`lib/app/correction/NOT_APPROVED.md`). While false the practice screen and
/// its result are exactly as before. Rollback: leave this false.
const bool ostinatoCorrectionAvailable = false;

/// Founder decision 2026-10-25 (OST-K1): a 13–17 account still waiting for
/// parental consent sees the subscription offers, and the purchase itself is
/// left to the store's family controls (Ask to Buy / Google Play parental
/// approval). Core R4 keeps its own default closed; Ostinato opts in here for
/// the account page and the paid-access gate. Account features stay closed
/// until consent and under-13 accounts cannot buy.
const MotionTeenPurchasePolicy ostinatoTeenPurchasePolicy =
    MotionTeenPurchasePolicy.storeFamilyControls;

/// Lesson progress between two phones (O2-088, O2-089): `lib/app/sync/` and the
/// card in the settings. While this is false there is no card, no file of it
/// and no network call. Opened by the founder after the live steps; also then
/// each person turns it on for each account on each phone. Temporary: only
/// `motion_account_bootstrap.dart` reads it, and it goes after the opening
/// (O2-091).
const bool ostinatoProgressSyncAvailable = false;

/// OS-52: the family plan screens (`lib/app/family/`). While this is false the
/// membership page has no way in. Opened only with the server part, the store
/// products and approved sentences.
const bool ostinatoFamilyPlanAvailable = false;

/// O2-158: the singing course, open. Turned off, its screens are left out of a
/// release build too; what goes with it: `docs/openings/README.md`.
const bool ostinatoVoiceAvailable = true;
const bool ostinatoVoiceInBuild = ostinatoVoiceAvailable || !kReleaseMode;

/// O2-057 (legal answer accepted, founder's word 2026-12-22, O1 and O3): an
/// account that never stated its age is asked once at every start until it
/// answers, and its account page stays limited until then. Practice, progress
/// and a paid right are not touched. On since 2.0. While false the question is
/// only on the account and membership pages. Core's age table
/// (`20261222180000_motion_age_table.sql`) must be live before any build with
/// this Core is published, also with this switch off. Rollback: leave this
/// false (or revert the PR); nothing is stored for it.
const bool ostinatoAgeQuestionAtOpening = true;

/// O2-164: the piano course, open; the same answer as [ostinatoOpenInstruments]
/// gives for it. Turned off, its pages are left out of a release build too; what
/// goes with it: `docs/openings/README.md`. It opens and closes together with
/// the two keyboard switches below, although single notes are also played to the
/// microphone, without any keyboard.
const bool ostinatoPianoAvailable = true;
const bool ostinatoPianoInBuild = ostinatoPianoAvailable || !kReleaseMode;

/// O2-161: keyboard input by cable (`lib/app/midi/`, `MidiInput.swift`,
/// `MidiInput.kt`). While false the app makes no keyboard object and never
/// touches the phone's MIDI system. Not tried yet: a real cable and keyboard on
/// both systems (O2-165). Only a measured delay is stored, on the phone.
/// Rollback: turn this off together with the piano course (or revert the PR).
const bool ostinatoMidiKeyboardAvailable = true;

/// O2-162: keyboard input over Bluetooth, on top of
/// [ostinatoMidiKeyboardAvailable]. While false no Bluetooth keyboard is read,
/// nothing is searched or asked, and the Android package declares no Bluetooth
/// permission: `android/app/build.gradle.kts` reads this line and adds
/// `src/bluetoothMidi/AndroidManifest.xml` only when it is true. Not tried yet:
/// a real Bluetooth keyboard on both systems (O2-165). Rollback: turn this off
/// (or revert the PR).
const bool ostinatoMidiBluetoothAvailable = true;

/// OST-007: while false the settings row for crash reports is hidden and the
/// consent answers no, so nothing is asked and nothing is sent. The sender
/// (`crash_report_release.dart`) and the rules of the consent exist (O2-098):
/// off at first, one signed-in adult, taken back at sign-out and account
/// change, deleted with the account.
/// Before this opens:
/// - the founder has given his word;
/// - the receiving side is switched on (Core O2-097);
/// - both store privacy panels declare crash data and its passing on to an
///   error reporting service;
/// - the settings copy is read again against what the receiving side keeps.
/// Rollback: leave this false (or revert the PR); the stored choice is only a
/// yes/no on the device.
const bool ostinatoCrashReportSenderConfigured = false;

/// O2-168: who judges a practised note, the Dart judge (false, today) or the
/// Rust judge with the Dart judge behind it (`rust_first_judge.dart`). Both
/// give the same answer on every shared case, so the learner should notice
/// nothing. Turned on only when `tool/judge_compare/decide.py` says yes to the
/// measured logs and the founder agrees to the release that carries it.
/// Rollback: set this false. The Dart judge stays in the app for at least one
/// release after the change (O2-169). Nothing is stored for it.
const bool ostinatoRustNoteJudge = false;

/// OS-48: the piece library (`lib/app/pieces/`, `content/pieces/`): free and
/// own pieces for the open instrument courses, reached from "Another
/// practice". Closed until the founder has read its sentences
/// (`lib/app/pieces/NOT_APPROVED.md`) and piece names. While false there is no
/// way in; the pieces are in the package and shown nowhere. Rollback: leave
/// this false.
const bool ostinatoPieceLibraryAvailable = false;

/// O2-131: the four usage events (`usage_events/`). While false the settings
/// row is hidden, nothing is asked, kept or sent, and a release build leaves
/// the code out; tests and debug builds keep it.
/// Before this opens:
/// - the founder has given his word;
/// - the receiving side runs with mode `all` (Core O2-097), and its daily
///   deletion after 30 days is scheduled and has answered;
/// - the legal paper says what the code does: a token of this start and no
///   install mark, the app version and platform, the two notes on the device,
///   the 30 days;
/// - it was tried on a phone that a backup of before a switch-off does not
///   bring the yes back;
/// - both store privacy panels declare the events with the purpose analytics,
///   and the privacy page names them (`docs/store/PRIVACY-DECLARATIONS-2.0.md`,
///   row 15b), the 30 days, and that a sent event cannot be found and deleted
///   for one person.
/// Rollback: first the server's mode, which stops the counting at once and
/// leaves everybody the switch. False again only in a version that also removes
/// `ostinato.usage_events.v1.json` from every account folder: while this is
/// false nobody follows the account, so signing out would leave the yes and the
/// day behind.
const bool ostinatoUsageEventsAvailable = false;
const bool ostinatoUsageEventsInBuild =
    ostinatoUsageEventsAvailable || !kReleaseMode;
