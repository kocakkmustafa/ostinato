import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_message_ids.dart';
import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/voice/voice_backing.dart';
import 'package:ostinato/app/voice/voice_copy.dart';
import 'package:ostinato/app/voice/voice_drill_copy.dart';
import 'package:ostinato/app/voice/voice_parts.dart';
import 'package:ostinato/app/voice/voice_task.dart';

import 'support/l10n_union.dart';

/// O2-156 — no false claim about health or about what the app measures, in all
/// 14 languages of the voice course. The claims that stay are listed with their
/// source in `docs/v1-curriculum/VOICE-CLAIMS.md`.
typedef _Text = ({String where, String en, String tr});

const _tags = [
  'de',
  'es-419',
  'fr',
  'it',
  'pt-BR',
  'pl',
  'id',
  'hi',
  'ar',
  'ja',
  'ko',
  'zh-Hans',
];

/// What a person can read on the lesson page and on the voice screen.
List<_Text> _lesson(File file) {
  final d = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
  _Text text(String field, Object? v) {
    final m = v! as Map<String, dynamic>;
    return (
      where: '${d['id']} $field',
      en: m['en'] as String,
      tr: m['tr'] as String,
    );
  }

  // Shown instead of the task and the goal while the camera is not offered.
  final without =
      (d['practice'] as Map)['withoutCamera'] as Map<String, dynamic>?;
  return [
    text('title', d['title']),
    text('goal', d['goal']),
    for (final e in d['explanation'] as List) text('explanation', e),
    text('task', (d['practice'] as Map)['task']),
    if (without != null) ...[
      if (without['goal'] != null) text('withoutCamera.goal', without['goal']),
      text('withoutCamera.task', without['task']),
    ],
    for (final e in d['selfCheck'] as List? ?? const []) text('selfCheck', e),
  ];
}

/// Sentences that speak of health, breath, a measured value or the app.
final _claim = RegExp(
  r'\b(the app|microphone|screen|cents?|pitch line|measure[sd]?|camera|'
  r'headphones?|accompaniment|drone|pain|burning|dizz\w*|breathless\w*|'
  r'hoarse\w*|tired|ill|doctor|throat|whisper\w*|scratchy|\d+ minutes|'
  r'two weeks|hold your breath|warm up|warm-up|fatigue|strain\w*|(?<!the )water|'
  r'voice change)\b',
  caseSensitive: false,
);
final _cut = RegExp('(?<=[.!?])\\s+(?=[A-Z“"\'0-9‘])');

/// Kinds that no English sentence of the course may hold.
final Map<String, RegExp> _never = {
  for (final (kind, pattern) in const [
    ('vibrato', r'vibrato'),
    ('decibels', r'\bdB\b|decibel'),
    ('a spread in cents', r'\bIQR\b|-cent spread|spread (of|within)'),
    ('a pitch meter', r'(pitch|volume|loudness) meter|noise floor'),
    (
      'loudness as measured',
      r'(app|microphone|screen) (hears|checks|measures|shows|compares) '
          r'(how loud|(the |your )?(loudness|volume))',
    ),
    (
      'headphones for measuring',
      r'(wear|use|with|without) headphones[^.]*(app|microphone) '
          r'(hears|can|cannot)',
    ),
    (
      'a wider range as a promise',
      r'(range|voice) (will |slowly |gradually )?(grows?\b(?! louder)|gets? (wider|higher|'
          r'stronger|bigger)|widens|expands)|(widens?|extends?|expands?) '
          r'your (range|voice)',
    ),
    (
      'an effect on health',
      r'\b(heals?|(?<!not a )cures?|prevents?|protects?|strengthens?|healthy|healthier|'
          r'rests your voice|prepares your voice|good for your voice|'
          r'vocal cords?|vocal folds?|lung capacity)\b',
    ),
    (
      'a warning sign as normal',
      r'(pain|burning|hoarse\w*|tight\w*|scratch\w*|dizz\w*|tired\w*)[^.]*'
          r'\b(is|are) (normal|fine|expected|part of)',
    ),
    (
      'checked by a person',
      r'(checked|approved|reviewed|recommended|tested|certified) by|'
          r'clinical|scientifically|proven',
    ),
  ])
    kind: RegExp(pattern, caseSensitive: false),
};

