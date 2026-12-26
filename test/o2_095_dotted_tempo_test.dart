// O2-095: a lesson whose tempo counts dotted quarters says so in the tempo line
// of its page too. The task said `♩.=50`, the line below it `♩=50`.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/design/ostinato_theme.dart';
import 'package:ostinato/app/midi/midi_keyboard_host.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';
import 'package:ostinato/app/practice/loop/v1_lesson_reader_screen.dart';
import 'package:ostinato/app/voice/voice_task.dart';

final class _NoChecks implements V1LessonChecks {
  @override
  Future<Map<String, V1LessonCheck>> load() async => {};
  @override
  Future<V1LessonCheck> record(
    String lessonId,
    V1CheckEvidence evidence, {
    DateTime? at,
  }) async => throw UnimplementedError();
}

V1Lesson _lesson(String id) => V1Lesson.decode(
  File('content/v1/${id.substring(0, 3)}/$id.json').readAsBytesSync(),
);

Future<void> _open(WidgetTester t, String id) async {
  t.view.physicalSize = const Size(420, 6000);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    MidiKeyboardHost(
      available: false,
      child: MaterialApp(
        theme: ostinatoTheme(),
        home: V1LessonReaderScreen(
          key: ValueKey(id),
          lesson: V1CourseCatalog([
            _lesson(id),
          ], course: id.substring(0, 3)).lessons.single,
          checks: _NoChecks(),
        ),
      ),
    ),
  );
  for (var i = 0; i < 5; i++) {
    await t.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  test('the dotted lessons are the ones whose task counts dotted quarters', () {
    final named = <String>{}, dotted = <String>{};
    for (final f in Directory('content/v1').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.json')) continue;
      final l = V1Lesson.decode(f.readAsBytesSync());
      final target = l.practice.tempo?.target;
      for (final task in [l.practice.task.en, l.practice.task.tr]) {
        if (target != null && task.contains('♩.=$target')) named.add(l.id);
      }
      if (l.countsDottedQuarters) dotted.add(l.id);
    }
    expect(dotted, named);
    expect(dotted, hasLength(6));
  });

  testWidgets('the tempo line shows the dotted quarter', (t) async {
    for (final (id, line) in [
      ('voc-s2-m07-06', 'Tempo ♩.=50 → ♩.=50'),
      ('voc-s3-m12-09', 'Tempo ♩.=50 → ♩.=50'),
      ('voc-s4-m18-11', 'Tempo ♩.=50 → ♩.=50'),
      ('gtr-s2-m06-12', 'Tempo ♩.=40 → ♩.=50'),
      ('gtr-s3-m13-10', 'Tempo ♩.=50 → ♩.=50'),
      ('gtr-s4-m19a-12', 'Tempo ♩.=40 → ♩.=40'),
      // Written in 6/8, but the tempo and the click count plain quarters.
      ('voc-s4-m19-08', 'Tempo ♩=84 → ♩=84'),
      ('voc-s1-m03-04', 'Tempo ♩=50 → ♩=60'),
    ]) {
      await _open(t, id);
      expect(find.text(line), findsOneWidget, reason: id);
    }
  });

  test('the sounding tempo of the voice lessons is the one it was', () {
    for (final (id, pulse) in [
      ('voc-s2-m07-06', 1.5),
      ('voc-s3-m12-09', 1.5),
      ('voc-s4-m18-11', 1.5),
      ('voc-s4-m19-08', 1.0),
      ('voc-s1-m03-04', 1.0),
    ]) {
      expect(VoiceTask.of(_lesson(id))!.pulse, pulse, reason: id);
    }
  });
}
