// O2-143-FIX: note names from one source in every language; the click, the bar
// numbers and the staff follow what the lesson text says.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_locale.dart';
import 'package:ostinato/app/audio/audio_capture_channel.dart';
import 'package:ostinato/app/audio/audio_input_controller.dart';
import 'package:ostinato/app/content.dart';
import 'package:ostinato/app/cue_text.dart';
import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/drill/drill_screen.dart' show drillNoteName;
import 'package:ostinato/app/practice/loop/metronome.dart';
import 'package:ostinato/app/practice/loop/metronome_beat_view.dart';
import 'package:ostinato/app/practice/loop/practice_marks.dart';
import 'package:ostinato/app/practice/loop/practice_outcome.dart';
import 'package:ostinato/app/practice/loop/practice_result_screen.dart';
import 'package:ostinato/app/practice/loop/practice_score.dart';
import 'package:ostinato/app/practice/loop/practice_session_controller.dart';
import 'package:ostinato/app/practice/loop/practice_staff.dart';
import 'package:ostinato/app/practice/loop/practice_staff_strip.dart';
import 'package:ostinato/app/practice/loop/practice_transport.dart';
import 'package:ostinato/app/practice/loop/practice_visual_theme.dart';
import 'package:ostinato/app/practice/loop/reference_passage.dart';
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/practice/loop/v1_lesson_reader_screen.dart';
import 'package:ostinato/app/practice/loop/v1_practice_catalog.dart';

import 'package:permission_handler/permission_handler.dart';

import 'support/localized_widget_ready.dart';
import 'support/overflow_rig.dart';
import 'support/practice_host.dart';

V1Lesson _lesson(String id) => V1Lesson.fromJson(
  jsonDecode(File('content/v1/gtr/$id.json').readAsStringSync()),
);
PracticeScore _score(String id) => V1PracticeCatalog.scoreOf(_lesson(id))!;

