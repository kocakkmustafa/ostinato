import 'dart:async';
import 'dart:isolate';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../practice/loop/practice_score.dart';
import '../practice/loop/reference_listen.dart';
import 'voice_backing.dart';
import 'voice_gate.dart';
import 'voice_judge.dart';
import 'voice_key.dart';
import 'voice_range.dart';
import 'voice_rules.dart';
import 'voice_state.dart';
import 'voice_store.dart';
import 'voice_staff.dart' show VoiceStaffKey;
import 'voice_task.dart';
import 'voice_tone.dart';
import 'voice_tracker.dart';

/// What the lesson page learns when the voice screen closes.
enum VoiceOutcome { sung, withoutSinging }

/// One visit to a sung task: the gate, the clock, the runs, the question after
/// it. The screen only draws this.
final class VoiceSession extends ChangeNotifier {
  VoiceSession({
    required this.task,
    required this.update,
    required this.accountAdult,
    this.restricted = _never,
    required this.stopSignalsPassed,
    VoiceTracker? tracker,
    ReferenceListenController? listen,
    this.clock = DateTime.now,
  }) : tracker = tracker ?? VoiceTracker(),
       listen = listen ?? ReferenceListenController() {
    tempo = task.firstTempo;
    this.tracker.addListener(_onTracker);
    this.listen.addListener(_onListen);
  }

  final VoiceTask task;

  /// Reads, changes and writes the kept state in one step ([VoiceStore]).
  final Future<VoiceState> Function(VoiceState Function(VoiceState now) change)
  update;
  final Future<bool?> Function() accountAdult;

  /// The device is held for a younger person. A read that failed says yes too,
  /// so it closes this visit and is never kept.
  final Future<bool> Function() restricted;
  static Future<bool> _never() async => false;
  final bool stopSignalsPassed;
  final VoiceTracker tracker;
  final ReferenceListenController listen;
  final DateTime Function() clock;

  VoiceState? state;
  bool unreadable = false;
  bool? _adult;
  bool _restricted = false;
  bool _disposed = false;

  /// A sung task of this visit is open; its clock runs.
  bool singing = false;
  Duration _left = Duration.zero;

  /// "How did that feel?" is on the screen.
  bool asking = false;
  VoiceFeeling? feeling;
  VoiceState? _beforeFeeling, _beforeOpen, _beforeNo;
  bool _sungHere = false;

  /// The microphone reached the first beat of this task.
  bool _heardStart = false;
  Timer? _limit;

  /// No microphone, or none wanted: nothing is measured.
  bool withoutMic = false;

  /// The tempo on the screen, and the same in quarter notes.
  late int tempo;
  int get bpm => (tempo * task.pulse).round();

  /// The person can turn the click off.
  bool clickOn = true;
  bool get _clicks => clickOn && task.hasClick;

  void setClick(bool on) {
    clickOn = on;
    _changed();
  }

  /// The click of a run with the microphone.
  VoiceTrackerClick? get click => _clicks && score != null
      ? (bpm: bpm / task.pulse, perBar: clicksPerBar)
      : null;

  /// Beats of the click in one bar.
  int get clicksPerBar => ((score?.beatsPerBar ?? 4) / task.pulse).round();
  int item = 0;
  VoiceResult? result;
  final List<VoiceResult> _results = [];
  VoiceResult? total;

  /// The notes of [total] that were not measured and that the person says they
  /// sang well. Their own word: it is shown as such and never as a result of a
  /// measurement.
  final Set<int> marked = {};
  int _figures = 0, _easyRuns = 0, _easyBefore = 0;
  bool _wholeRun = false;
  DateTime? _restUntil;
  Timer? _rest;

  /// Counted sounds (hums, slides) and the hints of question 16.
  int counted = 0, cracks = 0;
  int _cracksBefore = 0;
  int? saved;
  bool heardTooFew = false;

  VoiceGate get gate => voiceGate(
    state!,
    task.rules,
    clock(),
    accountAdult: _restricted ? false : _adult,
    stopSignalsPassed: stopSignalsPassed,
  );

  bool _partGood = false;

