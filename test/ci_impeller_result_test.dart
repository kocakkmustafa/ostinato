// The journeys step of screen-impeller.yml, with made-up flutter and adb: only a lost
// emulator ends it green without a passed journey.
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
  }) async {
    final yaml = File(
      '.github/workflows/screen-impeller.yml',
    ).readAsStringSync();
    final script = yaml
        .split('      - name: Screen journeys\n')[1]
        .split('        run: |\n')[1]
        .split('\n\n')[0];
    tool('bin/flutter', 'echo "$driver"\nexit $exit');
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

  test('a lost emulator ends green and says it did not finish', () async {
    final (code, said) = await journeys(
      driver: 'Service has disappeared',
      exit: 1,
      deviceThere: false,
    );
    expect(code, 0);
    expect(said, contains('emulator lost, journeys NOT finished'));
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
    );
    expect(code, 0);
    expect(said, contains('NOT finished'));
  });

  test('a device gone for another reason stays red', () async {
    final (code, _) = await journeys(
      driver: 'Some tests failed.',
      exit: 1,
      deviceThere: false,
    );
    expect(code, 1);
  });

  test(
    'the details are printed when the emulator is gone, job green',
    () async {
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
    },
  );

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
