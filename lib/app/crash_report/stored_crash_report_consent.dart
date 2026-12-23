import 'dart:convert';
import 'dart:io';

import 'crash_report.dart';

/// The stored yes/no for crash reports (OST-007). Default no.
abstract interface class CrashReportChoice implements CrashReportConsent {
  /// Whether the person here may say yes at all.
  Future<bool> mayGrant();

  /// Throws when the choice was not stored, also for a yes without
  /// [mayGrant].
  Future<void> write(bool granted);
}

/// The file `ostinato.crash_report.v1.json` in one folder, holding only
/// `schemaVersion` and `granted`; the yes to the usage events (O2-131) is a
/// file of its own ([name]) and may hold one day more ([day]). A missing, unreadable or malformed file
/// answers no and is never rewritten by a read. Whose folder it is and who may
/// say yes is decided by `AccountCrashReportConsent`.
final class FileCrashReportConsent implements CrashReportConsent {
  const FileCrashReportConsent({required this.directory, this.name = fileName});
  final Directory directory;
  final String name;

  static const fileName = 'ostinato.crash_report.v1.json';

  File get _file => File('${directory.path}/$name');

  @override
  Future<bool> granted() async => await _yes() != null;

  /// The day beside the yes, `YYYY-MM-DD`; null without a yes.
  Future<String?> day() async {
    final day = (await _yes())?['day'];
    return day is String ? day : null;
  }

  Future<Map<String, dynamic>?> _yes() async {
    try {
      final file = _file;
      if (!await file.exists()) return null;
      final json = jsonDecode(await file.readAsString());
      final yes =
          json is Map<String, dynamic> &&
          json['schemaVersion'] == 1 &&
          json['granted'] == true;
      return yes ? json : null;
    } on Object {
      return null;
    }
  }

  Future<void> write(bool granted, {String? day}) async {
    final file = _file;
    await file.parent.create(recursive: true);
    final pending = File('${file.path}.tmp');
    await _put(pending, granted, day);
    await pending.rename(file.path);
  }

  static Future<void> _put(File file, bool granted, [String? day]) =>
      file.writeAsString(
        jsonEncode({'schemaVersion': 1, 'granted': granted, 'day': ?day}),
        flush: true,
      );

  /// Removes the choice (and a leftover temp file). A file that cannot be
  /// deleted is overwritten with a no. Never throws.
  static Future<void> clear(
    Directory directory, [
    String name = fileName,
  ]) async {
    for (final path in [
      '${directory.path}/$name',
      '${directory.path}/$name.tmp',
    ]) {
      final f = File(path);
      try {
        if (await f.exists()) await f.delete();
      } on Object {
        try {
          await _put(f, false);
        } on Object {
          // Retried by the next cleanup.
        }
      }
    }
  }
}
