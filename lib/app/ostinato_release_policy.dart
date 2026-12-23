import 'package:motion_account/motion_account.dart';

/// Founder decision 2026-10-23: subscriptions are sold in the first release.
/// Core keeps its own default closed; Ostinato opts in here, in one place, for
/// the account page, the paid-access gate and the membership page it opens.
const bool ostinatoPaidFeaturesAvailable = true;

/// v1 store scope (founder, 2026-11-02; store review screens 38–42): only
/// these instruments open their course in this release. Any other
/// instrument page (voice, piano) is a simple "Coming soon" page that says
/// what the course will cover and opens no lessons. Their lesson files stay
/// in `content/v1/voc` and `content/v1/pno` as the 2.1 source: not bundled
/// (not in pubspec assets), not counted by `tool/count_lessons.py`.
const Set<String> ostinatoOpenInstruments = {'guitar'};

/// Founder decision 2026-11-03 ("first microphone measurement, then open"):
/// the v1 ear training course (48 lessons + 2 level tests; `tool/count_lessons.py`) opens once its drills,
/// clapping lines and part-by-part tests are measured. Ear training is a course, not
/// an instrument: it has its own home card. Free scope: level 1
/// (`ostinatoV1FreeStages`).
const bool ostinatoEarTrainingOpen = true;

/// Live camera practice stays closed in this release (unchanged).
const bool ostinatoCameraPracticeAvailable = false;

/// K8 (founder 2026-11-01, scope approved 2026-11-04): the camera part of
/// the v1 camera lessons (`camera_lesson.dart`). Decision B4, widened by the
/// founder on 2026-12-16: the camera is used for posture and for hand or arm
/// placement; a trunk-lean hint only in the sitting lesson; elsewhere a mirror
/// that measures nothing and gives no hint; mirror rehearsals also in stages 2
/// and 3 (`v1MirrorRehearsals`); no score; nothing from the mirror is stored.
/// Tickets OST-074 and OST-019. No release is promised here. While false the
/// lessons stay checklist-only and the practice screens carry no mirror card,
/// exactly as before. Independent of Core's
/// `motionCameraCoachingAvailable` and of the live camera practice above.
const bool ostinatoCameraLessonsOpen = false;

/// OST-P0-06 (founder, 2026-11-08, "Dört ürün ana talimatı" §7.1–§7.4):
/// the "listen → try → fix → repeat" loop inside the existing measured
/// lessons. When true the practice result shows ONE measured correction (or
/// "I could not tell this sound apart with confidence" when the signal is
/// weak), a stepped tempo repeat and a next exercise taken from the kind of
/// difference. Nothing is judged "wrong"; nothing is recorded or sent.
/// While false the practice screen and its result are exactly as before.
/// Rollback: leave this false (or revert the PR); no data depends on it.
const bool ostinatoListenTryFixRepeatOpen = false;

/// OST-P0-07 (founder, 2026-11-08, "Dört ürün ana talimatı" §7.4): the
/// "ghost screen" on the existing practice screen. When true a small switch
/// lets the player fade the guides (written line, "Listen first", visual
/// beat) as measured practice repeats; "Show guides" brings them back at any
/// time and start/stop stay reachable. Nothing is stored beyond the session
/// and no skill is claimed. While false the practice screen is exactly as
/// before. Rollback: leave this false (or revert the PR); no data depends on it.
///
/// Device-day define: `bool.fromEnvironment('OSTINATO_DEVDAY_GHOST_SCREEN')`,
/// default false. Only a device-day profile build may pass
/// --dart-define=OSTINATO_DEVDAY_GHOST_SCREEN=true;
/// store/release builds never pass it; main default is false.
const bool ostinatoGhostScreenOpen = bool.fromEnvironment(
  'OSTINATO_DEVDAY_GHOST_SCREEN',
);

/// Founder decision 2026-10-25 (OST-K1): a 13–17 account still waiting for
/// parental consent sees the subscription offers, and the purchase itself is
/// left to the store's family controls (Ask to Buy / Google Play parental
/// approval). Core R4 keeps its own default closed; Ostinato opts in here for
/// the account page, the paid-access gate and the camera gate. Account
/// features stay closed until consent and under-13 accounts cannot buy.
const MotionTeenPurchasePolicy ostinatoTeenPurchasePolicy =
    MotionTeenPurchasePolicy.storeFamilyControls;

/// Lesson progress between two phones (O2-088, O2-089): `lib/app/sync/` and the
/// card in the settings. While this is false there is no card, no file of it
/// and no network call. Opened by the founder after the live steps; also then
/// each person turns it on for each account on each phone.
const bool ostinatoProgressSyncAvailable = false;

/// OST-P0-05 (founder master instruction 2026-11-08, section 7.4): the "first
/// three minutes" flow, shown once after the welcome pages: tap the rhythm
/// (no microphone permission), use your voice (permission asked at the moment
/// of use, with a blameless return to tapping) or go straight to the library.
/// Closed by default: while false the first launch is exactly the welcome
/// pages followed by the library. Rollback: set this to false (or revert the
/// PR); nothing is stored by the flow, so there is nothing to migrate.
///
/// Device-day define: `bool.fromEnvironment('OSTINATO_DEVDAY_FIRST_MINUTES')`,
/// default false. Only a device-day profile build may pass
/// --dart-define=OSTINATO_DEVDAY_FIRST_MINUTES=true;
/// store/release builds never pass it; main default is false (OST-149).
const bool ostinatoFirstThreeMinutesOpen = bool.fromEnvironment(
  'OSTINATO_DEVDAY_FIRST_MINUTES',
);

/// OST-UX-05b (founder master instruction 2026-11-09, ADR-UX-001): the
/// stage shell. While true the root after the welcome pages is the stage
/// (the lesson the learner continues, one "Play", three handles, an opaque
/// tool shelf) instead of the library. Closed by default: while false the
/// root is the library exactly as before. Nothing is stored by the shell, so
/// rollback is leaving this false (or reverting the PR).
///
/// Device-day define: `bool.fromEnvironment('OSTINATO_DEVDAY_STAGE_HOME')`,
/// default false. Only a device-day profile build may pass
/// --dart-define=OSTINATO_DEVDAY_STAGE_HOME=true;
/// store/release builds never pass it; main default is false.
const bool ostinatoStageHomeEnabled = bool.fromEnvironment(
  'OSTINATO_DEVDAY_STAGE_HOME',
);

/// ADR-008 (SEC-OST-02, founder decision "b: parental consent flow",
/// 2026-11-15/16): under-13 children enter through parental approval instead
/// of the permanent age block. While false (default) the under-13 result is
/// exactly today's permanent block: no parent screen is shown, no consent
/// request or status call is ever made, and the purchase rule is unchanged.
/// Turning it on needs a separate founder approval, store text/declaration
/// updates and Core's server side deployed. Rollback: leave this false (or
/// revert the PR); a device that already holds the permanent block keeps it,
/// and one that kept an "under 13" answer gets no ordinary sign-up (O2-057).
const bool ostinatoParentalConsentEnabled = false;

/// O2-057 (legal answer accepted, founder's word 2026-12-22, O1 and O3): an
/// account that never stated its age is asked once at every start until it
/// answers, and its account page stays limited until then. Practice, progress
/// and a paid right are not touched. While false (default) the question is
/// only on the account and membership pages, as before. Opens after the age
/// table of Core is live (`20261222180000_motion_age_table.sql`). Rollback:
/// leave this false (or revert the PR); nothing is stored for it.
const bool ostinatoAgeQuestionAtOpening = false;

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
