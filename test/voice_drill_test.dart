// O2-158: the on-screen questions of the voice course, on the real Rust round
// and verdict. A wrong answer that is less careful than the right one never
// passes a round, whatever the score.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_rust_bridge/flutter_rust_bridge_for_generated.dart'
    show ExternalLibrary;
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_message_ids.dart';
import 'package:ostinato/app/app_translation_catalog.dart';
import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';
import 'package:ostinato/app/practice/loop/v1_lesson_reader_screen.dart';
import 'package:ostinato/app/retention/weekly_goal.dart';
import 'package:ostinato/app/retention/weekly_goal_store.dart';
import 'package:ostinato/app/voice/voice_copy.dart';
import 'package:ostinato/app/voice/voice_drill.dart';
import 'package:ostinato/app/voice/voice_drill_copy.dart';
import 'package:ostinato/app/voice/voice_drill_screen.dart';
import 'package:ostinato/app/voice/voice_parts_screen.dart';
import 'package:ostinato/app/voice/voice_rules.dart';
import 'package:ostinato/app/voice/voice_session.dart' show VoiceOutcome;
import 'package:ostinato/app/voice/voice_task.dart';
import 'package:ostinato/app/voice/voice_task_screen.dart';
import 'package:ostinato/app/voice/voice_tone.dart';
import 'package:ostinato/src/rust/api.dart';
import 'package:ostinato/src/rust/frb_generated.dart';

import 'support/pump_until.dart';
import 'support/voice_screen_rig.dart';

final _lessons = <V1Lesson>[
  for (final f
      in Directory('content/v1/voc').listSync().whereType<File>().toList()
        ..sort((a, b) => a.path.compareTo(b.path)))
    if (f.path.endsWith('.json'))
      voiceLesson(f.uri.pathSegments.last.replaceAll('.json', '')),
].where((l) => l.practice.drill != null).toList();

const _bridge = RustVoiceDrill();

Finder k(String key) => find.byKey(Key(key));

Future<void> tap(WidgetTester t, String key) async {
  await t.ensureVisible(k(key));
  await t.pump();
  await t.tap(k(key));
  await t.pump();
  await t.pump();
}

Future<List<List<int>>> rightOf(V1Lesson l, int seed) async => [
  for (final r in (await _bridge.verdict(
    l.practice.drill!,
    seed,
    1,
    const [],
  )).right)
    [for (final i in r) i.toInt()],
];

/// Opens the screen behind a button, so that what it pops can be read.
Future<List<bool?>> open(WidgetTester t, V1Lesson lesson, int seed) async {
  final popped = <bool?>[];
  await t.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () async => popped.add(
            await Navigator.of(context).push<bool>(
              MaterialPageRoute(
                builder: (_) => VoiceDrillScreen(
                  lesson: lesson,
                  seed: seed,
                  port: (_) => null,
                ),
              ),
            ),
          ),
          child: const Text('open'),
        ),
      ),
    ),
  );
  await t.tap(find.text('open'));
  await t.pumpAndSettle();
  return popped;
}

Future<void> answer(
  WidgetTester t,
  VoiceDrillQuestion q,
  List<int> places,
) async {
  for (final i in places) {
    await tap(t, 'voice-drill-option-$i');
  }
  if (q.reply != VoiceDrillReply.one) await tap(t, 'voice-drill-check');
  expect(k('voice-drill-feedback'), findsOneWidget);
  await tap(t, 'voice-drill-next');
}

