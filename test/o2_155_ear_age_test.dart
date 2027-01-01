// O2-155: the one yes/no question on age, asked in the voice course and in the
// ear course, once for both. Without a yes a sung ear lesson is its on-screen
// version: nothing on the page asks for singing, no lesson is lost, and a test
// can still be passed. None of this looks at the switch of the voice course.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/account_connection.dart';
import 'package:ostinato/app/account_data_directory.dart';
import 'package:ostinato/app/age_gate_store.dart';
import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/design/ostinato_theme.dart'
    show ostinatoAppBuilder;
import 'package:ostinato/app/drill/drill_copy.dart';
import 'package:ostinato/app/drill/drill_generator.dart';
import 'package:ostinato/app/drill/drill_screen.dart';
import 'package:ostinato/app/opening_copy.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';
import 'package:ostinato/app/practice/loop/v1_course_copy.dart';
import 'package:ostinato/app/practice/loop/v1_lesson_reader_screen.dart';
import 'package:ostinato/app/screens/settings_screen.dart';
import 'package:ostinato/app/test_flow/test_flow_copy.dart';
import 'package:ostinato/app/test_flow/test_flow_screen.dart';
import 'package:ostinato/app/test_flow/test_flow_store.dart';
import 'package:ostinato/app/voice/ear_singing.dart';
import 'package:ostinato/app/voice/voice_copy.dart';
import 'package:ostinato/app/voice/voice_gate.dart';
import 'package:ostinato/app/voice/voice_state.dart';
import 'package:ostinato/app/voice/voice_store.dart';
import 'package:ostinato/app/voice/voice_rules.dart';

import 'support/ear_singing_rig.dart';
import 'support/largest_text.dart';
import 'support/overflow_rig.dart' show loadRealFonts;
import 'support/practice_host.dart';

final List<V1Lesson> _ear = [
  for (final f in Directory('content/v1/ear').listSync().whereType<File>())
    if (f.path.endsWith('.json'))
      V1Lesson.fromJson(jsonDecode(f.readAsStringSync())),
]..sort((a, b) => a.id.compareTo(b.id));

V1Lesson _lesson(String id) => _ear.singleWhere((l) => l.id == id);
final List<V1Lesson> _sung = _ear.where(isSungEarLesson).toList();

V1CourseLesson _course(V1Lesson l) {
  final (availability, reason) = V1CourseCatalog.classify(l);
  return V1CourseLesson(
    lesson: l,
    availability: availability,
    reason: reason,
    unitId: l.id.substring(0, l.id.lastIndexOf('-')),
  );
}

/// Any word of singing at all; written apart from the rule of the app.
final _singing = RegExp(
  r'\b(sing(s|ing)?|sang|sung|hum(s|ming)?)\b|\bbreath|\bvoice|\bthroat|'
  r'comfortabl|strain|own octave',
  caseSensitive: false,
);

final class _Checks implements V1LessonChecks {
  final Map<String, V1LessonCheck> checks = {};
  int writes = 0;
  @override
  Future<Map<String, V1LessonCheck>> load() async => Map.of(checks);
  @override
  Future<V1LessonCheck> record(
    String lessonId,
    V1CheckEvidence evidence, {
    DateTime? at,
  }) async {
    writes++;
    return checks[lessonId] = mergeLessonCheck(
      checks[lessonId],
      V1LessonCheck(
        lessonId: lessonId,
        evidence: evidence,
        at: DateTime.utc(2026),
      ),
    );
  }
}

final class _Flow implements TestFlowProgress {
  final Map<int, TestSectionResult> parts = {};
  @override
  Future<Map<int, TestSectionResult>> load(String lessonId) async =>
      Map.of(parts);
  @override
  Future<TestSectionResult> record(
    String lessonId,
    int index, {
    required bool passed,
    DateTime? at,
  }) async => parts[index] = TestSectionResult(
    index: index,
    passed: passed,
    at: DateTime.utc(2026),
  );
}

