// O2-145: the same recorded notes through both practice judges, timed. No
// Flutter here, so it also runs on a computer. `app.dart` runs it on a device;
// `report.py` turns the lines into the table.
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:ostinato/app/practice/loop/practice_judge.dart';
import 'package:ostinato/app/practice/loop/practice_score.dart';
import 'package:ostinato/app/practice/loop/rust_bridge_loader.dart';
import 'package:ostinato/app/practice/loop/rust_note_judge.dart';
import 'package:ostinato_audio/ostinato_audio.dart';

import 'recordings.dart';

/// One request, built the way the practice controller builds it.
final class BenchCase {
  const BenchCase(this.name, this.request);
  final String name;
  final NoteJudgeRequest request;
}

/// Rounds that are run and thrown away before anything is timed: first calls
/// load code and fill caches.
const int kWarmupRounds = 5;

/// Timed rounds; every round runs every case once on every path.
const int kRounds = 40;

/// Calls per path in the memory part.
const int kMemoryCalls = 200;

/// 8-bit mu-law (G.711) to samples.
Float64List decodeMuLaw(Uint8List bytes) {
  final out = Float64List(bytes.length);
  for (var i = 0; i < bytes.length; i++) {
    final u = ~bytes[i] & 0xff;
    final magnitude = ((((u & 0x0f) << 3) + 0x84) << ((u >> 4) & 7)) - 0x84;
    out[i] = ((u & 0x80) != 0 ? -magnitude : magnitude) / 32768;
  }
  return out;
}

/// Quiet second made from the recording's own quiet head, run back and forth
/// so that it has no edge, then the recording.
Float64List _withQuietSecond(Float64List x) {
  const head = kRecordingStrike - kRecordingRate ~/ 20;
  final out = Float64List(kRecordingRate + x.length);
  for (var i = 0; i < kRecordingRate; i++) {
    final back = (kRecordingRate - i) % (2 * head);
    out[i] = x[back < head ? back : 2 * head - 1 - back];
  }
  out.setAll(kRecordingRate, x);
  return out;
}

List<BenchCase> benchCases() {
  final cases = <BenchCase>[];
  for (final r in kRecordings) {
    final x = _withQuietSecond(decodeMuLaw(base64Decode(r.muLaw)));
    // 20 ms chunks, as the microphone delivers them.
    const chunk = kRecordingRate ~/ 50;
    const startUs = 1000000;
    final buffer = CaptureBuffer();
    final levels = <double>[];
    for (var at = 0; at < x.length; at += chunk) {
      final level = buffer.push(
        AudioChunk(
          samples: x.sublist(at, math.min(at + chunk, x.length)),
          sampleRate: kRecordingRate,
          tStartUs: startUs + at * 1000000 ~/ kRecordingRate,
          clockDomain: AudioClockDomain.monotonic,
          playbackActive: false,
        ),
      );
      if (at < kRecordingRate) levels.add(level);
    }
    final floor = HearingMonitor.floorOf(levels);
    const strikeUs =
        startUs + 1000000 + kRecordingStrike * 1000000 ~/ kRecordingRate;
    void add(String name, NoteJudgeRequest request) =>
        cases.add(BenchCase('${r.name} $name', request));

    // Flow mode: one note per second (`_servicePending`).
    final w = NoteWindow.forNote(
      expectedUs: strikeUs,
      durationUs: 1000000,
      prevGapUs: 1000000,
      nextGapUs: 1000000,
    );
    final flow = buffer.slice(w.searchFromUs - 100000, w.readyAtUs);
    NoteJudgeRequest inFlow(int midi) => NoteJudgeRequest(
      samples: flow.samples,
      sampleRate: flow.sampleRate,
      kind: PracticeEventKind.pitch,
      expectedMidi: midi,
      expectedIndex: flow.indexOf(w.expectedUs),
      searchFrom: flow.indexOf(w.searchFromUs),
      searchTo: flow.indexOf(w.searchToUs),
      analysisMs: w.analysisMs,
      roomFloorDb: floor,
      playback: flow.playback,
      incomplete: flow.incomplete,
    );
    add('flow, right note', inFlow(r.midi));
    add('flow, a semitone off', inFlow(r.midi + 1));

    // "Wait for me": the last 1.5 s, the note just played (`_serviceWait`).
    const config = JudgeConfig();
    const nowUs = strikeUs + 450000;
    final wait = buffer.slice(nowUs - 1600000, nowUs);
    final from = wait.indexOf(nowUs - 1500000);
    final tail =
        ((config.skipAfterOnsetMs + config.minAnalysisMs) *
                kRecordingRate /
                1000)
            .round();
    add(
      'wait, right note',
      NoteJudgeRequest(
        samples: wait.samples,
        sampleRate: wait.sampleRate,
        kind: PracticeEventKind.pitch,
        expectedMidi: r.midi,
        expectedIndex: wait.samples.length - tail,
        searchFrom: from,
        searchTo: wait.samples.length - tail,
        analysisMs: config.analysisMs,
        roomFloorDb: floor,
        playback: wait.playback,
        incomplete: wait.incomplete,
      ),
    );
  }
  return cases;
}

/// The same samples, but with "the app was audible": the Rust judge answers
/// at once, so what is left is the way over the bridge and back.
NoteJudgeRequest bridgeOnly(NoteJudgeRequest r) => NoteJudgeRequest(
  samples: r.samples,
  sampleRate: r.sampleRate,
  kind: r.kind,
  expectedMidi: r.expectedMidi,
  expectedIndex: r.expectedIndex,
  searchFrom: r.searchFrom,
  searchTo: r.searchTo,
  analysisMs: r.analysisMs,
  roomFloorDb: r.roomFloorDb,
  playback: true,
  incomplete: r.incomplete,
  config: r.config,
);

