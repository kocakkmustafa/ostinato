// OST-099 (DEN-AE-09, 20, 22): ölçek (≥ 2,0) testinde adı geçmeyen UI dosyası
// kalmasın. Envanter KAYNAKTAN türetilir: `lib/app` altındaki, public bir
// widget sınıfı olan ve `Text(` çizen her dosya; kapsam = o sınıflardan birinin
// adı `TextScaler.linear(` / `textScaleFactor` kullanan herhangi bir test
// dosyasında geçmesi. Yeni ekran ölçek testine bağlanmazsa BU TEST KIRILIR; ya
// gerekçeli muaf listesine yazılır ya da matrise eklenir.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Başka bilet/oturumun ağacı: kendi büyük-yazı testleri var, bu bilette
/// dokunulmaz (Yönetim kararı 2026-12-03). Önek eşleşmesi.
const Map<String, String> _ownedElsewhere = <String, String>{
  'lib/app/stage/':
      'sahne katmanı: stage_large_text_test (Arayüz-5, OST-173/174/178)',
  'lib/app/practice/': 'pratik: ux_05g3_shelf_practice_parity_test (Arayüz-5)',
  'lib/app/retention/': 'haftalık hedef kartı (Arayüz-5)',
};

/// Tam yol -> gerekçe. Ölçek testi dosya adıyla görmez ama başka bir yüzeyle
/// çizilir ya da çizilecek metni yok.
const Map<String, String> _exempt = <String, String>{
  'lib/app/screens/guitar_practice_cards.dart':
      'NoteObservationCard/MeasuredPracticeCard InstrumentScreenRoute içinde '
      '(instrument_screen.dart:89,99); "calgi-sayfasi" matrisi çizer',
  'lib/app/licenses/ostinato_licenses.dart':
      'OstinatoLicensesEntry SettingsScreen içinde (settings_screen.dart:244); '
      '"ayarlar" matrisi çizer; lisans sayfası Flutter\'ın LicensePage\'i',
  'lib/app/design/widgets.dart':
      'ilkel bileşenler (GlassCard, PrimaryButton...): her matris ekranı çizer',
};

String _code(File f) =>
    f.readAsLinesSync().where((l) => !l.trimLeft().startsWith('//')).join('\n');

void main() {
  test('ölçek testinde adı geçmeyen UI dosyası yok', () {
    final scaleTests = Directory('test')
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('_test.dart'))
        .where((f) {
          final s = f.readAsStringSync();
          return s.contains('TextScaler.linear(') ||
              s.contains('textScaleFactor') ||
              s.contains('pumpOverflowScreen(') ||
              // The shared sizes of overflow_rig.dart: all are 2.0 or more.
              s.contains('in overflowCases');
        })
        .map((f) => f.readAsStringSync())
        .join('\n');
    expect(scaleTests, isNotEmpty, reason: 'ölçek testi bulunamadı');

    final widgetClass = RegExp(
      r'^class ([A-Z][A-Za-z0-9]*) extends (StatelessWidget|StatefulWidget)',
      multiLine: true,
    );
    final uncovered = <String>[];
    for (final f in Directory('lib/app').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      final path = f.path;
      if (_ownedElsewhere.keys.any(path.startsWith)) continue;
      if (_exempt.containsKey(path)) continue;
      final src = _code(f);
      if (!src.contains('Text(')) continue;
      final names = widgetClass
          .allMatches(src)
          .map((m) => m.group(1)!)
          .toList();
      if (names.isEmpty) continue;
      final covered = names.any((n) => RegExp('\\b$n\\b').hasMatch(scaleTests));
      if (!covered) uncovered.add('$path [${names.join(', ')}]');
    }
    uncovered.sort();
    expect(
      uncovered,
      isEmpty,
      reason:
          'ölçek (≥2,0) testinde geçmeyen UI dosyası: matrise ekle ya da '
          '_exempt\'e gerekçeyle yaz:\n${uncovered.join('\n')}',
    );
  });

  test('muaf listeleri bayat değil', () {
    for (final p in _exempt.keys) {
      expect(File(p).existsSync(), isTrue, reason: '$p yok: girişi sil');
    }
    for (final p in _ownedElsewhere.keys) {
      expect(Directory(p).existsSync(), isTrue, reason: '$p yok: girişi sil');
    }
  });
}
