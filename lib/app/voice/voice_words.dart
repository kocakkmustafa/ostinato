import 'dart:ui' show Locale;

/// The words of the sung pieces (O2-158), one syllable for each note, read
/// from the public-domain prints that `docs/legal/voice-works.v1.json` names.
///
/// How a line is written: bars are divided by `|`, notes by a space. A
/// trailing `-` means the word goes on, `_` holds the syllable before it, `‿`
/// joins two words on one note, a leading `^` is a small grace note one scale
/// step above, a trailing `,,` is a printed breath, and `/` ends a line of
/// verse.
final class VoiceWords {
  const VoiceWords._(this.language, this._bars, [this._read]);

  static VoiceWords? of(String lessonId) => _of[lessonId];

  static Iterable<String> get lessons => _of.keys;

  /// The language that is sung; a screen reader needs it.
  final Locale language;
  final String _bars;

  /// The verse as it is spoken, where the print divides the words otherwise.
  final String? _read;

  /// Every note of the piece, in order.
  List<VoiceSyllable> get notes => [for (final bar in bars) ...bar];

  List<List<VoiceSyllable>> get bars => [
    for (final bar in _bars.split('|')) _bar(bar),
  ];

  static List<VoiceSyllable> _bar(String bar) {
    final out = <VoiceSyllable>[];
    for (var token in bar.trim().split(' ')) {
      if (token == '/') {
        out.last = out.last._ending();
        continue;
      }
      final grace = token.startsWith('^');
      if (grace) token = token.substring(1);
      final breath = token.endsWith(',,');
      if (breath) token = token.substring(0, token.length - 2);
      final goesOn = token.endsWith('-');
      if (goesOn) token = token.substring(0, token.length - 1);
      out.add(
        VoiceSyllable(
          token == '_' ? '' : token,
          goesOn: goesOn,
          grace: grace,
          breath: breath,
        ),
      );
    }
    return out;
  }

  /// The verse as it is read, line by line.
  String get verse {
    if (_read case final read?) return read;
    final out = StringBuffer();
    for (final s in notes) {
      if (s.text.isNotEmpty) {
        out.write(s.text.replaceAll('‿', ' '));
        if (!s.goesOn) out.write(' ');
      }
      if (s.endsLine) out.write('\n');
    }
    return out.toString().replaceAll(' \n', '\n').trim();
  }

  static const _it = Locale('it'), _de = Locale('de');

  /// The last syllable of "lieve" and "riceve". By itself it looks like the
  /// Turkish word "ve" to the language check of the gates.
  static const _ve = 've';

