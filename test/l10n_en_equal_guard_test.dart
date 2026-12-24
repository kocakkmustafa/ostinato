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
/// a visible debt, not a legitimate equality.
///
/// Ratchet: the cell count of EVERY class and the exact `unrun` cell set are
/// pinned below. A new untranslated cell (under any class label), a class
/// switch, or a swapped `unrun` cell turns this test red until these numbers
/// are edited on purpose in review. Numbers only go DOWN: when a cell gets
/// translated its row entry goes away and the pinned number is lowered.
const Map<String, int> pinnedCellCounts = {
  'ad': 151,
  'ortak': 105,
  'vocal': 44,
  'unrun': 10,
};

/// `lang:key` cells that wait for a native review (OST-261). Only shrinks.
const Set<String> pinnedUnrunCells = {
  'de:dfcee4024c2ffeb4',
  'es-419:dfcee4024c2ffeb4',
  'pt-BR:dfcee4024c2ffeb4',
  'pt-BR:a8990d12c5d933b1',
  // "Hänschen klein (Lightly Row)": the parenthetical English gloss is a
  // translation question for a native reviewer; the title itself stays.
  'ar:7e8358c83fd7f326',
  'es-419:7e8358c83fd7f326',
  'fr:7e8358c83fd7f326',
  'id:7e8358c83fd7f326',
  'it:7e8358c83fd7f326',
  'pt-BR:7e8358c83fd7f326',
};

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
  List<Map<String, dynamic>> rows, {
  Map<String, int> counts = pinnedCellCounts,
  Set<String> unrunCells = pinnedUnrunCells,
}) {
  final out = <String>[];
  final same = enEqualCells(en, catalogs);
  final listed = <String>{};
  final perClass = <String, int>{for (final c in _classes) c: 0};
  final unrunSeen = <String>{};
  for (final r in rows) {
    final cls = r['sinif'] as String?;
    final key = r['anahtar'] as String;
    final langs = (r['diller'] as List).cast<String>();
    if (!_classes.contains(cls)) out.add('$key: bilinmeyen sınıf $cls');
    if (((r['gerekce'] as String?) ?? '').trim().length < 10) {
      out.add('$key: gerekçe yok');
    }
    if (langs.isEmpty) out.add('$key: boş diller listesi');
    if (r['metin'] != en[key]) out.add('$key: metin en kaynağıyla uyuşmuyor');
    if (cls == 'unrun' && r['bilet'] != 'OST-261') {
      out.add('$key: unrun satırı bilet atfı (OST-261) ister');
    }
    for (final l in langs) {
      final cell = '$l:$key';
      if (!same.contains(cell)) {
        out.add('$cell: listede ama artık EN ile aynı değil, satırdan çıkar');
      }
      if (!listed.add(cell)) out.add('$cell: iki satırda');
      if (perClass.containsKey(cls)) perClass[cls!] = perClass[cls]! + 1;
      if (cls == 'unrun') unrunSeen.add(cell);
    }
  }
  for (final cell in same.difference(listed)) {
    out.add('$cell: çevrilmemiş görünüyor, listede yok');
  }
  for (final cell in unrunSeen.difference(unrunCells)) {
    out.add('$cell: yeni unrun hücresi, sabit kümede yok (yalnız inebilir)');
  }
  for (final cell in unrunCells.difference(unrunSeen)) {
    out.add(
      '$cell: sabit unrun hücresi artık unrun satırında yok; '
      'çevrildiyse sabit kümeden ve sayıdan düş',
    );
  }
  for (final e in counts.entries) {
    if (perClass[e.key] != e.value) {
      out.add('${e.key} hücre sayısı ${perClass[e.key]}, sabit ${e.value}');
    }
  }
  return out;
}