/// A sentence that says the app compares what is sung (ORD-OSTINATO-036). The
/// app measures only some notes (`voiceProven`) and no start of a note, so each
/// of them has to say so.
final _compared = {
  'en': RegExp(
    r'\b(app|microphone|screen|it)\b[^.;]*'
    r'\b(checks|compares|measures|scores|marks|assesses|grades)\b[^.;]*'
    r'\b(notes?|pitch|timing|time|rhythm|steps?|melody|tones?|cents|singing)\b',
    caseSensitive: false,
  ),
  'tr': RegExp(
    r'(uygulama|mikrofon|ekran)[^.;]*(nota|perde|zamanlama|ritim|ezgi|ses|sent)'
    r'[^.;]*(denetler|karşılaştırır|ölçer|puanlar|değerlendirir)',
    caseSensitive: false,
  ),
};
final _onlySome = {
  'en': RegExp(
    'can measure|can be measured|only some|not all of them',
    caseSensitive: false,
  ),
  'tr': RegExp('ölçebil|yalnızca bir kısm|hepsini değil', caseSensitive: false),
};

List<String> _claimsAll(String tag, String text) => [
  for (final s in text.split(RegExp(r'(?<=[.!?])\s+')))
    if (_compared[tag]!.hasMatch(s) && !_onlySome[tag]!.hasMatch(s)) s,
];

