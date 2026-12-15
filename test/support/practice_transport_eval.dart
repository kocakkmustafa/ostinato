// OST-068 R6 dilim 3b: `PracticeTransport` (durumlu) Dart değerlendiricisi.
// `rust/parity/fixtures/practice_transport.v1.json` vakaları: başlangıç girdisi
// + adım dizisi → her adımın çıktısı. Rust portu aynı dizide aynı çıktıyı
// vermelidir. Çıktı JSON'a yazılabilir düz veridir.
import 'package:ostinato/app/practice/loop/practice_score.dart';
import 'package:ostinato/app/practice/loop/practice_transport.dart';

typedef Json = Map<String, dynamic>;

double _d(Object? v) => (v! as num).toDouble();

/// Bir vakanın beklenen çıktısını Dart uygulamasından üretir.
Json evaluateTransport(Json input) {
  final score = PracticeScore.parse(input['sequence'] as String);
  final loopIn = input['loop'] as Json?;
  final PracticeTransport t;
  try {
    t = PracticeTransport(
      score: score,
      countInBeats: input['count_in'] as int,
      loop: loopIn == null
          ? null
          : (start: _d(loopIn['start']), end: _d(loopIn['end'])),
      waitMode: (input['wait_mode'] as bool?) ?? false,
      resumeAtBeat: input['resume_at'] == null ? null : _d(input['resume_at']),
      startPass: (input['start_pass'] as int?) ?? 0,
    );
  } on ArgumentError {
    return {'ok': false};
  }
  Json state() => {
    'pass': t.pass,
    'finished': t.finished,
    'held_event': t.heldEvent,
    'held_since': t.heldSinceMetronomeBeat,
    'held_pass': t.heldPass,
  };
  final out = <Json>[];
  for (final s in input['steps'] as List) {
    final step = s as Json;
    switch (step['op']) {
      case 'advance':
        final r = t.advance(_d(step['m']));
        out.add({
          'op': 'advance',
          'display_beat': r.displayBeat,
          'finished': r.finished,
          'reached': [
            for (final e in r.reached)
              {
                'index': e.event.index,
                'pass': e.pass,
                'metronome_beat': e.metronomeBeat,
              },
          ],
          'state': state(),
        });
      case 'release':
        t.releaseHeld(_d(step['m']));
        out.add({'op': 'release', 'state': state()});
      case 'metronome_beat_for':
        out.add({
          'op': 'metronome_beat_for',
          'value': t.metronomeBeatFor(_d(step['beat'])),
        });
      default:
        throw ArgumentError('unknown op ${step['op']}');
    }
  }
  return {'ok': true, 'steps': out};
}
