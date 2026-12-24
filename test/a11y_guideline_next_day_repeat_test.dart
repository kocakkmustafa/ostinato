// O2-079: the page of the bar that comes back and the run on that one bar,
// against the accessibility guidelines, light and dark. The microphone is a
// stand-in; both pages are the real ones and the run is opened by a real tap.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_theme.dart';
import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/practice/loop/v1_practice_catalog.dart';
import 'package:ostinato/app/stage/next_day_repeat.dart';
import 'package:ostinato/app/stage/next_day_repeat_screen.dart';

import 'support/labeled_control_guideline.dart';
import 'support/localized_widget_ready.dart';
import 'support/ux_05f_rig.dart';

final Map<String, AccessibilityGuideline Function()> _guidelines =
    <String, AccessibilityGuideline Function()>{
      'android-target': () => androidTapTargetGuideline,
      'ios-target': () => iOSTapTargetGuideline,
      'labelled-target': () => labeledTapTargetGuideline,
      'text-contrast': () => textContrastGuideline,
      'labelled-control': () => labeledControlGuideline,
    };

/// State -> (day of the practice, answer): the same day, a later day, and a
/// later day after a try that could not be heard.
const Map<String, (String, RepeatResult?)> _states =
    <String, (String, RepeatResult?)>{
      'same day': ('2026-12-23', null),
      'later day': ('2026-12-22', null),
      'not heard': ('2026-12-22', RepeatResult.unclear),
    };

void main() {
  setUpAll(prepareRootTranslations);

  final lesson = V1Lesson.fromJson(
    jsonDecode(File('content/v1/gtr/gtr-s1-m02-02.json').readAsStringSync())
        as Map<String, dynamic>,
  );

  Future<Rig05f> open(
    WidgetTester t,
    Brightness b,
    (String, RepeatResult?) state,
  ) async {
    t.view.physicalSize = const Size(375, 2000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final rig = Rig05f();
    await t.pumpWidget(
      MaterialApp(
        theme: OstinatoThemes.forBrightness(b),
        home: NextDayRepeatScreen(
          lesson: lesson,
          score: V1PracticeCatalog.scoreOf(lesson)!,
          state: RepeatState(
            item: NextDayRepeat(
              lessonId: lesson.id,
              bar: 0,
              bpm: 50,
              day: state.$1,
              tries: const [RepeatResult.notYet],
              answer: state.$2,
            ),
          ),
          onChanged: (_) {},
          progress: Mem05f(),
          controllerFactory: rig.factory,
          openSetup: (_) async {},
          referencePort: (_) => null,
          now: () => DateTime(2026, 12, 23, 9),
        ),
      ),
    );
    await t.pump(const Duration(milliseconds: 100));
    return rig;
  }

  for (final b in Brightness.values) {
    for (final g in _guidelines.entries) {
      for (final s in _states.entries) {
        testWidgets('bar again/${b.name}/${s.key}/${g.key}', (t) async {
          final handle = t.ensureSemantics();
          final rig = await open(t, b, s.value);
          expect(t.takeException(), isNull);
          expect(find.byKey(const Key('repeat-title')), findsOneWidget);
          expect(
            find.byKey(const Key('repeat-play-memory')),
            s.key == 'same day' ? findsNothing : findsOneWidget,
          );
          await expectLater(t, meetsGuideline(g.value()));
          handle.dispose();
          await dispose05f(t, rig);
        });
      }

      testWidgets('bar run/${b.name}/${g.key}', (t) async {
        final handle = t.ensureSemantics();
        final rig = await open(t, b, _states['later day']!);
        await t.tap(find.byKey(const Key('repeat-play-memory')));
        for (var i = 0; i < 8; i++) {
          await t.pump(const Duration(milliseconds: 100));
        }
        expect(t.takeException(), isNull);
        expect(find.byKey(const Key('repeat-practice-slot')), findsOneWidget);
        expect(find.byKey(const Key('practice-start')), findsOneWidget);
        await expectLater(t, meetsGuideline(g.value()));
        handle.dispose();
        await dispose05f(t, rig);
      });
    }
  }
}
