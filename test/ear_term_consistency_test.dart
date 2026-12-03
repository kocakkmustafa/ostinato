// OST-172: "Ear training" is ONE term per language. Nine catalogs named it two
// ways: the card, course and opening texts (A) against the clapping and
// microphone texts (B). A is the term of the card label, so B must use A (in
// de, fr, it, pl, pt-BR, id, ja and zh-Hans it is also the store listing's
// word; the hi listing uses another word, kept as a separate candidate).
// Only values change; message ids stay (they hash the EN and TR sources,
// which are untouched).
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Card label of "Ear training" (the term every other text must agree with).
const String _cardLabelId = '945c2a3390f288de';

/// The three clapping / microphone-permission texts that carried term B.
const List<String> _clapIds = <String>[
  'ea7be99761679d70',
  'c0912afcdc439d4c',
  'c2c8b0d7035c83ac',
];

/// language → (second rendering that must not appear, the chosen term).
final Map<String, (RegExp forbidden, RegExp chosen)>
_terms = <String, (RegExp, RegExp)>{
  'de': (RegExp('gehörtraining'), RegExp('gehörbildung')),
  'fr': (RegExp('entraînement auditif'), RegExp('formation de l’oreille')),
  'it': (
    RegExp('allenamento dell’orecchio'),
    RegExp('educazione dell’orecchio'),
  ),
  'pl': (RegExp(r'trening\w* słuchu'), RegExp(r'kształcen\w+ słuchu')),
  'pt-BR': (RegExp('treino auditivo'), RegExp('percepção musical')),
  'id': (RegExp('latihan telinga'), RegExp('latihan pendengaran')),
  'ja': (RegExp('聴音トレーニング'), RegExp('耳のトレーニング')),
  // OST-254: 练耳 is the music-school name (and the store listing's word);
  // 听力训练 reads as a language-exam listening drill. A lone "听力" (the
  // lesson section "听力：…") is a different use and stays allowed.
  'zh-Hans': (RegExp('听音训练|听力训练'), RegExp('练耳')),
  // OST-255 (Orchestration H-40, direction X): the app's word is
  // "प्रशिक्षण"; the store listing's older "कान की ट्रेनिंग" is a second name.
  'hi': (
    RegExp('कान प्रशिक्षण|कान की ट्रेनिंग'),
    RegExp('कान (का|के) प्रशिक्षण'),
  ),
};

/// Apostrophes are compared in their typographic form.
String _norm(String text) => text.toLowerCase().replaceAll("'", '’');

Map<String, dynamic> _catalog(String tag) =>
    (jsonDecode(File('assets/l10n/$tag.json').readAsStringSync())
            as Map<String, dynamic>)['messages']
        as Map<String, dynamic>;

void main() {
  for (final entry in _terms.entries) {
    final tag = entry.key;
    final (forbidden, chosen) = entry.value;

    group(tag, () {
      test('no text names Ear training the second way', () {
        final bad = <String>[
          for (final e in _catalog(tag).entries)
            if (e.value is String &&
                forbidden.hasMatch(_norm(e.value as String)))
              e.key,
        ];
        expect(bad, isEmpty, reason: '$tag: ${forbidden.pattern} in $bad');
      });

      test('the card label carries the chosen term', () {
        final label = _catalog(tag)[_cardLabelId] as String;
        expect(chosen.hasMatch(_norm(label)), isTrue, reason: '$tag: $label');
      });

      test('the clapping and microphone texts use the chosen term', () {
        for (final id in _clapIds) {
          final text = _catalog(tag)[id] as String;
          expect(
            chosen.hasMatch(_norm(text)),
            isTrue,
            reason: '$tag/$id: $text',
          );
        }
      });

      test('the store listing does not use the second rendering', () {
        final file = File('docs/store/listing.$tag.json');
        if (!file.existsSync()) return;
        expect(forbidden.hasMatch(_norm(file.readAsStringSync())), isFalse);
      });
    });
  }
}
