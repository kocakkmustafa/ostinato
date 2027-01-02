// flutter test tools/course_measure/course_measure_test.dart
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';

import '../../tool/audio_fixture_io.dart';
import 'measure.dart';
import 'recordings.dart';
import 'sounds.dart';
import 'trials.dart';

void main() {
  group('licence record', () {
    final sets =
        (jsonDecode(
                  File('tools/course_measure/datasets.json').readAsStringSync(),
                )
                as Map)['sets']
            as List;

    test('every set has a licence, a link and a date read', () {
      for (final s in sets.cast<Map>()) {
        for (final key in const ['name', 'url', 'licence', 'dateRead']) {
          expect(s[key], isNotEmpty, reason: '${s['id']}: $key');
        }
      }
    });

    test('nothing non-commercial is measured', () {
      final used = sets.cast<Map>().where((s) => s['use'] == 'measured');
      expect(used, isNotEmpty);
      for (final s in used) {
        expect(s['commercialUse'], isTrue, reason: '${s['id']}');
        expect(
          s['licence'],
          isNot(matches(RegExp(r'\bNC\b|-NC'))),
          reason: '${s['id']}',
        );
      }
    });
  });

  test('note names are read as MIDI numbers', () {
    expect(midiOfName('C4'), 60);
    expect(midiOfName('A#4'), 70);
    expect(midiOfName('Bb1'), 34);
    expect(midiOfName('mf'), isNull);
    expect(midiOfFile('x/Fl-ord-C#5-pp-N-N.wav'), 73);
    expect(midiOfFile('x/Cb-ord-E1-ff-4c-N.wav'), 28);
  });

  test('a beginning is counted once and only when near', () {
    final m = matchOnsets([0, 44100], [200, 300, 90000]);
    expect((m.hit, m.truth, m.found), (1, 2, 3));
    expect(m.errorsMs.single, closeTo(4.5, .1));
  });

  test('a line keeps every note within 60 ms of its beat', () {
    final l = lineOf([for (var i = 0; i < 8; i++) List.filled(1000, .1)]);
    expect(l.beats.length, 8);
    for (var i = 0; i < 8; i++) {
      expect(
        (l.attacks[i] - l.beats[i]).abs(),
        lessThanOrEqualTo(sampleRate * .061),
      );
    }
  });

  test('a recorded note starts where its sound starts', () {
    final silence = List<double>.filled(sampleRate ~/ 10, 0);
    final tone = [
      for (var i = 0; i < 4410; i++)
        .4 * math.sin(2 * math.pi * 440 * i / 44100),
    ];
    expect(startOf([...silence, ...tone]), closeTo(4410, 221));
  });

  test('a recording is loaded, cut and filtered by range', () {
    final dir = Directory.systemTemp.createTempSync('course_measure');
    addTearDown(() => dir.deleteSync(recursive: true));
    for (final name in ['Fl-ord-A4-mf-N-N.wav', 'Fl-ord-C2-mf-N-N.wav']) {
      PcmWav.writeMonoFile(
        '${dir.path}/$name',
        sampleRate: sampleRate,
        samples: madeUpNote(Instrument.flute, 69, 1.5),
      );
    }
    final set = load(dir, 60, 96);
    expect(set.single.midi, 69);
    expect(set.single.note.length, lessThanOrEqualTo(sampleRate));
  });

  group('against the engine', () {
    test('a plucked note is accepted and a semitone off is not', () {
      final clip = madeUpClip(Instrument.ukulele, 69, Condition.clean);
      for (final which in Judge.values) {
        final score = NoteScore()..add(clip, which, Instrument.ukulele);
        expect((score.correct, score.wrongAccepted), (1, 0), reason: '$which');
      }
    });

    test('the low E of a bass needs the opened range', () {
      final clip = madeUpClip(Instrument.bass, 28, Condition.clean);
      final app = NoteScore()..add(clip, Judge.app, Instrument.bass);
      final opened = NoteScore()..add(clip, Judge.opened, Instrument.bass);
      expect(app.correct, 0);
      expect(opened.correct, 1);
    });
  });

  test('the tables carry one row per judge and line', () {
    final block = {
      'notes': {
        for (final j in Judge.values)
          j.name:
              (NoteScore()
                    ..notes = 2
                    ..correct = 1)
                  .toJson(),
      },
      'timing': TimingScore().toJson(),
    };
    final text = tables([
      {
        'instrument': 'x',
        'source': 'y',
        for (final c in Condition.values) c.name: block,
      },
    ]);
    expect('| x | y |'.allMatches(text).length, 6);
    expect(text, contains('50 % (1/2)'));
  });
}