void main() {
  setUpAll(() async {
    final ext = Platform.isMacOS ? 'dylib' : 'so';
    final os = Platform.isMacOS ? 'macos' : 'linux';
    await RustLib.init(
      externalLibrary: ExternalLibrary.open(
        '${Directory.current.path}/build/native_assets/$os/'
        'libostinato_native.$ext',
      ),
    );
  });
  tearDownAll(RustLib.dispose);

  test('the course has 19 lessons with questions', () {
    expect(_lessons, hasLength(19));
  });

  for (final lesson in _lessons) {
    testWidgets('${lesson.id}: every question can be read and answered', (
      t,
    ) async {
      for (final seed in [1, 2]) {
        final questions = await _bridge.round(lesson.practice.drill!, seed);
        expect(questions, hasLength(lesson.practice.drill!.count));
        final right = await rightOf(lesson, seed);
        final popped = await open(t, lesson, seed);
        for (final (i, q) in questions.indexed) {
          expect(k('voice-drill-prompt'), findsOneWidget);
          expect(
            q.sound.isNotEmpty ? k('voice-drill-play-question') : k('none'),
            q.sound.isNotEmpty ? findsOneWidget : findsNothing,
          );
          await answer(t, q, right[i]);
        }
        expect(t.takeException(), isNull);
        expect(find.text(VoiceDrillCopy.passed.$1), findsOneWidget);
        await tap(t, 'voice-drill-back');
        await t.pumpAndSettle();
        expect(popped, [true]);
      }
    });
  }

  // OST-099: both screens on a small phone with text at twice its size.
  for (final language in ['en', 'tr']) {
    Future<void> show(WidgetTester t, Widget screen) async {
      t.view.physicalSize = const Size(360, 640);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        MaterialApp(
          locale: Locale(language),
          supportedLocales: const [Locale('en'), Locale('tr')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(2)),
            child: child!,
          ),
          home: screen,
        ),
      );
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    }

    testWidgets('$language: every question fits at double text size', (
      t,
    ) async {
      for (final lesson in _lessons) {
        await show(
          t,
          VoiceDrillScreen(
            key: ValueKey(lesson.id),
            lesson: lesson,
            seed: 1,
            port: (_) => null,
          ),
        );
        final right = await rightOf(lesson, 1);
        final questions = await _bridge.round(lesson.practice.drill!, 1);
        for (final (i, q) in questions.indexed) {
          await answer(t, q, right[i]);
          expect(t.takeException(), isNull, reason: '${lesson.id} $i');
        }
        expect(k('voice-drill-back'), findsOneWidget);
      }
    });

    testWidgets('$language: the parts of a test fit at double text size', (
      t,
    ) async {
      for (final id in ['voc-s1-test', 'voc-s4-m19-20', 'voc-s4-m19-21']) {
        var kept = voiceReady;
        await show(
          t,
          VoicePartsScreen(
            key: ValueKey(id),
            lesson: voiceLesson(id),
            stopSignalsPassed: true,
            update: (change) async => kept = change(kept),
            loadPiece: (id) async => voiceLesson(id),
          ),
        );
        final list = find.byType(Scrollable).first;
        await t.drag(list, const Offset(0, -4000));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull, reason: id);
      }
    });
  }

  test('a lesson text quotes the answer buttons as they are written', () {
    Map<String, dynamic> messages(String tag) => {
      for (final suffix in ['', '.voc'])
        if (File('assets/l10n/$tag$suffix.json').existsSync())
          ...(jsonDecode(
                File('assets/l10n/$tag$suffix.json').readAsStringSync(),
              )['messages']
              as Map<String, dynamic>),
    };
    final buttons = {
      for (final o in VoiceDrillCopy.options.values) o.$1.toLowerCase(): o,
    };
    final quoted = RegExp('“([^”]+)”');
    final wrong = <String>[];
    var found = 0;
    void walk(Object? node, void Function(String en, String tr) see) {
      if (node case {'en': final String en, 'tr': final String tr}) {
        see(en, tr);
      } else if (node is Map) {
        for (final v in node.values) {
          walk(v, see);
        }
      } else if (node is List) {
        for (final v in node) {
          walk(v, see);
        }
      }
    }

    final catalogs = {for (final t in supportedLanguageTags) t: messages(t)};
    for (final lesson in _lessons) {
      final json = jsonDecode(
        File('content/v1/voc/${lesson.id}.json').readAsStringSync(),
      );
      walk(json, (en, tr) {
        for (final m in quoted.allMatches(en)) {
          final button = buttons[m[1]!.toLowerCase()];
          if (button == null) continue;
          found++;
          for (final MapEntry(key: tag, value: words) in catalogs.entries) {
            final text = words[appMessageIds[(en, tr)]] as String;
            final label = words[appMessageIds[button]] as String;
            if (!text.toLowerCase().contains(label.toLowerCase())) {
              wrong.add('$tag ${lesson.id}: "$label" not in "$text"');
            }
          }
        }
      });
    }
    expect(found, greaterThan(8));
    expect(wrong, isEmpty);
  });

  // The rest day of the weekly goal is offered to somebody with voice practice.
  testWidgets('a finished set is voice practice for the weekly goal', (
    t,
  ) async {
    const channel = MethodChannel('plugins.flutter.io/path_provider');
    final dir = Directory.systemTemp.createTempSync('voice_drill_goal');
    final messenger = t.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (_) async => dir.path);
    addTearDown(() {
      messenger.setMockMethodCallHandler(channel, null);
      dir.deleteSync(recursive: true);
    });
    final lesson = voiceLesson(kVoiceBeforeFirstHum);
    final questions = await _bridge.round(lesson.practice.drill!, 1);
    final right = await rightOf(lesson, 1);
    final before = WeeklyGoalStore.revision.value;
    await open(t, lesson, 1);
    for (final (i, q) in questions.indexed) {
      await answer(t, q, right[i]);
    }
    await pumpUntilTrue(
      t,
      () => WeeklyGoalStore.revision.value > before,
      'the weekly goal is written',
    );
    final file = File('${dir.path}/${WeeklyGoalStore.fileName}');
    final data = WeeklyGoalData.fromJson(
      jsonDecode(file.readAsStringSync()) as Map<String, dynamic>,
    );
    expect(data.entries.single.course, PracticeCourse.voice);
    expect(WeeklyGoalStore().evaluate(data).practisesVoice, isTrue);
  });

  testWidgets('one less careful answer fails the round and is explained', (
    t,
  ) async {
    final lesson = voiceLesson(kVoiceBeforeFirstHum);
    final drill = lesson.practice.drill!;
    final needs = voiceDrillNeeds(lesson);
    final questions = await _bridge.round(drill, 1);
    final right = await rightOf(lesson, 1);
    // One wrong answer is enough for the score, so only the care decides.
    List<List<int>>? careless;
    for (var q = 0; q < questions.length && careless == null; q++) {
      for (var o = 0; o < questions[q].options.length; o++) {
        final given = [...right]..[q] = [o];
        final v = await _bridge.verdict(drill, 1, needs, given);
        if (v.askAgain.isNotEmpty) careless = given;
      }
    }
    expect(careless, isNotNull);
    final popped = await open(t, lesson, 1);
    for (final (i, q) in questions.indexed) {
      await answer(t, q, careless![i]);
    }
    expect(find.text('7 of 8 correct. Passing needs 7.'), findsOneWidget);
    expect(find.text(VoiceDrillCopy.passed.$1), findsNothing);
    expect(k('voice-drill-less-careful'), findsOneWidget);
    await tap(t, 'voice-drill-new-set');
    await t.pump();
    expect(find.text('Question 1 of 8'), findsOneWidget);
    await t.tap(find.byType(BackButton));
    await t.pumpAndSettle();
    expect(popped, [false]);
  });

  test('no single answer passes the first safety round', () async {
    final lesson = voiceLesson(kVoiceBeforeFirstHum);
    final drill = lesson.practice.drill!;
    for (var seed = 0; seed < 50; seed++) {
      final questions = await _bridge.round(drill, seed);
      final words = {for (final q in questions) ...q.options};
      for (final word in words) {
        final v = await _bridge.verdict(drill, seed, voiceDrillNeeds(lesson), [
          for (final q in questions)
            [q.options.contains(word) ? q.options.indexOf(word) : 0],
        ]);
        expect(v.passed, isFalse, reason: '$seed $word');
      }
    }
  });

  test('question sounds are finite, not silent and never clip', () async {
    for (final lesson in _lessons) {
      for (final q in await _bridge.round(lesson.practice.drill!, 3)) {
        for (final tones in [q.sound, ...q.optionSounds]) {
          if (tones.isEmpty) continue;
          final wave = renderVoiceMix(
            voiceDrillSound(tones),
            sampleRate: 44100,
          );
          final peak = wave.fold<double>(
            0,
            (m, x) => x.abs() > m ? x.abs() : m,
          );
          expect(peak, inInclusiveRange(.05, 1), reason: lesson.id);
        }
      }
    }
  });

  test('a written line reads as notes, ties and the asked place', () {
    expect(voiceSpotLine('3:h-4:e ‸ 5'), '3 – 4♪ ‸ 5');
  });

  group('lesson page', () {
    Future<_Checks> page(
      WidgetTester t,
      String id, {
      required bool? drill,
      VoiceOutcome? sung,
      List<VoiceOutcome>? visits,
    }) async {
      t.view.physicalSize = const Size(800, 5000);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final checks = _Checks();
      final lesson = V1CourseCatalog([
        voiceLesson(id),
      ], course: 'voc').lessons.single;
      await t.pumpWidget(
        MaterialApp(
          home: V1LessonReaderScreen(
            lesson: lesson,
            checks: checks,
            voiceDrillScreen: (_) async => drill,
            voiceScreen: (_, _) async => visits?.removeAt(0) ?? sung,
          ),
        ),
      );
      await t.pump();
      return checks;
    }

    bool canMark(WidgetTester t) =>
        t.widget<FilledButton>(k('v1-reader-mark-done')).onPressed != null;

    Future<void> tickAll(WidgetTester t) async {
      final n = t.widgetList(find.byType(CheckboxListTile)).length;
      for (var i = 0; i < n; i++) {
        await tap(t, 'v1-reader-check-$i');
      }
    }

    testWidgets('ticking the list never stands in for the questions', (
      t,
    ) async {
      final checks = await page(t, kVoiceBeforeFirstHum, drill: false);
      expect(find.text(VoiceDrillCopy.banner.$1), findsOneWidget);
      await tickAll(t);
      expect(canMark(t), isFalse);
      await tap(t, 'v1-reader-drill');
      expect(canMark(t), isFalse);
      expect(checks.saved, isNull);
    });

    testWidgets('a passed round completes a lesson of questions only', (
      t,
    ) async {
      final checks = await page(t, kVoiceBeforeFirstHum, drill: true);
      await tap(t, 'v1-reader-drill');
      expect(checks.saved, V1CheckEvidence.drillPass);
    });

    testWidgets('questions and a plan list are both needed', (t) async {
      final checks = await page(t, 'voc-s3-m11-11', drill: true);
      await tap(t, 'v1-reader-drill');
      expect(checks.saved, isNull);
      expect(canMark(t), isFalse);
      await tickAll(t);
      expect(canMark(t), isTrue);
    });

    testWidgets('questions and singing are both needed', (t) async {
      final checks = await page(t, 'voc-s1-m02-01', drill: true);
      expect(VoiceTask.of(voiceLesson('voc-s1-m02-01')), isNotNull);
      await tickAll(t);
      await tap(t, 'v1-reader-drill');
      expect(canMark(t), isFalse);
      expect(k('v1-reader-voice-first'), findsOneWidget);
      expect(checks.saved, isNull);
    });

    // O2-156-READ: "Go on without singing" leaves out the singing only.
    for (final id in ['voc-s2-m09-10', 'voc-s1-m02-01']) {
      testWidgets('$id: without singing the questions are still asked', (
        t,
      ) async {
        final checks = await page(
          t,
          id,
          drill: true,
          sung: VoiceOutcome.withoutSinging,
        );
        await tap(t, 'v1-reader-voice');
        expect(checks.saved, isNull);
        expect(k('v1-reader-drill-first'), findsOneWidget);
        expect(k('v1-reader-voice-first'), findsNothing);
        await tap(t, 'v1-reader-drill');
        expect(checks.saved, V1CheckEvidence.selfReport);
      });

      testWidgets('$id: a failed round completes nothing', (t) async {
        final checks = await page(
          t,
          id,
          drill: false,
          sung: VoiceOutcome.withoutSinging,
        );
        await tap(t, 'v1-reader-voice');
        await tap(t, 'v1-reader-drill');
        expect(checks.saved, isNull);
      });

      testWidgets('$id: the questions first, then without singing', (t) async {
        final checks = await page(
          t,
          id,
          drill: true,
          sung: VoiceOutcome.withoutSinging,
        );
        await tap(t, 'v1-reader-drill');
        expect(checks.saved, isNull);
        await tap(t, 'v1-reader-voice');
        expect(checks.saved, V1CheckEvidence.selfReport);
      });
    }

    testWidgets('sung after all: the list is asked again', (t) async {
      final checks = await page(
        t,
        'voc-s2-m09-10',
        drill: true,
        visits: [VoiceOutcome.withoutSinging, VoiceOutcome.sung],
      );
      await tap(t, 'v1-reader-voice');
      await tap(t, 'v1-reader-voice');
      await tap(t, 'v1-reader-drill');
      expect(checks.saved, isNull);
      expect(canMark(t), isFalse);
      await tickAll(t);
      expect(canMark(t), isTrue);
    });

    testWidgets('a save that fails leaves the way open', (t) async {
      final checks = await page(
        t,
        'voc-s2-m09-10',
        drill: true,
        sung: VoiceOutcome.withoutSinging,
      );
      checks.fails = true;
      await tap(t, 'v1-reader-voice');
      expect(k('v1-reader-voice-first'), findsNothing);
      await tap(t, 'v1-reader-drill');
      expect(checks.saved, isNull);
      expect(k('v1-reader-voice-first'), findsOneWidget);
      checks.fails = false;
      await tap(t, 'v1-reader-voice');
      expect(checks.saved, V1CheckEvidence.selfReport);
      expect(checks.times, 1);
    });

    testWidgets('the voice screen names the questions that are left', (
      t,
    ) async {
      for (final left in [true, false]) {
        await t.pumpWidget(const SizedBox());
        final r = VoiceScreenRig('voc-s2-m09-10');
        await t.pumpWidget(
          MaterialApp(
            home: VoiceTaskScreen(
              task: r.session.task,
              stopSignalsPassed: true,
              questionsLeft: left,
              session: r.session,
              port: (_) => null,
            ),
          ),
        );
        await t.pumpAndSettle();
        await t.scrollUntilVisible(k('voice-without-note'), 200);
        expect(
          t.widget<Text>(k('voice-without-note')).data,
          (left ? VoiceCopy.withoutNoteQuestions : VoiceCopy.withoutNote).$1,
        );
      }
    });

    testWidgets('a sung lesson without questions is done without singing', (
      t,
    ) async {
      final checks = await page(
        t,
        'voc-s1-m04-06',
        drill: null,
        sung: VoiceOutcome.withoutSinging,
      );
      await tap(t, 'v1-reader-voice');
      expect(checks.saved, V1CheckEvidence.selfReport);
    });
  });
}

final class _Checks implements V1LessonChecks {
  V1CheckEvidence? saved;
  bool fails = false;
  int times = 0;

  @override
  Future<Map<String, V1LessonCheck>> load() async => const {};

  @override
  Future<V1LessonCheck> record(
    String lessonId,
    V1CheckEvidence evidence, {
    DateTime? at,
  }) async {
    if (fails) throw const FileSystemException('full');
    times++;
    saved = evidence;
    return V1LessonCheck(lessonId: lessonId, evidence: evidence, at: voiceNoon);
  }
}
