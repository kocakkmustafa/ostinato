// OST-100 (DEN-AE-16): erişilebilirlik kılavuz testi kapsamı. Her ekran sınıfı
// ya kılavuz testli ya GEREKÇELİ muaf listesinde olmalı; yeni bir ekran eklenip
// teste bağlanmazsa bu test kırılır. Ekran kümesi elle değil, türetilmiş
// `test/generated/screen_candidates.json` dosyasından gelir
// (`tools/gen_screen_candidates.py`; adlandırma + yapı uzlaşması) ve kapı
// `run_gates.sh`te zaten bayatlığa karşı denetlenir.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Sınıf -> (kılavuz testi dosyası, o dosyada sınıfı kuran belirteç).
const Map<String, (String, String)> _covered = <String, (String, String)>{
  // qa_all_02: sahne 4 durumda (`stage05f`), pratik döngüsü, sonuç, kütüphane,
  // akort, ayarlar.
  'StageHomeScreen': ('qa_all_02_guidelines_test.dart', 'stage05f('),
  'PracticeLoopScreen': (
    'qa_all_02_guidelines_test.dart',
    'PracticeLoopScreen(',
  ),
  'PracticeResultScreen': (
    'qa_all_02_guidelines_test.dart',
    'PracticeResultScreen(',
  ),
  'LibraryScreen': ('qa_all_02_guidelines_test.dart', 'LibraryScreen('),
  'TunerScreen': ('qa_all_02_guidelines_test.dart', 'TunerScreen('),
  'SettingsScreen': ('qa_all_02_guidelines_test.dart', 'SettingsScreen('),
  // İçerik ekranları (açık + koyu üretim teması).
  'InstrumentScreenRoute': (
    'a11y_guideline_content_screens_test.dart',
    'InstrumentScreenRoute(',
  ),
  'CourseScreenRoute': (
    'a11y_guideline_content_screens_test.dart',
    'CourseScreenRoute(',
  ),
  'LessonScoredScreenRoute': (
    'a11y_guideline_content_screens_test.dart',
    'LessonScoredScreenRoute(',
  ),
  'LessonDemoScreenRoute': (
    'a11y_guideline_content_screens_test.dart',
    'LessonDemoScreenRoute(',
  ),
  'LessonLockedScreenRoute': (
    'a11y_guideline_content_screens_test.dart',
    'LessonLockedScreenRoute(',
  ),
  'ReviewScreenRoute': (
    'a11y_guideline_content_screens_test.dart',
    'ReviewScreenRoute(',
  ),
  'OnboardingScreen': (
    'a11y_guideline_content_screens_test.dart',
    'OnboardingScreen(',
  ),
  'StageIntroScreen': (
    'a11y_guideline_content_screens_test.dart',
    'StageIntroScreen(',
  ),
  'OstinatoHome': ('a11y_guideline_content_screens_test.dart', 'OstinatoHome('),
  // Pratik/çalışma ekranları.
  'DrillScreen': ('a11y_guideline_practice_screens_test.dart', 'DrillScreen('),
  'CameraHoldScreen': (
    'a11y_guideline_practice_screens_test.dart',
    'CameraHoldScreen(',
  ),
  'MirrorHoldScreen': (
    'a11y_guideline_practice_screens_test.dart',
    'MirrorHoldScreen(',
  ),
  'V1LessonReaderScreen': (
    'a11y_guideline_practice_screens_test.dart',
    'V1LessonReaderScreen(',
  ),
  'VoiceTaskScreen': (
    'a11y_guideline_practice_screens_test.dart',
    'VoiceScreenRig(',
  ),
  'VoiceDrillScreen': (
    'a11y_guideline_voice_screens_test.dart',
    'VoiceDrillScreen(',
  ),
  'VoicePartsScreen': (
    'a11y_guideline_voice_screens_test.dart',
    'VoicePartsScreen(',
  ),
  'PianoTaskScreen': ('a11y_guideline_piano_task_test.dart', 'PianoRig('),
  'PianoTuningScreen': (
    'a11y_guideline_piano_tuning_test.dart',
    'PianoTuningScreen(',
  ),
  'V1PracticeListScreen': (
    'a11y_guideline_practice_screens_test.dart',
    'V1PracticeListScreen(',
  ),
  // OS-38: the first-use sound check (switch closed; light and dark).
  'SoundCheckScreen': (
    'a11y_guideline_correction_test.dart',
    'SoundCheckScreen(',
  ),
  'SetupWizardScreen': (
    'a11y_guideline_practice_screens_test.dart',
    'SetupWizardScreen(',
  ),
  'TestFlowScreen': (
    'a11y_guideline_practice_screens_test.dart',
    'TestFlowScreen(',
  ),
  // Özel sınıf; test akışından açılır, bölüm satırına dokunularak.
  'SelfCheckPart': (
    'a11y_guideline_practice_screens_test.dart',
    "Key('test-flow-part-\$i')",
  ),
  // Hesap/üyelik, izin, ilk dakikalar, nota gözlemi, kurulum kontrolü.
  'OstinatoMembershipPage': (
    'a11y_guideline_account_screens_test.dart',
    'OstinatoMembershipPage(',
  ),
  'ParentalConsentPage': (
    'a11y_guideline_account_screens_test.dart',
    'ParentalConsentPage(',
  ),
  'FirstThreeMinutesScreen': (
    'a11y_guideline_account_screens_test.dart',
    'FirstThreeMinutesScreen(',
  ),
  'GuitarNoteObservationScreen': (
    'a11y_guideline_account_screens_test.dart',
    'GuitarNoteObservationScreen(',
  ),
  'AccountStartupFailure': (
    'a11y_guideline_account_screens_test.dart',
    'AccountStartupFailure(',
  ),
  // YENI-21: Mikrofon sağlığı (Ayarlar'dan; izin açık/kapalı, açık + koyu).
  'MicrophoneHealthScreen': (
    'a11y_guideline_mic_health_test.dart',
    'MicrophoneHealthScreen(',
  ),
  // O2-162: müzik klavyesi (bayrak kapalı; bütün durumlar, açık + koyu).
  'MidiKeyboardScreen': (
    'a11y_guideline_midi_keyboard_test.dart',
    'MidiScreenRig(',
  ),
  // OS-48: the piece library (switch closed; light and dark).
  'PieceLibraryScreen': (
    'a11y_guideline_pieces_test.dart',
    'PieceLibraryScreen(',
  ),
  'PieceScreen': ('a11y_guideline_pieces_test.dart', 'PieceScreen('),
  // O2-079: the bar that comes back, and the run on that one bar.
  'NextDayRepeatScreen': (
    'a11y_guideline_next_day_repeat_test.dart',
    'NextDayRepeatScreen(',
  ),
  // Private class; opened from the page above by a real tap.
  'RepeatRunScreen': (
    'a11y_guideline_next_day_repeat_test.dart',
    "Key('repeat-play-memory')",
  ),
};

