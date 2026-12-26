import 'dart:io';

import 'account_data_operations.dart';
import 'account_root_files.dart';

final RegExp _canonicalAccountUuid = RegExp(
  r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
);

/// Keeps local history under the signed-in Motion identity. A null identity
/// retains the pre-account local path; it is never silently assigned to a new
/// user. Supabase user IDs are UUIDs, so rejecting any other path segment also
/// prevents traversal if a caller supplies a malformed ID.
Directory accountDataDirectory(Directory root, String? accountUserId) {
  if (accountUserId == null) return root;
  final valid = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
  );
  if (!valid.hasMatch(accountUserId)) {
    throw ArgumentError.value(accountUserId, 'accountUserId', 'Expected UUID');
  }
  return Directory('${root.path}/accounts/${accountUserId.toLowerCase()}');
}

/// O2-078: the camera summaries of every account live together in this folder
/// of the support directory and not in `accounts/<uuid>`, so that one fixed
/// path keeps them out of the device backup: Android's rules know no
/// wildcards (`backup_rules.xml`, `data_extraction_rules.xml`), and iOS marks
/// the folder at every start (`AppDelegate.swift`). The folder itself is never
/// deleted, only the files in it.
const cameraSummaryFolder = 'camera_summaries';

File _cameraSummaryFile(Directory root, String? accountUserId) => File(
  '${root.path}/$cameraSummaryFolder/'
  '${accountUserId?.toLowerCase() ?? 'local'}.jsonl',
);

File _accountCameraSummaryFile(Directory root, String? accountUserId) =>
    File('${accountDataDirectory(root, accountUserId).path}/sessions.jsonl');

/// The summary file of [accountUserId]. A `sessions.jsonl` in the account's own
/// folder (older builds, or a sign-out that did not happen) is taken in first.
/// Runs on the account's queue ([AccountDataOperations]).
Future<File> cameraSummaryFile(Directory root, String? accountUserId) async {
  final old = _accountCameraSummaryFile(root, accountUserId);
  final file = _cameraSummaryFile(root, accountUserId);
  if (!await old.exists()) return file;
  await file.parent.create(recursive: true);
  if (await file.exists()) {
    // The app never leaves both; the newer place counts.
    await old.delete();
    return file;
  }
  return old.rename(file.path);
}

/// Before `accounts/<uuid>` is set aside (O2-060): the summaries go into it, so
/// that the one rename takes them too, and brings them back when the sign-out
/// did not happen.
Future<void> gatherCameraSummaries(Directory root, String accountUserId) async {
  final file = _cameraSummaryFile(root, accountUserId);
  if (!await file.exists()) return;
  final target = _accountCameraSummaryFile(root, accountUserId);
  await target.parent.create(recursive: true);
  await file.rename(target.path);
}

/// O2-078: kept out of the device backup like [cameraSummaryFolder], for what is
/// of no use on another phone: the setup results, and the copies of damaged
/// files (`damaged/<uuid>`, `damaged/local`). The folder is never deleted.
const deviceOnlyFolder = 'device_only';

/// The name of a damaged file that was set aside: `<name>.corrupt-<date>[-n]`.
final RegExp damagedCopyName = RegExp(
  r'\.corrupt-(\d{4}-\d{2}-\d{2})(?:-(\d+))?$',
);

/// O2-087: the empty mark "not told yet" of a damaged file lies beside its copy
/// and goes everywhere with it: another phone never had that file.
File untoldMark(String path) {
  final end = path.lastIndexOf('/');
  final copies = _damagedCopies(Directory(path.substring(0, end)));
  return File('${copies.path}/${path.substring(end + 1)}$_untoldEnd');
}

const _untoldEnd = '.untold';

/// Where the copies of the files in [accountDirectory] belong; that is the
/// support directory itself or `accounts/<uuid>` ([accountDataDirectory]).
Directory _damagedCopies(Directory accountDirectory) {
  final parts = accountDirectory.path.split('/');
  final account =
      parts.length > 2 &&
      parts[parts.length - 2] == 'accounts' &&
      _canonicalAccountUuid.hasMatch(parts.last);
  final root = account
      ? accountDirectory.parent.parent.path
      : accountDirectory.path;
  return Directory(
    '$root/$deviceOnlyFolder/damaged/${account ? parts.last : 'local'}',
  );
}

