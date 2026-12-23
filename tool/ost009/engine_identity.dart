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
  return [...kEngineFiles, ...package]..sort();
}

/// Name and content of every file count: a renamed, added, removed or changed
/// file is another engine.
String engineIdentity({String root = '.'}) {
  final lines = StringBuffer();
  for (final path in engineFiles(root: root)) {
    lines.writeln('${sha256OfFile('$root/$path')}  $path');
  }
  return sha256Hex(utf8.encode(lines.toString()));
}
