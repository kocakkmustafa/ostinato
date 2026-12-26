import '../setup/setup_warning.dart';
import 'heard_cause.dart';
import 'practice_marks.dart';
import 'practice_score.dart';

/// OST-078: which recovery hint goes with a run of "could not hear" notes.
///
/// Pure Dart (no Flutter, no dart:io). It reads what the product already
/// knows (why each note landed in "could not hear", how fast the notes are,
/// the room floor, the loudest level of the run, the input route) and picks
/// ONE hint. It never changes a note's mark, never reads the engine and never
/// states an accuracy: every threshold below is a UX trigger, not a claim.
/// That dense, short and weak attacks are harder to hear is the working
/// assumption behind the hints (OST-009 pre-measurement), not a product
/// threshold or a measured rate.
enum HearingHint {
  /// Microphone access is off (the run failed with `permission`).
  permission,

  /// OST-151: iOS Voice Isolation is on and weak or unclear notes dominate:
  /// the microphone mode itself may be filtering the instrument out.
  micMode,

  /// A wired or Bluetooth headset microphone is the input.
  headsetMic,

  /// No sound arrived in the line ([HeardCause.isSilence]).
  micSilent,

  /// Clipping dominates: too close or too loud.
  tooClose,

  /// The app's own sound (cue, reference, click) was audible.
  appSound,

  /// The room is noisy and the pitch could not be resolved.
  noisyRoom,

  /// Most unheard notes are short or closely spaced.
  shortNotes,

  /// Weak or missing attacks in a quiet room: the microphone is far.
  tooFar,

  /// Nothing more specific can be said.
  general,
}

/// What the hint offers beyond its text. The permission hint has the
/// Settings button (the run already failed). The two hints that say "stop and
/// check the setup" (silent microphone, noisy room) have a button that STOPS
/// the run and opens the setup wizard at its room step (OST-150); the wizard
/// needs the microphone, so the run is closed first. No other hint has a
/// button: it would have nothing to do.
enum HearingHintAction { none, openSettings, openSetup }

/// The room as the hint logic needs it (the caller maps the floor level).
enum HearingRoom { unknown, quiet, noisy }

/// UX trigger values. Not accuracy claims; to be checked on a device (D-SES2).
/// How many recent unheard notes a hint is chosen from.
const int kHintWindow = 8;

/// A reason (or trait) "dominates" when at least this share of the recent
/// unheard notes has it.
const double kHintDominantShare = 0.5;

/// Fewer recent unheard notes than this are too few to call anything
/// dominant (the card can reopen after a snooze with a single new one): the
/// hint stays general. Two, because the card comes after two unclear results
/// (O2-116 S14) and has to name the reason of those two.
const int kHintMinNotes = 2;

/// A note or its gap to a neighbour shorter than this (at the current tempo)
/// counts as "short or closely spaced".
const int kHintShortNoteMs = 150;

/// The loudest level must be this far above the room floor for the
/// microphone to count as hearing more than the room (same margin as
/// `MicStripState.silent`, which is unchanged). A UX trigger, not a claim;
/// staying under it is no proof that no sound arrives.
const double kHintMicDeafMarginDb = 6;

/// One unheard note, as the hint logic sees it.
final class HearingObservation {
  const HearingObservation(this.reason, {this.short = false});

  /// Why the note landed in "could not hear" (never `skipped`).
  final HearingReason reason;

  /// The note is short or closely spaced at the current tempo.
  final bool short;

  /// [event] at [bpm] within [events] (see [isShortNote]).
  factory HearingObservation.of(
    HearingReason reason,
    PracticeEvent event,
    List<PracticeEvent> events,
    num bpm,
  ) => HearingObservation(reason, short: isShortNote(event, events, bpm));
}

/// [event] is short or closely spaced at [bpm]: its own duration, or the gap
/// to the previous or next event in [events], is under [kHintShortNoteMs].
/// A tempo of zero (or less) says nothing, so it is "not short".
bool isShortNote(PracticeEvent event, List<PracticeEvent> events, num bpm) {
  if (bpm <= 0) return false;
  double ms(double beats) => beats * 60000 / bpm;
  final i = event.index;
  final prev = i > 0 && i - 1 < events.length ? events[i - 1] : null;
  final next = i + 1 < events.length ? events[i + 1] : null;
  final spans = <double>[
    ms(event.durationBeats),
    if (prev != null) ms(event.startBeat - prev.startBeat),
    if (next != null) ms(next.startBeat - event.startBeat),
  ];
  final shortest = spans.reduce((a, b) => a < b ? a : b);
  return shortest < kHintShortNoteMs;
}

/// Everything [selectHearingHint] reads.
final class HearingHintInput {
  const HearingHintInput({
    this.permissionDenied = false,
    this.recent = const [],
    this.room = HearingRoom.unknown,
    this.floorDb,
    this.peakLevelDb,
    this.loudestInLineDb,
    this.headsetInput = false,
    this.setupWarnings = const [],
  });