final class _NoChecks implements V1LessonChecks {
  @override
  Future<Map<String, V1LessonCheck>> load() async => const {};
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const _latin = ['Do', 'Re', 'Mi', 'Fa', 'Sol', 'La', 'Si'];

/// C D E F G A B in each language.
const _names = {
  'en': ['C', 'D', 'E', 'F', 'G', 'A', 'B'],
  'de': ['C', 'D', 'E', 'F', 'G', 'A', 'H'],
  'pl': ['C', 'D', 'E', 'F', 'G', 'A', 'H'],
  'hi': ['C', 'D', 'E', 'F', 'G', 'A', 'B'],
  'zh-Hans': ['C', 'D', 'E', 'F', 'G', 'A', 'B'],
  'tr': _latin,
  'es-419': _latin,
  'it': _latin,
  'id': _latin,
  'fr': ['Do', 'Ré', 'Mi', 'Fa', 'Sol', 'La', 'Si'],
  'pt-BR': ['Dó', 'Ré', 'Mi', 'Fá', 'Sol', 'Lá', 'Si'],
  'ja': ['ド', 'レ', 'ミ', 'ファ', 'ソ', 'ラ', 'シ'],
  'ko': ['도', '레', '미', '파', '솔', '라', '시'],
  'ar': ['دو', 'ري', 'مي', 'فا', 'صول', 'لا', 'سي'],
};

/// The frames where [track] starts to sound after silence, in beats.
List<double> _onsets(List<double> track, MetronomePlan plan) {
  final out = <double>[];
  var silent = plan.framesPerBeat;
  for (var i = 0; i < track.length; i++) {
    if (track[i] == 0) {
      silent++;
      continue;
    }
    if (silent > plan.sampleRate ~/ 20) out.add((i - 1) / plan.framesPerBeat);
    silent = 0;
  }
  return out;
}

void main() {
  late ContentRepository repo;
  late CueTextResolver cue;
  setUpAll(() async {
    await loadRealFonts();
    await prepareRootTranslations();
    repo = await ContentRepository.load();
    cue = await CueTextResolver.load();
  });

  Future<BuildContext> pump(
    WidgetTester t,
    String language,
    Widget screen, {
    double scale = 1,
  }) async {
    await pumpOverflowScreen(
      t,
      screen: KeyedSubtree(key: ValueKey('$language $scale'), child: screen),
      repo: repo,
      cue: cue,
      language: language,
      scale: TextScaler.linear(scale),
      brightness: Brightness.light,
    );
    return t.element(find.byKey(ValueKey('$language $scale')));
  }

  group('note names', () {
    test('every language has its row', () {
      expect(_names.keys.toSet(), overflowLanguages.toSet());
    });
    for (final MapEntry(key: language, value: names) in _names.entries) {
      testWidgets('$language: twelve notes, both spellings', (t) async {
        final context = await pump(t, language, const SizedBox());
        for (var i = 0; i < 7; i++) {
          final letter = 'CDEFGAB'[i];
          for (final sign in ['', '♯', '♭']) {
            // German and Polish call B♭ "B" and B "H".
            final local = names[i] == 'H' && sign == '♭'
                ? 'B'
                : '${names[i]}$sign';
            final pitch = '$letter${sign}3';
            final same = local == '$letter$sign';
            expect(localNoteName(context, letter, sign), local);
            expect(shortNoteName(context, pitch), local);
            expect(
              musicPitch(context, pitch),
              same ? pitch : '$pitch (${local}3)',
            );
            final ascii = sign == '♯'
                ? '#'
                : sign == '♭'
                ? 'b'
                : '';
            expect(
              drillNoteName(context, '$letter$ascii'),
              same ? '$letter$sign' : '$letter$sign ($local)',
            );
          }
        }
        if (names.last == 'H') {
          expect(drillNoteName(context, 'Bbb'), 'B♭♭ (B♭)');
          expect(localNoteName(context, 'B', 'b'), 'B');
        }
        // Not a note: shown as it is.
        expect(musicPitch(context, 'Am'), 'Am');
        expect(shortNoteName(context, 'Am'), 'Am');
      });
    }

    test('every note name on a screen goes through musicPitch', () {
      final own = RegExp(r"\(\s*context,\s*'B',\s*'Si'");
      final raw = RegExp(r'\b(?:midiNoteName|midiName)\(');
      final makers = <String>[], unnamed = <String>[];
      for (final f in Directory(
        'lib',
      ).listSync(recursive: true).whereType<File>()) {
        if (!f.path.endsWith('.dart')) continue;
        final source = f.readAsStringSync();
        if (own.hasMatch(source)) makers.add(f.path);
        for (final m in raw.allMatches(source)) {
          final before = source.substring(math.max(0, m.start - 260), m.start);
          if (!before.contains('musicPitch(') && !before.endsWith('String ')) {
            unnamed.add(f.path);
          }
        }
      }
      expect(makers, ['lib/app/app_locale.dart']);
      // They hand the name on to musicPitch: a tuning, the names a piano line
      // is spelled with, the notes of the TAB.
      expect(unnamed.toSet(), {
        'lib/app/tuner/tunings.dart',
        'lib/app/piano/piano_task.dart',
        'lib/app/practice/loop/practice_tab_strip.dart',
      });
    });
  });

  group('the click', () {
    List<double> run(PracticeScore score, int bars, {ClickBars? clicks}) {
      final plan = MetronomePlan(
        bpm: 120,
        sampleRate: 48000,
        beatsPerBar: score.beatsPerBar,
        clicks: clicks,
      );
      return _onsets(
        ClickTrackRenderer(
          plan,
          MetronomeClicks.forSampleRate(48000),
        ).render(0, plan.clickFrame(bars * score.beatsPerBar)),
        plan,
      );
    }

    test('18-06: three clicks in the 3/4 line, two in the 6/8 line', () {
      final text = _lesson('gtr-s4-m18-06');
      expect(jsonEncode(text.practice.task.en), contains('6/8'));
      final s = _score('gtr-s4-m18-06');
      final clicks = s.clicksFrom(0)!;
      expect(clicks.lead, [
        2,
        for (var i = 0; i < 8; i++) 2,
        ...List.filled(8, 3),
      ]);
      expect(clicks.loop, [3]);
      final at = run(s, 11, clicks: clicks);
      // Count-in and eight bars of 3/4, then the first two bars of 6/8.
      expect(at.take(27), [for (var b = 0; b < 27; b++) closeTo(b, .01)]);
      expect(at.skip(27), [
        for (final b in [27.0, 28.5, 30.0, 31.5]) closeTo(b, .01),
      ]);
      expect((s.clicksInBar(0), s.clicksInBar(8)), (3, 2));
      // One bar that comes back on the next day keeps its own click.
      expect(s.onlyBar(1).clicksInBar(0), 3);
      expect(s.onlyBar(9).clicksInBar(0), 2);
    });

    test('before a run the dots show the bar it counts in with', () {
      PracticeSessionController of(String id) {
        final c = PracticeSessionController(
          score: _score(id),
          tempo: PracticeTempo(openBpm: 40, targetBpm: 60),
          audio: AudioInputController(
            channel: FakeAudioCaptureChannel(),
            requestMicrophonePermission: () async => PermissionStatus.granted,
          ),
        );
        addTearDown(c.dispose);
        return c;
      }

      expect(of('gtr-s3-m12-11').clicksAtEntry, 2);
      final c = of('gtr-s4-m18-06');
      expect(c.clicksAtEntry, 3);
      c.loopBars = (first: 8, last: 15);
      expect(c.clicksAtEntry, 2);
      // "Wait for me" across both meters keeps the quarters; inside 6/8 not.
      c.waitMode = true;
      expect(c.clicksAtEntry, 2);
      c.loopBars = (first: 7, last: 8);
      expect(c.clicksAtEntry, 3);
    });

    test('a loop repeats the clicks of its own bars', () {
      final s = _score('gtr-s4-m18-06');
      expect(s.clicksFrom(1, loop: (first: 0, last: 3)), isNull);
      final eight = s.clicksFrom(8, loop: (first: 8, last: 9))!;
      expect([...eight.lead, 0, ...eight.loop], [0, 3]);
      final both = s.clicksFrom(7, loop: (first: 7, last: 8))!;
      expect(both.lead, [2, 2, 3]);
      expect([for (var b = 3; b < 7; b++) both.spacingOf(b)], [2, 3, 2, 3]);
    });

    test('12-11 clicks twice a bar from the count-in on', () {
      final s = _score('gtr-s3-m12-11');
      final clicks = s.clicksFrom(0)!;
      expect([...clicks.lead, 0, ...clicks.loop], [0, 3]);
      expect(run(s, 2, clicks: clicks), [
        for (final b in [0.0, 1.5, 3.0, 4.5]) closeTo(b, .01),
      ]);
    });

    test('every practice lesson clicks in the meter it is written in', () {
      final compound = <String>[];
      for (final f in Directory(
        'content/v1/gtr',
      ).listSync().whereType<File>()) {
        if (!f.path.endsWith('.json')) continue;
        final l = V1Lesson.fromJson(jsonDecode(f.readAsStringSync()));
        final s = V1PracticeCatalog.scoreOf(l);
        if (s?.clicksFrom(0) != null) compound.add(l.id);
      }
      // 06-12 and 13-10 have a click of their own and never open this screen.
      expect(compound..sort(), [
        'gtr-s2-m06-12',
        'gtr-s3-m12-11',
        'gtr-s3-m13-10',
        'gtr-s4-m18-06',
      ]);
      expect(isCompound((top: 3, bottom: 8)), isFalse);
      expect(isCompound((top: 12, bottom: 8)), isTrue);
    });

    test('blocks equal the whole across a change of meter', () {
      final plan = MetronomePlan(
        bpm: 133,
        sampleRate: 44100,
        beatsPerBar: 3,
        clicks: const ClickBars(lead: [2, 3], loop: [3, 2]),
      );
      final r = ClickTrackRenderer(plan, MetronomeClicks.forSampleRate(44100));
      final whole = r.render(0, 44100 * 5);
      final parts = <double>[];
      for (var f = 0; f < whole.length; f += 256) {
        parts.addAll(r.render(f, math.min(256, whole.length - f)));
      }
      expect(parts, whole);
    });

    test('bars that are not filled exactly are refused', () {
      for (final bad in const [
        ClickBars(loop: []),
        ClickBars(loop: [1]),
        ClickBars(lead: [3], loop: [2]),
      ]) {
        expect(
          () => MetronomePlan(bpm: 60, sampleRate: 48000, clicks: bad),
          throwsArgumentError,
        );
      }
    });

    test('the wire carries the clicks only when a bar needs them', () {
      final c = MetronomeClicks.forSampleRate(48000);
      MetronomeStreamRequest request(ClickBars? clicks) =>
          MetronomeStreamRequest(
            sampleRate: 48000,
            framesPerBeat: 48000,
            beatsPerBar: 3,
            accent: c.accent,
            beat: c.beat,
            clicks: clicks,
          );
      expect(request(null).wireFields().keys, isNot(contains('loopClicks')));
      final six = request(const ClickBars(lead: [2], loop: [3]));
      expect(six.isValid, isTrue);
      expect(six.wireFields()['leadClicks'], isA<Int32List>());
      expect(six.wireFields()['leadClicks'], [2]);
      expect(six.wireFields()['loopClicks'], [3]);
      expect(request(const ClickBars(loop: [4])).isValid, isFalse);
    });

    test('the count-in of 6/8 counts two', () {
      const line = MetronomeTimeline(
        anchorUs: 0,
        sampleRate: 48000,
        framesPerBeat: 48000,
        source: MetronomeAnchorSource.silent,
      );
      MetronomeBeatState at(double beat) => MetronomeBeatState.at(
        line,
        (beat * 1e6).round(),
        beatsPerBar: 3,
        countInBeats: 3,
        clicks: const ClickBars(loop: [3]),
      );
      expect(
        [
          for (final b in [-1.0, 0.0, 1.4, 1.5, 2.9, 3.0])
            at(b).countInRemaining,
        ],
        [2, 2, 2, 1, 1, 0],
      );
      expect((at(1.6).beatInBar, at(1.6).clicksInBar), (1, 2));
      expect(at(2.25).phase, closeTo(.5, 1e-9));
    });

    testWidgets('one dot for every click of the bar', (t) async {
      for (final (clicks, dots) in [(2, 2), (null, 3)]) {
        await t.pumpWidget(
          practiceHost(
            Scaffold(
              body: MetronomeBeatView(
                state: MetronomeBeatState(
                  beat: 0,
                  beatInBar: 0,
                  phase: 0,
                  countInRemaining: 0,
                  clicksInBar: clicks,
                ),
                beatsPerBar: 3,
              ),
            ),
          ),
        );
        expect(
          find.descendant(
            of: find.byType(MetronomeBeatView),
            matching: find.byType(AnimatedContainer),
          ),
          findsNWidgets(dots),
        );
      }
    });

    test('a held note goes on at a click of 6/8', () {
      final t = PracticeTransport(
        score: _score('gtr-s3-m12-11'),
        countInBeats: 3,
        waitMode: true,
        pulse: 1.5,
      );
      // The pickup E4 at beat 2.5 is held; released 1.2 beats late.
      t.advance(3 + 2.6);
      expect(t.advance(3 + 3.7).displayBeat, 2.5);
      t.releaseHeld(3 + 3.7);
      expect(t.metronomeBeatFor(2.5), closeTo(3 + 4.0, 1e-9));
    });

    test('"Listen to this" clicks as the run does', () {
      final p = renderReferencePassage(
        _score('gtr-s3-m12-11'),
        bpm: 60,
        sampleRate: 44100,
      );
      double level(double from) {
        var most = 0.0;
        for (var i = (from * 44100).round(); i < (from + .01) * 44100; i++) {
          most = math.max(most, p.samples[i].abs());
        }
        return most;
      }

      expect(level(1.5), greaterThan(.05));
      expect(level(1), 0);
      expect(level(2), 0);
    });
  });

  group('pickup', () {
    test('the bars after it are counted as the lesson counts them', () {
      final s = _score('gtr-s4-m19a-17');
      expect(s.hasPickup, isTrue);
      expect((s.barCount, s.numberedBars, s.barNumber(0)), (17, 16, 0));
      expect(_score('gtr-s3-m12-11').numberedBars, 10);
      final plain = _score('gtr-s4-m18-05');
      expect((plain.hasPickup, plain.numberedBars), (false, 16));
      expect(V1PracticeCatalog.barNumber(_lesson('gtr-s4-m19a-17'), 5), 5);
      expect(V1PracticeCatalog.barNumber(_lesson('gtr-s4-m18-05'), 5), 6);
    });

    testWidgets('the result names it, and a flat stays a flat', (t) async {
      PracticeResultScreen result(String id, int event, int heard) {
        final s = _score(id), l = _lesson(id);
        return PracticeResultScreen(
          lesson: l,
          score: s,
          summary: PracticeRunSummary.of(
            score: s,
            outcomes: [
              for (final e in s.events)
                NoteOutcome(
                  eventIndex: e.index,
                  bar: e.bar,
                  pass: 0,
                  mark: e.index == event
                      ? PracticeMark.differentNote
                      : PracticeMark.correct,
                  expectedMidi: e.midi,
                  observedMidi: e.index == event ? heard : e.midi,
                ),
            ],
            bpm: 60,
            openBpm: 40,
            targetBpm: 60,
            completed: true,
            loopUsed: false,
            waitUsed: false,
            timingCalibrated: false,
            criteria: PassCriteria.forLesson(l, score: s),
          ),
        );
      }

      t.view.physicalSize = const Size(420, 4000);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(practiceHost(result('gtr-s4-m19a-17', 0, 62)));
      await t.pumpAndSettle();
      expect(find.bySemanticsLabel('Pickup'), findsOneWidget);
      expect(find.bySemanticsLabel('Bar 0'), findsNothing);
      final flat = _score(
        'gtr-s4-m18-04',
      ).events.firstWhere((e) => e.pitchName == 'B♭3');
      await t.pumpWidget(
        practiceHost(
          KeyedSubtree(
            key: UniqueKey(),
            child: result('gtr-s4-m18-04', flat.index, 57),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.textContaining('B♭3 was expected'), findsOneWidget);
    });

    testWidgets('it is named, not numbered', (t) async {
      final s = _score('gtr-s4-m19a-17');
      await t.pumpWidget(
        practiceHost(
          Scaffold(
            body: PracticeStaffStrip(
              score: s,
              bars: s.staffBars!,
              displayBeat: 0,
              moving: false,
            ),
          ),
        ),
      );
      expect(find.text('Pickup'), findsOneWidget);
      expect(
        find.bySemanticsLabel(RegExp(r'^Pickup, \d/4\. half rest')),
        findsOneWidget,
      );
      await t.tap(find.byKey(const Key('practice-staff-next')));
      await t.pump();
      expect(find.text('Bar 1 of 16'), findsOneWidget);
    });
  });

  group('the staff', () {
    test('12-11: dots, sixteenths, signs and short rests', () {
      final bars = _score('gtr-s3-m12-11').staffBars!;
      expect(bars, hasLength(11));
      expect(bars[0].symbols.map((s) => (s.isRest, s.value)), [
        (true, StaffValue.dottedQuarter),
        (true, StaffValue.quarter),
        (false, StaffValue.eighth),
      ]);
      expect(bars[2].symbols.take(3).map((s) => s.value), [
        StaffValue.dottedEighth,
        StaffValue.sixteenth,
        StaffValue.eighth,
      ]);
      expect(bars[2].beams.first, [0, 1, 2]);
      final signs = [
        for (final b in bars)
          for (final s in b.symbols)
            if (s.accidental != null)
              (b.index, s.event!.pitchName, s.accidental),
      ];
      expect(signs, [
        (7, 'G#3', StaffAccidental.sharp),
        (9, 'G#3', StaffAccidental.sharp),
      ]);
    });

    test('18-04: the bar proposed to O2-095 needs a natural', () {
      final bar = PracticeScore.parse(
        'B♭3 A3 B3 A3',
        staff: practiceStaffPlans['gtr-s4-m18-04'],
      ).staffBars!.single;
      expect(bar.symbols.map((s) => s.accidental), [
        StaffAccidental.flat,
        null,
        StaffAccidental.natural,
        null,
      ]);
    });

    test('short rests stand on their own grid', () {
      List<(bool, StaffValue)> of(String line) => [
        for (final s in PracticeScore.parse(
          line,
          staff: const PracticeStaffPlan(),
        ).staffBars!.first.symbols)
          (s.isRest, s.value),
      ];
      expect(of('4/4: C4:e er C4:s sr C4:e C4:h'), [
        (false, StaffValue.eighth),
        (true, StaffValue.eighth),
        (false, StaffValue.sixteenth),
        (true, StaffValue.sixteenth),
        (false, StaffValue.eighth),
        (false, StaffValue.half),
      ]);
      // In 6/8 a rest ends with the big beat it stands in.
      expect(of('6/8: C4:e qr er C4:q'), [
        (false, StaffValue.eighth),
        (true, StaffValue.eighth),
        (true, StaffValue.eighth),
        (true, StaffValue.eighth),
        (false, StaffValue.quarter),
      ]);
    });

    test('19a-13: the notes the text adds in the second run', () {
      expect(
        File('content/v1/gtr/gtr-s4-m19a-13.json').readAsStringSync(),
        contains(
          'open strings 4, 3 and 2 in bar 8; open string 3, string 2 at '
          'fret 1 and open string 1 in bar 16',
        ),
      );
      final bars = _score('gtr-s4-m19a-13').staffBars!;
      List<String> below(int bar, int i) => [
        for (final b in bars[bar].symbols[i].below) b.name,
      ];
      expect(below(7, 1), ['D3', 'G3']);
      expect(below(15, 1), ['G3', 'C4']);
      expect(bars[7].symbols[1].event!.pitchName, 'B3');
      expect(bars[15].symbols[1].event!.pitchName, 'E4');
      expect([
        for (final b in bars)
          for (final s in b.symbols)
            if (s.below.isNotEmpty) s,
      ], hasLength(2));
    });

    testWidgets('all parts are spoken and drawn', (t) async {
      final context = await pump(t, 'en', const SizedBox());
      String say(String id, int bar) =>
          staffBarLabel(context, _score(id).staffBars!, bar);
      expect(say('gtr-s4-m19a-13', 7), contains('B3 + G3 + D3 quarter note'));
      expect(
        say('gtr-s3-m12-11', 2),
        contains('C4 dotted eighth note, B3 sixteenth note'),
      );
      expect(say('gtr-s3-m12-11', 0), contains('dotted quarter rest'));
      for (final (id, beat) in [
        ('gtr-s3-m12-11', 6.0),
        ('gtr-s4-m18-04', 16.0),
        ('gtr-s4-m19a-13', 28.0),
      ]) {
        final s = _score(id);
        await pump(
          t,
          'en',
          Scaffold(
            key: ValueKey(id),
            body: PracticeStaffStrip(
              score: s,
              bars: s.staffBars!,
              displayBeat: beat,
              moving: true,
            ),
          ),
        );
        expect(t.takeException(), isNull);
        final p =
            t
                    .widget<CustomPaint>(
                      find.byKey(const Key('practice-staff')),
                    )
                    .painter!
                as PracticeStaffPainter;
        expect(p.markSigns, id == 'gtr-s4-m18-04');
      }
    });
  });

  group('18-07, two voices', () {
    final lesson = _lesson('gtr-s4-m18-07');
    final bars = twoVoiceLine(lesson.id, lesson.practice.sequence)!;

    test('both voices of every bar, as the lesson file writes them', () {
      expect(V1PracticeCatalog.scoreOf(lesson), isNull);
      expect(twoVoiceLine('gtr-s4-m18-06', lesson.practice.sequence), isNull);
      expect(bars, hasLength(8));
      List<String> voice(int bar, int v) => [
        for (final s in bars[bar].symbols)
          if (s.voice == v) '${s.event!.pitchName}:${s.value.name}',
      ];
      expect(voice(0, 1), ['E4', 'C4', 'D4', 'C4'].map((n) => '$n:quarter'));
      expect(voice(0, 0), ['A2:half', 'A2:half']);
      expect([...voice(7, 1), ...voice(7, 0)], ['A3:whole', 'A2:whole']);
    });

    test('stems of the melody go up, of the bass down', () {
      final layout = StaffLayout(
        width: 340,
        bars: bars,
        beatsPerBar: 4,
        moving: false,
        top: 15.5,
      );
      final canvas = TestRecordingCanvas();
      PracticeStaffPainter(
        bars: bars,
        layout: layout,
        displayBeat: 0,
        barNow: bars[0],
        marks: const {},
        heldEvent: null,
        loop: null,
        theme: const PracticeVisualTheme(),
        bold: false,
        ink: const Color(0xFF000000),
        paper: const Color(0xFFFFFFFF),
        now: const Color(0xFF880000),
      ).paint(canvas, const Size(340, 190));
      final upright = <(double, double)>{
        for (final call in canvas.invocations)
          if (call.invocation.memberName == #drawLine)
            if (call.invocation.positionalArguments case [
              final Offset a,
              final Offset b,
              ...,
            ] when a.dx == b.dx)
              (math.min(a.dy, b.dy), math.max(a.dy, b.dy)),
      };
      // Bar 1: E4 in the top space, A2 on the second ledger line.
      expect(upright.any((l) => l.$1 == layout.yOf(14)), isTrue);
      expect(upright.any((l) => l.$2 == layout.yOf(-11)), isTrue);
      // No line where notes are judged: nothing is judged here.
      expect(upright.any((l) => l.$1 == 0), isFalse);
    });

    test('anything else gives no staff', () {
      for (final bad in [
        '3/4: A2h+E4q C4q',
        '4/4: A2h+E4q C4q',
        '4/4: A2h+E4q B2h+C4q A2w',
        '4/4: A2w+F#4w',
        '4/4: A2w+C3w+E4w',
      ]) {
        expect(engraveTwoVoices(bad), isNull, reason: bad);
      }
    });

    for (final language in overflowLanguages) {
      testWidgets('$language: the lesson page shows it at 1.0 and 3.0', (
        t,
      ) async {
        pinViewport360x640();
        addTearDown(resetViewport);
        for (final scale in [1.0, 3.0]) {
          final context = await pump(
            t,
            language,
            V1LessonReaderScreen(
              lesson: V1CourseCatalog([lesson]).lesson(lesson.id)!,
              checks: _NoChecks(),
            ),
            scale: scale,
          );
          final staff = find.byKey(const Key('two-voice-staff'));
          await t.scrollUntilVisible(
            staff,
            300,
            scrollable: find.byType(Scrollable).first,
          );
          expect(t.takeException(), isNull);
          final spoken = staffBarLabel(context, bars, 0);
          expect(spoken.contains('Upper voice'), language == 'en');
          final next = find.byKey(const Key('practice-staff-next'));
          await t.ensureVisible(next);
          await t.pump();
          await t.tap(next);
          await t.pump();
          expect(
            (t.widget<CustomPaint>(staff).painter! as PracticeStaffPainter)
                .barNow
                .index,
            1,
          );
          expect(t.takeException(), isNull);
        }
      });
    }
  });
}
