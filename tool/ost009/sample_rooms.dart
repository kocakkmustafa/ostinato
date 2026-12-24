// O2-066, O2-067: licensed guitar samples in the cells of the measurement plan.
//
// Real guitar notes (GuitarSet 1.1.0, CC BY 4.0) are played through a made-up
// phone path and measured rooms (OpenSLR 28, Apache-2.0). The result is a
// sample, never a phone: the cells are called PC-A and PC-B, a name the verdict
// does not take for a phone (`kPhoneClasses` in `verdict.dart`).
//
//   dart run tool/ost009/sample_rooms.dart <GuitarSet manifest> <room folder> <out, outside the repo>
//
// Four manifests come out, one per question:
//   manifest-rooms-PC-A.json, manifest-rooms-PC-B.json  O2-066: O2 three takes, O1 and O3 one
//   manifest-drift.json                                 O2-067: guitar 20 and 35 cents off
//   manifest-silence.json                               O2-067: nobody plays
//
// The players are up to 29 cents off by themselves. In the drift manifest a
// note that ends more than 50 cents from its target is no note of that name
// any more: it stays in as rhythm only.
// The silence manifest asks for notes that nobody plays. Only one number of it
// means something: how often a note was heard. Its table never goes to `runs/`.
// Ten or twelve recordings of six players: the cells are not independent of
// one another and are never added up.
//
// Which notes: only those a lesson looks like, fixed here before the first
// measurement of these files. Alone (300 ms to the notes beside it, 200 ms
// long, nothing ringing over it). The other notes stay in as rhythm, so that
// the onset search still has its reference. This says nothing about fast solos.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:ostinato_audio/ostinato_audio.dart';

import '../audio_fixture_io.dart';
import 'manifest.dart';
import 'reference_tones.dart' show wav16Bytes;
import 'sha256.dart';

const int _sr = 44100;

/// Room sound before the first note, as during a count-in. A file that starts
/// on a note loses it: the attack search needs something before the attack.
const double _leadS = 2;
const double _maxS = 60;
const double _apartMs = 300, _longMs = 200;

typedef _Room = ({
  String name,
  List<String> rirs,
  ChannelNoise noise,
  double snrDb,
  double d2rDb,
});

/// The same rooms and levels as `synth_corpus.dart`.
const List<_Room> _rooms = [
  (
    name: 'O1',
    rirs: ['office', 'meeting'],
    noise: ChannelNoise.white,
    snrDb: 40,
    d2rDb: 8,
  ),
  (
    name: 'O2',
    rirs: ['kitchen', 'lecture'],
    noise: ChannelNoise.hum,
    snrDb: 25,
    d2rDb: 4,
  ),
  (
    name: 'O3',
    rirs: ['corridor', 'bathroom'],
    noise: ChannelNoise.pink,
    snrDb: 6,
    d2rDb: 0,
  ),
];

/// PC-A: no gain control. PC-B: gain control and a stronger low cut.
const List<({String name, double lowCutHz, bool agc})> _paths = [
  (name: 'PC-A', lowCutHz: 30, agc: false),
  (name: 'PC-B', lowCutHz: 100, agc: true),
];

List<double> _resample(List<double> x, double step) => [
  for (var i = 0; i * step < x.length - 1; i++)
    () {
      final p = i * step, j = p.floor();
      return x[j] + (x[j + 1] - x[j]) * (p - j);
    }(),
];

/// Notes of [r] that look like a lesson and end inside the used part.
Set<String> lessonLikeNotes(ManifestRecording r) {
  final all = [...r.events]
    ..sort((a, b) => a.refOnsetMs!.compareTo(b.refOnsetMs!));
  double end(ManifestEvent e) => e.refOnsetMs! + (e.durationMs ?? 0);
  final out = <String>{};
  for (var i = 0; i < all.length; i++) {
    final e = all[i], at = e.refOnsetMs!;
    if (e.type != EventType.note || (e.durationMs ?? 0) < _longMs) continue;
    if (at + 1500 > _maxS * 1000) continue;
    if (i > 0 && at - all[i - 1].refOnsetMs! < _apartMs) continue;
    if (i + 1 < all.length && all[i + 1].refOnsetMs! - at < _apartMs) continue;
    if (all.take(i).any((o) => end(o) > at + 60)) continue;
    out.add(e.id);
  }
  return out;
}

