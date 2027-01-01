// The app side of the permission trial. The host (host.py) and this file talk
// through files in the app's documents folder:
//   trial_case      written by the host: "<case> <allow|deny>" for this start
//   trial_dialog    written here: answer every system window that appears now
//                   with this word ("allow,deny": the first with allow, the
//                   next ones with deny); removed when no more are expected
//   trial_answered  written by the host: one line per window it answered
//   trial_shot      written here: "take a picture"; the host removes it
//   trial_result    written here: "PASS" or "FAIL: ..."
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

class PermissionHost {
  PermissionHost(this.tester, this.documents);

  final WidgetTester tester;
  final Directory documents;

  File _file(String name) => File('${documents.path}/$name');

  (String, bool) get trialCase {
    final words = _file('trial_case').readAsStringSync().trim().split(' ');
    return (words.first, words.last == 'allow');
  }

  /// The windows answered so far, as the system labelled them.
  List<String> get answered {
    final file = _file('trial_answered');
    if (!file.existsSync()) return const [];
    return file.readAsLinesSync().where((l) => l.isNotEmpty).toList();
  }

  Future<void> pumpFor([Duration duration = const Duration(seconds: 1)]) async {
    const frame = Duration(milliseconds: 100);
    for (var i = 0; i < duration.inMilliseconds ~/ 100; i++) {
      await tester.pump(frame);
    }
  }

  Future<void> until(
    String what,
    bool Function() done, {
    Duration limit = const Duration(seconds: 90),
  }) async {
    final end = DateTime.now().add(limit);
    while (DateTime.now().isBefore(end)) {
      if (done()) return;
      await pumpFor(const Duration(milliseconds: 200));
    }
    fail('not reached within ${limit.inSeconds} s: $what');
  }

  /// Runs [trigger] with the host answering system windows, until [done].
  /// A run in which no window came is a failure: nothing was asked.
  Future<void> answerWindows({
    required bool allow,
    String? words,
    required Future<void> Function() trigger,
    required String what,
    required bool Function() done,
  }) async {
    final request = _file('trial_dialog');
    await request.writeAsString(words ?? (allow ? 'allow' : 'deny'), flush: true);
    await trigger();
    await until('a system window is answered', () => answered.isNotEmpty);
    await until(what, done);
    // A second window may follow the first (microphone, then speech).
    await pumpFor(const Duration(seconds: 3));
    await until(what, done);
    await request.delete();
  }

  Future<void> picture(String name) async {
    final request = _file('trial_shot');
    await request.writeAsString(name, flush: true);
    await until('picture $name', () => !request.existsSync());
  }

  Future<void> run(Future<void> Function(String name, bool allow) body) async {
    final result = _file('trial_result');
    final (name, allow) = trialCase;
    final label = '$name-${allow ? 'allow' : 'deny'}';
    try {
      await body(name, allow);
      await picture(label);
      await result.writeAsString('PASS', flush: true);
    } catch (error) {
      await picture('failed-$label');
      await result.writeAsString('FAIL: $error', flush: true);
      rethrow;
    }
  }
}
