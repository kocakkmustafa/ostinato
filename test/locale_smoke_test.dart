import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_locale.dart';
import 'package:ostinato/app/catalog_copy_tr.dart';
import 'package:ostinato/app/content.dart';
import 'package:ostinato/app/cue_text.dart';
import 'package:ostinato/app/design/app_scope.dart';
import 'package:ostinato/app/design/ostinato_theme.dart';
import 'package:ostinato/app/onboarding_store.dart';
import 'package:ostinato/app/screens/onboarding_screen.dart';
import 'package:ostinato/app/screens/course_screen.dart';
import 'package:ostinato/app/screens/instrument_screen.dart';
import 'package:ostinato/app/screens/library_screen.dart';
import 'package:ostinato/app/screens/lesson_scored_screen.dart';
import 'package:ostinato/app/screens/lesson_demo_screen.dart';
import 'package:ostinato/app/screens/lesson_locked_screen.dart';
import 'package:ostinato/app/screens/review_screen.dart';
import 'support/closed_instruments_fixture.dart';
import 'support/localized_widget_ready.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ContentRepository repo;
  late CueTextResolver cueText;
  setUpAll(() async {
    await prepareRootTranslations();
    repo = await ContentRepository.load();
    cueText = await CueTextResolver.load();
  });

  testWidgets('Turkish library cards show translated descriptions and labels', (
    tester,
  ) async {
    await tester.pumpWidget(
      ContentRepositoryScope(
        repo: repo,
        cueText: cueText,
        child: MaterialApp(
          locale: const Locale('tr'),
          supportedLocales: appSupportedLocales,
          localizationsDelegates: appLocalizationsDelegates,
          home: LibraryScreen(repo: repo, cueText: cueText),
        ),
      ),
    );
    expect(find.textContaining('guitar teachers'), findsNothing);
    expect(
      find.textContaining('Put your phone where it can see you sitting'),
      findsNothing,
    );
    // v1 (2026-11-01): kartlar ölçülü pratiği ve kapalı kursu Türkçe söyler.
    expect(
      find.text('Gitar çalışması. Akort. Haftalık hedef.'),
      findsOneWidget,
    );
    expect(find.textContaining('Gitar kursu açık'), findsOneWidget);
    // OST-016 (2.0): voice and piano left the library, so no closed-course
    // line is shown (it was 2 before). Positive twin: the guitar lines above.
    expect(find.textContaining('Kapalı · Bu kurs'), findsNothing);
    expect(find.text('ÖLÇÜM'), findsNothing);
    expect(find.text('SCORED'), findsNothing);
    expect(find.textContaining('GİTAR · REFERANS'), findsOneWidget);
  });

  // OST-016: `catalogName` keeps its voice/piano "arms" wording rule for 2.x
  // (`app_locale.dart`); the shipped library no longer has those lessons, so
  // the rule is exercised directly with their ids and English sources.
  testWidgets('catalogName keeps the posture-reference wording for the arms '
      'lessons of closed instruments', (tester) async {
    late List<String> shown;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        supportedLocales: appSupportedLocales,
        localizationsDelegates: appLocalizationsDelegates,
        home: Builder(
          builder: (context) {
            shown = <String>[
              for (final id in <String>[
                'voice.foundations.arms',
                'piano.foundations.arms',
              ])
                catalogName(context, id, 'Your arms — measured, never graded'),
            ];
            return const SizedBox();
          },
        ),
      ),
    );
    expect(shown, everyElement('Your arms — posture reference'));
    expect(shown, hasLength(2));
  });

  // OST-057 (1.0.3 c61b191): the library lists only instruments whose course
  // is open, so a test-only repository that carries two closed instruments
  // gets NO closed-course line for them (it was 2 before). Positive twin: the
  // guitar card is still drawn in Turkish.
  testWidgets('Turkish library shows no closed-course line for closed '
      'instruments (test-only repository)', (tester) async {
    final closed = (await tester.runAsync(loadRepoWithClosedInstruments))!;
    await tester.pumpWidget(
      ContentRepositoryScope(
        repo: closed,
        cueText: cueText,
        child: MaterialApp(
          locale: const Locale('tr'),
          supportedLocales: appSupportedLocales,
          localizationsDelegates: appLocalizationsDelegates,
          home: LibraryScreen(repo: closed, cueText: cueText),
        ),
      ),
    );
    expect(find.textContaining('Kapalı · Bu kurs'), findsNothing);
    expect(find.textContaining('GİTAR · REFERANS'), findsOneWidget);
  });

  testWidgets('Turkish onboarding uses translated claims and controls', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('tr'),
        supportedLocales: appSupportedLocales,
        localizationsDelegates: appLocalizationsDelegates,
        home: OnboardingScreen(
          repo: repo,
          store: InMemoryOnboardingStore(),
          onFinished: () {},
        ),
      ),
    );
    expect(find.text('Gitarı çalarak öğren.'), findsOneWidget);
    // YENİ-20: tek perde; son düğme ve sensör bölümü aynı ekranda.
    expect(find.text('Başlat'), findsOneWidget);
    expect(find.text('Hangi izni isteyeceğiz?'), findsOneWidget);
  });

  testWidgets('every live catalog title has a Turkish display label', (
    tester,
  ) async {
    late List<String> missing;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('tr'),
        supportedLocales: appSupportedLocales,
        localizationsDelegates: appLocalizationsDelegates,
        home: Builder(
          builder: (context) {
            // catalogName binds a Turkish label to the exact English source
            // name, so the real displayName is passed (a sentinel never
            // matches). "Vibrato" is the one reviewed label identical in TR.
            final names = <String, String>{
              for (final discipline in repo.disciplines)
                if (discipline.status == 'live') ...<String, String>{
                  discipline.id: discipline.displayName,
                  for (final course in discipline.courses) ...<String, String>{
                    course.id: course.displayName,
                    for (final lesson in course.lessons)
                      lesson.id: lesson.displayName,
                  },
                },
            };
            missing = names.entries
                .where(
                  (e) =>
                      e.key != 'voice.foundations.vibrato' &&
                      catalogName(context, e.key, e.value) == e.value,
                )
                .map((e) => e.key)
                .toList();
            return const SizedBox();
          },
        ),
      ),
    );
    expect(missing, isEmpty);
  });

  testWidgets('Turkish course route shows translated lesson titles', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(375, 812);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final discipline = repo.disciplines.firstWhere((d) => d.id == 'guitar');
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('tr'),
        supportedLocales: appSupportedLocales,
        localizationsDelegates: appLocalizationsDelegates,
        home: CourseScreenRoute(
          discipline: discipline,
          course: discipline.courses.first,
        ),
      ),
    );
    expect(find.text('GİTAR'), findsOneWidget);
    // The heading is the short course title, not its description.
    expect(
      tester.widget<Text>(find.byKey(const Key('course-title'))).data,
      'Temeller',
    );
    expect(find.text('Kamera ve alan'), findsOneWidget);
    expect(find.textContaining('BAŞLANGIÇ'), findsOneWidget);
    expect(find.textContaining('DK'), findsWidgets);
    expect(find.textContaining('Alanını hazırla'), findsOneWidget);
    expect(find.textContaining('Set up your space'), findsNothing);
    final rowCopy = tester
        .widgetList<RichText>(find.byType(RichText))
        .map((widget) => widget.text.toPlainText())
        .join(' ');
    expect(rowCopy, contains('Kalçanın altı ölçülmez'));
    expect(rowCopy, isNot(contains('Nothing below your hips')));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Turkish instrument detail shows its course in Turkish', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(375, 812);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final discipline = repo.disciplines.firstWhere((d) => d.id == 'guitar');
    await tester.pumpWidget(
      ContentRepositoryScope(
        repo: repo,
        cueText: cueText,
        child: MaterialApp(
          locale: const Locale('tr'),
          supportedLocales: appSupportedLocales,
          localizationsDelegates: appLocalizationsDelegates,
          home: InstrumentScreenRoute(discipline: discipline),
        ),
      ),
    );
    expect(find.text('KURSLAR'), findsOneWidget);
    expect(find.textContaining('Alanını hazırla'), findsOneWidget);
    expect(find.text('Gerçekte neyi ölçüyoruz'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Turkish posture page explains itself and leads to the lesson', (
    tester,
  ) async {
    final discipline = repo.disciplines.firstWhere((d) => d.id == 'guitar');
    final lesson = discipline.courses.first.lessons.firstWhere(
      (l) => l.kind == LessonKind.scored,
    );
    await tester.pumpWidget(
      ContentRepositoryScope(
        repo: repo,
        cueText: cueText,
        child: MaterialApp(
          locale: const Locale('tr'),
          supportedLocales: appSupportedLocales,
          localizationsDelegates: appLocalizationsDelegates,
          home: LessonScoredScreenRoute(
            discipline: discipline,
            lesson: lesson,
            hue: InstrumentHues.of(discipline.id),
          ),
        ),
      ),
    );
    expect(find.text('BU SAYFA HAKKINDA'), findsOneWidget);
    expect(find.textContaining('gitar eğitmeni'), findsOneWidget);
    expect(find.textContaining('burada hiçbir şey ölçülmez'), findsOneWidget);
    expect(find.text('Oturuş dersini aç'), findsOneWidget);
    expect(find.text('Kurulum denetimini başlat'), findsNothing);
    expect(find.text('Open the sitting lesson'), findsNothing);
  });

  test(
    'all live authored limits and lesson gates match their English source',
    () {
      final entries = <MapEntry<String, String>>[];
      for (final discipline in repo.disciplines.where(
        (d) => d.status == 'live',
      )) {
        for (var i = 0; i < discipline.measured.length; i++) {
          entries.add(
            MapEntry('${discipline.id}.measured.$i', discipline.measured[i]),
          );
        }
        for (var i = 0; i < discipline.notMeasured.length; i++) {
          entries.add(
            MapEntry(
              '${discipline.id}.notMeasured.$i',
              discipline.notMeasured[i],
            ),
          );
        }
        for (var i = 0; i < discipline.outOfScopeDerived.length; i++) {
          entries.add(
            MapEntry(
              '${discipline.id}.outOfScopeDerived.$i',
              discipline.outOfScopeDerived[i],
            ),
          );
        }
        for (final lesson in discipline.lessons) {
          for (final field in <(String, String?)>[
            ('lockedReason', lesson.lockedReason),
            ('demoOnlyReason', lesson.demoOnlyReason),
            ('blockedBy', lesson.blockedBy),
            ('unblockedBy', lesson.unblockedBy),
            ('ifItStaysBlocked', lesson.ifBlockedStaysBlocked),
          ]) {
            if (field.$2 != null && field.$2!.isNotEmpty) {
              entries.add(MapEntry('${lesson.id}.${field.$1}', field.$2!));
            }
          }
        }
      }
      // OST-016 (2.0): library.json carries guitar only; this was 67 with
      // voice and piano (44 entries fewer). The Turkish copy for the removed instruments
      // stays in the catalog for 2.x; the piano hand-limits copy is still
      // checked below against test-only sources.
      // YENI-19: the 3 guitar "coming soon" entries are gone (23 -> 20).
      expect(entries.length, 20);
      expect(
        repo.disciplines
            .where((d) => d.status == 'live')
            .map((d) => d.id)
            .toList(),
        <String>['guitar'],
      );
      expect(
        entries
            .where(
              (entry) => !hasCurrentTurkishCatalogCopy(entry.key, entry.value),
            )
            .map((entry) => entry.key),
        isEmpty,
      );
      expect(
        hasCurrentTurkishCatalogCopy(
          entries.first.key,
          '${entries.first.value} changed',
        ),
        isFalse,
      );
    },
  );

  testWidgets('catalog translation stays on TR locale and exact source', (
    tester,
  ) async {
    final source = repo.disciplines
        .firstWhere((discipline) => discipline.id == 'guitar')
        .notMeasured[0];
    const key = 'guitar.notMeasured.0';
    Widget page(Locale locale, String text) => MaterialApp(
      locale: locale,
      supportedLocales: appSupportedLocales,
      localizationsDelegates: appLocalizationsDelegates,
      home: Builder(
        builder: (context) => Text(catalogCopy(context, key, text)),
      ),
    );

    await tester.pumpWidget(page(const Locale('en'), source));
    // O2-095: one plain sentence stands for the long research note.
    expect(find.text(source), findsNothing);
    expect(find.textContaining('only 15.3%'), findsOneWidget);
    await tester.pumpWidget(page(const Locale('tr'), source));
    expect(find.textContaining('yalnız %15,3'), findsOneWidget);
    await tester.pumpWidget(page(const Locale('tr'), '$source changed'));
    expect(find.text('$source changed'), findsOneWidget);
  });

  testWidgets(
    'piano hand limits state the actual model and app boundary in Turkish',
    (tester) async {
      tester.view.physicalSize = const Size(375, 812);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      // OST-016: piano is not in the shipped library.json any more; its
      // hand-limits Turkish copy stays in `lib/` for 2.x and stays checked,
      // bound to the exact English sources in the test-only repository.
      final closed = (await tester.runAsync(loadRepoWithClosedInstruments))!;
      final discipline = closed.disciplines.firstWhere((d) => d.id == 'piano');
      final lesson = discipline.lessons.firstWhere(
        (l) => l.id == 'piano.foundations.hands_and_wrists',
      );
      expect(
        hasCurrentTurkishCatalogCopy(
          'piano.instrumentSpecificGap',
          discipline.instrumentSpecificGap,
        ),
        isTrue,
      );
      Widget wrapped(Widget home) => MaterialApp(
        locale: const Locale('tr'),
        supportedLocales: appSupportedLocales,
        localizationsDelegates: appLocalizationsDelegates,
        home: home,
      );
      await tester.pumpWidget(
        wrapped(
          LessonLockedScreenRoute(
            discipline: discipline,
            lesson: lesson,
            hue: InstrumentHues.of(discipline.id),
          ),
        ),
      );
      final reason = tester
          .widget<Text>(find.byKey(const Key('locked-reason')))
          .data!;
      final unlock = tester
          .widget<Text>(find.byKey(const Key('locked-what-would-open-it')))
          .data!;
      expect(reason, contains('bilekleri ve kaba işaret'));
      expect(reason, contains('canlı bir el biçimi ölçümü'));
      expect(unlock, contains('gösterilmedi'));
      expect(reason, isNot(contains('yalnız vücut eklemleri')));

      await tester.pumpWidget(
        wrapped(
          ReviewScreenRoute(
            disciplineId: discipline.id,
            disciplineName: discipline.displayName,
            lessonId: discipline.lessons.first.id,
            lessonName: discipline.lessons.first.displayName,
            instrumentGap: discipline.instrumentSpecificGap,
            onDone: () {},
            summary: const SessionSummary(
              elapsedSeconds: 30,
              sampleCount: 100,
              outCount: 10,
            ),
          ),
        ),
      );
      expect(
        find.textContaining('Ostinato’da canlı el biçimi ölçümü'),
        findsOneWidget,
      );
      expect(
        find.textContaining('We have no hand or finger landmarks'),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Turkish locked and demonstration details explain their limits', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(375, 812);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final discipline = repo.disciplines.firstWhere((d) => d.id == 'guitar');
    final lessons = discipline.courses.first.lessons;
    Widget wrapped(Widget home) => MaterialApp(
      locale: const Locale('tr'),
      supportedLocales: appSupportedLocales,
      localizationsDelegates: appLocalizationsDelegates,
      home: home,
    );
    final locked = lessons.firstWhere((l) => l.id.endsWith('foot_support'));
    await tester.pumpWidget(
      wrapped(
        LessonLockedScreenRoute(
          discipline: discipline,
          lesson: locked,
          hue: InstrumentHues.of(discipline.id),
        ),
      ),
    );
    expect(find.textContaining('Kalçanın altı ölçülmez'), findsOneWidget);
    expect(find.textContaining('Bacakları gerçekten kadraja'), findsOneWidget);
    expect(tester.takeException(), isNull);

    final demo = lessons.firstWhere((l) => l.id.endsWith('.arms'));
    await tester.pumpWidget(
      wrapped(
        LessonDemoScreenRoute(
          discipline: discipline,
          lesson: demo,
          hue: InstrumentHues.of(discipline.id),
        ),
      ),
    );
    expect(
      find.textContaining('Kendi dirsek açın gösterilmez'),
      findsOneWidget,
    );
    expect(find.textContaining('39–105° arasında'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
