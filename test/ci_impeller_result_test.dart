// The journeys step of screen-impeller.yml, with made-up flutter and adb: it ends green
// only with passed journeys. A lost emulator is started again, once.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory root;
  setUp(() => root = Directory.systemTemp.createTempSync('ci_impeller'));
  tearDown(() => root.deleteSync(recursive: true));

  void tool(String path, String body) {
    final file = File('${root.path}/$path')..createSync(recursive: true);
    file.writeAsStringSync('#!/usr/bin/env bash\n$body\n');
    Process.runSync('chmod', ['+x', file.path]);
  }

  Future<(int, String)> journeys({
    required String driver,
    required int exit,
    required bool deviceThere,
    bool passesWhenRepeated = false,
  }) async {
    final yaml = File(
      '.github/workflows/screen-impeller.yml',
    ).readAsStringSync();
    final script = yaml
        .split('      - name: Screen journeys\n')[1]
        .split('        run: |\n')[1]
        .split('\n\n')[0];
    // A file marks the first call; the second one answers as the repeat.
    final repeat = passesWhenRepeated
        ? 'if [ -f called ]; then echo "All tests passed."; exit 0; fi\ntouch called\n'
        : '';
    tool('bin/flutter', '${repeat}echo "$driver"\nexit $exit');
    tool(
      'tool/ci_start_device.sh',
      'echo "\$*\${CI_EMULATOR_VERBOSE:+ verbose=\$CI_EMULATOR_VERBOSE}" >> started',
    );
    tool(
      'tool/ci_android_evidence.sh',
      'if [ -x evidence ]; then ./evidence "\$1"; fi',
    );
    tool('bin/pkill', 'true');
    tool(
      'sdk/platform-tools/adb',
      'case "\$*" in *get-state*) exit ${deviceThere ? 0 : 1} ;; esac',
    );
    final r = await Process.run(
      'bash',
      ['-eo', 'pipefail', '-c', script],
      workingDirectory: root.path,
      environment: {
        'PATH': '${root.path}/bin:${Platform.environment['PATH']}',
        'ANDROID_HOME': '${root.path}/sdk',
        'RUNNER_TEMP': root.path,
        'GITHUB_STEP_SUMMARY': '${root.path}/summary',
      },
    );
    final summary = File('${root.path}/summary');
    return (r.exitCode, summary.existsSync() ? summary.readAsStringSync() : '');
  }

  test('passed journeys say so', () async {
    final (code, said) = await journeys(
      driver: 'All tests passed.',
      exit: 0,
      deviceThere: true,
    );
    expect(code, 0);
    expect(said, contains('journeys passed'));
  });

  test('a lost emulator is started again and the journeys run again', () async {
    final (code, said) = await journeys(
      driver: 'Service has disappeared',
      exit: 1,
      deviceThere: false,
      passesWhenRepeated: true,
    );
    expect(code, 0);
    expect(said, contains('emulator lost, journeys repeated'));
    expect(said, contains('journeys passed'));
    expect(
      File('${root.path}/started').readAsStringSync(),
      'android screen verbose=1\n',
    );
  });

  test('the records of the first loss stay beside the second ones', () async {
    // The real report writes over its folder; the sampler and the core stay.
    tool(
      'evidence',
      'mkdir -p emulator-evidence\n'
          'if [ "\$1" = report ]; then echo first > emulator-evidence/device.log; fi',
    );
    File('${root.path}/core.!sdk!qemu.1').writeAsStringSync('core');
    final sampler = await Process.start('sleep', ['60']);
    addTearDown(sampler.kill);
    File(
      '${root.path}/evidence-sampler.pid',
    ).writeAsStringSync('${sampler.pid}\n');
    final (code, _) = await journeys(
      driver: 'Service has disappeared',
      exit: 1,
      deviceThere: false,
      passesWhenRepeated: true,
    );
    expect(code, 0);
    final kept = File('${root.path}/emulator-evidence/lost-first/device.log');
    expect(kept.readAsStringSync(), 'first\n');
    expect(File('${root.path}/core.!sdk!qemu.1').existsSync(), isFalse);
    expect(await sampler.exitCode, isNot(0));
    expect(
      File('${root.path}/started').readAsStringSync(),
      'android screen verbose=1\n',
    );
  });

  test('a second lost emulator ends red and says it did not finish', () async {
    final (code, said) = await journeys(
      driver: 'Service has disappeared',
      exit: 1,
      deviceThere: false,
    );
    expect(code, 1);
    expect(said, contains('emulator lost twice, journeys NOT finished'));
    expect(
      File('${root.path}/started').readAsStringSync(),
      'android screen verbose=1\n',
    );
  });

  test('a failed journey stays red', () async {
    final (code, said) = await journeys(
      driver: 'Some tests failed.',
      exit: 1,
      deviceThere: true,
    );
    expect(code, 1);
    expect(said, isEmpty);
  });

  test('an app that dies on a living device stays red', () async {
    final (code, _) = await journeys(
      driver: 'Service has disappeared',
      exit: 1,
      deviceThere: true,
    );
    expect(code, 1);
  });

  test(
    'a journey that failed before the emulator was lost stays red',
    () async {
      final (code, said) = await journeys(
        driver:
            'I/flutter ( 1): 01:09 +0 -1: one lesson [E]\n'
            'Service has disappeared',
        exit: 1,
        deviceThere: false,
      );
      expect(code, 1);
      expect(said, isEmpty);
    },
  );

  test('passed journeys before the loss do not count as failed', () async {
    final (code, said) = await journeys(
      driver:
          'I/flutter ( 1): 00:52 +2: account: sign in\n'
          'Service has disappeared',
      exit: 1,
      deviceThere: false,
      passesWhenRepeated: true,
    );
    expect(code, 0);
    expect(said, contains('journeys repeated'));
  });

  test('a device gone for another reason stays red', () async {
    final (code, _) = await journeys(
      driver: 'Some tests failed.',
      exit: 1,
      deviceThere: false,
    );
    expect(code, 1);
  });

  test('the details are printed when the emulator is gone', () async {
    final script = File('.github/workflows/screen-impeller.yml')
        .readAsStringSync()
        .split('      - name: Emulator evidence\n')[1]
        .split('\n\n')[0]
        .split('        run: |\n')[1];
    tool('tool/ci_android_evidence.sh', 'echo "\$1 red=\$RED"');
    for (final (there, red) in [(false, 'red=1'), (true, 'red=\n')]) {
      tool('sdk/platform-tools/adb', 'exit ${there ? 0 : 1}');
      final r = await Process.run(
        'bash',
        ['-eo', 'pipefail', '-c', script],
        workingDirectory: root.path,
        environment: {'ANDROID_HOME': '${root.path}/sdk', 'RED': ''},
      );
      expect(r.stdout, contains('report $red'), reason: '${r.stderr}');
    }
  });

  test('the printed emulator log keeps warnings, not graphics detail', () async {
    final log = File('${root.path}/emulator.log')
      ..writeAsStringSync(
        'WARNING | the one line that matters\n${'DEBUG   | ColorBuffer\n' * 200}',
      );
    for (final workflow in ['screen-tests', 'screen-impeller']) {
      final yaml = File('.github/workflows/$workflow.yml').readAsStringSync();
      final line = yaml
          .split('\n')
          .singleWhere((l) => l.contains("sed '/^DEBUG /d'"));
      final script = line.replaceFirst(RegExp(r'^\s*run: '), '').trim();
      final r = await Process.run(
        'bash',
        ['-eo', 'pipefail', '-c', script],
        environment: {'RUNNER_TEMP': root.path},
      );
      expect(r.exitCode, 0, reason: '${r.stderr}');
      expect(r.stdout, contains('the one line that matters'), reason: workflow);
      expect(r.stdout, isNot(contains('ColorBuffer')), reason: workflow);
    }
    // The file the job uploads stays whole.
    expect(log.readAsStringSync(), contains('ColorBuffer'));
  });
}
