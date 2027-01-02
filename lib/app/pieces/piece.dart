/// A free or own piece of the piece library, as stored in a course file.
library;

/// The courses that have pieces. The name is the value in the stored file.
enum PieceCourse { guitar, piano, voice, ukulele, bass, violin, flute, rhythm }

/// Levels run from [pieceLowestLevel] to [pieceHighestLevel] in every course.
const int pieceLowestLevel = 1;
const int pieceHighestLevel = 4;

enum PieceKind {
  own('own'),
  publicDomain('public-domain');

  const PieceKind(this.stored);

  /// The value in the stored file.
  final String stored;
}

/// One outside source that a proof may cite.
final class PieceSource {
  const PieceSource({
    required this.id,
    required this.link,
    required this.shows,
    required this.about,
  });

  /// Throws a [FormatException] when the entry is not a map, a text is
  /// missing or `about` is not a list of texts.
  factory PieceSource.fromJson(String id, Object? json) {
    if (json is! Map<String, dynamic>) {
      throw FormatException('$id: the source is not a map');
    }
    final about = json['about'] ?? const <Object?>[];
    if (about is! List || about.any((e) => e is! String)) {
      throw FormatException('$id: about is not a list of texts');
    }
    return PieceSource(
      id: id,
      link: _text(json, 'link', id),
      shows: _text(json, 'shows', id),
      about: Set.unmodifiable(about.cast<String>()),
    );
  }

  final String id;
  final String link;

  /// What the source proves: `notes` or `dates`.
  final String shows;

  /// Titles and people the source is about.
  final Set<String> about;
}

/// The stored reasons why a piece is free to use. Every field may be missing
/// in a file; `licenceFaults` says what that means.
final class LicenceProof {
  const LicenceProof({
    this.composer,
    this.composerDied,
    this.date,
    this.whyFree,
    this.arrangement,
    this.firstPrint,
    this.sources = const [],
  });

  factory LicenceProof.fromJson(Map<String, dynamic> json) {
    String? text(String key) {
      final value = json[key];
      return value is String && value.trim().isNotEmpty ? value : null;
    }

    final died = json['composerDied'];
    final printed = json['firstPrint'];
    final sources = json['sources'];
    return LicenceProof(
      composer: text('composer'),
      composerDied: died is int || (died is String && died.trim().isNotEmpty)
          ? died
          : null,
      date: text('date'),
      whyFree: text('whyFree'),
      arrangement: text('arrangement'),
      firstPrint: printed is int ? printed : null,
      sources: sources is List
          ? List.unmodifiable(sources.whereType<String>())
          : const [],
    );
  }

  final String? composer;

  /// A year, or a word such as `unknown`.
  final Object? composerDied;
  final String? date;
  final String? whyFree;
  final String? arrangement;

  /// A year by which a tune without a known composer was in print.
  final int? firstPrint;
  final List<String> sources;
}

final class Piece {
  const Piece({
    required this.id,
    required this.course,
    required this.level,
    required this.kind,
    required this.title,
    required this.meter,
    required this.tempo,
    required this.notes,
    this.titleTr,
    this.lowerLine,
    this.pickup = false,
    this.proof,
  });

  /// Throws a [FormatException] when a field the library needs is missing or
  /// wrong. A missing [proof] is not a format fault.
  factory Piece.fromJson(Map<String, dynamic> json) {
    final id = _text(json, 'id', '?');
    final courseName = _text(json, 'course', id);
    final course = PieceCourse.values.asNameMap()[courseName];
    if (course == null) {
      throw FormatException('$id: unknown course $courseName');
    }
    final level = json['level'];
    if (level is! int ||
        level < pieceLowestLevel ||
        level > pieceHighestLevel) {
      throw FormatException('$id: level must be 1 to 4');
    }
    final kindName = _text(json, 'kind', id);
    final kind = PieceKind.values
        .where((k) => k.stored == kindName)
        .firstOrNull;
    if (kind == null) throw FormatException('$id: unknown kind $kindName');
    final tempo = json['tempo'];
    if (tempo is! int || tempo <= 0) throw FormatException('$id: no tempo');
    final proof = json['proof'];
    // An own piece has a name in both languages: {"en": ..., "tr": ...}.
    final title = json['title'];
    final name = title is Map<String, dynamic> ? title : null;
    return Piece(
      id: id,
      course: course,
      level: level,
      kind: kind,
      title: name == null ? _text(json, 'title', id) : _text(name, 'en', id),
      titleTr: name == null ? null : _text(name, 'tr', id),
      meter: _text(json, 'meter', id),
      tempo: tempo,
      notes: _text(json, 'notes', id),
      lowerLine: json['lowerLine'] == null
          ? null
          : _text(json, 'lowerLine', id),
      pickup: json['pickup'] == true,
      proof: proof is Map<String, dynamic>
          ? LicenceProof.fromJson(proof)
          : null,
    );
  }

  final String id;
  final PieceCourse course;
  final int level;
  final PieceKind kind;
  final String title;

  /// The Turkish name of an own piece; older works keep [title].
  final String? titleTr;
  final String meter;

  /// Quarter notes per minute.
  final int tempo;
  final String notes;

  /// The left hand line of a piano piece.
  final String? lowerLine;

  /// Whether the first bar is shorter than the meter.
  final bool pickup;
  final LicenceProof? proof;
}

String _text(Map<String, dynamic> json, String key, String owner) {
  final value = json[key];
  if (value is String && value.trim().isNotEmpty) return value;
  throw FormatException('$owner: missing $key');
}
