// OST-009 düzeneği — manifest (kayıt sözleşmesi) okuyucu ve doğrulayıcı.
//
// Bir manifest, depo DIŞINDAKİ ses dosyalarını ve her dosyadaki olayları
// (akort | nota | ritim | referans-ton) tarif eder. Sesin kendisi depoya girmez;
// manifest yalnız JSON'dur. Şema örneği: `fixtures/audio-real/ost009/_ornek.json`
// (SAHTE değerler, ses yok).
//
// Hatalar sessizce geçilmez: eksik dosya, SHA uyuşmazlığı, biçim hatası ve
// "hiçbir şey işlenmedi" özel istisnalarla fırlatılır; çalıştırıcı bunları
// çıkış ≠ 0 ile bildirir.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'sha256.dart';

const String kManifestSchema = 'ost009-manifest/1';

/// Manifest ya da sözleşme biçimi hatası.
class ManifestException implements Exception {
  ManifestException(this.message);
  final String message;
  @override
  String toString() => 'ManifestException: $message';
}

/// Manifestte adı geçen ses dosyası yok.
class MissingRecordingException extends ManifestException {
  MissingRecordingException(this.recordingId, this.path)
    : super('ses dosyası yok: kayıt=$recordingId yol=$path');
  final String recordingId, path;
}

/// Dosyanın SHA-256 özeti manifestteki değerle uyuşmuyor.
class Sha256MismatchException extends ManifestException {
  Sha256MismatchException(this.recordingId, this.expected, this.actual)
    : super(
        'SHA-256 uyuşmuyor: kayıt=$recordingId beklenen=$expected bulunan=$actual',
      );
  final String recordingId, expected, actual;
}

/// Koşu sonunda işlenen kayıt/olay yok ("0 işlendi" sessiz geçmez).
class NothingProcessedException extends ManifestException {
  NothingProcessedException(String detail) : super('0 işlendi: $detail');
}

enum EventType {
  tuning('akort'),
  note('nota'),
  rhythm('ritim'),
  referenceTone('referans-ton');

  const EventType(this.tag);
  final String tag;

  static EventType parse(String tag) {
    for (final t in values) {
      if (t.tag == tag) return t;
    }
    throw ManifestException(
      'bilinmeyen olay türü "$tag" (akort|nota|ritim|referans-ton)',
    );
  }
}

/// Hücre anahtarı: cihaz × enstrüman × ortam.
final class CellKey implements Comparable<CellKey> {
  const CellKey(this.device, this.instrument, this.environment);
  final String device, instrument, environment;

  @override
  int compareTo(CellKey o) {
    final a = '$device|$instrument|$environment';
    final b = '${o.device}|${o.instrument}|${o.environment}';
    return a.compareTo(b);
  }

  @override
  bool operator ==(Object other) =>
      other is CellKey &&
      other.device == device &&
      other.instrument == instrument &&
      other.environment == environment;

  @override
  int get hashCode => Object.hash(device, instrument, environment);

  @override
  String toString() => '$device × $instrument × $environment';
}

final class ManifestSource {
  const ManifestSource({
    required this.name,
    required this.license,
    required this.url,
    this.attribution,
  });
  final String name, license, url;
  final String? attribution;
}

final class ManifestEvent {
  const ManifestEvent({
    required this.id,
    required this.type,
    this.targetMidi,
    this.stringIndex,
    this.refCents,
    this.refF0Hz,
    this.annotatedMidi,
    this.refOnsetMs,
    this.ringMs,
    this.refMethod,
    this.durationMs,
  });

  final String id;
  final EventType type;

  /// Hedef MIDI (akort: tel; nota: beklenen nota).
  final int? targetMidi;

  /// Akort ön ayarındaki tel sırası (0 = en pest tel).
  final int? stringIndex;

  /// Harici cihazın okuduğu cent (hedefe göre; + = tiz). Akort olayı.
  final double? refCents;

  /// Bilinen frekans (referans-ton), Hz.
  final double? refF0Hz;

  /// Etiketin kesirli MIDI'si (nota; eski kapı tekrarı ve cent hatası için).
  final double? annotatedMidi;

  /// Referans onset, ms (kayıt başından).
  final double? refOnsetMs;

  /// Akort için tınlama süresi sınırı, ms.
  final int? ringMs;

  /// Notanın etiket süresi, ms (pencere kısıtı için).
  final int? durationMs;

