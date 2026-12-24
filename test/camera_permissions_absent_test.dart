import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// O2-078: seven guitar lessons can use the camera (hand mirrors and one
/// sitting hint), always optional. The source manifest therefore declares
/// CAMERA once, next to INTERNET and RECORD_AUDIO, and nothing else. Both
/// camera features stay optional, so a device without a camera can still
/// install the app, and the storage permissions the camera plug-ins bring
/// stay removed. The file keeps its old name: the CI lists name it.
void main() {
  final manifest = File(
    'android/app/src/main/AndroidManifest.xml',
  ).readAsStringSync();
  // Yorumları at: yalnız gerçek öğeler sayılır.
  final xml = manifest.replaceAll(RegExp(r'<!--.*?-->', dotAll: true), '');
  final elements = RegExp(
    r'<uses-(?:permission|feature)\b[^>]*?(?:/>|>\s*</uses-(?:permission|feature)\s*>)',
    dotAll: true,
  ).allMatches(xml).map((m) => m.group(0)!).toList();

  bool names(String e, String name) =>
      RegExp('android:name="${RegExp.escape(name)}"').hasMatch(e);
  bool removes(String e) => e.contains('tools:node="remove"');

  group('Android kaynak manifesti', () {
    test('CAMERA is declared once, as a plain permission', () {
      final camera = elements
          .where((e) => names(e, 'android.permission.CAMERA'))
          .toList();
      expect(camera, hasLength(1));
      expect(camera.single, startsWith('<uses-permission'));
      expect(removes(camera.single), isFalse);
    });

    test('no camera overlay manifest and no build switch are left', () {
      expect(Directory('android/app/src/cameraLessons').existsSync(), isFalse);
      expect(
        File('android/app/build.gradle.kts').readAsStringSync(),
        isNot(contains('cameraLessons')),
      );
    });

    test('camera.any / autofocus zorunlu değil', () {
      final features = elements
          .where(
            (e) =>
                e.startsWith('<uses-feature') &&
                RegExp(
                  r'android:name="android\.hardware\.camera[^"]*"',
                ).hasMatch(e),
          )
          .toList();
      expect(
        features.where((e) => e.contains('android.hardware.camera.any')),
        isNotEmpty,
        reason: 'camera.any satırı kaynak manifestte durmalı',
      );
      for (final e in features) {
        final optional = removes(e) || e.contains('android:required="false"');
        expect(optional, isTrue, reason: 'kamera özelliği zorunlu: $e');
      }
    });

    test('mikrofon izni (RECORD_AUDIO) yerinde', () {
      final audio = elements
          .where((e) => names(e, 'android.permission.RECORD_AUDIO'))
          .toList();
      expect(audio, hasLength(1));
      expect(removes(audio.single), isFalse);
    });
  });

  // OST-057: bu dosya HİÇBİR koşulda atlanmaz ve yalnız KAYNAK manifesti
  // denetler (her zaman var). BİRLEŞİK release manifesti yalnız CI betiğinde
  // denetlenir (tools/verify_merged_manifest_no_camera.py; yol yoksa çıkış 2
  // = kırmızı). Ortam bayrağı ya da kaçış yoktur.
  group('Android kaynak manifesti: izin beyaz listesi', () {
    const allowed = <String>{
      'android.permission.INTERNET',
      'android.permission.RECORD_AUDIO',
      'android.permission.CAMERA',
    };
    const removedExpected = <String>{
      'android.permission.WRITE_EXTERNAL_STORAGE',
      'android.permission.READ_EXTERNAL_STORAGE',
    };
    String? nameOf(String e) =>
        RegExp(r'android:name="([^"]+)"').firstMatch(e)?.group(1);

    /// Beyaz listeye uymayan her şeyi yazar; boş liste = uyuyor. Yeni izin
    /// (kaynakta düz uses-permission) ya da beklenmeyen `remove` KIRMIZIdır.
    List<String> violations(List<String> els) {
      final perms = els.where((e) => e.startsWith('<uses-permission')).toList();
      final kept = <String>{};
      final removedNames = <String>{};
      final bad = <String>[];
      for (final e in perms) {
        final n = nameOf(e)!;
        if (removes(e)) {
          removedNames.add(n);
        } else {
          kept.add(n);
        }
      }
      for (final n in kept.difference(allowed)) {
        bad.add('izin beyaz listede değil: $n');
      }
      for (final n in allowed.difference(kept)) {
        bad.add('beklenen izin yok: $n');
      }
      for (final n in removedNames.difference(removedExpected)) {
        bad.add('beklenmeyen remove: $n');
      }
      for (final n in removedExpected.difference(removedNames)) {
        bad.add('beklenen remove yok: $n');
      }
      return bad;
    }

    test('kaynak manifestin TÜM izinleri beyaz listeyle birebir', () {
      expect(violations(elements), isEmpty);
    });

    test('sabotaj: yeni izin ve eksik izin yakalanır', () {
      const extra =
          '<uses-permission android:name="android.permission.ACCESS_FINE_LOCATION" />';
      expect(violations([...elements, extra]), isNotEmpty);
      final withoutAudio = elements
          .where((e) => !names(e, 'android.permission.RECORD_AUDIO'))
          .toList();
      expect(violations(withoutAudio), isNotEmpty);
      final withoutCamera = elements
          .where((e) => !names(e, 'android.permission.CAMERA'))
          .toList();
      expect(violations(withoutCamera), isNotEmpty);
      final storageKept = [
        ...elements.where(
          (e) => !names(e, 'android.permission.WRITE_EXTERNAL_STORAGE'),
        ),
        '<uses-permission android:name="android.permission.WRITE_EXTERNAL_STORAGE" />',
      ];
      expect(violations(storageKept), isNotEmpty);
    });
  });

  group('Android: camera hardware stays optional', () {
    test('the main manifest keeps android.hardware.camera optional', () {
      final e = elements
          .where((e) => names(e, 'android.hardware.camera'))
          .toList();
      expect(e, hasLength(1));
      expect(e.single, contains('android:required="false"'));
    });
  });

  group('iOS', () {
    // The text is shown when the learner starts the camera part of a lesson.
    final retention = RegExp(
      r'\b(keeps?|kept|retain|stores?|stored)\b',
      caseSensitive: false,
    );

    test('Info.plist: kamera açıklaması VAR ve dürüst, mikrofon var', () {
      final plist = File('ios/Runner/Info.plist').readAsStringSync();
      final m = RegExp(
        r'<key>NSCameraUsageDescription</key>\s*<string>([^<]+)</string>',
      ).firstMatch(plist);
      expect(m, isNotNull);
      expect(m!.group(1)!.trim(), isNotEmpty);
      expect(
        retention.hasMatch(m.group(1)!),
        isFalse,
        reason: 'saklama iddiası yok',
      );
      expect(plist, contains('NSMicrophoneUsageDescription'));
    });

    test('InfoPlist.strings (14 dil): kamera + mikrofon satırı var', () {
      final files = Directory('ios/Runner')
          .listSync()
          .whereType<Directory>()
          .where((d) => d.path.endsWith('.lproj'))
          .map((d) => File('${d.path}/InfoPlist.strings'))
          .where((f) => f.existsSync())
          .toList();
      expect(files.length, greaterThanOrEqualTo(14));
      for (final f in files) {
        final s = f.readAsStringSync();
        expect(
          RegExp(r'"NSCameraUsageDescription"\s*=\s*"[^"]+";').hasMatch(s),
          isTrue,
          reason: f.path,
        );
        expect(s, contains('"NSMicrophoneUsageDescription"'), reason: f.path);
      }
    });

    // O2-063: the text fits the camera scope (decision 6: hand mirrors and one
    // sitting-lean hint; seven lessons planned, five in the code today) and
    // makes no "not saved / not uploaded" promise
    // (founder 2026-12-16). The per-language promise words are pinned in
    // test/ost_074_kamera_soz_test.dart.
    test('camera text: mirror and lean hint in 14 languages, no promise', () {
      // The words for "mirror" and "upper body" in each language.
      const scope = <String, List<String>>{
        'en': ['mirror', 'upper body'],
        'tr': ['ayna', 'gövde'],
        'de': ['Spiegel', 'Oberkörper'],
        'es-419': ['espejo', 'parte superior'],
        'pt-BR': ['espelho', 'parte de cima'],
        'fr': ['miroir', 'haut de ton corps'],
        'it': ['specchio', 'parte superiore'],
        'pl': ['lustro', 'górna część'],
        'ja': ['鏡', '上半身'],
        'ko': ['거울', '상체'],
        'zh-Hans': ['镜子', '上半身'],
        'hi': ['आईने', 'ऊपरी शरीर'],
        'id': ['cermin', 'tubuh bagian atas'],
        'ar': ['مرآة', 'الجزء العلوي'],
      };
      for (final MapEntry(key: tag, value: words) in scope.entries) {
        final line =
            RegExp(
              r'^"NSCameraUsageDescription" = "([^"]+)";$',
              multiLine: true,
            ).firstMatch(
              File(
                'ios/Runner/$tag.lproj/InfoPlist.strings',
              ).readAsStringSync(),
            );
        expect(line, isNotNull, reason: tag);
        for (final word in words) {
          expect(line!.group(1), contains(word), reason: tag);
        }
      }
      final en = RegExp(
        r'<key>NSCameraUsageDescription</key>\s*<string>([^<]+)</string>',
      ).firstMatch(File('ios/Runner/Info.plist').readAsStringSync())!.group(1)!;
      final enStrings = File(
        'ios/Runner/en.lproj/InfoPlist.strings',
      ).readAsStringSync();
      expect(enStrings, contains('"NSCameraUsageDescription" = "$en";'));
      expect(en, contains('sitting lesson'));
      for (final banned in [
        'check your',
        'not saved',
        'not uploaded',
        'not stored',
        'never',
        'only on this device',
        'stays on',
        'leave',
      ]) {
        expect(en.toLowerCase(), isNot(contains(banned)), reason: banned);
      }
    });
  });
}
