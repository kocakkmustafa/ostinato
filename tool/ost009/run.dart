// OST-009 düzeneği — manifestin tüm kayıtlarını değerlendirir.
//
// Dosya okuma [loadAudio] üzerinden (CLI: 16-bit PCM WAV; test: sentetik).
// Sessiz geçiş yok: eksik dosya ve SHA farkı [Manifest.verifyFiles]ta fırlar;
// olay hataları adıyla `failed`e, atlananlar adıyla `skipped`e yazılır; hiç
// olay işlenmediyse [NothingProcessedException] fırlar.
import 'dart:typed_data';

import 'aggregate.dart';
import 'engine.dart';
import 'evaluate.dart';
import 'manifest.dart';

typedef AudioLoader = Audio Function(ManifestRecording rec);

/// [maxNotesPerRecording] > 0 ise nota olayları kayıt başına en çok bu kadar,
/// eşit aralıklı (deterministik) seçilir; 0 = hepsi.
EvalOutput runEvaluation(
  Manifest manifest, {
  required AudioLoader loadAudio,
  EngineFn engine = productEngine,
  required GuitarObservationConfig observationConfig,
  int maxNotesPerRecording = 0,
}) {
  final out = EvalOutput();
  for (final rec in manifest.recordings) {
    out.recordings[rec.id] = rec;
    final audio = loadAudio(rec);
    final floor = roomFloorFor(
      audio,
      silenceStartMs: rec.silenceStartMs,
      silenceEndMs: rec.silenceEndMs,
    );
    Float64List? filtered;
    Float64List filteredAudio() => filtered ??= practiceFiltered(audio);

    final hasNotes = rec.events.any(
      (e) => e.type == EventType.note || e.type == EventType.rhythm,
    );
    if (hasNotes) {
      try {
        out.onsets[rec.id] = evaluateRecordingOnsets(
          audio,
          filteredAudio(),
          rec,
          engine,
        );
      } on Object catch (e) {
        out.failed.add((recording: rec.id, event: '*onset*', error: '$e'));
      }
    }

    final noteEvents = [
      for (final e in rec.events)
        if (e.type == EventType.note) e,
    ];
    final picked = _pick(noteEvents, maxNotesPerRecording);

    for (final ev in rec.events) {
      try {
        switch (ev.type) {
          case EventType.tuning:
          case EventType.referenceTone:
            out.tuning.add(evaluateTuningEvent(audio, floor, rec, ev, engine));
          case EventType.note:
            if (!picked.contains(ev.id)) continue;
            out.notes.add(
              evaluateNoteEvent(
                audio,
                filteredAudio(),
                floor,
                rec,
                ev,
                engine,
                observationConfig: observationConfig,
              ),
            );
          case EventType.rhythm:
            break; // yalnız onset ölçümüne girer
        }
      } on SkipEvent catch (e) {
        out.skipped.add((recording: rec.id, event: ev.id, reason: e.reason));
      } on Object catch (e) {
        out.failed.add((recording: rec.id, event: ev.id, error: '$e'));
      }
    }
  }
  if (out.processedEvents == 0 && out.onsets.isEmpty) {
    throw NothingProcessedException(
      '${manifest.recordings.length} kayıt, işlenen olay 0 '
      '(atlanan ${out.skipped.length}, hatalı ${out.failed.length})',
    );
  }
  return out;
}

Set<String> _pick(List<ManifestEvent> notes, int max) {
  if (max <= 0 || notes.length <= max) return {for (final n in notes) n.id};
  final out = <String>{};
  for (var i = 0; i < max; i++) {
    out.add(notes[(i * notes.length / max).floor()].id);
  }
  return out;
}
