import '../practice/loop/practice_marks.dart';
import '../practice/loop/practice_outcome.dart';
import '../practice/loop/practice_score.dart';

/// O2-079: one bar of the last practice comes back on a later day and is
/// played once without the notes. Pure rules; on this device only, no lesson,
/// no reminder, no server. It is played in a loop of one bar, so it never
/// passes a lesson; as listening time it counts like any other practice.
///
/// Three things stay apart: what was played with help, what was played without
/// it on a later day, and what nobody measured.
enum RepeatResult {
  /// Heard well enough, and enough of it matched the line.
  matched,

  /// Heard well enough, not enough matched. The bar comes back the next day.
  notYet,

  /// Too little was heard, or the bar was not played to its end: no result,
  /// and nothing counted against the player.
  unclear,

  /// "I practised on my own": the player's word, not measured.
  onMyOwn;

  /// The bar is finished.
  bool get closes => this == matched || this == onMyOwn;
}

/// The one bar that waits.
final class NextDayRepeat {
  const NextDayRepeat({
    required this.lessonId,
    required this.bar,
    required this.bpm,
    required this.day,
    this.tries = const [],
    this.answer,
  });

  final String lessonId;

  /// 0-based, as in `PracticeEvent.bar`.
  final int bar;

  /// The tempo it was practised at; it comes back at the same one.
  final int bpm;

  /// The day it was last practised with help (`2026-12-23`, local). It is
  /// asked for on a later day only.
  final String day;

  /// The first tries with help on [day], at most
  /// [NextDayRepeatPolicy.maxTries].
  final List<RepeatResult> tries;

  /// The last result without help; null until there is one.
  final RepeatResult? answer;

  bool get closed => answer?.closes ?? false;

  Map<String, Object> toJson() => {
    'lessonId': lessonId,
    'bar': bar,
    'bpm': bpm,
    'day': day,
    'tries': [for (final t in tries) t.name],
    if (answer case final a?) 'answer': a.name,
  };

  factory NextDayRepeat.fromJson(Map<String, dynamic> j) => NextDayRepeat(
    lessonId: j['lessonId'] as String,
    bar: _count(j['bar']),
    bpm: _count(j['bpm']),
    day: _day(j['day']),
    tries: [
      for (final t in (j['tries'] as List).take(NextDayRepeatPolicy.maxTries))
        RepeatResult.values.byName(t as String),
    ],
    answer: j['answer'] == null
        ? null
        : RepeatResult.values.byName(j['answer'] as String),
  );
}

/// One result of a later day, for the history.
final class RepeatLogEntry {
  const RepeatLogEntry(this.lessonId, this.bar, this.day, this.result);
  final String lessonId;
  final int bar;
  final String day;
  final RepeatResult result;

  bool _sameBarAndDay(RepeatLogEntry o) =>
      lessonId == o.lessonId && bar == o.bar && day == o.day;

  Map<String, Object> toJson() => {
    'lessonId': lessonId,
    'bar': bar,
    'day': day,
    'result': result.name,
  };

  factory RepeatLogEntry.fromJson(Map<String, dynamic> j) => RepeatLogEntry(
    j['lessonId'] as String,
    _count(j['bar']),
    _day(j['day']),
    RepeatResult.values.byName(j['result'] as String),
  );
}

/// The bar that waits and the results so far, newest last.
final class RepeatState {
  const RepeatState({this.item, this.log = const []});
  final NextDayRepeat? item;
  final List<RepeatLogEntry> log;

  bool get isEmpty => item == null && log.isEmpty;

  Map<String, Object> toJson() => {
    if (item case final i?) 'item': i.toJson(),
    'log': [for (final e in log) e.toJson()],
  };

  /// Whatever is unreadable is left out by itself: a bar that cannot be read
  /// does not cost the history, nor one row the others.
  factory RepeatState.fromJson(Object? json) {
    if (json is! Map<String, dynamic>) return const RepeatState();
    final log = json['log'];
    return RepeatState(
      item: _read(json['item'], NextDayRepeat.fromJson),
      log: [
        if (log is List)
          for (final e in log) ?_read(e, RepeatLogEntry.fromJson),
      ],
    );
  }

  static T? _read<T>(Object? json, T Function(Map<String, dynamic>) from) {
    if (json is! Map<String, dynamic>) return null;
    try {
      return from(json);
    } on Object {
      return null;
    }
  }
}

int _count(Object? v) =>
    v is int && v >= 0 ? v : throw const FormatException('count');

String _day(Object? v) =>
    v is String && RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(v)
    ? v
    : throw const FormatException('day');

abstract final class NextDayRepeatPolicy {
  static const int maxTries = 2;
  static const int maxLog = 20;

  /// A bar nobody came back to gives way to a newer one after this many days.
  static const int staleDays = 7;

  static String dayOf(DateTime at) {
    final d = at.toLocal();
    String two(int n) => '$n'.padLeft(2, '0');
    return '${'${d.year}'.padLeft(4, '0')}-${two(d.month)}-${two(d.day)}';
  }

  /// It is asked for today, without help.
  static bool due(NextDayRepeat? r, String today) =>
      r != null && !r.closed && r.day.compareTo(today) < 0;

  static bool _stale(NextDayRepeat r, String today) {
    // Also a day after today: the clock was ahead when it was written.
    final days = DateTime.parse(
      '${today}T00:00:00Z',
    ).difference(DateTime.parse('${r.day}T00:00:00Z')).inDays;
    return days < 0 || days > staleDays;
  }

