// O2-164: a lesson that tells the person to compare with a reference has a
// sound the app really plays. Read from all lessons, so a new text cannot
// promise one that is not there.
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/audio/practice_audio_lease.dart';
import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/design/ostinato_theme.dart';
import 'package:ostinato/app/drill/drill_sound.dart';
import 'package:ostinato/app/midi/midi_keyboard_host.dart';
import 'package:ostinato/app/piano/lesson_sounds.dart';
import 'package:ostinato/app/piano/piano_task.dart';
import 'package:ostinato/app/piano/piano_copy.dart';
import 'package:ostinato/app/piano/piano_tuning_screen.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/practice/loop/reference_copy.dart';
import 'package:ostinato/app/practice/loop/reference_listen.dart';
import 'package:ostinato/app/practice/loop/sound_listen_bar.dart';
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';
import 'package:ostinato/app/practice/loop/v1_lesson_reader_screen.dart';
import 'package:ostinato/app/practice/loop/v1_practice_catalog.dart';
import 'package:ostinato/app/tuner/tuner_check_memory.dart';
import 'package:ostinato/app/voice/voice_task.dart';

import 'support/fake_practice_audio_port.dart';

V1Lesson _lesson(String id) => V1Lesson.decode(
  File('content/v1/${id.substring(0, 3)}/$id.json').readAsBytesSync(),
);

List<String> _texts(V1Lesson l) => [
  for (final t in l.explanation) t.en,
  l.practice.task.en,
  for (final t in l.selfCheck) t.en,
  for (final t in l.commonErrors) t.fix.en,
  l.adaptation.en,
  ?l.practice.pass.text?.en,
];

/// The pages that play: the practice loop, the voice, piano and reading pages,
/// the reference bar of a written guitar line, and the row of single notes.
bool _plays(V1Lesson l) {
  final p = l.practice;
  return V1PracticeCatalog.isPracticable(l) ||
      (l.course == 'voc' && _sings(l)) ||
      (l.course == 'pno' && PianoTask.of(l) != null) ||
      p.line != null ||
      l.id == kPianoTuningLesson ||
      lessonNoteRow(l) != null ||
      (l.course == 'gtr' &&
          l.referenceAudio.kinds.isNotEmpty &&
          p.sequence != null &&
          !V1PracticeCatalog.technique.hasMatch(p.sequence!) &&
          (V1PracticeCatalog.scoreOf(l)?.hasPitches ?? false));
}

/// The voice page plays a line, or the notes of a task without one.
bool _sings(V1Lesson l) {
  final task = VoiceTask.of(l);
  return task != null && (task.compares || task.span != null);
}

/// They speak of the reference of other lessons, not of one on their page.
const _elsewhere = {
  // "your ear can hear whether your note matches the reference"
  'voc-s1-m02-05',
  // How to learn a song: the pieces that follow play their own line.
  'voc-s4-m19-01',
};

final class _NoChecks implements V1LessonChecks {
  @override
  Future<Map<String, V1LessonCheck>> load() async => const {};
  @override
  Future<V1LessonCheck> record(
    String lessonId,
    V1CheckEvidence evidence, {
    DateTime? at,
  }) => throw UnimplementedError();
}

final class _Port implements ReferencePlaybackPort {
  final _lease = PracticeAudioLease(port: FakePracticeAudioPort());
  final staged = <Float32List>[];
  final released = <PracticeAudioTicket>[];

  /// Holds the letting go of the sound until the test says so.
  Completer<void>? hold;

  @override
  Future<String?> stage(Float32List samples, int sampleRate) async {
    staged.add(samples);
    return 'row';
  }

  @override
  Future<PracticeAudioTicket?> open(String assetId) async {
    final got = await _lease.acquire(
      PracticeAudioSide.output,
      context: _lease.captureContext(),
      assetId: assetId,
    );
    return got.ticket;
  }

