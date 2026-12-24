// OST-009 ÇALIŞTIRICI — ölçüm düzeneğini manifeste uygular. ELLE KOŞULUR,
// CI'ın `flutter test` koşusuna GİRMEZ (tool/ altındadır):
//
//   OST009_MANIFEST=<manifest.json> OST009_OUT=<çıktı dizini, depo DIŞI> \
//   [OST009_MODE=urun|k6] [OST009_MAX_NOTES=<n>] [OST009_LABEL=<etiket>] \
//   [OST009_TITLE=<başlık>] [OST009_GATE_CONFIG=<yol>] [OST009_RUN=<koşu adı>] \
//     flutter test tool/ost009/ost009_run_test.dart
//
// Neden `flutter test`: ürün yolu `tunings.dart` → `ui_copy.dart` →
// `package:flutter/widgets.dart` içe aktarır, `dart run` yetmez
// (tool/ux_05b_render_evidence_test.dart kalıbı). `test()` (testWidgets değil):
// sahte zaman yok; Timeout.none; IO beklemesi duvar saatine bağlanmaz.
//
// Çıkış ≠ 0: eksik ses dosyası, SHA-256 uyuşmazlığı, "0 işlendi", hatalı olay,
// ya da ayar eksikliği. Yol argümanları ortam değişkeniyle verilir; hiçbir şey
// bu dizinden okunmaz/yazılmaz.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import '../audio_fixture_io.dart';
import 'aggregate.dart';
import 'engine.dart';
import 'engine_identity.dart';
import 'evaluate.dart';
import 'gate_replay.dart';
import 'manifest.dart';
import 'report.dart';
import 'run.dart';

const String _defaultLabel = 'ÖN · görülmüş veri · cihaz değil';

String _env(String key, {String? or}) {
  final v = Platform.environment[key];
  if (v != null && v.isNotEmpty) return v;
  if (or != null) return or;
  throw StateError(
    'ortam değişkeni eksik: $key (kullanım: dosya başlığındaki komut)',
  );
}

Audio _loadWav(String path) {
  final wav = PcmWav.readFile(path);
  return Audio(Float64List.fromList(wav.toMono()), wav.sampleRate);
}

