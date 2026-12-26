import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:motion_account/motion_account.dart';

import 'account_data_directory.dart' show deviceOnlyFolder;

/// One small JSON record in one file on the device. A file that is missing,
/// unreadable or not what this build wrote reads as "no record". Operations
/// run in the order they were asked, so a late write can never outlive a
/// clear; a failed one does not block the next.
final class _RecordFile {
  _RecordFile(this.directory, this.name);

  final Directory directory;
  final String name;

  // The queue never fails: each link swallows the error its own caller gets.
  Future<void> _tail = Future<void>.value();

  File get _file => File('${directory.path}/$name');
  File get _pending => File('${_file.path}.tmp');

  Future<T> _inOrder<T>(Future<T> Function() operation) {
    final run = _tail.then((_) => operation());
    _tail = run.then<void>((_) {}, onError: (Object _) {});
    return run;
  }

  /// The record as it was written, before it is understood.
  Future<Object?> read() => _inOrder(_readNow);

  Future<Object?> _readNow() async {
    try {
      final file = _file;
      if (!await file.exists()) return null;
      final json = jsonDecode(await file.readAsString());
      if (json is! Map || json['schemaVersion'] != 1) return null;
      return json['record'];
    } on Object {
      return null;
    }
  }

  Future<void> write(Map<String, Object?> record) => _inOrder(() async {
    await directory.create(recursive: true);
    final pending = _pending;
    try {
      await pending.writeAsString(
        jsonEncode({'schemaVersion': 1, 'record': record}),
        flush: true,
      );
      await pending.rename(_file.path);
    } on Object {
      try {
        if (await pending.exists()) await pending.delete();
      } on Object {
        // The write already failed; this is only tidying.
      }
      rethrow;
    }
  });

  Future<void> clear() => _inOrder(_delete);

  /// Clears unless the record passes [keep]; no write comes in between.
  Future<void> clearUnless(bool Function(Object? record) keep) =>
      _inOrder(() async {
        if (!keep(await _readNow())) await _delete();
      });

  Future<void> _delete() async {
    Object? failure;
    StackTrace? trace;
    for (final file in [_file, _pending]) {
      try {
        // Core relies on hearing that a record may still be there. exists() and
        // delete() call a file they cannot reach "not found"; length() does not.
        await file.length();
        await file.delete();
      } on PathNotFoundException {
        continue;
      } on Object catch (error, stack) {
        if (failure == null) {
          failure = error;
          trace = stack;
        }
      }
    }
    if (failure != null) Error.throwWithStackTrace(failure, trace!);
  }
}

/// Keeps Core's last server-verified membership answer in one file on the
/// device (OST-083, DEN-KT-03). It lets a signed-in user open paid content
/// right after the app starts, and for up to seven days without a connection,
/// while Core asks the server in the background.
///
/// The file holds only the answer itself: the account UUID, the app name, the
/// two membership flags and the time the server gave it. No token, receipt,
/// e-mail or secret, and nothing leaves the device. Core forgets it on
/// sign-out, on a change of account and on account deletion
/// ([MotionMembershipCache.clear]).
///
/// The file is only an optimisation: one that is missing, unreadable or not
/// what this build wrote reads as "no record", and Core asks the server.
final class OstinatoMembershipRecordStore implements MotionMembershipStore {
  OstinatoMembershipRecordStore({required this.directory});

  final Directory directory;
  late final _file = _RecordFile(directory, 'ostinato.membership.v1.json');

  @override
  Future<MotionMembershipRecord?> read() async =>
      MotionMembershipRecord.fromJson(await _file.read());

  @override
  Future<void> write(MotionMembershipRecord record) =>
      _file.write(record.toJson());

  @override
  Future<void> clear() => _file.clear();
}

/// Keeps who the server confirmed last on this phone, and when (O2-116). Core
/// lets that person in when the app starts without a network, for seven days.
///
/// The file holds the account UUID and the time, no token, e-mail or secret,
/// and opens nothing without that person's stored session. It lies in
/// [deviceOnlyFolder], outside every device backup, and nothing leaves the
/// device. Core clears it on sign-out, on "continue as guest", on any refusal
/// and on account deletion.
final class OstinatoLastConfirmationStore
    implements MotionLastConfirmationStore {
  OstinatoLastConfirmationStore({required this.supportRoot});

  final Directory supportRoot;
  late final _file = _RecordFile(
    Directory('${supportRoot.path}/$deviceOnlyFolder'),
    'ostinato.confirmed.v1.json',
  );

  @override
  Future<MotionLastConfirmation?> read() async =>
      MotionLastConfirmation.fromJson(await _file.read());

  @override
  Future<void> write(MotionLastConfirmation confirmation) =>
      _file.write(confirmation.toJson());

  @override
  Future<void> clear() => _file.clear();

  /// Clears the record of [userId], whose account is deleted. The record of
  /// another person stays: nobody refused them. An unreadable one goes.
  Future<void> forget(String userId) => _file.clearUnless((record) {
    final kept = MotionLastConfirmation.fromJson(record)?.userId;
    return kept != null && kept.toLowerCase() != userId.toLowerCase();
  });
}
