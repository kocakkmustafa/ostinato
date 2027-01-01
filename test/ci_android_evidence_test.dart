// The CI evidence for a lost emulator (tool/ci_android_evidence.sh), with a made-up
// adb, process list and memory file.
import 'dart:io';
import 'dart:typed_data';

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
      'CI_LOADAVG': '${root.path}/loadavg',
      'CI_CRASH_DIRS': '${root.path}/crashes',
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
      File('${root.path}/loadavg').writeAsStringSync('3.50 2.00 1.00 1/2 3\n');
      // What is piped to `sudo tee`: the name the kernel gives a core.
      tool('bin/sudo', 'cat > "${root.path}/core_pattern"');
      final r = await run('start');
      expect(r.exitCode, 0, reason: '${r.stderr}');
      final samples = File('${root.path}/evidence-memory.log');
      for (var i = 0; i < 100 && samples.lengthSync() == 0; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      final pid = File('${root.path}/evidence-sampler.pid').readAsStringSync();
      Process.runSync('kill', [pid.trim()]);
      expect(
        File('${root.path}/core_pattern').readAsStringSync().trim(),
        '${root.path}/core.%E.%p',
      );
      expect(
        samples.readAsStringSync(),
        contains('available=2000 swap_free=1'),
      );
      expect(
        samples.readAsStringSync(),
        matches(RegExp(r'disk_free=\d+ load=3\.50')),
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

  /// The smallest crash dump that says: this signal, stopped at this address.
  List<int> dump({required int signal, required int pc}) {
    const name = '/sdk/lib64/libdrawing.so';
    final bytes = ByteData(1024);
    void u32(int at, int v) => bytes.setUint32(at, v, Endian.little);
    void u64(int at, int v) => bytes.setUint64(at, v, Endian.little);
    u32(0, 0x504d444d); // MDMP
    u32(8, 2);
    u32(12, 32);
    u32(32, 6); // exception stream at 100
    u32(40, 100);
    u32(44, 4); // module list at 300
    u32(52, 300);
    u32(108, signal);
    u32(264, 600); // thread context
    u64(600 + 0xF8, pc);
    u32(300, 1);
    u64(304, 0x1000);
    u32(312, 0x100);
    u32(324, 500);
    u32(500, name.length * 2);
    for (final (i, c) in name.codeUnits.indexed) {
      bytes.setUint16(504 + 2 * i, c, Endian.little);
    }
    return bytes.buffer.asUint8List();
  }

  test('a crash report is told in words, the dump is not kept', () async {
    File('${root.path}/crashes/emu-crash-1.db/completed/a.dmp')
      ..createSync(recursive: true)
      ..writeAsBytesSync(dump(signal: 11, pc: 0x1042));
    memory([900]);
    File('${root.path}/emulator.log').writeAsStringSync('ended with code 139');
    File('${root.path}/other.txt').writeAsStringSync('not a record');
    final r = await run('report', red: true);
    expect(r.exitCode, 0, reason: '${r.stderr}');
    expect(r.stdout, contains('a.dmp: signal 11 in libdrawing.so +0x42'));
    final kept = Directory(
      '${root.path}/emulator-evidence',
    ).listSync().map((f) => f.uri.pathSegments.last).toSet();
    expect(kept, {
      'evidence-memory.log',
      'emulator.log',
      'kernel.txt',
      'processes.txt',
      'crash-reports.txt',
      'backtrace.txt',
    });
  });

  test(
    'each core is read with the program that crashed, and is not kept',
    () async {
      memory([900]);
      // The emulator package holds two programs of almost the same name.
      const names = ['qemu-system-x86_64', 'qemu-system-x86_64-headless'];
      for (final (i, name) in names.indexed) {
        tool('sdk/emulator/qemu/linux-x86_64/$name', '');
        final path = '${root.path}/sdk/emulator/qemu/linux-x86_64/$name';
        File(
          '${root.path}/core.${path.replaceAll('/', '!')}.$i',
        ).writeAsStringSync('memory');
      }
      tool(
        'bin/gdb',
        'for a; do case "\$a" in */qemu-system*) p="\${a##*/}" ;; esac; done\n'
            'for a; do last="\$a"; done\n'
            'echo "#0  read with \$p for \${last##*!}"\n'
            'echo "noise with memory"',
      );
      final r = await run('report', red: true);
      for (final (i, name) in names.indexed) {
        expect(r.stdout, contains('#0  read with $name for $name.$i'));
      }
      expect(r.stdout, isNot(contains('noise')));
      final kept = Directory('${root.path}/emulator-evidence').listSync();
      expect(
        kept.map((f) => f.uri.pathSegments.last),
        isNot(contains(startsWith('core.'))),
      );
    },
  );

  test('no core and no kernel log are said, not passed over', () async {
    memory([900]);
    tool('bin/sudo', 'exit 1');
    final r = await run('report', red: true);
    expect(r.exitCode, 0, reason: '${r.stderr}');
    expect(r.stdout, contains('no core in ${root.path}'));
    expect(r.stdout, contains('the kernel log could not be read'));
  });
}
