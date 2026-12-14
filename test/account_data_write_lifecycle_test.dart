import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/account_data_directory.dart';
import 'package:ostinato/app/account_data_operations.dart';
import 'support/legacy_session_journal.dart';

void main() {
  const first = '11111111-1111-4111-8111-111111111111';
  const second = '22222222-2222-4222-8222-222222222222';
  late Directory root;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('ostinato-data-lifecycle-');
  });
  tearDown(() async => root.delete(recursive: true));

  LegacySessionEntry session(String lesson) => LegacySessionEntry(
    schemaVersion: LegacySessionEntry.legacySchemaVersion,
    disciplineId: 'guitar',
    lessonId: lesson,
    completedAt: DateTime.utc(2026, 10, 1),
    elapsedSeconds: 30,
    sampleCount: 3,
    outCount: 0,
  );

  test('late session path cannot recreate a deleted account', () async {
    final directory = Completer<Directory>();
    final store = LegacySessionJournal(
      directoryProvider: () => directory.future,
      accountUserId: first,
    );
    final pending = store.save(session('late'));
    final rejected = expectLater(pending, throwsStateError);
    await deleteAccountData(root, first);
    directory.complete(root);
    await rejected;
    expect(await accountDataDirectory(root, first).exists(), isFalse);
  });

  test(
    'deletion fences new writers and preserves guest and other account',
    () async {
      // B9: the removed guitar progress store stood in as a second writer;
      // the session journal now carries the guest / other-account checks.
      LegacySessionJournal sessions(String? id) => LegacySessionJournal(
        directoryProvider: () async => root,
        accountUserId: id,
      );
      await sessions(null).save(session('guest'));
      await sessions(second).save(session('other'));
      await deleteAccountData(root, first);
      await deleteAccountData(root, first);

      await expectLater(
        sessions(first).save(session('stale')),
        throwsStateError,
      );
      expect((await sessions(null).lastSession())?.lessonId, 'guest');
      expect((await sessions(second).lastSession())?.lessonId, 'other');
      expect(await accountDataDirectory(root, first).exists(), isFalse);
    },
  );

  test('deletion joins a write already inside the account directory', () async {
    final entered = Completer<void>();
    final release = Completer<void>();
    final owned = accountDataDirectory(root, first);
    final operations = AccountDataOperations(() async => owned);
    final pending = operations.run((directory) async {
      await directory.create(recursive: true);
      entered.complete();
      await release.future;
      await File('${directory.path}/admitted.txt').writeAsString('finished');
    }, writing: true);
    await entered.future;
    var deleted = false;
    final cleanup = deleteAccountData(root, first).then((_) => deleted = true);
    await Future<void>.delayed(Duration.zero);
    expect(deleted, isFalse);
    release.complete();
    await pending;
    await cleanup;
    expect(await owned.exists(), isFalse);
    await expectLater(
      LegacySessionJournal(
        directoryProvider: () async => root,
        accountUserId: first,
      ).save(session('late')),
      throwsStateError,
    );
  });

  test(
    'a filesystem failure leaves later operations and deletion usable',
    () async {
      final owned = accountDataDirectory(root, first);
      final operations = AccountDataOperations(() async => owned);
      await expectLater(
        operations.run(
          (directory) => File('${directory.path}/missing').readAsString(),
        ),
        throwsA(isA<FileSystemException>()),
      );
      await operations.run((directory) async {
        await directory.create(recursive: true);
        await File('${directory.path}/recovered').writeAsString('saved');
      }, writing: true);
      expect(await File('${owned.path}/recovered').readAsString(), 'saved');
      await deleteAccountData(root, first);
      expect(await owned.exists(), isFalse);
    },
  );
}
