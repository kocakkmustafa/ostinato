import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/audio/mic_permission_gate.dart';
import 'package:ostinato/app/ostinato_release_policy.dart';
import 'package:ostinato/app/practice/loop/practice_score.dart';
import 'package:ostinato/app/voice/voice_key.dart';
import 'package:ostinato/app/voice/voice_marks.dart';
import 'package:ostinato/app/voice/voice_staff.dart';
import 'package:ostinato/app/voice/voice_task.dart';
import 'package:ostinato/app/voice/voice_tone.dart';
import 'package:ostinato/app/voice/voice_words.dart';

import 'support/voice_screen_rig.dart';

/// O2-158: the staff of module s3-m13, marks, asked intervals, unseen lines.
void main() {
  setUp(() => MicPermissionGate.knownGranted = true);
  tearDown(() => MicPermissionGate.knownGranted = false);
  Finder k(String key) => find.byKey(Key(key));

  Future<void> shot(WidgetTester t, String name) async {
    // `VOICE_SHOTS=<folder>` keeps a picture of each screen to look at.
    if (Platform.environment['VOICE_SHOTS'] case final folder?) {
      final box = t.renderObject<RenderRepaintBoundary>(
        find.byType(RepaintBoundary).first,
      );
      await t.runAsync(() async {
        final image = await box.toImage(pixelRatio: 2);
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        File('$folder/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
      });
    }
  }

  Future<void> open(WidgetTester t, VoiceScreenRig rig) async {
    t.view.physicalSize = const Size(390, 2600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(home: RepaintBoundary(child: rig.screen)));
    await t.pumpAndSettle();
    await shot(t, rig.session.task.lesson.id);
  }

  /// Sings the current line of [rig] in tune and in time.
  Future<void> sing(WidgetTester t, VoiceScreenRig rig) async {
    final s = rig.session;
    final beat = 60 / s.bpm;
    final notes = s.plan!.notes;
    final pcm = [
      ...List.filled((s.countIn * 44100).round(), 0.0),
      ...renderVoiceTones([
        for (final (i, e) in s.score!.events.indexed)
          (
            at: e.startBeat * beat,
            midi: notes[i].toDouble(),
            seconds: e.durationBeats * beat * .95,
          ),
      ], sampleRate: 44100),
      ...List.filled(2 * 44100, 0.0),
    ];
    for (var i = 0; i + 4410 <= pcm.length && s.tracker.isActive; i += 4410) {
      rig.source.pushChunk(pcm.sublist(i, i + 4410));
      await t.pump();
    }
    await t.pump();
  }

  test('do of C, G and F stands where it is written', () {
    int step(VoiceStaffKey key, String degree) =>
        key.step(PracticeScore.parse(degree).events.first);
    // Bottom line E4 = 0: C4 lies one ledger line below the staff.
    expect(step(VoiceStaffKey.c, '1:q'), -2);
    expect(step(VoiceStaffKey.c, "1':q"), 5);
    expect(step(VoiceStaffKey.g, '1:q'), 2);
    expect(step(VoiceStaffKey.g, '7,:q'), 1);
    expect(step(VoiceStaffKey.f, '1:q'), 1);
    expect(step(VoiceStaffKey.f, '5:q'), 5);
  });

  test('every sung line of the module has a staff in the right key', () {
    for (final f in Directory('content/v1/voc').listSync()) {
      final id = f.uri.pathSegments.last.split('.').first;
      final lesson = voiceLesson(id);
      final task = VoiceTask.of(lesson);
      if (task == null) continue;
      expect(
        task.staffKeys.length,
        id.startsWith('voc-s3-m13-') ? task.items.length : 0,
        reason: id,
      );
      if (task.staffKeys.isEmpty) continue;
      // The key is the one the lesson names, and nothing needs an accidental.
      final text = lesson.goal.en.contains(RegExp('[CGF] major'))
          ? [lesson.goal.en]
          : [for (final e in lesson.explanation) e.en];
      if (task.staffKeys.length == 1 && id != 'voc-s3-m13-11') {
        for (final key in VoiceStaffKey.values) {
          if (text.any(
            (s) => s.contains('in ${key.name.toUpperCase()} major'),
          )) {
            expect(task.staffKeys.single, key, reason: id);
          }
        }
      }
      for (final line in task.items) {
        expect(line.events.every((e) => e.degreeShift == 0), isTrue);
      }
    }
  });

  test('unseen lines hold what the lesson names', () {
    for (var seed = 0; seed < 200; seed++) {
      for (final (id, bars) in [('voc-s3-m13-10', 4), ('voc-s3-m13-11', 8)]) {
        final task = VoiceTask.of(voiceLesson(id), random: math.Random(seed))!;
        for (final line in task.items) {
          expect(line.totalBeats, bars * 4);
          final d = [for (final e in line.events) e.degree!];
          expect(d.every((n) => n >= 1 && n <= 5), isTrue);
          expect(d.last, 1);
          final leaps = [
            for (var i = 1; i < d.length; i++) (d[i] - d[i - 1]).abs(),
          ];
          expect(leaps.any((n) => n == 3 || n == 4), isTrue, reason: '$d');
          final lengths = {for (final e in line.events) e.durationBeats};
          expect(lengths, containsAll([.5, 1.0, 2.0]));
          if (bars == 8) {
            expect(lengths, contains(1.5));
            // The rest that ends the first half.
            expect(line.events.where((e) => e.endBeat == 14), hasLength(1));
          }
        }
      }
    }
  });

  test('asked intervals are always M2, M3, P4 or P5', () async {
    final seen = <String>{};
    final starts = <int>{};
    for (var seed = 0; seed < 40; seed++) {
      for (final line in VoiceTask.of(
        voiceLesson('voc-s2-m06-08'),
        random: math.Random(seed),
      )!.items) {
        final [low, high] = line.events;
        final by = degreeSemitones(high) - degreeSemitones(low);
        expect(const [2, 4, 5, 7], contains(by));
        seen.add('$by');
        starts.add(low.degree!);
      }
    }
    expect(seen, hasLength(4));
    expect(starts, {1, 2});
    final rig = VoiceScreenRig('voc-s2-m06-08');
    await rig.session.load();
    // Only the starting note sounds.
    expect(rig.session.sample, hasLength(1));
    expect(
      rig.session.sample.single.midi,
      rig.session.plan!.notes.first.toDouble(),
    );
    rig.session.dispose();
  });

  test('voice opens in one place, and the build switch goes with it', () {
    expect(ostinatoOpenInstruments.contains('voice'), ostinatoVoiceAvailable);
    // Tests and debug builds always have the screens.
    expect(ostinatoVoiceInBuild, isTrue);
  });

  test('marks stand on notes that exist', () {
    for (final id in VoiceMarks.lessons) {
      final marks = VoiceMarks.of(id);
      final score = VoiceTask.of(voiceLesson(id))!.items.single;
      final inBar = <int, int>{};
      for (final e in score.events) {
        inBar.update(
          e.startBeat ~/ score.beatsPerBar + 1,
          (n) => n + 1,
          ifAbsent: () => 1,
        );
      }
      for (final bar in [
        ...marks.loudness.keys,
        ...marks.short,
        for (final (a, b) in marks.slurs) ...[a, b],
      ]) {
        expect(inBar[bar], isNotNull, reason: '$id $bar');
      }
      for (final (bar, n) in marks.accents) {
        expect(inBar[bar], greaterThan(n), reason: '$id $bar');
      }
      // A staccato bar is written in short notes with rests between.
      for (final e in score.events) {
        if (marks.short.contains(e.startBeat ~/ score.beatsPerBar + 1)) {
          expect(e.durationBeats, .5, reason: id);
        }
      }
    }
    final accents = VoiceMarks.of('voc-s3-m14-12').accents;
    final line = VoiceTask.of(voiceLesson('voc-s3-m14-12'))!.items.single;
    expect(
      [
        for (final (bar, n) in accents)
          line.events
              .where((e) => e.startBeat ~/ 4 + 1 == bar)
              .elementAt(n)
              .degree,
      ],
      // "The sol in bar 2, the la in bar 10 and the fa in bar 15."
      [5, 6, 4],
    );
  });

  test('each note of a song carries one syllable, bar by bar', () {
    expect(VoiceWords.lessons, hasLength(8));
    for (final id in VoiceWords.lessons) {
      final words = VoiceWords.of(id)!;
      final score = VoiceTask.of(voiceLesson(id))!.items.single;
      final inBar = List.filled(words.bars.length, 0);
      for (final e in score.events) {
        inBar[e.startBeat ~/ score.beatsPerBar]++;
      }
      expect([for (final b in words.bars) b.length], inBar, reason: id);
      expect(words.notes.first.text, isNotEmpty, reason: id);
      expect(words.verse, isNot(contains(RegExp('[-_^|/‿]|,,'))), reason: id);
      // A held syllable follows one that is sung without a rest between.
      for (final (i, s) in words.notes.indexed) {
        if (s.text.isEmpty) {
          expect(
            score.events[i].startBeat,
            closeTo(score.events[i - 1].endBeat, 1e-6),
            reason: '$id $i',
          );
        }
      }
    }
    // Vaccai prints "Co- nlie- ve" and "Pre- ssoa- lmo- rir"; the verse is
    // read as words, with the same letters.
    final scale = VoiceWords.of('voc-s3-m14-09')!;
    expect(scale.verse, startsWith('Manca sollecita\nPiù dell’usato,\n'));
    expect(scale.verse, contains('\nCon lieve fiato,\n'));
    expect(scale.verse, endsWith('\npresso al morir.'));
    expect(
      scale.notes.map((s) => s.text.replaceAll('‿', '')).join(),
      scale.verse.replaceAll(RegExp(r'\s'), ''),
    );
    expect(
      VoiceWords.of('voc-s4-m19-06')!.verse,
      startsWith('Guten Abend, gut’ Nacht,\nmit Rosen bedacht,\n'),
    );
  });

  test('Vaccai No. 12: the grace notes of the print', () {
    final words = VoiceWords.of('voc-s4-m17-11')!;
    expect(words.notes.where((n) => n.grace), hasLength(26));
    // "Bar 20 turns the pattern into quick sixteenths, 6-5 four times."
    expect(words.bars[19].where((n) => n.grace), hasLength(4));
    final line = VoiceTask.of(voiceLesson('voc-s4-m17-11'))!.items.single;
    // The print raises the 5 in bar 11.
    expect(
      line.events.where((e) => e.degreeShift != 0).map((e) => e.startBeat),
      [15.5, 20.5],
    );
  });

  test('no lesson speaks of words the app does not show', () {
    for (final f in Directory('content/v1/voc').listSync().whereType<File>()) {
      final id = f.uri.pathSegments.last.replaceAll('.json', '');
      if (!id.startsWith('voc-')) continue;
      final lesson = voiceLesson(id);
      final said = [
        lesson.practice.task.en,
        for (final e in lesson.explanation) e.en,
      ].join(' ');
      if (said.contains('words under the notes') ||
          said.contains('once with the words')) {
        expect(VoiceWords.of(id), isNotNull, reason: id);
      }
    }
  });

  testWidgets('a song shows its verse, and its syllables while singing', (
    t,
  ) async {
    for (final id in VoiceWords.lessons) {
      final rig = VoiceScreenRig(id);
      await open(t, rig);
      expect(k('voice-words'), findsOneWidget, reason: id);
      expect(find.text(VoiceWords.of(id)!.verse), findsOneWidget, reason: id);
      expect(t.takeException(), isNull, reason: id);
      if (id == 'voc-s4-m19-07') {
        await t.tap(k('voice-start'));
        await t.pump();
        await t.pump();
        expect(rig.session.singing, isTrue);
        expect(k('voice-words'), findsNothing);
        expect(t.takeException(), isNull);
        await shot(t, '$id-singing');
        await t.tap(k('voice-stop'));
        await t.pumpAndSettle();
      }
      await t.pumpWidget(const SizedBox());
    }
  });

  testWidgets('an unseen line: staff and do before, the line after', (t) async {
    final rig = VoiceScreenRig('voc-s3-m13-10');
    await open(t, rig);
    expect(k('voice-staff'), findsOneWidget);
    expect(k('voice-hear-do'), findsOneWidget);
    expect(k('voice-sample'), findsNothing);
    expect(k('voice-hear-tried'), findsNothing);
    expect(rig.session.home.single.midi, rig.session.plan!.doMidi);
    final first = rig.session.score!;
    await t.tap(k('voice-start'));
    await t.pump();
    await t.pump();
    expect(k('voice-hear-do'), findsNothing);
    await sing(t, rig);
    expect(rig.session.item, 1);
    expect(k('voice-hear-tried'), findsOneWidget);
    expect(rig.session.tried, hasLength(first.events.length));
    await t.tap(k('voice-stop'));
    await t.pumpAndSettle();
  });

  testWidgets('the asked interval stands on the screen', (t) async {
    final rig = VoiceScreenRig('voc-s2-m06-08');
    await open(t, rig);
    expect(k('voice-interval'), findsOneWidget);
    expect(k('voice-staff'), findsNothing);
    expect(
      find.textContaining('then ${rig.session.interval} above it'),
      findsOneWidget,
    );
  });

  testWidgets('lines with marks, numbers and a second voice are drawn', (
    t,
  ) async {
    for (final id in [
      ...VoiceMarks.lessons,
      'voc-s3-m13-07',
      'voc-s3-m13-05',
      'voc-s4-m18-13',
    ]) {
      final rig = VoiceScreenRig(id);
      await open(t, rig);
      expect(k('voice-line'), findsOneWidget, reason: id);
      expect(t.takeException(), isNull, reason: id);
      await t.pumpWidget(const SizedBox());
    }
  });
}