/// Gerekçeli muaf: kılavuz testi YOK; gerekçe, neyin eksik olduğunu söyler.
const Map<String, String> _exempt = <String, String>{
  'OstinatoAudioRoot':
      'kök sarmalayıcı (kullanıcı ona gitmez); yalnız ses kapanışı doğrulanamadığında '
      'tek metinli bir hata Scaffold\'u çizer. O dal sahte yerel ses hakemi ve '
      'kapanış hatası gerektirir (practice_audio_root; ses kolunun alanı); '
      'dokunulabilir öğe yok. Ayrı iş olarak Yönetim\'e bildirilir.',
  'OstinatoApp':
      'MaterialApp sarmalayıcısı; ekran değil (`screen_candidates.json` '
      'notADestination); içindeki yüzeyler (OstinatoHome, AccountStartupFailure) testli.',
};

void main() {
  final Map<String, dynamic> inv =
      jsonDecode(
            File('test/generated/screen_candidates.json').readAsStringSync(),
          )
          as Map<String, dynamic>;
  final Set<String> surfaces = <String>{
    ...(inv['candidates'] as List<dynamic>).cast<String>(),
    ...(inv['notADestination'] as Map<String, dynamic>).keys,
  };

  test('her ekran sınıfı kılavuz testli ya da gerekçeli muaf', () {
    final missing = surfaces.difference(<String>{
      ..._covered.keys,
      ..._exempt.keys,
    });
    expect(
      missing,
      isEmpty,
      reason:
          'kılavuz testi/muaf kaydı olmayan ekranlar: $missing. '
          'Yeni ekranı a11y_guideline_*_test.dart içine ekle ya da gerekçeli '
          'muaf kaydı yaz.',
    );
  });

  test('kayıtlarda bayat/çifte giriş yok', () {
    final stale = <String>{
      ..._covered.keys,
      ..._exempt.keys,
    }.difference(surfaces);
    expect(stale, isEmpty, reason: 'ekran kümesinde olmayan kayıt: $stale');
    expect(
      _covered.keys.toSet().intersection(_exempt.keys.toSet()),
      isEmpty,
      reason: 'bir sınıf hem testli hem muaf olamaz',
    );
    for (final e in _exempt.entries) {
      expect(
        e.value.trim().length,
        greaterThan(40),
        reason: '${e.key}: muaf gerekçesi açık olmalı',
      );
    }
  });

  for (final e in _covered.entries) {
    test('${e.key}: kılavuz testi dosyası sınıfı gerçekten kuruyor', () {
      final file = File('test/${e.value.$1}');
      expect(file.existsSync(), isTrue, reason: '${e.value.$1} var');
      expect(
        file.readAsStringSync(),
        contains(e.value.$2),
        reason: '${e.value.$1} içinde "${e.value.$2}" yok',
      );
    });
  }

  test('kılavuz dosyaları dört kılavuzun hepsini ister', () {
    for (final f in <String>{..._covered.values.map((v) => v.$1)}) {
      final src = File('test/$f').readAsStringSync();
      for (final g in const <String>[
        'androidTapTargetGuideline',
        'iOSTapTargetGuideline',
        'labeledTapTargetGuideline',
        'textContrastGuideline',
      ]) {
        expect(src, contains(g), reason: '$f: $g yok');
      }
    }
  });
}
