import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/audio/audio_input_controller.dart';
import 'package:ostinato/app/practice/debug/debug_fake_mic_channel.dart';
import 'package:ostinato/app/practice/loop/practice_session_controller.dart';

import '../tool/practice_runs/runs.dart';
import 'support/localized_widget_ready.dart';
import 'support/practice_host.dart';

const _step = Duration(milliseconds: 100);

/// O2-067: the desk's practices of 60 s start, hold, wait and go on.
void main() {
  test('outside debug the entry is the normal start', () {
    expect(
      File('tool/practice_runs/app.dart').readAsStringSync(),
      contains('if (!kDebugMode) return production.main();'),
    );
  });

  group('on the practice page', () {
    setUpAll(prepareRootTranslations);
    setUp(resetAudioCaptureCoordinatorForTest);

    Future<List<Map<String, dynamic>>> play(WidgetTester t) async {
      const permissions = MethodChannel(
        'flutter.baseflow.com/permissions/methods',
      );
      final messenger = t.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(
        permissions,
        (call) async => call.method == 'requestPermissions'
            ? {for (final p in call.arguments as List) p as int: 1}
            : 1,
      );
      addTearDown(() => messenger.setMockMethodCallHandler(permissions, null));
      final lines = <String>[];
      late PracticeSessionController c;
      Future<void> wait(Duration d) async {
        // In small steps: the made-up sound has to keep coming.
        for (var gone = Duration.zero; gone < d; gone += _step) {
          await t.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 4)),
          );
          await t.pump(_step);
        }
      }

      await t.pumpWidget(practiceHost(const Text('home')));
      await t.pump();
      await PracticeRuns(
        wait: wait,
        log: lines.add,
        length: const Duration(seconds: 6),
        away: () async {
          for (final s in [
            AppLifecycleState.inactive,
            AppLifecycleState.hidden,
            AppLifecycleState.paused,
          ]) {
            t.binding.handleAppLifecycleStateChanged(s);
          }
          await wait(const Duration(seconds: 1));
          for (final s in [
            AppLifecycleState.hidden,
            AppLifecycleState.inactive,
            AppLifecycleState.resumed,
          ]) {
            t.binding.handleAppLifecycleStateChanged(s);
          }
          await wait(const Duration(seconds: 1));
        },
        controllerFactory: (score, tempo, criteria) =>
            c = PracticeSessionController(
              score: score,
              tempo: tempo,
              criteria: criteria,
              audio: debugFakeMicInput(
                mode: FakeMicMode.clean,
                performance: () => FakeMicPerformance(
                  score: score,
                  countInBeats: score.beatsPerBar,
                  loop: c.loopRange,
                ),
              ),
            ),
      ).run(Navigator.of(t.element(find.text('home'))));
      return [
        for (final l in lines)
          jsonDecode(l.substring(runsTag.length + 1)) as Map<String, dynamic>,
      ];
    }

    testWidgets('three practices, then away, back and on', (t) async {
      final said = await play(t);
      expect(
        [for (final r in said) '${r['k']} ${r['phase'] ?? ''}'],
        [
          'run running',
          'run running',
          'run running',
          'leave running',
          'back paused',
          'on running',
          'end ',
        ],
      );
      expect([for (final r in said.take(3)) r['held']], [6, 6, 6]);
      expect(t.takeException(), isNull);
    });
  });
}
