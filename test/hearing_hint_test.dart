// OST-078: the "could not hear" recovery hint. Pure selection: every hint has
// a positive and a negative example, the priorities are pinned, and the
// shortness of a note is worked out by hand. No thresholds here are accuracy
// claims; they are UX triggers (see hearing_hint.dart).
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/practice/loop/hearing_hint.dart';
import 'package:ostinato/app/practice/loop/hearing_hint_copy.dart';
import 'package:ostinato/app/practice/loop/practice_marks.dart';
import 'package:ostinato/app/practice/loop/practice_score.dart';

HearingObservation o(HearingReason r, {bool short = false}) =>
    HearingObservation(r, short: short);

/// [n] observations: the first [k] with [r], the rest [other].
List<HearingObservation> mix(
  int n,
  int k,
  HearingReason r, {
  HearingReason other = HearingReason.skipped,
  bool short = false,
}) => [
  for (var i = 0; i < n; i++)
    i < k
        ? o(r, short: short)
        : o(other == HearingReason.skipped ? HearingReason.tooQuiet : other),
];

HearingHint pick({
  bool permissionDenied = false,
  List<HearingObservation> recent = const [],
  HearingRoom room = HearingRoom.unknown,
  double? floor,
  double? peak,
  bool headset = false,
}) => selectHearingHint(
  HearingHintInput(
    permissionDenied: permissionDenied,
    recent: recent,
    room: room,
    roomFloorDb: floor,
    peakLevelDb: peak,
    headsetInput: headset,
  ),
);

PracticeEvent ev(int i, double start, double dur) => PracticeEvent(
  index: i,
  kind: PracticeEventKind.pitch,
  startBeat: start,
  durationBeats: dur,
  bar: 0,
  midi: 40,
);

