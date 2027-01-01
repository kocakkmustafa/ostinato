// A note whose class the reader is not proven for gets no judgement: the screen
// says it was not measured and the person marks it. A mark is their own word and
// is never shown or kept as a measurement.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/practice/loop/practice_score.dart';
import 'package:ostinato/app/voice/voice_copy.dart';
import 'package:ostinato/app/voice/voice_judge.dart';
import 'package:ostinato/app/voice/voice_parts.dart';
import 'package:ostinato/app/voice/voice_parts_copy.dart';
import 'package:ostinato/app/voice/voice_parts_screen.dart';
import 'package:ostinato/app/voice/voice_state.dart';
import 'package:ostinato/app/voice/voice_tone.dart';

import 'support/voice_screen_rig.dart';

/// One note of [beats] at 60 a minute, sung [sung] (null: silence).
VoiceNote _one(int note, double beats, {double? sung}) {
  final score = PracticeScore.parse('1:q');
  final event = score.events.single;
  final line = PracticeScore.parse(
    beats == 1
        ? '1:q'
        : beats == .5
        ? '1:e 1:e'
        : beats == .25
        ? '1:s 1:s 1:s 1:s'
        : '1:h',
  );
  expect(event.durationBeats, 1);
  expect(line.events.first.durationBeats, beats);
  return judgeVoice(
    score: line,
    notes: [for (final _ in line.events) note],
    sung: {0},
    curve: [
      for (var i = 0; i < 300; i++) (at: i / 100, midi: sung ?? note * 1.0),
    ],
    bpm: 60,
    level: 1,
    maxLate: 0,
  ).notes.first;
}

Future<void> _settle() => Future<void>.delayed(Duration.zero);

/// Sings every line of the task as written.
Future<void> _sing(VoiceScreenRig r, {bool silent = false}) async {
  final s = r.session;
  await s.load();
  await s.open();
  for (var i = 0; i < s.task.items.length; i++) {
    final tones = s.sample;
    s.beginRun();
    final wait = s.countIn;
    await s.tracker.start(countIn: wait, length: s.length);
    await _settle();
    final pcm = [
      ...List.filled((wait * 44100).round(), 0.0),
      if (!silent) ...renderVoiceTones(tones, sampleRate: 44100),
      ...List.filled((((s.length ?? 0) + 1) * 44100).round(), 0.0),
    ];
    for (var at = 0; at + 4410 <= pcm.length; at += 4410) {
      if (!s.tracker.isActive) break;
      r.source.pushChunk(pcm.sublist(at, at + 4410));
      await _settle();
    }
    await _settle();
  }
}

VoiceScreenRig _part(String lesson, String key) => VoiceScreenRig(
  lesson,
  task: VoiceTestPart.of(lesson)
      .firstWhere((p) => p.key == key)
      .task(voiceLesson(lesson), voiceReady, random: math.Random(1)),
);

