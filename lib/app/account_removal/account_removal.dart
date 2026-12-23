import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:motion_account/motion_account.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show LocalStorage;

import '../account_data_directory.dart';
import '../account_data_operations.dart';
import '../practice/own_recording/own_recording.dart';
import 'removal_receipt.dart';

/// The person's answer to "sign out".
enum SignOutChoice { removeData, keepData }

/// Where a removal stands: the word in `accounts/<uuid>.<step>-<n>`.
enum RemovalStep {
  /// Set aside, sign-out not confirmed yet.
  removing,

  /// Signed out, files still to delete.
  removed,

  /// The account itself is deleted, files still to delete.
  deleted,
}

final RegExp _setAside = RegExp(
  r'^([0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})'
  r'\.(removing|removed|deleted)-\d+$',
);

typedef PendingRemoval = ({
  String accountUserId,
  RemovalStep step,
  Directory directory,
});

/// O2-060: takes one account's data off this phone at a sign-out the person
/// asked for. A session that ends by itself never comes here.
///
/// The one step that decides is the rename of `accounts/<uuid>`. Before it
/// nothing has happened. After it the app no longer sees the data, and the
/// next start completes the sign-out ([LeftSessionStorage]) and the erase
/// ([finish]), whatever ended the process. Nothing new is written down for
/// that. Other accounts, practice without an account and phone settings are
/// not touched.
final class AccountRemoval {
  AccountRemoval({
    required this.root,
    required this.receipts,
    MotionMembershipCache? membershipCache,
    Future<void> Function() sweepRecordings = OwnRecorder.sweepLeftovers,
  }) : _membershipCache = membershipCache,
       _sweepRecordings = sweepRecordings;

  final Directory root;
  final RemovalReceipts receipts;
  final MotionMembershipCache? _membershipCache;
  final Future<void> Function() _sweepRecordings;
  ValueListenable<String?>? _userId;

  /// The removals of this run that are not finished, by account.
  final Map<String, _Running> _running = {};

  /// The same person signs in again: their results are saved again. Somebody
  /// else signs in: another person's receipt is not for them.
  void follow(ValueListenable<String?> userId) {
    _userId?.removeListener(_changed);
    _userId = userId..addListener(_changed);
    _changed();
  }

  void dispose() {
    _userId?.removeListener(_changed);
    _userId = null;
  }

  void _changed() {
    final id = _userId?.value;
    if (id == null) return;
    receipts.signedIn(id);
    final running = _running[id.toLowerCase()];
    if (running != null) {
      // The session that is being ended, not a new sign-in.
      if (running.sameSession()) return;
      running.signedOut();
    }
    AccountDataOperations.reopen(accountDataDirectory(root, id));
  }

  /// Offline the sign-out is still done on this phone and [signOut] throws;
  /// the caller gets that error after the data is gone. [sameSession] is true
  /// until the session the person wants to leave is no longer the current one.
  Future<void> signOutAndRemove({
    required String accountUserId,
    required Future<void> Function() signOut,
    required bool Function() sameSession,
  }) async {
    final directory = accountDataDirectory(root, accountUserId);
    final key = accountUserId.toLowerCase();
    final running = _running[key] = _Running(sameSession);
    try {
      running.aside = await AccountDataOperations.setAside(
        directory,
        await _free(directory),
      );
      Object? failure;
      StackTrace? trace;
      try {
        await signOut();
      } on Object catch (error, stack) {
        failure = error;
        trace = stack;
      }
      if (failure != null && sameSession()) {
        // Not signed out after all: the data comes back as it was.
        await running.aside?.rename(directory.path);
        AccountDataOperations.reopen(directory);
        Error.throwWithStackTrace(failure, trace!);
      }
      await _sweepRecordings();
      final finished = await _erase(key, running.aside);
      receipts.add(
        RemovalKind.signedOut,
        accountUserId: key,
        finished: finished,
      );
      if (failure != null) Error.throwWithStackTrace(failure, trace!);
    } finally {
      if (identical(_running[key], running)) _running.remove(key);
    }
  }

