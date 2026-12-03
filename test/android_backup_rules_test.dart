// OST-058 (H-20 madde 2): the Android session is in flutter_secure_storage, so
// every one of its preference files must be excluded from cloud backup, the
// older full backup and device transfer. A rule that quietly drops one of them
// fails here.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const _secureFiles = <String>[
  'FlutterSecureStorage.xml',
  'FlutterSecureKeyStorage.xml',
  'FlutterSecureStorageConfiguration.xml',
  'FlutterSecureStorageConfiguration:FlutterSecureStorage.xml',
];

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

void main() {
  test('full-backup-content excludes the secure-storage files', () {
    expectExcludes(_section(_read('backup_rules.xml'), 'full-backup-content'),
        'full-backup-content');
  });

  test('cloud-backup and device-transfer exclude the secure-storage files', () {
    final xml = _read('data_extraction_rules.xml');
    expectExcludes(_section(xml, 'cloud-backup'), 'cloud-backup');
    expectExcludes(_section(xml, 'device-transfer'), 'device-transfer');
  });

  test('the manifest points at both rule files', () {
    final manifest = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync();
    expect(manifest, contains('android:fullBackupContent="@xml/backup_rules"'));
    expect(manifest,
        contains('android:dataExtractionRules="@xml/data_extraction_rules"'));
  });
}
