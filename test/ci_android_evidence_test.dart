// The CI evidence for a lost emulator (tool/ci_android_evidence.sh), with a made-up
// adb, process list and memory file.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory root;
  setUp(() {
    root = Directory.systemTemp.createTempSync('ci_evidence');
  });
  tearDown(() => root.deleteSync(recursive: true));

  void tool(String path, String body) {
    final file = File('${root.path}/$path')..createSync(recursive: true);
    file.writeAsStringSync('#!/usr/bin/env bash\n$body\n');
    Process.runSync('chmod', ['+x', file.path]);
  }

  Future<ProcessResult> run(String command, {bool red = false}) => Process.run(
    'bash',
    ['tool/ci_android_evidence.sh', command],
    environment: {
      'PATH': '${root.path}/bin:${Platform.environment['PATH']}',
      'ANDROID_HOME': '${root.path}/sdk',
      'RUNNER_TEMP': root.path,
      'CI_MEMINFO': '${root.path}/meminfo',
      'RED': red ? '1' : '',
    },
  );

  void memory(List<int> available) =>
      File('${root.path}/evidence-memory.log').writeAsStringSync(
        [
          for (final (i, mb) in available.indexed)
            '10:00:0$i available=$mb swap_free=0 emulator=4000\n',
        ].join(),
      );

  setUp(() {
    tool('bin/pgrep', 'exit 1');
    tool(
      'bin/sudo',
      'echo "Out of memory: Killed process 1 (qemu-system-x86)"',
    );
  });

  test('a green run says the lowest and the last memory only', () async {
    memory([9000, 700, 5000]);
    final r = await run('report');
    expect(r.exitCode, 0, reason: '${r.stderr}');
    expect(r.stdout, contains('10:00:01 available=700'));
    expect(r.stdout, contains('10:00:02 available=5000'));
    expect(r.stdout, isNot(contains('kernel of the runner')));
  });

  test('a red run names the gone emulator, kills and crash lines', () async {
    memory([9000, 100]);
    File('${root.path}/evidence-device.log').writeAsStringSync(
      'F libc    : Fatal signal 11 (SIGSEGV)\nW Something: ordinary\n',
    );
    final r = await run('report', red: true);
    expect(r.exitCode, 0, reason: '${r.stderr}');
    expect(r.stdout, contains('  gone'));
    expect(r.stdout, contains('Killed process 1 (qemu-system-x86)'));
    final crashes = (r.stdout as String)
        .split('crashes and memory kills')[1]
        .split('--- device log: last lines')[0];
    expect(crashes, contains('Fatal signal 11'));
    expect(crashes, isNot(contains('ordinary')));
  });

  test('a red run with no record at all does not break the job', () async {
    final r = await run('report', red: true);
    expect(r.exitCode, 0, reason: '${r.stderr}');
    expect(r.stdout, contains('no memory record'));
  });

  test(
    'start writes memory samples and the device log while it runs',
    () async {
      File('${root.path}/meminfo').writeAsStringSync(
        'MemAvailable:    2048000 kB\nSwapFree:        1024 kB\n',
      );
      tool(
        'sdk/platform-tools/adb',
        'echo "args: \$*"\necho "E AndroidRuntime: FATAL EXCEPTION"',
      );
      final r = await run('start');
      expect(r.exitCode, 0, reason: '${r.stderr}');
      final samples = File('${root.path}/evidence-memory.log');
      for (var i = 0; i < 100 && samples.lengthSync() == 0; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      final pid = File('${root.path}/evidence-sampler.pid').readAsStringSync();
      Process.runSync('kill', [pid.trim()]);
      expect(
        samples.readAsStringSync(),
        contains('available=2000 swap_free=1'),
      );
      expect(
        File('${root.path}/evidence-device.log').readAsStringSync(),
        contains('FATAL EXCEPTION'),
      );
      // Memory kills are Info lines: a plain Warning filter would drop them.
      expect(
        File('${root.path}/evidence-device.log').readAsStringSync(),
        contains('lowmemorykiller:I ActivityManager:I *:W'),
      );
    },
  );
}
