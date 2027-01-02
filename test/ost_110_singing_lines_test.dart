import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/voice/voice_judge.dart';
import 'package:ostinato/app/voice/voice_key.dart';
import 'package:ostinato/app/voice/voice_state.dart';
import 'package:ostinato/app/voice/voice_task.dart';

/// ORD-OSTINATO-110: one singing lesson got its written line, so the sung
/// notes are compared. The curves below are made up; no voice was recorded.
void main() {
  VoiceTask task(String id) => VoiceTask.of(
    V1Lesson.decode(File('content/v1/voc/$id.json').readAsBytesSync()),
  )!;

  // The sung notes of the line, in the key of a person with this speaking pitch.
  (VoicePlan, int) plan(VoiceTask t, int speaking) => (
    voicePlan(
      t.items.single,
      VoiceState(speakingPitch: speaking),
      t.rules,
      bpm: t.firstTempo,
    ),
    t.firstTempo,
  );

  VoiceResult sung(VoiceTask t, int speaking, {double? off}) {
    final (p, bpm) = plan(t, speaking);
    final score = t.items.single;
    final beat = 60 / bpm;
    return judgeVoice(
      score: score,
      notes: p.notes,
      sung: p.sungNotes(const {}),
      curve: [
        if (off != null)
          for (final (i, e) in score.events.indexed)
            for (var at = e.startBeat * beat; at < e.endBeat * beat; at += .02)
              (at: at, midi: p.notes[i] + off),
      ],
      bpm: bpm,
      level: t.level,
    );
  }

  for (final (id, count) in [('voc-s1-m04-03', 15)]) {
    test('$id compares its line and lowers no limit', () {
      final t = task(id);
      expect(t.kind, VoiceTaskKind.line);
      expect(t.items.single.events, hasLength(count));
      const low = 43, high = 60;
      expect(plan(t, low).$1.kind, VoicePlanKind.whole);

      final onPitch = sung(t, low, off: 0);
      expect(onPitch.matched, count);
      final semitoneUp = sung(t, low, off: 1);
      expect(semitoneUp.different, count);
      expect(sung(t, low).notHeard, count);
      // The reader is not proven for long middle notes: no verdict.
      expect(sung(t, high, off: 0).notMeasured, count);
    });
  }

  // Its sentences ask to follow a slide on the pitch line, which a run that
  // records only a written line cannot show.
  test('voc-s1-m03-09 stays a free task that shows the slide', () {
    expect(task('voc-s1-m03-09').kind, VoiceTaskKind.free);
  });
}
