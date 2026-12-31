import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// "Under 13" was the answer on this device: no birth month and no account,
/// only that it was said and in which month.
final class UnderThirteenAnswer {
  const UnderThirteenAnswer({this.month}) : given = true;
  const UnderThirteenAnswer._none() : given = false, month = null;

  static const none = UnderThirteenAnswer._none();

  final bool given;

  /// Any day of it: ages count in whole months. Null: the file could not be
  /// read.
  final DateTime? month;
}

/// Keeps [UnderThirteenAnswer] while the parent path is open (O2-057). It is
/// no block (`AgeGateStore`) and outlives the wait token, the approved account
/// and its deletion, so ordinary sign-up does not open again. The month stays
/// too: without it a child who has turned 13 would have no way back.
final class UnderThirteenStore {
  const UnderThirteenStore({this.directory});

  final Directory? directory;

  Future<File> _file() async {
    final root = directory ?? await getApplicationSupportDirectory();
    return File('${root.path}/ostinato.under_thirteen.v1.json');
  }

  /// Never throws: a file that cannot be read, or a write that was cut, is an
  /// answer without a month, the strictest reading.
  Future<UnderThirteenAnswer> read() async {
    try {
      final file = await _file();
      if (!await file.exists()) {
        return await File('${file.path}.tmp').exists()
            ? const UnderThirteenAnswer()
            : UnderThirteenAnswer.none;
      }
      final value = jsonDecode(await file.readAsString());
      final month = value is Map<String, dynamic> && value['schemaVersion'] == 1
          ? value['answeredIn']
          : null;
      return UnderThirteenAnswer(
        month: month is String ? DateTime.tryParse('$month-01') : null,
      );
    } on Object {
      return const UnderThirteenAnswer();
    }
  }

  /// [read], and the wait token of the parent path as a second trace: a note
  /// that could not be written is written now, without a month, because the
  /// token ends with an approval. That the parent path is closed does not count.
  Future<UnderThirteenAnswer> readWith(Future<bool> Function() started) async {
    final kept = await read();
    if (kept.given) return kept;
    try {
      if (!await started()) return kept;
      await note(null);
    } on Object {
      // Unreadable is closed; a full disk is tried again at the next start.
    }
    return const UnderThirteenAnswer();
  }

  /// [day] is null when the month of the answer is not known any more.
  Future<void> note(DateTime? day) async {
    final file = await _file();
    await file.parent.create(recursive: true);
    final pending = File('${file.path}.tmp');
    await pending.writeAsString(
      jsonEncode({
        'schemaVersion': 1,
        if (day != null) 'answeredIn': day.toIso8601String().substring(0, 7),
      }),
      flush: true,
    );
    await pending.rename(file.path);
  }
}
