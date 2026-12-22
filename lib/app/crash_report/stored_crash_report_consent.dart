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
/// `schemaVersion` and `granted`. A missing, unreadable or malformed file
/// answers no and is never rewritten by a read. Whose folder it is and who may
/// say yes is decided by `AccountCrashReportConsent`.
final class FileCrashReportConsent implements CrashReportConsent {
  const FileCrashReportConsent({required this.directory});
  final Directory directory;

  static const fileName = 'ostinato.crash_report.v1.json';

  File get _file => File('${directory.path}/$fileName');

  @override
  Future<bool> granted() async {
    try {
      final file = _file;
      if (!await file.exists()) return false;
      final json = jsonDecode(await file.readAsString());
      return json is Map<String, dynamic> &&
          json['schemaVersion'] == 1 &&
          json['granted'] == true;
    } on Object {
      return false;
    }
  }

  Future<void> write(bool granted) async {
    final file = _file;
    await file.parent.create(recursive: true);
    final pending = File('${file.path}.tmp');
    await pending.writeAsString(
      jsonEncode({'schemaVersion': 1, 'granted': granted}),
      flush: true,
    );
    await pending.rename(file.path);
  }

  /// Removes the choice (and a leftover temp file). Never throws.
  static Future<void> clear(Directory directory) async {
    for (final path in [
      '${directory.path}/$fileName',
      '${directory.path}/$fileName.tmp',
    ]) {
      try {
        final f = File(path);
        if (await f.exists()) await f.delete();
      } on Object {
        // Retried by the next cleanup.
      }
    }
  }
}