  @override
  Future<void> release(PracticeAudioTicket ticket) async {
    await hold?.future;
    await _lease.release(ticket);
    released.add(ticket);
  }
}

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 12; i++) {
    await t.pump(const Duration(milliseconds: 1));
  }
}

Future<void> _read(
  WidgetTester t,
  String id, {
  ReferencePlaybackPort? port,
  Future<TunerCheck?> Function(BuildContext)? tuner,
}) async {
  t.view.physicalSize = const Size(420, 6000);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final lesson = V1CourseCatalog([
    _lesson(id),
  ], course: id.substring(0, 3)).lessons.single;
  await t.pumpWidget(
    MidiKeyboardHost(
      available: false,
      child: MaterialApp(
        theme: ostinatoTheme(),
        home: V1LessonReaderScreen(
          lesson: lesson,
          checks: _NoChecks(),
          port: port == null ? null : (_) => port,
          tuner: tuner,
        ),
      ),
    ),
  );
  await _settle(t);
}

void main() {
  test('a lesson that names a reference plays one', () {
    final named = <String>{}, silent = <String>{};
    for (final course in ['gtr', 'ear', 'pno', 'voc']) {
      for (final f in Directory('content/v1/$course').listSync()) {
        if (f is! File || !f.path.endsWith('.json')) continue;
        final l = V1Lesson.decode(f.readAsBytesSync());
        if (!_texts(l).any(RegExp(r'\breference').hasMatch)) continue;
        named.add(l.id);
        if (!_plays(l)) silent.add(l.id);
      }
    }
    expect(named.length, greaterThan(200));
    expect(silent, _elsewhere);
  });

  test(
    'a piano lesson promises no score and no hand the app does not show',
    () {
      final onScreen = RegExp(r'\b(score|fingering)\b[^.]*\bon[- ]screen');
      final asks = RegExp(
        r'both hands|\b(add|play|with) the left[- ]hand',
        caseSensitive: false,
      );
      final printed = RegExp('[Ii]f you have the printed music|If I played');
      final score = <String>[], hand = <String>[];
      var oneHand = 0;
      for (final f in Directory('content/v1/pno').listSync()) {
        if (f is! File || !f.path.endsWith('.json')) continue;
        final l = V1Lesson.decode(f.readAsBytesSync());
        final texts = [l.goal.en, ..._texts(l)];
        score.addAll(texts.where(onScreen.hasMatch));
        // A second run with a hand that is not on the page: the task names its
        // notes, or each sentence that asks for it asks for printed music.
        final hands = l.practice.hands;
        final second = l.practice.task.en.split('Run 2, not measured:');
        if (hands == null || second.length != 2) continue;
        if (hands.left != null && hands.right != null) continue;
        oneHand++;
        if (RegExp(r'\b[A-G][2-4]\b').hasMatch(second.last)) continue;
        hand.addAll(
          texts
              .expand((x) => x.split(RegExp(r'(?<=[.;]) ')))
              .where((x) => asks.hasMatch(x) && !printed.hasMatch(x)),
        );
      }
      expect(oneHand, 5);
      expect(score, isEmpty);
      expect(hand, isEmpty);
    },
  );

  test('the notes of a row are the ones the lesson names', () {
    expect(lessonNoteRow(_lesson('pno-s1-m01-04'))!.midis, [48, 60, 72]);
    expect(lessonNoteRow(_lesson('pno-s1-m01-03'))!.midis, [
      36,
      48,
      60,
      72,
      84,
      72,
      60,
      48,
      36,
    ]);
    final strings = lessonNoteRow(_lesson('gtr-s1-m01-04'))!;
    expect(strings.midis, [40, 45, 50, 55, 59, 64]);
    expect(
      strings.sound.notes.every((n) => n.timbre == DrillTimbre.string),
      isTrue,
    );
    // These have a page of their own that plays.
    expect(lessonNoteRow(_lesson('pno-s1-m01-06')), isNull);
    expect(lessonNoteRow(_lesson('pno-s1-m02-02')), isNull);
    expect(lessonNoteRow(_lesson('gtr-s1-m02-02')), isNull);
  });

  for (final (id, label) in [
    ('pno-s1-m01-03', 'Listen to C2, C3, C4, C5, C6, C5, C4, C3, C2'),
    ('pno-s1-m01-04', 'Listen to C3, C4, C5'),
    ('gtr-s1-m01-04', 'Listen to E2, A2, D3, G3, B3, E4'),
  ]) {
    testWidgets('$id shows the sound to compare with', (t) async {
      await _read(t, id);
      expect(find.byKey(const Key('v1-reader-reference')), findsOneWidget);
      expect(find.text(label), findsOneWidget);
      expect(find.text(ReferenceCopy.synthesized.$1), findsOneWidget);
      await t.pumpWidget(const SizedBox());
      await _settle(t);
    });
  }

  testWidgets('a lesson without a sound shows no reference', (t) async {
    // Chord changes: its file describes a reference, no page makes one.
    await _read(t, 'gtr-s1-m04-07');
    expect(find.byKey(const Key('v1-reader-reference')), findsNothing);
    await t.pumpWidget(const SizedBox());
    await _settle(t);
  });

  testWidgets('the tuning lesson opens the check', (t) async {
    await _read(t, 'pno-s1-m01-06');
    expect(find.text(PianoTuningCopy.banner.$1), findsOneWidget);
    expect(find.byKey(const Key('v1-reader-reference')), findsNothing);
    await t.tap(find.byKey(const Key('v1-reader-piano-tuning')));
    await _settle(t);
    await t.pump(const Duration(seconds: 1));
    expect(find.byType(PianoTuningScreen), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    await _settle(t);
  });

  testWidgets('the tuner opens once, after the strings are silent', (t) async {
    final port = _Port()..hold = Completer<void>();
    final left = Completer<TunerCheck?>();
    final releasedAtOpen = <int>[];
    await _read(
      t,
      'gtr-s1-m01-04',
      port: port,
      tuner: (_) {
        releasedAtOpen.add(port.released.length);
        return left.future;
      },
    );
    await t.runAsync(() async {
      await t.tap(find.byKey(const Key('reference-listen')));
      for (var i = 0; port.staged.isEmpty && i < 1000; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
    });
    await _settle(t);
    expect(find.byKey(const Key('reference-stop')), findsOneWidget);
    final tuner = find.byKey(const Key('v1-reader-tuner'));
    await t.tap(tuner);
    await _settle(t);
    await t.tap(tuner);
    await _settle(t);
    expect(releasedAtOpen, isEmpty, reason: 'still sounding');
    port.hold!.complete();
    await _settle(t);
    expect(releasedAtOpen, [1]);
    left.complete(null);
    await _settle(t);
    await t.pumpWidget(const SizedBox());
    await _settle(t);
  });

  testWidgets('the row is made and played, and stops when asked', (t) async {
    final port = _Port();
    final listen = ReferenceListenController();
    final row = lessonNoteRow(_lesson('pno-s1-m01-04'))!;
    await t.pumpWidget(
      MaterialApp(
        theme: ostinatoTheme(),
        home: Scaffold(
          body: SoundListenBar(
            controller: listen,
            sound: row.sound,
            label: 'row',
            port: (_) => port,
          ),
        ),
      ),
    );
    await t.runAsync(() async {
      await t.tap(find.byKey(const Key('reference-listen')));
      // The row is made in an isolate, outside the clock of the test.
      for (var i = 0; port.staged.isEmpty && i < 1000; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
    });
    await _settle(t);
    final samples = port.staged.single;
    expect(samples.length, greaterThan(6.5 * kReferenceSampleRate));
    var peak = 0.0;
    for (final v in samples) {
      if (v.abs() > peak) peak = v.abs();
    }
    expect(peak, inInclusiveRange(.05, 1));
    await t.tap(find.byKey(const Key('reference-stop')));
    await _settle(t);
    expect(find.byKey(const Key('reference-listen')), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    listen.dispose();
    await _settle(t);
  });
}
