import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/design/widgets.dart';
import 'package:ostinato/app/practice/loop/practice_score.dart';
import 'package:ostinato/app/practice/loop/reference_listen.dart';
import 'package:ostinato/app/voice/voice_key.dart';
import 'package:ostinato/app/voice/voice_marks.dart';
import 'package:ostinato/app/voice/voice_parts.dart';
import 'package:ostinato/app/voice/voice_parts_copy.dart';
import 'package:ostinato/app/voice/voice_parts_screen.dart';
import 'package:ostinato/app/voice/voice_rules.dart';
import 'package:ostinato/app/voice/voice_session.dart';
import 'package:ostinato/app/voice/voice_state.dart';
import 'package:ostinato/app/voice/voice_task.dart';
import 'package:ostinato/app/voice/voice_tone.dart';

import 'support/voice_screen_rig.dart';

/// Sixteen sung lines through the real pitch finder.
const _long = Timeout(Duration(minutes: 3));

/// O2-158: the parts of the level tests and checkpoints.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  VoiceTestPart part(String lesson, String key) =>
      VoiceTestPart.of(lesson).firstWhere((p) => p.key == key);

  VoiceTask make(
    String lesson,
    String key, {
    VoiceState? state,
    String? piece,
    int seed = 1,
  }) => part(lesson, key).task(
    voiceLesson(lesson),
    state ?? voiceReady,
    piece: piece == null ? null : voiceLesson(piece),
    random: math.Random(seed),
  );

  VoiceScreenRig rig(
    String lesson,
    String key, {
    String? piece,
    VoiceState? state,
  }) => VoiceScreenRig(
    lesson,
    state: state,
    task: make(lesson, key, piece: piece, state: state),
  );

  final low = voiceReady.copyWith(low: 45, high: 58, speakingPitch: 48);

  group('the list', () {
    test('every lesson that speaks of parts has them, counted like it', () {
      for (final f in Directory('content/v1/voc').listSync().cast<File>()) {
        final l = V1Lesson.fromJson(jsonDecode(f.readAsStringSync()));
        final text = l.explanation.map((e) => e.en).join(' ');
        final speaks =
            RegExp(r'\bpassed? parts? (is|are) kept').hasMatch(text) ||
            l.id == 'voc-s4-m19-20';
        expect(VoiceTestPart.of(l.id).isNotEmpty, speaks, reason: l.id);
      }
      const count = {
        'voc-s1-test': 4,
        'voc-s2-test': 5,
        'voc-s3-test': 5,
        'voc-s4-test': 5,
        'voc-s2-m09-15': 2,
        'voc-s4-m16-14': 3,
        'voc-s4-m19-20': 2,
        'voc-s4-m19-21': 2,
      };
      expect(VoiceTestPart.lessons.toSet(), count.keys.toSet());
      for (final MapEntry(key: id, value: n) in count.entries) {
        final parts = VoiceTestPart.of(id);
        expect(
          {for (final p in parts) p.number},
          {for (var i = 1; i <= n; i++) i},
          reason: id,
        );
        expect({for (final p in parts) p.key}, hasLength(parts.length));
        // The page behind it still has a voice part.
        expect(VoiceTask.of(voiceLesson(id)), isNotNull, reason: id);
      }
    });

    test('the pools are tunes whose source is written down', () {
      final works =
          (jsonDecode(File('docs/legal/voice-works.v1.json').readAsStringSync())
                  as Map<String, Object?>)['works']!
              as Map<String, Object?>;
      for (final id in VoiceTestPart.lessons) {
        for (final p in VoiceTestPart.of(id)) {
          for (final piece in p.pool) {
            expect(works, contains(piece));
            expect((works[piece]! as Map)['kind'], isNot('pool'));
            final l = voiceLesson(piece);
            expect(l.practice.sequence, isNotNull);
            final task = p.task(voiceLesson(id), voiceReady, piece: l);
            expect(task.firstTempo, l.practice.tempo!.target, reason: piece);
            expect(task.pulse, VoiceTask.of(l)!.pulse);
            expect(task.marks, same(VoiceMarks.of(piece)));
          }
        }
      }
    });
  });

  group('the lines', () {
    /// Every part without a pool, many times.
    void each(
      VoiceState state,
      void Function(VoiceTestPart p, VoiceTask task, String why) check,
    ) {
      for (final id in VoiceTestPart.lessons) {
        for (final p in VoiceTestPart.of(id)) {
          if (p.pool.isNotEmpty) continue;
          for (var seed = 0; seed < 60; seed++) {
            check(
              p,
              p.task(voiceLesson(id), state, random: math.Random(seed)),
              '$id ${p.key} $seed',
            );
          }
        }
      }
    }

    test('fit the person, also one with 13 half steps only', () {
      for (final state in [voiceReady, low]) {
        each(state, (p, task, why) {
          for (final line in [...task.items, ?task.span]) {
            final plan = voicePlan(line, state, task.rules, bpm: p.tempo);
            expect(plan.kind, VoicePlanKind.whole, reason: why);
            final w = voiceWindow(state, task.rules)!;
            for (final n in plan.notes) {
              expect(n, inInclusiveRange(w.low, w.high), reason: why);
            }
          }
        });
      }
    });

    test('have the length and the shape the lesson names', () {
      each(voiceReady, (p, task, why) {
        final bars = [for (final i in task.items) i.barCount];
        switch (p.key) {
          case 'melody' ||
              'dynamics' ||
              'sight' ||
              'articulation' ||
              'melisma' ||
              'harmony':
            expect(bars, [8], reason: why);
            expect(task.items.single.events.last.degree, 1, reason: why);
          case 'register':
            expect(bars, [4, 8], reason: why);
          case 'matching':
            expect(task.items, hasLength(8));
          case 'echo':
            expect(bars, [2, 2, 2], reason: why);
          case 'holding':
            expect(task.items, hasLength(2));
            for (final i in task.items) {
              expect(i.events.single.durationBeats * 60 / p.tempo, 3);
            }
            expect(
              task.items[0].events.single.degree,
              isNot(task.items[1].events.single.degree),
            );
          case 'range':
            final held = task.items.last.events.single;
            expect(
              held.durationBeats * 60 / p.tempo,
              inInclusiveRange(4, kVoiceLongestNote),
            );
        }
        // An accent or a loudness mark needs its bar.
        final all = task.items.firstOrNull;
        for (final bar in task.marks.loudness.keys) {
          expect(all!.barCount, greaterThanOrEqualTo(bar));
        }
      });
    });

    test('a wide voice gets the whole line, a small one the smaller', () {
      int top(VoiceTask t) => [
        for (final i in t.items)
          for (final e in i.events) degreeSemitones(e),
      ].reduce(math.max);
      expect(top(make('voc-s1-test', 'scale')), 12);
      expect(top(make('voc-s1-test', 'scale', state: low)), 9 - 1 + 1);
      final wide = voiceReady.copyWith(low: 45, high: 69);
      expect(top(make('voc-s4-test', 'range', state: wide)), 14);
      expect(top(make('voc-s4-test', 'range', state: low)), 7);
      expect(top(make('voc-s3-test', 'register', state: wide)), 12);
    });

    test('eight intervals of five kinds, up and down', () {
      final sizes = <int>{};
      each(voiceReady, (p, task, why) {
        if (!p.asksInterval) return;
        expect(task.items, hasLength(8));
        final here = {
          for (final i in task.items)
            (degreeSemitones(i.events[1]) - degreeSemitones(i.events[0])).abs(),
        };
        expect(here, {2, 3, 4, 5, 7}, reason: why);
        sizes.addAll([
          for (final i in task.items)
            degreeSemitones(i.events[1]) - degreeSemitones(i.events[0]),
        ]);
      });
      expect(sizes, containsAll([-7, -5, -4, -3, -2, 2, 3, 4, 5, 7]));
    });

    test('the second voice is a third above, with the same rhythm', () {
      each(voiceReady, (p, task, why) {
        if (p.key != 'harmony') {
          expect(task.backing, isNull);
          return;
        }
        final own = task.items.single, upper = task.backing!.secondScore!;
        expect(upper.events, hasLength(own.events.length), reason: why);
        for (final (i, e) in own.events.indexed) {
          expect(upper.events[i].degree, e.degree! + 2, reason: why);
          expect(upper.events[i].startBeat, e.startBeat);
        }
      });
    });

    test('every sound is short enough for the phone', () {
      final all = <(VoiceTestPart, String, VoiceTask)>[
        for (final id in VoiceTestPart.lessons)
          for (final p in VoiceTestPart.of(id))
            for (final piece in p.pool.isEmpty ? <String?>[null] : p.pool)
              (p, '$id ${p.key} $piece', make(id, p.key, piece: piece)),
      ];
      for (final (_, why, task) in all) {
        // The one long piece of the course: its sample stops earlier.
        if (why.endsWith('voc-s4-m19-10')) continue;
        for (final line in task.items) {
          final beat = 60 / (task.firstTempo * task.pulse);
          expect(
            line.totalBeats * beat + math.max(6, 2 * line.beatsPerBar * beat),
            lessThanOrEqualTo(kMaxStagedSeconds),
            reason: why,
          );
        }
      }
    });

    test('the sample of a very long piece stops at a bar', () async {
      final r = VoiceScreenRig('voc-s4-m19-10');
      addTearDown(r.session.dispose);
      await r.session.load();
      final s = r.session;
      expect(s.sampleCut, isTrue);
      expect(s.sampleBars, lessThan(s.score!.barCount));
      expect(s.sampleBars, greaterThan(20));
      final seconds =
          s.countIn + s.sampleBars! * s.score!.beatsPerBar * 60 / s.bpm;
      expect(seconds, lessThanOrEqualTo(kMaxStagedSeconds - .25));
      // Its own advice is to sing it slowly: the sample gets shorter in bars,
      // the person may still go slower.
      final tempo = s.tempo, bars = s.sampleBars!;
      expect(s.canSlower, isTrue);
      s.changeTempo(-5);
      expect(s.tempo, tempo - 5);
      expect(s.sampleBars, lessThan(bars));
      while (s.canSlower) {
        s.changeTempo(-5);
      }
      // Not without end: the line may outlast its block of singing.
      expect(s.tempo, 47);
      expect(s.countIn + s.length!, lessThanOrEqualTo(kVoiceLongestTake));
      expect(s.sampleBars, greaterThan(0));
      expect(
        s.countIn + s.sampleBars! * s.score!.beatsPerBar * 60 / s.bpm,
        lessThanOrEqualTo(kMaxStagedSeconds - .25),
      );
      final short = VoiceScreenRig('voc-s4-m19-14').session;
      addTearDown(short.dispose);
      await short.load();
      expect(short.sampleCut, isFalse);
    });

    test('only the runs are fast; a tune brings its own codes', () {
      final runs = make('voc-s4-test', 'melisma');
      expect(runs.rules.isFast, isTrue);
      expect(runs.firstTempo, kVoiceFastFirstTempo);
      expect(runs.fixedTempo, isFalse);
      expect(make('voc-s4-test', 'pentatonic').rules.isFast, isFalse);
      final tune = make('voc-s4-m19-21', 'vocalise', piece: 'voc-s4-m19-11');
      expect(tune.rules.safety, contains('V3'));
      expect(tune.fixedTempo, isTrue);
    });
  });

  group('one part', () {
    VoiceScreenRig deep(
      String lesson,
      String key, {
      VoiceState? state,
      String? piece,
    }) => rig(lesson, key, state: state ?? voiceDeep, piece: piece);

    Future<void> settle() => Future<void>.delayed(Duration.zero);

    /// Sings every line of the part; [off] half steps beside it in the first
    /// [wrong] lines.
    Future<void> sing(
      VoiceScreenRig r, {
      int wrong = 0,
      bool Function(int item, int note)? leave,
      double held = 1,
    }) async {
      final s = r.session;
      await s.load();
      await s.open();
      expect(s.singing, isTrue);
      for (var i = 0; i < s.task.items.length; i++) {
        final tones = [
          for (final (at: at, midi: m, seconds: d)
              in s.task.asksInterval
                  ? [
                      for (final (j, e) in s.score!.events.indexed)
                        (
                          at: e.startBeat * 60 / s.bpm,
                          midi: s.plan!.notes[j].toDouble(),
                          seconds: e.durationBeats * 60 / s.bpm * .95,
                        ),
                    ]
                  : s.sample)
            (at: at, midi: m + (i < wrong ? 1 : 0), seconds: d * held),
        ];
        final sung = [
          for (final (j, tone) in tones.indexed)
            if (!(leave?.call(i, j) ?? false)) tone,
        ];
        s.beginRun();
        final wait = s.countIn;
        await s.tracker.start(countIn: wait, length: s.length);
        await settle();
        final pcm = [
          ...List.filled((wait * 44100).round(), 0.0),
          if (sung.isNotEmpty) ...renderVoiceTones(sung, sampleRate: 44100),
          ...List.filled(
            ((sung.isEmpty ? s.length! : 0) * 44100).round() + 44100 * 5,
            0.0,
          ),
        ];
        for (
          var j = 0;
          j + 4410 <= pcm.length && s.tracker.isActive;
          j += 4410
        ) {
          r.source.pushChunk(pcm.sublist(j, j + 4410));
          await settle();
        }
        await settle();
      }
      expect(s.asking, isTrue);
    }

    test('passes, is kept, and can be taken back', () async {
      final r = deep('voc-s1-test', 'scale');
      addTearDown(r.session.dispose);
      await sing(r);
      expect(r.kept.partsOf('voc-s1-test'), isEmpty);
      await r.session.answer(VoiceFeeling.easy);
      expect(r.session.partPassed, isTrue);
      expect(r.kept.partsOf('voc-s1-test'), {'scale'});
      await r.session.undo();
      expect(r.session.partPassed, isFalse);
      expect(r.kept.partsOf('voc-s1-test'), isEmpty);
      // What felt wrong is no pass, however well it was sung.
      await r.session.answer(VoiceFeeling.tight);
      expect(r.kept.partsOf('voc-s1-test'), isEmpty);
    });

    test('2 of 3 echoes pass, 1 of 3 does not', timeout: _long, () async {
      for (final (wrong, passed) in [(1, true), (2, false)]) {
        final r = deep('voc-s2-m09-15', 'echo');
        await sing(r, wrong: wrong);
        await r.session.answer(VoiceFeeling.easy);
        expect(r.session.partPassed, passed, reason: '$wrong wrong');
        r.session.dispose();
      }
    });

    test('6 of 8 intervals pass, 5 do not', timeout: _long, () async {
      for (final (wrong, passed) in [(2, true), (3, false)]) {
        final r = deep('voc-s2-test', 'intervals');
        await sing(r, wrong: wrong);
        await r.session.answer(VoiceFeeling.easy);
        expect(r.session.partPassed, passed, reason: '$wrong wrong');
        r.session.dispose();
      }
    });

    test('a judged part without the microphone stays open', () async {
      final r = deep('voc-s1-test', 'scale');
      addTearDown(r.session.dispose);
      final s = r.session..withoutMic = true;
      await s.load();
      await s.open();
      r.now = r.now.add(const Duration(minutes: 1));
      await s.finish();
      await s.answer(VoiceFeeling.easy);
      expect(s.sungWell, isTrue);
      expect(r.kept.parts, isEmpty);
    });

    // Every line of a part is asked for, not most of its notes together.
    for (final (lesson, key, silent) in [
      ('voc-s4-test', 'range', 1),
      ('voc-s3-test', 'minor', 1),
      ('voc-s3-test', 'register', 0),
    ]) {
      test('$lesson $key: a line left out keeps the part open', () async {
        for (final out in [null, silent]) {
          final r = deep(lesson, key);
          await sing(r, leave: (item, _) => item == out);
          await r.session.answer(VoiceFeeling.easy);
          expect(r.session.partPassed, out == null, reason: '$out');
          r.session.dispose();
        }
      }, timeout: const Timeout(Duration(minutes: 4)));
    }

    test('an interval needs its second note', () async {
      final r = deep('voc-s2-test', 'intervals');
      addTearDown(r.session.dispose);
      await sing(r, leave: (_, note) => note == 1);
      await r.session.answer(VoiceFeeling.easy);
      expect(r.session.partPassed, isFalse);
    }, timeout: const Timeout(Duration(minutes: 4)));

    test('an interval with a note left out today does not count', () async {
      final whole = deep('voc-s2-test', 'intervals');
      addTearDown(whole.session.dispose);
      final notes = <int, List<int>>{};
      await sing(
        whole,
        leave: (item, _) {
          notes[item] = whole.session.plan!.notes;
          return false;
        },
      );
      await whole.session.answer(VoiceFeeling.easy);
      expect(whole.session.partPassed, isTrue);
      // The note most intervals share is left out: one note of each is sung.
      int sharing(int m) =>
          notes.values.where((n) => (n.first == m) != (n.last == m)).length;
      final out = notes.values
          .expand((n) => n)
          .reduce((a, b) => sharing(b) > sharing(a) ? b : a);
      expect(sharing(out), greaterThan(2));
      final r = deep(
        'voc-s2-test',
        'intervals',
        state: voiceDeep.copyWith(
          leftOutOn: voiceDay(voiceNoon),
          leftOut: {out},
        ),
      );
      addTearDown(r.session.dispose);
      await sing(r);
      await r.session.answer(VoiceFeeling.easy);
      expect(r.session.partPassed, isFalse);
    }, timeout: const Timeout(Duration(minutes: 4)));

    // O2-156-READ: the held note of the range part is one line of its own, and
    // a line without a note to sing cannot match.
    test('range: the held note left out today keeps the part open', () async {
      final task = make('voc-s4-test', 'range');
      final held = voicePlan(
        task.items.last,
        voiceDeep,
        task.rules,
        bpm: 76,
      ).notes.single;
      final r = deep(
        'voc-s4-test',
        'range',
        state: voiceDeep.copyWith(
          leftOutOn: voiceDay(voiceNoon),
          leftOut: {held},
        ),
      );
      addTearDown(r.session.dispose);
      await sing(r);
      await r.session.answer(VoiceFeeling.easy);
      expect(r.session.sungWell, isTrue);
      expect(r.session.partPassed, isFalse);
      expect(r.session.canPassToday, isFalse);
      r.now = r.now.add(const Duration(days: 1));
      expect(r.session.canPassToday, isTrue);
    }, timeout: _long);

    test('a part can pass while enough lines have their notes', () async {
      Future<bool> can(
        String lesson,
        String key,
        Set<int> Function(int) out,
      ) async {
        final task = make(lesson, key);
        final first = task.items.isEmpty
            ? 0
            : voicePlan(
                task.items.first,
                voiceDeep,
                task.rules,
                bpm: 60,
              ).notes.first;
        final r = deep(
          lesson,
          key,
          state: voiceDeep.copyWith(
            leftOutOn: voiceDay(voiceNoon),
            leftOut: out(first),
          ),
        );
        addTearDown(r.session.dispose);
        await r.session.load();
        return r.session.canPassToday;
      }

      Set<int> none(int _) => const {};
      Set<int> one(int note) => {note};
      Set<int> all(int _) => {for (var n = 30; n < 80; n++) n};
      expect(await can('voc-s1-test', 'holding', none), isTrue);
      expect(await can('voc-s1-test', 'holding', one), isFalse);
      expect(await can('voc-s1-test', 'scale', one), isTrue);
      expect(await can('voc-s2-test', 'echo', one), isTrue);
      expect(await can('voc-s2-test', 'intervals', all), isFalse);
      expect(await can('voc-s4-test', 'harmony', all), isTrue);
      expect(await can('voc-s4-test', 'improvisation', all), isTrue);
    });

    test('a held note has to be held', () async {
      for (final (held, passed) in [(1.0, true), (.45, false)]) {
        final r = deep('voc-s1-test', 'holding');
        await sing(r, held: held);
        await r.session.answer(VoiceFeeling.easy);
        expect(r.session.partPassed, passed, reason: '$held');
        r.session.dispose();
      }
    }, timeout: const Timeout(Duration(minutes: 4)));

    test('a piece that was sung is remembered with its part', () {
      final s = voiceDeep.partKept('a', 'piece1', piece: 'voc-s4-m19-02');
      expect(s.partsOf('a'), {'piece1', 'piece1=voc-s4-m19-02'});
      expect(s.partsCleared('a').partsOf('a'), isEmpty);
    });

    test('an improvisation counts on the own word', () async {
      final r = deep('voc-s4-m16-14', 'improvisation');
      addTearDown(r.session.dispose);
      final s = r.session..withoutMic = true;
      await s.load();
      expect(s.sample, hasLength(6));
      // Twelve bars are not sung in twenty seconds.
      await s.open();
      r.now = r.now.add(const Duration(seconds: 20));
      await s.finish();
      await s.answer(VoiceFeeling.easy);
      expect(s.partPassed, isFalse);
      expect(r.kept.parts, isEmpty);
      await s.open();
      r.now = r.now.add(const Duration(seconds: 30));
      await s.finish();
      await s.answer(VoiceFeeling.easy);
      expect(r.kept.partsOf('voc-s4-m16-14'), {'improvisation'});
    });

    test('the second voice: only a whole run counts', () async {
      for (final whole in [false, true]) {
        final r = deep('voc-s4-test', 'harmony');
        final s = r.session..withoutMic = true;
        await s.load();
        await s.open();
        if (whole) r.now = r.now.add(const Duration(minutes: 1));
        await s.finish();
        await s.answer(VoiceFeeling.easy);
        expect(s.partPassed, whole);
        s.dispose();
      }
    });

    test('a kept part survives the file; a reset clears it', () {
      final s = voiceDeep.partKept('a', 'x').partKept('a', 'y');
      final back = VoiceState.fromJson(
        jsonDecode(jsonEncode(s.toJson())) as Map<String, Object?>,
      );
      expect(back.partsOf('a'), {'x', 'y'});
      expect(back.partKept('b', 'z').partsCleared('a').parts, {
        'b': {'z'},
      });
      expect(
        s
            .closedUntil(voiceNoon.add(const Duration(hours: 40)))
            .limitsOnly(voiceNoon)!
            .parts,
        isEmpty,
      );
      expect(
        () => VoiceState.fromJson({
          'parts': {
            'a': [1],
          },
        }),
        throwsA(isA<TypeError>()),
      );
    });
  });

  group('the screens', () {
    Finder k(String key) => find.byKey(Key(key));
    Future<void> tap(WidgetTester t, String key) async {
      await t.tap(k(key));
      await t.pumpAndSettle();
    }

    Future<List<VoiceOutcome?>> open(WidgetTester t, Widget screen) async {
      t.view.physicalSize = const Size(800, 5000);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final out = <VoiceOutcome?>[];
      await t.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async => out.add(
                await Navigator.of(
                  context,
                ).push<VoiceOutcome>(MaterialPageRoute(builder: (_) => screen)),
              ),
              child: const Text('go'),
            ),
          ),
        ),
      );
      await t.tap(find.text('go'));
      await t.pumpAndSettle();
      return out;
    }

    testWidgets('part after part, then the lesson is sung', (t) async {
      var kept = voiceReady;
      final opened = <VoiceTask>[];
      final out = await open(
        t,
        VoicePartsScreen(
          lesson: voiceLesson('voc-s4-m19-21'),
          stopSignalsPassed: true,
          update: (change) async => kept = change(kept),
          loadPiece: (id) async => voiceLesson(id),
          openPart: (_, task) async {
            opened.add(task);
            kept = kept.partKept(task.lesson.id, task.part!.key);
            return VoiceOutcome.sung;
          },
        ),
      );
      expect(k('voice-part-song-open'), findsOneWidget);
      expect(k('voice-parts-done'), findsNothing);
      expect(find.text('Sakura Sakura'), findsOneWidget);
      await tap(t, 'voice-part-song-voc-s4-m19-17');
      expect(k('voice-part-song-kept'), findsOneWidget);
      expect(k('voice-part-song-voc-s4-m19-17'), findsNothing);
      await tap(t, 'voice-part-vocalise-voc-s4-m19-14');
      expect(
        [for (final o in opened) o.part!.piece!.id],
        ['voc-s4-m19-17', 'voc-s4-m19-14'],
      );
      expect(k('voice-parts-all'), findsOneWidget);
      await tap(t, 'voice-parts-done');
      expect(out, [VoiceOutcome.sung]);
    });

    testWidgets('the second piece is another one', (t) async {
      var kept = voiceReady.partKept(
        'voc-s4-m19-20',
        'piece1',
        piece: 'voc-s4-m19-02',
      );
      await t.pumpWidget(
        MaterialApp(
          home: VoicePartsScreen(
            lesson: voiceLesson('voc-s4-m19-20'),
            stopSignalsPassed: true,
            update: (change) async => kept = change(kept),
            loadPiece: (id) async => voiceLesson(id),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(k('voice-part-piece1-kept'), findsOneWidget);
      expect(k('voice-part-piece2-voc-s4-m19-02'), findsNothing);
      expect(k('voice-part-piece2-voc-s4-m19-03'), findsOneWidget);
    });

    testWidgets('start again clears what was kept', (t) async {
      var kept = voiceReady.partKept('voc-s1-test', 'scale');
      await open(
        t,
        VoicePartsScreen(
          lesson: voiceLesson('voc-s1-test'),
          stopSignalsPassed: true,
          update: (change) async => kept = change(kept),
        ),
      );
      expect(k('voice-part-scale-kept'), findsOneWidget);
      await tap(t, 'voice-parts-again');
      expect(k('voice-part-scale-open'), findsOneWidget);
      expect(kept.parts, isEmpty);
    });

    testWidgets('going on without singing closes only that part', (t) async {
      var kept = voiceReady;
      final screen = VoicePartsScreen(
        lesson: voiceLesson('voc-s1-test'),
        stopSignalsPassed: true,
        update: (change) async => kept = change(kept),
        openPart: (_, _) async => VoiceOutcome.withoutSinging,
      );
      final out = await open(t, screen);
      await tap(t, 'voice-part-matching');
      // The page stays and offers the other parts.
      expect(out, isEmpty);
      expect(k('voice-part-matching-without'), findsOneWidget);
      expect(find.text('Not measured'), findsOneWidget);
      expect(k('voice-part-matching-kept'), findsNothing);
      expect(k('voice-part-scale'), findsOneWidget);
      expect(k('voice-parts-done'), findsNothing);
      // It is kept: the page shows it again.
      await t.tap(find.byType(GlassIconButton));
      await t.pumpAndSettle();
      expect(out, [null]);
      await t.tap(find.text('go'));
      await t.pumpAndSettle();
      expect(k('voice-part-matching-without'), findsOneWidget);

      for (final key in ['scale', 'holding', 'melody']) {
        await tap(t, 'voice-part-$key');
      }
      expect(out, [null, VoiceOutcome.withoutSinging]);
    });

    testWidgets('passed and left parts together end without singing', (
      t,
    ) async {
      var kept = voiceReady;
      final out = await open(
        t,
        VoicePartsScreen(
          lesson: voiceLesson('voc-s4-m19-21'),
          stopSignalsPassed: true,
          update: (change) async => kept = change(kept),
          loadPiece: (id) async => voiceLesson(id),
          openPart: (_, task) async {
            if (task.part!.key == 'song') return VoiceOutcome.withoutSinging;
            kept = kept.partKept(task.lesson.id, task.part!.key);
            return VoiceOutcome.sung;
          },
        ),
      );
      await tap(t, 'voice-part-song-voc-s4-m19-17');
      // A part left so can still be sung.
      expect(k('voice-part-song-voc-s4-m19-17'), findsOneWidget);
      await tap(t, 'voice-part-vocalise-voc-s4-m19-14');
      expect(k('voice-parts-all'), findsNothing);
      await tap(t, 'voice-parts-done');
      expect(out, [VoiceOutcome.withoutSinging]);
    });

    testWidgets('where it cannot be kept, the lesson goes on', (t) async {
      var fail = false;
      final out = await open(
        t,
        VoicePartsScreen(
          lesson: voiceLesson('voc-s1-test'),
          stopSignalsPassed: true,
          update: (change) async =>
              fail ? throw const FileSystemException('no') : change(voiceReady),
          openPart: (_, _) async {
            fail = true;
            return VoiceOutcome.withoutSinging;
          },
        ),
      );
      await tap(t, 'voice-part-scale');
      expect(out, [VoiceOutcome.withoutSinging]);
    });

    testWidgets('a state that cannot be read opens nothing', (t) async {
      await open(
        t,
        VoicePartsScreen(
          lesson: voiceLesson('voc-s1-test'),
          stopSignalsPassed: true,
          update: (_) async => throw const FileSystemException('no'),
        ),
      );
      expect(k('voice-unreadable'), findsOneWidget);
      expect(k('voice-part-scale'), findsNothing);
    });

    testWidgets('the voice screen of a part says what it is', (t) async {
      final r = rig('voc-s4-test', 'harmony');
      await open(t, r.screen);
      expect(find.text('Second voice'), findsOneWidget);
      expect(k('voice-with-second'), findsOneWidget);
      // No microphone beside the other voice, and the tempo is the test's.
      expect(k('voice-start'), findsNothing);
      expect(k('voice-slower'), findsNothing);
    });

    testWidgets('an improvisation names its notes; the result is kept', (
      t,
    ) async {
      final r = rig('voc-s4-m16-14', 'improvisation');
      await open(t, r.screen);
      expect(k('voice-pool'), findsOneWidget);
      await tap(t, 'voice-no-mic-start');
      expect(k('voice-pool'), findsOneWidget);
      r.now = r.now.add(const Duration(seconds: 30));
      await tap(t, 'voice-stop');
      await tap(t, 'voice-felt-easy');
      expect(k('voice-part-result'), findsOneWidget);
      expect(find.textContaining('on your own word'), findsOneWidget);
    });

    testWidgets('without the microphone a judged part says why it is open', (
      t,
    ) async {
      final r = rig('voc-s1-test', 'scale');
      await open(t, r.screen);
      await tap(t, 'voice-no-mic-start');
      r.now = r.now.add(const Duration(minutes: 1));
      await tap(t, 'voice-stop');
      await tap(t, 'voice-felt-easy');
      expect(find.textContaining('nothing is compared'), findsOneWidget);
    });

    testWidgets('a note left out today: said before the start and at the end', (
      t,
    ) async {
      final task = make('voc-s4-test', 'range');
      final held = voicePlan(
        task.items.last,
        voiceReady,
        task.rules,
        bpm: 76,
      ).notes.single;
      final r = rig(
        'voc-s4-test',
        'range',
        state: voiceReady.copyWith(
          leftOutOn: voiceDay(voiceNoon),
          leftOut: {held},
        ),
      );
      await open(t, r.screen);
      expect(k('voice-part-blocked'), findsOneWidget);
      expect(find.text(VoicePartsCopy.blockedToday.$1), findsOneWidget);
      // It can still be sung.
      expect(k('voice-start'), findsOneWidget);
      await tap(t, 'voice-no-mic-start');
      r.now = r.now.add(const Duration(minutes: 1));
      await tap(t, 'voice-stop');
      await tap(t, 'voice-felt-easy');
      // Both reasons stand there: no microphone, and the note.
      expect(find.text(VoicePartsCopy.needsMic.$1), findsOneWidget);
      expect(find.text(VoicePartsCopy.blockedToday.$1), findsOneWidget);
      // With the microphone the result names the note.
      r.session.withoutMic = false;
      r.session.setClick(true);
      await t.pump();
      expect(
        t.widget<Text>(k('voice-part-result')).data,
        VoicePartsCopy.blockedToday.$1,
      );
      expect(k('voice-part-blocked'), findsNothing);
      expect(find.text(VoicePartsCopy.notYet.$1), findsNothing);
    });

    testWidgets('it is said also after the answer to an earlier run', (
      t,
    ) async {
      final out = {for (var n = 40; n < 80; n++) n};
      final r = rig(
        'voc-s4-test',
        'range',
        state: voiceReady.copyWith(
          leftOutOn: voiceDay(voiceNoon),
          leftOut: out,
          runningSince: () => voiceNoon.subtract(const Duration(minutes: 2)),
        ),
      );
      await open(t, r.screen);
      await tap(t, 'voice-felt-easy');
      expect(k('voice-part-result'), findsNothing);
      expect(k('voice-part-blocked'), findsOneWidget);
    });

    testWidgets('no word of it while every note is sung', (t) async {
      await open(t, rig('voc-s4-test', 'range').screen);
      expect(k('voice-part-blocked'), findsNothing);
    });

    testWidgets('an interval that goes down says so', (t) async {
      for (final down in [false, true]) {
        await t.pumpWidget(const SizedBox());
        final item = PracticeScore.parse(down ? '5:h 1:h' : '1:h 5:h');
        final p = make('voc-s2-test', 'intervals').part!;
        final task = VoiceTask.part(
          voiceLesson('voc-s2-test'),
          p,
          VoiceTaskKind.echo,
          items: [item],
        );
        await open(t, VoiceScreenRig('voc-s2-test', task: task).screen);
        expect(
          find.textContaining(down ? 'P5 below it' : 'P5 above it'),
          findsOneWidget,
        );
      }
    });
  });
}