  /// The microphone run of a judged part reached its end.
  bool _partRun = false;

  /// The goal of this part, or of the lesson, rests on [marked].
  bool get onOwnWord => (total?.notMeasured ?? 0) > 0;

  /// A mark of the person is part of what is shown and kept.
  bool get keptOnMarks => onOwnWord && marked.isNotEmpty;

  /// Where the note [note] of [total] stands: "3", or "2.3" (line, note) when
  /// the task has several lines.
  String placeOf(int note) {
    var at = note, line = 0;
    while (line + 1 < _results.length && at >= _results[line].notes.length) {
      at -= _results[line++].notes.length;
    }
    return task.items.length > 1 ? '${line + 1}.${at + 1}' : '${at + 1}';
  }

  /// Whether this judged part would count with every open note marked.
  bool get marksCanPass {
    if (!_partRun) return false;
    final good = _results.where((r) => _itemGood(r, r.notMeasured)).length;
    return good >= (task.part!.need ?? task.items.length);
  }

  void mark(int note, bool yes) => _mark([note], yes);

  void markAll(bool yes) => _mark([
    for (final (i, n) in (total?.notes ?? const <VoiceNote>[]).indexed)
      if (n.result == VoiceNoteResult.notMeasured) i,
  ], yes);

  Future<void>? _marking;

  /// Done when the last mark is kept.
  Future<void> get marksKept => _marking ?? Future<void>.value();

  void _mark(List<int> notes, bool yes) {
    if (!sungWell) return;
    yes ? marked.addAll(notes) : marked.removeAll(notes);
    _changed();
    final part = task.part, before = _beforeFeeling;
    if (part == null || part.ownWord || before == null) return;
    _partGood = _partPassedNow();
    final passed = partPassed;
    _marking = _write((s) {
      final next = s.copyWith(parts: before.parts);
      return passed ? _keptPart(next) : next;
    });
  }

  VoiceState _keptPart(VoiceState s) => s.partKept(
    task.lesson.id,
    task.part!.key,
    piece: task.part!.piece?.id,
    ownWord: keptOnMarks,
  );

  /// Enough lines of a judged part met its goal, measured or, where nothing
  /// could be measured, by the person's marks.
  bool _partPassedNow() {
    if (!_partRun) return false;
    var at = 0, good = 0;
    for (final r in _results) {
      final own = marked
          .where((i) => i >= at && i < at + r.notes.length)
          .length;
      at += r.notes.length;
      if (_itemGood(r, own)) good++;
    }
    return good >= (task.part!.need ?? task.items.length);
  }

  /// This part of a test counts and is kept: its goal was met, or it is a
  /// self-check, and it did not feel wrong.
  bool get partPassed => _partGood && sungWell;

  /// The lesson counts as sung: done, and it did not feel wrong.
  bool get sungWell =>
      _sungHere &&
      (feeling == VoiceFeeling.easy || feeling == VoiceFeeling.oneNote);

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  Future<void> load() async {
    _restricted = await restricted();
    final adult = _adult = await accountAdult();
    // A known younger age holds offline too.
    await _write(
      (s) => s
          .corrected(clock())
          .stopped(clock())
          .copyWith(
            adult: (adult ?? false) ? true : null,
            younger: adult == null ? null : !adult,
          ),
    );
  }

  Future<void> _write(VoiceState Function(VoiceState) change) async {
    try {
      state = await update(change);
      unreadable = false;
    } on Object {
      // Also a full disk: a stop that cannot be kept must not open singing.
      unreadable = true;
      if (tracker.isActive) await tracker.stop();
    }
    _changed();
  }

  /// A "no" closes singing, so it can be taken back like the other answers.
  Future<void> setAdult(bool yes) {
    _beforeNo = yes ? null : state;
    return _write((s) => s.copyWith(adult: yes));
  }

  Future<void> readIntro() => _write(
    (s) => s.copyWith(introVersion: kVoiceIntroVersion, introReadAt: clock()),
  );

  Future<void> answerDay(bool easy) {
    _beforeNo = easy ? null : state;
    return _write((s) => s.answeredDay(clock(), easy: easy));
  }

