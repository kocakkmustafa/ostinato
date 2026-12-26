import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motion_account/motion_account.dart';
import 'package:ostinato/app/account_connection.dart';
import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/practice/loop/practice_score.dart';
import 'package:ostinato/app/screens/settings_screen.dart';
import 'package:ostinato/app/voice/voice_age.dart';
import 'package:ostinato/app/voice/voice_gate.dart';
import 'package:ostinato/app/voice/voice_judge.dart';
import 'package:ostinato/app/voice/voice_key.dart';
import 'package:ostinato/app/voice/voice_rules.dart';
import 'package:ostinato/app/voice/voice_session.dart';
import 'package:ostinato/app/voice/voice_state.dart';
import 'package:ostinato/app/voice/voice_store.dart';
import 'package:ostinato/app/voice/voice_task.dart';
import 'package:ostinato/app/voice/voice_tone.dart';
import 'package:ostinato/app/voice/voice_tracker.dart';
import 'package:ostinato_audio/ostinato_audio.dart';

final Map<String, V1Lesson> _voc = {
  for (final f in Directory('content/v1/voc').listSync())
    if (f is File && f.path.endsWith('.json'))
      if (V1Lesson.fromJson(jsonDecode(f.readAsStringSync())) case final l)
        l.id: l,
};

final _noon = DateTime(2026, 12, 23, 12);
final _ready = VoiceState(
  introVersion: kVoiceIntroVersion,
  adult: true,
  easyOn: voiceDay(_noon),
  speakingPitch: 55,
  low: 50,
  high: 67,
  lowOn: '2026-12-10',
  highOn: '2026-12-11',
);

/// A fake microphone whose sound somebody else can take away.
final class _Source implements AudioSource {
  final _inner = FakeAudioSource();
  final _status = StreamController<AudioSurfaceState>.broadcast();

  void pushChunk(List<double> samples) => _inner.pushChunk(samples);
  void cut() => _status.add(const AudioStopped());
  set permissionGranted(bool v) => _inner.permissionGranted = v;
  set route(AudioRoute v) => _inner.route = v;
  set permissionPermanentlyDenied(bool v) =>
      _inner.permissionPermanentlyDenied = v;

  @override
  Stream<AudioChunk> get chunks => _inner.chunks;
  @override
  Stream<AudioSurfaceState> get status => _status.stream;
  @override
  Future<void> start({required int sampleRate}) {
    _inner.status.listen(_status.add);
    return _inner.start(sampleRate: sampleRate);
  }

  @override
  Future<void> stop() => _inner.stop();
}

/// One session on a fake microphone and a clock of its own.
final class _Rig {
  _Rig(String id, {VoiceState? state}) : kept = state ?? _ready {
    tracker = VoiceTracker(source: source);
    session = VoiceSession(
      task: VoiceTask.of(_voc[id]!, random: math.Random(1))!,
      update: (change) async {
        if (broken) throw const FileSystemException('full');
        return kept = change(kept);
      },
      accountAdult: () async => account,
      restricted: () async => held,
      stopSignalsPassed: true,
      tracker: tracker,
      clock: () => now,
    );
  }

  final source = _Source();
  VoiceState kept;
  bool broken = false;
  bool? account;
  bool held = false;
  DateTime now = _noon;
  late final VoiceTracker tracker;
  late final VoiceSession session;

  Future<void> settle() => Future<void>.delayed(Duration.zero);

