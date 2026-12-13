import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_locale.dart';
import 'package:ostinato/app/catalog_copy_tr.dart';
import 'package:ostinato/app/content.dart';
import 'package:ostinato/app/design/ostinato_theme.dart';
import 'package:ostinato/app/screens/review_copy_tr.dart';
import 'package:ostinato/app/screens/review_screen.dart';
import 'package:ostinato/app/session_store.dart';

import 'support/localized_widget_ready.dart';

void main() {
  setUpAll(prepareRootTranslations);
  TestWidgetsFlutterBinding.ensureInitialized();
  late ContentRepository repo;
  setUpAll(() async => repo = await ContentRepository.load());

  Future<void> show(
    WidgetTester tester,
    String instrument,
    SessionSummary summary, {
    Future<PersistedSession?>? previousSession,
  }) async {
    tester.view.physicalSize = const Size(375, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final Discipline d = repo.disciplines.firstWhere(
      (Discipline item) => item.id == instrument,
    );
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('tr'),
        supportedLocales: appSupportedLocales,
        localizationsDelegates: appLocalizationsDelegates,
        home: ReviewScreenRoute(
          discipline: d,
          lesson: d.lessons.first,
          hue: InstrumentHues.of(instrument),
          summary: summary,
          previousSession: previousSession,
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
  }

  testWidgets('measured summary names readable samples, not measured seconds', (
    WidgetTester tester,
  ) async {
    await show(
      tester,
      'guitar',
      const SessionSummary(
        elapsedSeconds: 30,
        sampleCount: 100,
        outCount: 10,
        history: <double>[3.0, 3.1, 2.9],
      ),
    );
    final String body = tester
        .widget<Text>(find.byKey(const Key('review-measured-body')))
        .data!;
    expect(body, contains('okunabilir örneklerin %90 kadarında'));
    expect(body, contains('birleşik puan yoktur'));
    expect(body, isNot(contains('saniyenin %90')));
    expect(
      find.textContaining('30 SN GEÇTİ · 100 OKUNABİLİR ÖRNEK'),
      findsOneWidget,
    );
    expect(find.text('Ölçümlerin çoğu bant içinde.'), findsOneWidget);
    expect(find.text('4 alan, tek tek.'), findsOneWidget);
    expect(
      find.textContaining('Gitarın sapındaki parmaklarınız'),
      findsOneWidget,
    );
  });

  testWidgets('zero readable samples retain absence, never a zero score', (
    WidgetTester tester,
  ) async {
    // OST-016: voice left the product; the same absence check now runs on a
    // remaining discipline (guitar) with its own instrument-specific gap line.
    await show(
      tester,
      'guitar',
      const SessionSummary(
        elapsedSeconds: 30,
        sampleCount: 0,
        outCount: 0,
        history: <double>[],
      ),
    );
    expect(find.text('Okunabilir ölçüm yok.'), findsOneWidget);
    expect(find.textContaining('30 SN GEÇTİ · ÖLÇÜM YOK'), findsOneWidget);
    expect(find.textContaining('bu sıfır puan değildir'), findsOneWidget);
    expect(
      find.textContaining('Gitarın sapındaki parmaklarınız'),
      findsOneWidget,
    );
  });

  testWidgets('all live instrument gaps have guarded, distinct Turkish copy', (
    WidgetTester tester,
  ) async {
    // OST-016: 2.0 ships guitar only in library.json (voice and piano left).
    // The map must name EVERY live discipline, so a new live instrument makes
    // this test red until its Turkish gap copy is added here.
    final Map<String, String> expected = <String, String>{
      'guitar': 'Gitarın sapındaki parmaklarınız',
    };
    expect(
      repo.disciplines
          .where((Discipline x) => x.status == 'live')
          .map((Discipline x) => x.id)
          .toSet(),
      expected.keys.toSet(),
    );
    for (final MapEntry<String, String> item in expected.entries) {
      final Discipline d = repo.disciplines.firstWhere(
        (Discipline x) => x.id == item.key,
      );
      expect(
        hasCurrentTurkishCatalogCopy(
          '${item.key}.instrumentSpecificGap',
          d.instrumentSpecificGap,
        ),
        isTrue,
        reason: item.key,
      );
      await show(
        tester,
        item.key,
        const SessionSummary(
          elapsedSeconds: 30,
          sampleCount: 100,
          outCount: 10,
          history: <double>[3.0],
        ),
      );
      expect(find.textContaining(item.value), findsOneWidget);
      expect(find.text(d.instrumentSpecificGap), findsNothing);
    }
  });

  testWidgets('review and catalog source drift fall back to exact English', (
    WidgetTester tester,
  ) async {
    // OST-016: the drift fallback is checked on guitar's catalog key now.
    final Discipline guitar = repo.disciplines.firstWhere(
      (Discipline d) => d.id == 'guitar',
    );
    const String source = 'Nothing we could read.';
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('tr'),
        supportedLocales: appSupportedLocales,
        localizationsDelegates: appLocalizationsDelegates,
        home: Builder(
          builder: (BuildContext context) {
            return SingleChildScrollView(
              child: Column(
                children: <Widget>[
                  Text(ReviewCopyTr.text(context, 'verdict.none', source)),
                  Text(ReviewCopyTr.verdict(context, 'Improving.')),
                  Text(
                    ReviewCopyTr.text(
                      context,
                      'verdict.none',
                      '$source Changed.',
                    ),
                  ),
                  Text(ReviewCopyTr.text(context, 'other.id', source)),
                  Text(
                    catalogCopy(
                      context,
                      'guitar.instrumentSpecificGap',
                      '${guitar.instrumentSpecificGap} Changed.',
                    ),
                  ),
                  Text(
                    ReviewCopyTr.template(
                      context,
                      'last.none',
                      '{when} — revised source.',
                      const <String, String>{'when': 'Dün'},
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
    expect(find.text('Okunabilir ölçüm yok.'), findsOneWidget);
    expect(find.text('Son bölümde gövde eğimi azaldı.'), findsOneWidget);
    expect(find.text('$source Changed.'), findsOneWidget);
    expect(find.text(source), findsOneWidget);
    expect(
      find.text('${guitar.instrumentSpecificGap} Changed.'),
      findsOneWidget,
    );
    expect(find.text('Dün — revised source.'), findsOneWidget);
  });

  testWidgets(
    'last-session recap distinguishes sample share from elapsed time',
    (WidgetTester tester) async {
      final PersistedSession previous = PersistedSession(
        schemaVersion: PersistedSession.currentSchemaVersion,
        disciplineId: 'guitar',
        lessonId: 'guitar.foundations.posture',
        completedAt: DateTime.now().subtract(const Duration(hours: 2)),
        elapsedSeconds: 40,
        sampleCount: 80,
        outCount: 20,
      );
      await show(
        tester,
        'guitar',
        const SessionSummary(
          elapsedSeconds: 30,
          sampleCount: 100,
          outCount: 10,
          history: <double>[3.0],
        ),
        previousSession: Future<PersistedSession?>.value(previous),
      );
      await tester.pump();
      final String line = tester
          .widget<Text>(find.byKey(const Key('review-last-session-note')))
          .data!;
      expect(line, contains('okunabilir örneklerin %75 kadarı'));
      expect(line, contains('40 sn geçti'));
      expect(line, isNot(contains('40 saniyenin %75')));
    },
  );

  group('OST-132: the last-session line counts calendar days', () {
    Future<String> lineFor(WidgetTester tester, DateTime completedAt) async {
      await show(
        tester,
        'guitar',
        const SessionSummary(
          elapsedSeconds: 30,
          sampleCount: 100,
          outCount: 10,
          history: <double>[3.0],
        ),
        previousSession: Future<PersistedSession?>.value(
          PersistedSession(
            schemaVersion: PersistedSession.currentSchemaVersion,
            disciplineId: 'guitar',
            lessonId: 'guitar.foundations.posture',
            completedAt: completedAt,
            elapsedSeconds: 40,
            sampleCount: 80,
            outCount: 20,
          ),
        ),
      );
      await tester.pump();
      return tester
          .widget<Text>(find.byKey(const Key('review-last-session-note')))
          .data!;
    }

    testWidgets('five calendar days ago', (WidgetTester tester) async {
      final DateTime now = DateTime.now();
      final String line = await lineFor(
        tester,
        DateTime(now.year, now.month, now.day - 5, 12),
      );
      expect(line, startsWith('5 gün önce'));
    });

    testWidgets('late yesterday is "Dün", even a few minutes ago', (
      WidgetTester tester,
    ) async {
      final DateTime now = DateTime.now();
      final String line = await lineFor(
        tester,
        DateTime(now.year, now.month, now.day - 1, 23, 59),
      );
      expect(line, startsWith('Dün'));
    });

    testWidgets('earlier on the same calendar day', (
      WidgetTester tester,
    ) async {
      final DateTime now = DateTime.now();
      final String line = await lineFor(
        tester,
        DateTime(now.year, now.month, now.day, 0, 0, 1),
      );
      if (now.hour == 0) {
        expect(line, startsWith('Bugün daha önce'));
      } else {
        expect(line, matches(RegExp(r'^\d+ saat önce')));
      }
    });

    testWidgets('a session dated after now (clock set back) is today', (
      WidgetTester tester,
    ) async {
      final DateTime now = DateTime.now();
      final String line = await lineFor(
        tester,
        DateTime(now.year, now.month, now.day + 1, 12),
      );
      expect(line, startsWith('Bugün daha önce'));
    });
  });

  group('YENİ-32b: the last-session read failure is visible', () {
    testWidgets('a failing previous-session loader shows an honest error', (
      WidgetTester tester,
    ) async {
      await show(
        tester,
        'guitar',
        const SessionSummary(
          elapsedSeconds: 30,
          sampleCount: 100,
          outCount: 10,
          history: <double>[3.0],
        ),
        previousSession: Future<PersistedSession?>(
          () => throw StateError('boom'),
        ),
      );
      await tester.pump(const Duration(milliseconds: 10));
      expect(
        find.byKey(const Key('review-last-session-error')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('review-last-session-note')), findsNothing);
      expect(find.byKey(const Key('review-measured-body')), findsOneWidget);
    });
  });
}