  /// How [bar] went in the first pass of [s]; null when it was not reached.
  static RepeatResult? resultOf(
    PracticeRunSummary s,
    PracticeScore score,
    int bar,
  ) {
    final mine = [
      for (final o in s.outcomes)
        if (o.bar == bar && o.mark != PracticeMark.pending) o,
    ];
    // O2-065: played, but the sound there was uncertain. Not judged is no try
    // that failed, and a later pass is not the first one.
    final uncertain = score.events.any(
      (e) => e.bar == bar && s.notJudgedEvents.contains(e.index),
    );
    if (mine.isEmpty) return uncertain ? RepeatResult.unclear : null;
    final first = mine.map((o) => o.pass).reduce((a, b) => a < b ? a : b);
    if (first > 0 && uncertain) return RepeatResult.unclear;
    var correct = 0, decided = 0;
    for (final o in mine.where((o) => o.pass == first)) {
      if (o.mark == PracticeMark.correct) correct++;
      if (o.mark != PracticeMark.couldNotHear) decided++;
    }
    final notes = score.events.where((e) => e.bar == bar).length;
    final criteria = s.gate.criteria;
    // "Wait for me" holds each note until it is right: no result either.
    // Nor from a run that was hardly heard, however clear this one bar was.
    if (s.gate.ineligible.contains(GateIneligible.waitUsed) ||
        s.verdictWithheld ||
        decided == 0 ||
        decided < criteria.minHeard * notes - 1e-9) {
      return RepeatResult.unclear;
    }
    return correct >= criteria.minAccuracy * decided - 1e-9
        ? RepeatResult.matched
        : RepeatResult.notYet;
  }

  /// The bar with the most differing notes, else the first one played.
  static int? _pick(PracticeRunSummary s) {
    final differing = <int, int>{};
    int? firstPlayed;
    for (final o in s.lastMarks.values) {
      if (o.mark == PracticeMark.pending) continue;
      if (firstPlayed == null || o.bar < firstPlayed) firstPlayed = o.bar;
      if (o.mark == PracticeMark.differentNote) {
        differing[o.bar] = (differing[o.bar] ?? 0) + 1;
      }
    }
    int? best;
    for (final bar in differing.keys.toList()..sort()) {
      if (best == null || differing[bar]! > differing[best]!) best = bar;
    }
    return best ?? firstPlayed;
  }

  /// After a run of [lessonId] with help (the stage, or the card's own
  /// practice). Another lesson's bar keeps its place only while it is due.
  static RepeatState afterRun(
    RepeatState state,
    PracticeRunSummary s, {
    required String lessonId,
    required PracticeScore score,
    required String today,
  }) {
    final old = state.item;
    if (old != null && !old.closed && !_stale(old, today)) {
      if (old.lessonId == lessonId) {
        final result = resultOf(s, score, old.bar);
        if (result == null) return state;
        // Practised again with help: a bar that was due waits another night.
        final tries = old.day == today ? old.tries : const <RepeatResult>[];
        if (tries.length >= maxTries) return state;
        return _with(
          state,
          NextDayRepeat(
            lessonId: lessonId,
            bar: old.bar,
            bpm: s.bpm,
            day: today,
            tries: [...tries, result],
            answer: old.answer,
          ),
        );
      }
      if (due(old, today)) return state;
    }
    final bar = _pick(s);
    if (bar == null) return state;
    return _with(
      state,
      NextDayRepeat(
        lessonId: lessonId,
        bar: bar,
        bpm: s.bpm,
        day: today,
        tries: [resultOf(s, score, bar)!],
      ),
    );
  }

  /// The result of today without help, or "I practised on my own". Without a
  /// due bar the state stays as it is.
  static RepeatState answered(
    RepeatState state,
    RepeatResult result,
    String today,
  ) {
    final old = state.item;
    if (old == null || !due(old, today)) return state;
    final entry = RepeatLogEntry(old.lessonId, old.bar, today, result);
    final log = [
      for (final e in state.log)
        if (!e._sameBarAndDay(entry)) e,
      entry,
    ];
    return RepeatState(
      item: NextDayRepeat(
        lessonId: old.lessonId,
        bar: old.bar,
        bpm: old.bpm,
        // Unclear can be tried again at once; "not yet" waits until tomorrow.
        day: result == RepeatResult.notYet ? today : old.day,
        tries: result == RepeatResult.notYet ? const [] : old.tries,
        answer: result,
      ),
      log: log.length > maxLog ? log.sublist(log.length - maxLog) : log,
    );
  }

  /// "I practised on my own" on the day itself: a try nobody measured.
  static RepeatState practisedAlone(RepeatState state, String today) {
    final old = state.item;
    if (old == null || old.closed) return state;
    if (due(old, today)) return answered(state, RepeatResult.onMyOwn, today);
    if (old.tries.length >= maxTries) return state;
    return _with(
      state,
      NextDayRepeat(
        lessonId: old.lessonId,
        bar: old.bar,
        bpm: old.bpm,
        day: old.day,
        tries: [...old.tries, RepeatResult.onMyOwn],
        answer: old.answer,
      ),
    );
  }

  /// Nothing can be measured (the microphone is off): a bar of the lesson on
  /// the stage, the one after the bar finished last.
  static RepeatState startWithoutMeasure(
    RepeatState state, {
    required String lessonId,
    required PracticeScore score,
    required int bpm,
    required String today,
  }) {
    final old = state.item;
    if (old != null && !old.closed) return state;
    final bars = {for (final e in score.events) e.bar}.toList()..sort();
    if (bars.isEmpty) return state;
    final bar = old?.lessonId == lessonId
        ? bars.where((b) => b > old!.bar).firstOrNull ?? bars.first
        : bars.first;
    return _with(
      state,
      NextDayRepeat(lessonId: lessonId, bar: bar, bpm: bpm, day: today),
    );
  }

  static RepeatState _with(RepeatState s, NextDayRepeat item) =>
      RepeatState(item: item, log: s.log);
}
