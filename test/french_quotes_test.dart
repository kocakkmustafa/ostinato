import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'support/new_courses_in_tree.dart';

/// French quotes keep a no-break space (U+00A0) inside, so that « or » never
/// stands alone at the end or the start of a line. In every French catalog of
/// the app and of the lessons.
final _bare = RegExp('«(?! )|(?<! )»');

Iterable<String> _texts(Object? value) sync* {
  if (value is String) {
    yield value;
  } else if (value is Map) {
    for (final v in value.values) {
      yield* _texts(v);
    }
  }
}

void main() {
  test('the rule sees a plain space, no space and a narrow space', () {
    expect(_bare.hasMatch('« Prêt »'), isFalse);
    expect(_bare.hasMatch('« Prêt »'), isTrue);
    expect(_bare.hasMatch('« Prêt »'), isTrue);
    expect(_bare.hasMatch('«Prêt»'), isTrue);
    expect(_bare.hasMatch('« Prêt »'), isTrue);
  });

  test('every French app and lesson text has U+00A0 inside « »', () {
    final files =
        Directory('assets/l10n')
            .listSync()
            .whereType<File>()
            .where((f) => RegExp(r'/fr(\.\w+)?\.json$').hasMatch(f.path))
            .toList()
          ..sort((a, b) => a.path.compareTo(b.path));
    expect(files, hasLength(5 + newCoursesInTree().length));
    var quotes = 0;
    final wrong = <String>[];
    for (final file in files) {
      final messages =
          (jsonDecode(file.readAsStringSync()) as Map)['messages'] as Map;
      for (final entry in messages.entries) {
        for (final text in _texts(entry.value)) {
          quotes += '«'.allMatches(text).length;
          if (_bare.hasMatch(text)) {
            wrong.add('${file.path} ${entry.key}: $text');
          }
        }
      }
    }
    expect(quotes, greaterThan(100));
    expect(wrong, isEmpty);
  });
}