  // The line ----------------------------------------------------------------

  PracticeScore? get score => task.items.isEmpty ? null : task.items[item];

  /// The key the line is written in on the staff; null without a staff.
  VoiceStaffKey? get staffKey =>
      task.staffKeys.isEmpty ? null : task.staffKeys[item];

  /// What the screen asks for above the starting note.
  String? get interval {
    if (!task.asksInterval) return null;
    final [first, second] = score!.events;
    return const {
      2: 'M2',
      3: 'm3',
      4: 'M3',
      5: 'P4',
      7: 'P5',
    }[(degreeSemitones(second) - degreeSemitones(first)).abs()];
  }

  bool get intervalDown =>
      task.asksInterval &&
      degreeSemitones(score!.events[1]) < degreeSemitones(score!.events[0]);

  bool get isRhythm => score?.events.first.kind == PracticeEventKind.onset;

  VoicePlan? get plan {
    final line = score;
    if (line == null) return null;
    final s = state!;
    if (!isRhythm) return voicePlan(line, s, task.rules, bpm: bpm);
    // Any easy note serves; the own pitch is one.
    final base = voiceDo(s, task.rules);
    if (base == null) return const VoicePlan(kind: VoicePlanKind.waitForPitch);
    return VoicePlan(
      kind: VoicePlanKind.whole,
      doMidi: base,
      notes: [for (final _ in line.events) base],
      phrases: voicePhrases(line, bpm: bpm),
      sungPhrases: {
        for (var i = 0; i < voicePhrases(line, bpm: bpm).length; i++) i,
      },
    );
  }

  /// Whether and in which key the task fits this person (R4); null when it
  /// gives no notes. A task without a line is held against its [VoiceTask.span].
  VoicePlan? get fit {
    if (score != null) return plan;
    final s = state!;
    if (task.needsRange && !s.hasRange) {
      return const VoicePlan(kind: VoicePlanKind.waitForRange);
    }
    if (task.lesson.id == kVoiceSoftEdges) {
      final low = s.low! + task.rules.margin,
          high = s.high! - task.rules.margin;
      return VoicePlan(
        kind: low <= high ? VoicePlanKind.whole : VoicePlanKind.listenOnly,
        notes: [(low + high) ~/ 2, low, high, low],
      );
    }
    final span = task.span;
    return span == null ? null : voicePlan(span, s, task.rules, bpm: bpm);
  }

  /// The notes of today for a task that leaves the choice to the person.
  VoiceWindow? get ownWindow =>
      task.needsRange && _fits ? voiceWindow(state!, task.rules) : null;

  bool get _fits => switch (fit?.kind) {
    null || VoicePlanKind.whole || VoicePlanKind.part => true,
    _ => false,
  };

  Set<int> get sungNotes =>
      plan?.sungNotes(isRhythm ? const {} : state!.leftOutToday(clock())) ??
      const {};

  /// The notes of this visit a person may name as not easy, low to high.
  List<int> get sungPitches {
    if (!_sungHere || task.items.isEmpty || isRhythm) return const [];
    final all = <int>{};
    for (final line in task.items.take(item + 1)) {
      final p = voicePlan(line, state!, task.rules, bpm: bpm);
      for (final i in p.sungNotes(state!.leftOutToday(clock()))) {
        all.add(p.notes[i]);
      }
    }
    return all.toList()..sort();
  }

  /// Whether the note at [seconds] is one to sing.
  bool singsAt(double seconds) {
    final beat = seconds * bpm / 60;
    for (final (i, e) in (score?.events ?? const <PracticeEvent>[]).indexed) {
      if (beat >= e.startBeat && beat < e.endBeat) return sungNotes.contains(i);
    }
    return true;
  }

  /// Without the microphone the person goes from line to line.
  void nextItem() {
    if (item + 1 >= task.items.length) return;
    if (task.kind == VoiceTaskKind.read) _tried = item;
    item++;
    result = null;
    _changed();
  }

  bool get canUndo => _beforeFeeling != null || _beforeNo != null;

