// OST-131 — kurs listesi ilerleme yüklemesi:
//  (a) iki Future (ilerleme + ders işaretleri) birlikte beklenir: ikincisinin
//      hatası dinleyicisiz kalıp yakalanmamış hata olmaz;
//  (b) bozuk dosyalarda liste açılır (ücretsiz ilk ders görünür), karantina
//      bildirimi TEK SnackBar olarak bir kez çıkar, tekrar açılışta çıkmaz.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/practice/loop/practice_outcome.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';
import 'package:ostinato/app/practice/loop/v1_practice_list_screen.dart';
import 'package:ostinato/app/practice/setup/setup_profile_store.dart';

import 'support/practice_host.dart';

const _lessonId = 'gtr-s1-m01-08';

V1CourseCatalog _catalog() => V1CourseCatalog([
  V1Lesson.fromJson(
    jsonDecode(File('content/v1/gtr/gtr-s1-m02-02.json').readAsStringSync())
      ..['id'] = _lessonId,
  ),
]);

SetupProfileStore _visitedSetup() {
  final skip = SetupStepRecord(
    SetupStepState.skipped,
    DateTime.utc(2026, 11, 1),
  );
  return MemorySetupProfileStore(
    SetupProfile.empty.copyWith(
      placement: skip,
      roomStep: skip,
      latencyStep: skip,
      tuningStep: skip,
    ),
  );
}

/// records answer late; the checks future fails at once.
final class _SlowRecords implements V1PracticeProgress {
  final Completer<Map<String, V1PracticeRecord>> gate = Completer();
  @override
  Future<Map<String, V1PracticeRecord>> load() => gate.future;
  @override
  Future<V1PracticeRecord> recordRun(
    String lessonId,
    PracticeRunSummary summary, {
    DateTime? at,
  }) => throw UnimplementedError();
}

final class _FailingChecks implements V1LessonChecks {
  @override
  Future<Map<String, V1LessonCheck>> load() =>
      Future<Map<String, V1LessonCheck>>.error(StateError('checks failed'));
  @override
  Future<V1LessonCheck> record(
    String lessonId,
    V1CheckEvidence evidence, {
    DateTime? at,
  }) => throw UnimplementedError();
}

Future<void> _settleRealIo(WidgetTester t, Finder until) async {
  for (var i = 0; i < 200 && until.evaluate().isEmpty; i++) {
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
    await t.pump();
  }
}

void main() {
  testWidgets('the second progress future failing is observed, not leaked', (
    t,
  ) async {
    final records = _SlowRecords();
    await t.pumpWidget(
      practiceHost(
        V1PracticeListScreen(
          catalog: Future.value(_catalog()),
          progressFactory: (_) => records,
          checksFactory: (_) => _FailingChecks(),
          setupStore: _visitedSetup(),
          paidFeaturesAvailable: false,
        ),
      ),
    );
    await t.pump();
    // checks already failed; records still pending. Only now answer records.
    await t.pump(const Duration(milliseconds: 50));
    records.gate.complete(<String, V1PracticeRecord>{});
    await t.pumpAndSettle();
    expect(
      t.takeException(),
      isNull,
      reason:
          'the failing second Future must not surface as an unhandled '
          'error',
    );
    // A load failure keeps the course readable with empty progress.
    expect(find.byKey(const Key('v1-practice-$_lessonId')), findsOneWidget);
  });

  group('corrupt files on disk', () {
    late Directory dir;
    setUp(() async {
      dir = await Directory.systemTemp.createTemp('ost131l');
      V1ProgressQuarantineNotice.resetForTest();
    });
    tearDown(() async => dir.delete(recursive: true));

    Widget screen() => practiceHost(
      V1PracticeListScreen(
        catalog: Future.value(_catalog()),
        progressFactory: (id) => V1PracticeProgressStore(
          directoryProvider: () async => dir,
          now: () => DateTime.utc(2026, 12, 3),
        ),
        checksFactory: (id) =>
            V1LessonCheckStore(directoryProvider: () async => dir),
        setupStore: _visitedSetup(),
        paidFeaturesAvailable: false,
      ),
    );

    testWidgets('list opens with the free first lesson; one SnackBar, once', (
      t,
    ) async {
      t.view.physicalSize = const Size(800, 5000);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      File('${dir.path}/v1_practice_progress.v1.json').writeAsStringSync('{');
      File('${dir.path}/v1_lesson_checks.v1.json').writeAsStringSync(
        jsonEncode({
          'schemaVersion': 1,
          'records': [
            {'lessonId': 'a', 'evidence': 'self_report', 'at': '2026-12-01'},
            {'lessonId': 'a', 'evidence': 'self_report', 'at': '2026-12-01'},
          ],
        }),
      );

      await t.pumpWidget(screen());
      final lesson = find.byKey(const Key('v1-practice-$_lessonId'));
      await _settleRealIo(t, lesson);
      await t.pump();
      expect(lesson, findsOneWidget, reason: 'course opens, free lesson shown');
      expect(find.byType(SnackBar), findsOneWidget, reason: 'one notice');
      expect(
        find.text(
          'Your saved lesson progress could not be read, so the course starts '
          'from the beginning. The damaged file stays on this device and is not '
          'sent anywhere. You can reset progress in Settings.',
        ),
        findsOneWidget,
      );
      expect(
        File(
          '${dir.path}/device_only/damaged/local/'
          'v1_practice_progress.v1.json.corrupt-2026-12-03',
        ).existsSync(),
        isTrue,
      );
      expect(
        File('${dir.path}/v1_lesson_checks.v1.json').existsSync(),
        isFalse,
      );

      // Reopen the list: files are healthy now, the notice does not return.
      ScaffoldMessenger.of(
        t.element(find.byType(Scaffold).first),
      ).removeCurrentSnackBar();
      await t.pumpAndSettle();
      await t.pumpWidget(const SizedBox());
      await t.pumpWidget(screen());
      await _settleRealIo(t, lesson);
      await t.pump();
      expect(lesson, findsOneWidget);
      expect(find.byType(SnackBar), findsNothing, reason: 'once per event');
      expect(t.takeException(), isNull);
    });
  });
}
