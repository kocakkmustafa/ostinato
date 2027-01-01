// OS-14: 2.0 runs on Android 9 (API 28) and later.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the app asks for Android 9 (API 28)', () {
    final build = File('android/app/build.gradle.kts').readAsStringSync();
    final found = RegExp(
      r'^\s*minSdk(?:Version)?\s*(?:=|\()\s*([^\s)]+)',
      multiLine: true,
    ).allMatches(build).map((m) => m[1]);
    expect(found, ['28']);
  });

  test('no manifest of the app overrules it', () {
    final manifests = Directory('android/app/src')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('AndroidManifest.xml'));
    expect(manifests, isNotEmpty);
    for (final file in manifests) {
      final xml = file.readAsStringSync();
      expect(xml, isNot(contains('minSdkVersion')), reason: file.path);
      expect(xml, isNot(contains('overrideLibrary')), reason: file.path);
    }
  });
}
