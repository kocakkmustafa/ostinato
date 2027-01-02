// ORD-OSTINATO-040: the piano course opened before a real piano, a real
// keyboard and a real phone were tried (O2-165). So no sentence a person can
// read in it may say how well the app hears, that the microphone judges keys
// which sound together, that playing does something for the health, or that a
// person approved it. English and Turkish, the languages the lessons are
// written in; the other twelve are translations of these sentences.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/ui_copy.dart';
import 'package:ostinato/app/midi/midi_keyboard_copy.dart';
import 'package:ostinato/app/piano/piano_copy.dart';

typedef _Text = ({String where, String en, String tr});

List<_Text> _texts(Object? node, String where) => switch (node) {
  {'en': final String en, 'tr': final String tr} => [
    (where: where, en: en, tr: tr),
  ],
  final Map<Object?, Object?> m => [
    for (final e in m.entries) ..._texts(e.value, '$where ${e.key}'),
  ],
  final List<Object?> l => [for (final e in l) ..._texts(e, where)],
  _ => const [],
};

final _never = <String, (RegExp, RegExp)>{
  'how well the app hears': (
    RegExp(
      r'\b(microphone|app|phone) (measures|hears|recogni[sz]es|catches|detects) '
      r'(every|each|all)\b|\b\d+ ?% (accura|of the notes (are )?(heard|recogni))|'
      r'\b(exactly|perfectly|reliably|accurately) (hears|measures|recogni)',
      caseSensitive: false,
    ),
    RegExp(
      r'(mikrofon|uygulama|telefon) (her|bütün|tüm) (nota|tuş)\S* '
      r'(ölç|duy|tanı|yakala)|(kusursuz|hatasız|kesin olarak) (duy|ölç|tanı)',
      caseSensitive: false,
    ),
  ),
  'an effect on health': (
    RegExp(
      r'\b(heals?|cures?|prevents? (injur|pain|tendon)|protects? your|'
      r'therap\w+|healthy|healthier|good for your)\b',
      caseSensitive: false,
    ),
    RegExp(r'\b([İi]yileştirir|[Tt]edavi|[Tt]erapi|[Ss]ağlıklı|[Ss]ağlığ)'),
  ),
  'approved by a person': (
    RegExp(
      r'\b(checked|approved|reviewed|recommended|tested|certified) by\b|'
      r'\bscientifically\b|\bclinically\b',
      caseSensitive: false,
    ),
    RegExp(r'(onayladı|onaylı|önerdi|bilimsel olarak)', caseSensitive: false),
  ),
};

/// The sentences in which the microphone judges; every other sentence that
/// names it says where it cannot, or what to do for it.
const _microphoneJudges = {'The microphone checks the notes.'};

void main() {
  final texts = [
    for (final f in Directory('content/v1/pno').listSync().whereType<File>())
      ..._texts(
        jsonDecode(f.readAsStringSync()),
        f.uri.pathSegments.last,
      ).where((t) => !t.where.contains('referenceAudio')),
    for (final UiCopy c in [...PianoCopy.all, ...MidiKeyboardCopy.all])
      (where: 'page', en: c.$1, tr: c.$2),
  ];

  test('no sentence claims what was not measured', () {
    expect(texts.length, greaterThan(2000));
    for (final MapEntry(key: kind, value: (en, tr)) in _never.entries) {
      for (final t in texts) {
        expect(en.hasMatch(t.en), isFalse, reason: '$kind: ${t.where} ${t.en}');
        expect(tr.hasMatch(t.tr), isFalse, reason: '$kind: ${t.where} ${t.tr}');
      }
    }
  });

  test('the microphone judges only where one key sounds at a time', () {
    final judges = RegExp(
      r'\bmicrophone (judges|checks|measures|scores|marks|compares)\b',
      caseSensitive: false,
    );
    final said = {
      for (final t in texts.where((t) => t.where != 'page'))
        for (final s in t.en.split(RegExp(r'(?<=[.!?])\s+')))
          if (judges.hasMatch(s)) s,
    };
    expect(said, _microphoneJudges);
  });

  test('bites', () {
    final heard = _never['how well the app hears']!;
    expect(heard.$1.hasMatch('The microphone measures every note.'), isTrue);
    expect(heard.$2.hasMatch('Mikrofon her notayı ölçer.'), isTrue);
    final health = _never['an effect on health']!;
    expect(health.$1.hasMatch('Playing prevents pain in the hand.'), isTrue);
    expect(health.$2.hasMatch('Sağlıklı bir el için çal.'), isTrue);
    expect(health.$2.hasMatch('Bu, sağlıklı bir el içindir.'), isTrue);
  });
}