  /// What an ended process left. Read before the session is restored, for
  /// [LeftSessionStorage]. Never throws.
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
          step: RemovalStep.values.byName(match[2]!),
          directory: entry,
        ));
      }
    } on Object {
      // The next start tries again.
    }
    return found;
  }

  /// Finishes [left]. In the app [LeftSessionStorage] has already dropped the
  /// session of such an account; one that is signed in all the same (another
  /// session store) is signed out first. Never throws.
  Future<void> finish(
    List<PendingRemoval> left,
    MotionAccountClient account,
  ) async {
    final signedIn = left.any(
      (removal) =>
          removal.step == RemovalStep.removing &&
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
      final finished = await _erase(removal.accountUserId, removal.directory);
      receipts.add(
        removal.step == RemovalStep.deleted
            ? RemovalKind.accountDeleted
            : RemovalKind.signedOut,
        accountUserId: removal.accountUserId,
        finished: finished,
      );
    }
  }

  /// After an account deletion: [eraseOwn], and what an earlier sign-out of the
  /// same account could not delete, and recordings. Neither holds up the other;
  /// throws when something is left. What is left is marked first, so that the
  /// next start does not speak of a sign-out.
  Future<void> eraseDeleted(
    String accountUserId,
    Future<void> Function() eraseOwn,
  ) async {
    Object? failure;
    StackTrace? trace;
    await _sweepRecordings();
    for (final left in await pending()) {
      if (left.accountUserId != accountUserId.toLowerCase()) continue;
      final marked = Directory(_named(left.directory, RemovalStep.deleted));
      try {
        await left.directory.rename(marked.path);
      } on FileSystemException {
        // Gone, or it stays under its old name.
      }
      try {
        await _delete(marked);
        await _delete(left.directory);
      } on Object catch (error, stack) {
        failure = error;
        trace = stack;
      }
    }
    await eraseOwn();
    if (failure != null) Error.throwWithStackTrace(failure, trace!);
  }

  /// The membership answer goes first: while it is there the files that were
  /// set aside stay too, so that the next start tries both again.
  Future<bool> _erase(String accountUserId, Directory? aside) async {
    try {
      if (!await _forgetMembership(accountUserId)) {
        throw const FileSystemException('membership answer left');
      }
      if (aside != null) await _delete(aside);
      return true;
    } on Object {
      try {
        // Signed out already: a later sign-in must not be ended by the rest.
        if (aside != null) {
          await aside.rename(_named(aside, RemovalStep.removed));
        }
      } on Object {
        // Stays as it is; the next start deletes it.
      }
      return false;
    }
  }

  /// Core forgets the answer at a sign-out without waiting and without telling
  /// when it could not. The answer of another account is not touched.
  Future<bool> _forgetMembership(String accountUserId) async {
    final cache = _membershipCache;
    if (cache == null) return true;
    Future<bool> remembered() async =>
        (await cache.store.read())?.userId.toLowerCase() == accountUserId;
    if (!await remembered()) return true;
    await cache.clear();
    return !await remembered();
  }

  /// A number no earlier leftover of this account has, whatever its step.
  Future<Directory> _free(Directory directory) async {
    for (var n = 1; ; n++) {
      final target = Directory('${directory.path}.removing-$n');
      if (await target.exists()) continue;
      final later = Directory(_named(target, RemovalStep.removed));
      if (await later.exists()) continue;
      return target;
    }
  }
}

/// Two clean-ups can meet at one folder; what is gone is done.
Future<void> _delete(Directory directory) async {
  try {
    await directory.delete(recursive: true);
  } on FileSystemException {
    if (await directory.exists()) rethrow;
  }
}

/// The name of [aside] at [step]; the number stays.
String _named(Directory aside, RemovalStep step) => aside.path.replaceFirst(
  RegExp(r'\.(removing|removed)-(?=\d+$)'),
  '.${step.name}-',
);

final class _Running {
  _Running(this.sameSession);

  final bool Function() sameSession;
  Directory? aside;

  /// The person is back with a new session, which the next start must not end.
  void signedOut() {
    try {
      final directory = aside;
      aside = directory?.renameSync(_named(directory, RemovalStep.removed));
    } on Object {
      // Being deleted right now.
    }
  }
}

/// The session store of a start that has to finish a sign-out. The stored
/// session of these accounts is deleted instead of restored: a sign-out after
/// the restore is too late, because the restore can save the session again.
/// Every other session, and any session saved later, passes unchanged.
final class LeftSessionStorage extends LocalStorage {
  LeftSessionStorage(this._store, Iterable<String> accountUserIds)
    : _left = {...accountUserIds};

  final LocalStorage _store;
  final Set<String> _left;

  @override
  Future<void> initialize() => _store.initialize();

  @override
  Future<bool> hasAccessToken() async => await accessToken() != null;

  @override
  Future<String?> accessToken() async {
    final session = await _store.accessToken();
    if (session == null || !_left.contains(_owner(session))) return session;
    try {
      await _store.removePersistedSession();
    } on Object {
      // Not restored in this run either way; sign-in itself has to start.
    }
    return null;
  }

  @override
  Future<void> removePersistedSession() => _store.removePersistedSession();

  /// A session saved in this run comes from a new sign-in.
  @override
  Future<void> persistSession(String persistSessionString) {
    _left.clear();
    return _store.persistSession(persistSessionString);
  }

  static String? _owner(String session) {
    try {
      final json = jsonDecode(session) as Map;
      return ((json['user'] as Map)['id'] as String).toLowerCase();
    } on Object {
      return null;
    }
  }
}
