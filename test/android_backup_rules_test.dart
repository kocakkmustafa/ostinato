// OST-058 (H-20 madde 2): the Android session is in flutter_secure_storage, so
// every one of its preference files must be excluded from cloud backup, the
// older full backup and device transfer. A rule that quietly drops one of them
// fails here.
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/account_data_directory.dart';
import 'package:ostinato/app/session/ostinato_session_storage.dart';
import 'package:ostinato/app/session/session_install_guard.dart';
import 'package:ostinato/app/session_store.dart';
// The plain store of supabase_flutter; tests only, no new package.
// ignore: depend_on_referenced_packages
import 'package:shared_preferences/shared_preferences.dart';

const _secureFiles = <String>[
  'FlutterSecureStorage.xml',
  'FlutterSecureKeyStorage.xml',
  'FlutterSecureStorageConfiguration.xml',
  'FlutterSecureStorageConfiguration:FlutterSecureStorage.xml',
];

// OST-197: the older, pre-migration session record and the Supabase PKCE
// verifier live in the plain shared-preferences file. It must not be backed
// up either, or a restored device would bring a stale session back. The app
// keeps no other preference there (only the session code uses
// shared_preferences), so excluding it costs no setting.
const _legacySessionFile = 'FlutterSharedPreferences.xml';

String _read(String name) =>
    File('android/app/src/main/res/xml/$name').readAsStringSync();

/// Text of one XML section, from its opening tag to its closing tag.
String _section(String xml, String tag) {
  final start = xml.indexOf('<$tag>');
  final end = xml.indexOf('</$tag>');
  expect(start, greaterThanOrEqualTo(0), reason: 'missing <$tag>');
  expect(end, greaterThan(start), reason: 'unclosed <$tag>');
  return xml.substring(start, end);
}

void expectExcludes(String section, String where) {
  for (final file in _secureFiles) {
    expect(
      section.contains('<exclude domain="sharedpref" path="$file" />'),
      isTrue,
      reason: '$where must exclude $file',
    );
  }
}

