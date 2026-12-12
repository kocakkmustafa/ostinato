// OST-017 (karar B): every open lesson says honestly that its content awaits
// expert review, and the lesson reader (the lesson entry surface) shows it.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_locale.dart';
import 'package:ostinato/app/app_message_ids.dart';
import 'package:ostinato/app/app_translation_catalog.dart';
import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';
import 'package:ostinato/app/practice/loop/v1_lesson_reader_screen.dart';
import 'package:ostinato/app/screens/settings_copy.dart';

import 'support/localized_widget_ready.dart';

final class _NoChecks implements V1LessonChecks {
  @override
  Future<Map<String, V1LessonCheck>> load() async => const {};
  @override
  Future<V1LessonCheck> record(
    String lessonId,
    V1CheckEvidence evidence, {
    DateTime? at,
  }) async => V1LessonCheck(
    lessonId: lessonId,
    evidence: evidence,
    at: at ?? DateTime.utc(2026, 11, 2),
  );
}

/// Courses that ship: `- content/v1/<course>/` lines of pubspec.yaml (the set
/// tool/count_lessons.py counts).
List<String> _shippedCourses() => [
  for (final m in RegExp(
    r'^\s*-\s+content/v1/([a-z]+)/\s*$',
    multiLine: true,
  ).allMatches(File('pubspec.yaml').readAsStringSync()))
    m[1]!,
];

final _testFile = RegExp(r'-test(-[ab])?\.json$');

List<File> _lessonFiles() => [
  for (final c in _shippedCourses())
    for (final f in Directory('content/v1/$c').listSync())
      if (f is File && f.path.endsWith('.json') && !_testFile.hasMatch(f.path))
        f,
];

Map<String, dynamic> _catalog(String tag) =>
    (jsonDecode(File('assets/l10n/$tag.json').readAsStringSync())
            as Map<String, dynamic>)['messages']
        as Map<String, dynamic>;

void main() {
  setUpAll(prepareRootTranslations);

  test('shipped courses are gtr and ear (the counted set)', () {
    expect(_shippedCourses().toSet(), {'gtr', 'ear'});
  });

  test('expertPending is true in every open gtr+ear lesson file', () {
    final files = _lessonFiles();
    final counted =
        (jsonDecode(
              Process.runSync('python3', [
                    'tool/count_lessons.py',
                    '--json',
                  ]).stdout
                  as String,
            )
            as Map<String, dynamic>)['total']['lessons'];
    expect(files.length, counted, reason: 'same set as count_lessons.py');
    final wrong = <String>[];
    for (final f in files) {
      final json = jsonDecode(f.readAsStringSync()) as Map<String, dynamic>;
      if (json['expertPending'] != true) wrong.add(f.path);
    }
    expect(wrong, isEmpty);
  });

  final catalog = V1CourseCatalog([
    for (final f in _lessonFiles())
      V1Lesson.fromJson(jsonDecode(f.readAsStringSync())),
  ]);

  for (final tag in ['en', 'ar', 'de']) {
    testWidgets('lesson reader shows the expert-review label ($tag)', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(800, 4000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          locale: localeForLanguageTag(tag),
          supportedLocales: appSupportedLocales,
          localizationsDelegates: appLocalizationsDelegates,
          home: V1LessonReaderScreen(
            lesson: catalog.lessons.first,
            checks: _NoChecks(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final finder = find.byKey(const Key('v1-reader-expert-pending'));
      expect(finder, findsOneWidget);
      final shown = tester.widget<Text>(finder).data!;
      final expected = tag == 'en'
          ? SettingsCopy.expertReviewPending.$1
          : _catalog(tag)[appMessageIds[SettingsCopy.expertReviewPending]]
                as String;
      expect(shown, expected);
      if (tag == 'ar') {
        expect(Directionality.of(tester.element(finder)), TextDirection.rtl);
      }
    });
  }
}
