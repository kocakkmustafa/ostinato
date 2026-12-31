// O2-145: the app that measures both practice judges on a device. Not part of
// Ostinato: another entry file, started by hand, and it does nothing without
// the define:
//   flutter run --profile --dart-define=OSTINATO_JUDGE_COMPARE=true
//     -t tool/judge_compare/app.dart
// It opens no microphone, stores nothing and sends nothing; its lines go to
// the device log.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:ostinato/app/practice/loop/judge_compare.dart';
import 'package:ostinato/app/practice/loop/practice_session_controller.dart';

import 'bench.dart';

/// The CI asks for the answers only: a debug build's times say nothing, so it
/// times one round and does not repeat notes for the memory. `decide.py` takes
/// such a run as too short.
const bool _answersOnly = bool.fromEnvironment('OSTINATO_JUDGE_SHORT');

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final state = ValueNotifier<String>('off');
  runApp(
    Directionality(
      textDirection: TextDirection.ltr,
      child: ColoredBox(
        color: const Color(0xFF101418),
        child: Center(
          child: ValueListenableBuilder<String>(
            valueListenable: state,
            builder: (_, text, _) => Text('$kJudgeCompareTag $text'),
          ),
        ),
      ),
    ),
  );
  if (kJudgeCompare) unawaited(_measure(state));
}

Future<void> _measure(ValueNotifier<String> state) async {
  state.value = 'running';
  void log(Map<String, Object?> record) =>
      debugPrintSynchronously('$kJudgeCompareTag ${jsonEncode(record)}');
  try {
    // Let the start of the app settle first.
    await Future<void>.delayed(const Duration(seconds: 3));
    await runJudgeBench(
      log: log,
      product: analyzeOffMain,
      build: kProfileMode ? 'profile' : 'debug',
      warmup: _answersOnly ? 0 : kWarmupRounds,
      rounds: _answersOnly ? 1 : kRounds,
      memoryCalls: _answersOnly ? 1 : kMemoryCalls,
    );
    state.value = 'done';
  } on Object catch (e) {
    log({'k': 'failed', 'error': '$e'});
    state.value = 'failed';
  }
}
