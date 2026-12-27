import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/audio/audio_input_controller.dart';
import 'package:ostinato/app/audio/mic_permission_gate.dart';
import 'package:ostinato/app/practice/debug/debug_fake_mic_channel.dart';
import 'package:ostinato/app/practice/loop/practice_session_controller.dart';
import 'package:ostinato/app/stage/ghost_store.dart';
import 'package:ostinato/app/stage/stage_home_screen.dart';
import 'package:permission_handler/permission_handler.dart';

import '../tool/practice_runs/runs.dart';
import 'support/localized_widget_ready.dart';
import 'support/practice_host.dart';
import 'support/ux_05f_rig.dart';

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

    Future<List<Map<String, dynamic>>> play(WidgetTester t, Widget home) async {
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

      await boot05f(t, practiceHost(home));
      final underneath = find.byKey(const Key('practice-start'));
      expect(underneath, home is Text ? findsNothing : findsOneWidget);
      await PracticeRuns(
        wait: wait,
        log: lines.add,
        length: const Duration(seconds: 6),
        madeUpMicrophone: true,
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
      ).run(t.state<NavigatorState>(find.byType(Navigator)));
      return [
        for (final l in lines)
          jsonDecode(l.substring(runsTag.length + 1)) as Map<String, dynamic>,
      ];
    }

    testWidgets('a start without an answer ends with what was seen', (t) async {
      // The system's window is up and nobody is there to answer it.
      addTearDown(() {
        MicPermissionGate.resetForTest();
        MicPermissionGate.knownGranted = true;
      });
      MicPermissionGate.knownGranted = false;
      MicPermissionGate.status = () async => PermissionStatus.denied;
      MicPermissionGate.request = () {
        t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
        return Completer<PermissionStatus>().future;
      };
      addTearDown(
        () =>
            t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed),
      );
      await t.pumpWidget(practiceHost(const Text('home')));
      await t.pump();
      final lines = <String>[];
      Object? error;
      await PracticeRuns(wait: t.pump, log: lines.add)
          .run(Navigator.of(t.element(find.text('home'))))
          .catchError((Object e) => error = e);
      expect(
        '$error',
        contains(
          'not reached: the run after a tap on Start; the practice is '
          'idle, the app is inactive',
        ),
      );
      expect(lines.single, '$runsTag {"k":"microphone","madeUp":false}');
    });

    // On a device the home below is the stage, and its Play has the same key.
    testWidgets('over the real home its own Play is never pressed', (t) async {
      final rig = Rig05f();
      final said = await play(
        t,
        StageHomeScreen(
          catalog: catalog05f(),
          progressFactory: (_) => Mem05f(),
          checksFactory: (_) => Checks05f(),
          controllerFactory: rig.factory,
          ghostStore: MemoryGhostStore(),
          weeklyGoalLoader: () async => null,
        ),
      );
      expect(said.where((r) => r['k'] == 'run'), hasLength(3));
      expect(said.last['k'], 'end');
      expect(rig.controller!.phase, PracticePhase.idle);
      await dispose05f(t, rig);
    });

    testWidgets('three practices, then away, back and on', (t) async {
      final said = await play(t, const Text('home'));
      expect(
        [for (final r in said) '${r['k']} ${r['phase'] ?? ''}'],
        [
          'microphone ',
          'run running',
          'run running',
          'run running',
          'leave running',
          'back paused',
          'on running',
          'end ',
        ],
      );
      expect(said.first['madeUp'], isTrue);
      expect([for (final r in said.skip(1).take(3)) r['held']], [6, 6, 6]);
      expect(t.takeException(), isNull);
    });
  });
}
