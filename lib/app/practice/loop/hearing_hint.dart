import 'practice_marks.dart';
import 'practice_score.dart';

/// OST-078: which recovery hint goes with a run of "could not hear" notes.
///
/// Pure Dart (no Flutter, no dart:io). It reads what the product already
/// knows (why each note landed in "could not hear", how fast the notes are,
/// the room floor, the loudest level of the run, the input route) and picks
/// ONE hint. It never changes a note's mark, never reads the engine and never
/// states an accuracy: every threshold below is a UX trigger, not a claim.
/// The OST-009 pre-measurement only gave the direction (dense, short and weak
/// attacks go unheard more often) and is not a product threshold.
enum HearingHint {
  /// Microphone access is off (the run failed with `permission`).
  permission,

  /// A wired or Bluetooth headset microphone is the input.
  headsetMic,

  /// The level never rose above the room floor during the run.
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

/// What the hint offers beyond its text. Only the permission hint has an
/// action button: a run that is still going cannot open the setup wizard
/// (it needs the microphone), so a button there would be dead.
enum HearingHintAction { none, openSettings }

/// The room as the hint logic needs it (the caller maps the floor level).
enum HearingRoom { unknown, quiet, noisy }

/// UX trigger values. Not accuracy claims; reviewed against OST-026 device
/// data. How many recent unheard notes a hint is chosen from.
const int kHintWindow = 8;

/// A reason (or trait) "dominates" when at least this share of the recent
/// unheard notes has it.
const double kHintDominantShare = 0.5;

/// A note or its gap to a neighbour shorter than this (at the current tempo)
/// counts as "short or closely spaced".
const int kHintShortNoteMs = 150;

/// The loudest level must be this far above the room floor for the
/// microphone to count as hearing something (same margin as
/// `MicStripState.silent`, which is unchanged).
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
    this.roomFloorDb,
    this.peakLevelDb,
    this.headsetInput = false,
  });

  /// The run failed because microphone access is off.
  final bool permissionDenied;

  /// The last [kHintWindow] unheard notes, oldest first (no `skipped`).
  final List<HearingObservation> recent;

  /// The room floor in learner words; `unknown` until the count-in ended.
  final HearingRoom room;

  /// Count-in floor and the loudest level since, in dBFS (null = unknown).
  final double? roomFloorDb, peakLevelDb;

  /// A wired or Bluetooth headset microphone is the input.
  final bool headsetInput;

  /// The level never rose [kHintMicDeafMarginDb] above the room floor.
  bool get micSilent {
    final floor = roomFloorDb, peak = peakLevelDb;
    return floor != null && peak != null && peak < floor + kHintMicDeafMarginDb;
  }
}

/// The one hint for [input]. Order (first match wins): permission · headset
/// microphone · silent microphone · too close · app sound · noisy room ·
/// short notes · too far · general.
HearingHint selectHearingHint(HearingHintInput input) {
  if (input.permissionDenied) return HearingHint.permission;
  if (input.headsetInput) return HearingHint.headsetMic;
  if (input.micSilent) return HearingHint.micSilent;
  final recent = input.recent;
  // A trait "dominates" when at least kHintDominantShare of the recent
  // unheard notes has it (never with an empty window).
  bool dominant(bool Function(HearingObservation o) has) =>
      recent.isNotEmpty &&
      recent.where(has).length >= recent.length * kHintDominantShare;
  bool reasonIs(HearingObservation o, HearingReason a, [HearingReason? b]) =>
      o.reason == a || o.reason == b;

  if (dominant((o) => reasonIs(o, HearingReason.tooLoud))) {
    return HearingHint.tooClose;
  }
  if (dominant((o) => reasonIs(o, HearingReason.appPlayback))) {
    return HearingHint.appSound;
  }
  if (input.room == HearingRoom.noisy &&
      dominant((o) => reasonIs(o, HearingReason.unclear))) {
    return HearingHint.noisyRoom;
  }
  if (dominant((o) => o.short)) return HearingHint.shortNotes;
  if (input.room == HearingRoom.quiet &&
      dominant(
        (o) => reasonIs(o, HearingReason.noAttack, HearingReason.tooQuiet),
      )) {
    return HearingHint.tooFar;
  }
  return HearingHint.general;
}

/// The action that goes with [hint]: only the permission hint has one.
HearingHintAction hearingHintAction(HearingHint hint) =>
    hint == HearingHint.permission
    ? HearingHintAction.openSettings
    : HearingHintAction.none;