const _card = Key('ear-age');
const _question = Key('ear-age-question');
const _yes = Key('ear-age-yes');
const _no = Key('ear-age-no');
const _undo = Key('ear-age-undo');
const _under = Key('ear-age-under');

/// A page of its own at every call, not the last one with new values.
Widget _fresh(Widget page, {String locale = 'en'}) => KeyedSubtree(
  key: UniqueKey(),
  child: practiceHost(page, locale: locale),
);

Future<void> _open(
  WidgetTester tester,
  V1Lesson lesson,
  EarSinging Function() singing, {
  _Checks? checks,
  _Flow? flow,
  V1LessonCheck? existing,
  bool settle = true,
}) async {
  tester.view.physicalSize = const Size(900, 4000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    _fresh(
      V1LessonReaderScreen(
        lesson: _course(lesson),
        checks: checks ?? _Checks(),
        testFlow: flow ?? _Flow(),
        existing: existing,
        earSinging: singing,
      ),
    ),
  );
  settle ? await tester.pumpAndSettle() : await tester.pump();
}

/// What the page says, without the name of the lesson and the age question.
List<String> _said(WidgetTester tester, V1Lesson lesson) {
  final inCard = find
      .descendant(of: find.byKey(_card), matching: find.byType(Text))
      .evaluate()
      .toSet();
  return [
    for (final e in find.byType(Text).evaluate())
      if (!inCard.contains(e))
        if ((e.widget as Text).data case final said?)
          if (said != lesson.title.en) said,
  ];
}

Future<void> _tap(WidgetTester tester, Key key) async {
  await tester.ensureVisible(find.byKey(key));
  await tester.pump();
  await tester.tap(find.byKey(key));
  await tester.pumpAndSettle();
}

