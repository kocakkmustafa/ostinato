import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:motion_account/motion_account.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show LocalStorage;

import '../account_data_directory.dart';
import '../account_data_operations.dart';
import '../practice/own_recording/own_recording.dart';
import '../session/stored_session_owner.dart';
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
    Future<void> Function(String accountUserId)? forgetConfirmation,
    Future<void> Function() sweepRecordings = OwnRecorder.sweepLeftovers,
  }) : _membershipCache = membershipCache,
       _forgetConfirmation = forgetConfirmation,
       _sweepRecordings = sweepRecordings;

  final Directory root;
  final RemovalReceipts receipts;
  final MotionMembershipCache? _membershipCache;

  /// O2-116: takes away who may start without a network; throws when it stays.
  final Future<void> Function(String accountUserId)? _forgetConfirmation;
  final Future<void> Function() _sweepRecordings;
  Future<void> _last = Future.value();
  ValueListenable<String?>? _userId;

  /// The removals of this run that are not finished, by account.
  final Map<String, _Running> _running = {};

  /// [finish] left an entry for the next start.
  bool _sessionsLeft = false;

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
    if (_sessionsLeft) _backAgain(id.toLowerCase());
    AccountDataOperations.reopen(accountDataDirectory(root, id));
  }

  /// A new sign-in of [accountUserId]: the next start only deletes the files
  /// that were set aside, it does not end this session.
  void _backAgain(String accountUserId) {
    for (final left in _pendingNow()) {
      if (left.accountUserId != accountUserId ||
          left.step != RemovalStep.removing) {
        continue;
      }
      try {
        left.directory.renameSync(_named(left.directory, RemovalStep.removed));
      } on FileSystemException {
        // The next start asks for a new sign-in.
      }
    }
  }

  /// Before the sign-out: when the phone's storage fails in the middle of it,
  /// the session can stay stored, and must then not open without a network.
  /// False: it is still there, or its store does not answer.
  Future<bool> _confirmationForgotten(String accountUserId) async {
    try {
      await _forgetConfirmation
          ?.call(accountUserId)
          .timeout(const Duration(seconds: 2));
      return true;
    } on Object {
      return false;
    }
  }

  /// Signs [account] out; its data stays. The sign-out itself never waits for
  /// a confirmation that cannot be forgotten: nobody is kept signed in by a
  /// full disk. The person is told instead.
  Future<void> signOutAndKeep(MotionAccountClient account) async {
    final id = account.currentUser?.id;
    if (id == null) return account.signOut();
    final forgotten = await _confirmationForgotten(id);
    // Whoever is signed in by now keeps their session.
    if (account.currentUser?.id != id) return;
    try {
      await account.signOut();
    } finally {
      if (!forgotten) {
        receipts.add(RemovalKind.fileLeft, accountUserId: id, finished: false);
      }
    }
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
      try {
        running.aside = await AccountDataOperations.setAside(
          directory,
          await _free(directory),
          gather: () async {
            await gatherCameraSummaries(root, key);
            await gatherDamagedCopies(root, key);
          },
        );
      } on Object {
        await _gatheredBack(key);
        rethrow;
      }
      Object? failure;
      StackTrace? trace;
      final forgotten = await _confirmationForgotten(key);
      try {
        await signOut();
      } on Object catch (error, stack) {
        failure = error;
        trace = stack;
      }
      if (failure != null && sameSession()) {
        // Not signed out after all: the data comes back as it was.
        await running.aside?.rename(directory.path);
        await _gatheredBack(key);
        AccountDataOperations.reopen(directory);
        Error.throwWithStackTrace(failure, trace!);
      }
      await _sweepRecordings();
      final finished = await _erase(key, running.aside);
      receipts.add(
        RemovalKind.signedOut,
        accountUserId: key,
        finished: finished && forgotten,
      );
      if (failure != null) Error.throwWithStackTrace(failure, trace!);
    } finally {
      if (identical(_running[key], running)) _running.remove(key);
    }
  }

  /// The account stays: its camera summaries and damaged copies leave the
  /// account folder again, so that no device backup takes them.
  Future<void> _gatheredBack(String accountUserId) async {
    try {
      await AccountDataOperations(
        () async => accountDataDirectory(root, accountUserId),
      ).run((directory) async {
        await cameraSummaryFile(root, accountUserId);
        await damagedCopies(directory);
      });
    } on Object {
      // Still readable where it is; the next start or use of the store moves it.
    }
  }

  /// What an ended process left. Read before the session is restored, for
  /// [LeftSessionStorage]. Never throws.
  Future<List<PendingRemoval>> pending() async {
    return _pendingNow();
  }

  List<PendingRemoval> _pendingNow() {
    final found = <PendingRemoval>[];
    try {
      final accounts = Directory('${root.path}/accounts');
      if (!accounts.existsSync()) return found;
      for (final entry in accounts.listSync(followLinks: false)) {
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
  ///
  /// [sessionsDropped] false: the session store is not done with such an
  /// account; files and receipt wait for a start in which it is.
  Future<void> finish(
    List<PendingRemoval> left,
    MotionAccountClient account, {
    bool sessionsDropped = true,
  }) async {
    final signedIn = left.any(
      (removal) =>
          removal.step == RemovalStep.removing &&
          account.currentUser?.id.toLowerCase() == removal.accountUserId,
    );
    if (signedIn) {
      await _confirmationForgotten(account.currentUser!.id);
      try {
        await account.signOut();
      } on Object {
        // Offline: signed out on this phone, which is what counts here.
      }
    }
    _sessionsLeft = !sessionsDropped;
    await _oneByOne(() async {
      for (final removal in left) {
        if (!sessionsDropped && removal.step == RemovalStep.removing) continue;
        // Gone or renamed: the account was deleted meanwhile, and [eraseDeleted]
        // reports that.
        if (!await removal.directory.exists()) continue;
        final deleted = removal.step == RemovalStep.deleted;
        final erased = await _erase(removal.accountUserId, removal.directory);
        // The deletion check erases the account's own folder; it needs a
        // connection and may still be to come.
        final own = accountDataDirectory(root, removal.accountUserId);
        receipts.add(
          deleted ? RemovalKind.accountDeleted : RemovalKind.signedOut,
          accountUserId: removal.accountUserId,
          finished: erased && !(deleted && await own.exists()),
        );
      }
    });
  }

  /// After an account deletion: [eraseOwn], and what an earlier sign-out of the
  /// same account could not delete, and recordings. Neither holds up the other;
  /// throws when something is left.
  ///
  /// Up to the first await two things have happened: the leftovers are marked,
  /// so that no later start speaks of a sign-out, and [eraseOwn] has denied the
  /// account.
  Future<void> eraseDeleted(
    String accountUserId,
    Future<void> Function() eraseOwn,
  ) async {
    final id = accountUserId.toLowerCase();
    for (final left in _pendingNow()) {
      if (left.accountUserId != id) continue;
      try {
        left.directory.renameSync(_named(left.directory, RemovalStep.deleted));
      } on FileSystemException {
        // It is deleted below under the name it has.
      }
    }
    await Future.wait([
      Future.sync(eraseOwn),
      _oneByOne(() async {
        await _sweepRecordings();
        for (final left in _pendingNow()) {
          if (left.accountUserId == id) await _delete(left.directory);
        }
      }),
    ]);
  }

  /// Two clean-ups in one folder would report each other's work as a failure.
  Future<void> _oneByOne(Future<void> Function() work) {
    final done = _last.then((_) => work());
    _last = done.then((_) {}, onError: (Object _) {});
    return done;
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
      if (RemovalStep.values.any(
        (step) => Directory(_named(target, step)).existsSync(),
      )) {
        continue;
      }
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
final class LeftSessionStorage extends LocalStorage
    implements MotionSignOutNote {
  LeftSessionStorage(
    this._store,
    Iterable<String> accountUserIds, {
    this.onDropped,
  }) : _left = {...accountUserIds};

  final LocalStorage _store;
  final Set<String> _left;

  /// Told once at the start: whether the store is done with these sessions.
  final void Function(bool dropped)? onDropped;

  @override
  Future<void> initialize() async {
    await _store.initialize();
    final store = _store;
    onDropped?.call(
      store is SessionOwnerStore
          ? await (store as SessionOwnerStore).dropSessionsOf({..._left})
          : await _drop(),
    );
  }

  /// For a store that is only what it serves.
  Future<bool> _drop() async {
    try {
      await accessToken();
      return !_left.contains(storedSessionOwner(await _store.accessToken()));
    } on Object {
      return false;
    }
  }

  @override
  Future<bool> hasAccessToken() async => await accessToken() != null;

  @override
  Future<String?> accessToken() async {
    final session = await _store.accessToken();
    if (!_left.contains(storedSessionOwner(session))) return session;
    try {
      await _store.removePersistedSession();
    } on Object {
      // Not restored in this run either way; sign-in itself has to start.
    }
    return null;
  }

  @override
  Future<void> removePersistedSession() => _store.removePersistedSession();

  /// A store that keeps no note has nothing to do before the removal.
  @override
  Future<void> noteSignedOut() async {
    if (_store case final MotionSignOutNote store) await store.noteSignedOut();
  }

  /// A session saved in this run comes from a new sign-in.
  @override
  Future<void> persistSession(String persistSessionString) {
    _left.clear();
    return _store.persistSession(persistSessionString);
  }
}
