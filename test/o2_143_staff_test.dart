// O2-143: the guitar lessons that are read from a staff show one, drawn from
// the notes of the TAB strip; what the lesson text says about key, meter and
// the hidden TAB is held against the lesson files here.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_theme.dart';
import 'package:ostinato/app/audio/audio_capture_channel.dart';
import 'package:ostinato/app/audio/audio_input_controller.dart';
import 'package:ostinato/app/content.dart';
import 'package:ostinato/app/cue_text.dart';
import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/design/ostinato_tokens.dart';
import 'package:ostinato/app/practice/loop/practice_loop_screen.dart';
import 'package:ostinato/app/practice/loop/practice_loop_strip_area.dart';
import 'package:ostinato/app/practice/loop/practice_marks.dart';
import 'package:ostinato/app/practice/loop/practice_outcome.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/practice/loop/practice_score.dart';
import 'package:ostinato/app/practice/loop/practice_session_controller.dart';
import 'package:ostinato/app/practice/loop/practice_staff.dart';
import 'package:ostinato/app/practice/loop/practice_staff_strip.dart';
import 'package:ostinato/app/practice/loop/practice_tab_strip.dart';
import 'package:ostinato/app/practice/loop/practice_visual_theme.dart';
import 'package:ostinato/app/practice/loop/v1_practice_catalog.dart';
import 'package:ostinato/app/practice/setup/setup_profile_store.dart';
import 'package:ostinato/app/stage/ghost_policy.dart';
import 'package:permission_handler/permission_handler.dart';

import 'support/localized_widget_ready.dart';
import 'support/largest_text.dart';
import 'support/overflow_rig.dart';
import 'support/practice_host.dart';

final class _Progress implements V1PracticeProgress {
  @override
  Future<Map<String, V1PracticeRecord>> load() async => {};
  @override
  Future<V1PracticeRecord> recordRun(
    String id,
    PracticeRunSummary s, {
    DateTime? at,
  }) async =>
      V1PracticeRecord(lessonId: id).withRun(s, DateTime.utc(2026, 12, 24));
}

String _raw(String id) => File('content/v1/gtr/$id.json').readAsStringSync();
V1Lesson _lesson(String id) => V1Lesson.fromJson(jsonDecode(_raw(id)));
PracticeScore _score(String id) => V1PracticeCatalog.scoreOf(_lesson(id))!;

/// Every English text of a lesson, one per line.
String _english(Object? o) => switch (o) {
  {'en': final String en} => en,
  Map() => o.values.map(_english).join('\n'),
  List() => o.map(_english).join('\n'),
  _ => '',
};

PracticeScore _line(String sequence, {int sharps = 0}) => PracticeScore.parse(
  sequence,
  staff: PracticeStaffPlan(
    sections: [StaffSection(fromBar: 0, sharps: sharps)],
  ),
);

List<StaffAccidental?> _signs(StaffBar bar) => [
  for (final s in bar.symbols)
    if (!s.isRest) s.accidental,
];

/// Written signs of a line, one entry per bar.
List<String> _written(List<StaffBar> bars) => [
  for (final b in bars)
    [
      for (final s in b.symbols)
        if (s.accidental != null)
          '${s.event!.pitchName}@${s.startBeat - b.startBeat}'
              ':${s.accidental!.name}',
    ].join(' '),
];

Widget _screen(
  V1Lesson lesson, {
  GhostLevel? ghostLevel,
  void Function(PracticeSessionController c)? onController,
}) => PracticeLoopScreen(
  lesson: lesson,
  progress: _Progress(),
  ghostLevel: ghostLevel,
  onController: onController,
  setupStore: MemorySetupProfileStore(),
  openSetup: (_, _) async {},
  controllerFactory: (score, tempo, criteria) => PracticeSessionController(
    score: score,
    tempo: tempo,
    criteria: criteria,
    audio: AudioInputController(
      channel: FakeAudioCaptureChannel(),
      requestMicrophonePermission: () async => PermissionStatus.granted,
    ),
  ),
);

const _staff = Key('practice-staff');
const _tab = Key('practice-tab-strip');
const _toggle = Key('practice-staff-tab-toggle');
const _next = Key('practice-staff-next');
const _previous = Key('practice-staff-previous');

PracticeStaffPainter _painter(WidgetTester t) =>
    t.widget<CustomPaint>(find.byKey(_staff)).painter! as PracticeStaffPainter;

