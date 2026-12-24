import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../account_data_directory.dart';
import '../account_data_operations.dart';
import '../practice/loop/practice_progress_store.dart' show isNewerSchema;
import 'voice_rules.dart';
import 'voice_state.dart';

/// O2-155 — the singing rules' memory, on this device, never synced (a device
/// backup can hold it), in the folder of the account (`accountUserId == null`: the local root). One file:
/// `{schemaVersion: 1, voice: {...}}`, see [VoiceState] for the fields. It is
/// never sent and goes into no statistics and no crash report. "Reset my
/// progress" and the removal of the account delete it; a reset
/// keeps the limits of today.
///
/// A file that cannot be read never opens singing: a damaged one is replaced by
/// a fresh start that is closed for today, one of a newer app stays untouched
/// and keeps sung tasks closed ([VoiceStoreUnreadable]).
final class VoiceStore {
  VoiceStore({this.directoryProvider, this.accountUserId, this.now})
    : _operations = AccountDataOperations(() async {
        final root =
            await (directoryProvider ?? getApplicationSupportDirectory)();
        return accountDataDirectory(root, accountUserId);
      });

  static const String fileName = 'v1_voice_state.v1.json';

  final Future<Directory> Function()? directoryProvider;
  final String? accountUserId;
  final DateTime Function()? now;
  final AccountDataOperations _operations;

  DateTime _now() => (now ?? DateTime.now)();

  Future<VoiceState> load() => _operations.run((directory) async {
    final file = File('${directory.path}/$fileName');
    final state = await _read(file);
    // A repaired start is kept, or its "closed for today" would never end.
    if (state.damaged) await _write(file, state);
    return state;
  }, writing: true);

  /// Reads, changes and writes in one step, so that two screens cannot undo
  /// each other's stop.
  Future<VoiceState> update(VoiceState Function(VoiceState now) change) =>
      _operations.run((directory) async {
        final file = File('${directory.path}/$fileName');
        final next = change(await _read(file));
        await _write(file, next);
        return next;
      }, writing: true);

  static Future<void> _write(File file, VoiceState state) async {
    final tmp = File('${file.path}.tmp');
    await tmp.parent.create(recursive: true);
    await tmp.writeAsString(
      jsonEncode({'schemaVersion': 1, 'voice': state.toJson()}),
      flush: true,
    );
    await tmp.rename(file.path);
  }

  /// "Reset my progress". What limits singing today is kept
  /// ([VoiceState.limitsOnly]): a reset must not open singing earlier.
  Future<void> reset() => _operations.run((directory) async {
    final file = File('${directory.path}/$fileName');
    VoiceState? kept;
    try {
      kept = (await _read(file)).limitsOnly(_now());
    } on VoiceStoreUnreadable {
      kept = _damaged();
    }
    if (kept != null) return _write(file, kept);
    for (final name in [fileName, '$fileName.tmp']) {
      final file = File('${directory.path}/$name');
      if (await file.exists()) await file.delete();
    }
  }, writing: true);

  Future<VoiceState> _read(File file) async {
    if (!await file.exists()) return const VoiceState();
    try {
      final text = utf8.decode(await file.readAsBytes());
      final decoded = jsonDecode(text) as Map<String, Object?>;
      if (isNewerSchema(decoded['schemaVersion'], 1)) {
        throw const VoiceStoreUnreadable();
      }
      if (decoded['schemaVersion'] != 1) throw const FormatException('Schema');
      return VoiceState.fromJson(decoded['voice']! as Map<String, Object?>);
    } on FormatException {
      return _damaged();
    } on TypeError {
      return _damaged();
    }
  }

  /// A stop may have been in the lost file, so today stays closed.
  VoiceState _damaged() =>
      VoiceState(openAgainAt: voiceStopForToday(_now()), damaged: true);
}

final class VoiceStoreUnreadable implements Exception {
  const VoiceStoreUnreadable();
}