  /// Sings [tones] (times from the first beat) after the count-in.
  Future<void> sing(List<VoiceTone> tones, {double? seconds}) async {
    await session.open();
    session.beginRun();
    final wait = session.countIn;
    await tracker.start(countIn: wait, length: session.length);
    await settle();
    final after = seconds ?? (session.length ?? 0) + 1;
    final pcm = [
      ...List.filled((wait * 44100).round(), 0.0),
      ...renderVoiceTones(tones, sampleRate: 44100),
      ...List.filled((after * 44100).round(), 0.0),
    ];
    for (var i = 0; i + 4410 <= pcm.length && tracker.isActive; i += 4410) {
      source.pushChunk(pcm.sublist(i, i + 4410));
      await settle();
    }
    await settle();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('tasks', () {
    test('every lesson with the microphone code has a task', () {
      final kinds = <VoiceTaskKind, int>{};
      for (final l in _voc.values) {
        final task = VoiceTask.of(l);
        if (l.practice.measurement.any(const {'M', 'M!'}.contains)) {
          expect(task, isNotNull, reason: l.id);
        }
        if (task == null) continue;
        kinds.update(task.kind, (n) => n + 1, ifAbsent: () => 1);
        expect(task.compares, task.items.isNotEmpty, reason: l.id);
        expect(task.firstTempo, inInclusiveRange(30, 160), reason: l.id);
        if (task.rules.isFast) expect(task.firstTempo, lessThanOrEqualTo(60));
      }
      expect(_voc, hasLength(240));
      expect(kinds.keys.toSet(), VoiceTaskKind.values.toSet());
      expect(kinds[VoiceTaskKind.measure], 2);
    });

    test('another course has none', () {
      final gtr = Directory('content/v1/gtr').listSync().whereType<File>();
      final l = V1Lesson.fromJson(jsonDecode(gtr.first.readAsStringSync()));
      expect(VoiceTask.of(l), isNull);
    });

    test('new notes always fit the range, whole', () {
      for (var seed = 0; seed < 25; seed++) {
        for (final l in _voc.values) {
          final task = VoiceTask.of(l, random: math.Random(seed));
          if (task == null ||
              (task.kind != VoiceTaskKind.echo &&
                  task.kind != VoiceTaskKind.read)) {
            continue;
          }
          for (final line in task.items) {
            if (line.events.first.kind == PracticeEventKind.onset) continue;
            final plan = voicePlan(
              line,
              _ready,
              task.rules,
              bpm: task.firstTempo,
            );
            expect(plan.kind, VoicePlanKind.whole, reason: l.id);
          }
        }
      }
    });
  });

  group('the pitch line', () {
    test('follows a voice and ends with the line', () async {
      final r = _Rig('voc-s1-m02-03');
      await r.tracker.start(countIn: 1, length: 1);
      await r.settle();
      final pcm = [
        ...List.filled(44100, 0.0),
        ...renderVoiceTones([(at: 0, midi: 57, seconds: 1)], sampleRate: 44100),
        ...List.filled(44100, 0.0),
      ];
      for (var i = 0; i + 4410 <= pcm.length; i += 4410) {
        r.source.pushChunk(pcm.sublist(i, i + 4410));
        await r.settle();
      }
      expect(r.tracker.phase, VoicePhase.finished);
      final sung = [
        for (final p in r.tracker.curve)
          if (p.at > .2 && p.at < .8) p.midi,
      ];
      expect(sung.length, greaterThan(20));
      for (final m in sung) {
        expect(m, closeTo(57, .3));
      }
      final before = r.tracker.curve.where((p) => p.at < -.1);
      expect(before.every((p) => p.midi == null), isTrue);
      r.session.dispose();
    });

    Future<void> refused(
      void Function(_Source source) prepare,
      VoicePhase phase,
    ) async {
      final r = _Rig('voc-s1-m02-03');
      prepare(r.source);
      await r.session.load();
      await r.sing([(at: 0, midi: 57, seconds: 1)]);
      expect(r.tracker.phase, phase);
      expect(r.session.singing, isFalse);
      expect(r.session.asking, isFalse);
      expect(r.kept.runningSince, isNull);
      expect(r.session.gate.step, VoiceGateStep.open);
      r.session.dispose();
    }

    test('refused: nothing was sung, so no time and no question', () async {
      await refused(
        (s) => s.route = AudioRoute.bluetooth,
        VoicePhase.unsupportedInput,
      );
      await refused(
        (s) => s.permissionGranted = false,
        VoicePhase.permissionDenied,
      );
      await refused(
        (s) => s
          ..permissionGranted = false
          ..permissionPermanentlyDenied = true,
        VoicePhase.permissionDeniedPermanent,
      );
    });

    test('an input that never says what it is is not followed', () async {
      final r = _Rig('voc-s1-m02-03')..source.route = AudioRoute.unknown;
      await r.tracker.start(countIn: 1, length: 1);
      await r.settle();
      for (var i = 0; i < 25; i++) {
        r.source.pushChunk(List.filled(4410, 0));
        await r.settle();
      }
      expect(r.tracker.phase, VoicePhase.unsupportedInput);
      r.session.dispose();
    });
  });

  test('a rhythm line is compared by its starts, not by its pitch', () {
    final score = PracticeScore.parse('4/4: q q ee q');
    const starts = [0.0, 1.0, 2.0, 2.5, 3.0];
    List<VoicePoint> curve(double late) => [
      for (var i = 0; i < 420; i++)
        (
          at: i / 100,
          midi:
              starts.any((s) => i / 100 >= s + late && i / 100 < s + late + .3)
              ? 50.0 + i % 7
              : null,
        ),
    ];
    VoiceResult judge(List<VoicePoint> c) =>
        judgeVoiceRhythm(score: score, curve: c, bpm: 60, level: 2);
    expect(judge(curve(0)).matched, 5);
    expect(judge(curve(.2)).passed, isTrue, reason: 'one shift for the line');
    expect(judge(const []).enough, isFalse);
  });

  group('one visit', () {
    test('six notes: the question comes before the score', () async {
      final r = _Rig('voc-s1-m02-03');
      final s = r.session;
      await s.load();
      for (var i = 0; i < 6; i++) {
        expect(s.asking, isFalse);
        final note = s.plan!.notes.single;
        await r.sing([(at: 0, midi: note.toDouble(), seconds: 1.6)]);
        r.now = r.now.add(const Duration(seconds: 10));
      }
      expect(s.asking, isTrue);
      expect(s.singing, isFalse);
      expect(s.sungWell, isFalse);
      expect(r.kept.runningSince, isNotNull);
      await s.answer(VoiceFeeling.easy);
      expect(s.sungWell, isTrue);
      expect(s.total!.sung, 6);
      expect(s.total!.passed, isTrue);
      s.dispose();
    });

    test('a tap by mistake can be undone; a real stop closes', () async {
      final r = _Rig('voc-s1-m02-03');
      final s = r.session;
      await s.load();
      await s.open();
      await s.finish();
      await s.answer(VoiceFeeling.sign);
      expect(s.gate.step, VoiceGateStep.closed);
      expect(s.sungWell, isFalse);
      await s.undo();
      expect(s.asking, isTrue);
      expect(s.canUndo, isFalse);
      expect(r.kept.openAgainAt, isNull);
      await s.answer(VoiceFeeling.tired);
      expect(s.gate.step, VoiceGateStep.closed);
      expect(await s.open(), isFalse);
      s.dispose();
    });

    test('a left-out note is not sung again today', () async {
      final r = _Rig('voc-s1-m02-03');
      final s = r.session;
      await s.load();
      await s.open();
      await s.finish();
      final note = s.sungPitches.first;
      await s.answer(VoiceFeeling.oneNote, note: note);
      expect(s.sungWell, isTrue);
      expect(s.sungNotes, isEmpty);
      s.dispose();
    });

    test('a disk that keeps nothing closes singing', () async {
      final r = _Rig('voc-s1-m02-03');
      await r.session.load();
      r.broken = true;
      expect(await r.session.open(), isFalse);
      expect(r.session.unreadable, isTrue);
      r.session.dispose();
    });

    test('a younger account is kept as no', () async {
      final r = _Rig('voc-s1-m02-03')..account = false;
      await r.session.load();
      expect(r.session.gate.step, VoiceGateStep.underAge);
      expect(r.kept.younger, isTrue);
      expect(r.kept.limitsOnly(_noon)!.younger, isTrue);
      r.session.dispose();
    });

    test('a held device closes the visit and is not kept', () async {
      final r = _Rig('voc-s1-m02-03')..held = true;
      await r.session.load();
      expect(r.session.gate.step, VoiceGateStep.underAge);
      expect(r.kept.younger, isFalse);
      expect(r.kept.adult, isTrue);
      r.held = false;
      await r.session.load();
      expect(r.session.gate.step, VoiceGateStep.open);
      r.session.dispose();
    });

    test('the limit ends the task after the line', () async {
      final r = _Rig('voc-s1-m02-03');
      final s = r.session;
      await s.load();
      await s.open();
      r.now = r.now.add(kVoiceBlock);
      await r.sing([(at: 0, midi: 57, seconds: 1)]);
      expect(s.asking, isTrue);
      expect(s.item, 0);
      expect(r.kept.blockSeconds, kVoiceBlock.inSeconds);
      s.dispose();
    });

    test('three hums give the first own pitch', () async {
      final r = _Rig(
        kVoiceFirstHum,
        state: VoiceState(
          introVersion: kVoiceIntroVersion,
          adult: true,
          easyOn: voiceDay(_noon),
        ),
      );
      final s = r.session;
      await s.load();
      expect(s.score, isNull);
      expect(s.sample, isEmpty);
      await r.sing([
        (at: 0, midi: 52, seconds: 1.6),
        (at: 2.2, midi: 53, seconds: 1.6),
        (at: 4.4, midi: 54, seconds: 1.6),
      ], seconds: 2);
      expect(s.asking, isTrue);
      expect(r.kept.temporaryDo, 53);
      expect(r.kept.speakingPitch, isNull);
      s.dispose();
    });

    test('too few sounds save nothing; the note can be chosen', () async {
      final r = _Rig(kVoiceSpeakingPitch);
      final s = r.session;
      await s.load();
      await r.sing([(at: 0, midi: 52, seconds: .5)], seconds: 1);
      expect(s.singing, isTrue);
      await s.finish();
      expect(s.heardTooFew, isTrue);
      await s.answer(VoiceFeeling.easy);
      await s.choosePitch(48);
      expect(r.kept.speakingPitch, 48);
      s.dispose();
    });

    test('slides are counted for the day', () async {
      final r = _Rig('voc-s1-m02-01');
      final s = r.session;
      await s.load();
      s.withoutMic = true;
      await s.open();
      await s.finish();
      expect(r.kept.slidesToday(_noon), 4);
      s.dispose();
    });

    test('a fast lesson gets faster only after two easy runs', () async {
      final fast = _voc.values.firstWhere(
        (l) =>
            l.safety.contains('V5') &&
            !l.id.startsWith('voc-s4-m15') &&
            VoiceTask.of(l)?.kind == VoiceTaskKind.line,
      );
      final r = _Rig(fast.id);
      final s = r.session;
      await s.load();
      expect(s.canFaster, isFalse);
      for (var i = 0; i < 2; i++) {
        expect(await s.open(), isTrue);
        await s.finish(whole: false);
        await s.answer(VoiceFeeling.easy);
        r.now = r.now.add(const Duration(minutes: 2));
      }
      expect(s.canFaster, isFalse, reason: 'stopped runs do not count');
      s.withoutMic = true;
      for (var i = 0; i < 2; i++) {
        expect(await s.open(), isTrue);
        r.now = r.now.add(Duration(seconds: s.length!.ceil()));
        await s.finish();
        await s.answer(VoiceFeeling.easy);
        r.now = r.now.add(const Duration(minutes: 2));
      }
      expect(s.canFaster, isTrue);
      await s.undo();
      await s.answer(VoiceFeeling.easy);
      expect(s.canFaster, isTrue);
      final before = s.bpm;
      s.changeTempo(kVoiceFastStep);
      expect(s.bpm, before + 5);
      expect(s.canFaster, isFalse);
      s.dispose();
    });

    // O2-156-READ: the texts say "up to ♩=72" and "♩=55 first".
    test('the tempo buttons reach the tempos a lesson names', () async {
      for (final id in [
        'voc-s3-m14-08',
        'voc-s3-m14-09',
        'voc-s4-m17-11',
        'voc-s4-m17-12',
      ]) {
        final r = _Rig(id);
        final s = r.session;
        await s.load();
        expect(s.tempo, 60, reason: id);
        s.tempo = 70;
        if (s.task.rules.isFast) {
          // Question 20: faster only after two easy runs.
          s.withoutMic = true;
          for (var i = 0; i < 2; i++) {
            expect(await s.open(), isTrue, reason: id);
            r.now = r.now.add(Duration(seconds: s.length!.ceil()));
            await s.finish();
            await s.answer(VoiceFeeling.easy);
            r.now = r.now.add(const Duration(minutes: 2));
          }
        }
        s.changeTempo(kVoiceFastStep);
        expect(s.tempo, 72, reason: id);
        final down = [
          for (var i = 0; i < 4; i++) (s..changeTempo(-kVoiceFastStep)).tempo,
        ];
        expect(down, [67, 62, 60, 55], reason: id);
        s.dispose();
      }
    });

    test('the microphone goes away while singing: the time counts', () async {
      final r = _Rig('voc-s1-m02-01');
      final s = r.session;
      await s.load();
      await s.open();
      s.beginRun();
      await r.tracker.start(countIn: s.countIn, length: s.length);
      await r.settle();
      for (var i = 0; i < 40; i++) {
        r.source.pushChunk(List.filled(4410, 0));
        await r.settle();
      }
      expect(r.tracker.phase, VoicePhase.singing);
      r.now = r.now.add(const Duration(seconds: 50));
      r.source.cut();
      await r.settle();
      await r.settle();
      expect(s.singing, isFalse);
      expect(s.asking, isTrue);
      expect(r.kept.secondsByDay[voiceDay(_noon)], 50);
      s.dispose();
    });

    test('the marks of a line do not go on to the next one', () async {
      final r = _Rig('voc-s2-m09-01');
      final s = r.session;
      await s.load();
      await r.sing([(at: 0, midi: 55, seconds: .4)]);
      expect(s.item, 1);
      expect(s.result, isNull);
      s.dispose();
    });

    test('a task without a line waits for pitch and range', () async {
      for (final l in _voc.values) {
        final task = VoiceTask.of(l);
        if (task?.kind != VoiceTaskKind.free) continue;
        if (l.id == 'voc-s1-m01-03' || l.id == 'voc-s1-m01-08') continue;
        expect(task!.span != null || task.needsRange, isTrue, reason: l.id);
      }
      Future<bool> opens(String id, VoiceState state) async {
        final r = _Rig(id, state: state);
        await r.session.load();
        final open = await r.session.open();
        r.session.dispose();
        return open;
      }

      final none = VoiceState(
        introVersion: kVoiceIntroVersion,
        adult: true,
        easyOn: voiceDay(_noon),
      );
      final pitch = none.copyWith(speakingPitch: 55);
      expect(await opens('voc-s1-m03-09', none), isFalse);
      expect(await opens('voc-s1-m03-09', pitch), isTrue);
      expect(await opens('voc-s1-test', pitch), isFalse);
      expect(await opens('voc-s1-test', _ready), isTrue);
      expect(await opens('voc-s4-m17-09', pitch), isFalse);
      final last = _Rig('voc-s4-test');
      await last.session.load();
      expect(last.session.ownWindow, (low: 53, high: 64));
      expect(await last.session.open(), isTrue);
      last.session.dispose();
      final edges = _Rig(kVoiceSoftEdges, state: _ready.copyWith(high: 70));
      await edges.session.load();
      expect(edges.session.fit!.notes, [60, 53, 67, 53]);
      edges.session.dispose();
    });

    test('a held sound is timed to its breath', () async {
      final r = _Rig('voc-s1-m02-01');
      await r.session.load();
      var longest = 0.0;
      r.tracker.addListener(
        () => longest = math.max(longest, r.session.heldFor),
      );
      await r.sing([
        (at: 0.0, midi: 57.0, seconds: 1.0),
        (at: 1.3, midi: 57.0, seconds: .7),
      ], seconds: 3);
      expect(longest, closeTo(1, .1));
      expect(r.session.heldFor, 0);
      r.session.dispose();
    });

    test('cracks of a lesson are kept for the day', () async {
      final r = _Rig(
        'voc-s1-m02-01',
        state: _ready.cracked('voc-s1-m02-01', 1, _noon),
      );
      final s = r.session;
      await s.load();
      await s.open();
      expect(s.cracks, 1);
      s.cracks = 2;
      await s.finish();
      expect(r.kept.cracksToday('voc-s1-m02-01', _noon), 2);
      expect(r.kept.slidesToday(_noon), kVoiceSlidesPerDay);
      s.dispose();
    });

    test('a "no" by mistake can be taken back', () async {
      final r = _Rig(
        kVoiceSpeakingPitch,
        state: const VoiceState(introVersion: kVoiceIntroVersion),
      );
      final s = r.session;
      await s.load();
      await s.setAdult(false);
      expect(s.gate.step, VoiceGateStep.underAge);
      await s.undo();
      expect(s.gate.step, VoiceGateStep.askAge);
      await s.setAdult(true);
      expect(s.canUndo, isFalse);
      await s.answerDay(false);
      expect(s.gate.step, VoiceGateStep.closed);
      await s.undo();
      expect(s.gate.step, VoiceGateStep.askDay);
      expect(r.kept.openAgainAt, isNull);
      s.dispose();
    });

    test('measuring keeps the last easy note', () async {
      final r = _Rig(
        kVoiceMeasureFirst,
        state: VoiceState(
          introVersion: kVoiceIntroVersion,
          adult: true,
          easyOn: voiceDay(_noon),
          speakingPitch: 55,
        ),
      );
      final s = r.session;
      await s.load();
      await s.open();
      await s.measured(s.direction!, 51);
      expect(r.kept.low, 51);
      expect(s.saved, 51);
      expect(s.direction, isNull);
      expect(s.asking, isTrue);
      s.dispose();
    });
  });

  test('the age that is already known', () async {
    Future<bool?> ask(Future<MotionAgeStatus> Function()? read) =>
        voiceAccountAdult(
          AccountConnection(
            userId: ValueNotifier<String?>(null),
            pageBuilder: (_) => throw UnimplementedError(),
            ageStatus: read,
          ),
          now: _noon,
        );
    MotionAgeStatus born(int year) => MotionAgeStatus(
      declaration: MotionAgeDeclaration(
        birthYear: year,
        birthMonth: 1,
        countryCode: 'TR',
        policyVersion: '1',
      ),
      consent: MotionParentalConsent.none,
    );
    expect(await ask(() async => born(1990)), isTrue);
    expect(await ask(() async => born(2010)), isFalse);
    expect(await ask(null), isNull);
    expect(await ask(() async => throw StateError('offline')), isNull);
  });

  test('"Reset my progress" removes the own pitches', () async {
    final root = Directory.systemTemp.createTempSync('o2_155');
    addTearDown(() => root.deleteSync(recursive: true));
    final store = VoiceStore(directoryProvider: () async => root);
    await store.update((_) => _ready);
    await ProgressResetSettingCard.resetDevice(
      null,
      directoryProvider: () async => root,
    );
    final left = await store.load();
    expect(left.speakingPitch, isNull);
    expect(left.adult, isNull);
  });
}
