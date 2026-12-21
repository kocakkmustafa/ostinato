import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/ostinato_release_policy.dart';

/// ANDROID'DE KAMERA İZNİ YOK. Kamera özellik bayrakları kapalı; Android
/// kamera izni ve zorunlu kamera özelliği bildirmez. iOS'ta kamera eklentileri
/// bağlı kaldığı için NSCameraUsageDescription DURUR (ayrı bilet
/// OST-CAM-IOS-01); bayraklar kapalıyken istenmez. Mikrofon izni yerinde.
///
/// Android'de kamera eklentileri (camera_android_camerax, motion_camera,
/// ostinato_posture) kendi manifestlerinde CAMERA iznini ve camera özelliğini
/// getirir; birleşik manifest bunları geri sokar. Bu yüzden KAYNAK manifestte
/// `tools:node="remove"` direktifi şarttır; düz `uses-permission` olarak CAMERA
/// geçemez. Bayrak açılırken izinler yeniden eklenmeli (bkz.
/// docs/yula-execution/design/camera-izni-kaldirma-notu.md).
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
    test('CAMERA yalnız tools:node="remove" ile geçer', () {
      final camera = elements
          .where((e) => names(e, 'android.permission.CAMERA'))
          .toList();
      expect(
        camera,
        isNotEmpty,
        reason: 'remove direktifi şart: eklenti CAMERA getirmesin',
      );
      for (final e in camera) {
        expect(
          removes(e),
          isTrue,
          reason: 'CAMERA düz uses-permission olamaz: $e',
        );
      }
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
    };
    const removedExpected = <String>{
      'android.permission.CAMERA',
      'android.permission.WRITE_EXTERNAL_STORAGE',
      'android.permission.READ_EXTERNAL_STORAGE',
    };
    String? nameOf(String e) => RegExp(
      r'android:name="([^"]+)"',
    ).firstMatch(e)?.group(1);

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
      final cameraKept = [
        ...elements.where((e) => !names(e, 'android.permission.CAMERA')),
        '<uses-permission android:name="android.permission.CAMERA" />',
      ];
      expect(violations(cameraKept), isNotEmpty);
    });
  });

  // O2-063: the CAMERA permission follows the camera-lesson flag. Gradle reads
  // the flag from the Dart policy file and, only when it is true, uses the
  // overlay manifest that declares CAMERA. The merged manifests of both
  // states were built locally (processReleaseMainManifest and
  // processDebugMainManifest); CI keeps checking the flag-off release.
  group('Android: camera-lesson overlay (O2-063)', () {
    final gradle = File('android/app/build.gradle.kts').readAsStringSync();
    final policy = File(
      'lib/app/ostinato_release_policy.dart',
    ).readAsStringSync();
    final overlay = File(
      'android/app/src/cameraLessons/AndroidManifest.xml',
    ).readAsStringSync().replaceAll(RegExp(r'<!--.*?-->', dotAll: true), '');
    final overlayElements = RegExp(
      r'<uses-(?:permission|feature)\b[^>]*?/>',
      dotAll: true,
    ).allMatches(overlay).map((m) => m.group(0)!).toList();

    test('the flag is off, and Gradle reads exactly that line', () {
      expect(ostinatoCameraLessonsOpen, isFalse, reason: 'the compiled flag');
      final pattern = RegExp(
        r'Regex\("""(.+?)"""\)',
      ).firstMatch(gradle)?.group(1);
      expect(pattern, isNotNull, reason: 'Gradle reads the flag');
      // Kotlin's inline (?m) is Dart's multiLine.
      expect(pattern, startsWith('(?m)^const bool '));
      final flag = RegExp(pattern!.substring(4), multiLine: true);
      expect(flag.allMatches(policy).single.group(1), 'false');
      const opened =
          '// const bool ostinatoCameraLessonsOpen = false;\n'
          'const bool ostinatoCameraLessonsOpen = true;\n';
      expect(
        flag.allMatches(opened).single.group(1),
        'true',
        reason: 'a commented-out line does not count',
      );
      // An unreadable flag stops the build instead of guessing.
      expect(gradle, contains('throw GradleException'));
    });

    test('Gradle uses the overlay only when the flag is true', () {
      expect(gradle, contains('if (cameraLessonsOpen) {'));
      expect(
        gradle,
        contains('manifest.srcFile("src/cameraLessons/AndroidManifest.xml")'),
      );
      expect(gradle, contains('listOf("debug", "profile", "release")'));
    });

    test('the overlay declares CAMERA, both camera features optional', () {
      final camera = overlayElements
          .where((e) => names(e, 'android.permission.CAMERA'))
          .toList();
      expect(camera, hasLength(1));
      expect(camera.single, contains('tools:node="replace"'));
      for (final f in [
        'android.hardware.camera',
        'android.hardware.camera.any',
      ]) {
        final e = overlayElements.where((e) => names(e, f)).toList();
        expect(e, hasLength(1), reason: f);
        expect(e.single, contains('android:required="false"'), reason: f);
      }
      final perms = overlayElements
          .where((e) => e.startsWith('<uses-permission'))
          .map((e) => RegExp(r'android:name="([^"]+)"').firstMatch(e)!.group(1))
          .toSet();
      expect(perms, {
        'android.permission.INTERNET',
        'android.permission.CAMERA',
      }, reason: 'no storage or other permission comes back with the camera');
    });

    test('the main manifest keeps android.hardware.camera optional', () {
      final e = elements
          .where((e) => names(e, 'android.hardware.camera'))
          .toList();
      expect(e, hasLength(1));
      expect(e.single, contains('android:required="false"'));
    });
  });

  group('iOS', () {
    // iOS'ta kamera eklentileri bağlı: açıklama metni DURUR, kamera
    // bayrakları kapalıyken istenmez.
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
        final line = RegExp(
          r'^"NSCameraUsageDescription" = "([^"]+)";$',
          multiLine: true,
        ).firstMatch(
          File('ios/Runner/$tag.lproj/InfoPlist.strings').readAsStringSync(),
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
