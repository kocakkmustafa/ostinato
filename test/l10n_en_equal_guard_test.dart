import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// OST-260: a catalog value that equals the English source (and has a real
/// Latin word) must be a listed, justified exception, never a silent
/// untranslated string. The list is `test/l10n_en_equal_allowlist.json`
/// (key + languages + class + reason per row). Hindi keeps its own guard
/// (`hindi_catalog_script_test.dart`) and is not scanned here.
///
/// Class `unrun` = still waiting for a native-speaker review (OST-261). It is
/// a visible debt, not a legitimate equality. Its cell count is pinned below
/// and may only go DOWN: add a row and this test is red.
const int unrunCellCeiling = 4;

const _classes = {'ad', 'ortak', 'vocal', 'unrun'};
final _latinWord = RegExp(r'[A-Za-z]{4,}');

/// `lang:key` cells where the catalog repeats the English string.
Set<String> enEqualCells(
  Map<String, dynamic> en,
  Map<String, Map<String, dynamic>> catalogs,
) => {
  for (final c in catalogs.entries)
    for (final e in en.entries)
      if (e.value is String &&
          _latinWord.hasMatch(e.value as String) &&
          c.value[e.key] == e.value)
        '${c.key}:${e.key}',
};

/// Every rule violation of the allow list against the catalogs.
List<String> violations(
  Map<String, dynamic> en,
  Map<String, Map<String, dynamic>> catalogs,
  List<Map<String, dynamic>> rows,
) {
  final out = <String>[];
  final same = enEqualCells(en, catalogs);
  final listed = <String, String>{}; // cell -> class
  var unrun = 0;
  for (final r in rows) {
    final cls = r['sinif'] as String?;
    final key = r['anahtar'] as String;
    if (!_classes.contains(cls)) out.add('$key: bilinmeyen sınıf $cls');
    if (((r['gerekce'] as String?) ?? '').trim().length < 10) {
      out.add('$key: gerekçe yok');
    }
    if (cls == 'unrun' && r['bilet'] != 'OST-261') {
      out.add('$key: unrun satırı bilet atfı (OST-261) ister');
    }
    for (final l in (r['diller'] as List).cast<String>()) {
      final cell = '$l:$key';
      if (!same.contains(cell)) {
        out.add('$cell: listede ama artık EN ile aynı değil, satırdan çıkar');
      }
      if (listed.containsKey(cell)) out.add('$cell: iki satırda');
      listed[cell] = cls ?? '';
      if (cls == 'unrun') unrun++;
    }
  }
  for (final cell in same.difference(listed.keys.toSet())) {
    out.add('$cell: çevrilmemiş görünüyor, listede yok');
  }
  if (unrun != unrunCellCeiling) {
    out.add(
      'unrun hücre sayısı $unrun, sabit $unrunCellCeiling (yalnız inebilir)',
    );
  }
  return out;
}

void main() {
  Map<String, dynamic> catalog(String tag) =>
      (jsonDecode(File('assets/l10n/$tag.json').readAsStringSync())
              as Map<String, dynamic>)['messages']
          as Map<String, dynamic>;

  final en = catalog('en');
  final tags = [
    for (final f in Directory('assets/l10n').listSync())
      if (f is File && f.path.endsWith('.json'))
        f.uri.pathSegments.last.replaceAll('.json', ''),
  ]..sort();
  final targets = tags.where((t) => !{'en', 'tr', 'hi'}.contains(t)).toList();
  final catalogs = {for (final t in targets) t: catalog(t)};
  final rows =
      ((jsonDecode(File('test/l10n_en_equal_allowlist.json').readAsStringSync())
                  as Map<String, dynamic>)['satirlar']
              as List)
          .cast<Map<String, dynamic>>();

  test('scans the 11 non-hi, non-source catalogs', () {
    expect(targets.length, 11, reason: 'catalog set changed: $targets');
  });

  test('every EN-equal catalog value is a listed, justified exception', () {
    expect(violations(en, catalogs, rows), isEmpty);
  });

  group('guard bites (synthetic catalogs)', () {
    final synEn = <String, dynamic>{
      'k1': 'Lesson plan',
      'k2': 'Bluetooth',
      'k3': 'Hello',
    };
    Map<String, Map<String, dynamic>> synCats(Map<String, dynamic> de) => {
      'de': de,
    };
    List<Map<String, dynamic>> synRows({int unrun = 0}) => [
      {
        'anahtar': 'k2',
        'sinif': 'ad',
        'diller': ['de'],
        'gerekce': 'marka adı, çevrilmez',
      },
      if (unrun > 0)
        {
          'anahtar': 'k1',
          'sinif': 'unrun',
          'diller': ['de'],
          'gerekce': 'anadil bekliyor, çeviri adayı',
          'bilet': 'OST-261',
        },
    ];

    test('untranslated string outside the list is red', () {
      final v = violations(
        synEn,
        synCats({'k1': 'Lesson plan', 'k2': 'Bluetooth', 'k3': 'Hallo'}),
        synRows(),
      );
      expect(
        v.any((m) => m.contains('de:k1') && m.contains('listede yok')),
        isTrue,
      );
    });

    test('translated string needs no entry', () {
      final v = violations(
        synEn,
        synCats({'k1': 'Lektionsplan', 'k2': 'Bluetooth', 'k3': 'Hallo'}),
        synRows(),
      );
      expect(v.where((m) => !m.contains('unrun')), isEmpty);
    });

    test('stale list entry (now translated) is red', () {
      final v = violations(
        synEn,
        synCats({'k1': 'Lektionsplan', 'k2': 'Blauzahn', 'k3': 'Hallo'}),
        synRows(),
      );
      expect(v.any((m) => m.contains('de:k2') && m.contains('çıkar')), isTrue);
    });

    test('a new unrun row breaks the ceiling (ratchet bites)', () {
      final v = violations(
        synEn,
        synCats({'k1': 'Lesson plan', 'k2': 'Bluetooth', 'k3': 'Hallo'}),
        synRows(unrun: 1),
      );
      expect(v.any((m) => m.contains('unrun hücre sayısı 1')), isTrue);
    });

    test('row without reason or class is red', () {
      final v = violations(
        synEn,
        synCats({'k1': 'Lektionsplan', 'k2': 'Bluetooth', 'k3': 'Hallo'}),
        [
          {
            'anahtar': 'k2',
            'sinif': 'serbest',
            'diller': ['de'],
            'gerekce': '',
          },
        ],
      );
      expect(v.any((m) => m.contains('bilinmeyen sınıf')), isTrue);
      expect(v.any((m) => m.contains('gerekçe yok')), isTrue);
    });
  });
}
