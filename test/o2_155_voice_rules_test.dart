import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/practice/loop/practice_score.dart';
import 'package:ostinato/app/voice/voice_gate.dart';
import 'package:ostinato/app/voice/voice_judge.dart';
import 'package:ostinato/app/voice/voice_key.dart';
import 'package:ostinato/app/voice/voice_range.dart';
import 'package:ostinato/app/voice/voice_rules.dart';
import 'package:ostinato/app/voice/voice_state.dart';
import 'package:ostinato/app/voice/voice_store.dart';
import 'package:ostinato/app/voice/voice_tone.dart';

/// O2-155 — the safety rules of the voice course as code (rows 2 to 5, 11, 14,
/// 16). Every date is local, as the rules speak of the person's own day.
void main() {
  final noon = DateTime(2026, 12, 23, 12);
  const song = VoiceTaskRules(lessonId: 'voc-s2-m06-01', safety: ['V2']);
  const loud = VoiceTaskRules(lessonId: 'voc-s2-m08-01', safety: ['V3']);
  const fast = VoiceTaskRules(lessonId: 'voc-s4-m17-05', safety: ['V5']);
  const edge = VoiceTaskRules(lessonId: 'voc-s4-m15-03');
  final ready = VoiceState(
    introVersion: kVoiceIntroVersion,
    adult: true,
    easyOn: voiceDay(noon),
    speakingPitch: 55,
    low: 50,
    high: 67,
    lowOn: '2026-12-10',
    highOn: '2026-12-11',
  );
  VoiceGate gate(
    VoiceState s, {
    VoiceTaskRules task = song,
    DateTime? now,
    bool? account,
    bool signals = true,
  }) => voiceGate(
    s,
    task,
    now ?? noon,
    accountAdult: account,
    stopSignalsPassed: signals,
  );

  group('the gate', () {
    test('unknown, younger and adult', () {
      expect(gate(const VoiceState()).step, VoiceGateStep.askAge);
      expect(gate(const VoiceState(adult: false)).step, VoiceGateStep.underAge);
      // The account knows better than a tap.
      expect(gate(ready, account: false).step, VoiceGateStep.underAge);
      final adult = gate(const VoiceState(), account: true);
      expect(adult.step, VoiceGateStep.intro);
      expect(adult.doctorList, isTrue);
      const quiet = VoiceTaskRules(lessonId: 'voc-s1-m01-01', voiced: false);
      expect(gate(const VoiceState(), task: quiet).step, VoiceGateStep.open);
    });

    test('the first text returns after thirty days without singing', () {
      final rested = ready.copyWith(
        lastSungAt: noon.subtract(const Duration(days: 31)),
      );
      expect(gate(rested).step, VoiceGateStep.intro);
      expect(gate(rested).doctorList, isFalse);
    });

    test('the day question belongs to one day', () {
      expect(gate(ready).step, VoiceGateStep.open);
      final next = noon.add(const Duration(days: 1));
      expect(gate(ready, now: next).step, VoiceGateStep.askDay);
      final no = ready.answeredDay(noon, easy: false);
      expect(gate(no).step, VoiceGateStep.closed);
      expect(gate(no).until, DateTime(2026, 12, 24, 6));
      final early = DateTime(2026, 12, 23, 2);
      expect(voiceStopForToday(early), DateTime(2026, 12, 24));
    });

    test('ten minutes, fifteen of silence, fifteen a day', () {
      var s = ready.started(noon, song);
      expect(gate(s).step, VoiceGateStep.askFeeling);
      final end = noon.add(const Duration(minutes: 10));
      s = s.stopped(end).felt(VoiceFeeling.easy, end);
      expect(gate(s, now: end).step, VoiceGateStep.blockRest);
      final again = end.add(const Duration(minutes: 15));
      expect(gate(s, now: again).step, VoiceGateStep.open);
      expect(gate(s, now: again).left, const Duration(minutes: 5));
      final last = again.add(const Duration(minutes: 5));
      s = s.started(again, song).stopped(last).felt(VoiceFeeling.easy, last);
      expect(gate(s, now: last).step, VoiceGateStep.dayDone);
      expect(gate(s, now: last).until, DateTime(2026, 12, 24));
    });

    test('a task is counted once, and a cut one as one block at most', () {
      final s = ready.started(noon, song);
      final cut = s.stopped(noon.add(const Duration(hours: 5)));
      expect(cut.secondsByDay[voiceDay(noon)], kVoiceBlock.inSeconds);
      final twice = cut.stopped(noon.add(const Duration(hours: 6)));
      expect(twice.secondsByDay, cut.secondsByDay);
    });

    test('the seventh day in a row is free', () {
      final s = ready.copyWith(
        secondsByDay: {for (var d = 17; d < 23; d++) '2026-12-$d': 60},
      );
      expect(gate(s).step, VoiceGateStep.weekDone);
    });

    test('stop signals before the first hum, own pitch before measuring', () {
      const hum = VoiceTaskRules(lessonId: kVoiceFirstHum);
      expect(
        gate(ready, task: hum, signals: false).step,
        VoiceGateStep.stopSignalsFirst,
      );
      expect(gate(ready, task: hum).step, VoiceGateStep.open);
      final noPitch = VoiceState(
        introVersion: kVoiceIntroVersion,
        adult: true,
        easyOn: voiceDay(noon),
      );
      const measure = VoiceTaskRules(lessonId: kVoiceMeasureFirst);
      expect(gate(noPitch, task: measure).step, VoiceGateStep.needsPitch);
    });

    test('range work: a fresh range, one edge lesson, a day between', () {
      expect(gate(ready, task: edge).step, VoiceGateStep.open);
      final old = ready.copyWith(lowOn: '2026-11-01');
      expect(gate(old, task: edge).step, VoiceGateStep.needsRange);
      const again = VoiceTaskRules(lessonId: kVoiceMeasureAgain);
      expect(gate(old, task: again).step, VoiceGateStep.open);
      final today = ready.copyWith(
        edgeOn: voiceDay(noon),
        edgeLesson: 'voc-s4-m15-02',
      );
      expect(gate(today, task: edge).step, VoiceGateStep.edgeTomorrow);
      expect(gate(today, task: edge).until, DateTime(2026, 12, 25));
      final before = ready.copyWith(edgeOn: '2026-12-22', edgeLesson: 'x');
      expect(gate(before, task: edge).until, DateTime(2026, 12, 24));
    });

    test('a clock set back does not close singing for weeks', () {
      final s = ready.copyWith(openAgainAt: DateTime(2027, 5));
      expect(gate(s).until, noon.add(kVoiceStopAfterSign));
    });
  });

  group('how it felt', () {
    VoiceState after(
      VoiceFeeling f, {
      VoiceTaskRules task = song,
      VoiceState? from,
    }) => (from ?? ready).started(noon, task).stopped(noon).felt(f, noon);

    test('the first tight throat is a pause, the second ends the day', () {
      final first = after(VoiceFeeling.tight);
      expect(first.openAgainAt, noon.add(kVoiceTightRest));
      final today = voiceStopForToday(noon);
      expect(after(VoiceFeeling.tight, from: first).openAgainAt, today);
      expect(after(VoiceFeeling.tight, task: fast).openAgainAt, today);
      expect(after(VoiceFeeling.tight, task: edge).openAgainAt, today);
    });

    test('a sign closes 48 hours and is never made shorter', () {
      final sign = after(VoiceFeeling.sign);
      expect(sign.openAgainAt, noon.add(kVoiceStopAfterSign));
      final then = after(VoiceFeeling.tired, from: sign);
      expect(then.openAgainAt, sign.openAgainAt);
      expect(sign.toJson().toString(), isNot(contains('sign')));
    });

    test('one note is left out for this day only', () {
      final s = ready
          .started(noon, song)
          .felt(VoiceFeeling.oneNote, noon, note: 64)
          .started(noon, song)
          .felt(VoiceFeeling.oneNote, noon, note: 62);
      expect(s.leftOutToday(noon), {62, 64});
      expect(s.leftOutToday(noon.add(const Duration(days: 1))), isEmpty);
      expect(gate(s).step, VoiceGateStep.open);
    });

    test('slides are counted by day', () {
      final s = ready.slid(noon).slid(noon);
      expect(s.slidesToday(noon), 2);
      expect(s.slidesToday(noon.add(const Duration(days: 1))), 0);
    });
  });

  group('the key', () {
    test('margins of R4', () {
      expect(song.margin, 2);
      expect(loud.margin, 3);
      expect(edge.margin, 0);
      const long = VoiceTaskRules(lessonId: 'voc-s4-m15-12', safety: ['V4']);
      expect(long.margin, 3);
      expect(voiceWindow(ready, song), (low: 52, high: 65));
    });

    test('without a range: around the own pitch, no other key', () {
      const s = VoiceState(speakingPitch: 55);
      expect(voiceWindow(s, song), (low: 53, high: 62));
      final fits = PracticeScore.parse('1-2-3-4-5-4-3-2-1');
      final plan = voicePlan(fits, s, song, bpm: 60);
      expect(plan.kind, VoicePlanKind.whole);
      expect(plan.doMidi, 55);
      expect(plan.notes.last, 55);
      final wide = PracticeScore.parse("1-3-5-1'");
      expect(
        voicePlan(wide, s, song, bpm: 60).kind,
        VoicePlanKind.waitForRange,
      );
      const none = VoiceState(temporaryDo: 57);
      expect(
        voicePlan(fits, none, song, bpm: 60).kind,
        VoicePlanKind.waitForPitch,
      );
      const early = VoiceTaskRules(lessonId: 'voc-s1-m01-05');
      expect(voicePlan(fits, none, early, bpm: 60).doMidi, 57);
      // One saved limit narrows the window at once.
      expect(voiceWindow(s.copyWith(low: 55), song), (low: 57, high: 62));
    });

    test('with a range every sung note stays inside, in the nearest key', () {
      final score = PracticeScore.parse("1-3-5-1'-5-3-1");
      final plan = voicePlan(score, ready, song, bpm: 60);
      expect(plan.kind, VoicePlanKind.whole);
      expect(plan.doMidi, 53);
      expect(plan.movedPhrases, isEmpty);
      expect(plan.notes.every((n) => n >= 52 && n <= 65), isTrue);
    });

    test('a wide tune: a phrase moves only after a rest, else it is left', () {
      final high = PracticeScore.parse("1 2 3 qr | 1' 2' 3' qr | 1 2 3 qr");
      final plan = voicePlan(high, ready, song, bpm: 60);
      expect(plan.kind, VoicePlanKind.whole);
      expect(plan.movedPhrases.values, [-1]);
      final wide = PracticeScore.parse("1 5, 5' qr | 1 2 3 qr | 1 5 3 qr");
      final part = voicePlan(wide, ready, song, bpm: 60);
      expect(part.kind, VoicePlanKind.part);
      expect(part.sungPhrases, {1, 2});
      for (final i in part.sungNotes(const {})) {
        expect(part.notes[i], inInclusiveRange(52, 65));
      }
      expect(part.sungNotes({part.notes[4]}), isNot(contains(4)));
      final far = PracticeScore.parse("1 5, 5' qr | 1 5, 5' qr | 1 2 3 qr");
      expect(
        voicePlan(far, ready, song, bpm: 60).kind,
        VoicePlanKind.listenOnly,
      );
    });

    test('no phrase is longer than one breath', () {
      final long = PracticeScore.parse(
        '1:w | 2:w | 3:w | 4:w | 5:w | 4:w | 3:w | 2:w',
      );
      final phrases = voicePhrases(long, bpm: 60);
      expect(phrases.length, greaterThan(1));
      for (final p in phrases) {
        final beats =
            long.events[p.to - 1].endBeat - long.events[p.from].startBeat;
        expect(beats, lessThanOrEqualTo(kVoiceLongestBreath));
      }
      expect(phrases.first.afterRest, isTrue);
      expect(phrases[1].afterRest, isFalse);
      expect(phrases.last.to, long.events.length);
    });
  });

  group('measuring', () {
    const start = VoiceState(speakingPitch: 55, adult: true);
    test('low first, high on another day, first caps', () {
      expect(voiceDirectionFor(start, noon), VoiceDirection.down);
      final low = voiceMeasured(start, VoiceDirection.down, 40, noon);
      expect(low.low, 50);
      expect(voiceDirectionFor(low, noon), isNull);
      final next = noon.add(const Duration(days: 1));
      expect(voiceDirectionFor(low, next), VoiceDirection.up);
      final both = voiceMeasured(low, VoiceDirection.up, 80, next);
      expect(both.high, 67);
      expect(both.widenedAt, isNull);
      final third = next.add(const Duration(days: 1));
      expect(voiceDirectionFor(both, third), VoiceDirection.down);
    });

    test('narrower at once, wider by two after seven days', () {
      final wider = voiceMeasured(ready, VoiceDirection.up, 75, noon);
      expect(wider.high, 69);
      final soon = noon.add(const Duration(days: 3));
      expect(voiceMeasured(wider, VoiceDirection.up, 75, soon).high, 69);
      expect(voiceMeasured(wider, VoiceDirection.up, 60, soon).high, 60);
      final later = noon.add(const Duration(days: 7));
      expect(voiceMeasured(wider, VoiceDirection.up, 75, later).high, 71);
    });

    test('the middle of the free sounds', () {
      expect(voiceMiddle([55, 80, 55.4], atLeast: 3), 55);
      expect(voiceMiddle([54, 56, 55, 57], atLeast: 3), 56);
      expect(voiceMiddle([55, 55], atLeast: 3), isNull);
      expect(voiceMiddle([5, 5, 5], atLeast: 3), isNull);
    });
  });

  group('the comparison', () {
    final score = PracticeScore.parse('1-2-3-2');
    // Under E3: notes of a proven class, the only ones that are compared.
    const notes = [43, 45, 47, 45];
    List<VoicePoint> curve(
      double? Function(int note) sing, {
      double late = 0,
    }) => [
      for (var t = 0.0; t < 4 + late; t += .02)
        (at: t, midi: t < late ? null : sing(math.min(3, (t - late).floor()))),
    ];
    VoiceResult judge(List<VoicePoint> c, {Set<int>? sung, int level = 1}) =>
        judgeVoice(
          score: score,
          notes: notes,
          sung: sung ?? {0, 1, 2, 3},
          curve: c,
          bpm: 60,
          level: level,
        );

    test('own octave, a late start and a breath cost nothing', () {
      expect(judge(curve((i) => notes[i] - 12.0)).passed, isTrue);
      expect(judge(curve((i) => notes[i] - 12.2, late: .3)).matched, 4);
      final breath = [
        for (final p in curve((i) => notes[i].toDouble()))
          (at: p.at, midi: p.at % 1 > .6 ? null : p.midi),
      ];
      expect(judge(breath).passed, isTrue);
    });

    test('silence is not a wrong note, and gives no pass', () {
      final r = judge(curve((i) => null));
      expect(r.notHeard, 4);
      expect(r.different, 0);
      expect(r.enough, isFalse);
      expect(r.passed, isFalse);
    });

    test('tolerance by level; only sung notes count', () {
      final sharp = curve((i) => notes[i] + .45);
      expect(judge(sharp).passed, isTrue);
      expect(judge(sharp, level: 2).passed, isFalse);
      expect(judge(sharp).notes.first.cents, closeTo(45, .01));
      final wrong = curve((i) => i == 2 ? 50 : notes[i].toDouble());
      final part = judge(wrong, sung: {0, 1, 3});
      expect(part.passed, isTrue);
      expect(part.notes[2].result, VoiceNoteResult.notSung);
      expect(judge(wrong, sung: {2}).passed, isFalse);
    });

    test('a jump is a hint; an octave slip of the reading is none', () {
      List<VoicePoint> line(List<double?> m) => [
        for (final (i, v) in m.indexed) (at: i * .02, midi: v),
      ];
      expect(voiceCracks(line([55, 56, 57, 58])), 0);
      expect(voiceCracks(line([55, 56, 62, 63])), 1);
      expect(voiceCracks(line([55, 67, 55])), 0);
      expect(voiceCracks(line([55, null, 62])), 0);
      // The window across the break reads nothing, or something of its own.
      List<VoicePoint> dense(List<double?> m) => [
        for (final (i, v) in m.indexed) (at: i * 256 / 22050, midi: v),
      ];
      expect(voiceCracks(dense([59, 59, 59, null, null, null, 67, 67, 67])), 1);
      expect(voiceCracks(dense([59, 59, 59, 48, 48, 67, 67, 67, 67])), 1);
      // A breath and a new note.
      expect(
        voiceCracks(
          dense([59, 59, 59, for (var i = 0; i < 6; i++) null, 67, 67, 67]),
        ),
        0,
      );
      // A reading that slips and comes back at once is no crack; a jump at the
      // very end of the curve is not known yet; a quick slide has no break.
      expect(voiceCracks(dense([55, 55, 55, 63, 55, 55, 55])), 0);
      expect(voiceCracks(dense([55, 55, 55, 55, 62])), 0);
      expect(voiceCracks(dense([for (var m = 50.0; m < 66; m += 1.5) m])), 0);
    });
  });

  group('the sample sound', () {
    test('has the asked pitch, stays quiet and repeats itself', () {
      const tones = [(at: 0.0, midi: 57.0, seconds: 1.0)];
      final a = renderVoiceTones(tones, sampleRate: 44100);
      expect(a, renderVoiceTones(tones, sampleRate: 44100));
      expect(a.map((v) => v.abs()).reduce(math.max), closeTo(.6, .001));
      expect(a.first.abs(), lessThan(.01));
      double power(double hz) {
        var re = 0.0, im = 0.0;
        for (var i = 0; i < 11025; i++) {
          final w = 2 * math.pi * hz * i / 44100;
          re += a[i] * math.cos(w);
          im += a[i] * math.sin(w);
        }
        return re * re + im * im;
      }

      expect(power(220), greaterThan(20 * power(207)));
    });

    test('refuses what is not a sung note', () {
      const good = [(at: 0.0, midi: 60.0, seconds: 1.0)];
      const low = [(at: 0.0, midi: 10.0, seconds: 1.0)];
      expect(
        () => renderVoiceTones([], sampleRate: 44100),
        throwsArgumentError,
      );
      expect(
        () => renderVoiceTones(low, sampleRate: 44100),
        throwsArgumentError,
      );
      expect(
        () => renderVoiceTones(good, sampleRate: 8000),
        throwsArgumentError,
      );
    });
  });

  group('the file', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('o2_155_'));
    tearDown(() => dir.deleteSync(recursive: true));
    VoiceStore store([DateTime? now]) =>
        VoiceStore(directoryProvider: () async => dir, now: () => now ?? noon);
    File file() => File('${dir.path}/${VoiceStore.fileName}');

    test('every field comes back', () async {
      final s = ready
          .copyWith(temporaryDo: 54, widenedAt: noon.toUtc())
          .slid(noon)
          .started(noon, edge)
          .stopped(noon.add(const Duration(minutes: 2)))
          .felt(VoiceFeeling.oneNote, noon, note: 60)
          .closedUntil(noon.toUtc())
          .started(noon.toUtc(), fast);
      await store().update((_) => s);
      expect((await store().load()).toJson(), s.toJson());
    });

    test('a damaged file closes today once, not for ever', () async {
      for (final bad in ['{', '[]', '{"schemaVersion":1,"voice":{"low":5}}']) {
        file().writeAsStringSync(bad);
        final first = await store().load();
        expect(first.openAgainAt, voiceStopForToday(noon));
        final later = await store(noon.add(const Duration(hours: 3))).load();
        expect(later.openAgainAt!.toLocal(), voiceStopForToday(noon));
      }
    });

    test('a file of a newer app is not touched', () async {
      file().writeAsStringSync('{"schemaVersion":2}');
      await expectLater(store().load(), throwsA(isA<VoiceStoreUnreadable>()));
      await expectLater(
        store().update((s) => s),
        throwsA(isA<VoiceStoreUnreadable>()),
      );
      expect(file().readAsStringSync(), '{"schemaVersion":2}');
      await store().reset();
      expect((await store().load()).openAgainAt!.isAfter(noon), isTrue);
    });

    test('a reset forgets the voice but not the limits of today', () async {
      await store().update((_) => ready);
      await store().reset();
      expect(file().existsSync(), isFalse);
      final end = noon.add(const Duration(minutes: 9));
      await store().update(
        (_) => ready
            .started(noon, song)
            .stopped(end)
            .felt(VoiceFeeling.tired, noon),
      );
      await store().reset();
      final s = await store().load();
      expect(s.low, isNull);
      expect(s.adult, isNull);
      expect(s.openAgainAt!.toLocal(), voiceStopForToday(noon));
      expect(s.secondsByDay, {voiceDay(noon): 540});
    });

    test('a reset keeps what is closed this week', () async {
      final yesterday = voiceDay(noon.subtract(const Duration(days: 1)));
      await store().update(
        (_) => ready.copyWith(
          adult: true,
          secondsByDay: {'2026-01-01': 60, yesterday: 60},
          leftOutOn: voiceDay(noon),
          leftOut: {60},
          edgeOn: yesterday,
          edgeLesson: 'voc-s4-m15-02',
          slidesOn: voiceDay(noon),
          slides: 8,
          cracksOn: voiceDay(noon),
          cracks: {'voc-s1-m02-01': 1},
          widenedAt: noon.subtract(const Duration(days: 2)),
        ),
      );
      await store().reset();
      final s = await store().load();
      expect(s.secondsByDay, {yesterday: 60});
      expect(s.leftOutToday(noon), {60});
      expect(s.edgeOn, yesterday);
      expect(s.slidesToday(noon), 8);
      expect(s.cracksToday('voc-s1-m02-01', noon), 1);
      expect(s.widenedAt, isNotNull);
      expect(s.adult, isNull);
      expect(s.high, isNull);
    });
  });

  test('one note that was not easy ends range work for the day', () {
    const edge = VoiceTaskRules(lessonId: 'voc-s4-m15-02', safety: ['V2']);
    final wide = ready.copyWith(
      low: 50,
      high: 70,
      lowOn: voiceDay(noon),
      highOn: voiceDay(noon),
    );
    const cool = VoiceTaskRules(lessonId: 'voc-s4-m15-13');
    VoiceGateStep after(
      VoiceFeeling f, {
      VoiceTaskRules sung = edge,
      VoiceTaskRules then = edge,
    }) => voiceGate(
      wide.started(noon, sung).stopped(noon).felt(f, noon, note: 60),
      then,
      noon,
      accountAdult: true,
      stopSignalsPassed: true,
    ).step;
    expect(after(VoiceFeeling.easy), VoiceGateStep.open);
    expect(after(VoiceFeeling.oneNote), VoiceGateStep.edgeTomorrow);
    expect(
      after(VoiceFeeling.oneNote, sung: cool, then: cool),
      VoiceGateStep.edgeTomorrow,
    );
    expect(after(VoiceFeeling.oneNote, sung: fast), VoiceGateStep.open);
    final morning = noon.add(const Duration(hours: 20));
    expect(
      wide
          .started(noon, cool)
          .stopped(noon)
          .felt(VoiceFeeling.oneNote, morning, note: 60)
          .rangeEndedOn,
      voiceDay(noon),
    );
  });

  test('the first-time text goes away after it was read again', () {
    final later = noon.add(const Duration(days: 40));
    VoiceGateStep step(VoiceState s, DateTime now) => voiceGate(
      s,
      song,
      now,
      accountAdult: true,
      stopSignalsPassed: true,
    ).step;
    final old = ready.copyWith(lastSungAt: noon);
    expect(step(old, later), VoiceGateStep.intro);
    final read = old.copyWith(introReadAt: later);
    expect(step(read, later), VoiceGateStep.askDay);
    expect(
      step(read, later.add(const Duration(days: 31))),
      VoiceGateStep.intro,
    );
  });

  test('a clock that ran ahead leaves nothing in the future', () {
    final ahead = noon.add(const Duration(days: 400));
    final s = ready
        .copyWith(lowOn: voiceDay(ahead), secondsByDay: {voiceDay(noon): 30})
        .started(ahead, song)
        .stopped(ahead.add(const Duration(minutes: 1)))
        .felt(VoiceFeeling.sign, ahead)
        .corrected(noon);
    expect(s.lastSungAt, noon);
    expect(s.openAgainAt, noon.add(kVoiceStopAfterSign));
    expect(s.secondsByDay, {voiceDay(noon): 60});
    expect(s.lowOn, voiceDay(noon));
    // The next run is counted although the last one seemed to be later.
    final next = s
        .copyWith(lastSungAt: ahead)
        .started(noon, song)
        .stopped(noon.add(const Duration(minutes: 1)));
    expect(next.secondsByDay, {voiceDay(noon): 120});
    expect(next.stopped(noon.add(const Duration(minutes: 5))), same(next));
  });
}
