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
  /// looped or waited runs and runs without notes are practice only.
  static BestAttempt? of(PracticeRunSummary s, DateTime at) =>
      !s.gate.eligible || s.total == 0
      ? null
      : BestAttempt(
          criteria: practiceCriteriaVersion,
          passed: s.gate.passed,
          bpm: s.bpm,
          correct: s.correct,
          different: s.different,
          unheard: s.unheard,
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

/// O2-085-T1: what the practice file says beside its records.
final class PracticeFileHeader {
  static final RegExp _uuid = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
  );

  String? _deviceId;

  /// Deletion generations by lesson. Only kept here; O2-088 fills it. One of
  /// the wrong shape is dropped, never a reason to set the records aside.
  Map<String, dynamic>? _generations;

  /// Names this file's own run counter. Random, made on this device for this
  /// one file (so each account and the guest have their own); not a hardware
  /// or advertising id. A missing or malformed one is replaced, never a
  /// reason to set the file aside.
  String get deviceId => _deviceId ??= _newId();

  void read(Map<String, dynamic> file) {
    final id = file['deviceId'];
    _deviceId = id is String && _uuid.hasMatch(id) ? id : null;
    final generations = file['generations'];
    _generations = generations is Map<String, dynamic> ? generations : null;
  }

  Map<String, Object?> toJson() => {
    'deviceId': deviceId,
    'generations': ?_generations,
  };

  /// UUID v4.
  static String _newId() {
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