/// The same things by their word in each language: a translation may name one
/// only where the English sentence does.
const Map<String, (String, Map<String, String>)> _words = {
  'headphones': (
    'headphone|earphone',
    {
      'tr': 'kulaklık|kulak içi',
      'de': 'kopfhörer|ohrhörer|headset|in-ears',
      'es-419': r'audífono|auricular|\bcascos',
      'fr': 'casque|écouteur|oreillette',
      'it': 'cuffi|auricolar',
      'pt-BR': r'\bfones?\b|auscultador|headset',
      'pl': 'słuchaw',
      'id': 'headphone|earphone|earbud|penyuara',
      'hi': 'हेडफ|हैडफ|ईयरफ',
      'ar': 'سماعات|سماعة',
      'ja': 'ヘッドホン|ヘッドフォン|イヤホン|ヘッドセット',
      'ko': '헤드폰|이어폰|헤드셋',
      'zh-Hans': '耳机|耳麦|耳塞',
    },
  ),
  'accompaniment': (
    'accompan|backing',
    {
      'tr': r'\beşli[kğ](?!inde)',
      'de': '(?<!ohne )begleit',
      'es-419': '(?<!sin )acompañam',
      'fr': '(?<!sans )accompagnement',
      'it': '(?<!senza )accompagnament',
      'pt-BR': '(?<!sem )acompanhament',
      'pl': '(?<!bez )akompani',
      'id': '(?<!tanpa )iringan',
      'hi': 'संगत(?!ि)',
      'ar': 'المصاحب|مصاحبة',
      'ja': '伴奏',
      'ko': '반주',
      'zh-Hans': '伴奏',
    },
  ),
  'vibrato': (
    'vibrato',
    {
      'tr': 'vibrato',
      'de': 'vibrato',
      'es-419': 'vibrato',
      'fr': 'vibrato',
      'it': r'\b(il|un|del|di) vibrato',
      'pt-BR': 'vibrato',
      'pl': 'wibrat|vibrat',
      'id': 'vibrato',
      'hi': 'वाइब्रे|वाइब्रै|विब्रा',
      'ar': 'فيبرات|فبرات',
      'ja': 'ビブラート|ヴィブラート',
      'ko': '비브라토',
      'zh-Hans': '(?<!唇|嘴唇)颤音|揉弦',
    },
  ),
  'decibels': (
    r'\bdB\b|decibel',
    {
      'tr': r'\bdB\b|desibel',
      'de': r'\bdB\b|dezibel',
      'es-419': r'\bdB\b|decibel',
      'fr': r'\bdB\b|décibel',
      'it': r'\bdB\b|decibel',
      'pt-BR': r'\bdB\b|decibe',
      'pl': r'\bdB\b|decybel',
      'id': r'\bdB\b|desibel',
      'hi': 'dB|डेसिबल|डेसीबल',
      'ar': 'dB|ديسيبل',
      'ja': 'dB|デシベル',
      'ko': 'dB|데시벨',
      'zh-Hans': 'dB|分贝',
    },
  ),
  'an effect on health': (
    r'\b(heals?|cures?|prevents?|protects?|strengthens?|health\w*|'
        r'treat(s|ed|ing|ment)?|medical|remedy)\b',
    {
      'tr': r'iyileştir|tedavi|sağlık|sesi(ni)? (koru|güçlendir)',
      'de': r'\bheil(t|en|ung)|gesund|schütz|vorbeug|\bstärk(t|en)\b',
      'es-419': r'\bcura|sanar|salud|proteg|previen|fortalec',
      'fr':
          r'guéri|santé|protèg|protég|prévien|renforce[rz]? (ta|la|votre) voix',
      'it': r'guari|\bcura\b|salute|protegg|previen|rafforz',
      'pt-BR': r'\bcura|saúde|proteg|previn|previne|fortalec',
      'pl': r'leczy|zdrow|chroni|zapobieg|wzmacni',
      'id': r'menyembuh|kesehatan|melindungi|mencegah|memperkuat',
      'hi': 'स्वास्थ्य|इलाज|मज़बूत करत|रक्षा',
      'ar': 'يشفي|يعالج|صحة|يحمي|يقوي|يقوّي',
      'ja': '治る|治す|治療|健康|予防|守ります|(声|喉|のど)を鍛え',
      'ko': '치료|건강|예방|보호|강화',
      'zh-Hans': '治疗|治愈|健康|预防|(保护|增强)(你的)?(声带|嗓|声音|喉)',
    },
  ),
  'checked by a person': (
    'doctor|cure|treatment|remedy|medical|expert|specialist|proven|clinical|scientific|approved|certified',
    {
      'tr': r'doktor|hekim|\buzman|kanıtlan|klinik|bilimsel|onaylı',
      'de': r'arzt\b|ärzt|expert|fachleute|klinisch|wissenschaft|bewiesen',
      'es-419': 'médic|expert|especialista|clínic|científic|comprobad',
      'fr': 'médecin|expert|spécialiste|clinique|scientifi|prouvé',
      'it': 'medico|espert|specialista|clinic|scientific|dimostrat',
      'pt-BR': 'médic|especialista|clínic|científic|comprovad',
      'pl': 'lekarz|ekspert|specjalist|kliniczn|naukow|udowodni',
      'id': r'dokter|\bahli|pakar|klinis|ilmiah|terbukti',
      'hi': 'डॉक्टर|चिकित्स|विशेषज्ञ|वैज्ञानिक|प्रमाणित',
      'ar': 'طبيب|خبير|خبراء|سريري|علمي',
      'ja': '医師|医者|専門家|臨床|科学的|証明',
      'ko': '의사|전문가|임상|과학적|입증',
      'zh-Hans': '医生|专家|临床|科学|证明',
    },
  ),
};

/// The number may only fall. Each of them has its second sound, see below.
const _openAccompaniment = 7;

