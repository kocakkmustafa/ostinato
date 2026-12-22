import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// "Under 13" was the answer on this device: no birth month and no account,
/// only that it was said and, until an account is deleted, on which day.
final class UnderThirteenAnswer {
  const UnderThirteenAnswer({this.day}) : given = true;
  const UnderThirteenAnswer._none() : given = false, day = null;

  static const none = UnderThirteenAnswer._none();

  final bool given;
  final DateTime? day;
}

/// Keeps [UnderThirteenAnswer] while the parent path is open (O2-057). It is
/// no block (`AgeGateStore`) and outlives the wait token, so ordinary sign-up
/// does not open again after the approved account or its deletion.
final class UnderThirteenStore {
  const UnderThirteenStore({this.directory});

  final Directory? directory;

  Future<File> _file() async {
    final root = directory ?? await getApplicationSupportDirectory();
    return File('${root.path}/ostinato.under_thirteen.v1.json');
  }

  /// Never throws: a file that cannot be read, or a write that was cut, is an
  /// answer without a day, the strictest reading.
  Future<UnderThirteenAnswer> read() async {
    try {
      final file = await _file();
      if (!await file.exists()) {
        return await File('${file.path}.tmp').exists()
            ? const UnderThirteenAnswer()
            : UnderThirteenAnswer.none;
      }
      final value = jsonDecode(await file.readAsString());
      final day = value is Map<String, dynamic> && value['schemaVersion'] == 1
          ? value['answeredOn']
          : null;
      return UnderThirteenAnswer(
        day: day is String ? DateTime.tryParse(day) : null,
      );
    } on Object {
      return const UnderThirteenAnswer();
    }
  }

  Future<void> note(DateTime day) => _write(day);

  /// Account deletion (H-28): the fact stays, the day goes.
  Future<void> forgetDay() async {
    if ((await read()).given) await _write(null);
  }

  Future<void> _write(DateTime? day) async {
    final file = await _file();
    await file.parent.create(recursive: true);
    final pending = File('${file.path}.tmp');
    await pending.writeAsString(
      jsonEncode({
        'schemaVersion': 1,
        if (day != null) 'answeredOn': day.toIso8601String().substring(0, 10),
      }),
      flush: true,
    );
    await pending.rename(file.path);
  }
}