void expectExcludesLegacySession(String section, String where) {
  expect(
    section.contains('<exclude domain="sharedpref" path="$_legacySessionFile" />'),
    isTrue,
    reason: '$where must exclude $_legacySessionFile',
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('full-backup-content excludes the secure-storage files', () {
    expectExcludes(_section(_read('backup_rules.xml'), 'full-backup-content'),
        'full-backup-content');
  });

  test('cloud-backup and device-transfer exclude the secure-storage files', () {
    final xml = _read('data_extraction_rules.xml');
    expectExcludes(_section(xml, 'cloud-backup'), 'cloud-backup');
    expectExcludes(_section(xml, 'device-transfer'), 'device-transfer');
  });

  test('full-backup-content excludes the legacy shared-preferences file', () {
    expectExcludesLegacySession(
        _section(_read('backup_rules.xml'), 'full-backup-content'),
        'full-backup-content');
  });

  test('cloud-backup and device-transfer exclude the legacy shared-preferences file',
      () {
    final xml = _read('data_extraction_rules.xml');
    expectExcludesLegacySession(_section(xml, 'cloud-backup'), 'cloud-backup');
    expectExcludesLegacySession(
        _section(xml, 'device-transfer'), 'device-transfer');
  });

  // O2-078: Settings says the camera summaries are saved on this phone. The
  // names are taken from what the store really writes, for every account.
  test('no camera summary goes into a backup, on Android or iOS', () async {
    final root = Directory.systemTemp.createTempSync('o2078_backup');
    addTearDown(() => root.deleteSync(recursive: true));
    const user = '11111111-1111-4111-8111-111111111111';
    for (final id in [null, user]) {
      await SessionStore(
        directoryProvider: () async => root,
        accountUserId: id,
      ).save(
        PersistedSession(
          schemaVersion: PersistedSession.currentSchemaVersion,
          disciplineId: 'guitar',
          lessonId: 'gtr-s1-m01-02',
          completedAt: DateTime(2026, 12, 24),
          elapsedSeconds: 60,
          sampleCount: 40,
          outCount: 3,
        ),
      );
    }
    final written = [
      for (final entry in root.listSync(recursive: true))
        if (entry is File) entry.path.substring(root.path.length + 1),
    ]..sort();
    expect(written, [
      '$cameraSummaryFolder/$user.jsonl',
      '$cameraSummaryFolder/local.jsonl',
    ]);
    for (final (file, tag) in const [
      ('backup_rules.xml', 'full-backup-content'),
      ('data_extraction_rules.xml', 'cloud-backup'),
      ('data_extraction_rules.xml', 'device-transfer'),
    ]) {
      expect(
        _section(_read(file), tag),
        contains('<exclude domain="file" path="$cameraSummaryFolder/" />'),
        reason: '$file, $tag',
      );
    }
    final delegate = File('ios/Runner/AppDelegate.swift').readAsStringSync();
    expect(delegate, contains('static let name = "$cameraSummaryFolder"'));
    expect(
      delegate,
      contains(
        '    CameraSummaryFolder.keepOutOfBackup()\n'
        '    return super.application(',
      ),
    );
  });

  test('the manifest points at both rule files', () {
    final manifest = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync();
    expect(manifest, contains('android:fullBackupContent="@xml/backup_rules"'));
    expect(manifest,
        contains('android:dataExtractionRules="@xml/data_extraction_rules"'));
  });

  // O2-058: 1.0.2 shipped without any backup rule, so its backups DO hold the
  // plain session file. Android applies the INSTALLED app's rules when it
  // restores, which is what this models: each file of the old backup goes
  // through this build's rules, then the app starts on what is left. The real
  // restore on a phone is a device test.
  group('an old backup restored on a new install signs nobody in', () {
    final oldBackup = <(String, String)>{
      ('sharedpref', _legacySessionFile),
      for (final file in _secureFiles) ('sharedpref', file),
      ('file', 'ostinato.session_install.v1.json'),
      ('file', 'sessions.jsonl'),
    };
    const key = 'sb-abcd1234-auth-token';
    const session = '{"access_token":"SENTINEL","expires_at":2000}';

    for (final (file, tag) in const [
      ('backup_rules.xml', 'full-backup-content'),
      ('data_extraction_rules.xml', 'cloud-backup'),
      ('data_extraction_rules.xml', 'device-transfer'),
    ]) {
      for (final withMarker in [false, true]) {
        test('$tag, install marker in the backup: $withMarker', () async {
          final rules = _section(_read(file), tag);
          // An <include> would switch Android to an allow list.
          expect(rules, isNot(contains('<include')));
          final excluded = {
            for (final m in RegExp(
              '<exclude domain="([^"]+)" path="([^"]+)" />',
            ).allMatches(rules))
              (m[1]!, m[2]!),
          };
          final restored = oldBackup.difference(excluded);
          expect(restored, contains(('file', 'sessions.jsonl')));

          SharedPreferences.setMockInitialValues({
            if (restored.contains(('sharedpref', _legacySessionFile)))
              key: session,
          });
          FlutterSecureStorage.setMockInitialValues({
            if (restored.contains(('sharedpref', _secureFiles.first)))
              key: session,
          });
          final support = Directory.systemTemp.createTempSync('o2058_backup');
          addTearDown(() => support.deleteSync(recursive: true));
          final marker = SessionInstallMarker(directory: support);
          if (withMarker) await marker.markSet();

          final storage = (await createOstinatoSessionStorage(
            supabaseUrl: 'https://abcd1234.supabase.co',
            marker: marker,
            secureStorePlatform: true,
          ))!;
          await storage.initialize();
          expect(await storage.hasAccessToken(), isFalse);
          expect(await storage.accessToken(), isNull);
        });
      }
    }
  });
}
