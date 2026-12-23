import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:motion_content/motion_content.dart' show computeSha256Hex;

enum RemovalKind {
  /// The Yula Lab account was deleted, and its data on this phone with it.
  accountDeleted,

  /// Signed out, and the account's data was removed from this phone.
  signedOut,
}

/// What the person is shown after a removal (O2-060). It lives in memory only
/// and is never logged: no name, e-mail, account id or token is in it.
@immutable
final class RemovalReceipt {
  const RemovalReceipt({
    required this.kind,
    required this.at,
    required this.finished,
    this.number,
  });

  final RemovalKind kind;
  final DateTime at;

  /// False: something is still on this phone; the next start removes it.
  final bool finished;

  /// Only for a deleted account: the start of the one-way code that the server
  /// keeps of it. Support can check a deletion with it.
  final String? number;
}

/// The first 16 digits of the SHA-256 of the account id, in groups of four.
/// The server's deletion record holds the whole code (`user_id_digest`).
String deletionReceiptNumber(String accountUserId) {
  final code = computeSha256Hex(utf8.encode(accountUserId.toLowerCase()));
  return [
    for (var i = 0; i < 16; i += 4) code.substring(i, i + 4),
  ].join('-').toUpperCase();
}

/// The receipts that wait to be read, oldest first.
final class RemovalReceipts extends ChangeNotifier
    implements ValueListenable<RemovalReceipt?> {
  RemovalReceipts({DateTime Function() now = DateTime.now}) : _now = now;

  final DateTime Function() _now;
  final List<RemovalReceipt> _waiting = [];

  @override
  RemovalReceipt? get value => _waiting.firstOrNull;

  /// The same deletion can be reported twice: by the request and by the
  /// deletion check. The later report only says whether it is finished.
  void add(RemovalKind kind, {required bool finished, String? accountUserId}) {
    final number = kind == RemovalKind.accountDeleted && accountUserId != null
        ? deletionReceiptNumber(accountUserId)
        : null;
    final known = number == null
        ? -1
        : _waiting.indexWhere((receipt) => receipt.number == number);
    final receipt = RemovalReceipt(
      kind: kind,
      at: known < 0 ? _now() : _waiting[known].at,
      finished: finished,
      number: number,
    );
    known < 0 ? _waiting.add(receipt) : _waiting[known] = receipt;
    notifyListeners();
  }

  void dismiss() {
    if (_waiting.isEmpty) return;
    _waiting.removeAt(0);
    notifyListeners();
  }

  /// Runs the clean-up after a confirmed account deletion and reports it.
  Future<void> forDeletion(
    String accountUserId,
    Future<void> Function() erase,
  ) async {
    var finished = false;
    try {
      await erase();
      finished = true;
    } finally {
      add(
        RemovalKind.accountDeleted,
        finished: finished,
        accountUserId: accountUserId,
      );
    }
  }
}
