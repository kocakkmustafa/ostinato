// OST-017 (karar B), row OS-18: every open lesson file is still marked
// `expertPending`, and the lesson reader says nothing about an expert or a
// teacher having reviewed it or not.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_locale.dart';
import 'package:ostinato/app/app_translation_catalog.dart';
import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';
import 'package:ostinato/app/practice/loop/v1_lesson_reader_screen.dart';

import 'support/localized_widget_ready.dart';

/// Per language: the words for an expert or a teacher.
const Map<String, String> _reviewers = {
  'ar': r'خبير|خبراء|معلم|معلّم|مدرب|مدرّس',
  'de': r'Experte|Fachperson|Fachleute|Lehrer|Lehrkr|Trainer',
  'en': r'\bexpert|teacher|instructor|specialist',
  'es-419': r'experto|especialista|profesor|maestro|instructor',
  'fr': r'expert|spécialiste|professeur|enseignant|moniteur',
  'hi': r'विशेषज्ञ|शिक्षक|प्रशिक्षक',
  'id': r'\bahli\b|\bguru\b|instruktur|pengajar',
  'it': r'espert|specialist|insegnant|maestr',
  'ja': r'専門家|先生|教師|講師',
  'ko': r'전문가|교사|선생|강사',
  'pl': r'ekspert|specjalist|nauczyc|instruktor',
  'pt-BR': r'especialista|professor|instrutor',
  'tr': r'uzman|öğretmen|eğitmen',
  'zh-Hans': r'专家|老师|教师|导师',
};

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

void main() {
  setUpAll(prepareRootTranslations);

  test('shipped courses are gtr, ear, voc and pno (the counted set)', () {
    expect(_shippedCourses().toSet(), {'gtr', 'ear', 'voc', 'pno'});
  });

  test('expertPending is true in every open lesson file', () {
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

  Future<void> pumpReader(
    WidgetTester tester,
    String tag,
    V1CourseLesson lesson,
  ) async {
    tester.view.physicalSize = const Size(800, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        locale: localeForLanguageTag(tag),
        supportedLocales: appSupportedLocales,
        localizationsDelegates: appLocalizationsDelegates,
        home: V1LessonReaderScreen(lesson: lesson, checks: _NoChecks()),
      ),
    );
    await tester.pumpAndSettle();
  }

  test('the repo supports exactly 14 languages', () {
    expect(supportedLanguageTags.length, 14);
  });

  // The label's own key and catalog id, as they were before it was removed.
  const labelKey = Key('v1-reader-expert-pending');

  for (final tag in supportedLanguageTags) {
    testWidgets('lesson reader shows no expert-review label ($tag)', (
      tester,
    ) async {
      final lesson = catalog.lessons.first;
      expect(lesson.lesson.expertPending, isTrue);
      await pumpReader(tester, tag, lesson);
      expect(find.byKey(const Key('v1-reader-banner')), findsOneWidget);
      expect(find.byKey(labelKey), findsNothing);
      final word = RegExp(_reviewers[tag]!, caseSensitive: false);
      final shown = [
        for (final t in tester.widgetList<Text>(find.byType(Text)))
          t.data ?? t.textSpan?.toPlainText() ?? '',
      ];
      expect(shown.where((t) => t.trim().isNotEmpty), isNotEmpty);
      expect(shown.where(word.hasMatch), isEmpty);
    });
  }
}
