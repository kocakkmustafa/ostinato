import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_translation_catalog.dart';
import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/onboarding_store.dart';
import 'package:ostinato/app/ostinato_release_policy.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';
import 'package:ostinato/app/practice/loop/v1_lesson_reader_screen.dart';
import 'package:ostinato/app/trial_build.dart';
import 'package:ostinato/app/voice/voice_rules.dart';

import '../tool/course_trial/panel.dart';
import 'integration_host/support/host_platform.dart';

const _define = 'OSTINATO_COURSE_TRIAL';

Set<String> _filesWith(String text) {
  final r = Process.runSync('git', ['grep', '--untracked', '-lF', text]);
  expect(r.exitCode, lessThan(2), reason: '${r.stderr}');
  return const LineSplitter().convert(r.stdout as String).toSet();
}

/// Runs `trial_build.dart` as the compiler of a build with [defines] sees it.
String _trialIn(List<String> defines) {
  final dir = Directory.systemTemp.createTempSync('ostinato_trial_');
  addTearDown(() => dir.deleteSync(recursive: true));
  final source = File('lib/app/trial_build.dart').absolute.uri;
  final main = File('${dir.path}/main.dart')
    ..writeAsStringSync(
      "import '$source';\nvoid main() => print(ostinatoTrialBuild);\n",
    );
  final r = Process.runSync('dart', [...defines, main.path]);
  expect(r.exitCode, 0, reason: '${r.stderr}');
  return (r.stdout as String).trim();
}

class _Disk extends CachingAssetBundle {
  final asked = <String>{};

  @override
  Future<ByteData> load(String key) async {
    asked.add(key);
    return ByteData.sublistView(await File(key).readAsBytes());
  }
}

Future<V1CourseCatalog> _fromFolder(String course) async => V1CourseCatalog([
  for (final f in Directory('content/v1/$course').listSync().whereType<File>())
    if (f.path.endsWith('.json'))
      V1Lesson.fromJson(jsonDecode(f.readAsStringSync())),
], course: course);