Map<String, Object?> _answer(NoteJudgement j) => {
  'mark': j.mark.name,
  'reason': j.reason?.name,
  'attack': j.attackIndex,
  'midi': j.observedMidi,
  'cents': j.centsFromExpected,
};

int _time(void Function() call) {
  final watch = Stopwatch()..start();
  call();
  return watch.elapsedMicroseconds;
}

/// The bare calls, all in one isolate that has loaded the bridge once.
/// Microseconds per path and case, one per timed round. The order of the paths
/// turns every round, so that none always runs on a warm cache.
Future<Map<String, List<List<int>>>> _bareCalls(
  List<NoteJudgeRequest> requests,
  int warmup,
  int rounds,
  RustBridgeLoader loader,
) => Isolate.run(() async {
  await loader();
  final bridge = [for (final r in requests) bridgeOnly(r)];
  final paths = <String, void Function(int)>{
    'dartCall': (i) => judgeNote(requests[i]),
    'rustCall': (i) => judgeNoteInRust(requests[i]),
    'bridge': (i) => judgeNoteInRust(bridge[i]),
  };
  final names = paths.keys.toList();
  final us = {
    for (final n in names) n: [for (final _ in requests) <int>[]],
  };
  for (var round = 0; round < warmup + rounds; round++) {
    for (var i = 0; i < requests.length; i++) {
      for (var p = 0; p < names.length; p++) {
        final name = names[(round + p) % names.length];
        final t = _time(() => paths[name]!(i));
        if (round >= warmup) us[name]![i].add(t);
      }
    }
  }
  return us;
});

/// Runs everything and gives one JSON record per line to [log].
/// [product] is the way the app judges a note today.
Future<void> runJudgeBench({
  required void Function(Map<String, Object?>) log,
  required Future<NoteJudgement> Function(NoteJudgeRequest) product,
  required String build,
  RustBridgeLoader loader = loadRustBridge,
  int warmup = kWarmupRounds,
  int rounds = kRounds,
  int memoryCalls = kMemoryCalls,
}) async {
  final cases = benchCases();
  log({
    'k': 'start',
    'build': build,
    'os': Platform.operatingSystem,
    'osVersion': Platform.operatingSystemVersion,
    'cpus': Platform.numberOfProcessors,
    'cases': cases.length,
    'warmup': warmup,
    'rounds': rounds,
    'memoryCalls': memoryCalls,
  });
  final rssStart = ProcessInfo.currentRss;

  for (final (i, c) in cases.indexed) {
    final dart = await product(c.request);
    final rust = (await judgeNoteInRustOffMain(
      i == 0 ? bridgeOnly(c.request) : c.request,
      loader: loader,
    )).answer;
    log({
      'k': 'case',
      'i': i,
      'name': c.name,
      'samples': c.request.samples.length,
      'dart': _answer(dart),
      'rust': _answer(rust),
      'diff': judgementDifference(dart, rust),
    });
  }

  final requests = [for (final c in cases) c.request];
  final bare = await _bareCalls(requests, warmup, rounds, loader);
  for (final MapEntry(:key, :value) in bare.entries) {
    for (final (i, us) in value.indexed) {
      log({'k': 'time', 'path': key, 'i': i, 'us': us});
    }
  }

  // The way of the product: a new isolate for every note.
  final whole = {
    for (final n in ['dartIsolate', 'rustIsolate', 'rustLoad'])
      n: [for (final _ in cases) <int>[]],
  };
  for (var round = 0; round < warmup + rounds; round++) {
    for (final (i, r) in requests.indexed) {
      Future<void> dart() async {
        final watch = Stopwatch()..start();
        await product(r);
        if (round >= warmup) {
          whole['dartIsolate']![i].add(watch.elapsedMicroseconds);
        }
      }

      Future<void> rust() async {
        final watch = Stopwatch()..start();
        final answer = await judgeNoteInRustOffMain(r, loader: loader);
        if (round >= warmup) {
          whole['rustIsolate']![i].add(watch.elapsedMicroseconds);
          whole['rustLoad']![i].add(answer.loadUs);
        }
      }

      for (final path in round.isEven ? [dart, rust] : [rust, dart]) {
        await path();
      }
    }
  }
  for (final MapEntry(:key, :value) in whole.entries) {
    for (final (i, us) in value.indexed) {
      log({'k': 'time', 'path': key, 'i': i, 'us': us});
    }
  }

  // Memory of the whole process. Twice each, so that growth that goes on can
  // be told from growth that happens once.
  final rss = <String, int>{'start': rssStart, 'timed': ProcessInfo.currentRss};
  for (final part in ['1', '2']) {
    for (var n = 0; n < memoryCalls; n++) {
      await product(requests[n % requests.length]);
    }
    rss['dart$part'] = ProcessInfo.currentRss;
    for (var n = 0; n < memoryCalls; n++) {
      await judgeNoteInRustOffMain(
        requests[n % requests.length],
        loader: loader,
      );
    }
    rss['rust$part'] = ProcessInfo.currentRss;
  }
  log({'k': 'memory', 'rss': rss, 'max': ProcessInfo.maxRss});
  log({'k': 'end'});
}
