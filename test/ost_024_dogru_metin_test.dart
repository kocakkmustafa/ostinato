// OST-024 (Ses) — the words match what the code does.
// While the setting is on, the take is a plain temporary file: deleted when
// the next run starts, when the lesson or the app is left, and (after a crash
// or force close) the next time the app opens. No promise of "nothing kept".
// TEST_ONLY: copy and catalogs; whether the files really go is on-device.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_message_ids.dart';
import 'package:ostinato/app/practice/own_recording/own_recording_copy.dart';
import 'package:ostinato/app/screens/v1_home_copy.dart';

/// validate_persistence.py EPHEMERALITY_CLAIM, verbatim (tools/ owns the gate;
/// if it changes, this copy is brought level; the gate runs in run_gates).
final _ephemeralityClaim = RegExp(
  r'[Nn]othing is stored|gone when it ends|is gone when the lesson ends|'
  r'no history here to browse',
);

/// validate_surface_honesty.py RETENTION_ABSENCE, verbatim.
final _retentionAbsence = RegExp(
  r'nothing is stored|none to delete|no history|are gone when|'
  r'is gone when|not stored|never stored|nothing is kept|'
  r'nothing is recorded|nothing is saved|nothing is retained|'
  r'nothing is logged',
  caseSensitive: false,
);

final _numeric = RegExp(
  r'\d|[\u0660-\u0669\u06F0-\u06F9\u0966-\u096F]|%|percent|yüzde',
  caseSensitive: false,
);

/// A stem of "unexpected (close)" per locale; the translation must carry it.
const _unexpected = <String, String>{
  'en': 'unexpected',
  'tr': 'beklenmedik',
  'ar': 'غير متوقع',
  'de': 'unerwartet',
  'es-419': 'inesperad',
  'fr': 'inattendu',
  'hi': 'अप्रत्याशित',
  'id': 'tak terduga',
  'it': 'imprevist',
  'ja': '予期せ',
  'ko': '예기치 않',
  'pl': 'nieoczekiwan',
  'pt-BR': 'inesperad',
  'zh-Hans': '意外',
};

const _forbiddenEn = [
  'when the session ends',
  'end of the session',
  'gone when',
  'never stored',
  'nothing is recorded',
];
const _forbiddenTr = ['oturum sonunda', 'kaydedilmez'];

Map<String, String> _catalog(String tag) {
  final raw = jsonDecode(File('assets/l10n/$tag.json').readAsStringSync());
  return (raw['messages'] as Map).cast<String, String>();
}

