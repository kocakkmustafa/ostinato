import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/onboarding_store.dart';

import '../tool/speed_check/scenes.dart';
import 'integration_host/support/host_platform.dart';

const _define = 'OSTINATO_SPEED_CHECK';

Set<String> _filesWith(String text) {
  final r = Process.runSync('git', ['grep', '--untracked', '-lF', text]);
  expect(r.exitCode, lessThan(2), reason: '${r.stderr}');
  return const LineSplitter().convert(r.stdout as String).toSet();
}

/// A test has no engine that reports frames: two frames per scene stand in.
final class _TwoFrames extends SpeedFrames {
  @override
  void begin() {}

  @override
  Future<List<SpeedFrame>> end(Future<void> Function() settle) async => const [
    (1.0, 2.0, 0.0),
    (3.0, 1.0, 16.0),
  ];
}

/// O2-113: the measuring app is no part of the product, and its scenes reach
/// their end in the real screens. No time is judged here.
void main() {
  test('no workflow, script or native file builds the measuring app', () {
    expect(
      _filesWith('speed_check/').where((f) => f.startsWith('lib/')),
      isEmpty,
    );
    expect(_filesWith(_define), {
      'test/speed_check_test.dart',
      'tool/desk/desk.py',
      'tool/speed_check/README.md',
      'tool/speed_check/app.dart',
      'tool/speed_check/run.py',
    });
    expect(
      File('tool/speed_check/app.dart').readAsStringSync(),
      allOf(
        contains("!kReleaseMode && bool.fromEnvironment('$_define')"),
        contains('if (!kSpeedCheck) return production.main();'),
      ),
    );
  });

  test('a long record goes out in parts that join to the same record', () {
    final record = <String, Object?>{
      'k': 'scroll',
      'run': 3,
      'warmup': false,
      'frames': [
        for (var i = 0; i < 900; i++) [i / 10, 1.5],
      ],
    };
    final lines = speedLines(record);
    expect(lines.length, greaterThan(5));
    expect(lines.every((l) => l.length < 1000), isTrue);
    final parts = [
      for (final l in lines)
        jsonDecode(l.substring(speedTag.length + 1)) as Map<String, dynamic>,
    ];
    expect(parts.every((p) => p['n'] == lines.length), isTrue);
    expect(jsonDecode([for (final p in parts) p['d']].join()), record);
    expect(speedLines({'k': 'end', 'start': 1}), [
      '$speedTag {"k":"end","start":1}',
    ]);
  });

  group('in the real app', () {
    useFreshInstall();

    testWidgets('every scene reaches its end', (tester) async {
      final records = <Map<String, Object?>>[];
      final scenes = SpeedScenes(
        frames: _TwoFrames(),
        log: (r) async => records.add(r),
        wait: (d) async {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 2)),
          );
          await tester.pump(d);
        },
      );
      await tester.runAsync(() => const FileOnboardingStore().markComplete());
      await tester.runAsync(bootOnHost);
      await scenes.stageShown();
      await scenes.listFirst(run: 3, warmup: false);
      await scenes.closeList();
      await scenes.listAgain(warmups: 1, runs: 2);
      await scenes.scroll(warmups: 1, runs: 1, step: 4000);
      await scenes.practice(
        runs: 1,
        warmup: const Duration(milliseconds: 200),
        time: const Duration(milliseconds: 200),
      );
      expect(
        [for (final r in records) (r['k'], r['warmup'])],
        [
          ('list_first', false),
          ('list_again', true),
          ('list_again', false),
          ('list_again', false),
          ('scroll', true),
          ('scroll', false),
          ('practice', true),
          ('practice', false),
        ],
      );
      expect(records.last['frames'], [
        [1.0, 2.0, 0.0],
        [3.0, 1.0, 16.0],
      ]);
      expect(tester.takeException(), isNull);
    });
  });
}
