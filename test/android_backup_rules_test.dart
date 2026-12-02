// DEN-GV-04 (Android): the sign-in session must not travel with Auto Backup or
// a device-to-device transfer. supabase_flutter keeps the session and its PKCE
// code verifier in FlutterSharedPreferences.xml (the only writer of that file
// in this app); local progress under files/ stays in the backup on purpose, so
// android:allowBackup is NOT switched off (that would also block moving the
// user's progress to a new phone, and does not stop device-to-device transfer
// on every device). This test reads the real manifest and both rule files.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const String _manifestPath = 'android/app/src/main/AndroidManifest.xml';
const String _fullBackupPath = 'android/app/src/main/res/xml/backup_rules.xml';
const String _extractionPath =
    'android/app/src/main/res/xml/data_extraction_rules.xml';
const String _sessionFile = 'FlutterSharedPreferences.xml';

String _read(String path) => File(path).readAsStringSync();

String _withoutComments(String xml) =>
    xml.replaceAll(RegExp(r'<!--.*?-->', dotAll: true), '');

/// Attribute map of every `<tag .../>` element in [xml].
List<Map<String, String>> _elements(String xml, String tag) {
  final List<Map<String, String>> out = <Map<String, String>>[];
  for (final RegExpMatch m in RegExp(
    '<$tag\\b([^>]*?)/?>',
    dotAll: true,
  ).allMatches(xml)) {
    out.add(<String, String>{
      for (final RegExpMatch a in RegExp(
        r'([\w:.-]+)\s*=\s*"([^"]*)"',
      ).allMatches(m.group(1)!))
        a.group(1)!: a.group(2)!,
    });
  }
  return out;
}

bool _excludesSession(String xml) => _elements(
  _withoutComments(xml),
  'exclude',
).any((e) => e['domain'] == 'sharedpref' && e['path'] == _sessionFile);

bool _reincludesSession(String xml) => _elements(
  _withoutComments(xml),
  'include',
).any(
  (e) =>
      e['domain'] == 'sharedpref' &&
      (e['path'] == _sessionFile || e['path'] == '.'),
);

String _section(String xml, String name) {
  final RegExpMatch? m = RegExp(
    '<$name>(.*?)</$name>',
    dotAll: true,
  ).firstMatch(_withoutComments(xml));
  return m?.group(1) ?? '';
}

void main() {
  group('the helper itself (so the checks below cannot pass in a vacuum)', () {
    test('sees an exclusion and ignores one hidden in a comment', () {
      expect(
        _excludesSession(
          '<a><exclude domain="sharedpref" path="$_sessionFile"/></a>',
        ),
        isTrue,
      );
      expect(
        _excludesSession(
          '<a><!-- <exclude domain="sharedpref" path="$_sessionFile"/> --></a>',
        ),
        isFalse,
      );
    });

    test('rejects the wrong domain, the wrong file and an empty section', () {
      expect(
        _excludesSession('<exclude domain="file" path="$_sessionFile"/>'),
        isFalse,
      );
      expect(
        _excludesSession('<exclude domain="sharedpref" path="other.xml"/>'),
        isFalse,
      );
      expect(_section('<cloud-backup></cloud-backup>', 'cloud-backup'), '');
      expect(_excludesSession(''), isFalse);
    });

    test('detects a re-include that would undo the exclusion', () {
      expect(
        _reincludesSession('<include domain="sharedpref" path="."/>'),
        isTrue,
      );
      expect(
        _reincludesSession('<include domain="file" path="progress"/>'),
        isFalse,
      );
    });
  });

  group('Android backup rules', () {
    test('the manifest points <application> at both rule files', () {
      final String manifest = _withoutComments(_read(_manifestPath));
      final RegExpMatch? application = RegExp(
        r'<application\b([^>]*)>',
        dotAll: true,
      ).firstMatch(manifest);
      expect(application, isNotNull);
      final Map<String, String> attributes = _elements(
        '<application ${application!.group(1)}>',
        'application',
      ).single;
      expect(
        attributes['android:fullBackupContent'],
        '@xml/backup_rules',
        reason: 'Android 11 and lower read fullBackupContent',
      );
      expect(
        attributes['android:dataExtractionRules'],
        '@xml/data_extraction_rules',
        reason: 'Android 12+ read dataExtractionRules',
      );
    });

    test('allowBackup is not switched off (progress must move to a new phone)', () {
      final String manifest = _withoutComments(_read(_manifestPath));
      expect(manifest, isNot(contains('android:allowBackup="false"')));
    });

    test('Android 11 and lower: the session file is excluded', () {
      final String rules = _read(_fullBackupPath);
      expect(
        RegExp(r'<full-backup-content>').hasMatch(_withoutComments(rules)),
        isTrue,
      );
      expect(_excludesSession(rules), isTrue);
      expect(_reincludesSession(rules), isFalse);
    });

    test('Android 12+: the session file is excluded in BOTH sections', () {
      final String rules = _read(_extractionPath);
      expect(
        RegExp(r'<data-extraction-rules>').hasMatch(_withoutComments(rules)),
        isTrue,
      );
      for (final String name in <String>['cloud-backup', 'device-transfer']) {
        final String section = _section(rules, name);
        expect(section, isNotEmpty, reason: '<$name> section is missing');
        expect(
          _excludesSession(section),
          isTrue,
          reason:
              '<$name> must exclude $_sessionFile (a missing exclusion leaves '
              'that mode fully enabled)',
        );
        expect(_reincludesSession(section), isFalse, reason: name);
      }
    });
  });
}