Future<void> _moveDamagedCopies(Directory from, Directory to) async {
  if (!await from.exists()) return;
  final copies = [
    await for (final entry in from.list(followLinks: false))
      if (entry is File &&
          (damagedCopyName.hasMatch(entry.path) ||
              entry.path.endsWith(_untoldEnd)))
        entry,
  ];
  if (copies.isEmpty) return;
  await to.create(recursive: true);
  for (final copy in copies) {
    final name = copy.uri.pathSegments.last;
    var target = File('${to.path}/$name');
    // An older build, installed again in between, can have used the name too;
    // then the next free number is taken, never another copy's place.
    final m = damagedCopyName.firstMatch(name);
    if (m == null) {
      try {
        await copy.rename(target.path); // A mark: one is enough.
      } on FileSystemException {
        // A screen that tells it just now deletes it without waiting its turn.
        if (await copy.exists()) rethrow;
      }
      continue;
    }
    final stem = '${name.substring(0, m.start)}.corrupt-${m[1]}';
    for (
      var n = (int.tryParse(m[2] ?? '') ?? 1) + 1;
      await target.exists();
      n++
    ) {
      target = File('${to.path}/$stem-$n');
    }
    await copy.rename(target.path);
  }
}

/// The folder with the damaged copies of [accountDirectory]; it may not exist.
/// Copies next to the files (older builds, or a sign-out that did not happen)
/// are taken in first. Runs on the account's queue ([AccountDataOperations]).
Future<Directory> damagedCopies(Directory accountDirectory) async {
  final copies = _damagedCopies(accountDirectory);
  await _moveDamagedCopies(accountDirectory, copies);
  return copies;
}

/// At every start, for the phone itself and every account on it: the damaged
/// copies and the camera summaries of an older build leave the device backup
/// too. Never throws; the next start tries again. One account's error does not
/// keep the files of the others in the backup.
Future<void> settleDamagedCopies(Directory root) async {
  var ids = const <String>[];
  try {
    ids = await localAccountIds(root);
  } on Object {
    // The files of the phone itself are still taken.
  }
  for (final id in [null, ...ids]) {
    final operations = AccountDataOperations(
      () async => accountDataDirectory(root, id),
    );
    for (final settle in <Future<Object> Function(Directory)>[
      damagedCopies,
      (_) => cameraSummaryFile(root, id),
    ]) {
      try {
        await operations.run(settle);
      } on Object {
        // Still readable where they are.
      }
    }
  }
}

/// As [gatherCameraSummaries], for the damaged copies of the account.
Future<void> gatherDamagedCopies(Directory root, String accountUserId) {
  final directory = accountDataDirectory(root, accountUserId);
  return _moveDamagedCopies(_damagedCopies(directory), directory);
}

/// Lists only canonical account directories created by this app. Links and
/// unrelated files are never offered to the shared deletion-receipt check.
Future<List<String>> localAccountIds(Directory root) async {
  final accounts = Directory('${root.path}/accounts');
  if (await FileSystemEntity.type(accounts.path, followLinks: false) !=
      FileSystemEntityType.directory) {
    return <String>[];
  }
  final ids = <String>[];
  await for (final entry in accounts.list(followLinks: false)) {
    if (entry is! Directory) continue;
    final name = entry.path.substring(accounts.path.length + 1);
    if (_canonicalAccountUuid.hasMatch(name)) ids.add(name);
  }
  return ids..sort();
}

/// Called only after verified common-account deletion, with the user ID
/// captured before remote sign-out. Switching keeps local data; a sign-out keeps
/// it unless the person asks to remove it (`AccountRemoval`, O2-060).
Future<void> deleteAccountData(
  Directory root,
  String accountUserId, {
  Future<void>? beforeErase,
}) {
  final directory = accountDataDirectory(root, accountUserId);
  // OST-044 (C), H-28: the personal files in the support root go too (the
  // consent token and the age gate answer; an under-13 result stays as the
  // minimal marker). They run inside the erase attempt, so callers still get
  // the one shared Future and the validation error stays synchronous.
  return AccountDataOperations.delete(
    directory,
    beforeErase: beforeErase,
    beforeDirectoryDelete: () async {
      await eraseDeviceRootPersonalFiles(root);
      // An error here fails the attempt while the account folder still exists,
      // so the deletion check finds the account again and repeats it.
      final summaries = _cameraSummaryFile(root, accountUserId);
      if (await summaries.exists()) await summaries.delete();
      final copies = _damagedCopies(directory);
      if (await copies.exists()) await copies.delete(recursive: true);
    },
  );
}
