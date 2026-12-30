// The promises FileListeningOffStore makes when storage fails: a read failure
// counts as "not muted" and a write failure does not stop the stage.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/stage/listening_off_store.dart';

void main() {
  late Directory tmp;
  setUp(() async => tmp = await Directory.systemTemp.createTemp('o2_loff'));
  tearDown(() => tmp.delete(recursive: true));

  FileListeningOffStore storeAt(String path) =>
      FileListeningOffStore(directoryProvider: () async => Directory(path));

  group('directory provider throws', () {
    // Not a file system error: a platform channel can fail with other types.
    final store = FileListeningOffStore(
      directoryProvider: () async => throw StateError('no support directory'),
    );

    test('reading answers not muted', () async {
      expect(await store.settingsHintMuted(), isFalse);
    });

    test('muting completes without an error', () async {
      await expectLater(store.muteSettingsHint(), completes);
    });
  });

  test('marker cannot be written: muting completes, stays not muted', () async {
    // A regular file where the directory should be: fails for root too.
    final notADirectory = await File('${tmp.path}/plain-file').create();
    final store = storeAt(notADirectory.path);

    await expectLater(store.muteSettingsHint(), completes);
    expect(await store.settingsHintMuted(), isFalse);
  });

  test('a missing directory is created and the mute is remembered', () async {
    final missing = '${tmp.path}/not/there/yet';
    expect(Directory(missing).existsSync(), isFalse);

    await storeAt(missing).muteSettingsHint();

    expect(Directory(missing).existsSync(), isTrue);
    expect(await storeAt(missing).settingsHintMuted(), isTrue);
  });
}