  bool get resting => _restUntil?.isAfter(clock()) ?? false;
  bool get canSlower =>
      !singing &&
      !task.fixedTempo &&
      tempo > 30 &&
      _longest(_stepped(-kVoiceFastStep)) <=
          (_wholeSound ? kMaxStagedSeconds : kVoiceLongestTake);

  /// A sample ends at a bar when it gets too long ([sampleBars]). The second
  /// sound and the line that was read play whole and must fit in one clip.
  bool get _wholeSound =>
      task.backing != null || task.kind == VoiceTaskKind.read;

  /// A step stops at the tempos the lesson names, so 60 to 72 can be reached.
  int _stepped(int by) {
    final next = tempo + by;
    final named = task.lesson.practice.tempo;
    for (final t in [?named?.open, ?named?.target]) {
      if ((t - tempo) * by > 0 && (next - t) * by > 0) return t;
    }
    return next;
  }

  /// The longest line of this lesson at [tempo], in seconds. Two bars or six seconds go before the line.
  double _longest(int tempo) {
    var most = 0.0;
    for (final line in task.items) {
      final beat = 60 / (tempo * task.pulse);
      most = math.max(
        most,
        line.totalBeats * beat + math.max(6, 2 * line.beatsPerBar * beat),
      );
    }
    return most;
  }

  /// Question 20: a fast lesson gets faster only after two easy runs.
  bool get canFaster =>
      !singing &&
      !task.fixedTempo &&
      tempo < 160 &&
      (!task.rules.isFast || _easyRuns >= 2);

  void changeTempo(int by) {
    if (by > 0 ? !canFaster : !canSlower) return;
    tempo = _stepped(by);
    _easyRuns = _easyBefore = 0;
    result = null;
    _changed();
  }

  /// How often the figure stands in one line (`×4`).
  int get _repeats => int.parse(
    RegExp(
          r'×(\d+)',
        ).firstMatch(task.lesson.practice.sequence ?? '')?.group(1) ??
        '1',
  );

  // The sample --------------------------------------------------------------

  /// The notes of the sample. Without an own pitch the line sounds around C4:
  /// it is only listened to then.
  List<VoiceTone> get sample {
    final all = _tones(score);
    return task.asksInterval ? [all.first] : all;
  }

  /// A new line is read, not heard: only its do sounds before the try.
  List<VoiceTone> get home {
    final base = state == null ? null : plan?.doMidi;
    return base == null
        ? const []
        : [(at: 0, midi: base.toDouble(), seconds: 1.5)];
  }

  /// The line of the last try, to compare; null before one.
  int? _tried;
  bool get canCompare => _tried != null && !tracker.isActive;
  List<VoiceTone> get tried => _tones(task.items[_tried!]);

  List<VoiceTone> _tones(PracticeScore? line) {
    final s = state;
    if (line == null) {
      final notes = s == null ? null : fit?.notes;
      if (notes != null && notes.isNotEmpty) {
        return [
          for (final (i, note) in notes.indexed)
            (at: i * 1.8, midi: note.toDouble(), seconds: 1.5),
        ];
      }
      final base = s == null ? null : voiceDo(s, task.rules);
      return base == null
          ? const []
          : [(at: 0, midi: base.toDouble(), seconds: 2)];
    }
    final p = s == null
        ? null
        : identical(line, score)
        ? plan
        : voicePlan(line, s, task.rules, bpm: bpm);
    final notes = p != null && p.notes.isNotEmpty
        ? p.notes
        : [
            for (final e in line.events)
              isRhythm ? 60 : 60 + degreeSemitones(e),
          ];
    final beat = 60 / bpm;
    return [
      for (final (i, e) in line.events.indexed)
        (
          at: e.startBeat * beat,
          midi: notes[i].clamp(24, 96).toDouble(),
          seconds: math.min(e.durationBeats * beat * .95, kVoiceLongestNote),
        ),
    ];
  }

  /// How many bars the sample plays: a clip has an end ([kMaxStagedSeconds]),
  /// and one piece of the course is longer.
  int? get sampleBars {
    final line = score;
    if (line == null) return null;
    final bar = line.beatsPerBar * 60 / bpm;
    final room = kMaxStagedSeconds - .25 - (_clicks ? countIn : 0);
    return math.min(line.barCount, (room / bar + 1e-9).floor());
  }