  /// Referans yöntemi (onset için bağımsız yöntem adı; Ostinato dedektörü OLAMAZ).
  final String? refMethod;

  /// Akort referansı, hedefe göre cent: doğrudan `refCents`, yoksa `refF0Hz`.
  double? effectiveRefCents(double Function(int midi) midiToHz) {
    if (refCents != null) return refCents;
    final f = refF0Hz, m = targetMidi;
    if (f == null || m == null) return null;
    return 1200 * math.log(f / midiToHz(m)) / math.ln2;
  }
}

final class ManifestRecording {
  const ManifestRecording({
    required this.id,
    required this.path,
    required this.sha256,
    required this.source,
    required this.cell,
    required this.events,
    this.player,
    this.silenceStartMs,
    this.silenceEndMs,
    this.onsetRegions = const [],
    this.annotator,
    this.note,
  });

  final String id;

  /// Mutlak yol ya da manifestin `root` alanına göre bağıl yol (depo DIŞI).
  final String path;
  final String sha256;
  final ManifestSource source;
  final CellKey cell;
  final List<ManifestEvent> events;

  /// Çalan kodu (`P1`…); kişi adı YOK.
  final String? player;

  /// S bölümü (sessizlik) aralığı; oda tabanı buradan.
  final double? silenceStartMs, silenceEndMs;

  /// Onset ölçüm bölgeleri [başlangıç ms, bitiş ms]; boşsa tüm dosya.
  final List<(double, double)> onsetRegions;
  final String? annotator, note;
}

final class Manifest {
  const Manifest({required this.root, required this.recordings});
  final String? root;
  final List<ManifestRecording> recordings;

  String resolve(ManifestRecording r) {
    if (r.path.startsWith('/') || root == null) return r.path;
    return '$root/${r.path}';
  }

  /// JSON metninden manifest kurar; biçim hatasında [ManifestException].
  static Manifest parse(String jsonText) {
    final Object? decoded;
    try {
      decoded = jsonDecode(jsonText);
    } on FormatException catch (e) {
      throw ManifestException('JSON okunamadı: ${e.message}');
    }
    if (decoded is! Map<String, dynamic>) {
      throw ManifestException('kök bir nesne olmalı');
    }
    if (decoded['schema'] != kManifestSchema) {
      throw ManifestException(
        'schema "$kManifestSchema" olmalı (bulunan: ${decoded['schema']})',
      );
    }
    final recs = decoded['recordings'];
    if (recs is! List) throw ManifestException('recordings bir liste olmalı');
    final ids = <String>{};
    final out = <ManifestRecording>[];
    for (final r in recs) {
      if (r is! Map<String, dynamic>) {
        throw ManifestException('recordings öğesi nesne olmalı');
      }
      final rec = _recording(r);
      if (!ids.add(rec.id)) {
        throw ManifestException('yinelenen kayıt kimliği: ${rec.id}');
      }
      out.add(rec);
    }
    return Manifest(root: decoded['root'] as String?, recordings: out);
  }

  static Manifest readFile(String path) {
    final f = File(path);
    if (!f.existsSync()) throw ManifestException('manifest dosyası yok: $path');
    return parse(f.readAsStringSync());
  }

  /// Her ses dosyasının varlığını ve SHA-256'sını doğrular. İlk hatada
  /// fırlatır (eksik dosya → [MissingRecordingException]; özet farkı →
  /// [Sha256MismatchException]). [skipSha] yalnız sentetik test içindir.
  void verifyFiles({bool skipSha = false}) {
    final hashed =
        <String, String>{}; // aynı yol (alış blokları) bir kez özetlenir
    for (final r in recordings) {
      final p = resolve(r);
      if (!File(p).existsSync()) throw MissingRecordingException(r.id, p);
      if (skipSha) continue;
      final actual = hashed[p] ??= sha256OfFile(p);
      if (actual != r.sha256.toLowerCase()) {
        throw Sha256MismatchException(r.id, r.sha256, actual);
      }
    }
  }
}

