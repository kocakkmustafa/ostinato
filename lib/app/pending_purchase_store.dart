import 'dart:convert';
import 'dart:io';

import 'account_data_directory.dart';
import 'account_data_operations.dart';
import 'practice/loop/practice_progress_store.dart' show writeProgressFile;

/// O2-052: "a purchase of this account waits for approval in the store", kept
/// over the end of the app. Only the day it was seen last is written: no
/// product, no price, no proof. It lies in the account's folder, so a sign-out
/// that removes the data and an account deletion take it away.
///
/// The store or the server ends it. The App Store never says that a parent
/// refused, so a mark also ends by itself after [longest]. One that cannot be
/// read counts as waiting from today on, and so ends the same way.
class PendingPurchaseStore {
  PendingPurchaseStore(this.supportRoot, {DateTime Function()? now})
    : _now = now ?? DateTime.now;

  static const fileName = 'pending_purchase.v1.json';
  static const longest = Duration(days: 7);

  final Directory supportRoot;
  final DateTime Function() _now;
  final Map<String, AccountDataOperations> _operations = {};

  Future<T> _run<T>(
    String accountUserId,
    Future<T> Function(File file) operation, {
    bool writing = false,
  }) => _operations
      .putIfAbsent(
        accountUserId,
        () => AccountDataOperations(
          () async => accountDataDirectory(supportRoot, accountUserId),
        ),
      )
      .run(
        (directory) => operation(File('${directory.path}/$fileName')),
        writing: writing,
      );

  /// Whether the mark of [accountUserId] still stands.
  Future<bool> waits(String accountUserId) => _run(accountUserId, (file) async {
    if (!await file.exists()) return false;
    final now = _now().toUtc();
    try {
      final json = jsonDecode(await file.readAsString()) as Map;
      final since = DateTime.parse(json['since'] as String);
      // A later day than today would never end: the clock was changed.
      if (!since.isAfter(now)) {
        if (now.difference(since) < longest) return true;
        await _delete(file).catchError((Object _) {});
        return false;
      }
    } on Object {
      // Damaged or not readable now.
    }
    await _write(file).catchError((Object _) {});
    return true;
  });

  Future<void> note(String accountUserId) =>
      _run(accountUserId, _write, writing: true);

  Future<void> clear(String accountUserId) =>
      _run(accountUserId, _delete, writing: true);

  Future<void> _write(File file) => writeProgressFile(file, {
    'schemaVersion': 1,
    'since': _now().toUtc().toIso8601String(),
  });

  static Future<void> _delete(File file) async {
    if (await file.exists()) await file.delete();
  }
}
