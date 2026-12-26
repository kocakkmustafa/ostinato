// OST-078: the "could not hear" recovery hint. Pure selection: every hint has
// a positive and a negative example, the priorities are pinned, and the
// shortness of a note is worked out by hand. No thresholds here are accuracy
// claims; they are UX triggers (see hearing_hint.dart).
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_message_ids.dart';
import 'package:ostinato/app/app_translation_catalog.dart';
import 'package:ostinato/app/practice/loop/heard_cause.dart';
import 'package:ostinato/app/practice/loop/hearing_hint.dart';
import 'package:ostinato/app/practice/loop/hearing_hint_copy.dart';
import 'package:ostinato/app/practice/loop/practice_judge.dart';
import 'package:ostinato/app/practice/loop/practice_marks.dart';
import 'package:ostinato/app/practice/loop/practice_score.dart';
import 'package:ostinato/app/practice/setup/audio_environment.dart';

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
  double? inLine,
  bool headset = false,
  List<SetupWarning> warnings = const [],
}) => selectHearingHint(
  HearingHintInput(
    permissionDenied: permissionDenied,
    recent: recent,
    room: room,
    floorDb: floor,
    peakLevelDb: peak,
    loudestInLineDb: inLine,
    headsetInput: headset,
    setupWarnings: warnings,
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
          inLine: -160,
          recent: mix(4, 4, HearingReason.tooLoud),
        ),
        HearingHint.headsetMic,
      );
    });
  });

  group('microphone mode (OST-151)', () {
    const iso = [SetupWarning.voiceIsolation];
    const bt = [SetupWarning.bluetoothMic];

    test('positive: Voice Isolation and weak or unclear notes dominate', () {
      for (final r in [
        HearingReason.noAttack,
        HearingReason.tooQuiet,
        HearingReason.unclear,
      ]) {
        expect(
          pick(warnings: iso, recent: mix(3, 3, r)),
          HearingHint.micMode,
          reason: '$r',
        );
      }
    });
    test('a Bluetooth microphone warning does NOT trigger it (iOS Control '
        'Center is not the fix on Android): it goes to the headset hint', () {
      final notes = mix(4, 3, HearingReason.noAttack);
      expect(pick(warnings: bt, recent: notes), HearingHint.general);
      expect(
        pick(warnings: bt, headset: true, recent: notes),
        HearingHint.headsetMic,
      );
    });
    test('Voice Isolation together with a Bluetooth warning: still it', () {
      expect(
        pick(
          warnings: const [
            SetupWarning.voiceIsolation,
            SetupWarning.bluetoothMic,
          ],
          headset: true,
          recent: mix(3, 3, HearingReason.noAttack),
        ),
        HearingHint.micMode,
      );
    });
    test('no warning: the old behaviour is unchanged', () {
      expect(
        pick(recent: mix(3, 3, HearingReason.unclear)),
        HearingHint.general,
      );
      expect(
        pick(headset: true, recent: mix(3, 3, HearingReason.noAttack)),
        HearingHint.headsetMic,
      );
      expect(
        pick(inLine: -160, recent: mix(3, 3, HearingReason.noAttack)),
        HearingHint.micSilent,
      );
    });
    test('other warnings (wide spectrum, wired headset) do not trigger it', () {
      expect(
        pick(
          warnings: const [SetupWarning.wideSpectrum, SetupWarning.headsetMic],
          recent: mix(3, 3, HearingReason.noAttack),
        ),
        isNot(HearingHint.micMode),
      );
    });
    test('too few unheard notes: general, or headset as before', () {
      expect(
        pick(warnings: iso, recent: mix(1, 1, HearingReason.noAttack)),
        HearingHint.general,
      );
      expect(
        pick(
          warnings: iso,
          headset: true,
          recent: mix(1, 1, HearingReason.noAttack),
        ),
        HearingHint.headsetMic,
      );
    });
    test('clipping or app sound dominating keeps its own hint', () {
      expect(
        pick(warnings: iso, recent: mix(4, 4, HearingReason.tooLoud)),
        HearingHint.tooClose,
      );
      expect(
        pick(warnings: iso, recent: mix(4, 4, HearingReason.appPlayback)),
        HearingHint.appSound,
      );
    });
    test('priority: permission beats it; it beats headset and silent mic', () {
      final notes = mix(3, 3, HearingReason.noAttack);
      expect(
        pick(permissionDenied: true, warnings: iso, recent: notes),
        HearingHint.permission,
      );
      expect(
        pick(warnings: iso, headset: true, recent: notes),
        HearingHint.micMode,
      );
      expect(
        pick(warnings: iso, inLine: -160, recent: notes),
        HearingHint.micMode,
      );
    });
    test('a wired headset input still gets the headset hint', () {
      expect(
        pick(
          warnings: const [SetupWarning.headsetMic],
          headset: true,
          recent: mix(3, 3, HearingReason.noAttack),
        ),
        HearingHint.headsetMic,
      );
    });
    test('no action: Control Center cannot be opened from the app', () {
      expect(hearingHintAction(HearingHint.micMode), HearingHintAction.none);
    });
    test(
      'the text names Voice Isolation and Control Center, not Bluetooth',
      () {
        final (en, tr) = HearingHintCopy.forHint(HearingHint.micMode);
        expect(en, contains('Voice Isolation'));
        expect(en, contains('Control Center'));
        expect(en, isNot(contains('Bluetooth')));
        expect(tr, contains('Ses İzolasyonu'));
        expect(tr, contains('Denetim Merkezi'));
        expect(tr, isNot(contains('Bluetooth')));
      },
    );
  });

  group('silent microphone', () {
    HearingHint at(double? inLine, {double floor = -160, double? peak}) => pick(
      floor: floor,
      peak: peak ?? inLine,
      inLine: inLine,
      recent: mix(3, 3, HearingReason.noAttack),
    );
    test('only below the level of the result (HeardCause.silenceDb)', () {
      expect(at(-160), HearingHint.micSilent);
      expect(at(HeardCause.silenceDb - .1), HearingHint.micSilent);
      expect(at(HeardCause.silenceDb), isNot(HearingHint.micSilent));
      expect(at(-30), isNot(HearingHint.micSilent));
    });
    test('faint noise that never leaves the room floor is a sound', () {
      expect(at(-85, floor: -86), isNot(HearingHint.micSilent));
      expect(at(-58, floor: -60), isNot(HearingHint.micSilent));
    });
    test('a line nobody measured yet (count-in) is not silent', () {
      expect(at(null, floor: -60, peak: -58), isNot(HearingHint.micSilent));
    });
    test('priority: silent beats a noisy room', () {
      expect(
        pick(
          inLine: -160,
          room: HearingRoom.noisy,
          recent: mix(5, 5, HearingReason.unclear),
        ),
        HearingHint.micSilent,
      );
    });
    test('only the room was heard: no app sound and no short notes', () {
      HearingHint room(double peak, HearingReason r, {bool short = false}) =>
          pick(
            floor: -60,
            peak: peak,
            inLine: peak,
            room: HearingRoom.quiet,
            recent: mix(4, 4, r, short: short),
          );
      const over = -60 + kHintMicDeafMarginDb;
      for (final (peak, app, short) in [
        (over - .1, HearingHint.general, HearingHint.tooFar),
        (over, HearingHint.appSound, HearingHint.shortNotes),
      ]) {
        expect(room(peak, HearingReason.appPlayback), app);
        expect(room(peak, HearingReason.noAttack, short: true), short);
      }
      // A silent count-in measured no room: faint noise after it is no note.
      expect(
        pick(
          floor: -160,
          peak: -85,
          inLine: -85,
          room: HearingRoom.quiet,
          recent: mix(4, 4, HearingReason.noAttack, short: true),
        ),
        HearingHint.tooFar,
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
    test('too few notes to call anything dominant -> general', () {
      // One note names no cause; two are what the card opens after
      // (O2-116 S14), so they must be able to name one.
      expect(kHintMinNotes, HearingMonitor.unclearForAnotherWay);
      for (final r in [
        HearingReason.tooLoud,
        HearingReason.appPlayback,
        HearingReason.noAttack,
        HearingReason.unclear,
      ]) {
        expect(
          pick(room: HearingRoom.noisy, recent: [o(r)]),
          HearingHint.general,
          reason: '$r',
        );
      }
      expect(
        pick(recent: [o(HearingReason.noAttack, short: true)]),
        HearingHint.general,
      );
      // Two are enough.
      expect(
        pick(recent: [for (var i = 0; i < 2; i++) o(HearingReason.tooLoud)]),
        HearingHint.tooClose,
      );
    });
    test('only three hints have an action (no dead button): Settings for '
        'permission, the setup for the silent microphone and noisy room', () {
      for (final h in HearingHint.values) {
        expect(hearingHintAction(h), switch (h) {
          HearingHint.permission => HearingHintAction.openSettings,
          HearingHint.micSilent ||
          HearingHint.noisyRoom => HearingHintAction.openSetup,
          _ => HearingHintAction.none,
        }, reason: '$h');
      }
    });
    test('every hint has its own text', () {
      final texts = {
        for (final h in HearingHint.values) HearingHintCopy.forHint(h),
      };
      expect(texts, hasLength(HearingHint.values.length));
    });
  });

  group('texts: 14 languages, no number, no verdict, no promise', () {
    // Same words the result layer is scanned for (ux_05e), plus numbers and
    // percent signs of every script: hint text never states a figure.
    final promise = RegExp(
      [
        r'\b(yet|soon|coming|wrong)\b',
        'henüz',
        'yakında',
        'yanlış',
        'ainda',
        'ancora',
        'noch',
        'aún',
        'まだ',
        '아직',
        'jeszcze',
        'belum',
        'अभी',
        '还没有',
        'بعد',
        "pour l'instant",
      ].join('|'),
      caseSensitive: false,
    );
    final figure = RegExp(r'\p{Nd}|%|٪|％', unicode: true);

    Map<String, dynamic> catalog(String tag) =>
        (jsonDecode(File('assets/l10n/$tag.json').readAsStringSync())
                as Map<String, dynamic>)['messages']
            as Map<String, dynamic>;

    test('every pair has an id and a text in all 14 catalogs', () {
      expect(supportedLanguageTags, hasLength(14));
      for (final tag in supportedLanguageTags) {
        final messages = catalog(tag);
        for (final pair in HearingHintCopy.all) {
          final id = appMessageIds[pair];
          expect(id, isNotNull, reason: pair.$1);
          expect(messages[id], isA<String>(), reason: '$tag ${pair.$1}');
          expect((messages[id] as String).trim(), isNotEmpty, reason: tag);
        }
      }
    });

    test('other languages do not fall back to the English source', () {
      for (final tag in supportedLanguageTags) {
        if (tag == 'en' || tag == 'tr') continue;
        final messages = catalog(tag);
        for (final pair in HearingHintCopy.all) {
          expect(messages[appMessageIds[pair]], isNot(pair.$1), reason: tag);
        }
      }
    });

    test('no number, percent, "wrong" or promise word in any language', () {
      for (final tag in supportedLanguageTags) {
        final messages = catalog(tag);
        for (final pair in HearingHintCopy.all) {
          final text = messages[appMessageIds[pair]] as String;
          expect(figure.hasMatch(text), isFalse, reason: '$tag: $text');
          expect(promise.hasMatch(text), isFalse, reason: '$tag: $text');
        }
      }
    });

    test('no source text names a distance or a figure either', () {
      for (final (en, tr) in HearingHintCopy.all) {
        expect(figure.hasMatch(en), isFalse, reason: en);
        expect(figure.hasMatch(tr), isFalse, reason: tr);
        expect(
          RegExp(r'\bcm\b|\bmeters?\b', caseSensitive: false).hasMatch(en),
          isFalse,
          reason: en,
        );
      }
    });

    test('no hint names an instrument (the card shows in every course)', () {
      // guitar in every catalog language; "기타" is Korean for guitar.
      final instrument = RegExp(
        'guitar|gitar|violão|chitarra|ギター|غيتار|기타|吉他|गिटार',
        caseSensitive: false,
      );
      for (final tag in supportedLanguageTags) {
        final messages = catalog(tag);
        for (final pair in HearingHintCopy.all) {
          final text = messages[appMessageIds[pair]] as String;
          expect(instrument.hasMatch(text), isFalse, reason: '$tag: $text');
        }
      }
    });

    test('O2-116 S14: a hint is one reason and one action, in 14 languages '
        '(" · " only between the two)', () {
      for (final tag in supportedLanguageTags) {
        final messages = catalog(tag);
        for (final pair in HearingHintCopy.all) {
          final text = messages[appMessageIds[pair]] as String;
          // The headset hint has its reason before the dot, the action after;
          // every other hint has them around a colon.
          expect(
            ' · '.allMatches(text).length,
            pair == HearingHintCopy.headsetMic ? 1 : 0,
            reason: '$tag: $text',
          );
        }
      }
    });
  });
}
