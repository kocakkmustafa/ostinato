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
Future<void> gatherCameraSummaries(
  Directory root,
  String accountUserId,
) async {
  final file = _cameraSummaryFile(root, accountUserId);
  if (!await file.exists()) return;
  final target = _accountCameraSummaryFile(root, accountUserId);
  await target.parent.create(recursive: true);
  await file.rename(target.path);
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
    },
  );
}