  bool get sampleCut => (sampleBars ?? 0) < (score?.barCount ?? 0);

  /// With the click it starts with the same empty bars as the run.
  Future<void> playSample(ReferencePlaybackPort? port) {
    final until = sampleCut
        ? sampleBars! * score!.beatsPerBar * 60 / bpm
        : double.infinity;
    return play(port, [
      for (final t in sample)
        if (t.at < until - 1e-6)
          (
            at: t.at + (_clicks ? countIn : 0),
            midi: t.midi,
            seconds: math.min(t.seconds, until - t.at),
          ),
    ], clicks: _clicksUntil(countIn, until: until));
  }

  VoiceClicks? _clicksUntil(double lead, {double until = double.infinity}) =>
      _clicks && score != null
      ? (
          beat: 60 / bpm * task.pulse,
          perBar: clicksPerBar,
          until: lead + math.min(length!, until),
        )
      : null;

  Future<void> play(
    ReferencePlaybackPort? port,
    List<VoiceTone> tones, {
    VoiceClicks? clicks,
  }) => _play(port, voiceParts(tones), clicks);

  Future<void> _play(
    ReferencePlaybackPort? port,
    List<VoicePart> parts,
    VoiceClicks? clicks,
  ) async {
    if (parts.isEmpty || tracker.isActive) return;
    await listen.playClip(port, () async {
      final samples = await Isolate.run<Float32List>(
        () => renderVoiceMix(
          parts,
          sampleRate: kReferenceSampleRate,
          clicks: clicks,
        ),
      );
      return (samples: samples, sampleRate: kReferenceSampleRate);
    });
  }

  // The second sound ----------------------------------------------------------

  late final VoiceBacking? backing = task.backing;

  /// The person sings with the second sound; the microphone is off.
  bool withSecond = false;
  DateTime? _secondFrom;
  Timer? _secondTicks;

  double get _lead => backing!.lead(score!, bpm);

  /// Where the line is while the second sound plays; negative before the own
  /// first note.
  double? get secondNow => switch (_secondFrom) {
    final from? => clock().difference(from).inMicroseconds / 1e6 - _lead,
    null => null,
  };

  /// The second voice on the note line.
  List<({double from, double to, int midi})> get secondNotes {
    final p = plan;
    return backing == null || p == null || p.notes.isEmpty
        ? const []
        : backing!.secondNotes(p.doMidi);
  }

  Future<void> _playSecond(ReferencePlaybackPort? port, {required bool own}) {
    final p = plan!;
    return _play(
      port,
      backing!.parts(
        score!,
        doMidi: p.doMidi,
        notes: p.notes,
        bpm: bpm,
        own: own,
      ),
      // A drone and the other voice alone have no beat to follow.
      backing!.chords == null ? null : _clicksUntil(_lead),
    );
  }

  /// Only to listen: the own part and the second sound together.
  Future<void> hearBoth(ReferencePlaybackPort? port) =>
      _playSecond(port, own: true);

  /// A sung task like any other: the gate, its clock and the question after it.
  Future<void> singWithSecond(ReferencePlaybackPort? port) async {
    withoutMic = true;
    if (singing || !await open()) return;
    withSecond = true;
    await _playSecond(port, own: false);
    _changed();
  }

  void _onListen() {
    if (_disposed) return;
    final playing = listen.state == ReferenceListenState.playing;
    if (withSecond && singing && playing && _secondFrom == null) {
      _secondFrom = clock();
      _secondTicks = Timer.periodic(
        const Duration(milliseconds: 60),
        (_) => _changed(),
      );
    } else if (_secondFrom != null && !playing) {
      _secondEnded();
      // The sound is over, and the task with it.
      if (singing) unawaited(finish());
    }
    _changed();
  }

  void _secondEnded() {
    _secondFrom = null;
    _secondTicks?.cancel();
    _secondTicks = null;
    withSecond = false;
  }

  // The runs ----------------------------------------------------------------