void main() {
  group('the classes', () {
    test('low notes are measured, long and short', () {
      expect(voiceProven(45, 2), isTrue);
      expect(voiceProven(51.9, .5), isTrue);
      expect(voiceProven(45, .25), isTrue);
      expect(_one(45, 2).result, VoiceNoteResult.matched);
      expect(_one(45, .5).result, VoiceNoteResult.matched);
    });

    test('a middle note is measured only while it is short', () {
      expect(voiceProven(52, .49), isTrue);
      expect(voiceProven(52, .5), isFalse);
      expect(voiceProven(63.9, .25), isTrue);
      expect(_one(55, 1).result, VoiceNoteResult.notMeasured);
      expect(_one(55, 2).result, VoiceNoteResult.notMeasured);
      // Half a second exactly is long.
      expect(_one(55, .5).result, VoiceNoteResult.notMeasured);
    });

    test('no high note is measured', () {
      expect(voiceProven(64, .3), isFalse);
      expect(voiceProven(70, 2), isFalse);
      expect(_one(67, 2).result, VoiceNoteResult.notMeasured);
      expect(_one(67, .5).result, VoiceNoteResult.notMeasured);
    });

    test('no note under a quarter of a second is measured', () {
      expect(voiceProven(45, .2), isFalse);
      expect(_one(45, .25).result, VoiceNoteResult.matched);
    });

    test('a low note sung in a higher octave is not measured', () {
      final n = _one(45, 2, sung: 57);
      expect(n.result, VoiceNoteResult.notMeasured);
      expect(n.cents, isNull);
    });

    test('an unmeasured note is never a wrong one and counts nowhere', () {
      final n = _one(55, 2, sung: 56);
      expect(n.result, VoiceNoteResult.notMeasured);
      expect(n.cents, isNull);
      final r = VoiceResult([n], level: 1);
      expect((r.judged, r.sung, r.passed), (0, 0, false));
    });

    test('the start of a rhythm note is not measured', () {
      final r = judgeVoiceRhythm(
        score: PracticeScore.parse('q q ee q'),
        level: 1,
      );
      expect(r.notMeasured, r.notes.length);
      expect(r.matched + r.different + r.notHeard, 0);
    });
  });

  group('the marks', () {
    test('count towards a goal only as the person\'s word', () {
      const n = VoiceNote(VoiceNoteResult.notMeasured);
      const r = VoiceResult([n, n, n, n], level: 1);
      expect(r.passedWith(2), isFalse);
      expect(r.passedWith(3), isTrue);
      expect(r.matched, 0);
      expect(r.passed, isFalse);
    });

    test(
      'pass a part, which is kept as own word; unmarking takes it back',
      () async {
        final r = _part('voc-s1-test', 'scale');
        addTearDown(r.session.dispose);
        await _sing(r);
        final s = r.session;
        await s.answer(VoiceFeeling.easy);
        expect(s.total!.notMeasured, greaterThan(0));
        expect(s.partPassed, isFalse);
        expect(r.kept.parts, isEmpty);
        s.markAll(true);
        await s.marksKept;
        expect(s.partPassed, isTrue);
        expect(r.kept.partsOf('voc-s1-test'), {'scale', 'scale$kVoiceOwnWord'});
        // Nothing was turned into a measurement.
        expect(s.total!.matched, 0);
        s.markAll(false);
        await s.marksKept;
        expect(s.partPassed, isFalse);
        expect(r.kept.partsOf('voc-s1-test'), isEmpty);
      },
      timeout: const Timeout(Duration(minutes: 4)),
    );

    test(
      'a part passed on what was measured is not kept as own word',
      () async {
        final state = voiceReady.copyWith(speakingPitch: 45, low: 40, high: 57);
        final r = VoiceScreenRig(
          'voc-s1-test',
          state: state,
          task: VoiceTestPart.of('voc-s1-test')
              .firstWhere((p) => p.key == 'matching')
              .task(voiceLesson('voc-s1-test'), state, random: math.Random(1)),
        );
        addTearDown(r.session.dispose);
        await _sing(r);
        final s = r.session;
        await s.answer(VoiceFeeling.easy);
        expect(s.total!.notMeasured, greaterThan(0));
        expect(s.marked, isEmpty);
        expect(s.partPassed, isTrue);
        expect(s.keptOnMarks, isFalse);
        expect(r.kept.partsOf('voc-s1-test'), {'matching'});
      },
      timeout: const Timeout(Duration(minutes: 4)),
    );

    test('are not offered when no voice was heard at all', () async {
      final r = _part('voc-s1-test', 'scale');
      addTearDown(r.session.dispose);
      await _sing(r, silent: true);
      final s = r.session;
      await s.answer(VoiceFeeling.easy);
      expect(s.total!.notMeasured, 0);
      expect(s.total!.notHeard, s.total!.notes.length);
      s.markAll(true);
      await s.marksKept;
      expect(s.partPassed, isFalse);
      expect(r.kept.parts, isEmpty);
    }, timeout: const Timeout(Duration(minutes: 4)));

    test('are gone when the answer is taken back', () async {
      final r = _part('voc-s1-test', 'scale');
      addTearDown(r.session.dispose);
      await _sing(r);
      final s = r.session;
      await s.answer(VoiceFeeling.easy);
      s.markAll(true);
      await s.marksKept;
      await s.undo();
      expect(s.marked, isEmpty);
      expect(r.kept.parts, isEmpty);
      await s.answer(VoiceFeeling.easy);
      expect(s.partPassed, isFalse);
    }, timeout: const Timeout(Duration(minutes: 4)));
  });

  testWidgets('the screen says it was not measured and takes the marks', (
    t,
  ) async {
    final rig = VoiceScreenRig('voc-s1-m02-03');
    await t.pumpWidget(MaterialApp(home: rig.screen));
    await t.pump();
    // Below the edge of the test window: the page scrolls.
    await t.ensureVisible(find.byKey(const Key('voice-start')));
    await t.pump();
    await t.tap(find.byKey(const Key('voice-start')));
    await t.pump();
    await t.pump();
    final s = rig.session;
    for (var item = 0; item < s.task.items.length; item++) {
      if (item > 0) {
        await t.ensureVisible(find.byKey(const Key('voice-start')));
        await t.tap(find.byKey(const Key('voice-start')));
        await t.pump();
        await t.pump();
      }
      final pcm = [
        ...List.filled((s.countIn * 44100).round(), 0.0),
        ...renderVoiceTones(s.sample, sampleRate: 44100),
        ...List.filled(5 * 44100, 0.0),
      ];
      for (var i = 0; i + 4410 <= pcm.length; i += 4410) {
        rig.source.pushChunk(pcm.sublist(i, i + 4410));
        await t.pump();
      }
      await t.pump();
    }
    await t.ensureVisible(find.byKey(const Key('voice-felt-easy')));
    await t.tap(find.byKey(const Key('voice-felt-easy')));
    await t.pump();
    await t.pump();
    expect(s.total!.notMeasured, 6);
    expect(find.byKey(const Key('voice-not-measured')), findsOneWidget);
    expect(find.textContaining('Not measured: 6.'), findsOneWidget);
    // No count of matches, no verdict.
    expect(find.byKey(const Key('voice-result')), findsNothing);
    expect(find.text(VoiceCopy.passed.$1), findsNothing);
    expect(find.text(VoiceCopy.again.$1), findsNothing);
    expect(find.text(VoiceCopy.notEnough.$1), findsNothing);
    expect(find.textContaining('Marked by you: 0 of 6'), findsOneWidget);
    await t.ensureVisible(find.byKey(const Key('voice-mark-0')));
    await t.tap(find.byKey(const Key('voice-mark-0')));
    await t.pump();
    expect(find.textContaining('Marked by you: 1 of 6'), findsOneWidget);
    await t.ensureVisible(find.byKey(const Key('voice-mark-all')));
    await t.tap(find.byKey(const Key('voice-mark-all')));
    await t.pump();
    expect(find.textContaining('Marked by you: 6 of 6'), findsOneWidget);
    expect(find.text(VoicePartsCopy.markToKeep.$1), findsNothing);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('a part kept on marks is not listed as passed', (t) async {
    var kept = voiceReady
        .partKept('voc-s1-test', 'scale', ownWord: true)
        .partKept('voc-s1-test', 'holding');
    await t.pumpWidget(
      MaterialApp(
        home: VoicePartsScreen(
          lesson: voiceLesson('voc-s1-test'),
          stopSignalsPassed: true,
          update: (change) async => kept = change(kept),
          loadPiece: (id) async => voiceLesson(id),
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.scrollUntilVisible(
      find.byKey(const Key('voice-part-scale-kept')),
      200,
    );
    expect(
      t.widget<Text>(find.byKey(const Key('voice-part-scale-kept'))).data,
      VoicePartsCopy.statusOwnWord.$1,
    );
    await t.scrollUntilVisible(
      find.byKey(const Key('voice-part-holding-kept')),
      -200,
    );
    expect(
      t.widget<Text>(find.byKey(const Key('voice-part-holding-kept'))).data,
      VoicePartsCopy.statusKept.$1,
    );
  });
}
