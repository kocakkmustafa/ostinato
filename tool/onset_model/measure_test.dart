// Note beginnings on GuitarSet, before and after the trained detector. Run by
// hand; not part of CI (it needs recordings that are not in the repository).
//
//   # audio_mono-mic.zip and annotation.zip of https://zenodo.org/records/3371780
//   # (CC BY 4.0), both unpacked into one directory outside the repository
//   GUITARSET_DIR=<dir> flutter test tool/onset_model/measure_test.dart
//
// before: `AttackLocator.attacks`, what the practice judge used for every note.
// after:  `noteAttacks` for a pitch note, what it uses now.
// Both hear the recording through `ClickBandReject`, as in the app. A found and
// a labelled beginning match one to one within 50 ms (`matchOnsets`).
//
// The 60 recordings of the earlier report are the list in
// fixtures/audio-real/ost009/on-olcum-kaynaklar.json (ten solos per player and
// the extra ones of that plan); their SHA-256 are checked here.
//
// Labels: every string's note is one beginning ("each string", as in the
// earlier report). A strum then has up to six labels within a few tens of
// milliseconds and one heard beginning, so a second count merges labels closer
// than 30 ms into one.
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/practice/loop/practice_judge.dart';
import 'package:ostinato/app/practice/loop/practice_score.dart';
import 'package:ostinato_audio/ostinato_audio.dart';

import '../audio_fixture_io.dart';
import '../ost009/metrics.dart';
import '../ost009/sha256.dart';

const _list = 'fixtures/audio-real/ost009/on-olcum-kaynaklar.json';
const _mergeMs = 30.0;

/// Counts of one recording: `before|after` x `each|merged`.
Map<String, OnsetCounts> _measure(String wavPath) {
  final wav = PcmWav.readFile(wavPath);
  final samples = Float64List.fromList(wav.toMono());
  ClickBandReject(wav.sampleRate).process(samples);
  final jams =
      jsonDecode(
            File(wavPath.replaceFirst('_mic.wav', '.jams')).readAsStringSync(),
          )
          as Map<String, dynamic>;
  final each = [
    for (final a in jams['annotations'] as List)
      if ((a as Map)['namespace'] == 'note_midi')
        for (final n in a['data'] as List) ((n as Map)['time'] as num) * 1000.0,
  ]..sort();
  final merged = <double>[];
  for (final t in each) {
    if (merged.isEmpty || t - merged.last >= _mergeMs) merged.add(t);
  }
  List<double> ms(List<int> found) => [
    for (final i in found) i * 1000 / wav.sampleRate,
  ];
  final before = ms(const AttackLocator().attacks(samples, wav.sampleRate));
  final after = ms(
    noteAttacks(samples, wav.sampleRate, PracticeEventKind.pitch),
  );
  return {
    'before|each': matchOnsets(each, before),
    'after|each': matchOnsets(each, after),
    'before|merged': matchOnsets(merged, before),
    'after|merged': matchOnsets(merged, after),
  };
}

void main() {
  test('note beginnings on GuitarSet', () async {
    final dir = Platform.environment['GUITARSET_DIR'];
    if (dir == null) fail('set GUITARSET_DIR (see the head of this file)');
    final listed =
        ((jsonDecode(File(_list).readAsStringSync())
                    as Map)['guitarset']['selection']['items']
                as List)
            .cast<Map<String, dynamic>>();
    for (final item in listed) {
      for (final (file, sha) in [
        (item['audio'], item['audioSha256']),
        (item['annotation'], item['annotationSha256']),
      ]) {
        expect(sha256OfFile('$dir/$file'), sha, reason: '$file');
      }
    }
    final sixty = {for (final i in listed) i['audio'] as String};

    final files = [
      for (final f in Directory(dir).listSync())
        if (f.path.endsWith('_mic.wav')) f.path,
    ]..sort();
    final results = <String, Map<String, OnsetCounts>>{};
    final workers = math.max(1, Platform.numberOfProcessors);
    var next = 0;
    await Future.wait([
      for (var w = 0; w < workers; w++)
        () async {
          while (next < files.length) {
            final path = files[next++];
            results[path.split('/').last] = await Isolate.run(
              () => _measure(path),
            );
          }
        }(),
    ]);

    bool unseen(String n) => int.parse(n.substring(0, 2)) >= 3;
    final groups = <String, bool Function(String)>{
      'the 60 solos': sixty.contains,
      'the 60, players 00-02 (trained on)': (n) =>
          sixty.contains(n) && !unseen(n),
      'the 60, players 03-05 (never used)': (n) =>
          sixty.contains(n) && unseen(n),
      'all solos': (n) => n.contains('_solo_'),
      'all solos, players 03-05': (n) => n.contains('_solo_') && unseen(n),
      'all strummed (comp)': (n) => n.contains('_comp_'),
      'all recordings': (n) => true,
      'all recordings, players 03-05': unseen,
    };
    stdout.writeln('${files.length} recordings in the directory');
    for (final labels in ['each', 'merged']) {
      stdout.writeln(
        labels == 'each'
            ? '\nlabels: each string'
            : '\nlabels: closer than ${_mergeMs.round()} ms merged',
      );
      for (final group in groups.entries) {
        final names = results.keys.where(group.value).toList();
        for (final side in ['before', 'after']) {
          final c = names.fold(
            const OnsetCounts.zero(),
            (a, n) => a + results[n]!['$side|$labels']!,
          );
          stdout.writeln(
            '${group.key.padRight(36)} ${side.padRight(6)} '
            'n=${names.length} F1 ${c.f.toStringAsFixed(3)} '
            'missed ${(100 * c.missed / c.refCount).toStringAsFixed(1)} % '
            '(${c.missed}/${c.refCount}) extra ${c.extra}',
          );
        }
      }
    }
  }, timeout: Timeout.none);
}
