// O2-068: which listening engine a measurement speaks for.
//
// A measured number belongs to the code that produced it. The identity is one
// SHA-256 over every file that can change what the practice judge, the onset
// search, the tuner or the note observation answers. A run writes it into its
// result; the verdict of the release compares it with the files of today.
import 'dart:convert';
import 'dart:io';

import 'sha256.dart';

/// App files on the way from samples to an answer (`engine.dart` calls them).
const List<String> kEngineFiles = [
  'assets/config/guitar-observation.v2.json',
  'lib/app/audio/audio_continuity.dart',
  'lib/app/audio/guitar_note_observation_controller.dart',
  'lib/app/practice/loop/metronome.dart',
  'lib/app/practice/loop/practice_judge.dart',
  'lib/app/practice/loop/practice_marks.dart',
  'lib/app/practice/loop/practice_score.dart',
  'lib/app/tuner/tuner_analysis.dart',
  'lib/app/tuner/tuner_guidance.dart',
  'lib/app/tuner/tunings.dart',
];

/// How this tool feeds the engine and counts its answers: another way of
/// measuring gives other numbers, so the recordings are measured again.
const List<String> kMeasuringFiles = [
  'tool/ost009/aggregate.dart',
  'tool/ost009/engine.dart',
  'tool/ost009/evaluate.dart',
  'tool/ost009/metrics.dart',
];

/// Imported by the files above without a say in any answer. A new import has
/// to be put into one of the lists (`test/ost009_verdict_test.dart`).
const List<String> kNoAnswerFiles = [
  // The microphone itself: a measured sound comes from a file.
  'lib/app/audio/audio_input_controller.dart',
  // Where the app finds its settings file; the file itself is counted.
  'lib/app/inference_manifest.dart',
  // Chooses words after the answer; the judge only takes the reason's name.
  'lib/app/practice/loop/hearing_hint.dart',
  'lib/app/tuner/tuner_copy.dart',
  'lib/app/ui_copy.dart',
  // Reads the list of recordings.
  'tool/ost009/manifest.dart',
];

/// The analysis package; its made-up test sounds do not answer anything.
const String kEnginePackage = 'packages/ostinato_audio/lib';
const String _fixtures = '$kEnginePackage/src/fixture/';

/// The files, in a fixed order. [root] is the app folder.
List<String> engineFiles({String root = '.'}) {
  final package = [
    for (final f in Directory(
      '$root/$kEnginePackage',
    ).listSync(recursive: true))
      if (f is File && f.path.endsWith('.dart'))
        f.path.substring(root.length + 1).replaceAll(r'\', '/'),
  ].where((p) => !p.startsWith(_fixtures));
  return [...kEngineFiles, ...kMeasuringFiles, ...package]..sort();
}

/// Name and content of every file count: a renamed, added, removed or changed
/// file is another engine. The kind of line ending does not.
String engineIdentity({String root = '.'}) {
  final lines = StringBuffer();
  for (final path in engineFiles(root: root)) {
    final text = File('$root/$path').readAsStringSync();
    final sha = sha256Hex(utf8.encode(text.replaceAll('\r\n', '\n')));
    lines.writeln('$sha  $path');
  }
  return sha256Hex(utf8.encode(lines.toString()));
}
