import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:motion_content/motion_content.dart' show computeSha256Hex;

enum RemovalKind {
  /// The Yula Lab account was deleted, and its data on this phone with it.
  accountDeleted,

  /// Signed out, and the account's data was removed from this phone.
  signedOut,

  /// Signed out, the data stays as chosen, but the note that lets this person
  /// start without a network could not be deleted (O2-116). A notice only.
  fileLeft,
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

  /// When the data was removed from this phone.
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

typedef _Waiting = ({String account, RemovalReceipt receipt});

/// The receipts that wait to be read, oldest first. They are for the person
/// whose data was removed: while somebody else is signed in there is none.
final class RemovalReceipts extends ChangeNotifier
    implements ValueListenable<RemovalReceipt?> {
  RemovalReceipts({DateTime Function() now = DateTime.now}) : _now = now;

  final DateTime Function() _now;
  final List<_Waiting> _waiting = [];

  /// Deletions that were read. The deletion check reports one again and again
  /// while a file cannot be deleted; the person was told once.
  final Set<String> _read = {};
  String? _signedIn;

  @override
  RemovalReceipt? get value => _waiting.firstOrNull?.receipt;

  /// Who uses the app now. Null (nobody yet, or signed out) changes nothing.
  void signedIn(String? accountUserId) {
    if (accountUserId == null) return;
    final id = _signedIn = accountUserId.toLowerCase();
    final before = _waiting.length;
    _waiting.removeWhere((waiting) => waiting.account != id);
    if (_waiting.length != before) notifyListeners();
  }

  /// [signedIn] stays known after the sign-out, so a late report about somebody
  /// else is not shown to the person who just left either.
  void add(
    RemovalKind kind, {
    required String accountUserId,
    required bool finished,
  }) {
    final id = accountUserId.toLowerCase();
    if (_signedIn != null && _signedIn != id) return;
    final deleted = kind == RemovalKind.accountDeleted;
    if (deleted && _read.contains(id)) return;
    final waiting = (
      account: id,
      receipt: RemovalReceipt(
        kind: kind,
        at: _now(),
        finished: finished,
        number: deleted ? deletionReceiptNumber(id) : null,
      ),
    );
    // One deletion can be reported twice: by the request and by the check.
    final known = _waiting.indexWhere(
      (other) => other.account == id && other.receipt.kind == kind,
    );
    known < 0 ? _waiting.add(waiting) : _waiting[known] = waiting;
    notifyListeners();
  }

  void dismiss() {
    if (_waiting.isEmpty) return;
    final (:account, :receipt) = _waiting.removeAt(0);
    if (receipt.kind == RemovalKind.accountDeleted) _read.add(account);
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
        accountUserId: accountUserId,
        finished: finished,
      );
    }
  }
}
