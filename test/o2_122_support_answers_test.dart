// O2-122: the support answers in 12 languages (`docs/support/FAQ.<tag>.md`)
// keep step with the English answers in `docs/support/FAQ.md`: the same 18
// numbers, paragraphs, lists and addresses, and every quoted button is the
// app's own text. Nothing here is a list of its own: what is expected is read
// from the English answers, so a changed answer there asks for the same change
// in the 12 files.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motion_account/motion_account.dart';
import 'package:ostinato/app/app_message_ids.dart';

const Map<String, Locale> _locales = <String, Locale>{
  'ar': Locale('ar'),
  'de': Locale('de'),
  'es-419': Locale('es', '419'),
  'fr': Locale('fr'),
  'hi': Locale('hi'),
  'id': Locale('id'),
  'it': Locale('it'),
  'ja': Locale('ja'),
  'ko': Locale('ko'),
  'pl': Locale('pl'),
  'pt-BR': Locale('pt', 'BR'),
  'zh-Hans': Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hans'),
};

const String _notRead = 'No native speaker has read this file.';

/// Tuner modes: the English answer names them without quotation marks.
const List<String> _modes = <String>['Auto', 'Manual', 'Chromatic'];

final RegExp _quoted = RegExp(
  '„([^”“]+)[”“]|“([^”]+)”|«([^»]+)»|「([^」]+)」|"([^"]+)"',
);
final RegExp _address = RegExp(
  r'https?://[A-Za-z0-9./#_-]*[A-Za-z0-9]|[a-z]+@[a-z.]*[a-z]',
);

List<String> _quotes(String text) => <String>[
  for (final m in _quoted.allMatches(text))
    <int>[1, 2, 3, 4, 5].map(m.group).nonNulls.single.trim(),
];

List<String> _paragraphs(String text) => text.trim().split(RegExp(r'\n\s*\n'));

List<String> _bullets(String text) => <String>[
  for (final line in text.split('\n'))
    if (line.startsWith('- ')) line.substring(2),
];

/// Sections by number; 0 is "How to open Settings".
Map<int, String> _sections(String file) {
  final out = <int, String>{};
  for (final part in file.split(RegExp('^## ', multiLine: true)).skip(1)) {
    final end = part.indexOf('\n');
    final number = RegExp(r'^(\d+)\. \S').firstMatch(part);
    if (number == null && out.isNotEmpty) break; // "Not answered here"
    out[int.parse(number?.group(1) ?? '0')] = part.substring(end + 1);
  }
  return out;
}

final Map<int, String> _source = _sections(
  File('docs/support/FAQ.md').readAsStringSync(),
);

String _between(String text, String from, String to) =>
    text.split(from)[1].split(to).first.trim();

String _en(int n) => _between(_source[n]!, '**EN.**', '**TR.**');

String _tr(int n) => _between(_source[n]!, '**TR.**', '\nSource:');

/// The plain messages of one language (plural forms are maps, left out).
Map<String, String> _catalog(String tag) {
  final file =
      jsonDecode(File('assets/l10n/$tag.json').readAsStringSync())
          as Map<String, dynamic>;
  final messages = file['messages'] as Map<String, dynamic>;
  return <String, String>{
    for (final e in messages.entries)
      if (e.value case final String text) e.key: text,
  };
}

/// The app's texts in one language for an English label.
Set<String> _labels(String en, Map<String, String> catalog, Locale locale) => {
  for (final e in appMessageIds.entries)
    if (e.key.$1 == en) catalog[e.value]!,
  for (final key in MotionAccountString.values)
    if (MotionAccountLocalizations.templateFor(const Locale('en'), key) == en)
      MotionAccountLocalizations.templateFor(locale, key),
};

