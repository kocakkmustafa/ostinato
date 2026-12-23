import 'dart:math';

import 'practice_outcome.dart';

/// O2-085-T1: one real, whole attempt at a lesson, kept as one unit. It holds
/// note counts, not percentages, so that this side and the merge
/// (`rust/src/sync/merge.rs`) compare the same whole numbers.
final class BestAttempt implements Comparable<BestAttempt> {
  const BestAttempt({
    required this.criteria,
    required this.passed,
    required this.bpm,
    required this.correct,
    required this.different,
    required this.unheard,
    required this.at,
  });

  /// The attempt of a finished run, or null when the run is not one: stopped,
  /// looped or waited runs and runs without notes are practice only. Nor is a
  /// run that was hardly heard (O2-070): by its count of correct notes it could
  /// stand above a run that was really measured.
  static BestAttempt? of(PracticeRunSummary s, DateTime at) =>
      !s.gate.eligible || s.total == 0 || s.verdictWithheld
      ? null
      : BestAttempt(
          criteria: practiceCriteriaVersion,
          passed: s.gate.passed,
          bpm: s.bpm,
          correct: s.correct,
          different: s.different,
          // Notes that were not judged are no success either: the share that
          // was heard is the one the result showed.
          unheard: s.unheard + s.notJudged,
          at: DateTime.fromMillisecondsSinceEpoch(
            at.millisecondsSinceEpoch,
            isUtc: true,
          ),
        );

  /// The [practiceCriteriaVersion] the attempt was judged with.
  final int criteria;
  final bool passed;
  final int bpm;

  /// Notes.
  final int correct, different, unheard;

  /// UTC, whole milliseconds.
  final DateTime at;

  int get decided => correct + different;
  int get total => decided + unheard;

  /// The better attempt is the greater one. Passed beats not passed. Among
  /// passed ones: tempo, accuracy, heard share; among the others: correct of
  /// all notes, heard share, tempo. Then more notes, then the earlier one.
  /// Only for attempts with the same [criteria].
  @override
  int compareTo(BestAttempt other) {
    int share(int n, int of, int n2, int of2) => of == 0 || of2 == 0
        ? (of == 0 ? 0 : n).compareTo(of2 == 0 ? 0 : n2)
        : (n * of2).compareTo(n2 * of);
    final tempo = bpm.compareTo(other.bpm);
    final heard = share(decided, total, other.decided, other.total);
    final order = [
      (passed ? 1 : 0).compareTo(other.passed ? 1 : 0),
      if (passed) ...[
        tempo,
        share(correct, decided, other.correct, other.decided),
        heard,
      ] else ...[
        share(correct, total, other.correct, other.total),
        heard,
        tempo,
      ],
      total.compareTo(other.total),
      other.at.millisecondsSinceEpoch.compareTo(at.millisecondsSinceEpoch),
    ];
    return order.firstWhere((c) => c != 0, orElse: () => 0);
  }

  /// [bests] with [next] folded in: one entry per criteria version, in order.
  static List<BestAttempt> fold(List<BestAttempt> bests, BestAttempt next) {
    final byCriteria = {for (final b in bests) b.criteria: b};
    final old = byCriteria[next.criteria];
    if (old != null && old.compareTo(next) >= 0) return bests;
    byCriteria[next.criteria] = next;
    return byCriteria.values.toList()
      ..sort((a, b) => a.criteria.compareTo(b.criteria));
  }

  Map<String, Object?> toJson() => {
    'criteria': criteria,
    'passed': passed,
    'bpm': bpm,
    'correct': correct,
    'different': different,
    'unheard': unheard,
    'at': at.toUtc().toIso8601String(),
  };

  factory BestAttempt.fromJson(Map<String, dynamic> json) {
    final attempt = BestAttempt(
      criteria: json['criteria'] as int,
      passed: json['passed'] as bool,
      bpm: json['bpm'] as int,
      correct: json['correct'] as int,
      different: json['different'] as int,
      unheard: json['unheard'] as int,
      at: DateTime.parse(json['at'] as String),
    );
    if (attempt.criteria < 1 ||
        attempt.bpm < 0 ||
        attempt.correct < 0 ||
        attempt.different < 0 ||
        attempt.unheard < 0 ||
        attempt.total == 0) {
      throw const FormatException('Invalid best attempt');
    }
    return attempt;
  }
}

/// The deletion number of a lesson: each deletion and each restart after one
/// adds 1; the higher number wins everywhere (`rust/src/sync/merge.rs`).
typedef LessonGeneration = ({int number, bool deleted});

/// O2-085-T1: what the practice file says beside its records.
final class PracticeFileHeader {
  static final RegExp _uuid = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
  );

  String? _deviceId;

  /// Deletion numbers by lesson, for the rows of all three progress files. One
  /// of the wrong shape is dropped, never a reason to set the records aside.
  final Map<String, LessonGeneration> generations = {};

  /// Names this file's own run counter. Random, made on this device for this
  /// one file (so each account and the guest have their own); not a hardware
  /// or advertising id. A missing or malformed one is replaced, never a
  /// reason to set the file aside.
  String get deviceId => _deviceId ??= newId();

  /// A backup of this file is in use on another phone too: later runs get an
  /// id of their own, so that neither phone hides the other's.
  void renewDeviceId() => _deviceId = newId();

  /// Whether a row is still in use: not one that a deletion left behind.
  bool uses(String lessonId, int? rowGeneration) {
    final now = generations[lessonId];
    return now == null ||
        rowGeneration == null ||
        rowGeneration > now.number ||
        (rowGeneration == now.number && !now.deleted);
  }

  /// The number a new row takes; null = not known yet. The first row after a
  /// deletion is the restart: it takes the next number.
  int? numberForWriting(String lessonId) {
    final now = generations[lessonId];
    if (now == null || !now.deleted) return now?.number;
    generations[lessonId] = (number: now.number + 1, deleted: false);
    return now.number + 1;
  }

  void read(Map<String, dynamic> file) {
    final id = file['deviceId'];
    _deviceId = id is String && _uuid.hasMatch(id) ? id : null;
    generations.clear();
    final stored = file['generations'];
    if (stored is! Map<String, dynamic>) return;
    for (final MapEntry(:key, :value) in stored.entries) {
      if (value case {
        'generation': final int number,
        'deleted': final bool deleted,
      } when number >= 0) {
        generations[key] = (number: number, deleted: deleted);
      }
    }
  }

  Map<String, Object?> toJson() => {
    'deviceId': deviceId,
    if (generations.isNotEmpty)
      'generations': {
        for (final MapEntry(:key, :value) in generations.entries)
          key: {'generation': value.number, 'deleted': value.deleted},
      },
  };

  /// UUID v4, from the system's random source.
  static String newId() {
    final random = Random.secure();
    final bytes = [for (var i = 0; i < 16; i++) random.nextInt(256)];
    bytes[6] = bytes[6] & 0x0f | 0x40;
    bytes[8] = bytes[8] & 0x3f | 0x80;
    final hex = [for (final b in bytes) b.toRadixString(16).padLeft(2, '0')];
    return [
      hex.sublist(0, 4),
      hex.sublist(4, 6),
      hex.sublist(6, 8),
      hex.sublist(8, 10),
      hex.sublist(10),
    ].map((part) => part.join()).join('-');
  }
}