  /// Opens the clock of the sung task. False: a rule says no.
  Future<bool> open() async {
    if (singing) return true;
    withSecond = false;
    final now = gate;
    if (now.step != VoiceGateStep.open || resting || !_fits) return false;
    _left = now.left!;
    counted = 0;
    cracks = _cracksBefore = state!.cracksToday(task.lesson.id, clock());
    _heardStart = _wholeRun = _partGood = false;
    saved = null;
    heardTooFew = false;
    result = total = null;
    marked.clear();
    _partRun = false;
    item = 0;
    _tried = null;
    _results.clear();
    feeling = null;
    _beforeFeeling = _beforeNo = null;
    _beforeOpen = state;
    await _write((s) => s.started(clock(), task.rules));
    singing = !unreadable;
    if (singing) _limit = Timer(_left, _limitReached);
    _changed();
    return singing;
  }

  /// Seconds of silence before the first note: whole bars, two at least.
  double get countIn {
    final bar = (score?.beatsPerBar ?? 4) * 60 / bpm;
    return score == null ? 1 : bar * (2 / bar).ceil();
  }

  double? get length => score == null ? null : score!.totalBeats * 60 / bpm;

  /// R3. A line that is being sung ends first; [_lineEnded] stops after it.
  void _limitReached() {
    if (tracker.isActive && score != null) return;
    unawaited(finish(whole: false));
  }

  /// The microphone ended before the first beat: this was no task, so it
  /// takes no time and asks no question.
  Future<void> _takeBack() async {
    final before = _beforeOpen!;
    _limit?.cancel();
    singing = false;
    _judged = true;
    await _write((_) => before);
  }

  /// Seconds the last sound has been held without a breath. One reading
  /// without a pitch is no breath.
  double get heldFor {
    final curve = tracker.curve;
    if (curve.isEmpty) return 0;
    final end = curve.last.at;
    double? from;
    for (final p in curve.reversed) {
      if (p.midi != null) {
        from = p.at;
      } else if ((from ?? end) - p.at > .02) {
        break;
      }
    }
    return from == null ? 0 : end - from;
  }

  bool _judged = true;

  /// Called right before the microphone starts.
  void beginRun() {
    result = null;
    _judged = false;
  }

  bool get _failed => const {
    VoicePhase.permissionDenied,
    VoicePhase.permissionDeniedPermanent,
    VoicePhase.unsupportedInput,
    VoicePhase.unavailable,
  }.contains(tracker.phase);

  void _onTracker() {
    if (_disposed) return;
    if (tracker.phase == VoicePhase.finished && !_judged) {
      _judged = true;
      unawaited(_lineEnded());
    } else if (tracker.phase == VoicePhase.singing) {
      _heardStart = true;
      _count();
    } else if (_failed && singing && _results.isEmpty) {
      // Losing the microphone also ends the tracker's curve, so the curve does
      // not tell whether somebody has sung.
      unawaited(_heardStart ? finish(whole: false) : _takeBack());
    }
    _changed();
  }

  Future<void> _lineEnded() async {
    final p = plan!;
    result = isRhythm
        ? judgeVoiceRhythm(score: score!, level: task.level)
        : judgeVoice(
            score: score!,
            notes: p.notes,
            sung: sungNotes,
            curve: tracker.curve,
            bpm: bpm,
            level: task.level,
            cents: task.cents,
            heldShare: _isHold ? kVoiceHeldShare : 1 / 3,
          );
    // A line without any voice has nothing for the person to mark either.
    if (voiceSounds(tracker.curve).isEmpty) result = result!.silent();
    _results.add(result!);
    if (task.kind == VoiceTaskKind.read) _tried = item;
    final more = item + 1 < task.items.length;
    if (more && _timeLeft) {
      // The marks of this line do not belong to the next one.
      item++;
      result = null;
      _changed();
    } else {
      await finish(whole: !more);
    }
  }

  /// One long note alone in a part of a test: holding it is the task.
  bool get _isHold =>
      task.part != null &&
      score!.events.length == 1 &&
      score!.events.single.durationBeats * 60 / bpm >= 2.9;

