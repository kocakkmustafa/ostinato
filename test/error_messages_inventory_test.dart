import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_translation_catalog.dart';

/// YENİ-22: every error message a learner can read (network, subscription,
/// microphone, account) says what happened and what to do, in all 14 base
/// languages. The list is `config/error_messages_inventory.v1.json`.
///
/// (a) each id is in all 14 catalogs, non-empty, with the English placeholders;
/// (b) the English text holds the row's `what` and `action` pieces;
/// (c) drift guard: the source files the inventory lists carry no error-like
/// English literal that is neither an inventory row nor a reviewed
/// `notErrors` entry.
const _inventoryPath = 'config/error_messages_inventory.v1.json';

/// Phrases that make an English literal an error-like message. Deliberately
/// narrow: a new "could not ..." line in a listed file must be classified.
final _errorLike = RegExp(
  r"could not|couldn't|cannot|can't|can’t|unavailable|failed|did not|"
  r'declined|not allowed|not been confirmed|not be confirmed',
  caseSensitive: false,
);

final _placeholder = RegExp(r'\{v\d+\}');

Map<String, String> _catalog(String tag) {
  final json =
      jsonDecode(File('assets/l10n/$tag.json').readAsStringSync())
          as Map<String, dynamic>;
  // Plural entries are maps; only plain text can be an error message.
  return {
    for (final e in (json['messages'] as Map<String, dynamic>).entries)
      if (e.value is String) e.key: e.value as String,
  };
}

/// Dart string literals of [source]; adjacent literals are joined, escapes
/// for quotes, `$`, backslash and `\n` are undone.
List<String> _literals(String source) {
  const piece = r"""(?:'(?:[^'\\\n]|\\.)*'|"(?:[^"\\\n]|\\.)*")""";
  final run = RegExp('$piece(?:\\s*$piece)*');
  final one = RegExp(piece);
  String unescape(String s) =>
      s.replaceAllMapped(RegExp(r'\\(.)'), (m) => m[1] == 'n' ? '\n' : m[1]!);
  return [
    for (final m in run.allMatches(source))
      one
          .allMatches(m[0]!)
          .map((p) => unescape(p[0]!.substring(1, p[0]!.length - 1)))
          .join(),
  ];
}

void main() {
  final inventory =
      jsonDecode(File(_inventoryPath).readAsStringSync())
          as Map<String, dynamic>;
  final rows = (inventory['messages'] as List<dynamic>)
      .cast<Map<String, dynamic>>();
  final notErrors = (inventory['notErrors'] as List<dynamic>)
      .cast<Map<String, dynamic>>();
  final catalogs = {
    for (final tag in supportedLanguageTags) tag: _catalog(tag),
  };
  final en = catalogs['en']!;

  test('inventory covers the four classes and lists each id once', () {
    expect(inventory['classes'], [
      'network',
      'subscription',
      'microphone',
      'account',
    ]);
    final ids = [for (final r in rows) r['id'] as String];
    expect(ids.toSet(), hasLength(ids.length), reason: 'duplicate id');
    for (final cls in inventory['classes'] as List<dynamic>) {
      expect(rows.where((r) => r['class'] == cls), isNotEmpty, reason: '$cls');
    }
    for (final r in rows) {
      expect(
        inventory['classes'],
        contains(r['class']),
        reason: r['id'] as String,
      );
      expect(
        (r['sources'] as List<dynamic>),
        isNotEmpty,
        reason: r['id'] as String,
      );
    }
  });

  test('every inventory id is in all 14 base-language catalogs, non-empty', () {
    expect(supportedLanguageTags, hasLength(14));
    final problems = <String>[];
    for (final r in rows) {
      final id = r['id'] as String;
      final source = en[id];
      for (final tag in supportedLanguageTags) {
        final text = catalogs[tag]![id];
        if (text == null || text.trim().isEmpty) {
          problems.add('$tag missing $id');
          continue;
        }
        if (source != null &&
            _placeholder.allMatches(text).map((m) => m[0]).toSet().toString() !=
                _placeholder
                    .allMatches(source)
                    .map((m) => m[0])
                    .toSet()
                    .toString()) {
          problems.add('$tag placeholders differ $id');
        }
      }
    }
    expect(problems, isEmpty);
  });

  test('every error message says what happened and what to do (EN)', () {
    final problems = <String>[];
    for (final r in rows) {
      final id = r['id'] as String;
      final text = (en[id] ?? '').toLowerCase();
      for (final part in ['what', 'action']) {
        final fragment = (r[part] as String).toLowerCase();
        if (fragment.isEmpty || !text.contains(fragment)) {
          problems.add('$id lacks $part "$fragment" in: $text');
        }
      }
      if (RegExp(r'\bwrong\b', caseSensitive: false).hasMatch(text)) {
        problems.add('$id says "wrong"');
      }
    }
    expect(problems, isEmpty);
  });

  test('the inventory sources really carry each message', () {
    final texts = <String, Set<String>>{};
    final problems = <String>[];
    for (final r in rows) {
      final id = r['id'] as String;
      for (final path in (r['sources'] as List<dynamic>).cast<String>()) {
        final found = texts.putIfAbsent(
          path,
          () => _literals(File(path).readAsStringSync()).toSet(),
        );
        if (!found.contains(en[id])) {
          problems.add('$path has no literal for $id');
        }
      }
    }
    expect(problems, isEmpty);
  });

  test('drift guard: listed sources hold no unlisted error-like message', () {
    final listed = {for (final r in rows) r['id'] as String};
    final excluded = {for (final n in notErrors) n['id'] as String};
    for (final n in notErrors) {
      expect(en, contains(n['id']), reason: 'notErrors id not in catalog');
      expect((n['reason'] as String).trim(), isNotEmpty);
      expect(
        listed,
        isNot(contains(n['id'])),
        reason: 'both listed and excluded',
      );
    }
    final idsByText = <String, Set<String>>{};
    en.forEach((id, text) => idsByText.putIfAbsent(text, () => {}).add(id));
    final files = {
      for (final r in rows) ...(r['sources'] as List<dynamic>).cast<String>(),
    };
    final unlisted = <String>[];
    for (final path in files) {
      for (final literal in _literals(File(path).readAsStringSync())) {
        final ids = idsByText[literal];
        if (ids == null || !_errorLike.hasMatch(literal)) continue;
        if (ids.any((id) => listed.contains(id) || excluded.contains(id))) {
          continue;
        }
        unlisted.add('$path: $literal');
      }
    }
    expect(
      unlisted,
      isEmpty,
      reason:
          'Add each to the inventory (what + action) or to notErrors '
          'with a reason.',
    );
  });
}
