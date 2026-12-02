import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:motion_account/motion_account.dart';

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
/// Operations run in the order they were asked, so a late write can never
/// outlive a clear; a failed one does not block the next.
final class OstinatoMembershipRecordStore implements MotionMembershipStore {
  OstinatoMembershipRecordStore({required this.directory});

  final Directory directory;

  // The queue never fails: each link swallows the error its own caller gets.
  Future<void> _tail = Future<void>.value();

  File get _file => File('${directory.path}/ostinato.membership.v1.json');
  File get _pending => File('${_file.path}.tmp');

  Future<T> _inOrder<T>(Future<T> Function() operation) {
    final run = _tail.then((_) => operation());
    _tail = run.then<void>((_) {}, onError: (Object _) {});
    return run;
  }

  @override
  Future<MotionMembershipRecord?> read() => _inOrder(() async {
    try {
      final file = _file;
      if (!await file.exists()) return null;
      final json = jsonDecode(await file.readAsString());
      if (json is! Map || json['schemaVersion'] != 1) return null;
      return MotionMembershipRecord.fromJson(json['record']);
    } on Object {
      return null;
    }
  });

  @override
  Future<void> write(MotionMembershipRecord record) => _inOrder(() async {
    await directory.create(recursive: true);
    final pending = _pending;
    try {
      await pending.writeAsString(
        jsonEncode({'schemaVersion': 1, 'record': record.toJson()}),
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

  @override
  Future<void> clear() => _inOrder(() async {
    Object? failure;
    StackTrace? trace;
    for (final file in [_file, _pending]) {
      try {
        if (await file.exists()) await file.delete();
      } on Object catch (error, stack) {
        if (failure == null) {
          failure = error;
          trace = stack;
        }
      }
    }
    if (failure != null) Error.throwWithStackTrace(failure, trace!);
  });
}
