// What waits for an opening (`docs/openings/README.md`): the public texts in 14
// languages fit the switches of the release policy, the waiting ones can be put
// in their place and taken back, and the app shows its own waiting texts only
// while their switch is on.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_translation_catalog.dart';
import 'package:ostinato/app/course_access.dart';
import 'package:ostinato/app/crash_report/crash_report_copy.dart';
import 'package:ostinato/app/opening_copy.dart';
import 'package:ostinato/app/ostinato_release_policy.dart';
import 'package:ostinato/app/practice/loop/practice_outcome.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/practice/loop/v1_course_copy.dart';
import 'package:ostinato/app/practice/loop/v1_lesson_reader_screen.dart';
import 'package:ostinato/app/practice/loop/v1_practice_list_screen.dart';
import 'package:ostinato/app/practice/setup/setup_profile_store.dart';
import 'package:ostinato/app/screens/settings_copy.dart';
import 'package:ostinato/app/screens/v1_home_copy.dart';
import 'package:ostinato/app/stage/other_practice_layer.dart';
import 'package:ostinato/app/sync/progress_sync.dart';
import 'package:ostinato/app/sync/progress_sync_copy.dart';
import 'package:ostinato/app/ui_copy.dart';
import 'package:ostinato/app/usage_events/usage_event_copy.dart';

import '../tool/opening_texts.dart';
import 'support/course_file_counts.dart';
import 'support/course_from_files.dart';
import 'support/practice_host.dart';

final class _NoProgress implements V1PracticeProgress {
  @override
  Future<Map<String, V1PracticeRecord>> load() async => const {};
  @override
  Future<V1PracticeRecord> recordRun(
    String lessonId,
    PracticeRunSummary summary, {
    DateTime? at,
  }) => throw UnimplementedError();
}

final class _NoChecks implements V1LessonChecks {
  @override
  Future<Map<String, V1LessonCheck>> load() async => const {};
  @override
  Future<V1LessonCheck> record(
    String lessonId,
    V1CheckEvidence evidence, {
    DateTime? at,
  }) => throw UnimplementedError();
}