  /// An interval is sung only when both of its notes were heard; one that was
  /// left out today is no interval.
  bool _itemGood(VoiceResult r, int own) =>
      r.passedWith(own) &&
      (!task.part!.asksInterval || r.judged + r.notMeasured == r.notes.length);

  /// Whether enough lines of this part still have notes to match with what is
  /// left out today: a line without any, or an interval without both, cannot
  /// match, however well the rest is sung.
  bool get canPassToday {
    final part = task.part;
    final out = state!.leftOutToday(clock());
    if (part == null || part.ownWord || out.isEmpty) return true;
    final able = task.items.where((line) {
      final p = voicePlan(line, state!, task.rules, bpm: bpm);
      final sung = p.sungNotes(out).length;
      return part.asksInterval ? sung == p.notes.length : sung > 0;
    }).length;
    return able >= (part.need ?? task.items.length);
  }

  /// R3: a limit ends the task between two lines, never inside one.
  bool get _timeLeft =>
      clock().difference(state!.runningSince ?? clock()) < _left;

  /// A task without a line ends here when the time is over.
  bool get timeOver => singing && score == null && !_timeLeft;

  void _count() {
    if (!singing) return;
    final curve = tracker.curve;
    switch (task.kind) {
      case VoiceTaskKind.hums:
        counted = voiceSounds(curve, gap: .25, atLeast: 1).length;
        if (counted >= 3 && _silent(curve)) unawaited(finish());
      case VoiceTaskKind.speaking:
        counted = voiceSounds(curve, gap: .35, atLeast: .1).length;
        if (counted >= 5 && _silent(curve)) unawaited(finish());
      case VoiceTaskKind.slides:
        final sounds = [
          for (final s in voiceSounds(curve, atLeast: .6))
            if (s.midi.reduce(math.max) - s.midi.reduce(math.min) >= 1) s,
        ];
        counted = sounds.length;
        cracks = _cracksBefore + voiceCracks(curve);
        final today = state!.slidesToday(clock());
        if (_silent(curve) &&
            (counted >= 4 ||
                cracks >= kVoiceCracksPerLesson ||
                today + counted >= kVoiceSlidesPerDay)) {
          unawaited(finish());
        }
      case _:
        break;
    }
    if (timeOver) unawaited(finish());
  }

  /// Nothing heard for the last half second.
  static bool _silent(List<VoicePoint> curve) =>
      curve.isNotEmpty &&
      curve.last.at - curve.first.at > .46 &&
      curve.reversed
          .takeWhile((p) => curve.last.at - p.at < .46)
          .every((p) => p.midi == null);

  bool _finishing = false;

  /// The end of the sung part: by itself, by the stop button, or at a limit.
  /// Then the question comes, before any score.
  Future<void> finish({bool whole = true}) async {
    if (!singing || _finishing) return;
    _finishing = true;
    _secondEnded();
    _judged = true;
    _limit?.cancel();
    _sungHere = true;
    final curve = tracker.curve;
    await tracker.stop();
    await listen.stop();
    var next = state!;
    switch (task.kind) {
      case VoiceTaskKind.hums || VoiceTaskKind.speaking when saved == null:
        final speaking = task.kind == VoiceTaskKind.speaking;
        saved = voiceMiddle([
          for (final s
              in speaking
                  ? voiceSounds(curve, gap: .35, atLeast: .1)
                  : voiceSounds(curve, gap: .25, atLeast: 1))
            voiceMedian(s.midi),
        ], atLeast: speaking ? 5 : 3);
        heardTooFew = saved == null && !withoutMic;
        if (saved case final note?) next = _withPitch(next, note);
      case VoiceTaskKind.slides:
        // The second crack closes the slides of this day.
        final n = cracks >= kVoiceCracksPerLesson
            ? kVoiceSlidesPerDay
            : withoutMic
            ? 4
            : counted;
        for (var i = 0; i < n; i++) {
          next = next.slid(clock());
        }
        if (cracks > 0) next = next.cracked(task.lesson.id, cracks, clock());
      case _:
        break;
    }
    if (_results.isNotEmpty && whole) {
      total = VoiceResult([
        for (final r in _results) ...r.notes,
      ], level: task.level);
    } else {
      // A part of the task says nothing about its goal.
      result = null;
    }
    _wholeRun =
        whole &&
        (withoutMic
            ? _tookItsTime
            : (total?.enough ?? false) || (onOwnWord && _tookItsTime));
    _partRun = !withoutMic && whole && total != null;
    _partGood = switch (task.part) {
      null => false,
      VoiceTaskPart(ownWord: true, :final atLeast) =>
        score == null
            ? _sungFor >= atLeast
            : whole && (!withoutMic || _tookItsTime),
      _ => _partPassedNow(),
    };
    _figures += _repeats;
    if (task.rules.isFast && _figures + _repeats > kVoiceFastRuns) {
      _figures = 0;
      _restUntil = clock().add(const Duration(minutes: 1));
      _rest?.cancel();
      _rest = Timer(const Duration(minutes: 1), _changed);
    }
    final kept = next;
    await _write(
      (s) => s
          .copyWith(
            temporaryDo: kept.temporaryDo,
            speakingPitch: kept.speakingPitch,
            slidesOn: kept.slidesOn,
            slides: kept.slides,
            cracksOn: kept.cracksOn,
            cracks: kept.cracks,
          )
          .stopped(clock()),
    );
    singing = false;
    asking = true;
    _finishing = false;
    _changed();
  }

