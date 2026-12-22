// O2-061: the OST-009 / OST-026 measurement plan is frozen before any device
// data. This test ties the pre-registration document
// (docs/device-day/OST-026-ANALIZ-PLANI.md, docs/device-day/CORPUS-PROTOKOL.md
// and the machine-readable block in docs/device-day/OST-009-026-ON-KAYIT.md)
// to the analysis tool's hard-coded thresholds, so neither side can be
// loosened after seeing data without a visible new plan version.
//
// A red test here does not mean "update the pin": a threshold change after
// data is a deviation (plan §11) and needs a new pre-registration version.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/tuner/tuner_guidance.dart'
    show kDefaultTunerToleranceCents;

import '../tool/ost009/evaluate.dart';
import '../tool/ost009/metrics.dart';
import '../tool/ost009/sha256.dart';

const _preRegPath = 'docs/device-day/OST-009-026-ON-KAYIT.md';

// Literal copies: editing the JSON block alone must not turn this green.
const _planPrefixSha =
    'a6c9af9c8a34c393cc4106c70c11131ea7bb5d21e8fca6d28767311131aa00ca';
const _protocolSha =
    'a1447333ee59af62a888a31df34067970bf8d5d047a614cc1982ff15f6382b81';

Map<String, Object?> _frozenBlock() {
  final text = File(_preRegPath).readAsStringSync();
  final m = RegExp(
    r'<!-- ost009-onkayit:begin -->\s*```json\n([\s\S]*?)\n```\s*'
    r'<!-- ost009-onkayit:end -->',
  ).firstMatch(text);
  if (m == null) {
    throw StateError('frozen JSON block missing in $_preRegPath');
  }
  return jsonDecode(m.group(1)!) as Map<String, Object?>;
}

double _upper(int errors, int n) => wilson95(errors, n).hi;