void main() {
  // YENİ-13: lesson text lives in assets/l10n/<tag>.<course>.json; the guard
  // judges the union, like the old single catalog.
  Map<String, dynamic> catalog(String tag) => {
    for (final suffix in ['', '.gtr', '.ear', '.voc', '.pno'])
      if (suffix.isEmpty || File('assets/l10n/$tag$suffix.json').existsSync())
        ...(jsonDecode(File('assets/l10n/$tag$suffix.json').readAsStringSync())
                as Map<String, dynamic>)['messages']
            as Map<String, dynamic>,
  };

  final en = catalog('en');
  final tags = [
    for (final f in Directory('assets/l10n').listSync())
      if (f is File &&
          f.path.endsWith('.json') &&
          f.uri.pathSegments.last.split('.').length ==
              2) // YENİ-13: not <tag>.<course>.json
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
      'k4': 'Metronome',
    };
    Map<String, Map<String, dynamic>> de(Map<String, dynamic> values) => {
      'de': values,
    };
    final translated = {
      'k1': 'Lektionsplan',
      'k2': 'Bluetooth',
      'k3': 'Hallo',
      'k4': 'Metronom',
    };
    Map<String, dynamic> row(
      String key,
      String cls, {
      List<String> langs = const ['de'],
    }) => {
      'anahtar': key,
      'sinif': cls,
      'diller': langs,
      'metin': synEn[key],
      'gerekce': 'sentetik gerekçe, yeterince uzun',
      if (cls == 'unrun') 'bilet': 'OST-261',
    };
    // Pinned numbers of the synthetic world: 1 `ad` cell (k2), 1 unrun (k1).
    const counts = {'ad': 1, 'ortak': 0, 'vocal': 0, 'unrun': 1};
    const unrun = {'de:k1'};
    List<String> run(
      Map<String, dynamic> values,
      List<Map<String, dynamic>> rows, {
      Map<String, int> pin = counts,
      Set<String> pinUnrun = unrun,
    }) =>
        violations(synEn, de(values), rows, counts: pin, unrunCells: pinUnrun);

    test('baseline: listed + pinned world is green', () {
      expect(
        run(
          {...translated, 'k1': 'Lesson plan'},
          [row('k2', 'ad'), row('k1', 'unrun')],
        ),
        isEmpty,
      );
    });

    test('untranslated string outside the list is red', () {
      final v = run(
        {...translated, 'k1': 'Lesson plan', 'k4': 'Metronome'},
        [row('k2', 'ad'), row('k1', 'unrun')],
      );
      expect(
        v.any((m) => m.contains('de:k4') && m.contains('listede yok')),
        isTrue,
      );
    });

    test('stale list entry (now translated) is red', () {
      final v = run(
        {...translated, 'k1': 'Lesson plan', 'k2': 'Blauzahn'},
        [row('k2', 'ad'), row('k1', 'unrun')],
      );
      expect(v.any((m) => m.contains('de:k2') && m.contains('çıkar')), isTrue);
    });

    test('new cell hidden under an `ad` label breaks the class count', () {
      final v = run(
        {...translated, 'k1': 'Lesson plan', 'k4': 'Metronome'},
        [row('k2', 'ad'), row('k1', 'unrun'), row('k4', 'ad')],
      );
      expect(v, ['ad hücre sayısı 2, sabit 1']);
    });

    test('new unrun row is red (not in the pinned set, count up)', () {
      final v = run(
        {...translated, 'k1': 'Lesson plan', 'k4': 'Metronome'},
        [row('k2', 'ad'), row('k1', 'unrun'), row('k4', 'unrun')],
      );
      expect(
        v.any((m) => m.contains('de:k4') && m.contains('yeni unrun')),
        isTrue,
      );
      expect(v.any((m) => m.contains('unrun hücre sayısı 2')), isTrue);
    });

    test('swapping an unrun cell at the same count is red', () {
      final v = run(
        {...translated, 'k1': 'Lektionsplan', 'k4': 'Metronome'},
        [row('k2', 'ad'), row('k4', 'unrun')],
      );
      expect(
        v.any((m) => m.contains('de:k4') && m.contains('yeni unrun')),
        isTrue,
      );
      expect(
        v.any((m) => m.contains('de:k1') && m.contains('sabit unrun')),
        isTrue,
      );
    });

    test('moving an unrun cell to another class is red', () {
      final v = run(
        {...translated, 'k1': 'Lesson plan'},
        [row('k2', 'ad'), row('k1', 'ortak')],
      );
      expect(
        v.any((m) => m.contains('de:k1') && m.contains('sabit unrun')),
        isTrue,
      );
      expect(v.any((m) => m.contains('ortak hücre sayısı 1')), isTrue);
    });

    test('row without class, reason, languages or matching text is red', () {
      final v = run(translated, [
        {
          'anahtar': 'k2',
          'sinif': 'serbest',
          'diller': <String>[],
          'metin': 'başka',
          'gerekce': '',
        },
      ]);
      expect(v.any((m) => m.contains('bilinmeyen sınıf')), isTrue);
      expect(v.any((m) => m.contains('gerekçe yok')), isTrue);
      expect(v.any((m) => m.contains('boş diller')), isTrue);
      expect(v.any((m) => m.contains('uyuşmuyor')), isTrue);
    });

    test('same cell in two rows is red', () {
      final v = run(
        {...translated, 'k1': 'Lesson plan'},
        [row('k2', 'ad'), row('k2', 'ortak'), row('k1', 'unrun')],
      );
      expect(
        v.any((m) => m.contains('de:k2') && m.contains('iki satırda')),
        isTrue,
      );
    });
  });
}
