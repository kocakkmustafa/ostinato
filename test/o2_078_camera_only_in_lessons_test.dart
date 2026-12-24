// O2-078: the camera is an optional part of seven guitar lessons and nothing
// else. The self-check lesson `gtr-s2-m06-01` shows its mirror card on the
// lesson page, and no text of the app puts anything off to a later update.
// The mirror is a scripted fake: "the path works", never "the camera works".
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/practice/camera/camera_lesson.dart';
import 'package:ostinato/app/practice/camera/mirror_camera.dart';
import 'package:ostinato/app/practice/camera/mirror_hold_screen.dart';
import 'package:ostinato/app/practice/loop/practice_outcome.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';
import 'package:ostinato/app/practice/loop/v1_lesson_reader_screen.dart';
import 'package:ostinato/app/practice/loop/v1_practice_list_screen.dart';
import 'package:ostinato/app/practice/setup/setup_profile_store.dart';
import 'package:ostinato_posture/ostinato_posture.dart' show SurfaceState;

import 'support/practice_host.dart';

final class _NoChecks implements V1LessonChecks {
  @override
  Future<Map<String, V1LessonCheck>> load() async => const {};

  @override
  Future<V1LessonCheck> record(
    String lessonId,
    V1CheckEvidence evidence, {
    DateTime? at,
  }) async => throw UnimplementedError();
}

final class _NoProgress implements V1PracticeProgress {
  @override
  Future<Map<String, V1PracticeRecord>> load() async => const {};
  @override
  Future<V1PracticeRecord> recordRun(
    String lessonId,
    PracticeRunSummary summary, {
    DateTime? at,
  }) => throw UnimplementedError();
}

final class _Mirror implements MirrorCamera {
  int opens = 0;
  int closes = 0;
  @override
  Future<SurfaceState?> open() async {
    opens++;
    return null;
  }

  @override
  Widget preview() => const SizedBox(key: Key('script-preview'), height: 40);
  @override
  Future<void> close() async => closes++;
}

void main() {
  late V1CourseCatalog gtr;
  setUpAll(() async => gtr = await V1CourseCatalog.load(course: 'gtr'));

  Future<void> page(WidgetTester tester, String id, {_Mirror? mirror}) async {
    tester.view.physicalSize = const Size(1200, 6000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      practiceHost(
        V1LessonReaderScreen(
          lesson: gtr.lesson(id)!,
          checks: _NoChecks(),
          mirrorCamera: mirror == null ? null : () => mirror,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  test('seven guitar lessons carry a camera part, and all of them exist', () {
    final ids = {...v1CameraLessons.keys, ...v1MirrorRehearsals.keys};
    expect(ids, hasLength(7));
    for (final id in ids) {
      expect(gtr.lesson(id), isNotNull, reason: id);
    }
  });

  testWidgets('gtr-s2-m06-01: the mirror card stands on the lesson page and '
      'opens the mirror on a tap', (tester) async {
    final mirror = _Mirror();
    await page(tester, 'gtr-s2-m06-01', mirror: mirror);
    expect(mirror.opens, 0, reason: 'nothing opens by itself');
    await tester.tap(find.byKey(const Key('v1-reader-mirror-rehearsal')));
    await tester.pumpAndSettle();
    expect(find.byType(MirrorHoldScreen), findsOneWidget);
    expect(mirror.opens, 1);
    await tester.tap(find.byKey(const Key('mirror-hold-back')));
    await tester.pumpAndSettle();
    expect(find.byType(MirrorHoldScreen), findsNothing);
    expect(mirror.closes, greaterThan(0));
  });

  testWidgets('a lesson without a camera part shows no camera card', (
    tester,
  ) async {
    await page(tester, 'gtr-s1-m01-01');
    expect(find.byType(V1LessonReaderScreen), findsOneWidget);
    for (final key in [
      'v1-reader-mirror-rehearsal',
      'v1-reader-mirror',
      'v1-reader-camera',
    ]) {
      expect(find.byKey(Key(key)), findsNothing, reason: key);
    }
  });

  for (final (id, opens) in const [
    ('gtr-s1-m01-02', true),
    ('gtr-s2-m06-01', false),
  ]) {
    testWidgets(
      'a link to $id ${opens ? 'opens it' : 'stays on the list: '
                'the lesson is locked'}',
      (tester) async {
        tester.view.physicalSize = const Size(1200, 6000);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          practiceHost(
            V1PracticeListScreen(
              openLessonId: id,
              catalog: Future.value(gtr),
              progressFactory: (_) => _NoProgress(),
              checksFactory: (_) => _NoChecks(),
              setupStore: MemorySetupProfileStore(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.byType(V1LessonReaderScreen),
          opens ? findsOneWidget : findsNothing,
        );
      },
    );
  }

  test('no text says a camera picture is not kept or does not leave', () {
    final claim = {
      'en': RegExp(
        r'(raw )?(video|camera images?|the image)[^.]*'
        r'(never leaves|not leave|stays on|(not|never) (saved|stored|recorded|uploaded|sent))',
        caseSensitive: false,
      ),
      'tr': RegExp(
        r'(video|kamera görüntüsü|görüntü)[^.]*'
        r'(çıkmaz|kaydedilmez|saklanmaz|gönderilmez|yüklenmez|kalır)',
        caseSensitive: false,
      ),
    };
    // One id holds a sentence in all 14 languages, so the two sources cover
    // the translations too.
    for (final MapEntry(key: tag, value: pattern) in claim.entries) {
      final messages =
          (jsonDecode(File('assets/l10n/$tag.json').readAsStringSync())
                  as Map<String, dynamic>)['messages']
              as Map<String, dynamic>;
      expect(
        [
          for (final v in messages.values)
            if (v is String && pattern.hasMatch(v)) v,
        ],
        isEmpty,
        reason: tag,
      );
    }
  });

  test('no English or Turkish text puts something off to a later update', () {
    final later = {
      'en': RegExp(
        r'(future|later|next) (update|version)',
        caseSensitive: false,
      ),
      'tr': RegExp(
        r'(gelecek|sonraki|ilerideki) (bir )?(güncelleme|sürüm)',
        caseSensitive: false,
      ),
    };
    for (final MapEntry(key: tag, value: pattern) in later.entries) {
      final messages =
          (jsonDecode(File('assets/l10n/$tag.json').readAsStringSync())
                  as Map<String, dynamic>)['messages']
              as Map<String, dynamic>;
      final hits = [
        for (final v in messages.values)
          if (v is String && pattern.hasMatch(v)) v,
      ];
      expect(hits, isEmpty, reason: tag);
    }
  });
}