void main() {
  group('HearingObservation.of: short or closely spaced at this tempo', () {
    // 120 bpm: one beat = 500 ms. A sixteenth (0.25 beat) = 125 ms,
    // an eighth (0.5 beat) = 250 ms.
    final events = [
      ev(0, 0, 1), // quarter, far from both neighbours
      ev(1, 2, 0.25), // sixteenth
      ev(2, 3, 1),
      ev(3, 4, 0.5), // eighth
      ev(4, 4.25, 0.5), // 125 ms after event 3
      ev(5, 5, 1),
    ];
    HearingObservation of(int i, double bpm) =>
        HearingObservation.of(HearingReason.noAttack, events[i], events, bpm);

    test('a long note with distant neighbours is not short', () {
      expect(of(0, 120).short, isFalse);
      expect(of(2, 120).short, isFalse);
    });

    test('a short note is short (125 ms < the limit)', () {
      expect(of(1, 120).short, isTrue);
    });

    test('a note with a close neighbour is short even if long itself', () {
      // Event 3 lasts 250 ms but event 4 starts 125 ms after it.
      expect(of(3, 120).short, isTrue);
      // Event 4 lasts 250 ms and the previous note started 125 ms before.
      expect(of(4, 120).short, isTrue);
    });

    test('the same notes are not short at a slow tempo', () {
      // 60 bpm: beat = 1000 ms, sixteenth = 250 ms, 125-ms gap -> 250 ms.
      expect(of(1, 60).short, isFalse);
      expect(of(3, 60).short, isFalse);
    });

    test('exactly kHintShortNoteMs is not short, one ms under is', () {
      // 1 beat at 400 bpm = 150 ms exactly.
      final e = [ev(0, 0, 1), ev(1, 1, 1)];
      expect(
        HearingObservation.of(HearingReason.unclear, e[0], e, 400).short,
        isFalse,
      );
      // 401 bpm -> 149.6 ms.
      expect(
        HearingObservation.of(HearingReason.unclear, e[0], e, 401).short,
        isTrue,
      );
    });

    test('a zero tempo never throws and is not short', () {
      expect(of(1, 0).short, isFalse);
    });

    test('the reason is carried', () {
      expect(of(0, 120).reason, HearingReason.noAttack);
    });
  });

  group('permission', () {
    test('positive: access off -> permission, the only action is Settings', () {
      final h = pick(permissionDenied: true);
      expect(h, HearingHint.permission);
      expect(hearingHintAction(h), HearingHintAction.openSettings);
    });
    test(
      'negative: three unheard notes without a denial are not permission',
      () {
        final h = pick(recent: mix(3, 3, HearingReason.noAttack));
        expect(h, isNot(HearingHint.permission));
      },
    );
    test('priority: permission beats a noisy room and a headset', () {
      expect(
        pick(
          permissionDenied: true,
          room: HearingRoom.noisy,
          headset: true,
          recent: mix(8, 8, HearingReason.unclear),
        ),
        HearingHint.permission,
      );
    });
  });

  group('headset microphone', () {
    test('positive: a headset input', () {
      expect(
        pick(headset: true, recent: mix(3, 3, HearingReason.noAttack)),
        HearingHint.headsetMic,
      );
    });
    test('negative: the phone microphone is not a headset hint', () {
      expect(
        pick(recent: mix(3, 3, HearingReason.noAttack)),
        isNot(HearingHint.headsetMic),
      );
    });
    test('priority: headset beats a silent microphone and clipping', () {
      expect(
        pick(
          headset: true,
          floor: -60,
          peak: -58,
          recent: mix(4, 4, HearingReason.tooLoud),
        ),
        HearingHint.headsetMic,
      );
    });
  });

  group('silent microphone', () {
    test('positive: the peak stays under floor + margin', () {
      expect(
        pick(floor: -60, peak: -58, recent: mix(3, 3, HearingReason.noAttack)),
        HearingHint.micSilent,
      );
    });
    test('boundary: exactly floor + margin is hearing', () {
      expect(
        pick(
          floor: -60,
          peak: -60 + kHintMicDeafMarginDb,
          recent: mix(3, 3, HearingReason.noAttack),
        ),
        isNot(HearingHint.micSilent),
      );
    });
    test('negative: a clearly higher peak', () {
      expect(
        pick(floor: -60, peak: -30, recent: mix(3, 3, HearingReason.noAttack)),
        isNot(HearingHint.micSilent),
      );
    });
    test('negative: no floor or no peak yet (count-in) is not silent', () {
      expect(
        pick(peak: -58, recent: mix(3, 3, HearingReason.noAttack)),
        isNot(HearingHint.micSilent),
      );
      expect(
        pick(floor: -60, recent: mix(3, 3, HearingReason.noAttack)),
        isNot(HearingHint.micSilent),
      );
    });
    test('priority: silent beats a noisy room', () {
      expect(
        pick(
          floor: -40,
          peak: -39,
          room: HearingRoom.noisy,
          recent: mix(5, 5, HearingReason.unclear),
        ),
        HearingHint.micSilent,
      );
    });
  });

  group('too close', () {
    test('positive: clipping dominates (half or more of the window)', () {
      expect(
        pick(recent: mix(8, 4, HearingReason.tooLoud)),
        HearingHint.tooClose,
      );
    });
    test('negative: clipping under half', () {
      expect(
        pick(recent: mix(8, 3, HearingReason.tooLoud)),
        isNot(HearingHint.tooClose),
      );
    });
    test('priority: clipping + a noisy room -> too close', () {
      expect(
        pick(room: HearingRoom.noisy, recent: mix(8, 5, HearingReason.tooLoud)),
        HearingHint.tooClose,
      );
    });
    test('priority: clipping beats short notes', () {
      expect(
        pick(recent: mix(6, 4, HearingReason.tooLoud, short: true)),
        HearingHint.tooClose,
      );
    });
  });

  group('app sound', () {
    test('positive: the app sound dominates', () {
      expect(
        pick(recent: mix(6, 3, HearingReason.appPlayback)),
        HearingHint.appSound,
      );
    });
    test('negative: under half', () {
      expect(
        pick(recent: mix(8, 3, HearingReason.appPlayback)),
        isNot(HearingHint.appSound),
      );
    });
    test('priority: app sound beats a noisy room', () {
      expect(
        pick(
          room: HearingRoom.noisy,
          recent: mix(
            8,
            4,
            HearingReason.appPlayback,
            other: HearingReason.unclear,
          ),
        ),
        HearingHint.appSound,
      );
    });
  });

  group('noisy room', () {
    test('positive: unclear dominates and the room is noisy', () {
      expect(
        pick(room: HearingRoom.noisy, recent: mix(8, 4, HearingReason.unclear)),
        HearingHint.noisyRoom,
      );
    });
    test('negative: a quiet room', () {
      expect(
        pick(room: HearingRoom.quiet, recent: mix(8, 6, HearingReason.unclear)),
        isNot(HearingHint.noisyRoom),
      );
    });
    test('no room floor yet (count-in not finished): never the room hint', () {
      expect(
        pick(
          room: HearingRoom.unknown,
          recent: mix(8, 8, HearingReason.unclear),
        ),
        isNot(HearingHint.noisyRoom),
      );
    });
    test('negative: noisy room but unclear is not dominant', () {
      expect(
        pick(
          room: HearingRoom.noisy,
          recent: mix(
            8,
            3,
            HearingReason.unclear,
            other: HearingReason.noAttack,
          ),
        ),
        isNot(HearingHint.noisyRoom),
      );
    });
    test('priority: a noisy room beats short notes', () {
      expect(
        pick(
          room: HearingRoom.noisy,
          recent: mix(6, 6, HearingReason.unclear, short: true),
        ),
        HearingHint.noisyRoom,
      );
    });
  });

  group('short or closely spaced notes', () {
    test('positive: most unheard notes are short', () {
      expect(
        pick(recent: mix(8, 4, HearingReason.unclear, short: true)),
        HearingHint.shortNotes,
      );
    });
    test('negative: under half are short', () {
      expect(
        pick(recent: mix(8, 3, HearingReason.unclear, short: true)),
        isNot(HearingHint.shortNotes),
      );
    });
    test('priority: short notes beat "too far" in a quiet room', () {
      expect(
        pick(
          room: HearingRoom.quiet,
          recent: mix(6, 6, HearingReason.noAttack, short: true),
        ),
        HearingHint.shortNotes,
      );
    });
  });

  group('too far / weak attacks', () {
    test('positive: noAttack or tooQuiet dominates in a quiet room', () {
      expect(
        pick(
          room: HearingRoom.quiet,
          recent: mix(6, 6, HearingReason.noAttack),
        ),
        HearingHint.tooFar,
      );
      expect(
        pick(
          room: HearingRoom.quiet,
          recent: mix(6, 4, HearingReason.tooQuiet),
        ),
        HearingHint.tooFar,
      );
    });
    test('negative: unclear dominates, not weak attacks', () {
      expect(
        pick(
          room: HearingRoom.quiet,
          recent: mix(
            8,
            6,
            HearingReason.unclear,
            other: HearingReason.unclear,
          ),
        ),
        isNot(HearingHint.tooFar),
      );
    });
    test('no room floor yet: never "too far"', () {
      expect(
        pick(
          room: HearingRoom.unknown,
          recent: mix(6, 6, HearingReason.noAttack),
        ),
        isNot(HearingHint.tooFar),
      );
    });
    test('a noisy room is not "too far"', () {
      expect(
        pick(
          room: HearingRoom.noisy,
          recent: mix(6, 6, HearingReason.noAttack),
        ),
        isNot(HearingHint.tooFar),
      );
    });
  });

  group('general and actions', () {
    test('nothing specific -> general', () {
      expect(
        pick(recent: mix(3, 3, HearingReason.unclear)),
        HearingHint.general,
      );
      expect(pick(), HearingHint.general);
    });
    test('only the permission hint has an action (no dead button)', () {
      for (final h in HearingHint.values) {
        expect(
          hearingHintAction(h),
          h == HearingHint.permission
              ? HearingHintAction.openSettings
              : HearingHintAction.none,
          reason: '$h',
        );
      }
    });
    test('every hint has its own text', () {
      final texts = {
        for (final h in HearingHint.values) HearingHintCopy.forHint(h),
      };
      expect(texts, hasLength(HearingHint.values.length));
    });
  });
}