/// As [_labels], narrowed by the Turkish answer when one English word stands
/// for two things ("Setup", "Tuner").
Set<String> _quotedLabels(
  int n,
  String en,
  Map<String, String> catalog,
  Locale locale,
) {
  final turkish = _quotes(_tr(n)).toSet();
  final narrowed = <String>{
    for (final e in appMessageIds.entries)
      if (e.key.$1 == en && turkish.contains(e.key.$2)) catalog[e.value]!,
    for (final key in MotionAccountString.values)
      if (MotionAccountLocalizations.templateFor(const Locale('en'), key) ==
              en &&
          turkish.contains(
            MotionAccountLocalizations.templateFor(const Locale('tr'), key),
          ))
        MotionAccountLocalizations.templateFor(locale, key),
  };
  return narrowed.isEmpty ? _labels(en, catalog, locale) : narrowed;
}

void main() {
  test('the source has the 18 answers and the line on Settings', () {
    expect(_source.keys, List<int>.generate(19, (i) => i));
  });

  test('there is one file for each of the 12 languages', () {
    final files = <String>{
      for (final f in Directory('docs/support').listSync().whereType<File>())
        if (RegExp(r'^FAQ\..+\.md$').hasMatch(f.uri.pathSegments.last))
          f.uri.pathSegments.last,
    };
    expect(files, <String>{for (final tag in _locales.keys) 'FAQ.$tag.md'});
  });

  for (final MapEntry(key: tag, value: locale) in _locales.entries) {
    group(tag, () {
      final file = File('docs/support/FAQ.$tag.md').readAsStringSync();
      final sections = _sections(file);
      final catalog = _catalog(tag);

      test('says that no native speaker has read it', () {
        expect(file.split('\n## ').first, contains(_notRead));
      });

      test('same numbers, paragraphs, lists and addresses', () {
        expect(sections.keys, _source.keys);
        for (final n in _source.keys) {
          final text = sections[n]!, en = _en(n);
          final why = '$tag answer $n';
          expect(_paragraphs(text).length, _paragraphs(en).length, reason: why);
          expect(_bullets(text).length, _bullets(en).length, reason: why);
          expect(
            _address.allMatches(text).map((m) => m.group(0)),
            _address.allMatches(en).map((m) => m.group(0)),
            reason: why,
          );
          expect(text, isNot(contains('[[')), reason: why);
        }
      });

      test('every quoted button is the app\'s own text', () {
        for (final n in _source.keys) {
          final found = _quotes(sections[n]!);
          final known = <String>{};
          for (final en in _quotes(_en(n))) {
            final labels = _quotedLabels(n, en, catalog, locale);
            final why = '$tag answer $n: "$en" is $labels, quoted: $found';
            if (labels.isNotEmpty) {
              expect(found.any(labels.contains), isTrue, reason: why);
              known.addAll(labels);
            } else {
              // A piece of a longer app sentence.
              final whole = <String>[
                for (final e in appMessageIds.entries)
                  if (e.key.$1.contains(en)) catalog[e.value]!,
              ];
              expect(whole, isNotEmpty, reason: 'not in the app: $why');
              final piece = found.where(
                (q) => q.length > 10 && whole.any((w) => w.contains(q)),
              );
              expect(piece, isNotEmpty, reason: '$why in $whole');
              known.addAll(piece);
            }
          }
          for (final extra in found.toSet().difference(known)) {
            expect(
              n == 9 || n == 16,
              isTrue,
              reason: '$tag answer $n quotes "$extra", the English does not',
            );
            expect(
              catalog.values.any((text) => text.contains(extra)),
              isTrue,
              reason: '$tag answer $n: "$extra" is not in the app',
            );
          }
        }
      });

      test('the tuner presets and modes are the app\'s own names', () {
        final en = _bullets(_en(16)), text = sections[16]!;
        final lines = _bullets(text);
        for (var i = 0; i < en.length; i++) {
          for (final name in en[i].split(RegExp(': |, '))) {
            final labels = _labels(name, catalog, locale);
            expect(labels, isNotEmpty, reason: name);
            expect(
              labels.any(lines[i].contains),
              isTrue,
              reason: '$tag: $name is $labels in "${lines[i]}"',
            );
          }
        }
        for (final name in _modes) {
          expect(
            _labels(name, catalog, locale).any(text.contains),
            isTrue,
            reason: '$tag: $name',
          );
        }
      });
    });
  }
}