/// The words of the app's own lines that need a guitar in the hand.
const List<UiCopy> _guitarLines = <UiCopy>[
  V1CourseCopy.genericTaskDone,
  V1CourseCopy.genericExplain,
  V1CourseCopy.genericPlayedThrough,
  V1CourseCopy.genericClear,
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final openings = Openings.read();
  final all = openings.constants.keys.toSet();

  group('public texts', () {
    test('fit the switches as they stand', () {
      final problems = <String>[];
      final wrong = <String>[
        for (final MapEntry(key: file, value: text)
            in openings.state(openings.openToday(), problems).entries)
          if (File(file).readAsStringSync() != text) file,
      ];
      expect(problems, isEmpty);
      expect(
        wrong,
        isEmpty,
        reason: 'run: dart run tool/opening_texts.dart --write',
      );
    });

    test('every reset answer names all that a closed voice course leaves', () {
      // The reset deletes the bar that comes back and the age answer whatever
      // else is open. The voice variants have their own list.
      for (final MapEntry(key: tag, value: texts) in openings.texts.entries) {
        final byVariant = texts['faq-15-reset']!;
        for (final MapEntry(key: variant, value: text) in byVariant.entries) {
          if (variant.contains('voice')) continue;
          expect(
            text,
            startsWith(byVariant['closed']!),
            reason: '$tag $variant',
          );
        }
      }
    });

    test('every language has every variant of every text', () {
      for (final MapEntry(key: tag, value: texts) in openings.texts.entries) {
        for (final MapEntry(key: slot, value: byVariant) in texts.entries) {
          expect(byVariant.keys.toSet(), openings.variants(slot), reason: slot);
          expect(
            byVariant.values.any((t) => t.trim() != t || t.isEmpty),
            isFalse,
            reason: '$tag $slot',
          );
        }
        expect(
          openings.texts['en']!.keys.toSet().difference(texts.keys.toSet()),
          isEmpty,
          reason: tag,
        );
      }
    });

    test('can be put in their place and taken back, letter by letter', () {
      final names = all.toList();
      for (var bits = 0; bits < 1 << names.length; bits++) {
        final on = <String>{
          for (var i = 0; i < names.length; i++)
            if (bits >> i & 1 == 1) names[i],
        };
        final problems = <String>[];
        final open = openings.state(on, problems);
        expect(problems, isEmpty);
        for (final MapEntry(key: file, value: text) in open.entries) {
          if (file.contains('/listing')) {
            final page = jsonDecode(text) as Map<String, dynamic>;
            expect(
              (page['description'] as String).length,
              lessThanOrEqualTo(4000),
              reason: '$file $on',
            );
          }
          var back = text;
          for (final tag in openingTags) {
            back = openings.fit(
              back,
              file,
              tag,
              openings.openToday(),
              problems,
            );
          }
          expect(problems, isEmpty, reason: '$on');
          expect(back, File(file).readAsStringSync(), reason: '$file $on');
        }
      }
    });

    test('a text that is missing or there twice is reported, not replaced', () {
      const file = 'docs/support/FAQ.md';
      final once = openings.texts['en']!['faq-4']!['closed']!;
      for (final (text, found) in <(String, int)>[
        ('Nothing of it.', 0),
        ('$once $once', 2),
      ]) {
        final problems = <String>[];
        final out = openings.fit(text, file, 'en', all, problems);
        expect(out, text);
        expect(problems, contains('$file: en faq-4 stands there $found times'));
      }
    });

    test('keep the lengths and spelling the stores and iOS ask for', () {
      for (final MapEntry(key: tag, value: texts) in openings.texts.entries) {
        for (final text in texts['listing-promo']!.values) {
          expect(text.length, lessThanOrEqualTo(170), reason: '$tag: $text');
        }
        for (final text in texts['listing-short']!.values) {
          expect(text.length, lessThanOrEqualTo(80), reason: '$tag: $text');
        }
        for (final text in texts['ios-microphone']!.values) {
          expect(text, isNot(matches(RegExp(r'["&<>\\]'))), reason: tag);
        }
      }
    });

    test('name the lessons that are there', () {
      final counts = {
        for (final c in ['gtr', 'ear', 'voc', 'pno']) c: courseFileCounts(c),
      };
      const variants = <String, List<String>>{
        'closed': ['gtr', 'ear'],
        'voice': ['gtr', 'ear', 'voc'],
        'piano': ['gtr', 'ear', 'pno'],
        'voice+piano': ['gtr', 'ear', 'voc', 'pno'],
      };
      for (final MapEntry(key: tag, value: texts) in openings.texts.entries) {
        for (final MapEntry(key: variant, value: courses) in variants.entries) {
          final lessons = [for (final c in courses) counts[c]!.lessons];
          final tests = [for (final c in courses) counts[c]!.tests];
          int sum(List<int> of) => of.reduce((a, b) => a + b);
          for (final slot in ['listing-count', 'listing-promo']) {
            expect(
              _numbers(texts[slot]![variant]!),
              containsAll(<int>[sum(lessons), sum(tests)]),
              reason: '$tag $slot $variant',
            );
          }
          expect(
            _numbers(texts['listing-short']![variant]!),
            containsAll(<int>[sum(lessons), sum(tests)]),
            reason: '$tag short $variant',
          );
          expect(
            _numbers(texts['listing-count']![variant]!),
            containsAll(lessons.toSet()),
            reason: '$tag $variant',
          );
          final free = [
            for (final c in courses)
              courseFileNames(c)
                  .where((n) => n.startsWith('$c-s1-'))
                  .where((n) => !levelTestFile.hasMatch(n))
                  .length,
          ];
          expect(
            _numbers(texts['listing-free']![variant]!),
            containsAll(free.toSet()),
            reason: '$tag free $variant',
          );
        }
      }
    });
  });

  group('switches', () {
    test('each short name is a switch of the release policy', () {
      final policy = File(policyPath).readAsStringSync();
      for (final constant in openings.constants.values) {
        expect(policy, contains('const bool $constant = '), reason: constant);
      }
      expect(openings.openToday(), <String>{
        if (ostinatoVoiceAvailable) 'voice',
        if (ostinatoPianoAvailable) 'piano',
        if (ostinatoProgressSyncAvailable) 'sync',
        if (ostinatoCrashReportSenderConfigured) 'crash',
        if (ostinatoUsageEventsAvailable) 'usage',
      });
    });

    // The parent path under 13 stays closed and has no switch (O2-091). A name
    // whose constant is gone counts as open, so it must not be named here: the
    // tool would write the answer of an open path.
    test('the age answer follows no switch and has only its closed text', () {
      expect(openings.constants.keys, isNot(contains('parent')));
      expect(openings.slots['faq-14']!.switches, isEmpty);
      for (final tag in openingTags) {
        expect(openings.texts[tag]!['faq-14']!.keys, ['closed'], reason: tag);
      }
    });

    test('a switch that is on, or was taken out after its opening, counts', () {
      final root = Directory.systemTemp.createTempSync('openings');
      addTearDown(() => root.deleteSync(recursive: true));
      final docs = Directory('${root.path}/$openingsPath')
        ..createSync(recursive: true);
      for (final f in Directory(openingsPath).listSync().whereType<File>()) {
        f.copySync('${docs.path}/${f.uri.pathSegments.last}');
      }
      final policy = File('${root.path}/$policyPath')
        ..createSync(recursive: true);
      final today = File(policyPath).readAsStringSync();
      String open(String constant) => today.replaceFirst(
        'const bool $constant = false;',
        'const bool $constant = true;',
      );
      final there = Openings.read(root.path);
      final was = openings.openToday();
      for (final MapEntry(key: name, value: constant)
          in openings.constants.entries) {
        policy.writeAsStringSync(open(constant));
        expect(there.openToday(), {...was, name});
        policy.writeAsStringSync(
          today.replaceFirst(RegExp('const bool $constant = \\w+;'), ''),
        );
        expect(there.openToday(), {...was, name});
      }
    });

    // Many piano lessons say that a connected keyboard lets the app judge the
    // line, and one that it can be connected "by USB or Bluetooth MIDI".
    test('the piano course opens only together with both keyboard inputs', () {
      final speaks = [
        for (final n in courseFileNames('pno'))
          if (File(
            'content/v1/pno/$n',
          ).readAsStringSync().contains(RegExp('Bluetooth|connected keyboard')))
            n,
      ];
      expect(speaks, isNotEmpty);
      // The other way round too: only the piano pages take a keyboard, and the
      // Android package asks for Bluetooth as soon as that switch is on.
      expect(
        [ostinatoMidiKeyboardAvailable, ostinatoMidiBluetoothAvailable],
        everyElement(ostinatoPianoAvailable),
        reason: '$speaks',
      );
    });

    test('a course is in the package exactly when it is open', () {
      final pubspec = File('pubspec.yaml').readAsStringSync();
      for (final course in ['gtr', 'ear', 'voc', 'pno']) {
        final open = {'gtr', 'ear', ...ostinatoOpenedCourses}.contains(course);
        expect(
          pubspec.contains('- content/v1/$course/\n'),
          open,
          reason: 'lessons of $course',
        );
        for (final tag in openingTags) {
          if (tag == 'en' || tag == 'tr') continue;
          expect(
            pubspec.contains('- path: assets/l10n/$tag.$course.json\n'),
            open,
            reason: '$tag texts of $course',
          );
        }
      }
    });

    test('a closed course is nowhere in the lists of open ones', () {
      expect(ostinatoOpenedCourses, <String>[
        if (ostinatoVoiceAvailable) 'voc',
        if (ostinatoPianoAvailable) 'pno',
      ]);
      final open = {'gtr', 'ear', ...ostinatoOpenedCourses};
      expect(ostinatoV1FreeStages.keys.toSet(), open);
      expect(AppTranslationsDelegate.shippedCourseCatalogs, open);
      expect(ProgressSync.coursesWithTests.toSet(), open);
      expect(ostinatoOpenInstruments, {
        'guitar',
        if (ostinatoVoiceAvailable) 'voice',
        if (ostinatoPianoAvailable) 'piano',
      });
    });
  });

  group('answer 18', () {
    final answers = openings.texts['en']!['faq-18']!;

    test('closed: today\'s answer, without either switch', () {
      expect(answers['closed'], startsWith('No. '));
      expect(
        answers['closed'],
        isNot(contains(CrashReportCopy.settingTitle.$1)),
      );
      final shown = File('docs/support/FAQ.md').readAsStringSync();
      expect(
        shown.contains(CrashReportCopy.settingTitle.$1),
        ostinatoCrashReportSenderConfigured,
      );
      expect(
        shown.contains(UsageEventCopy.settingTitle.$1),
        ostinatoUsageEventsAvailable,
      );
    });

    test('open: names its own switch as the app does, and only that one', () {
      for (final tag in openingTags) {
        final texts = openings.texts[tag]!['faq-18']!;
        final catalog = tag == 'tr' ? 1 : 0;
        if (tag != 'en' && tag != 'tr') continue; // the 12: o2_122
        String title(UiCopy copy) => catalog == 1 ? copy.$2 : copy.$1;
        final crash = title(CrashReportCopy.settingTitle);
        final usage = title(UsageEventCopy.settingTitle);
        expect(texts['crash'], contains('"$crash"'));
        expect(texts['crash'], isNot(contains(usage)));
        expect(texts['usage'], contains('"$usage"'));
        expect(texts['usage'], isNot(contains(crash)));
        expect(texts['crash+usage'], contains('"$crash"'));
        expect(texts['crash+usage'], contains('"$usage"'));
      }
    });
  });

  group('in the app', () {
    test('the microphone and reset texts speak of the voice course only while '
        'it is open', () {
      expect(OpeningCopy.startMicrophone(voice: false), V1HomeCopy.micBody);
      expect(OpeningCopy.startMicrophone(voice: true), V1HomeCopy.micBodyVoice);
      expect(
        OpeningCopy.settingsMicrophone(voice: false),
        SettingsCopy.micBody,
      );
      expect(
        OpeningCopy.settingsMicrophone(voice: true),
        SettingsCopy.micBodyVoice,
      );
      expect(
        OpeningCopy.progressReset(voice: false),
        SettingsCopy.progressResetBody,
      );
      expect(
        OpeningCopy.progressReset(voice: true),
        SettingsCopy.progressResetBodyVoice,
      );
      expect(
        OpeningCopy.resetEverywhere(voice: false),
        ProgressSyncCopy.resetEverywhereBody,
      );
      expect(
        OpeningCopy.resetEverywhere(voice: true),
        ProgressSyncCopy.resetEverywhereBodyVoice,
      );
      for (final now in <UiCopy>[
        OpeningCopy.startMicrophone(),
        OpeningCopy.settingsMicrophone(),
        OpeningCopy.progressReset(),
        OpeningCopy.resetEverywhere(),
      ]) {
        expect(
          now.$1.contains(RegExp('play or sing|voice course')),
          ostinatoVoiceAvailable,
          reason: now.$1,
        );
      }
    });

    test('the start and home texts say more is open only when it is', () {
      expect(OpeningCopy.welcome(opened: const []), V1HomeCopy.welcomeBody);
      expect(OpeningCopy.homeIntro(opened: const []), V1HomeCopy.homeIntro);
      for (final opened in const [
        ['voc'],
        ['pno'],
        ['voc', 'pno'],
      ]) {
        expect(OpeningCopy.welcome(opened: opened), V1HomeCopy.welcomeBodyMore);
        expect(OpeningCopy.homeIntro(opened: opened), V1HomeCopy.homeIntroMore);
      }
      expect(
        OpeningCopy.welcome().$1.contains('and more'),
        ostinatoOpenedCourses.isNotEmpty,
      );
    });

    test(
      'the screens ask for the text that fits, never for the closed one',
      () {
        const closed = [
          'V1HomeCopy.welcomeBody',
          'V1HomeCopy.homeIntro',
          'V1HomeCopy.micBody',
          'SettingsCopy.micBody',
          'SettingsCopy.progressResetBody',
          'ProgressSyncCopy.resetEverywhereBody',
          'V1CourseCopy.reasonPiano',
        ];
        const asked = [
          'OpeningCopy.welcome()',
          'OpeningCopy.homeIntro()',
          'OpeningCopy.startMicrophone()',
          'OpeningCopy.settingsMicrophone()',
          'OpeningCopy.progressReset()',
          'OpeningCopy.resetEverywhere()',
          'V1CourseCopy.reasonPianoNow()',
        ];
        final code = <String, String>{
          for (final f in Directory(
            'lib',
          ).listSync(recursive: true).whereType<File>())
            if (f.path.endsWith('.dart') &&
                !f.path.endsWith('opening_copy.dart'))
              f.path: f.readAsStringSync(),
        };
        for (final name in closed) {
          final word = RegExp('\\b${RegExp.escape(name)}\\b');
          expect(
            [
              for (final e in code.entries)
                if (word.hasMatch(e.value)) e.key,
            ],
            isEmpty,
            reason: name,
          );
        }
        for (final call in asked) {
          expect(code.values.where((s) => s.contains(call)), isNotEmpty);
        }
        expect(
          code['lib/app/stage/stage_home_screen.dart'],
          contains('openCourse: '),
        );
      },
    );

    test('a piano line without a judge says so without "in this build"', () {
      expect(
        V1CourseCopy.reasonPianoNow(piano: false),
        V1CourseCopy.reasonPiano,
      );
      expect(
        V1CourseCopy.reasonPianoNow(piano: true),
        V1CourseCopy.reasonPianoOpen,
      );
      expect(
        V1CourseCopy.reasonPianoNow(),
        ostinatoPianoAvailable
            ? V1CourseCopy.reasonPianoOpen
            : V1CourseCopy.reasonPiano,
      );
    });

    Widget layer({List<String>? courses, void Function(String)? open}) {
      const none = SizedBox.shrink();
      void nothing() {}
      return practiceHost(
        Scaffold(
          body: courses == null
              ? OtherPracticeLayer(
                  suggestion: null,
                  close: nothing,
                  openEar: nothing,
                  openTuner: nothing,
                  openCourse: open,
                )
              : OtherPracticeLayer(
                  suggestion: null,
                  close: nothing,
                  openEar: nothing,
                  openTuner: nothing,
                  openCourse: open,
                  courses: courses,
                ),
          bottomNavigationBar: none,
        ),
      );
    }

    testWidgets('"Another practice" has a row for an opened course only', (
      t,
    ) async {
      await t.pumpWidget(layer(open: (_) {}));
      expect(find.byKey(const Key('stage-instr-ear')), findsOneWidget);
      for (final (course, on) in [
        ('voc', ostinatoVoiceAvailable),
        ('pno', ostinatoPianoAvailable),
      ]) {
        expect(
          find.byKey(Key('stage-instr-$course')),
          on ? findsOneWidget : findsNothing,
        );
      }

      final opened = <String>[];
      await t.pumpWidget(layer(courses: ['voc', 'pno'], open: opened.add));
      expect(find.text(V1CourseCopy.voiceTitle.$1), findsOneWidget);
      expect(find.text(V1CourseCopy.pianoTitle.$1), findsOneWidget);
      await t.tap(find.byKey(const Key('stage-instr-voc')));
      await t.tap(find.byKey(const Key('stage-instr-pno')));
      expect(opened, ['voc', 'pno']);
    });

    testWidgets('each course list has its own title, intro and counts', (
      t,
    ) async {
      t.view.physicalSize = const Size(900, 4000);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      const titles = {
        'voc': V1CourseCopy.voiceTitle,
        'pno': V1CourseCopy.pianoTitle,
      };
      const intros = {
        'voc': V1CourseCopy.voiceIntro,
        'pno': V1CourseCopy.pianoIntro,
      };
      for (final course in titles.keys) {
        final counts = courseFileCounts(course);
        await t.pumpWidget(
          practiceHost(
            V1PracticeListScreen(
              key: ValueKey(course),
              course: course,
              catalog: Future.value(courseFromFiles(course)),
              progressFactory: (_) => _NoProgress(),
              checksFactory: (_) => _NoChecks(),
              setupStore: MemorySetupProfileStore(),
            ),
          ),
        );
        await t.pumpAndSettle();
        expect(find.text(titles[course]!.$1), findsOneWidget);
        expect(
          find.text(
            intros[course]!.$1
                .replaceAll('{v0}', '${counts.lessons}')
                .replaceAll('{v1}', '${counts.tests}'),
          ),
          findsOneWidget,
        );
        expect(find.textContaining('guitar course'), findsNothing);
      }
    });

    testWidgets('no voice or piano lesson shows the guitar self-checks', (
      t,
    ) async {
      t.view.physicalSize = const Size(900, 6000);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      for (final course in ['voc', 'pno']) {
        final without = [
          for (final l in courseFromFiles(course).lessons)
            if (l.lesson.selfCheck.isEmpty) l,
        ];
        expect(without, isNotEmpty, reason: course);
        for (final l in without) {
          await t.pumpWidget(
            practiceHost(
              V1LessonReaderScreen(
                key: ValueKey(l.id),
                lesson: l,
                checks: _NoChecks(),
              ),
            ),
          );
          await t.pumpAndSettle();
          for (final copy in _guitarLines) {
            expect(find.text(copy.$1), findsNothing, reason: l.id);
          }
        }
      }
    });
  });
}

/// The whole numbers of [text], also in Arabic or Devanagari digits.
Set<int> _numbers(String text) => <int>{
  for (final m in RegExp(r'\p{Nd}+', unicode: true).allMatches(text))
    int.parse(
      m.group(0)!.runes.map((r) {
        for (final zero in [0x30, 0x660, 0x966]) {
          if (r >= zero && r <= zero + 9) return '${r - zero}';
        }
        throw FormatException('digit', text);
      }).join(),
    ),
};