void main() {
  test('every ear lesson that asks for singing is under the age rule', () {
    // Found by its words, so a new sung lesson shows up here by itself.
    final asks = [
      for (final l in _ear)
        if (_singing.hasMatch(
          [
            l.title.en,
            l.goal.en,
            l.practice.task.en,
            for (final t in l.selfCheck) t.en,
            for (final s in l.practice.sections) ...[
              s.title.en,
              for (final t in s.items) t.en,
            ],
          ].join('\n'),
        ))
          l.id,
    ];
    expect([for (final l in _sung) l.id], asks);
    expect(_sung, hasLength(17), reason: 'a sung lesson came or went');
    for (final l in _sung) {
      final way = l.practice.sections.isEmpty
          ? _course(l).drillReady && supportsDrill(l.practice.anyDrill!)
          : l.practice.sections.any((s) => s.required);
      expect(way, isTrue, reason: '${l.id}: no way through without singing');
      for (final s in l.practice.sections) {
        if (s.kind == V1SectionKind.selfCheck) {
          expect(s.required, isFalse, reason: '${l.id} ${s.title.en}');
        }
      }
    }
  });

  test('the rule does not look at the switch of the voice course', () {
    for (final path in [
      'lib/app/voice/ear_singing.dart',
      'lib/app/voice/voice_age.dart',
      'lib/app/voice/voice_gate.dart',
      'lib/app/voice/voice_store.dart',
    ]) {
      final code = File(path)
          .readAsLinesSync()
          .where((line) => !line.trimLeft().startsWith('//'))
          .join('\n');
      expect(code, isNot(contains('ostinatoVoice')), reason: path);
    }
  });

  for (final (name, state) in [
    ('not answered', const VoiceState()),
    ('no', const VoiceState(adult: false)),
  ]) {
    testWidgets('$name: no page of the course asks for singing', (
      tester,
    ) async {
      for (final l in _sung) {
        await _open(tester, l, EarSingingRig(kept: state).call);
        expect(
          find.byKey(state.adult == null ? _question : _under),
          findsOneWidget,
          reason: l.id,
        );
        for (final said in _said(tester, l)) {
          expect(_singing.hasMatch(said), isFalse, reason: '${l.id}: $said');
        }
        expect(find.byType(CheckboxListTile), findsNothing, reason: l.id);
        expect(find.byKey(const Key('v1-reader-mark-done')), findsNothing);
        final way = l.practice.sections.isEmpty ? 'drill' : 'test-flow';
        expect(find.byKey(Key('v1-reader-$way')), findsOneWidget);
      }
    });
  }

  testWidgets('yes: every page says all it said before the question', (
    tester,
  ) async {
    for (final l in _sung) {
      await _open(tester, l, adultSings);
      expect(find.byKey(_card), findsNothing, reason: l.id);
      final said = _said(tester, l);
      expect(said, contains(l.goal.en), reason: l.id);
      expect(said, contains(l.practice.task.en), reason: l.id);
      for (final point in l.explanation) {
        expect(said, contains('• ${point.en}'), reason: l.id);
      }
      expect(said, containsAll([for (final t in l.selfCheck) t.en]));
    }
  });

  testWidgets('a lesson without singing never asks', (tester) async {
    for (final l in _ear.where((l) => !isSungEarLesson(l)).take(3)) {
      await _open(tester, l, () => fail('${l.id} asked for the age'));
      expect(find.byKey(_card), findsNothing);
      expect(find.text(l.goal.en), findsOneWidget);
    }
  });

  testWidgets('yes and no work at once; a no can be taken back', (
    tester,
  ) async {
    final rig = EarSingingRig();
    final l = _lesson('ear-s1-m02-04');
    await _open(tester, l, rig.call);
    expect(find.text('Are you 18 or older?'), findsOneWidget);
    expect(find.text(l.practice.task.en), findsNothing);

    await _tap(tester, _no);
    expect(rig.kept.adult, isFalse);
    expect(find.byKey(_under), findsOneWidget);
    expect(find.text(DrillCopy.bannerReadyDrillOnly.$1), findsOneWidget);

    await _tap(tester, _undo);
    expect(rig.kept.adult, isNull);
    expect(find.byKey(_question), findsOneWidget);

    await _tap(tester, _yes);
    expect(rig.kept.adult, isTrue);
    expect(find.byKey(_card), findsNothing);
    expect(find.text(l.practice.task.en), findsOneWidget);
    expect(find.text(DrillCopy.bannerSingingAlternative.$1), findsOneWidget);

    // The next lesson does not ask again.
    await _open(tester, _lesson('ear-s1-m02-05'), rig.call);
    expect(find.byKey(_card), findsNothing);
  });

  testWidgets('not answered: the on-screen version saves the lesson', (
    tester,
  ) async {
    for (final id in ['ear-s2-m06-03', 'ear-s2-m06-06', 'ear-s2-m06-07']) {
      final l = _lesson(id);
      final checks = _Checks();
      await _open(tester, l, EarSingingRig().call, checks: checks);
      await _tap(tester, const Key('v1-reader-drill'));
      final session = tester
          .state<DrillScreenState>(find.byType(DrillScreen))
          .session;
      while (!session.finished) {
        await _tap(tester, Key('drill-option-${session.current.answer}'));
        await _tap(tester, const Key('drill-next'));
      }
      for (final said in _said(tester, l)) {
        expect(_singing.hasMatch(said), isFalse, reason: '$id: $said');
      }
      await _tap(tester, const Key('drill-back'));
      expect(checks.checks[id]!.evidence, V1CheckEvidence.drillPass);
      for (final said in _said(tester, l)) {
        expect(_singing.hasMatch(said), isFalse, reason: '$id: $said');
      }
    }
  });

  testWidgets('a test shows no sung part and is passed without it', (
    tester,
  ) async {
    for (final l in _sung.where((l) => l.practice.sections.isNotEmpty)) {
      final flow = _Flow();
      final parts = l.practice.sections;
      final sungPart = parts.indexWhere((p) => !p.required);
      // All that decides is passed; a sung part was ticked before there was a
      // question.
      for (final (i, p) in parts.indexed) {
        if (p.required || i == sungPart) {
          await flow.record(l.id, i, passed: true);
        }
      }
      await _open(tester, l, EarSingingRig().call, flow: flow);
      expect(find.text(TestFlowCopy.intro.$1), findsOneWidget);
      await _tap(tester, const Key('v1-reader-test-flow'));
      for (final (i, p) in parts.indexed) {
        expect(
          find.byKey(Key('test-flow-part-$i')),
          p.required ? findsOneWidget : findsNothing,
          reason: '${l.id} ${p.title.en}',
        );
      }
      // Nothing is left to do.
      expect(find.byKey(const Key('test-flow-continue')), findsNothing);

      await _open(tester, l, adultSings, flow: flow);
      await _tap(tester, const Key('v1-reader-test-flow'));
      for (var i = 0; i < parts.length; i++) {
        expect(find.byKey(Key('test-flow-part-$i')), findsOneWidget);
      }
      // What was ticked before the question existed is still there.
      expect(
        tester.widget<Text>(find.byKey(Key('test-flow-status-$sungPart'))).data,
        TestFlowCopy.partSelfDone.$1,
      );
    }
  });

  testWidgets('without a yes the last deciding part passes the test', (
    tester,
  ) async {
    for (final l in _sung.where((l) => l.practice.sections.isNotEmpty)) {
      final flow = _Flow();
      final checks = _Checks();
      final needed = [
        for (final (i, p) in l.practice.sections.indexed)
          if (p.required) i,
      ];
      for (final i in needed.skip(1)) {
        await flow.record(l.id, i, passed: true);
      }
      tester.view.physicalSize = const Size(900, 4000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final singing = EarSingingRig(kept: const VoiceState(adult: false))();
      addTearDown(singing.dispose);
      await singing.start();
      await tester.pumpWidget(
        _fresh(
          TestFlowScreen(
            lesson: l,
            store: flow,
            checks: checks,
            earSinging: singing,
            runPart: (_, part) async => part.required,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(checks.checks, isEmpty);
      await _tap(tester, const Key('test-flow-continue'));
      expect(checks.checks[l.id]!.evidence, V1CheckEvidence.testPass);
    }
  });

  testWidgets('another account on the same page is asked for itself', (
    tester,
  ) async {
    final a = EarSingingRig(kept: const VoiceState(adult: true));
    final b = EarSingingRig();
    final rigs = [a, b].iterator;
    final l = _lesson('ear-s1-m02-04');
    final page = V1LessonReaderScreen(
      lesson: _course(l),
      checks: _Checks(),
      earSinging: () => (rigs..moveNext()).current.call(),
    );
    for (final (user, asked) in [('a', false), ('a', false), ('b', true)]) {
      await tester.pumpWidget(
        AccountScope(
          connection: null,
          currentUserId: user,
          child: practiceHost(page),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(_question), asked ? findsOneWidget : findsNothing);
      expect(
        find.text(l.practice.task.en),
        asked ? findsNothing : findsOneWidget,
      );
    }
  });

  testWidgets('a sung lesson finished in 1.0.2 stays finished', (tester) async {
    final l = _lesson('ear-s1-m02-04');
    final checks = _Checks();
    final done = V1LessonCheck(
      lessonId: l.id,
      evidence: V1CheckEvidence.selfReport,
      at: DateTime.utc(2026),
    );
    for (final state in [const VoiceState(), const VoiceState(adult: false)]) {
      await _open(
        tester,
        l,
        EarSingingRig(kept: state).call,
        checks: checks,
        existing: done,
      );
      expect(
        tester.widget<Text>(find.byKey(const Key('v1-reader-status'))).data,
        V1CourseCopy.readerDoneSelf.$1,
      );
      expect(find.byType(CheckboxListTile), findsNothing);
    }
    expect(checks.writes, 0);
  });

  group('start without a network', () {
    Future<bool?> never() => Completer<bool?>().future;
    final l = _lesson('ear-s1-m02-04');

    testWidgets('a kept yes counts at once', (tester) async {
      final rig = EarSingingRig(
        kept: const VoiceState(adult: true),
        account: never,
      );
      await _open(tester, l, rig.call, settle: false);
      await tester.pump();
      expect(find.text(l.practice.task.en), findsOneWidget);
      expect(rig.writes, 0);
    });

    testWidgets('a kept younger age is not asked again', (tester) async {
      final rig = EarSingingRig(
        kept: const VoiceState(adult: true, younger: true),
        account: never,
      );
      await _open(tester, l, rig.call, settle: false);
      await tester.pump();
      expect(find.byKey(_under), findsOneWidget);
      expect(find.byKey(_undo), findsNothing);
      expect(find.text(l.practice.task.en), findsNothing);
    });

    testWidgets('not answered: closed, and the question comes', (tester) async {
      final rig = EarSingingRig(account: never);
      await _open(tester, l, rig.call, settle: false);
      await tester.pump();
      expect(find.byKey(_question), findsNothing);
      expect(find.text(l.practice.task.en), findsNothing);
      expect(find.byKey(const Key('v1-reader-drill')), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
      expect(find.byKey(_question), findsOneWidget);
      await _tap(tester, _yes);
      expect(find.text(l.practice.task.en), findsOneWidget);
    });

    testWidgets('leaving before the account answers is quiet', (tester) async {
      final rig = EarSingingRig(account: never);
      await _open(tester, l, rig.call, settle: false);
      await tester.pumpWidget(const SizedBox());
      expect(tester.takeException(), isNull);
    });
  });

  group('what the account knows', () {
    final l = _lesson('ear-s1-m02-04');

    testWidgets('younger: no question, no tap over it, kept', (tester) async {
      final rig = EarSingingRig(
        kept: const VoiceState(adult: true),
        account: () async => false,
      );
      await _open(tester, l, rig.call);
      expect(find.byKey(_under), findsOneWidget);
      expect(find.byKey(_undo), findsNothing);
      expect(find.text(l.practice.task.en), findsNothing);
      expect(rig.kept.younger, isTrue);
    });

    testWidgets('younger, told after a no: the undo cannot take it back', (
      tester,
    ) async {
      final account = Completer<bool?>();
      final rig = EarSingingRig(account: () => account.future);
      await _open(tester, l, rig.call, settle: false);
      await tester.pump(const Duration(seconds: 2));
      await _tap(tester, _no);
      expect(find.byKey(_undo), findsOneWidget);
      account.complete(false);
      await tester.pumpAndSettle();
      expect(find.byKey(_undo), findsNothing);
      expect(find.byKey(_under), findsOneWidget);
      expect(rig.kept.younger, isTrue);
    });

    testWidgets('younger, told while the test is open: its sung parts go', (
      tester,
    ) async {
      final account = Completer<bool?>();
      final rig = EarSingingRig(
        kept: const VoiceState(adult: true),
        account: () => account.future,
      );
      final test = _lesson('ear-s2-test');
      final sungPart = test.practice.sections.indexWhere((p) => !p.required);
      await _open(tester, test, rig.call);
      await _tap(tester, const Key('v1-reader-test-flow'));
      expect(find.byKey(Key('test-flow-part-$sungPart')), findsOneWidget);
      account.complete(false);
      await tester.pumpAndSettle();
      expect(find.byKey(Key('test-flow-part-$sungPart')), findsNothing);
    });

    testWidgets('an adult is not asked', (tester) async {
      final rig = EarSingingRig(account: () async => true);
      await _open(tester, l, rig.call);
      expect(find.byKey(_card), findsNothing);
      expect(find.text(l.practice.task.en), findsOneWidget);
      expect((rig.kept.adult, rig.kept.younger), (true, false));
      // Nothing new to keep: the second visit writes nothing.
      final writes = rig.writes;
      await _open(tester, l, rig.call);
      expect(rig.writes, writes);
    });

    testWidgets('a device held for a younger person: closed, not kept', (
      tester,
    ) async {
      final rig = EarSingingRig(
        kept: const VoiceState(adult: true),
        restricted: true,
      );
      await _open(tester, l, rig.call);
      expect(find.byKey(_under), findsOneWidget);
      expect(rig.writes, 0);
    });
  });

  testWidgets('an answer that cannot be read or kept opens no singing', (
    tester,
  ) async {
    final l = _lesson('ear-s1-m02-04');
    EarSinging broken({required bool reads}) => EarSinging(
      load: () async =>
          reads ? const VoiceState() : throw const VoiceStoreUnreadable(),
      update: (_) async => throw const FileSystemException('full'),
      accountAdult: () async => null,
      restricted: () async => false,
    );
    await _open(tester, l, () => broken(reads: false));
    expect(find.text(VoiceCopy.unreadable.$1), findsOneWidget);
    expect(find.text(l.practice.task.en), findsNothing);

    await _open(tester, l, () => broken(reads: true));
    await _tap(tester, _yes);
    expect(find.text(VoiceCopy.unreadable.$1), findsOneWidget);
    expect(find.text(l.practice.task.en), findsNothing);
    expect(find.byKey(const Key('v1-reader-drill')), findsOneWidget);
  });

  group('on the disk', () {
    late Directory root;
    setUp(() => root = Directory.systemTemp.createTempSync('ear_age'));
    tearDown(() => root.deleteSync(recursive: true));
    const user = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
    VoiceStore store([String? account]) =>
        VoiceStore(directoryProvider: () async => root, accountUserId: account);
    Future<EarSinging> ear([String? account]) async {
      final s = store(account);
      final singing = EarSinging(
        load: s.load,
        update: s.update,
        accountAdult: () async => null,
        restricted: () async => false,
      );
      await singing.start();
      addTearDown(singing.dispose);
      return singing;
    }

    VoiceGateStep voice(VoiceState s) => voiceGate(
      s,
      const VoiceTaskRules(lessonId: 'voc-s1-m02-01'),
      DateTime(2026, 12, 26, 12),
      accountAdult: null,
      stopSignalsPassed: true,
    ).step;

    test('the app keeps it in the folder of the account', () async {
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      const channel = MethodChannel('plugins.flutter.io/path_provider');
      messenger.setMockMethodCallHandler(channel, (_) async => root.path);
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      EarSinging of(String? id) {
        final singing = EarSinging.of(
          AccountScope(
            connection: null,
            currentUserId: id,
            child: const SizedBox(),
          ),
        );
        addTearDown(singing.dispose);
        return singing;
      }

      var singing = of(user);
      await singing.start();
      expect(singing.asks, isTrue);
      await singing.answer(adult: true);
      expect((await store(user).load()).adult, isTrue);
      singing = of(null);
      await singing.start();
      expect((singing.asks, singing.allowed), (true, false));

      // "Under 13" was once the answer on this device.
      await AgeGateStore(directory: root).markBlocked();
      singing = of(user);
      await singing.start();
      expect((singing.allowed, singing.underAge), (false, true));
    });

    test('one answer counts in both courses, in both directions', () async {
      var singing = await ear();
      expect((singing.asks, singing.allowed), (true, false));
      expect(voice(await store().load()), VoiceGateStep.askAge);
      await singing.answer(adult: true);
      expect(voice(await store().load()), VoiceGateStep.intro);

      // The voice course writes the same field.
      await store().update((s) => s.copyWith(adult: false));
      singing = await ear();
      expect((singing.asks, singing.underAge), (false, true));
      expect(voice(await store().load()), VoiceGateStep.underAge);
    });

    test('"Reset my progress" deletes the answer, and says so', () async {
      await (await ear()).answer(adult: true);
      await ProgressResetSettingCard.resetDevice(
        null,
        directoryProvider: () async => root,
      );
      expect(File('${root.path}/${VoiceStore.fileName}').existsSync(), isFalse);
      expect((await ear()).asks, isTrue);

      expect(OpeningCopy.resetAgeToo(voice: false), VoiceCopy.resetAgeToo);
      expect(OpeningCopy.resetAgeToo(voice: true), isNull);
      expect(OpeningCopy.progressReset(voice: true).$1, contains('age answer'));
    });

    test('"Reset my progress" deletes a "no" too: it is asked again', () async {
      await (await ear()).answer(adult: false);
      expect((await ear()).underAge, isTrue);
      await ProgressResetSettingCard.resetDevice(
        null,
        directoryProvider: () async => root,
      );
      final singing = await ear();
      expect((singing.asks, singing.underAge), (true, false));
    });

    test('the removal of the account deletes its answer', () async {
      await (await ear(user)).answer(adult: true);
      expect((await ear(user)).allowed, isTrue);
      // The answer of one account is not the answer of another person.
      expect((await ear()).asks, isTrue);
      await deleteAccountData(root, user);
      expect(accountDataDirectory(root, user).existsSync(), isFalse);
    });
  });

  group('large text and screen reader', () {
    setUpAll(loadRealFonts);

    for (final locale in ['en', 'tr']) {
      for (final (name, state) in [
        ('question', const VoiceState()),
        ('younger', const VoiceState(younger: true)),
      ]) {
        testWidgets('$locale $name at the largest text on a small phone', (
          tester,
        ) async {
          tester.view.physicalSize = const Size(320, 568);
          tester.view.devicePixelRatio = 1;
          tester.platformDispatcher.textScaleFactorTestValue = iosLargestText;
          addTearDown(tester.view.reset);
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          for (final id in ['ear-s1-m02-04', 'ear-s2-test']) {
            await tester.pumpWidget(
              _fresh(
                // The app's own builder: its shapes follow the phone's text.
                Builder(
                  builder: (context) => ostinatoAppBuilder(
                    context,
                    V1LessonReaderScreen(
                      lesson: _course(_lesson(id)),
                      checks: _Checks(),
                      testFlow: _Flow(),
                      earSinging: EarSingingRig(kept: state).call,
                    ),
                  ),
                ),
                locale: locale,
              ),
            );
            await tester.pumpAndSettle();
            expect(await faultsToTheEnd(tester), isEmpty, reason: id);
            if (state.adult == null && !state.younger) {
              tester
                  .state<ScrollableState>(find.byType(Scrollable).first)
                  .position
                  .jumpTo(0);
              await tester.pumpAndSettle();
              await tester.scrollUntilVisible(find.byKey(_no), 200);
              await _tap(tester, _no);
              expect(find.byKey(_undo), findsOneWidget);
              // What the answer means begins on the visible part of the page.
              expect(
                tester.getTopLeft(find.byKey(_under)).dy,
                inInclusiveRange(0, 568),
                reason: id,
              );
              expect(largestTextFaults(tester), isEmpty, reason: id);
            }
            expect(tester.takeException(), isNull);
          }
        });
      }
    }

    testWidgets('the question, its buttons and the answer are read out', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await _open(tester, _lesson('ear-s1-m02-04'), EarSingingRig().call);
      expect(find.bySemanticsLabel('Are you 18 or older?'), findsOneWidget);
      for (final (key, label) in [(_yes, 'Yes'), (_no, 'No')]) {
        expect(
          tester.getSemantics(find.byKey(key)),
          isSemantics(label: label, isButton: true, hasTapAction: true),
        );
      }
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));

      Matcher live() => isSemantics(isLiveRegion: true);
      await _tap(tester, _no);
      expect(tester.getSemantics(find.byKey(_under)), live());
      await _tap(tester, _undo);
      await _tap(tester, _yes);
      // The changed banner is what the reader says after a yes.
      final banner = find.text(DrillCopy.bannerSingingAlternative.$1);
      expect(tester.getSemantics(banner), live());
      handle.dispose();
    });
  });
}
