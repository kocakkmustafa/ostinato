// Opening the voice course (ORD-OSTINATO-036): the bundled lessons, the free
// level, and the one line that says the app measures only some sung notes. It
// stands on the lesson page and beside the microphone button wherever sung
// notes are compared, and nowhere else.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/audio/mic_permission_gate.dart';
import 'package:ostinato/app/course_access.dart';
import 'package:ostinato/app/ostinato_release_policy.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';
import 'package:ostinato/app/practice/loop/v1_lesson_reader_screen.dart';
import 'package:ostinato/app/voice/voice_copy.dart';
import 'package:ostinato/app/voice/voice_parts.dart';
import 'package:ostinato/app/voice/voice_rules.dart';
import 'package:ostinato/app/voice/voice_task.dart';

import 'support/course_file_counts.dart';
import 'support/voice_screen_rig.dart';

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

/// Sung notes are compared here.
const _compares = 'voc-s1-m04-01';

/// A level test: some of its parts compare.
const _test = 'voc-s1-test';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => MicPermissionGate.knownGranted = true);
  tearDown(() => MicPermissionGate.knownGranted = false);

  test('bundled: every voice lesson; only level 1 is free', () async {
    expect(ostinatoVoiceAvailable, isTrue);
    expect(ostinatoOpenInstruments, contains('voice'));
    final course = await V1CourseCatalog.load(course: 'voc');
    final counts = courseFileCounts('voc');
    expect((counts.lessons, counts.tests), (236, 4));
    expect(course.lessons, hasLength(240));
    for (final l in course.lessons) {
      expect(
        isFreeV1Lesson(l.id, paidFeaturesAvailable: true),
        l.id.startsWith('voc-s1-'),
        reason: l.id,
      );
    }
  });

  Future<void> show(WidgetTester t, Widget page) async {
    t.view.physicalSize = const Size(800, 6000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(home: page));
    await t.pumpAndSettle();
  }

  Future<void> lesson(WidgetTester t, String id) => show(
    t,
    V1LessonReaderScreen(
      key: ValueKey(id),
      lesson: V1CourseCatalog([voiceLesson(id)], course: 'voc').lessons.single,
      checks: _NoChecks(),
    ),
  );

  testWidgets('the lesson page says that only some notes are measured', (
    t,
  ) async {
    const line = Key('v1-reader-measures-some');
    expect(VoiceTask.of(voiceLesson(_compares))!.compares, isTrue);
    expect(VoiceTestPart.of(_test).any((p) => p.kind.compares), isTrue);
    for (final id in [_compares, _test]) {
      await lesson(t, id);
      expect(
        t.widget<Text>(find.byKey(line)).data,
        VoiceCopy.measuresSome.$1,
        reason: id,
      );
    }
    // Humming compares no note; a lesson of questions has no singing at all.
    expect(VoiceTask.of(voiceLesson(kVoiceFirstHum))!.compares, isFalse);
    for (final id in [kVoiceFirstHum, 'voc-s1-m01-01']) {
      await lesson(t, id);
      expect(find.byKey(line), findsNothing, reason: id);
    }
  });

  testWidgets('so does the singing page, before the microphone starts', (
    t,
  ) async {
    const line = Key('voice-measures-some');
    await show(t, VoiceScreenRig(_compares).screen);
    expect(t.widget<Text>(find.byKey(line)).data, VoiceCopy.measuresSome.$1);
    expect(
      t.getTopLeft(find.byKey(line)).dy,
      lessThan(t.getTopLeft(find.byKey(const Key('voice-start'))).dy),
    );
    await t.pumpWidget(const SizedBox());
    await show(t, VoiceScreenRig(kVoiceFirstHum).screen);
    expect(find.byKey(const Key('voice-start')), findsOneWidget);
    expect(find.byKey(line), findsNothing);
  });

  testWidgets('on a small phone with large text the start is one scroll away', (
    t,
  ) async {
    t.view.physicalSize = const Size(320, 568);
    t.view.devicePixelRatio = 1;
    t.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    final rig = VoiceScreenRig(_compares);
    await t.pumpWidget(MaterialApp(home: rig.screen));
    await t.pumpAndSettle();
    final start = find.byKey(const Key('voice-start'));
    await t.scrollUntilVisible(
      start,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await t.pumpAndSettle();
    expect(start.hitTestable(), findsOneWidget);
    await t.tap(start);
    await t.pump();
    await t.pump();
    expect(rig.session.singing, isTrue);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  });
}