void main() {
  const settingBody = OwnRecordingCopy.settingBody;
  const takeNote = OwnRecordingCopy.takeNote;
  const footerOn = OwnRecordingCopy.practiceFooterOn;
  const micBody = V1HomeCopy.micBody;
  final temporary = <String, (String, String)>{
    'settingBody': settingBody,
    'takeNote': takeNote,
    'practiceFooterOn': footerOn,
  };

  group('honest copy', () {
    test('no unconditional "gone / not recorded" promise while the setting '
        'is on', () {
      for (final e in temporary.entries) {
        for (final w in _forbiddenEn) {
          expect(
            e.value.$1.toLowerCase().contains(w),
            isFalse,
            reason: '${e.key} en: $w',
          );
        }
        for (final w in _forbiddenTr) {
          expect(
            e.value.$2.toLowerCase().contains(w),
            isFalse,
            reason: '${e.key} tr: $w',
          );
        }
      }
      // The home mic text: no "deleted at the end of the session" either.
      expect(micBody.$1.contains('end of the session'), isFalse);
      expect(micBody.$2.contains('oturum sonunda'), isFalse);
    });

    test('settingBody and footer name the background and the unexpected '
        'close', () {
      for (final c in [settingBody, footerOn]) {
        expect(c.$1, contains('background'), reason: c.$1);
        expect(c.$1, contains('unexpected'), reason: c.$1);
        expect(c.$2, contains('arka plan'), reason: c.$2);
        expect(c.$2, contains('beklenmedik'), reason: c.$2);
      }
      expect(takeNote.$1, contains('the app'));
      expect(takeNote.$2, contains('uygulama'));
      expect(settingBody.$1, contains('unencrypted'));
      expect(settingBody.$2, contains('şifresiz'));
    });

    test('no numbers or percentages', () {
      for (final c in [settingBody, takeNote, footerOn, micBody]) {
        expect(_numeric.hasMatch(c.$1), isFalse, reason: c.$1);
        expect(_numeric.hasMatch(c.$2), isFalse, reason: c.$2);
      }
    });

    test('the two honesty gates would not match the English text', () {
      for (final c in [settingBody, takeNote, footerOn, micBody]) {
        expect(_ephemeralityClaim.hasMatch(c.$1), isFalse, reason: c.$1);
        expect(_retentionAbsence.hasMatch(c.$1), isFalse, reason: c.$1);
      }
    });

    test('home mic text: the own-recording case is conditional and names '
        'the temporary file', () {
      expect(micBody.$1, contains('unexpected'));
      expect(micBody.$2, contains('beklenmedik'));
      final json = File('content/ui/v1-home.json').readAsStringSync();
      final mic = (jsonDecode(json)['messages'] as List).firstWhere(
        (m) => m['id'] == 'micBody',
      );
      expect(mic['en'], micBody.$1);
      expect(mic['tr'], micBody.$2);
    });
  });

  group('catalogs', () {
    final pairs = <String, (String, String)>{...temporary, 'micBody': micBody};
    for (final tag in _unexpected.keys) {
      test('$tag carries the four new texts, translated', () {
        final cat = _catalog(tag);
        for (final e in pairs.entries) {
          final id = appMessageIds[e.value];
          expect(id, isNotNull, reason: '${e.key}: no id for the new pair');
          final text = cat[id];
          expect(text, isNotNull, reason: '$tag ${e.key}: missing');
          if (tag == 'en') expect(text, e.value.$1);
          if (tag == 'tr') expect(text, e.value.$2);
          if (tag != 'en' && tag != 'tr') {
            expect(text, isNot(e.value.$1), reason: '$tag ${e.key}: English');
          }
          if (e.key != 'takeNote') {
            expect(text, contains(_unexpected[tag]!), reason: '$tag ${e.key}');
          }
          expect(_numeric.hasMatch(text!), isFalse, reason: '$tag ${e.key}');
        }
      });
    }
  });

  group('iOS microphone permission text', () {
    test('the English source says the take is temporary, not "session"', () {
      final plist = File('ios/Runner/Info.plist').readAsStringSync();
      final at = plist.indexOf('<key>NSMicrophoneUsageDescription</key>');
      final text = plist.substring(at, plist.indexOf('</string>', at));
      expect(text.contains('session ends'), isFalse);
      expect(text, contains('unexpected'));
      expect(text, contains('temporary'));
    });

    final en = RegExp(r'^"NSMicrophoneUsageDescription" = "(.*)";$');
    String? line2(String tag) =>
        File('ios/Runner/$tag.lproj/InfoPlist.strings').readAsLinesSync()[1];
    final enText = en.firstMatch(line2('en')!)?.group(1);
    for (final tag in _unexpected.keys) {
      test('$tag keeps the key/value form and the new meaning', () {
        final m = en.firstMatch(line2(tag)!);
        expect(m, isNotNull, reason: 'line 2 is not "key" = "value";');
        final text = m!.group(1)!;
        expect(text, contains(_unexpected[tag]!), reason: tag);
        // A quote inside the value must be escaped.
        expect(RegExp(r'(?<!\\)"').hasMatch(text), isFalse, reason: tag);
        if (tag != 'en') expect(text, isNot(enText), reason: '$tag: English');
      });
    }
  });
}
