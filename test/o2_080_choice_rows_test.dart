// O2-080, returned by the device desk (desk 15, Android, font size 2.0): the
// two rows of choices of the tuner stand under each other in large text, and
// the round pill round them cut "Ukulele" and "Chromatic". Nothing overflowed,
// so no test saw it. Here every label is measured against its own segment and
// the shape drawn round the row, in all languages. In Arabic the choices stood
// in reverse, the first one at the bottom.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/content.dart';
import 'package:ostinato/app/cue_text.dart';
import 'package:ostinato/app/design/choice_row.dart';
import 'package:ostinato/app/tuner/tuner_controller.dart';
import 'package:ostinato/app/tuner/tuner_guidance.dart';
import 'package:ostinato/app/tuner/tuner_screen.dart';
import 'package:ostinato/app/tuner/tunings.dart';
import 'package:ostinato_audio/ostinato_audio.dart';

import 'support/largest_text.dart';
import 'support/localized_widget_ready.dart';
import 'support/overflow_rig.dart';

const _instrument = Key('tuner-instrument');
const _mode = Key('tuner-mode');

void main() {
  late ContentRepository repo;
  late CueTextResolver cue;

  setUpAll(() async {
    await loadRealFonts();
    await prepareRootTranslations();
    repo = await ContentRepository.load();
    cue = await CueTextResolver.load();
  });

  Future<TunerController> show(
    WidgetTester t, {
    required String tag,
    required TextScaler scale,
    required double width,
  }) async {
    addTearDown(resetViewport);
    t.view.devicePixelRatio = 1;
    final source = FakeAudioSource();
    final controller = TunerController(source: source);
    addTearDown(source.dispose);
    await pumpOverflowScreen(
      t,
      screen: TunerScreen(controller: controller),
      repo: repo,
      cue: cue,
      language: tag,
      scale: scale,
      width: width,
    );
    await t.pump(const Duration(milliseconds: 300));
    return controller;
  }

  List<Finder> segments(Key row) {
    final all = find.descendant(
      of: find.byKey(row),
      matching: find.byType(TextButton),
    );
    return [for (var i = 0; i < all.evaluate().length; i++) all.at(i)];
  }

  for (final width in <double>[320, 360, 390]) {
    // 1.35 is where the rows begin to stand under each other.
    for (final scale in [
      for (final x in [1.0, 1.3, 1.35, 1.6, 2.0, iosLargestText])
        TextScaler.linear(x),
      const AndroidLargestText(),
    ]) {
      final at = '${width.round()} wide, $scale';
      testWidgets('every label is whole, $at', (t) async {
        final faults = <String>{};
        for (final tag in overflowLanguages) {
          await show(t, tag: tag, scale: scale, width: width);
          for (final instrument in TunerInstrument.values) {
            final choice = segments(_instrument)[instrument.index];
            await t.ensureVisible(choice);
            await t.tap(choice);
            await t.pumpAndSettle();
            faults.addAll([
              for (final f in [
                ...outsideSegments(t),
                ...fadedChips(t),
                ...brokenWords(t, under: find.byKey(_instrument)),
                ...brokenWords(t, under: find.byKey(_mode)),
                ...cutParagraphs(t, find.byType(ChoiceWord)),
                ...brokenWords(t, under: find.byType(ChoiceWord), widest: 262),
              ])
                '$tag: $f',
            ]);
          }
          await t.pumpWidget(const SizedBox());
        }
        expect(faults, isEmpty, reason: faults.join('\n'));
      });
    }
  }

  for (final tag in ['en', 'de', 'ar']) {
    testWidgets('$tag: under each other in reading order, each at least 48 '
        'high and chosen by its own place', (t) async {
      final c = await show(
        t,
        tag: tag,
        scale: const TextScaler.linear(2),
        width: 360,
      );
      for (final row in [_instrument, _mode]) {
        final places = [for (final s in segments(row)) t.getRect(s)];
        expect(places, hasLength(3));
        for (var i = 0; i < 3; i++) {
          expect(places[i].height, greaterThanOrEqualTo(48));
          expect(places[i].width, greaterThanOrEqualTo(48));
          if (i > 0) expect(places[i].top, places[i - 1].bottom);
        }
      }
      for (final mode in TunerMode.values.reversed) {
        final choice = segments(_mode)[mode.index];
        await t.ensureVisible(choice);
        await t.tap(choice);
        await t.pumpAndSettle();
        expect(c.mode, mode);
      }
    });
  }

  testWidgets('a screen reader hears the same at every size', (t) async {
    final handle = t.ensureSemantics();
    for (final scale in const [
      TextScaler.noScaling,
      TextScaler.linear(2),
      AndroidLargestText(),
    ]) {
      await show(t, tag: 'en', scale: scale, width: 360);
      for (final (label, chosen) in [
        ('Guitar', true),
        ('Ukulele', false),
        ('Auto', true),
        ('Chromatic', false),
      ]) {
        expect(
          t.getSemantics(find.text(label)),
          isSemantics(
            label: label,
            isButton: true,
            isSelected: chosen,
            isInMutuallyExclusiveGroup: true,
            hasTapAction: true,
          ),
          reason: '$scale',
        );
      }
      await t.pumpWidget(const SizedBox());
    }
    handle.dispose();
  });

  // Words that fit stay in the pill at normal size, also where the room is
  // small: Italian goes on in a second line, German takes less room.
  for (final (tag, width, row) in [
    ('it', 360.0, _instrument),
    ('de', 320.0, _mode),
    ('fr', 320.0, _mode),
  ]) {
    testWidgets('$tag at normal size, ${width.round()} wide: beside each '
        'other', (t) async {
      await show(t, tag: tag, scale: TextScaler.noScaling, width: width);
      final tops = [for (final s in segments(row)) t.getRect(s).top];
      expect(tops.toSet(), hasLength(1));
    });
  }

  testWidgets('at normal size the row is the pill it was', (t) async {
    await show(t, tag: 'en', scale: TextScaler.noScaling, width: 390);
    for (final row in [_instrument, _mode]) {
      final places = [for (final s in segments(row)) t.getRect(s)];
      expect(places.map((r) => r.top).toSet(), hasLength(1));
      expect(places.first.height, 48);
      final button = t.widget<SegmentedButton<Object>>(
        find.descendant(
          of: find.byKey(row),
          matching: find.byWidgetPredicate((w) => w is SegmentedButton),
        ),
      );
      expect(button.style, isNull);
    }
  });
}