  /// The run failed because microphone access is off.
  final bool permissionDenied;

  /// The last [kHintWindow] unheard notes, oldest first (no `skipped`).
  final List<HearingObservation> recent;

  /// The room floor in learner words; `unknown` until the count-in ended.
  final HearingRoom room;

  /// Count-in floor and the loudest level since, in dBFS (null = unknown).
  final double? floorDb, peakLevelDb;

  /// Loudest block of the line so far in dBFS (null = not measured): from
  /// the same reading as the result's.
  final double? loudestInLineDb;

  /// A wired or Bluetooth headset microphone is the input.
  final bool headsetInput;

  /// OST-151: what the run found out about the setup (the same list the setup
  /// wizard shows). Empty when nothing was detected or nothing could be read.
  final List<SetupWarning> setupWarnings;

  /// Voice Isolation was detected (iOS only). A Bluetooth microphone is NOT
  /// here: it is the headset input, whose own hint already says to turn
  /// Bluetooth off, and the Control Center text would not fit on Android.
  bool get micModeSuspect =>
      setupWarnings.contains(SetupWarning.voiceIsolation);

  /// No sound arrived in the line: the level of the result's own rule, so the
  /// result never says "sound reached the microphone" of such a line.
  bool get micSilent => HeardCause.isSilence(loudestInLineDb);

  /// The level never rose [kHintMicDeafMarginDb] above the room floor: nothing
  /// but the room was heard, so no hint may name a sound of the app or notes.
  /// A count-in of silence measured no room to compare with: the same.
  bool get onlyRoom {
    final floor = floorDb, peak = peakLevelDb;
    if (floor == null || peak == null) return false;
    return HeardCause.isSilence(floor) || peak < floor + kHintMicDeafMarginDb;
  }
}

/// The one hint for [input]. Order (first match wins): permission · input
/// mode (Voice Isolation, with weak or unclear notes dominating) · headset
/// microphone · silent microphone · too close · app sound · noisy room ·
/// short notes · too far · general. App sound and short notes are left out
/// while only the room was heard ([HearingHintInput.onlyRoom]).
///
/// Why the input-mode hint sits before the headset and silent-microphone
/// hints (OST-151): Voice Isolation can make the level look silent, and a
/// Bluetooth headset can be on at the same time; the learner then does
/// something concrete (set Mic Mode to Standard in Control Center), which the
/// generic headset or "nothing covers it" text would not say. It needs the
/// Voice Isolation warning AND weak or unclear notes dominating, so runs with
/// too few unheard notes keep the old hints. A Bluetooth or wired headset
/// microphone alone keeps the headset hint (its text already says to turn
/// Bluetooth off). Clipping and app sound are not caused by the input mode,
/// so they fall through to their own hints.
HearingHint selectHearingHint(HearingHintInput input) {
  if (input.permissionDenied) return HearingHint.permission;
  final recent = input.recent;
  // A trait "dominates" when at least kHintDominantShare of the recent
  // unheard notes has it (never with fewer than kHintMinNotes of them).
  bool dominant(bool Function(HearingObservation o) has) =>
      recent.length >= kHintMinNotes &&
      recent.where(has).length >= recent.length * kHintDominantShare;
  bool reasonIs(HearingObservation o, HearingReason a, [HearingReason? b]) =>
      o.reason == a || o.reason == b;

  if (input.micModeSuspect &&
      dominant(
        (o) =>
            o.reason == HearingReason.noAttack ||
            o.reason == HearingReason.tooQuiet ||
            o.reason == HearingReason.unclear,
      )) {
    return HearingHint.micMode;
  }
  if (input.headsetInput) return HearingHint.headsetMic;
  if (input.micSilent) return HearingHint.micSilent;

  if (dominant((o) => reasonIs(o, HearingReason.tooLoud))) {
    return HearingHint.tooClose;
  }
  if (!input.onlyRoom &&
      dominant((o) => reasonIs(o, HearingReason.appPlayback))) {
    return HearingHint.appSound;
  }
  if (input.room == HearingRoom.noisy &&
      dominant((o) => reasonIs(o, HearingReason.unclear))) {
    return HearingHint.noisyRoom;
  }
  if (!input.onlyRoom && dominant((o) => o.short)) {
    return HearingHint.shortNotes;
  }
  if (input.room == HearingRoom.quiet &&
      dominant(
        (o) => reasonIs(o, HearingReason.noAttack, HearingReason.tooQuiet),
      )) {
    return HearingHint.tooFar;
  }
  return HearingHint.general;
}

/// The action that goes with [hint]: the permission hint opens Settings; the
/// silent-microphone and noisy-room hints stop the run and open the setup wizard;
/// no other hint has an action.
HearingHintAction hearingHintAction(HearingHint hint) => switch (hint) {
  HearingHint.permission => HearingHintAction.openSettings,
  HearingHint.micSilent || HearingHint.noisyRoom => HearingHintAction.openSetup,
  _ => HearingHintAction.none,
};