/// The spoken text of the staff itself.
String _spoken(WidgetTester t) => t
    .widget<Semantics>(
      find
          .ancestor(of: find.byKey(_staff), matching: find.byType(Semantics))
          .at(0),
    )
    .properties
    .label!;

void main() {
  final practicable =
      [
          for (final f in Directory(
            'content/v1/gtr',
          ).listSync().whereType<File>())
            if (f.path.endsWith('.json'))
              V1Lesson.fromJson(jsonDecode(f.readAsStringSync())),
        ].where(V1PracticeCatalog.isPracticable).toList()
        ..sort((a, b) => a.id.compareTo(b.id));

  group('which lessons', () {
    test(
      'every practice lesson whose text reads from written music, no more',
      () {
        final reads = RegExp(
          r'\bstaff\b|bottom number|[Kk]eep reading the page'
          r'|melody on screen is an Ostinato edition',
        );
        expect([
          for (final V1Lesson(:id) in practicable)
            if (reads.hasMatch(_english(jsonDecode(_raw(id))))) id,
        ], practiceStaffPlans.keys.toList());
        expect(practiceStaffPlans, hasLength(11));
      },
    );

    test('the TAB is hidden exactly where the text says so', () {
      for (final MapEntry(key: id, value: plan) in practiceStaffPlans.entries) {
        expect(
          plan.tabHidden,
          _lesson(id).practice.task.en.contains('the TAB is hidden'),
          reason: id,
        );
      }
    });

    test('key and second meter are the ones of the text', () {
      final five = _english(jsonDecode(_raw('gtr-s4-m18-05')));
      expect(
        five,
        contains(
          'Read the G major line, then the D major line, eight bars each',
        ),
      );
      expect(five, contains('G major has one sharp, F♯.'));
      expect(five, contains('D major has two sharps, F♯ and C♯.'));
      expect(_score('gtr-s4-m18-05').staffBars!.map((b) => b.sharps), [
        for (var i = 0; i < 8; i++) 1,
        for (var i = 0; i < 8; i++) 2,
      ]);

      final six = _english(jsonDecode(_raw('gtr-s4-m18-06')));
      expect(
        six,
        contains('play the 3/4 line and the 6/8 line, eight bars each'),
      );
      expect(_score('gtr-s4-m18-06').staffBars!.map((b) => b.meter), [
        for (var i = 0; i < 8; i++) (top: 3, bottom: 4),
        for (var i = 0; i < 8; i++) (top: 6, bottom: 8),
      ]);

      final thirteen = _english(jsonDecode(_raw('gtr-s4-m18-13')));
      expect(thirteen, contains('D major has two sharps, F♯ and C♯.'));
      expect(
        _score('gtr-s4-m18-13').staffBars!.every(
          (b) => b.sharps == 2 && b.meter == (top: 3, bottom: 4),
        ),
        isTrue,
      );
      // No other text names a key with sharps.
      for (final id in practiceStaffPlans.keys) {
        if (id == 'gtr-s4-m18-05' || id == 'gtr-s4-m18-13') continue;
        expect(_score(id).staffBars!.every((b) => b.sharps == 0), isTrue);
      }
    });

    test('all other lessons have no staff', () {
      for (final l in practicable) {
        if (practiceStaffPlans.containsKey(l.id)) continue;
        expect(V1PracticeCatalog.scoreOf(l)!.staffBars, isNull, reason: l.id);
      }
    });
  });

  group('the notes', () {
    // The lesson file read once more, on its own: `C4:h`, `G3`, `qr`, `hr`.
    const beats = {
      'w': 4.0, 'h.': 3.0, 'h': 2.0, 'q.': 1.5, 'q': 1.0, //
      'e.': .75, 'e': .5, 's': .25,
    };
    for (final id in practiceStaffPlans.keys) {
      test('$id: every note, rest, length and bar of the lesson file', () {
        final sequence = _lesson(
          id,
        ).practice.sequence!.replaceFirst(RegExp(r'^\d/\d: *'), '');
        final expected = [
          for (final bar in sequence.split('|'))
            [
              for (final token in bar.trim().split(RegExp(r'\s+')))
                if (RegExp(r'^[hqes]\.?r$').hasMatch(token))
                  ('rest', beats[token.substring(0, token.length - 1)]!)
                else
                  (
                    token.split(':').first,
                    token.contains(':') ? beats[token.split(':').last]! : 1.0,
                  ),
            ],
        ];
        final bars = _score(id).staffBars!;
        expect([
          for (final b in bars)
            [
              for (final s in b.symbols)
                (s.isRest ? 'rest' : s.event!.pitchName!, s.value.beats),
            ],
        ], expected);
        for (final b in bars) {
          expect(
            b.symbols.fold(0.0, (sum, s) => sum + s.value.beats),
            b.meter.top * 4 / b.meter.bottom,
            reason: '$id bar ${b.index + 1} is full',
          );
          for (final s in b.symbols) {
            if (s.isRest) continue;
            // Written an octave above the sound: E5 sounds E4.
            final letter = 'CDEFGAB'.indexOf(s.event!.pitchName![0]);
            final octave = int.parse(
              s.event!.pitchName!.substring(s.event!.pitchName!.length - 1),
            );
            expect(s.step, letter + 7 * (octave + 1) - (2 + 7 * 4));
            expect(
              s.step,
              inInclusiveRange(-7, 10),
              reason: 'fits the drawing',
            );
          }
        }
      });
    }

    test('open strings stand where the lessons say', () {
      // Lessons 18-01 and 18-02: "the second line is open G3", "the middle
      // line is open B3", "the top space is open E4", "the space just below
      // the staff is open D3", "the second ledger line is open A2", "the
      // space under three ledger lines is open E2".
      expect(guitarStaffStep('E', 4), 7);
      expect(guitarStaffStep('B', 3), 4);
      expect(guitarStaffStep('G', 3), 2);
      expect(guitarStaffStep('D', 3), -1);
      expect(guitarStaffStep('A', 2), -4);
      expect(guitarStaffStep('E', 2), -7);
      expect(guitarStaffStep('G', 4), 9);
    });

    test(
      '18-04: a sign holds to the bar line and is written again after it',
      () {
        final bars = _score('gtr-s4-m18-04').staffBars!;
        expect(_written(bars), [
          'C♯4@3.0:sharp',
          'C♯4@1.0:sharp',
          // "In bar 3 the second F♯4 has no sign".
          'F♯4@1.0:sharp',
          'C♯4@2.0:sharp',
          'G♯3@1.0:sharp B♭3@3.0:flat',
          'B♭3@0.0:flat B3@2.0:natural',
          // "In bar 7, C4 is natural".
          'E♭4@1.0:flat',
          'B♭3@0.0:flat G♯3@2.0:sharp',
        ]);
        // C♯4 stands in the third space, on the step of C.
        expect(bars[0].symbols.last.step, 5);
      },
    );

    test('a key signature takes the signs off the notes', () {
      expect(_written(_score('gtr-s4-m18-05').staffBars!), everyElement(''));
      expect(_written(_score('gtr-s4-m18-13').staffBars!), everyElement(''));
    });

    test('pieces: only the F♯ that the text names carries a sign', () {
      final sor = _written(_score('gtr-s4-m19a-13').staffBars!);
      expect(sor[6], 'F#4@3.0:sharp');
      expect(sor.where((b) => b.isNotEmpty), hasLength(1));
      final carcassi = _written(_score('gtr-s4-m19a-17').staffBars!);
      expect(carcassi[10], 'F#4@2.0:sharp');
      expect(carcassi[11], 'F#4@2.0:sharp');
      expect(carcassi.where((b) => b.isNotEmpty), hasLength(2));
    });

    test('naturals cancel a sign and a key signature', () {
      final free = _line('F♯4 F4 F4 F♯4 | F4 F4 F4 F4').staffBars!;
      expect(_signs(free[0]), [
        StaffAccidental.sharp,
        StaffAccidental.natural,
        null,
        StaffAccidental.sharp,
      ]);
      expect(_signs(free[1]), everyElement(isNull));
      final g = _line('F♯4 F4 F♯3 F♯4', sharps: 1).staffBars!;
      expect(_signs(g[0]), [
        null,
        StaffAccidental.natural,
        null, // another octave
        StaffAccidental.sharp,
      ]);
    });

    test('eighths are joined inside a beat; alone they keep a flag', () {
      final mixed = _score('gtr-s4-m18-03').staffBars!;
      expect(mixed[4].beams, [
        [0, 1],
        [2, 3],
      ]);
      expect(mixed[5].beams, isEmpty);
      final meters = _score('gtr-s4-m18-06').staffBars!;
      expect(meters[12].beams, [
        [0, 1, 2],
      ]);
      expect(meters[14].beams, [
        [2, 3, 4],
      ], reason: 'long-short, then three eighths');
    });

    test('what cannot be written faithfully gives no staff', () {
      expect(_line('A2:t C3:t D3:t E3:q G3:h').staffBars, isNull);
      expect(_line('q q h').staffBars, isNull);
    });
  });

  group('the screen', () {
    for (final MapEntry(key: id, value: plan) in practiceStaffPlans.entries) {
      testWidgets('$id shows its staff, the TAB as the text says', (t) async {
        await t.pumpWidget(practiceHost(_screen(_lesson(id))));
        await t.pump();
        expect(find.byKey(_staff), findsOneWidget);
        expect(
          find.byKey(_tab),
          plan.tabHidden ? findsNothing : findsOneWidget,
        );
        if (!plan.tabHidden) {
          // Above the TAB, and the same beat at the same place.
          expect(
            t.getBottomLeft(find.byKey(_staff)).dy,
            lessThan(t.getTopLeft(find.byKey(_tab)).dy),
          );
          final tab =
              t.widget<CustomPaint>(find.byKey(_tab)).painter!
                  as TabStripPainter;
          final width = t.getSize(find.byKey(_tab)).width;
          final staff = _painter(t);
          for (final beat in [0.0, 1.5, 4.0]) {
            expect(
              tab.xOf(beat, width),
              closeTo(staff.layout.xOf(beat, staff.displayBeat), 1e-6),
            );
          }
        }
        // The learner opens and closes the TAB.
        await t.ensureVisible(find.byKey(_toggle));
        expect(
          find.text(plan.tabHidden ? 'Show the TAB' : 'Hide the TAB'),
          findsOneWidget,
        );
        await t.tap(find.byKey(_toggle));
        await t.pump();
        expect(
          find.byKey(_tab),
          plan.tabHidden ? findsOneWidget : findsNothing,
        );
        expect(find.byKey(_staff), findsOneWidget);
      });
    }

    testWidgets('another lesson keeps the plain TAB strip', (t) async {
      await t.pumpWidget(practiceHost(_screen(_lesson('gtr-s1-m02-05'))));
      await t.pump();
      expect(find.byType(PracticeStaffStrip), findsNothing);
      final strip = t.widget<PracticeTabStrip>(find.byType(PracticeTabStrip));
      expect((strip.pixelsPerBeat, strip.nowFraction), (88, .28));
      expect(t.getSize(find.byKey(_tab)).height, 190);
    });

    testWidgets('the bars are turned before playing; every bar can be read', (
      t,
    ) async {
      await t.pumpWidget(practiceHost(_screen(_lesson('gtr-s4-m18-05'))));
      await t.pump();
      await t.ensureVisible(find.byKey(_next));
      expect(find.text('Bar 1 of 16'), findsOneWidget);
      expect(
        _spoken(t),
        'Staff, bar 1 of 16, time signature 4/4. '
        'Key signature: sharps on F. '
        'G3 quarter note, A3 quarter note, B3 quarter note, G3 quarter note',
      );
      await t.tap(find.byKey(_previous), warnIfMissed: false);
      await t.pump();
      expect(find.text('Bar 1 of 16'), findsOneWidget, reason: 'no bar 0');
      for (var i = 0; i < 9; i++) {
        await t.tap(find.byKey(_next));
        await t.pump();
      }
      expect(find.text('Bar 10 of 16'), findsOneWidget);
      expect(_painter(t).displayBeat, 36);
      expect(_spoken(t), contains('Key signature: sharps on F, C'));
      expect(_spoken(t), contains('C♯4 quarter note'));
      for (var i = 0; i < 9; i++) {
        await t.tap(find.byKey(_next), warnIfMissed: false);
        await t.pump();
      }
      expect(find.text('Bar 16 of 16'), findsOneWidget);
      await t.tap(find.byKey(_previous));
      await t.pump();
      expect(find.text('Bar 15 of 16'), findsOneWidget);
    });

    testWidgets('rests, dots and the second meter are spoken', (t) async {
      late BuildContext context;
      await t.pumpWidget(
        practiceHost(
          Builder(
            builder: (c) {
              context = c;
              return const SizedBox();
            },
          ),
        ),
      );
      String bar(String id, int i) =>
          staffBarLabel(context, _score(id).staffBars!, i);
      expect(
        bar('gtr-s4-m18-03', 3),
        'Staff, bar 4 of 8, time signature 4/4. '
        'C4 dotted half note, quarter rest',
      );
      expect(bar('gtr-s4-m18-03', 5), contains('E4 dotted quarter, D4 eighth'));
      expect(bar('gtr-s4-m18-03', 7), contains('C4 whole note'));
      expect(bar('gtr-s4-m18-06', 9), contains('time signature 6/8'));
      expect(bar('gtr-s4-m19a-17', 0), contains('. half rest, C4 quarter'));
    });

    testWidgets('during a run the staff follows the click', (t) async {
      final score = _score('gtr-s4-m18-01');
      Widget at(double beat, {Map<int, StripMark> marks = const {}}) =>
          practiceHost(
            Scaffold(
              body: PracticeStaffStrip(
                score: score,
                bars: score.staffBars!,
                displayBeat: beat,
                moving: true,
                marks: marks,
              ),
            ),
          );
      await t.pumpWidget(at(-2));
      expect(find.text('Bar 1 of 8'), findsOneWidget);
      expect(_painter(t).displayBeat, -2);
      // The TAB is hidden: the staff says the note, not its string and fret.
      expect(_spoken(t), 'Now: G3');
      const marks = {
        0: StripMark(PracticeMark.correct),
        1: StripMark(PracticeMark.differentNote, observedMidi: 60),
        2: StripMark(PracticeMark.couldNotHear),
      };
      await t.pumpWidget(at(5.2, marks: marks));
      expect(find.text('Bar 2 of 8'), findsOneWidget);
      expect(find.bySemanticsLabel("Last note: Couldn't hear"), findsOneWidget);
      expect(t.takeException(), isNull);
      // The bars cannot be turned while the line moves.
      await t.tap(find.byKey(_next), warnIfMissed: false);
      await t.pump();
      expect(find.text('Bar 2 of 8'), findsOneWidget);
      // With the TAB open its strip speaks; the staff names its bar.
      await t.tap(find.byKey(_toggle));
      await t.pump();
      expect(_spoken(t), startsWith('Staff, bar 2 of 8'));
      expect(
        find.bySemanticsLabel("Last note: Couldn't hear"),
        findsOneWidget,
        reason: 'spoken once, not twice',
      );
    });

    testWidgets('a loop opens at its first bar', (t) async {
      late PracticeSessionController controller;
      await t.pumpWidget(
        practiceHost(
          _screen(
            _lesson('gtr-s4-m18-09'),
            onController: (c) => controller = c,
          ),
        ),
      );
      controller.loopBars = (first: 2, last: 3);
      await t.pump();
      expect(find.text('Bar 3 of 8'), findsOneWidget);
      // Also after the learner had turned to another bar.
      await t.ensureVisible(find.byKey(_next));
      await t.tap(find.byKey(_next));
      await t.pump();
      expect(find.text('Bar 4 of 8'), findsOneWidget);
      controller.loopBars = (first: 5, last: 5);
      await t.pump();
      expect(find.text('Bar 6 of 8'), findsOneWidget);
    });

    testWidgets('the TAB stays open when a held note is stopped', (t) async {
      late PracticeSessionController c;
      Widget screen() => practiceHost(
        _screen(_lesson('gtr-s4-m18-01'), onController: (it) => c = it),
      );
      await t.pumpWidget(screen());
      await t.pump();
      await t.ensureVisible(find.byKey(_toggle));
      await t.tap(find.byKey(_toggle));
      await t.pump();
      expect(find.byKey(_tab), findsOneWidget);
      // Held note: the wait help below, no settings above. Stopped: both turn
      // round in one frame.
      c
        ..phase = PracticePhase.running
        ..heldEvent = 1;
      await t.pumpWidget(screen());
      await t.pump();
      expect(find.byKey(_tab), findsOneWidget);
      c
        ..phase = PracticePhase.finished
        ..heldEvent = null;
      await t.pumpWidget(screen());
      await t.pump();
      expect(find.byKey(_tab), findsOneWidget);
    });

    Widget strip(
      String id, {
      double width = 308,
      double beat = 0,
      double entry = 0,
      bool moving = false,
      ({double start, double end})? loop,
      Map<int, StripMark> marks = const {},
      Widget? cover,
    }) {
      final score = _score(id);
      return practiceHost(
        Scaffold(
          body: SingleChildScrollView(
            child: Center(
              child: SizedBox(
                width: width,
                child: PracticeStaffStrip(
                  score: score,
                  bars: score.staffBars!,
                  displayBeat: beat,
                  entryBeat: entry,
                  moving: moving,
                  loop: loop,
                  marks: marks,
                  showNoteNames: true,
                  cover: cover,
                ),
              ),
            ),
          ),
        ),
      );
    }

    testWidgets('a count-in shows the bar the run enters at', (t) async {
      await t.pumpWidget(
        strip(
          'gtr-s4-m18-05',
          beat: 29,
          entry: 32,
          moving: true,
          loop: (start: 32, end: 48),
        ),
      );
      expect(find.text('Bar 9 of 16'), findsOneWidget);
      expect(_painter(t).barNow.sharps, 2);
      expect(_spoken(t), startsWith('Staff, bar 9 of 16'));
    });

    testWidgets('after a run the TAB speaks the bar that is turned to', (
      t,
    ) async {
      await t.pumpWidget(
        strip(
          'gtr-s4-m18-03',
          beat: 32,
          marks: {
            for (final e in _score('gtr-s4-m18-03').events)
              e.index: const StripMark(PracticeMark.correct),
          },
        ),
      );
      expect(find.bySemanticsLabel(RegExp('^Now: C4')), findsOneWidget);
      expect(find.bySemanticsLabel('End of the line'), findsNothing);
    });

    testWidgets('note names on the closer TAB are short', (t) async {
      Iterable<String> names() =>
          (t.widget<CustomPaint>(find.byKey(_tab)).painter! as TabStripPainter)
              .noteNames
              .values;
      await t.pumpWidget(strip('gtr-s4-m18-05'));
      expect(names(), containsAll(['G', 'F♯']));
      expect(names(), isNot(contains('G3')));
      await t.pumpWidget(strip('gtr-s4-m18-05', width: 700));
      expect(names(), containsAll(['G3', 'F♯4']));
    });

    testWidgets('the hidden-line text keeps the height of the plain strip', (
      t,
    ) async {
      const cover = Key('cover');
      await t.pumpWidget(
        strip('gtr-s4-m18-01', cover: const SizedBox(key: cover)),
      );
      expect(t.getSize(find.byKey(cover)).height, OstinatoSize.scoreStrip);
    });

    test('a new key signature stays clear of the note before it', () {
      final bars = _score('gtr-s4-m18-05').staffBars!;
      for (final width in [308.0, 335.0, 390.0, 700.0]) {
        final layout = StaffLayout(
          width: width,
          bars: bars,
          beatsPerBar: 4,
          moving: false,
        );
        final canvas = TestRecordingCanvas();
        PracticeStaffPainter(
          bars: bars,
          layout: layout,
          displayBeat: 28,
          barNow: bars[7],
          marks: const {},
          heldEvent: null,
          loop: null,
          theme: const PracticeVisualTheme(),
          bold: false,
          ink: const Color(0xFF000000),
          paper: const Color(0xFFFFFFFF),
          now: const Color(0xFF880000),
        ).paint(canvas, Size(width, OstinatoSize.staffStrip));
        // The last note of bar 8 (up stem on its right) and bar 9's first.
        final note = layout.xOf(31, 28), next = layout.xOf(32, 28);
        final lines = <double>[];
        for (final call in canvas.invocations) {
          if (call.invocation.memberName != #drawLine) continue;
          final a = call.invocation.positionalArguments[0] as Offset;
          final b = call.invocation.positionalArguments[1] as Offset;
          if (a.dx == b.dx &&
              a.dy == layout.yOf(8) &&
              b.dy == layout.yOf(0) &&
              a.dx > note &&
              a.dx < next) {
            lines.add(a.dx);
          }
        }
        expect(lines, hasLength(2), reason: '$width');
        for (final x in lines) {
          expect(x - note, greaterThan(1.7 * StaffLayout.half));
        }
      }
    });

    testWidgets('a help level that hides the line hides the staff too', (
      t,
    ) async {
      final level = GhostLevel.values.firstWhere(
        (l) =>
            !GhostPolicy.itemsFor(l).contains(GhostItem.notation) &&
            !GhostPolicy.itemsFor(l).contains(GhostItem.tab),
      );
      await t.pumpWidget(
        practiceHost(_screen(_lesson('gtr-s4-m18-03'), ghostLevel: level)),
      );
      await t.pump();
      expect(find.byType(PracticeStripArea), findsOneWidget);
      expect(find.byKey(_staff), findsNothing);
      expect(find.byKey(_tab), findsNothing);
      expect(find.byKey(_toggle), findsNothing);
      expect(find.byKey(const Key('ghost-step-line-hidden')), findsOneWidget);
    });
  });

  group('14 languages, large text, small screen', () {
    late ContentRepository repo;
    late CueTextResolver cue;
    setUpAll(() async {
      await loadRealFonts();
      await prepareRootTranslations();
      repo = await ContentRepository.load();
      cue = await CueTextResolver.load();
    });
    setUp(() {
      pinViewport360x640();
      addTearDown(resetViewport);
    });

    for (final language in overflowLanguages) {
      testWidgets('$language: nothing overflows at 1.0, 2.0 and the '
          'largest sizes', (t) async {
        for (final id in ['gtr-s4-m18-01', 'gtr-s4-m18-05']) {
          for (final (scale, brightness) in const [
            (TextScaler.noScaling, Brightness.light),
            (TextScaler.linear(2), Brightness.dark),
            (AndroidLargestText(), Brightness.light),
            (TextScaler.linear(iosLargestText), Brightness.light),
          ]) {
            await pumpOverflowScreen(
              t,
              // PracticeStaffStrip inside the real screen.
              screen: KeyedSubtree(
                key: ValueKey('$id $scale'),
                child: _screen(_lesson(id)),
              ),
              repo: repo,
              cue: cue,
              language: language,
              scale: scale,
              brightness: brightness,
            );
            expect(t.takeException(), isNull, reason: '$id $scale');
            expect(largestTextFaults(t), isEmpty, reason: '$id $scale');
            expect(find.byType(PracticeStaffStrip), findsOneWidget);
            // A translated label: not the English source.
            if (language != 'en') {
              expect(_spoken(t), isNot(contains('Staff, bar')));
              expect(_spoken(t), isNot(contains('quarter note')));
              expect(find.text('Hide the TAB'), findsNothing);
              expect(find.text('Show the TAB'), findsNothing);
            }
            // Music is not mirrored, nor are its two arrows.
            expect(
              t.getCenter(find.byKey(_previous)).dx,
              lessThan(t.getCenter(find.byKey(_next)).dx),
            );
            final p = _painter(t);
            expect(
              p.layout.xOf(1, p.displayBeat),
              greaterThan(p.layout.xOf(0, p.displayBeat)),
            );
          }
        }
      });
    }

    testWidgets('B♭ is called B where B is called H', (t) async {
      final score = _score('gtr-s4-m18-04');
      for (final (language, flat, plain) in [
        ('de', 'B', 'H'),
        ('pl', 'B', 'H'),
        ('en', 'B♭', 'B'),
        ('tr', 'Si♭', 'Si'),
      ]) {
        await pumpOverflowScreen(
          t,
          screen: Scaffold(
            key: ValueKey(language),
            body: PracticeStaffStrip(
              score: score,
              bars: score.staffBars!,
              displayBeat: 0,
              moving: false,
              showNoteNames: true,
            ),
          ),
          repo: repo,
          cue: cue,
          language: language,
          scale: TextScaler.noScaling,
          brightness: Brightness.light,
        );
        final tab = t.widget<CustomPaint>(find.byKey(_tab)).painter!;
        final names = (tab as TabStripPainter).noteNames;
        String of(String pitch) =>
            names[score.events.firstWhere((e) => e.pitchName == pitch).index]!;
        expect(of('B♭3'), flat, reason: language);
        expect(of('B3'), plain, reason: language);
      }
    });

    testWidgets('the notation colours follow the theme', (t) async {
      for (final brightness in Brightness.values) {
        await pumpOverflowScreen(
          t,
          screen: _screen(_lesson('gtr-s4-m18-03')),
          repo: repo,
          cue: cue,
          language: 'en',
          scale: TextScaler.noScaling,
          brightness: brightness,
        );
        await t.pumpAndSettle();
        final palette = OstinatoPalette.of(t.element(find.byKey(_staff)));
        final p = _painter(t);
        expect((p.ink, p.paper), (palette.notationInk, palette.notationPaper));
      }
    });
  });
}
