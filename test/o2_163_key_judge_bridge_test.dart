// O2-163: the hand lines of a lesson and the presses of a MIDI keyboard through
// the real bridge. The rules themselves are tested in Rust
// (rust/parity/tests/practice_keys.rs).
import 'dart:convert';
import 'dart:io';

import 'package:flutter_rust_bridge/flutter_rust_bridge_for_generated.dart'
    show ExternalLibrary;
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/src/rust/api/keys.dart';
import 'package:ostinato/src/rust/frb_generated.dart';

import 'support/rust_host_library.dart';

KeyRunInput _input(
  V1Lesson lesson, {
  List<KeyRunPress> presses = const [],
  int level = 1,
}) => KeyRunInput(
  right: lesson.practice.hands?.right,
  left: lesson.practice.hands?.left,
  presses: presses,
  bpm: lesson.practice.tempo?.target.toDouble(),
  startMs: 0,
  level: level,
  calibrated: true,
);

void main() {
  final lesson = V1Lesson.fromJson(
    jsonDecode(File('content/v1/pno/pno-s2-m08-02.json').readAsStringSync()),
  );

  setUpAll(
    () => RustLib.init(
      externalLibrary: ExternalLibrary.open(
        rustHostLibraryPath('ostinato_native'),
      ),
    ),
  );
  tearDownAll(RustLib.dispose);

  test('a held bass under a melody is read and judged', () {
    final shown = judgeKeyRun(input: _input(lesson)).notes;
    final bass = shown.first;
    // C3 held through bars 1 and 2.
    expect((bass.midi, bass.leftHand, bass.holdBeats), (48, true, 8.0));
    expect(shown.map((n) => n.status).toSet(), {KeyNoteStatus.missing});

    // ♩=60: one beat is a second. The bass comes up after one beat.
    final report = judgeKeyRun(
      input: _input(
        lesson,
        presses: [
          for (final n in shown)
            KeyRunPress(
              midi: n.midi,
              downMs: n.startBeat * 1000 + 20,
              upMs: n.startBeat * 1000 + (n == bass ? 1 : n.holdBeats) * 1000,
            ),
          const KeyRunPress(midi: 61, downMs: 500),
        ],
      ),
    );
    expect(report.notes.map((n) => n.status).toSet(), {KeyNoteStatus.hit});
    expect(report.notes.first.length, KeyNoteLength.short);
    expect(report.notes.skip(1).map((n) => n.length).toSet(), {
      KeyNoteLength.right,
    });
    expect(report.notes.every((n) => n.onTime!), isTrue);
    expect(report.extra, [shown.length]);
    expect((report.beatsPerBar, report.totalBeats), (4, 16.0));
  });

  test('an unusable request is an error the app can catch', () {
    expect(
      () => judgeKeyRun(input: _input(lesson, level: 9)),
      throwsA('bad level'),
    );
  });
}