void main() {
  test('OST-009 düzenek koşusu', () {
    final manifestPath = _env('OST009_MANIFEST');
    final outDir = Directory(_env('OST009_OUT')).absolute.path;
    final repo = Directory.current.absolute.path;
    if (outDir == repo || outDir.startsWith('$repo/')) {
      throw StateError('çıktı dizini depo DIŞINDA olmalı: $outDir');
    }
    final mode = _env('OST009_MODE', or: 'urun');
    final label = _env('OST009_LABEL', or: _defaultLabel);
    final title = _env('OST009_TITLE', or: 'OST-009 ön ölçüm');
    final maxNotes = int.parse(_env('OST009_MAX_NOTES', or: '0'));
    Directory(outDir).createSync(recursive: true);

    final manifest = Manifest.readFile(manifestPath);
    manifest.verifyFiles(); // eksik dosya / SHA farkı → istisna → çıkış ≠ 0
    Audio load(ManifestRecording r) => _loadWav(manifest.resolve(r));

    final attribution = <String>{
      for (final r in manifest.recordings)
        '${r.source.name} · ${r.source.license} · ${r.source.url}'
            '${r.source.attribution == null ? '' : ' · ${r.source.attribution}'}',
    }.toList()..sort();

    if (mode == 'k6') {
      final gatePath = _env(
        'OST009_GATE_CONFIG',
        or: 'config/guitar-single-note-gate.v1.json',
      );
      final config = gateConfigFromJson(
        jsonDecode(File(gatePath).readAsStringSync()) as Map<String, dynamic>,
      );
      final r = runGateReplay(manifest, loadAudio: load, config: config);
      final hold = r.splitStats({'02', '03'});
      final dev = r.splitStats({'00', '01'});
      final js = <String, Object?>{
        'schema': 'ost009-k6/1',
        'etiket': label,
        'aday': r.candidates,
        'kabul': r.accepted,
        'atlanan_pencere': r.skipped,
        'medyan_cent': r.medianCents,
        'p90_cent': r.p90Cents,
        'holdout_02_03': {
          'aday': hold.candidates,
          'kabul': hold.accepted,
          'medyan_cent': hold.median,
          'p90_cent': hold.p90,
        },
        'gelistirme_00_01': {
          'aday': dev.candidates,
          'kabul': dev.accepted,
          'medyan_cent': dev.median,
          'p90_cent': dev.p90,
        },
        'oyuncu': {
          for (final p in r.players.values)
            p.player: {
              'aday': p.candidates,
              'eslesme': p.match,
              'farkli_nota': p.differentNote,
              'karar_yok': p.noVerdict,
              'nedenler': p.reasons,
            },
        },
        'eski_kanit': {
          'dosya':
              'docs/evidence/production-line/guitar-single-note-gate-2026-09-26.json',
          'holdout_kabul': '47/49',
          'medyan_cent': 1.869,
          'p90_cent': 4.637,
        },
      };
      File(
        '$outDir/k6.json',
      ).writeAsStringSync(const JsonEncoder.withIndent('  ').convert(js));
      stdout.writeln(
        'K6 tekrarı holdout(02,03): kabul ${hold.accepted}/${hold.candidates} · '
        'medyan ${hold.median.toStringAsFixed(3)} c · p90 ${hold.p90.toStringAsFixed(3)} c '
        '(eski kanıt: 47/49 · 1,869 c · 4,637 c) · '
        'geliştirme(00,01): ${dev.accepted}/${dev.candidates} · '
        'medyan ${dev.median.toStringAsFixed(3)} c · p90 ${dev.p90.toStringAsFixed(3)} c '
        '(eski kanıt: 22/38 · 3,30 c · 7,88 c)',
      );
      return;
    }

    if (mode != 'urun') {
      throw StateError('OST009_MODE urun|k6 olmalı: $mode');
    }
    final obsPath = _env(
      'OST009_OBS_CONFIG',
      or: 'assets/config/guitar-observation.v2.json',
    );
    final obs = GuitarObservationConfig.fromJson(
      jsonDecode(File(obsPath).readAsStringSync()) as Map<String, dynamic>,
    );
    final engine = engineIdentity();
    final out = runEvaluation(
      manifest,
      loadAudio: load,
      observationConfig: obs,
      maxNotesPerRecording: maxNotes,
    );
    // O2-068: sayı, onu üreten motora aittir (engine_identity.dart).
    if (engineIdentity() != engine) {
      throw StateError('motor dosyası koşu sürerken değişti; yeniden ölç');
    }
    final phones = _env('OST009_PHONES', or: '');
    final sessions = _env('OST009_SESSIONS', or: '');
    final result = {
      ...aggregate(out, label: label),
      'ad': _env('OST009_RUN', or: outDir.split('/').last),
      'motor': engine,
      // Yalnız gerçek telefon kaydında: "C1=old iPhone;C2=mid-range Android"
      // (ön kayıt §2, §7.2 sınıfı) ve oturum sayısı (plan §4). Bunlar yoksa
      // karar C1/C2/C3 hücresini kabul etmez.
      if (phones.isNotEmpty)
        'telefon': {
          for (final p in phones.split(';'))
            p.split('=').first.trim(): p.split('=').skip(1).join('=').trim(),
        },
      if (sessions.isNotEmpty) 'oturum': int.parse(sessions),
    };
    File(
      '$outDir/sonuc.json',
    ).writeAsStringSync(const JsonEncoder.withIndent('  ').convert(result));
    File('$outDir/sonuc.md').writeAsStringSync(
      renderMarkdown(result, title: title, attribution: attribution),
    );
    // Olay düzeyi döküm (yalnız sayı/etiket; ses yok): "duyulamadı" gibi
    // toplu oranları komşu aralığı, neden ve kayıt bazında ayrıştırmak için.
    File('$outDir/olaylar.json').writeAsStringSync(
      jsonEncode({
        'schema': 'ost009-olaylar/1',
        'etiket': label,
        'nota': [
          for (final n in out.notes)
            {
              'kayit': n.recordingId,
              'olay': n.eventId,
              'hedef': n.targetMidi,
              'karar': n.mark.name,
              'neden': n.reasonName,
              'onceki_ms': n.prevGapMs,
              'sonraki_ms': n.nextGapMs,
              'izole': n.isolated,
              'yanlis_hedef': {
                for (final e in n.wrong.entries) '${e.key}': e.value.name,
              },
              'gozlem_midi': n.observedMidi,
              'gozlem_neden': n.observationReason,
            },
        ],
        'akort': [
          for (final t in out.tuning)
            {
              'kayit': t.recordingId,
              'olay': t.eventId,
              'tur': t.type.name,
              'ref_cent': t.refCents,
              'guvenli': t.safe,
              'okuma': t.readoutKind?.name,
              'okuma_cent': t.readoutCents,
              'tel_dogru': t.stringRight,
              'yon': t.direction?.name,
              'ret_nedeni': t.endKind,
              'ilk_guvenli_ms': t.firstSafeMs,
            },
        ],
      }),
    );
    stdout.writeln(
      'işlenen kayıt ${out.processedRecordings} · olay ${out.processedEvents} · '
      'atlanan ${out.skipped.length} · hatalı ${out.failed.length} → $outDir',
    );
    if (out.failed.isNotEmpty) {
      throw StateError(
        'hatalı olay var (${out.failed.length}); ilki: ${out.failed.first}',
      );
    }
  }, timeout: Timeout.none);
}
