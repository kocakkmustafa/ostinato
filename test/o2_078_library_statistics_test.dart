// O2-078: usage statistics of Google's camera library are off on Android. The
// proof is the byte code of the versions below (PRIVACY-DECLARATIONS-2.0.md);
// a new version has to be read again before its number is written here.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const _service =
    'com.google.android.datatransport.runtime.backends.TransportBackendDiscovery';

void main() {
  test('the transport service is taken out of the merged manifest', () {
    final entries = <String>[];
    for (final file in Directory(
      'android/app/src',
    ).listSync(recursive: true).whereType<File>()) {
      if (!file.path.endsWith('AndroidManifest.xml')) continue;
      final xml = file.readAsStringSync().replaceAll(
        RegExp('<!--.*?-->', dotAll: true),
        '',
      );
      for (final element in RegExp(
        '<[^>]*datatransport[^>]*>',
      ).allMatches(xml)) {
        final flat = element[0]!.replaceAll(RegExp(r'\s+'), ' ');
        entries.add('${file.path}: $flat');
      }
    }
    expect(entries, [
      'android/app/src/main/AndroidManifest.xml: '
          '<service android:name="$_service" tools:node="remove" />',
    ]);
  });

  test('the versions are the ones that were read', () {
    final sbom =
        jsonDecode(File('sbom/ostinato.cdx.json').readAsStringSync()) as Map;
    const groups = {
      'com.google.android.datatransport',
      'com.android.billingclient',
    };
    final versions = {
      for (final part in (sbom['components'] as List).cast<Map>())
        if (groups.contains(part['group']) || part['name'] == 'tasks-core')
          part['name']: part['version'],
    };
    expect(versions, {
      'transport-api': '3.0.0',
      'transport-runtime': '3.1.8',
      'transport-backend-cct': '3.1.8',
      'billing': '9.1.0',
      'tasks-core': '0.10.29',
    });
  });
}
