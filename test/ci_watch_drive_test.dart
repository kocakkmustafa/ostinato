// The watch around the iPhone screen tests (tool/ci_watch_drive.sh), with a made-up
// simulator and command: a start that hangs is ended and tried once more only while no
// test can have begun; a red test stays red and runs once.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory root;
  setUp(() => root = Directory.systemTemp.createTempSync('ci_watch'));
  tearDown(() => root.deleteSync(recursive: true));

  void tool(String path, String body) {
    final file = File('${root.path}/$path')..createSync(recursive: true);
    file.writeAsStringSync('#!/usr/bin/env bash\n$body\n');
    Process.runSync('chmod', ['+x', file.path]);
  }

  int runs() => int.parse(File('${root.path}/runs').readAsStringSync().trim());

  /// [first] is what the first start does, [later] every other one.
  Future<ProcessResult> watch(String first, [String later = 'exit 9']) {
    tool(
      'bin/xcrun',
      'echo "\$*" >> "${root.path}/xcrun"\n'
          'case "\$2" in\n'
          'list) echo \'{"devices":{"x.SimRuntime.iOS-26-0":[{"isAvailable":true,'
          '"deviceTypeIdentifier":"x.SimDeviceType.iPhone-1","name":"a",'
          '"udid":"made-up"}]}}\' ;;\n'
          'esac',
    );
    tool(
      'drive',
      'n=\$((\$(cat "${root.path}/runs" 2>/dev/null || echo 0) + 1))\n'
          'echo \$n > "${root.path}/runs"\n'
          'echo "Xcode build done."\n'
          'if [ \$n = 1 ]; then\n$first\nelse\n$later\nfi',
    );
    return Process.run(
      'bash',
      [
        'tool/ci_watch_drive.sh',
        'made-up',
        '${root.path}/run.log',
        '${root.path}/drive',
      ],
      environment: {
        'PATH': '${root.path}/bin:${Platform.environment['PATH']}',
        'HOME': root.path,
        'RUNNER_TEMP': root.path,
        'CI_WATCH_LIMIT': '2',
        'CI_WATCH_POLL': '0.2',
        'CI_DEVICE_PAUSE': '0',
      },
    );
  }

  String said(ProcessResult r) => '${r.stdout}${r.stderr}';
  const testLine = 'echo "flutter: 00:00 +0: a journey"';
  const hang = 'sleep 600';

  test('a good run: its output, one start, nothing about a hang', () async {
    final r = await watch('$testLine\nexit 0');
    expect(r.exitCode, 0, reason: said(r));
    expect(said(r), contains('a journey'));
    expect(said(r), isNot(contains('hung')));
    expect(runs(), 1);
  });

  test('a red test stays red and runs once', () async {
    final r = await watch('$testLine\nexit 3');
    expect(r.exitCode, 3, reason: said(r));
    expect(runs(), 1);
  });

  test('a command that fails before any test is not run again', () async {
    final r = await watch('exit 4');
    expect(r.exitCode, 4, reason: said(r));
    expect(runs(), 1);
  });

  test('a test that takes longer than the limit is left alone', () async {
    final r = await watch('$testLine\nsleep 4\nexit 0');
    expect(r.exitCode, 0, reason: said(r));
    expect(runs(), 1);
  });

  test('a hung start is shown, ended and tried once more', () async {
    final r = await watch(hang, '$testLine\nexit 0');
    expect(r.exitCode, 0, reason: said(r));
    expect(said(r), contains('the start hung'));
    expect(said(r), contains('the app in the simulator'));
    expect(runs(), 2);
    final calls = File('${root.path}/xcrun').readAsStringSync();
    expect(calls, contains('simctl erase made-up'));
    expect(calls, contains('simctl boot made-up'));
    expect(File('${root.path}/run-hung-1.log').existsSync(), isTrue);
  });

  test('two hung starts are red, no third', () async {
    final r = await watch(hang, hang);
    expect(r.exitCode, 1, reason: said(r));
    expect(said(r), contains('the start hung twice'));
    expect(runs(), 2);
  });

  test('a hang after the app was reached is red, not run again', () async {
    final r = await watch(
      'echo "VMServiceFlutterDriver: Attempting to resume isolate"\n$hang',
    );
    expect(r.exitCode, 1, reason: said(r));
    expect(said(r), contains('a test may have begun'));
    expect(runs(), 1);
  });
}