  /// Nothing is measured without the microphone, but a line that ended sooner
  /// than it lasts was not sung.
  bool get _tookItsTime =>
      item + 1 >= task.items.length &&
      _sungFor.inMilliseconds >= (length ?? 0) * task.items.length * 1000;

  Duration get _sungFor => clock().difference(state!.runningSince ?? clock());

  // The own pitch and range --------------------------------------------------

  VoiceState _withPitch(VoiceState s, int note) =>
      task.kind == VoiceTaskKind.speaking
      ? s.copyWith(speakingPitch: note)
      : s.copyWith(temporaryDo: note);

  /// The fallback without a microphone: the person names the note.
  Future<void> choosePitch(int note) async {
    saved = note;
    heardTooFew = false;
    await _write((s) => _withPitch(s, note));
    await finish();
  }

  VoiceDirection? get direction => voiceDirectionFor(state!, clock());

  /// [note] is the last easy one.
  Future<void> measured(VoiceDirection d, int note) async {
    await _write((s) {
      final next = voiceMeasured(s, d, note, clock());
      saved = d == VoiceDirection.down ? next.low : next.high;
      return next;
    });
    await finish();
  }

  // The question ---------------------------------------------------------------

  Future<void> answer(VoiceFeeling f, {int? note}) async {
    _beforeFeeling = state;
    feeling = f;
    asking = false;
    _easyBefore = _easyRuns;
    _easyRuns = f == VoiceFeeling.easy ? _easyRuns + (_wholeRun ? 1 : 0) : 0;
    await _write((s) {
      final next = s.felt(f, clock(), note: note);
      if (!partPassed) return next;
      return _keptPart(next);
    });
  }

  /// "A tap by mistake can be undone on the same screen."
  Future<void> undo() async {
    if (_beforeNo case final before?) {
      _beforeNo = null;
      return _write((_) => before);
    }
    final before = _beforeFeeling;
    if (before == null) return;
    _beforeFeeling = null;
    feeling = null;
    marked.clear();
    if (task.part case final part? when !part.ownWord) {
      _partGood = _partPassedNow();
    }
    asking = true;
    _easyRuns = _easyBefore;
    await _write((_) => before);
  }

  @override
  void dispose() {
    _disposed = true;
    _secondTicks?.cancel();
    _rest?.cancel();
    _limit?.cancel();
    if (singing) {
      // Leaving ends the clock; the question waits for the next visit.
      unawaited(
        update(
          (s) => s.stopped(clock()),
        ).then<void>((_) {}, onError: (Object _) {}),
      );
    }
    tracker
      ..removeListener(_onTracker)
      ..dispose();
    listen
      ..removeListener(_onListen)
      ..dispose();
    super.dispose();
  }
}
