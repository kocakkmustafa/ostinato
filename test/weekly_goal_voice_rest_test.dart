// The weekly goal sheet offers "Voice rest day today" and its note only while
// the voice course is open (`ostinatoVoiceAvailable`) and only to somebody who
// has practised it: a rest day counts toward the goal. Closed today, so the
// open state is built here with `voiceOpen: true`.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_locale.dart';
import 'package:ostinato/app/app_translation_catalog.dart';
import 'package:ostinato/app/ostinato_release_policy.dart';
import 'package:ostinato/app/retention/retention_copy.dart';
import 'package:ostinato/app/retention/weekly_goal.dart';
import 'package:ostinato/app/retention/weekly_goal_card.dart';
import 'package:ostinato/app/retention/weekly_goal_store.dart';
import 'package:ostinato/app/ui_copy.dart';

import 'support/localized_widget_ready.dart';

/// File I/O completes on the real event loop; each completion then needs a
/// frame in the test zone. Condition-driven: yield to the real loop and pump
/// until [done] holds (the test timeout bounds a genuine hang).
Future<void> settle(WidgetTester tester, Finder done) async {
  for (var i = 0; i < 3000; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 1)),
    );
    await tester.pump();
    if (done.evaluate().isNotEmpty) return;
  }
}

const Key _restButton = Key('weekly-goal-voice-rest');
const String _restLabel = 'Voice rest day today';
const String _restNote = 'Voice course: a rest day never breaks the streak';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory root;
  late DateTime utcNow;
  const offset = Duration(hours: 3);

  WeeklyGoalStore store() => WeeklyGoalStore(
    directoryProvider: () async => root,
    clock: () => LocalInstant(utcNow, offset),
  );

  setUpAll(prepareRootTranslations);

  setUp(() async {
    root = await Directory.systemTemp.createTemp('weekly_goal_voice_rest_');
    // Monday 2026-11-02 10:00 in UTC+3.
    utcNow = DateTime.utc(2026, 11, 2, 7);
  });

  tearDown(() async {
    if (await root.exists()) await root.delete(recursive: true);
  });

  File goalFile() => File('${root.path}/${WeeklyGoalStore.fileName}');

  /// The learner's file before the card is shown: one practice day last week.
  void practised(PracticeCourse course) {
    final data = WeeklyGoalData(
      entries: {
        PracticeEntry(
          day: LocalDay(2026, 10, 27),
          kind: PracticeEntryKind.lessonPractice,
          course: course,
        ),
      },
    );
    goalFile().writeAsStringSync(jsonEncode(data.toJson()));
  }

  /// [voiceOpen] null: the card as the library builds it.
  Widget card({bool? voiceOpen, String lang = 'en', double scale = 1}) {
    final goal = voiceOpen == null
        ? WeeklyGoalCard(storeFactory: (_) => store())
        : WeeklyGoalCard(storeFactory: (_) => store(), voiceOpen: voiceOpen);
    return MaterialApp(
      locale: localeForLanguageTag(lang),
      supportedLocales: appSupportedLocales,
      localizationsDelegates: appLocalizationsDelegates,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      home: Scaffold(body: SingleChildScrollView(child: goal)),
    );
  }

  /// Opens the goal sheet and proves the sheet is really up (so "absent"
  /// below can never be a vacuous pass on a sheet that did not open).
  Future<void> openSheet(WidgetTester tester) async {
    await settle(tester, find.byKey(const Key('weekly-goal-card')));
    final settings = find.byKey(const Key('weekly-goal-settings'));
    await tester.ensureVisible(settings);
    await tester.tap(settings);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('weekly-goal-option-3')), findsOneWidget);
  }

  void expectNoRestDay() {
    expect(find.byKey(_restButton), findsNothing);
    expect(find.text(_restLabel), findsNothing);
    expect(find.textContaining(_restNote), findsNothing);
  }

  testWidgets('voice course closed: no rest day, also after voice practice', (
    tester,
  ) async {
    practised(PracticeCourse.voice);
    await tester.pumpWidget(card(voiceOpen: false));
    await openSheet(tester);
    expectNoRestDay();
  });

  testWidgets('the card in the library follows the switch of the course', (
    tester,
  ) async {
    expect(const WeeklyGoalCard().voiceOpen, ostinatoVoiceAvailable);
    final library = File(
      'lib/app/screens/library_screen.dart',
    ).readAsStringSync();
    expect(library, contains('WeeklyGoalCard('));
    expect(library, isNot(contains('voiceOpen')));

    practised(PracticeCourse.voice);
    await tester.pumpWidget(card());
    await openSheet(tester);
    expect(
      find.byKey(_restButton),
      ostinatoVoiceAvailable ? findsOneWidget : findsNothing,
    );
  });

  testWidgets('voice course open, only guitar practised: no rest day', (
    tester,
  ) async {
    practised(PracticeCourse.guitar);
    await tester.pumpWidget(card(voiceOpen: true));
    await openSheet(tester);
    expectNoRestDay();
  });

  testWidgets('voice course open and practised: button and note show, the tap '
      'records', (tester) async {
    practised(PracticeCourse.voice);
    await tester.pumpWidget(card(voiceOpen: true));
    await openSheet(tester);

    expect(find.byKey(_restButton), findsOneWidget);
    expect(find.text(_restLabel), findsOneWidget);
    expect(find.textContaining(_restNote), findsOneWidget);

    await tester.tap(find.byKey(_restButton));
    await tester.pumpAndSettle();
    expect(find.byKey(_restButton), findsNothing, reason: 'sheet closed');

    // The write needs the real event loop AND pumps in the test zone.
    await settle(tester, find.text('Saved for today.'));
    expect(find.text('Saved for today.'), findsOneWidget);
    // Read the file directly: the card reloads through the store after every
    // write, and that reload also needs pumps, so a store read from inside
    // `runAsync` here would wait on it forever.
    final data = WeeklyGoalData.fromJson(
      jsonDecode(goalFile().readAsStringSync()) as Map<String, dynamic>,
    );
    final status = store().evaluate(data);
    expect(status.restDaysCredited, 1);
    expect(status.practiceDays, 0);
    expect(data.entries, hasLength(2));
    final written = data.entries.last;
    expect(written.kind, PracticeEntryKind.voiceRestDay);
    expect(written.course, PracticeCourse.voice);
  });

  for (final lang in supportedLanguageTags) {
    testWidgets('largest text on a small phone: the rest day and its note are '
        'reached, nothing is cut off [$lang]', (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      practised(PracticeCourse.voice);
      await tester.pumpWidget(card(voiceOpen: true, lang: lang, scale: 2));
      await openSheet(tester);

      final sheet = tester.element(find.byKey(_restButton));
      final note = find.text(uiText(sheet, RetentionCopy.voiceRestNote));
      await tester.ensureVisible(find.byKey(_restButton));
      await tester.pumpAndSettle();
      expect(find.byKey(_restButton).hitTestable(), findsOneWidget);
      await tester.ensureVisible(note);
      await tester.pumpAndSettle();
      expect(note, findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
