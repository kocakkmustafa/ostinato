import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:motion_content/motion_content.dart';
import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/guitar_journey.dart' show GuitarText;

/// YENİ-24: a v1 lesson is read through the Core lesson envelope
/// (`MotionLessonEnvelope` + `extensions.music`, K-75/K-78). The envelope
/// path must give the same lesson as the flat reader for every source file.
void main() {
  final files =
      Directory('content/v1')
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.json'))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));

  test('content/v1 has lesson files', () {
    expect(files, isNotEmpty);
  });

  group('envelope path equals the flat reader', () {
    for (final file in files) {
      test(file.path, () {
        final bytes = file.readAsBytesSync();
        final flat = V1Lesson.fromJson(jsonDecode(utf8.decode(bytes)));
        final viaEnvelope = V1Lesson.decode(bytes);
        expect(_dump(viaEnvelope), _dump(flat));
      });
    }
  });

  group('fromEnvelope', () {
    late Map<String, Object?> source;
    setUp(() {
      source =
          jsonDecode(
                File('content/v1/gtr/gtr-s1-m02-02.json').readAsStringSync(),
              )
              as Map<String, Object?>;
    });

    MotionLessonEnvelope split(Map<String, Object?> flat) =>
        MusicLessonExtension.splitFlat(_bytes(flat));

    test('reads course and level from the music extension', () {
      final lesson = V1Lesson.fromEnvelope(split(source));
      expect(lesson.id, 'gtr-s1-m02-02');
      expect(lesson.course, 'gtr');
      expect(lesson.level, 1);
    });

    test('rejects an envelope without the music extension', () {
      final json = split(source).toJson()..remove('extensions');
      expect(
        () => V1Lesson.fromEnvelope(MotionLessonEnvelope.fromJson(json)),
        throwsFormatException,
      );
    });

    test('rejects an extension other than music', () {
      final json = split(source).toJson();
      json['extensions'] = {
        ...(json['extensions']! as Map<String, Object?>),
        'dance': <String, Object?>{'step': 1},
      };
      expect(
        () => V1Lesson.fromEnvelope(MotionLessonEnvelope.fromJson(json)),
        throwsFormatException,
      );
    });

    test('rejects a music course that does not match the id', () {
      final json = split(source).toJson();
      final music = Map<String, Object?>.of(
        (json['extensions']! as Map<String, Object?>)['music']!
            as Map<String, Object?>,
      )..['course'] = 'voc';
      json['extensions'] = {'music': music};
      expect(
        () => V1Lesson.fromEnvelope(MotionLessonEnvelope.fromJson(json)),
        throwsFormatException,
      );
    });

    test('rejects a music level that does not match the id', () {
      final json = split(source).toJson();
      final music = Map<String, Object?>.of(
        (json['extensions']! as Map<String, Object?>)['music']!
            as Map<String, Object?>,
      )..['level'] = 2;
      json['extensions'] = {'music': music};
      expect(
        () => V1Lesson.fromEnvelope(MotionLessonEnvelope.fromJson(json)),
        throwsFormatException,
      );
    });

    test('keeps the v1 rules (unknown safety code)', () {
      expect(
        () => V1Lesson.decode(
          _bytes({
            ...source,
            'safety': ['Ç', 'X9'],
          }),
        ),
        throwsFormatException,
      );
    });
  });

  test('decode rejects a duplicate JSON key (strict Core decoder)', () {
    final text = File('content/v1/gtr/gtr-s1-m02-02.json').readAsStringSync();
    final duplicated = text.replaceFirst('{', '{"minutes": 5,');
    expect(
      () => V1Lesson.decode(Uint8List.fromList(utf8.encode(duplicated))),
      throwsA(
        isA<ContentException>().having(
          (e) => e.error.code,
          'code',
          ContentErrorCode.duplicateJsonKey,
        ),
      ),
    );
  });
}

Uint8List _bytes(Object? json) =>
    Uint8List.fromList(utf8.encode(jsonEncode(json)));

Object? _text(GuitarText? t) =>
    t == null ? null : [t.en, t.tr, t.values.toString()];

Object? _drill(V1Drill? d) =>
    d == null ? null : [d.type, d.count, jsonEncode(d.params)];

Object? _tempo(V1Tempo? t) => t == null ? null : [t.open, t.target];

Object? _clap(V1ClapLines? c) => c == null
    ? null
    : [c.values, c.bars, c.lines, _tempo(c.tempo), c.ties, c.derivedFrom];

Object? _practice(V1Practice p) => [
  p.measurement,
  p.engineSteps,
  _text(p.task),
  p.sequence,
  _tempo(p.tempo),
  [p.pass.levelDefault, _text(p.pass.text), p.pass.minCorrect],
  _drill(p.drill),
  p.alternative == null
      ? null
      : [_drill(p.alternative!.drill), p.alternative!.source],
  _clap(p.clap),
  [
    for (final s in p.sections)
      [
        _text(s.title),
        s.kind.name,
        s.required,
        s.source,
        _drill(s.drill),
        _clap(s.clap),
        s.sequence,
        _tempo(s.tempo),
        [for (final i in s.items) _text(i)],
      ],
  ],
];

/// Every field of a lesson, so two readers can be compared deeply.
Object? _dump(V1Lesson l) => [
  l.id,
  l.course,
  l.level,
  _text(l.title),
  _text(l.goal),
  [for (final t in l.explanation) _text(t)],
  [l.referenceAudio.kinds, _text(l.referenceAudio.brief)],
  _practice(l.practice),
  l.fallback.name,
  l.safety,
  l.prerequisites,
  [for (final t in l.selfCheck) _text(t)],
  [
    for (final e in l.commonErrors) [_text(e.error), _text(e.fix)],
  ],
  _text(l.adaptation),
  l.repertoire,
  l.legacy,
  l.minutes,
  l.expertPending,
];
