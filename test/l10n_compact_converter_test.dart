// OST-246: the packaged l10n catalogs are the compact form of the readable
// files in the repository. The readable files stay the single source (the
// generator, `--check` and the other tests keep reading them); only the packed
// bytes get smaller. This pins the converter's contract on the real catalogs:
// same JSON (values and key order), deterministic bytes, strictly smaller, one
// line. Source-level on purpose: whether `flutter test` and `flutter build` run
// the converter is measured separately (feasibility run), not assumed here.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../tool/l10n_compact/compact_json.dart';
import 'support/l10n_union.dart';
import 'support/new_courses_in_tree.dart';

List<File> _catalogs() {
  final files =
      Directory('assets/l10n')
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.json'))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));
  return files;
}

/// Deep equality of decoded JSON that also compares map key ORDER (a plain
/// `==` on maps ignores it).
bool _sameJson(Object? a, Object? b) {
  if (a is Map && b is Map) {
    final ka = a.keys.toList();
    final kb = b.keys.toList();
    if (ka.length != kb.length) return false;
    for (var i = 0; i < ka.length; i++) {
      if (ka[i] != kb[i]) return false;
      if (!_sameJson(a[ka[i]], b[kb[i]])) return false;
    }
    return true;
  }
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!_sameJson(a[i], b[i])) return false;
    }
    return true;
  }
  return a == b;
}

void main() {
  test('the real catalogs are really read (no vacuous pass)', () {
    final files = _catalogs();
    // 14 main catalogs + 12 languages x (gtr, ear, voc, pno) course files (en/tr stay whole).
    // A new course adds its own 12 files.
    expect(files.length, 14 + 12 * (4 + newCoursesInTree().length));
    // Every catalog carries the same message ids; the exact number moves with
    // the product copy, so it is not pinned here, only that it is large.
    final counts = <int>{
      for (final f in files)
        if (f.uri.pathSegments.last.split('.').length == 2)
          l10nMessages(f.uri.pathSegments.last.split('.').first).length,
    };
    expect(counts.length, 1, reason: 'catalogs differ in message count');
    expect(counts.single, greaterThan(10000));
  });

  test('compact output parses to the same JSON as the repository file', () {
    for (final f in _catalogs()) {
      final source = f.readAsStringSync();
      final compact = compactCatalogJson(source);
      expect(
        _sameJson(jsonDecode(compact), jsonDecode(source)),
        isTrue,
        reason: '${f.path}: compact JSON differs from the repository file',
      );
    }
  });

  test('compact output is deterministic', () {
    for (final f in _catalogs()) {
      final source = f.readAsStringSync();
      expect(
        compactCatalogJson(source),
        compactCatalogJson(source),
        reason: f.path,
      );
      // Re-compacting the compact form changes nothing (idempotent).
      final once = compactCatalogJson(source);
      expect(compactCatalogJson(once), once, reason: f.path);
    }
  });

  test('compact output is strictly smaller and one line', () {
    for (final f in _catalogs()) {
      final source = f.readAsStringSync();
      final compact = compactCatalogJson(source);
      expect(
        utf8.encode(compact).length,
        lessThan(utf8.encode(source).length),
        reason: '${f.path}: compact form is not smaller',
      );
      expect(
        compact.contains('\n'),
        isFalse,
        reason: '${f.path}: compact form still has line breaks',
      );
    }
  });

  test('the equality check bites (value, key order, extra key)', () {
    final source = File('assets/l10n/en.json').readAsStringSync();
    final base = jsonDecode(source) as Map<String, dynamic>;
    expect(_sameJson(base, jsonDecode(source)), isTrue);

    final messages = Map<String, dynamic>.from(base['messages'] as Map);
    final firstKey = messages.keys.first;

    final changedValue = Map<String, dynamic>.from(base)
      ..['messages'] = (Map<String, dynamic>.from(messages)
        ..[firstKey] = '${messages[firstKey]} ');
    expect(_sameJson(base, changedValue), isFalse);

    final reversed = Map<String, dynamic>.from(base)
      ..['messages'] = Map<String, dynamic>.fromEntries(
        messages.entries.toList().reversed,
      );
    expect(_sameJson(base, reversed), isFalse);

    final extra = Map<String, dynamic>.from(base)
      ..['messages'] = (Map<String, dynamic>.from(messages)..['x'] = 'y');
    expect(_sameJson(base, extra), isFalse);
  });
}