void main() {
  final lessons = [
    for (final f
        in Directory('content/v1/voc').listSync().whereType<File>().toList()
          ..sort((a, b) => a.path.compareTo(b.path)))
      if (f.path.endsWith('.json')) ..._lesson(f),
  ];
  final sungEar = [
    for (final id in ['ear-s1-m02-04', 'ear-s2-m06-04'])
      ..._lesson(File('content/v1/ear/$id.json')),
  ];
  final screen = <_Text>[
    for (final (en, tr) in VoiceCopy.all) (where: 'VoiceCopy', en: en, tr: tr),
    for (final (en, tr) in VoiceDrillCopy.all)
      (where: 'VoiceDrillCopy', en: en, tr: tr),
  ];
  final all = [...lessons, ...sungEar, ...screen];

  List<String> english(Iterable<_Text> texts) => [
    for (final t in texts)
      for (final MapEntry(key: kind, value: pattern) in _never.entries)
        if (pattern.hasMatch(t.en)) '$kind: ${t.where}: ${t.en}',
  ];

  test('no forbidden kind of claim in English', () {
    expect(lessons.length, greaterThan(2000));
    // The camera lesson has a second goal and task for the closed camera.
    expect(
      lessons.map((t) => t.where),
      containsAll([
        'voc-s1-m01-02 withoutCamera.goal',
        'voc-s1-m01-02 withoutCamera.task',
      ]),
    );
    expect(english(all), isEmpty);
  });

  test('the rules find the sentences that were removed', () {
    for (final old in [
      'Holds a note steady for 4 seconds, within a 25-cent spread, while a '
          'second voice moves around it.',
      'Reading the pitch meter',
      'The microphone hears how loud you sing.',
      'Your range grows with patience.',
      'It prepares your voice for singing.',
      'A tight throat is normal while you learn.',
      'Use headphones so the microphone hears only you and the app can follow.',
      'Vibrato follows by itself.',
      'The peak is at least 3 dB louder.',
    ]) {
      expect(
        english([(where: 'old', en: old, tr: '')]),
        isNotEmpty,
        reason: old,
      );
    }
  });

  test('no sentence says that every note or the timing is measured', () {
    // Read and found true: no comparison of a sung note is meant.
    const other = {
      'The app never scores how high or how low you go, and it does not sort '
          'voices into types.',
    };
    expect({
      for (final t in [...lessons, ...screen])
        for (final s in [..._claimsAll('en', t.en), ..._claimsAll('tr', t.tr)])
          if (!other.contains(s)) '${t.where}: $s',
    }, isEmpty);
  });

  test('that rule finds the sentences that were removed', () {
    for (final (en, tr) in const [
      (
        'The app checks your notes and your timing.',
        'Uygulama notalarını ve zamanlamanı denetler.',
      ),
      (
        'Sing alone; the app checks your pitch.',
        'Tek başına söyle; uygulama perdeni denetler.',
      ),
      (
        'The app compares each note with the melody.',
        'Uygulama her notayı ezgiyle karşılaştırır.',
      ),
    ]) {
      expect(_claimsAll('en', en), isNotEmpty, reason: en);
      expect(_claimsAll('tr', tr), isNotEmpty, reason: tr);
    }
  });

  test('no translation adds one of them', () {
    final found = <String>[];
    for (final tag in ['tr', ..._tags]) {
      final messages = tag == 'tr' ? null : l10nMessages(tag);
      for (final t in all) {
        final own = messages == null
            ? t.tr
            : messages[appMessageIds[(t.en, t.tr)]] as String?;
        if (own == null) {
          found.add('$tag has no text: ${t.where}: ${t.en}');
          continue;
        }
        for (final MapEntry(key: kind, value: (en, words)) in _words.entries) {
          if (RegExp(words[tag]!, caseSensitive: false).hasMatch(own) &&
              !RegExp(en, caseSensitive: false).hasMatch(t.en) &&
              // One Chinese word for vibrato and for the trill of this lesson.
              !(tag == 'zh-Hans' &&
                  kind == 'vibrato' &&
                  t.where.startsWith('voc-s4-m17-10 '))) {
            found.add('$tag $kind: ${t.where}: $own');
          }
        }
      }
    }
    expect(found, isEmpty);
  });

  test('headphones and accompaniment only where they are true', () {
    final headphones = {
      for (final t in all)
        if (t.en.toLowerCase().contains('headphone')) t.en,
    };
    // The microphone lesson, the module with two voices, the screen itself.
    expect(headphones.length, 3, reason: headphones.join('\n'));
    final accompaniment = {
      for (final t in lessons)
        if (t.en.contains('accompaniment')) t.en,
    };
    expect(
      accompaniment.length,
      lessThanOrEqualTo(_openAccompaniment),
      reason: accompaniment.join('\n'),
    );
  });

  test('a second sound or a click is only named where the app plays one', () {
    final second = RegExp(r'\b(drone|accompaniment|other voice)\b');
    // Not the sound: "no click", a hard click at the start of a note.
    final click = RegExp(r'(?<![Nn]o |hard )\bclicks?\b(?! at the start)');
    for (final t in lessons) {
      final id = t.where.split(' ').first;
      final lesson = V1Lesson.fromJson(
        jsonDecode(File('content/v1/voc/$id.json').readAsStringSync()),
      );
      // The parts of a test have their own sounds.
      final parts = VoiceTestPart.of(id);
      if (second.hasMatch(t.en)) {
        expect(
          VoiceBacking.of(id) != null || parts.any((p) => p.key == 'harmony'),
          isTrue,
          reason: '${t.where}: ${t.en}',
        );
      }
      if (click.hasMatch(t.en)) {
        expect(
          parts.isEmpty
              ? VoiceTask.of(lesson)?.hasClick
              : parts.any((p) => p.click && p.kind == VoiceTaskKind.line),
          isTrue,
          reason: '${t.where}: ${t.en}',
        );
      }
    }
  });

  test('every claim that stays has its source written down', () {
    final written = {
      for (final line in File(
        'docs/v1-curriculum/VOICE-CLAIMS.md',
      ).readAsLinesSync())
        if (RegExp(
              r'^\| [HTMO]\d \| (.+) \| s\d-\S+( \+\d+)? \|$',
            ).firstMatch(line)
            case final m?)
          m[1]!.replaceAll(r'\|', '|'),
    };
    final said = {
      for (final t in lessons)
        for (final s in t.en.split(_cut))
          if (_claim.hasMatch(s)) s,
    };
    final rows = File('docs/v1-curriculum/VOICE-CLAIMS.md').readAsLinesSync();
    final kinds = {
      for (final line in rows)
        if (RegExp(
              r'^\| ([HTMO]\d) \| .+ \| .*(\[S\d+\]|own|lib/|same files|'
              r'lesson `|Open)',
            ).firstMatch(line)
            case final m? when !line.contains(RegExp(r'\| s\d-')))
          m[1]!,
    };
    for (final line in rows.where((l) => l.contains(RegExp(r'\| s\d-')))) {
      final kind = line.substring(2, 4);
      expect(kinds, contains(kind), reason: line);
      // "Open" is no way out for anything but the second sound.
      if (kind == 'O1') {
        expect(
          line,
          matches(RegExp('drone|accompaniment|other voice|part|chord')),
        );
      }
    }
    expect(said.difference(written), isEmpty);
    expect(written.difference(said), isEmpty);
  });

  test('the author\'s notes are not shown', () {
    // They still speak of dB, spread and headphones.
    final files = [
      File('lib/app/practice/loop/v1_lesson_reader_screen.dart'),
      ...Directory('lib/app/voice').listSync().whereType<File>(),
    ];
    for (final f in files) {
      expect(
        RegExp(
          r'commonErrors|\.adaptation|pass\.text|referenceAudio\.(?!kinds\b)',
        ).hasMatch(f.readAsStringSync()),
        isFalse,
        reason: f.path,
      );
    }
  });
}