ManifestRecording _recording(Map<String, dynamic> m) {
  String req(Map<String, dynamic> x, String k, String where) {
    final v = x[k];
    if (v is! String || v.isEmpty) {
      throw ManifestException('$where: "$k" metin olmalı ve boş olmamalı');
    }
    return v;
  }

  final id = req(m, 'id', 'kayıt');
  final sha = req(m, 'sha256', 'kayıt $id');
  if (!RegExp(r'^[0-9a-fA-F]{64}$').hasMatch(sha)) {
    throw ManifestException('kayıt $id: sha256 64 onaltılık hane olmalı');
  }
  final src = m['source'];
  final cell = m['cell'];
  if (src is! Map<String, dynamic>) {
    throw ManifestException('kayıt $id: source nesne olmalı');
  }
  if (cell is! Map<String, dynamic>) {
    throw ManifestException('kayıt $id: cell nesne olmalı');
  }
  final events = m['events'];
  if (events is! List) {
    throw ManifestException('kayıt $id: events liste olmalı');
  }
  final silence = m['silence'];
  double? s0, s1;
  if (silence != null) {
    if (silence is! Map<String, dynamic>) {
      throw ManifestException('kayıt $id: silence nesne olmalı');
    }
    s0 = (silence['startMs'] as num?)?.toDouble();
    s1 = (silence['endMs'] as num?)?.toDouble();
    if (s0 == null || s1 == null || s1 <= s0) {
      throw ManifestException('kayıt $id: silence startMs < endMs olmalı');
    }
  }
  final regions = <(double, double)>[];
  for (final r in (m['onsetRegions'] as List? ?? const [])) {
    if (r is! List || r.length != 2 || r[0] is! num || r[1] is! num) {
      throw ManifestException(
        'kayıt $id: onsetRegions [başlangıç, bitiş] olmalı',
      );
    }
    regions.add(((r[0] as num).toDouble(), (r[1] as num).toDouble()));
  }
  final evIds = <String>{};
  final evs = <ManifestEvent>[];
  for (final e in events) {
    if (e is! Map<String, dynamic>) {
      throw ManifestException('kayıt $id: events öğesi nesne olmalı');
    }
    final ev = _event(e, id);
    if (!evIds.add(ev.id)) {
      throw ManifestException('kayıt $id: yinelenen olay kimliği ${ev.id}');
    }
    evs.add(ev);
  }
  return ManifestRecording(
    id: id,
    path: req(m, 'path', 'kayıt $id'),
    sha256: sha.toLowerCase(),
    source: ManifestSource(
      name: req(src, 'name', 'kayıt $id source'),
      license: req(src, 'license', 'kayıt $id source'),
      url: req(src, 'url', 'kayıt $id source'),
      attribution: src['attribution'] as String?,
    ),
    cell: CellKey(
      req(cell, 'device', 'kayıt $id cell'),
      req(cell, 'instrument', 'kayıt $id cell'),
      req(cell, 'environment', 'kayıt $id cell'),
    ),
    events: evs,
    player: m['player'] as String?,
    silenceStartMs: s0,
    silenceEndMs: s1,
    onsetRegions: regions,
    annotator: m['annotator'] as String?,
    note: m['note'] as String?,
  );
}

ManifestEvent _event(Map<String, dynamic> e, String recId) {
  final id = e['id'];
  if (id is! String || id.isEmpty) {
    throw ManifestException('kayıt $recId: olay "id" gerekli');
  }
  final type = EventType.parse(e['type'] as String? ?? '');
  double? d(String k) => (e[k] as num?)?.toDouble();
  int? i(String k) => (e[k] as num?)?.toInt();
  final ev = ManifestEvent(
    id: id,
    type: type,
    targetMidi: i('targetMidi'),
    stringIndex: i('string'),
    refCents: d('refCents'),
    refF0Hz: d('refF0Hz'),
    annotatedMidi: d('annotatedMidi'),
    refOnsetMs: d('refOnsetMs'),
    ringMs: i('ringMs'),
    durationMs: i('durationMs'),
    refMethod: e['refMethod'] as String?,
  );
  final where = 'kayıt $recId olay $id';
  switch (type) {
    case EventType.tuning:
    case EventType.referenceTone:
      if (ev.refOnsetMs == null) {
        throw ManifestException('$where: ${type.tag} için refOnsetMs gerekli');
      }
      if (ev.refCents == null &&
          (ev.refF0Hz == null || ev.targetMidi == null)) {
        throw ManifestException(
          '$where: refCents ya da (refF0Hz + targetMidi) gerekli',
        );
      }
    case EventType.note:
      if (ev.refOnsetMs == null || ev.targetMidi == null) {
        throw ManifestException(
          '$where: nota için refOnsetMs ve targetMidi gerekli',
        );
      }
    case EventType.rhythm:
      if (ev.refOnsetMs == null) {
        throw ManifestException('$where: ritim için refOnsetMs gerekli');
      }
  }
  return ev;
}
