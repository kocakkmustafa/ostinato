// O2-116 S14 with O2-096: the card during a run and the result after it give
// the same reason. "No sound" is said only when nothing arrived in the line;
// faint noise without a note is "no note heard", never "no sound".
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/audio/audio_input_controller.dart';
import 'package:ostinato/app/practice/loop/hearing_hint.dart';
import 'package:ostinato/app/practice/loop/heard_cause.dart';
import 'package:ostinato/app/practice/loop/practice_loop_hints.dart';
import 'package:ostinato/app/practice/loop/practice_marks.dart';
import 'package:ostinato/app/practice/loop/practice_session_controller.dart';

import 'practice_session_test.dart' show Rig, performance, rate;

/// The line lasts from second 5 to second 13.
const _seconds = 15, _changeAt = 9;

/// Noise whose loudest sample is [amplitude] at each second.
Float64List _noise(double Function(double second) amplitude) {
  final rng = math.Random(7);
  return Float64List.fromList([
    for (var i = 0; i < _seconds * rate; i++)
      (rng.nextDouble() * 2 - 1) * amplitude(i / rate),
  ]);
}

typedef _Told = ({List<HearingHint> card, HeardCause? result});

/// Plays [audio]; every hint the open card shows, in order, and the result.
Future<_Told> _told(
  Float64List audio, {
  String line = 'E2 F2 G2 F2 | E2 F2 G2 F2',
  int bpm = 60,
}) async {
  final rig = Rig(line, bpm: bpm, target: bpm);
  final c = rig.controller;
  final card = <HearingHint>[];
  c.addListener(() {
    if (!c.running || !c.setupCardDue) return;
    final hint = practiceSetupCardHint(c, shown: card.lastOrNull);
    if (card.lastOrNull != hint) card.add(hint);
  });
  await rig.play(audio);
  expect(c.phase, PracticePhase.finished, reason: '${c.failure}');
  final s = c.summary!;
  expect(s.outcomes.map((o) => o.reason).toSet(), {
    HearingReason.noAttack,
  }, reason: 'no note began in any of these runs');
  await rig.close();
  return (card: card, result: HeardCause.of(s));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(resetAudioCaptureCoordinatorForTest);

  test('true silence: both say that no sound arrived', () async {
    final told = await _told(Float64List(_seconds * rate));
    expect(told.card, [HearingHint.micSilent]);
    expect(told.result, HeardCause.silent);
  });

  test('constant faint noise: both say that no note was heard', () async {
    for (final audio in [
      _noise((_) => .0001), // about -85 dBFS
      performance(_seconds, {}), // the room of the other tests
    ]) {
      final told = await _told(audio);
      expect(told.card, [HearingHint.tooFar]);
      expect(told.result, HeardCause.noNote);
    }
  });

  test('sound well above the room, but no note: the same', () async {
    // It swells slowly from the count-in on, so nothing begins.
    final told = await _told(_noise((s) => .0005 * math.pow(1.25, s)));
    expect(told.card, [HearingHint.tooFar]);
    expect(told.result, HeardCause.noNote);
  });

  test('silence, then faint noise: the card takes "no sound" back', () async {
    final told = await _told(_noise((s) => s < _changeAt ? 0 : .0001));
    expect(told.card, [HearingHint.micSilent, HearingHint.tooFar]);
    expect(told.result, HeardCause.noNote);
  });

  test('the same with fast notes: they are not blamed for it', () async {
    final told = await _told(
      _noise((s) => s < 5 ? 0 : .0001),
      line: '4/4: ${List.filled(16, 's').join(' ')} | s s s s q h',
      bpm: 110,
    );
    expect(told.card, [HearingHint.micSilent, HearingHint.tooFar]);
    expect(told.result, HeardCause.noNote);
  });

  test('faint noise, then silence: "no sound" is never said', () async {
    final told = await _told(_noise((s) => s < _changeAt ? .0001 : 0));
    expect(told.card, [HearingHint.tooFar]);
    expect(told.result, HeardCause.noNote);
  });

  test('sound only before the line: both send to the setup', () async {
    // Nothing arrived in the line, but the microphone did deliver before it:
    // the result says neither "no sound at all" nor "sound reached".
    final told = await _told(_noise((s) => s < 3 ? .002 : 0));
    expect(told.card, [HearingHint.micSilent]);
    expect(told.result, HeardCause.tooFew);
    expect(hearingHintAction(told.card.single), HearingHintAction.openSetup);
    expect(told.result!.step.name, 'checkSetup');
  });
}
