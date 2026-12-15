// OST-063 R1 · altın vektör dışa aktarımı — sayım ve belirlenimcilik kapıları.
//
// Her üretim ≈10–15 sn (saf Dart SHA-256 + YIN ölçümü); yavaş CI makinesinde
// varsayılan 30 sn sınırı yetmeyebilir: dosya düzeyinde 5 dk.
//
// KIRMIZI önce: `tool/rust_parity_export.dart` yokken bu dosya derlenmez.
// Bu testler (Rust Planı §5.3 R1 geçiş kapısı, Kılavuz K2/K3):
//   • 44 gerçek (34 AC-R + 10 AF-R) + 8 sentetik + index.json'daki 8 ad EKSİKSİZ
//     dışa aktarılır; bir fixture çıkarılır ya da eklenirse test kırmızı olur;
//   • aynı makinede iki koşu BAYT BAYT aynıdır (Dart ↔ Dart 0 fark);
//   • commit'li altın küme aynı platformda yeniden üretimle SHA-256 eşittir.
@Timeout(Duration(minutes: 5))
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import '../../tool/rust_parity_export.dart';

const _syntheticIds = <String>[
  'AF-001-clean-sustained-a4',
  'AF-002-room-noise-only',
  'AF-003-scale-with-metronome',
  'AF-004-quiet-playing',
  'AF-005-cello-c2-phone-mic',
  'AF-006-noisy-10db',
  'AF-007-open-chord-E-major',
  'AF-008-five-note-timing',
];

List<String> _jsonNames(String dir) => [
  for (final f in Directory(dir).listSync().whereType<File>())
    if (f.path.endsWith('.json')) f.uri.pathSegments.last,
]..sort();

