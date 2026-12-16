import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'crash_report.dart';

/// The learner's stored yes/no for crash reports (OST-007). Default no.
abstract interface class CrashReportChoice implements CrashReportConsent {
  Future<void> write(bool granted);
}

/// One device-level file (`ostinato.crash_report.v1.json`) holding only
/// `schemaVersion` and `granted`. A missing, unreadable or malformed file
/// answers no and is never rewritten by a read.
final class FileCrashReportConsent implements CrashReportChoice {
  const FileCrashReportConsent({this.directory});
  final Directory? directory;

  static const fileName = 'ostinato.crash_report.v1.json';

  Future<File> _file() async {
    final root = directory ?? await getApplicationSupportDirectory();
    return File('${root.path}/$fileName');
  }

  @override
  Future<bool> granted() async {
    try {
      final file = await _file();
      if (!await file.exists()) return false;
      final json = jsonDecode(await file.readAsString());
      return json is Map<String, dynamic> &&
          json['schemaVersion'] == 1 &&
          json['granted'] == true;
    } on Object {
      return false;
    }
  }

  @override
  Future<void> write(bool granted) async {
    final file = await _file();
    await file.parent.create(recursive: true);
    final pending = File('${file.path}.tmp');
    await pending.writeAsString(
      jsonEncode({'schemaVersion': 1, 'granted': granted}),
      flush: true,
    );
    await pending.rename(file.path);
  }

  /// Removes the choice (and a leftover temp file). Never throws.
  static Future<void> clear(Directory root) async {
    for (final path in [
      '${root.path}/$fileName',
      '${root.path}/$fileName.tmp',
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
