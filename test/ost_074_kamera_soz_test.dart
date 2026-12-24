import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_translation_catalog.dart';
import 'package:ostinato/app/practice/camera/camera_lesson_copy.dart';
import 'package:ostinato/app/screens/v1_home_copy.dart';

import 'support/l10n_union.dart';

/// OST-074 / OST-019: the camera-image sentences no longer claim "not saved /
/// not recorded / not sent / only on this device" (until the phone network
/// capture exists). They keep the positive "processed on this device" part.
/// Microphone sentences and the old live-camera sentences are out of scope.
void main() {
  group('Dart sources', () {
    final cases = <String, UiCopyPair>{
      'CameraLessonCopy.intro': CameraLessonCopy.intro,
      'CameraLessonCopy.mirrorIntro': CameraLessonCopy.mirrorIntro,
      'V1HomeCopy.cameraBody': V1HomeCopy.cameraBody,
    };
    for (final e in cases.entries) {
      test('${e.key} makes no "not recorded or sent" claim', () {
        final (en, tr) = e.value;
        expect(en, isNot(contains('not recorded or sent')), reason: en);
        expect(en, isNot(contains('stays on this device')), reason: en);
        expect(en, contains('processed on this device'), reason: en);
        expect(tr, isNot(contains('kaydedilmez')), reason: tr);
        expect(tr, isNot(contains('gönderilmez')), reason: tr);
        expect(tr, isNot(contains('kalır')), reason: tr);
        expect(tr, contains('işlenir'), reason: tr);
      });
    }
  });

  group('iOS camera permission text (Info.plist + 14 InfoPlist.strings)', () {
    // Per language: phrases that were removed and must not come back.
    const banned = <String, List<String>>{
      'en': ['not saved or uploaded', 'only on this device', 'not uploaded'],
      'tr': ['kaydedilmez', 'yalnız bu cihazda', 'yüklenmez'],
      'es-419': ['solo en este dispositivo', 'no se guardan', 'no se sube'],
      'pt-BR': ['somente neste dispositivo', 'não são salvas', 'enviad'],
      'de': ['nur auf diesem Gerät', 'weder gespeichert', 'hochgeladen'],
      'fr': ['uniquement sur cet appareil', 'ni enregistrées', 'envoyé'],
      'ja': ['内だけ', '保存や送信', '送信'],
      'ar': ['الجهاز فقط', 'ولا تُحفظ', 'يُرفع', 'تُرفع'],
      'it': ['solo su questo dispositivo', 'non vengono salvate', 'caricat'],
      'ko': ['기기에서만', '업로드하지', '업로드'],
      'id': ['hanya diproses', 'tidak disimpan', 'diunggah'],
      'pl': ['tylko na tym urządzeniu', 'nie jest zapisywany', 'wysyłan'],
      'hi': ['केवल', 'सहेजी', 'अपलोड'],
      'zh-Hans': ['仅在本设备', '不会保存', '上传'],
    };

    test('Info.plist English text', () {
      final plist = File('ios/Runner/Info.plist').readAsStringSync();
      final m = RegExp(
        r'<key>NSCameraUsageDescription</key>\s*<string>([^<]+)</string>',
      ).firstMatch(plist);
      expect(m, isNotNull);
      final text = m!.group(1)!;
      expect(text, contains('Images are processed on this device.'));
      for (final p in banned['en']!) {
        expect(text, isNot(contains(p)), reason: p);
      }
    });

    for (final tag in supportedLanguageTags) {
      test('$tag InfoPlist.strings camera line', () {
        final lines = File(
          'ios/Runner/$tag.lproj/InfoPlist.strings',
        ).readAsLinesSync();
        final line = lines.firstWhere(
          (l) => l.startsWith('"NSCameraUsageDescription"'),
        );
        for (final p in banned[tag]!) {
          expect(line, isNot(contains(p)), reason: '$tag: $p');
        }
        if (tag == 'en') {
          expect(line, contains('Images are processed on this device.'));
        }
        if (tag == 'tr') {
          expect(line, contains('Görüntü bu cihazda işlenir.'));
        }
      });
    }
  });

  group('message catalogs (14 languages)', () {
    // old id -> new id
    const swapped = <String, String>{
      'a16c25516c5db373': '63d51da39b5c387e',
      '4f0251bc737cb3cd': '6ad65d4f14f4ee28',
      '13ec35aec83c6453': '6a56da078e9e5fd2',
      '916f36320a96b3fc': '3d43aefeb586ad5c',
      '399de50a196fd3a0': '66ba93099120be74',
    };
    for (final tag in supportedLanguageTags) {
      test('$tag has the five new ids and none of the five old ones', () {
        final messages = l10nMessages(tag);
        for (final e in swapped.entries) {
          expect(messages.containsKey(e.key), isFalse, reason: '$tag ${e.key}');
          expect(messages[e.value], isA<String>(), reason: '$tag ${e.value}');
        }
      });
    }

    test('en and tr catalogs carry the new source sentences', () {
      expect(l10nMessages('en')['6a56da078e9e5fd2'], CameraLessonCopy.intro.$1);
      expect(l10nMessages('tr')['6a56da078e9e5fd2'], CameraLessonCopy.intro.$2);
      expect(
        l10nMessages('en')['3d43aefeb586ad5c'],
        CameraLessonCopy.mirrorIntro.$1,
      );
      expect(l10nMessages('en')['66ba93099120be74'], V1HomeCopy.cameraBody.$1);
    });
  });

  group('content/ui mirror of the camera lesson copy', () {
    // The mirror also carries an Indonesian line per entry (its "id" field);
    // it has to follow the catalog, not the old sentence.
    test('camera-lesson.json makes no "not recorded or sent" claim', () {
      final text = File('content/ui/camera-lesson.json').readAsStringSync();
      const banned = <String>[
        'not recorded or sent',
        'stays on this device',
        'kaydedilmez',
        'gönderilmez',
        'tidak direkam',
        'tidak dikirim',
      ];
      for (final p in banned) {
        expect(text, isNot(contains(p)), reason: p);
      }
      expect(text, contains(l10nMessages('id')['6a56da078e9e5fd2']!));
      expect(text, contains(CameraLessonCopy.intro.$1));
      expect(text, contains(CameraLessonCopy.mirrorIntro.$1));
    });
  });
}

typedef UiCopyPair = (String, String);