/// O2-155: the desk gets a way into every course, the users only into the open
/// ones.
void main() {
  group('never in a store build', () {
    test('a release build ignores the define', () {
      const on = '-D$_define=true';
      // The positive twin: in a debug or profile build the same line opens it.
      expect(_trialIn([on]), 'true');
      expect(_trialIn([on, '-Ddart.vm.product=true']), 'false');
      expect(_trialIn([]), 'false');
      expect(ostinatoTrialBuild, isFalse);
    });

    test('no workflow, native file or product script names it', () {
      expect(_filesWith(_define), {
        'docs/release/FEATURE-INVENTORY-2.0.md',
        'lib/app/trial_build.dart',
        'test/course_trial_test.dart',
        'tool/desk/desk.py',
      });
      expect(_filesWith('ostinatoTrialBuild'), {
        'lib/app/midi/midi_keyboard_host.dart',
        'lib/app/trial_build.dart',
        'test/course_trial_test.dart',
        'tool/course_trial/app.dart',
      });
      expect(_filesWith('course_trial/').where((f) => f.startsWith('lib/')), {
        'lib/app/trial_build.dart',
      }, reason: 'only a comment; nothing in lib imports the way in');
      expect(
        File('tool/course_trial/app.dart').readAsStringSync(),
        contains('if (!ostinatoTrialBuild) return production.main();'),
      );
      expect(_filesWith('trialCourseCatalogs = '), {
        'lib/app/app_translation_catalog.dart',
        'test/course_trial_test.dart',
        'tool/course_trial/app.dart',
      }, reason: 'empty in the app, filled only behind that line');
      expect(AppTranslationsDelegate.trialCourseCatalogs, isEmpty);
    });

    test('the piano stays closed and its lessons out of the package', () {
      expect(ostinatoOpenInstruments, {'guitar', 'voice'});
      expect(ostinatoPianoAvailable, isFalse);
      expect(ostinatoMidiKeyboardAvailable, isFalse);
      final spec = File('pubspec.yaml').readAsStringSync();
      expect(spec, isNot(contains('content/v1/pno/')));
      expect(spec, isNot(contains('.pno.json')));
      // The positive twin of both patterns.
      for (final course in ['ear', 'voc']) {
        expect(spec, contains('content/v1/$course/'));
        expect(spec, contains('.$course.json'));
      }
    });
  });

  test('the words of the closed course load only when handed in', () async {
    addTearDown(() => AppTranslationsDelegate.trialCourseCatalogs = const {});
    for (final courses in [
      const <String>{},
      const {'pno'},
    ]) {
      AppTranslationsDelegate.trialCourseCatalogs = courses;
      final disk = _Disk();
      final words = await AppTranslationsDelegate(
        bundle: disk,
      ).load(const Locale('de'));
      expect(disk.asked, contains('assets/l10n/de.ear.json'));
      // The voice course is open: its words are always there.
      for (final (course, there) in [
        ('voc', true),
        ('pno', courses.isNotEmpty),
      ]) {
        final file = 'assets/l10n/de.$course.json';
        final own = jsonDecode(File(file).readAsStringSync()) as Map;
        // A text of the closed course alone: some stand in both files.
        final other = course == 'pno'
            ? (jsonDecode(File('assets/l10n/de.voc.json').readAsStringSync())
                      as Map)['messages']
                  as Map
            : const <String, Object?>{};
        final id = (own['messages'] as Map).keys.cast<String>().firstWhere(
          (k) => !other.containsKey(k),
        );
        expect(disk.asked.contains(file), there, reason: file);
        expect(words.messages.containsKey(id), isFalse);
        expect(words.courseMessages!.containsKey(id), there, reason: file);
      }
    }
  });

  group('in the real app', () {
    useFreshInstall();

    testWidgets('the button leads to a sung and a piano lesson', (t) async {
      t.view.physicalSize = const Size(420, 900);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final sent = <String>[];
      const virtual = MethodChannel(
        'com.yulalab.ostinato/debug_virtual_keyboard',
      );
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(virtual, (
        call,
      ) async {
        final bytes = (call.arguments as Map?)?['bytes'];
        sent.add('${call.method}${bytes ?? ''}');
        return call.method == 'send' ? 1 : null;
      });
      addTearDown(
        () => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          virtual,
          null,
        ),
      );
      Future<void> pass(Duration time) async {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 5)),
        );
        await t.pump(time);
      }

      Future<void> until(Finder f) async {
        for (var i = 0; i < 400 && f.evaluate().isEmpty; i++) {
          await pass(const Duration(milliseconds: 50));
        }
        expect(f, findsWidgets);
        await pass(const Duration(milliseconds: 400));
      }

      final courses = (await t.runAsync(
        () async => {
          for (final c in ['voc', 'pno']) c: await _fromFolder(c),
        },
      ))!;
      await t.runAsync(() => const FileOnboardingStore().markComplete());
      await t.runAsync(bootOnHost);
      await showTrialPanel(wait: pass, course: (c) async => courses[c]!);
      await until(find.byKey(const Key('trial-panel')));

      Future<void> openList() async {
        await t.tap(find.byKey(const Key('trial-panel')));
        await pass(const Duration(milliseconds: 50));
        await t.tap(find.byKey(const Key('trial-lessons')));
        await until(find.byKey(const Key('trial-signals')));
      }

      Future<void> openLesson(String id, String part) async {
        final row = find.byKey(Key('trial-$id'));
        await t.scrollUntilVisible(
          row,
          600,
          maxScrolls: 200,
          scrollable: find.descendant(
            of: find.byType(TrialLessons),
            matching: find.byType(Scrollable),
          ),
        );
        await t.tap(row);
        await until(find.byType(V1LessonReaderScreen));
        await t.scrollUntilVisible(
          find.byKey(Key(part)),
          200,
          scrollable: find
              .descendant(
                of: find.byType(V1LessonReaderScreen),
                matching: find.byType(Scrollable),
              )
              .first,
        );
      }

      await openList();
      await t.tap(find.byKey(const Key('trial-signals')));
      await until(find.text('The lesson about stop signals counts as passed'));
      // Not in runAsync: the page's own read may still wait for a frame.
      Map<String, V1LessonCheck>? checks;
      unawaited(V1LessonCheckStore().load().then((c) => checks = c));
      for (var i = 0; i < 400 && checks == null; i++) {
        await pass(const Duration(milliseconds: 20));
      }
      expect(
        checks?[kVoiceBeforeFirstHum]?.evidence,
        V1CheckEvidence.drillPass,
      );
      await openLesson('voc-s1-m02-03', 'v1-reader-voice');
      // The button stays above every page.
      expect(find.byKey(const Key('trial-panel')).hitTestable(), findsOne);
      Navigator.of(t.element(find.byType(V1LessonReaderScreen))).pop();
      for (var i = 0; i < 6; i++) {
        await pass(const Duration(milliseconds: 200));
      }
      await openLesson('pno-s1-m02-02', 'v1-reader-piano');

      await t.tap(find.byKey(const Key('trial-panel')));
      await pass(const Duration(milliseconds: 50));
      await t.tap(find.byKey(const Key('trial-keyboard')));
      await until(find.byKey(const Key('trial-key-60')));
      await t.tap(find.byKey(const Key('trial-key-60')));
      await until(find.text('60 played'));
      expect(sent, ['plug', 'send[144, 60, 80]', 'send[128, 60, 0]']);
      await t.tap(find.byKey(const Key('trial-hide')));
      await pass(const Duration(milliseconds: 50));
      expect(find.byKey(const Key('trial-panel')), findsNothing);
      await pass(const Duration(seconds: 21));
      expect(find.byKey(const Key('trial-panel')), findsOne);
      expect(t.takeException(), isNull);
    });
  });
}
