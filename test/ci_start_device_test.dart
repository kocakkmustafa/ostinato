// The CI device start (tool/ci_start_device.sh), with made-up SDK tools: a device
// that does not come up is started exactly once more, and the log says why.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory root;
  setUp(() => root = Directory.systemTemp.createTempSync('ci_device'));
  tearDown(() => root.deleteSync(recursive: true));

  void tool(String path, String body) {
    final file = File('${root.path}/$path')..createSync(recursive: true);
    file.writeAsStringSync('#!/usr/bin/env bash\n$body\n');
    Process.runSync('chmod', ['+x', file.path]);
  }

  /// Fails on the first [fails] calls and then works.
  String failing(String name, int fails) =>
      'n=\$(cat "${root.path}/$name" 2>/dev/null || echo 0)\n'
      'echo \$((n + 1)) > "${root.path}/$name"\n'
      '[ "\$n" -ge $fails ]';

  Future<ProcessResult> start(List<String> device) => Process.run(
    'bash',
    ['tool/ci_start_device.sh', ...device],
    environment: {
      'PATH': '${root.path}/bin:${Platform.environment['PATH']}',
      'HOME': root.path,
      'ANDROID_HOME': '${root.path}/sdk',
      'RUNNER_TEMP': root.path,
      'GITHUB_OUTPUT': '${root.path}/output',
      'CI_DEVICE_PAUSE': '0',
    },
  );

  void android({required int downloadFails}) {
    tool(
      'sdk/cmdline-tools/latest/bin/sdkmanager',
      failing('downloads', downloadFails),
    );
    tool('sdk/cmdline-tools/latest/bin/avdmanager', 'cat > /dev/null');
    tool('sdk/emulator/emulator', 'echo started');
    tool('sdk/platform-tools/adb', 'case "\$*" in *getprop*) echo 1 ;; esac');
    tool('bin/pkill', 'exit 1');
  }

  void iphone({required int bootFails}) {
    tool(
      'bin/xcrun',
      'case "\$2" in\n'
          'list) echo \'{"devices":{"x.SimRuntime.iOS-26-0":[{"isAvailable":true,'
          '"deviceTypeIdentifier":"x.SimDeviceType.iPhone-1","name":"a",'
          '"udid":"made-up"}]}}\' ;;\n'
          'boot) ${failing('boots', bootFails)} ;;\n'
          'esac',
    );
  }

  String said(ProcessResult r) => '${r.stdout}${r.stderr}';

  test('Android: up at once, nothing is said about the machine', () async {
    android(downloadFails: 0);
    final r = await start(['android', 'screen']);
    expect(r.exitCode, 0, reason: said(r));
    expect(said(r), isNot(contains('the machine')));
  });

  test('Android: does not come up once, started again', () async {
    android(downloadFails: 1);
    final r = await start(['android', 'screen']);
    expect(r.exitCode, 0, reason: said(r));
    expect(said(r), contains('the machine, not the app. Starting it once'));
  });

  test('Android: does not come up twice, red, no third start', () async {
    android(downloadFails: 5);
    final r = await start(['android', 'screen']);
    expect(r.exitCode, 1, reason: said(r));
    expect(said(r), contains('did not come up twice'));
    expect(File('${root.path}/downloads').readAsStringSync().trim(), '2');
  });

  for (final (how, end, code) in [
    ('crashes', r'kill -SEGV $$', 139),
    ('is killed', r'kill -KILL $$', 137),
    ('stops by itself', 'exit 0', 0),
  ]) {
    test('Android: the log says how an emulator ended that $how', () async {
      android(downloadFails: 0);
      // No core of the made-up emulator in the checkout.
      tool('sdk/emulator/emulator', 'ulimit -c 0\necho started\n$end');
      final r = await start(['android', 'screen']);
      expect(r.exitCode, 0, reason: said(r));
      final log = File('${root.path}/emulator.log');
      // The emulator runs in the background: wait for its last line.
      for (var i = 0; i < 200; i++) {
        if (log.readAsStringSync().contains('ended with code')) break;
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
      expect(log.readAsStringSync(), contains('started'));
      expect(log.readAsStringSync(), contains('ended with code $code '));
    });
  }

  test('iPhone: a numbered phone is picked before a folding one', () async {
    String phone(String name) =>
        '{"isAvailable":true,"deviceTypeIdentifier":"x.SimDeviceType.iPhone-x",'
        '"name":"$name","udid":"$name"}';
    tool(
      'bin/xcrun',
      'case "\$2" in\n'
          'list) echo \'{"devices":{"x.SimRuntime.iOS-27-2":['
          '${phone('iPhone Duo')},${phone('iPhone 18 Pro')},'
          '${phone('iPhone 17')},${phone('iPhone Air')}]}}\' ;;\n'
          'esac',
    );
    final r = await start(['ios']);
    expect(r.exitCode, 0, reason: said(r));
    expect(
      File('${root.path}/output').readAsStringSync(),
      'udid=iPhone 18 Pro\n',
    );
  });

  test('iPhone: does not come up once, started again', () async {
    iphone(bootFails: 1);
    final r = await start(['ios']);
    expect(r.exitCode, 0, reason: said(r));
    expect(said(r), contains('Starting it once more'));
    expect(File('${root.path}/output').readAsStringSync(), 'udid=made-up\n');
  });

  test('iPhone: does not come up twice, red, no device named', () async {
    iphone(bootFails: 5);
    final r = await start(['ios']);
    expect(r.exitCode, 1, reason: said(r));
    expect(File('${root.path}/output').existsSync(), isFalse);
    expect(File('${root.path}/boots').readAsStringSync().trim(), '2');
  });

  // The step runs after any red job, also one that broke before the start (pose
  // model, pub get, toolchain): then the missing emulator says nothing.
  for (final workflow in ['screen-tests', 'judge-compare']) {
    test(
      '$workflow blames the machine only for an emulator that was up',
      () async {
        final yaml = File('.github/workflows/$workflow.yml').readAsStringSync();
        expect(
          yaml,
          contains(
            '      - name: Start the emulator\n        id: emulator\n        run: |',
          ),
        );
        final step = yaml
            .split('      - name: Emulator log after a red run\n')[1]
            .split('\n\n')[0];
        expect(step, contains(r'STARTED: ${{ steps.emulator.outcome }}'));
        final script = step.split('        run: |\n')[1];
        tool('sdk/platform-tools/adb', 'exit 1');

        Future<String> after(String started) async => said(
          await Process.run(
            'bash',
            ['-eo', 'pipefail', '-c', script],
            environment: {
              'ANDROID_HOME': '${root.path}/sdk',
              'RUNNER_TEMP': root.path,
              'STARTED': started,
            },
          ),
        );

        for (final never in ['skipped', 'failure']) {
          expect(
            await after(never),
            isNot(contains('the machine')),
            reason: never,
          );
        }
        expect(await after('success'), contains('the emulator is gone'));
      },
    );
  }
}