void main() {
  group('sayım (44 gerçek + 8 sentetik + index)', () {
    test('fixtures/audio-real: 44 JSON (34 AC-R + 10 AF-R) sabit sayı', () {
      final names = _jsonNames('fixtures/audio-real');
      expect(names.length, 44, reason: 'gerçek fixture sayısı değişti');
      expect(names.where((n) => n.startsWith('AC-R')).length, 34);
      expect(names.where((n) => n.startsWith('AF-R')).length, 10);
    });

    test('fixtures/audio: 8 sentetik + index.json, adlar sabit', () {
      final names = _jsonNames('fixtures/audio');
      expect(names.length, 9);
      expect(names.contains('index.json'), isTrue);
      expect([
        for (final n in names)
          if (n != 'index.json') n.replaceAll('.json', ''),
      ], _syntheticIds);
      final index =
          jsonDecode(File('fixtures/audio/index.json').readAsStringSync())
              as Map<String, dynamic>;
      expect([
        for (final e
            in (index['fixtures'] as List).cast<Map<String, dynamic>>())
          e['fixtureId'],
      ], _syntheticIds);
    });

    test('dışa aktarım üç kümeyi EKSİKSİZ eşler', () {
      final g = buildGolden();
      final real =
          (g.manifest['contracts'] as Map<String, dynamic>)['real'] as List;
      final synthetic = (g.manifest['synth8'] as List)
          .cast<Map<String, dynamic>>();
      final indexNames =
          ((g.manifest['contracts'] as Map<String, dynamic>)['indexNames']
                  as List)
              .cast<String>();
      expect(real.length, 44);
      expect([for (final s in synthetic) s['id']], _syntheticIds);
      expect(indexNames, _syntheticIds);
      // Her gerçek sözleşme diskteki JSON'un SHA-256'sına bağlı ve WAV yoksa İSİMLİ skipped.
      for (final r in real.cast<Map<String, dynamic>>()) {
        final bytes = File(
          'fixtures/audio-real/${r['file']}',
        ).readAsBytesSync();
        expect(r['sha256'], sha256Hex(bytes), reason: '${r['file']}');
        final wavPresent = File(
          'fixtures/audio-real/${r['audio']}',
        ).existsSync();
        expect(
          r['status'],
          wavPresent ? 'contract-only:wav-present' : 'skipped:wav-absent',
          reason: '${r['file']}',
        );
      }
    });
  });

  group('SHA-256 (saf Dart) bilinen vektörler', () {
    test('boş, "abc" ve çok bloklu', () {
      expect(
        sha256Hex(const <int>[]),
        'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855',
      );
      expect(
        sha256Hex(utf8.encode('abc')),
        'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad',
      );
      expect(
        sha256Hex(
          utf8.encode(
            'abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq',
          ),
        ),
        '248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1',
      );
    });
  });

  // Her üretim ≈10–15 sn (saf Dart SHA-256 + YIN ölçümü); yavaş CI makinesinde
  // varsayılan 30 sn sınırı yetmeyebilir.
  group('belirlenimcilik (Dart ↔ Dart 0 fark)', () {
    test('iki ardışık üretim bayt bayt aynı', () {
      // `fresh: true` önbelleği atlar: iki BAĞIMSIZ üretim (aynı nesne değil).
      final a = buildGolden(fresh: true);
      final b = buildGolden(fresh: true);
      expect(identical(a, b), isFalse);
      expect(a.files.keys.toList()..sort(), b.files.keys.toList()..sort());
      for (final k in a.files.keys) {
        expect(sha256Hex(a.files[k]!), sha256Hex(b.files[k]!), reason: k);
      }
      expect(jsonEncode(a.manifest), jsonEncode(b.manifest));
    });

    test('commit\'li altın küme: aynı platformda yeniden üretimle SHA eşit', () {
      final manifestFile = File('rust/parity/golden/manifest.json');
      expect(
        manifestFile.existsSync(),
        isTrue,
        reason: 'altın küme commit\'li olmalı',
      );
      final committed =
          jsonDecode(manifestFile.readAsStringSync()) as Map<String, dynamic>;
      final gen = committed['generator'] as Map<String, dynamic>;
      final g = buildGolden();
      final samePlatform =
          gen['os'] == Platform.operatingSystem && gen['arch'] == hostArch();
      // Her koşulda: dosya adları ve örnek sayıları eşit (platform farkı değer
      // üretmez, yapı üretir).
      // R3-0: onset i16 girdileri `files` (f64) listesinde değil, `onset.inputs` altında.
      final onsetFiles = [
        for (final i
            in ((committed['onset'] as Map<String, dynamic>)['inputs'] as List)
                .cast<Map<String, dynamic>>())
          if (i['kind'] == 'file') i,
      ];
      // R4 dilim 1: tuner i16 girdileri `tuner.inputs` altında.
      final tunerFiles = [
        for (final i
            in ((committed['tuner'] as Map<String, dynamic>)['inputs'] as List)
                .cast<Map<String, dynamic>>())
          if (i['kind'] == 'file') i,
      ];
      final listed = [
        for (final f
            in (committed['files'] as List).cast<Map<String, dynamic>>())
          f['path'] as String,
        for (final i in onsetFiles) i['file'] as String,
        for (final i in tunerFiles) i['file'] as String,
      ]..sort();
      expect(g.files.keys.toList()..sort(), listed);
      if (!samePlatform) {
        // Platformlar arası SAYISAL fark Rust tarafı harness ve CI `--check
        // --report` ile ölçülür (M2); burada yalnız yapı denetlenir.
        markTestSkipped(
          'platform ${gen['os']}/${gen['arch']} ≠ burası: '
          'bayt eşitliği ölçülmez (M2 raporu CI günlüğünde)',
        );
        return;
      }
      for (final (path, sha) in [
        for (final f
            in (committed['files'] as List).cast<Map<String, dynamic>>())
          (f['path'] as String, f['sha256'] as String),
        for (final i in onsetFiles)
          (i['file'] as String, i['sha256File'] as String),
        for (final i in tunerFiles)
          (i['file'] as String, i['sha256File'] as String),
      ]) {
        expect(sha256Hex(g.files[path]!), sha, reason: path);
        final onDisk = File('rust/parity/golden/$path').readAsBytesSync();
        expect(
          Uint8List.fromList(onDisk),
          g.files[path],
          reason: '$path diskte bayat',
        );
      }
    });

    test('altın küme boyutu ≤ 4 MB (Yönetim yanıtı md.5)', () {
      var total = 0;
      for (final f in Directory(
        'rust/parity/golden',
      ).listSync(recursive: true)) {
        if (f is File) total += f.lengthSync();
      }
      expect(total, lessThanOrEqualTo(4 * 1024 * 1024), reason: '$total bayt');
    });
  });
}
