// OST-080 dilim 3: kulak zayıf nokta kartında FSRS'in kullanıcıya görünen yüzü.
// Hatırlama olasılığı hedef tutma oranının ALTINDAYSA satırda "tekrar zamanı"
// notu çıkar; sayı, puan ya da ustalık iddiası yoktur.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_message_ids.dart';
import 'package:ostinato/app/app_translation_catalog.dart';
import 'package:ostinato/app/course/ear_review_schedule.dart';
import 'package:ostinato/app/course/ear_weak_points.dart';
import 'package:ostinato/app/practice/loop/ear_review_due.dart';
import 'package:ostinato/app/practice/loop/ear_weak_points_card.dart';

final class _Fixed implements EarReviewScheduler {
  _Fixed(this.byDays);
  final double? Function(double daysSinceLast) byDays;
  @override
  int get fallbackCount => 0;
  @override
  Future<double?> retrievabilityNow(EarReviewInput input) async =>
      byDays(input.daysSinceLast);
}

final class _Throws implements EarReviewScheduler {
  @override
  int get fallbackCount => 0;
  @override
  Future<double?> retrievabilityNow(EarReviewInput input) =>
      throw StateError('boom');
}

void main() {
  final now = DateTime.utc(2026, 12, 13, 12);
  EarDrillResult res(int minutesAgo) => EarDrillResult(
    at: now.subtract(Duration(minutes: minutesAgo)),
    firstTries: 5,
    matched: 2,
    passed: false,
  );
  EarWeakPoint point(String id) =>
      EarWeakPoint(lessonId: id, matched: 2, firstTries: 5, lastAt: now);

  final threeDays = 3 * 1440;

  test('hatırlama hedefin altındaysa ders tekrar zamanıdır', () async {
    final due = await earDueLessonIds(
      [point('a'), point('b')],
      {
        'a': [res(threeDays + 60), res(threeDays)],
        'b': [res(10), res(5)],
      },
      _Fixed((d) => d > 1 ? 0.5 : 0.95),
      now,
    );
    expect(due, {'a'});
  });

  test('hedefe eşit hatırlama tekrar zamanı sayılmaz', () async {
    final due = await earDueLessonIds(
      [point('a')],
      {
        'a': [res(threeDays + 60), res(threeDays)],
      },
      _Fixed((_) => earReviewDesiredRetention),
      now,
    );
    expect(due, isEmpty);
  });

  test('zamanlayıcı yanıt vermez ya da hata verirse boş küme', () async {
    final byLesson = {
      'a': [res(threeDays + 60), res(threeDays)],
    };
    expect(
      await earDueLessonIds([point('a')], byLesson, _Fixed((_) => null), now),
      isEmpty,
    );
    expect(
      await earDueLessonIds([point('a')], byLesson, _Throws(), now),
      isEmpty,
    );
  });

  testWidgets('kart yalnız tekrar zamanı gelen satırda notu gösterir', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: EarWeakPointsCard(
            points: [point('a'), point('b')],
            dueLessonIds: const {'a'},
            titleOf: (id) => 'Lesson $id',
            onPractice: (_) {},
          ),
        ),
      ),
    );
    expect(find.byKey(const Key('ear-weak-due-a')), findsOneWidget);
    expect(find.byKey(const Key('ear-weak-due-b')), findsNothing);
    expect(find.text('Time for another round'), findsOneWidget);
  });

  test('"Time for another round" exists in all 14 catalogs, no digits', () {
    final id = appMessageIds[EarReviewDueCopy.due];
    expect(id, isNotNull);
    for (final tag in supportedLanguageTags) {
      final text = tag == 'en'
          ? EarReviewDueCopy.due.$1
          : tag == 'tr'
          ? EarReviewDueCopy.due.$2
          : ((jsonDecode(File('assets/l10n/$tag.json').readAsStringSync())
                        as Map<String, dynamic>)['messages']
                    as Map<String, dynamic>)[id]
                as String?;
      expect(text, isNotNull, reason: tag);
      expect(text!.trim(), isNotEmpty, reason: tag);
      expect(text, isNot(contains(RegExp(r'[0-9{}%]'))), reason: tag);
    }
    expect(supportedLanguageTags, hasLength(14));
  });
}
