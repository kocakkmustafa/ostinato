// OST-178: the weekly goal sheet offers "Voice rest day today" and its note
// ONLY while a live voice course exists in the library data. 2.0 ships guitar
// only (OST-016), so the button and the note must not appear there; the
// recording path (`recordVoiceRestDay`) and the strings stay in `lib/` for
// 2.x and are exercised here through a TEST-ONLY repository that has a live
// `voice` entry (`support/closed_instruments_fixture.dart`).
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/content.dart';
import 'package:ostinato/app/cue_text.dart';
import 'package:ostinato/app/design/app_scope.dart';
import 'package:ostinato/app/retention/weekly_goal.dart';
import 'package:ostinato/app/retention/weekly_goal_card.dart';
import 'package:ostinato/app/retention/weekly_goal_store.dart';

import 'support/closed_instruments_fixture.dart';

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
  late ContentRepository shippedRepo;
  late ContentRepository voiceRepo;
  late CueTextResolver cueText;
  const offset = Duration(hours: 3);

  WeeklyGoalStore store() => WeeklyGoalStore(
    directoryProvider: () async => root,
    clock: () => LocalInstant(utcNow, offset),
  );

  setUpAll(() async {
    shippedRepo = await ContentRepository.load();
    voiceRepo = await loadRepoWithClosedInstruments();
    cueText = await CueTextResolver.load();
  });

  setUp(() async {
    root = await Directory.systemTemp.createTemp('weekly_goal_voice_rest_');
    // Monday 2026-11-02 10:00 in UTC+3.
    utcNow = DateTime.utc(2026, 11, 2, 7);
  });

  tearDown(() async {
    if (await root.exists()) await root.delete(recursive: true);
  });

  Widget card({ContentRepository? repo}) {
    final Widget app = MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: WeeklyGoalCard(storeFactory: (_) => store()),
        ),
      ),
    );
    if (repo == null) return app;
    return ContentRepositoryScope(repo: repo, cueText: cueText, child: app);
  }

  /// Opens the goal sheet and proves the sheet is really up (so "absent"
  /// below can never be a vacuous pass on a sheet that did not open).
  Future<void> openSheet(WidgetTester tester) async {
    await settle(tester, find.byKey(const Key('weekly-goal-card')));
    await tester.tap(find.byKey(const Key('weekly-goal-settings')));
    await tester.pumpAndSettle();
    expect(find.text('Sessions per week'), findsOneWidget);
    expect(find.byKey(const Key('weekly-goal-option-3')), findsOneWidget);
  }

  testWidgets('shipped library has no live voice: no rest button, no note', (
    tester,
  ) async {
    expect(
      shippedRepo.disciplines.where(
        (d) => d.id == 'voice' && d.status == 'live',
      ),
      isEmpty,
      reason: 'precondition: 2.0 data has no live voice course',
    );
    await tester.pumpWidget(card(repo: shippedRepo));
    await openSheet(tester);

    expect(find.byKey(_restButton), findsNothing);
    expect(find.text(_restLabel), findsNothing);
    expect(find.textContaining(_restNote), findsNothing);
  });

  testWidgets('no content scope at all: no rest button, no note', (
    tester,
  ) async {
    await tester.pumpWidget(card());
    await openSheet(tester);

    expect(find.byKey(_restButton), findsNothing);
    expect(find.textContaining(_restNote), findsNothing);
  });

  testWidgets('live voice in the fixture: button and note show, tap records', (
    tester,
  ) async {
    expect(
      voiceRepo.disciplines.where((d) => d.id == 'voice' && d.status == 'live'),
      hasLength(1),
      reason: 'precondition: the fixture carries a live voice course',
    );
    await tester.pumpWidget(card(repo: voiceRepo));
    await openSheet(tester);

    expect(find.byKey(_restButton), findsOneWidget);
    expect(find.text(_restLabel), findsOneWidget);
    expect(find.textContaining(_restNote), findsOneWidget);

    await tester.tap(find.byKey(_restButton));
    await tester.pumpAndSettle();
    expect(find.byKey(_restButton), findsNothing, reason: 'sheet closed');

    // The write needs the real event loop AND pumps in the test zone: poll the
    // stored file with a synchronous existence check (no store call: the
    // store serialises its operations, so reading it here would wait on the
    // very write that needs the next pump) — bounded, condition-driven.
    final file = File('${root.path}/${WeeklyGoalStore.fileName}');
    for (var i = 0; i < 3000 && !file.existsSync(); i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
      await tester.pump();
    }
    expect(file.existsSync(), isTrue, reason: 'the rest day was never written');
    await settle(tester, find.text('Saved for today.'));
    // Read the file directly: the card reloads through the store after every
    // write, and that reload also needs pumps, so a store read from inside
    // `runAsync` here would wait on it forever.
    final data = WeeklyGoalData.fromJson(
      jsonDecode(file.readAsStringSync()) as Map<String, dynamic>,
    );
    final status = store().evaluate(data);
    expect(status.restDaysCredited, 1);
    expect(status.practiceDays, 0);
    expect(data.entries, hasLength(1));
    expect(data.entries.single.kind, PracticeEntryKind.voiceRestDay);
    expect(data.entries.single.course, PracticeCourse.voice);
  });
}
