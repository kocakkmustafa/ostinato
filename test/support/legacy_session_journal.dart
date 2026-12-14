import 'dart:convert';
import 'dart:io';

import 'package:ostinato/app/account_data_directory.dart';
import 'package:ostinato/app/account_data_operations.dart';

/// One line of the retired `sessions.jsonl` journal (schema `v: 1`).
///
/// The practice-session screen and its store were removed (OST-074), but older
/// installs can still hold this file at the support root (guest) or under
/// `accounts/<uuid>/`. Account deletion must keep erasing it, so the tests
/// write the legacy bytes directly: same file name, same JSON keys.
final class LegacySessionEntry {
  const LegacySessionEntry({
    required this.schemaVersion,
    required this.disciplineId,
    required this.lessonId,
    required this.completedAt,
    required this.elapsedSeconds,
    required this.sampleCount,
    required this.outCount,
  });

  static const int legacySchemaVersion = 1;

  final int schemaVersion;
  final String disciplineId;
  final String lessonId;
  final DateTime completedAt;
  final int elapsedSeconds;
  final int sampleCount;
  final int outCount;

  Map<String, Object?> toJson() => <String, Object?>{
    'v': schemaVersion,
    'disciplineId': disciplineId,
    'lessonId': lessonId,
    'completedAt': completedAt.toIso8601String(),
    'elapsedSeconds': elapsedSeconds,
    'sampleCount': sampleCount,
    'outCount': outCount,
  };
}

/// Test-only writer of the legacy `sessions.jsonl`. It goes through the live
/// [AccountDataOperations] queue, exactly as every account-owned writer does,
/// so retirement fencing (`StateError` after deletion) is still exercised.
final class LegacySessionJournal {
  LegacySessionJournal({this.directoryProvider, this.accountUserId})
    : _operations = AccountDataOperations(() async {
        final root =
            await (directoryProvider ?? () async => Directory.systemTemp)();
        return accountDataDirectory(root, accountUserId);
      });

  final Future<Directory> Function()? directoryProvider;
  final String? accountUserId;
  final AccountDataOperations _operations;

  Future<void> save(LegacySessionEntry entry) =>
      _operations.run((directory) async {
        final f = File('${directory.path}/sessions.jsonl');
        await f.parent.create(recursive: true);
        await f.writeAsString(
          '${jsonEncode(entry.toJson())}\n',
          mode: FileMode.append,
          flush: true,
        );
      }, writing: true);

  /// Lesson id of the last line, or null when the file is absent.
  Future<LegacySessionLesson?> lastSession() =>
      _operations.run((directory) async {
        final f = File('${directory.path}/sessions.jsonl');
        if (!f.existsSync()) return null;
        final lines = (await f.readAsString())
            .split('\n')
            .where((l) => l.trim().isNotEmpty)
            .toList();
        if (lines.isEmpty) return null;
        final decoded = jsonDecode(lines.last) as Map<String, Object?>;
        return LegacySessionLesson(decoded['lessonId']! as String);
      });
}

final class LegacySessionLesson {
  const LegacySessionLesson(this.lessonId);
  final String lessonId;
}
