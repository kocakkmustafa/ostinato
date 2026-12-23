import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:motion_account/motion_account.dart';

import '../account_data_directory.dart';
import '../account_data_operations.dart';
import '../practice/own_recording/own_recording.dart';
import 'removal_receipt.dart';

/// The person's answer to "sign out".
enum SignOutChoice { removeData, keepData }

/// `accounts/<uuid>.removing-<n>`: set aside, sign-out not confirmed yet.
/// `accounts/<uuid>.removed-<n>`: signed out, files still to delete.
final RegExp _setAside = RegExp(
  r'^([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})'
  r'\.(removing|removed)-\d+$',
);

typedef PendingRemoval = ({
  String accountUserId,
  bool signedOut,
  Directory directory,
});

/// O2-060: takes one account's data off this phone at a sign-out the person
/// asked for. A session that ends by itself never comes here.
///
/// The one step that decides is the rename of `accounts/<uuid>`. Before it
/// nothing has happened. After it the app no longer sees the data, and
/// [finish] completes the sign-out and the erase at the next start,
/// whatever ended the process. Nothing new is written down for that. Other
/// accounts, practice without an account and phone settings are not touched.
final class AccountRemoval {
  AccountRemoval({
    required this.root,
    required this.receipts,
    Future<void> Function() sweepRecordings = OwnRecorder.sweepLeftovers,
  }) : _sweepRecordings = sweepRecordings;

  final Directory root;
  final RemovalReceipts receipts;
  final Future<void> Function() _sweepRecordings;
  ValueListenable<String?>? _userId;

  /// The same person signs in again: their results are saved again.
  void follow(ValueListenable<String?> userId) {
    _userId?.removeListener(_reopen);
    _userId = userId..addListener(_reopen);
    _reopen();
  }

  void dispose() {
    _userId?.removeListener(_reopen);
    _userId = null;
  }

  void _reopen() {
    final id = _userId?.value;
    if (id == null) return;
    AccountDataOperations.reopen(accountDataDirectory(root, id));
  }

  /// Offline the sign-out is still done on this phone and [signOut] throws;
  /// the caller gets that error after the data is gone.
  Future<void> signOutAndRemove({
    required String accountUserId,
    required Future<void> Function() signOut,
    required bool Function() signedIn,
  }) async {
    final directory = accountDataDirectory(root, accountUserId);
    final aside = await AccountDataOperations.setAside(
      directory,
      await _free(directory, 'removing'),
    );
    Object? failure;
    StackTrace? trace;
    try {
      await signOut();
    } on Object catch (error, stack) {
      failure = error;
      trace = stack;
    }
    if (failure != null && signedIn()) {
      // Not signed out after all: the data comes back as it was.
      if (aside != null) await aside.rename(directory.path);
      AccountDataOperations.reopen(directory);
      Error.throwWithStackTrace(failure, trace!);
    }
    await _sweepRecordings();
    receipts.add(
      RemovalKind.signedOut,
      finished: aside == null || await _erase(aside, directory),
    );
    if (failure != null) Error.throwWithStackTrace(failure, trace!);
  }

  /// What an ended process left. Read before the session is restored, so that
  /// [finish] can end that session before anything else happens. Never throws.
  Future<List<PendingRemoval>> pending() async {
    final found = <PendingRemoval>[];
    try {
      final accounts = Directory('${root.path}/accounts');
      if (!await accounts.exists()) return found;
      await for (final entry in accounts.list(followLinks: false)) {
        if (entry is! Directory) continue;
        final match = _setAside.firstMatch(
          entry.path.substring(accounts.path.length + 1),
        );
        if (match == null) continue;
        found.add((
          accountUserId: match[1]!,
          signedOut: match[2] == 'removed',
          directory: entry,
        ));
      }
    } on Object {
      // The next start tries again.
    }
    return found;
  }

  /// Finishes [left]. An account that is still signed in although its data was
  /// set aside is signed out first: otherwise the sign-out the person asked for
  /// would be forgotten. Never throws.
  Future<void> finish(
    List<PendingRemoval> left,
    MotionAccountClient account,
  ) async {
    final signedIn = left.any(
      (removal) =>
          !removal.signedOut &&
          account.currentUser?.id.toLowerCase() == removal.accountUserId,
    );
    if (signedIn) {
      try {
        await account.signOut();
      } on Object {
        // Offline: signed out on this phone, which is what counts here.
      }
    }
    for (final removal in left) {
      final original = accountDataDirectory(root, removal.accountUserId);
      receipts.add(
        RemovalKind.signedOut,
        finished: await _erase(removal.directory, original),
      );
    }
  }

  Future<bool> _erase(Directory aside, Directory original) async {
    try {
      await aside.delete(recursive: true);
      return true;
    } on Object {
      try {
        // Signed out already: a later sign-in must not be ended by the rest.
        if (!aside.path.contains('.removed-')) {
          await aside.rename((await _free(original, 'removed')).path);
        }
      } on Object {
        // Stays as it is; the next start deletes it.
      }
      return false;
    }
  }

  Future<Directory> _free(Directory directory, String step) async {
    for (var n = 1; ; n++) {
      final target = Directory('${directory.path}.$step-$n');
      if (!await target.exists()) return target;
    }
  }
}