void main() {
  final block = _frozenBlock();
  final code = block['code']! as Map<String, Object?>;

  test('pre-registration block is version 1.0, frozen 2026-12-21', () {
    expect(block['schema'], 'ost009-026-onkayit/1');
    expect(block['version'], '1.0');
    expect(block['frozenOn'], '2026-12-21');
    final text = File(_preRegPath).readAsStringSync();
    expect(text, contains('proposal, 2026-12-19'));
  });

  test('plan and protocol files match the frozen SHA-256', () {
    final files = block['frozenFiles']! as Map<String, Object?>;
    expect(files.keys, hasLength(2));
    for (final MapEntry(:key, :value) in files.entries) {
      final spec = value! as Map<String, Object?>;
      var bytes = File(key).readAsBytesSync();
      if (spec['scope'] == 'before-sapmalar') {
        // Plan §11 lets only the "## Sapmalar" section grow after data.
        final text = utf8.decode(bytes);
        final cut = text.indexOf('\n## Sapmalar\n');
        expect(cut, greaterThan(0), reason: '$key lost its Sapmalar heading');
        bytes = utf8.encode(text.substring(0, cut + 1));
      } else {
        expect(spec['scope'], 'whole');
      }
      expect(sha256Hex(bytes), spec['sha256'], reason: '$key changed');
    }
    final plan = files['docs/device-day/OST-026-ANALIZ-PLANI.md']!;
    final protocol = files['docs/device-day/CORPUS-PROTOKOL.md']!;
    expect((plan as Map)['sha256'], _planPrefixSha);
    expect((protocol as Map)['sha256'], _protocolSha);
    // The human-readable table carries the same two values.
    final text = File(_preRegPath).readAsStringSync();
    expect(text, contains('`$_planPrefixSha`'));
    expect(text, contains('`$_protocolSha`'));
  });

  test('analysis tool constants equal the frozen plan (unchanged)', () {
    expect(kBootstrapSeed, code['bootstrapSeed']);
    expect(kBootstrapIterations, code['bootstrapIterations']);
    expect(kZ95, code['z95']);
    expect(kBandTunedMaxCents, code['bandTunedMaxCents']);
    expect(kBandOffMinCents, code['bandOffMinCents']);
    expect(kWrongTargetDeltas, code['wrongTargetDeltas']);
    expect(kIsolatedGapMs, code['isolatedGapMs']);
    // Literal values too, so a block edit cannot follow a code edit silently.
    expect(kBootstrapSeed, 20261202);
    expect(kBootstrapIterations, 10000);
    expect(kZ95, 1.959963984540054);
    expect(kBandTunedMaxCents, 2);
    expect(kBandOffMinCents, 8);
    expect(kWrongTargetDeltas, [-12, -1, 1, 12]);
    expect(kIsolatedGapMs, 600);
    expect(code['onsetToleranceMs'], 50);
    // Product tuner band (plan §7: ±5 c never changes); the tool's
    // TunerQuery defaults to it.
    expect(kDefaultTunerToleranceCents, code['productTunerBandCents']);
    expect(kDefaultTunerToleranceCents, 5);
  });

  test('band classes keep inclusive edges: <= 2 c tuned, >= 8 c off', () {
    expect(bandClassOf(2), BandClass.tuned);
    expect(bandClassOf(-2), BandClass.tuned);
    expect(bandClassOf(2.01), BandClass.mid);
    expect(bandClassOf(7.99), BandClass.mid);
    expect(bandClassOf(8), BandClass.off);
    expect(bandClassOf(-8), BandClass.off);
  });

  test('onset matching default window is ±50 ms (inclusive)', () {
    expect(matchOnsets([1000], [1050]).matched, 1);
    expect(matchOnsets([1000], [950]).matched, 1);
    expect(matchOnsets([1000], [1050.5]).matched, 0);
    expect(matchOnsets([1000], [949.5]).matched, 0);
    // evaluate.dart passes its own default on to matchOnsets.
    final src = File('tool/ost009/evaluate.dart').readAsStringSync();
    expect(
      RegExp(r'double toleranceMs = (\S+),').allMatches(src).map((m) => m[1]),
      ['50'],
    );
    expect(RegExp(r'toleranceMs: (\S+),').allMatches(src).map((m) => m[1]), [
      'toleranceMs',
    ]);
  });

  test('Wilson worked numbers recompute from the tool', () {
    final rows = (block['wilsonWorked']! as List).cast<Map<String, Object?>>();
    expect(rows, hasLength(9));
    for (final r in rows) {
      final e = r['errors']! as int;
      final n = r['n']! as int;
      expect(
        _upper(e, n),
        closeTo((r['upper']! as num).toDouble(), 5e-7),
        reason: '$e/$n',
      );
    }
    // The two numbers the roadmap quotes: 3.85 % and 5.67 %.
    expect((_upper(0, 96) * 10000).round(), 385);
    expect((_upper(1, 96) * 10000).round(), 567);
  });

  test('B3 single rule: thresholds and their exact consequences', () {
    final b3 = block['b3']! as Map<String, Object?>;
    final maxUpper = (b3['maxWilsonUpper']! as num).toDouble();
    final n = b3['notesPerMainCell']! as int;
    final minN = b3['minNotesForZeroErrorProof']! as int;
    expect(maxUpper, 0.05);
    expect(n, 96);
    expect(b3['mainCells'], ['ANA-1', 'ANA-2']);
    expect(b3['metric'], 'N4-combined');
    // Three takes x 32 notes; the gate passes with zero errors only.
    expect(_upper(0, n), lessThanOrEqualTo(maxUpper));
    expect(_upper(1, n), greaterThan(maxUpper));
    // 73 is the smallest n where zero errors proves <= 5 %.
    expect(minN, 73);
    expect(_upper(0, minN), lessThanOrEqualTo(maxUpper));
    expect(_upper(0, minN - 1), greaterThan(maxUpper));
    // One error needs about 110 notes.
    expect(_upper(1, 110), lessThanOrEqualTo(maxUpper));
    expect(_upper(1, 109), greaterThan(maxUpper));
  });

  test('insufficient-data thresholds and negative-set shape are frozen', () {
    final ins = block['insufficientData']! as Map<String, Object?>;
    expect(ins['minRateDenominator'], 30);
    expect(ins['minPercentileObservations'], 30);
    expect(ins['minBlocks'], 12);
    final neg = block['negativeSets']! as Map<String, Object?>;
    expect(neg['sets'], ['speech', 'silence', 'appSample', 'metronome']);
    expect(neg['eventsPerSet'], 30);
    expect(neg.containsKey('maxCorrect'), isFalse, reason: 'a proposal');
    // Zero of 30 is a smoke test, not a <= 5 % proof.
    expect(_upper(0, 30), greaterThan(0.11));
  });

  test('2026-12-19 proposal stays a proposal with its count limits', () {
    final p = block['proposal20261219']! as Map<String, Object?>;
    expect(p['status'], 'proposal');
    expect(p['negativeSetsMaxCorrect'], 0);
    double v(String k) => (p[k]! as num).toDouble();
    expect(v('n1Min'), 0.80);
    expect(v('n2Max'), 0.03);
    expect(v('n3Max'), 0.17);
    expect(v('n4ObservedMax'), 0.03);
    expect(v('onsetF1Min'), 0.90);
    expect(v('onsetMissMax'), 0.10);
    expect(v('onsetExtraMax'), 0.10);
    expect(v('onsetAbsP95MaxMs'), 40);
    expect(v('tunerWrongStringMax'), 0.02);
    expect(v('tunerFirstReadingP95MaxMs'), 2000);
    expect(v('noiseEachRateMax'), 0.05);
    // In 96 notes: at least 77 correct, at most 2 false rejects, 16 unheard.
    expect(77 / 96, greaterThanOrEqualTo(v('n1Min')));
    expect(76 / 96, lessThan(v('n1Min')));
    expect(2 / 96, lessThanOrEqualTo(v('n2Max')));
    expect(3 / 96, greaterThan(v('n2Max')));
    expect(16 / 96, lessThanOrEqualTo(v('n3Max')));
    expect(17 / 96, greaterThan(v('n3Max')));
  });
}
