import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// OST-103 (P0): the Hindi catalog must not leave English words in running
/// text. The word "beat" stays "बीट" (1000+ lines already use it); strings
/// whose Hindi value equals the English source are listed here on purpose.
void main() {
  Map<String, dynamic> catalog(String tag) =>
      (jsonDecode(File('assets/l10n/$tag.json').readAsStringSync())
              as Map<String, dynamic>)['messages']
          as Map<String, dynamic>;

  Iterable<String> forms(Object? value) =>
      value is Map ? value.values.cast<String>() : [value as String];

  final hi = catalog('hi');
  final en = catalog('en');

  test('hi has no Latin "beat" word left in running text', () {
    final beat = RegExp(r'\bbeats?\b', caseSensitive: false);
    final left = <String>[
      for (final e in hi.entries)
        if (forms(e.value).any(beat.hasMatch)) e.key,
    ];
    expect(left, isEmpty, reason: '${left.length} hi strings still say "beat"');
  });

  // Proper names, brands and tunings stay Latin on purpose.
  const properNames = <String, String>{
    'd154317f0cc9d76a': 'DADGAD tuning name',
    '86d7384c1970800e': 'Bluetooth brand name',
    '073fddebda9b2aad': 'song title: Caro mio ben',
    '1124bbc9a3e4b553': 'song title: De Colores',
    '1312e29c7c6404eb': 'song title: God Rest You Merry, Gentlemen',
    '909d6102558fc3b9': 'song title: The Water Is Wide',
    'a84f6dd9e770b379': 'song title: Shenandoah',
    'b508d9a0783d080d': 'song title: Au clair de la lune',
    'f1b5cb5cd1b5d621': 'song title: Sakura Sakura',
  };
  // Single-word fragments of the vocal course (its written course file was
  // removed in OST-134). The voice course is outside 2.0 (OST-016) and
  // the same fragments are English in all 13 other catalogs.
  const outOfScopeVocalFragments = <String, String>{
    '412305e3c40a1a06': 'pause',
    '6317c03d6c5829c2': 'small',
    'be0112f9795f9ccc': 'here',
    'f3ed79520fed8116': 'Take',
  };

  test('hi value equal to English is only a listed name or fragment', () {
    final latinWord = RegExp(r'[A-Za-z]{4,}');
    final same = <String>{
      for (final e in hi.entries)
        if (e.value is String &&
            e.value == en[e.key] &&
            latinWord.hasMatch(e.value as String))
          e.key,
    };
    final allowed = {...properNames.keys, ...outOfScopeVocalFragments.keys};
    expect(
      same.difference(allowed),
      isEmpty,
      reason: 'untranslated hi strings outside the allow list',
    );
    expect(
      allowed.difference(same),
      isEmpty,
      reason: 'allow list entry is no longer English-equal: remove it',
    );
  });
}