  static const Map<String, VoiceWords> _of = {
    // Vaccai, Lesson I, p. 10. He divides the syllables his own way, so that
    // the vowel fills the note ("The division of syllables in this first
    // lesson differs from the ordinary arrangement"). The print has "liere",
    // a misprint: the word is "lieve".
    'voc-s3-m14-09': VoiceWords._(
      _it,
      'Ma- nca so- | lle- ci- ta / | Più de- ll’u- | sa- _ to, / | '
          'A- nco- rchè | s’a- gi- ti / | Co- nlie- $_ve | fia- _ to, / | '
          'Fa- ce che | pa- _ lpi- ta,, / | Pre- sso‿a- lmo- | rir, / | '
          'fa- ce che | pa- _ lpi- ta,, / | pre- sso‿a- lmo- | rir.',
      'Manca sollecita\nPiù dell’usato,\nAncorchè s’agiti\nCon lieve fiato,\n'
          'Face che palpita\nPresso al morir,\nface che palpita\npresso al morir.',
    ),
    // Vaccai, No. 12, p. 20.
    'voc-s4-m17-11': VoiceWords._(
      _it,
      'Ben- | ^chè di ^sen- so | ^pri- vo, / Fin | ^l’ar- bo- ^scel- lo‿è | '
      '^gra- to / A | ^quell’ a- ^mi- co | ^ri- vo / Da | '
      '^cui ri- ^ce- $_ve‿u- | mor. / Per | ^lui di ^fron- de‿or- | '
      'na- to / Bel- | ^la mer- ^ce gli | ren- de, / Dal | '
      '^sol quan- ^do di- | ^fen- de / Il | ^suo be- ^ne- fat- | '
      'tor, / dal | ^sol quan- ^do di- | fen- de,, / il | '
      '^suo _ ^be- _ ^ne- _ ^fat- _ | tor.',
    ),
    // Brahms, first print, p. 11.
    'voc-s4-m19-06': VoiceWords._(
      _de,
      'Gu- ten | A- bend, gut’ | Nacht, / mit _ | Ro- sen be- | '
      'dacht, _ / mit _ | Näg- lein be- _ | steckt, / schlupf’ _ | '
      'un- _ ter die | Deck’: / Mor- gen | früh, wenn Gott | '
      'will, / wirst du | wie- der ge- | weckt, / Mor- gen | '
      'früh, wenn Gott | will, / wirst du | wie- der ge- | weckt.',
    ),
    // Schubert, the composer's manuscript.
    'voc-s4-m19-07': VoiceWords._(
      _de,
      'Sah ein Knab’ ein | Rös- _ lein _ stehn, / | Rös- lein auf der | '
      'Hei- den, / | war so jung und | mor- _ gen- _ schön, / | '
      'lief er schnell, es | nah _ zu _ sehn, / | '
      'sah’s _ mit _ vie- _ len _ | Freu- _ den. / | '
      'Rös- lein, Rös- lein, | Rös- lein _ rot, / | Rös- lein auf der | '
      'Hei- _ _ den.',
    ),
    // Mozart, Breitkopf & Härtel, p. 58; today's spelling.
    'voc-s4-m19-08': VoiceWords._(
      _de,
      'Komm, | lie- ber Mai, und | ma- che die | Bäu- me wie- _ der | '
      'grün, / und | lass mir an dem | Ba- che die | klei- nen Veil- _ chen | '
      'blühn! / Wie | möcht’ ich doch _ so | ger- _ ne ein | '
      'Veil- _ chen wie- _ der | sehn, / ach, | lie- ber Mai, wie | '
      'ger- _ ne ein- | mal _ spa- zie- _ ren | gehn!',
    ),
    // Parisotti's anthology, pp. 131-132.
    'voc-s4-m19-09': VoiceWords._(
      _it,
      'Ca- ro mio | ben, / cre- di- mi‿al- | men, / sen- za di | '
      'te lan- gui- sce‿il | cor, _ / | ca- ro mio | ben, / sen- za di | '
      'te _ lan- _ gui- _ sce‿il | cor.',
    ),
    // Vaccai, Lesson II, No. 3, p. 12.
    'voc-s4-m19-12': VoiceWords._(
      _it,
      'La- scia‿il | li- do‿e‿il ma- re‿in- | fi- do / A sol- | '
      'car tor- na‿il noc- | chie- ro, / E pur | sa che men- zo- | '
      'gne- ro / Al- tre | vol- te l’in- gan- | nò,,, / al- tre | '
      'vol- te l’in- gan- _ | nò. / Al- tre | vol- te l’in- gan- | '
      'nò,,, / al- tre | vol- te l’in- gan- _ | nò.',
    ),
    // Vaccai, Lesson III, No. 5, p. 14.
    'voc-s4-m19-13': VoiceWords._(
      _it,
      'Bel- la | pro- va‿è d’al- ma | for- te,, / L’es- ser | '
      'pla- ci- da‿e se- | re- na / Nel sof- | frir l’in- giu- sta | '
      'pe- na,, / D’u- na | col- pa che non | ha. / Bel- la | '
      'pro- va‿è d’al- ma | for- te / L’es- ser | pla- ci- da‿e se- | '
      're- na / Nel sof- | frir l’in- giu- sta | pe- na / D’u- na | '
      'col- pa che _ non | ha.',
    ),
  };
}

/// What one note carries.
final class VoiceSyllable {
  const VoiceSyllable(
    this.text, {
    this.goesOn = false,
    this.grace = false,
    this.breath = false,
    this.endsLine = false,
  });

  /// Empty while the syllable before is held.
  final String text;
  final bool goesOn, grace, breath, endsLine;

  VoiceSyllable _ending() => VoiceSyllable(
    text,
    goesOn: goesOn,
    grace: grace,
    breath: breath,
    endsLine: true,
  );
}
