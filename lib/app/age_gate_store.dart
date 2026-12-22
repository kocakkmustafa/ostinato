import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// Device-level result of Core's under-13 sign-up check
/// ([MotionAccountPage.onAgeBlocked]). Only the fact that sign-up was blocked
/// is kept: no birth month, year, country, email or account ID. Core receives
/// it back as `ageBlocked`, so entering another age on this device does not
/// reopen sign-up.
///
/// With the parent path open (O2-057) an under-13 answer is not a block. The
/// same file then says `blocked: false` and keeps [UnderThirteenAnswer].
final class AgeGateStore {
  const AgeGateStore({this.directory});

  final Directory? directory;

  Future<File> _file() async {
    final root = directory ?? await getApplicationSupportDirectory();
    return File('${root.path}/ostinato.age_gate.v1.json');
  }

  /// A missing file is "not blocked". A present but unreadable or changed
  /// file stays blocked: an under-13 decision is never silently undone. The
  /// same for a write that was cut before its rename: only [markBlocked]
  /// makes that second file.
  Future<bool> read() async {
    final file = await _file();
    if (!await file.exists()) return File('${file.path}.tmp').exists();
    try {
      final value = jsonDecode(await file.readAsString());
      return !(value is Map<String, dynamic> &&
          value['schemaVersion'] == 1 &&
          value['blocked'] == false);
    } on Object {
      return true;
    }
  }

  Future<void> markBlocked() =>
      _write({'schemaVersion': 1, 'blocked': true}, '.tmp');

  /// The kept under-13 answer. Never throws: a file that cannot be read is an
  /// answer without a day, the strictest reading.
  Future<UnderThirteenAnswer> underThirteen() async {
    try {
      final file = await _file();
      if (!await file.exists()) return UnderThirteenAnswer.none;
      final value = jsonDecode(await file.readAsString());
      if (value is Map<String, dynamic> &&
          value['schemaVersion'] == 1 &&
          !value.containsKey('underThirteen')) {
        return UnderThirteenAnswer.none;
      }
      final day = value is Map<String, dynamic> ? value['answeredOn'] : null;
      return UnderThirteenAnswer(
        day: day is String ? DateTime.tryParse(day) : null,
      );
    } on Object {
      return const UnderThirteenAnswer();
    }
  }

  /// Keeps the answer, with its [day] or (after an account deletion, H-28)
  /// without. A block that is already there is stronger and stays. Its own
  /// pending file: a cut write here must not read as a block.
  Future<void> noteUnderThirteen(DateTime? day) async {
    if (await read()) return;
    await _write({
      'schemaVersion': 1,
      'blocked': false,
      'underThirteen': true,
      if (day != null) 'answeredOn': day.toIso8601String().substring(0, 10),
    }, '.note.tmp');
  }

  Future<void> _write(Map<String, Object> value, String suffix) async {
    final file = await _file();
    await file.parent.create(recursive: true);
    final pending = File('${file.path}$suffix');
    await pending.writeAsString(jsonEncode(value), flush: true);
    await pending.rename(file.path);
  }
}

/// "Under 13" was the answer on this device: no birth month and no account,
/// only that it was said and, until an account is deleted, on which day.
final class UnderThirteenAnswer {
  const UnderThirteenAnswer({this.day}) : given = true;
  const UnderThirteenAnswer._none() : given = false, day = null;

  static const none = UnderThirteenAnswer._none();

  final bool given;
  final DateTime? day;
}