void main(List<String> args) {
  if (args.length != 3) {
    stderr.writeln('three arguments: <GuitarSet manifest> <rooms> <out>');
    exitCode = 64;
    return;
  }
  final repo = Directory.current.absolute.path;
  final out = Directory(args[2]).absolute;
  if (out.path == repo || out.path.startsWith('$repo/')) {
    stderr.writeln('the sound stays outside the repo: ${out.path}');
    exitCode = 64;
    return;
  }
  out.createSync(recursive: true);
  final manifest = Manifest.readFile(args[0]);
  final notes = {for (final r in manifest.recordings) r.id: lessonLikeNotes(r)};
  // Per player the two recordings with the most such notes; the name decides
  // between equals. First every player's best one, then the second.
  final byPlayer = <String, List<ManifestRecording>>{};
  for (final r in manifest.recordings) {
    byPlayer.putIfAbsent(r.player!, () => []).add(r);
  }
  for (final l in byPlayer.values) {
    l.sort((a, b) {
      final n = notes[b.id]!.length - notes[a.id]!.length;
      return n != 0 ? n : a.id.compareTo(b.id);
    });
  }
  final players = byPlayer.keys.toList()..sort();
  final chosen = [
    for (var rank = 0; rank < 2; rank++)
      for (final p in players) byPlayer[p]![rank],
  ];

  final rirs = <String, List<double>>{};
  List<double> rir(String room) => rirs.putIfAbsent(room, () {
    final wav = PcmWav.readFile(
      '${args[1]}/air_type1_air_phone_${room}_hhp.wav',
    );
    final ir = _resample(wav.toMono(), wav.sampleRate / _sr);
    return ir.length > 1.5 * _sr ? ir.sublist(0, (1.5 * _sr).round()) : ir;
  });
  final dry = <String, List<double>>{};
  List<double> played(ManifestRecording r) => dry.putIfAbsent(r.id, () {
    final path = manifest.resolve(r);
    if (sha256OfFile(path) != r.sha256) {
      throw Sha256MismatchException(r.id, r.sha256, sha256OfFile(path));
    }
    final wav = PcmWav.readFile(path);
    if (wav.sampleRate != _sr) throw StateError('${r.id}: ${wav.sampleRate}');
    final x = wav.toMono();
    final keep = (_maxS * _sr).round();
    return x.length > keep ? x.sublist(0, keep) : x;
  });

  final receipt = <Map<String, Object?>>[];

  /// One made file: [r] through a path and a room. [cents]: the whole guitar
  /// off its tuning (resampled, so its times move with it). [silent]: ten
  /// seconds of guitar, then a minute in which nobody plays.
  Map<String, Object?> make(
    ManifestRecording r,
    int path,
    _Room room,
    int k, {
    int cents = 0,
    bool silent = false,
  }) {
    final p = _paths[path];
    final step = math.pow(2, cents / 1200).toDouble();
    var x = played(r);
    if (cents != 0) x = _resample(x, step);
    final lead = (_leadS * _sr).round();
    final used = silent ? math.min(x.length, 10 * _sr) : x.length;
    final whole = Float64List(lead + used + (silent ? 60 * _sr : 0));
    whole.setRange(lead, lead + used, x);
    final wet = PhoneChannel.apply(
      whole,
      _sr,
      PhoneChannelConfig(
        name: '${p.name}-${room.name}',
        impulseResponse: rir(room.rirs[k % 2]),
        directToReverbDb: room.d2rDb,
        noise: room.noise,
        snrDb: room.snrDb,
        lowCutHz: p.lowCutHz,
        agc: p.agc,
      ),
      seed: 66000 + 1000 * path + 100 * _rooms.indexOf(room) + k,
    );
    final sign = cents < 0 ? 'm' : 'p';
    final extra = silent
        ? '-silence'
        : cents == 0
        ? ''
        : '-$sign${cents.abs()}c';
    final id = '${r.id}-${p.name}-${room.name}$extra'.toLowerCase();
    final bytes = wav16Bytes(wet, _sr);
    File('${out.path}/$id.wav').writeAsBytesSync(bytes);
    final sum = sha256Hex(bytes);
    receipt.add({
      'file': '$id.wav',
      'sha256': sum,
      'bytes': bytes.length,
      'from': r.id,
      'fromSha256': r.sha256,
      'room': room.rirs[k % 2],
    });
    final wanted = {
      for (final e in r.events)
        if (notes[r.id]!.contains(e.id) &&
            (cents == 0 ||
                (e.annotatedMidi! - e.targetMidi!).abs() * 100 <= 50 &&
                    ((e.annotatedMidi! - e.targetMidi!) * 100 + cents).abs() <=
                        50))
          e.id,
    };
    final lastMs = whole.length / _sr * 1000 - 1000;
    return {
      'id': id,
      'path': '$id.wav',
      'sha256': sum,
      'source': {
        'name':
            '${r.source.name} + PhoneChannel + OpenSLR 28 (sample, no phone)',
        'license': '${r.source.license}; rooms Apache-2.0',
        'url': r.source.url,
        'attribution':
            '${r.source.attribution}. Changed: room, noise, gain'
            '${cents == 0 ? '' : ', pitch $cents cents'}'
            ', low cut ${p.lowCutHz.round()} Hz, 2 s of room before it. '
            'Rooms: Ko, Peddinti, Povey, Seltzer, Khudanpur, ICASSP 2017, '
            'https://www.openslr.org/28/',
      },
      'cell': {
        'device': p.name,
        'instrument': 'GTR',
        'environment': '${room.name}$extra',
      },
      'player': r.player,
      'annotator': 'GuitarSet labels; no person of ours heard the notes again',
      'silence': {'startMs': 0, 'endMs': _leadS * 1000 - 100},
      'events': silent
          ? [
              // Nobody plays: "heard" would be an invented answer.
              for (var i = 0; i < 18; i++)
                {
                  'id': 'q$i',
                  'type': 'nota',
                  'targetMidi': const [40, 45, 50, 55, 59, 64][i % 6],
                  'refOnsetMs': (_leadS + 13 + 3 * i) * 1000,
                  'durationMs': 1000,
                  'refMethod': 'silence: no note is there',
                },
            ]
          : [
              for (final e in r.events)
                if (e.refOnsetMs! / step + _leadS * 1000 < lastMs)
                  {
                    'id': e.id,
                    'type': wanted.contains(e.id) ? 'nota' : 'ritim',
                    if (wanted.contains(e.id)) 'targetMidi': e.targetMidi,
                    if (wanted.contains(e.id) && e.annotatedMidi != null)
                      'annotatedMidi': e.annotatedMidi! + cents / 100,
                    'refOnsetMs': e.refOnsetMs! / step + _leadS * 1000,
                    'durationMs': ((e.durationMs ?? 0) / step).round(),
                    'refMethod': e.refMethod,
                  },
            ],
    };
  }

  void write(String name, List<Map<String, Object?>> recordings) {
    File('${out.path}/$name').writeAsStringSync(
      const JsonEncoder.withIndent('  ').convert({
        'schema': kManifestSchema,
        'root': out.path,
        'recordings': recordings,
      }),
    );
    final n = [
      for (final r in recordings)
        for (final e in r['events']! as List<Object?>)
          if ((e! as Map)['type'] == 'nota') e,
    ].length;
    stdout.writeln('$name: ${recordings.length} recordings, $n notes');
  }

  final [o1, o2, o3] = _rooms;
  for (var p = 0; p < _paths.length; p++) {
    write('manifest-rooms-${_paths[p].name}.json', [
      for (var k = 0; k < 12; k++) make(chosen[k], p, o2, k), // three takes
      for (var k = 0; k < 4; k++) make(chosen[k], p, o1, k),
      for (var k = 0; k < 4; k++) make(chosen[k], p, o3, k),
    ]);
  }
  write('manifest-drift.json', [
    for (final cents in const [-35, -20, 20, 35])
      for (var k = 0; k < 4; k++) make(chosen[k], 0, o2, k, cents: cents),
  ]);
  write('manifest-silence.json', [
    for (var p = 0; p < _paths.length; p++)
      for (final room in _rooms) make(chosen[p], p, room, 0, silent: true),
  ]);
  File('${out.path}/receipt.json').writeAsStringSync(
    const JsonEncoder.withIndent('  ').convert({
      'what': 'sample, no phone (O2-066, O2-067)',
      'sampleRate': _sr,
      'files': receipt,
    }),
  );
}
