// OST-096 (DEN-AE-11, DEN-AE-28, DEN-AE-12): the tempo slider, the two loop
// range sliders and the Settings recording switch have a spoken name and a
// meaningful value; the calibration link is a 48 dp tap target.
//
// `labeledTapTargetGuideline` does not see these controls (the slider thumb
// is not a labelled tap node), so the names are asserted on the semantics
// tree directly: name = the localized existing copy pair, never empty.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_locale.dart';
import 'package:ostinato/app/app_translation_catalog.dart'
    show localeForLanguageTag;
import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/practice/display/practice_display_preferences.dart';
import 'package:ostinato/app/practice/loop/practice_loop_screen.dart';
import 'package:ostinato/app/practice/loop/practice_outcome.dart';
import 'package:ostinato/app/practice/loop/practice_score.dart';
import 'package:ostinato/app/practice/loop/practice_transport.dart';
import 'package:ostinato/app/practice/loop/reference_listen.dart';
import 'package:ostinato/app/practice/own_recording/own_recording_copy.dart';
import 'package:ostinato/app/practice/own_recording/own_recording_preference.dart';
import 'package:ostinato/app/screens/settings_screen.dart';
import 'package:ostinato/app/stage/tool_shelf.dart';

import 'support/localized_widget_ready.dart';
import 'support/ux_05f_rig.dart';

Widget _host(String tag, Widget home) => MaterialApp(
  locale: localeForLanguageTag(tag),
  supportedLocales: appSupportedLocales,
  localizationsDelegates: appLocalizationsDelegates,
  home: home,
);

V1Lesson _lesson() => V1Lesson.fromJson(
  jsonDecode(File('content/v1/gtr/gtr-s1-m02-02.json').readAsStringSync()),
);

/// What the platform reads for [n]: its own data merged with merged-up
/// children ([SemanticsNode.getSemanticsData]).
String _words(SemanticsNode n) {
  final d = n.getSemanticsData();
  return '${d.label} ${d.value}'.trim();
}

/// Semantics nodes below (and including) [node].
Iterable<SemanticsNode> _tree(SemanticsNode node) sync* {
  yield node;
  final kids = <SemanticsNode>[];
  node.visitChildren((c) {
    kids.add(c);
    return true;
  });
  for (final k in kids) {
    yield* _tree(k);
  }
}

String _expected(WidgetTester t, Finder anchor, String en, String tr) =>
    localized(t.element(anchor), en, tr);

final class _Pref implements OwnRecordingPreference {
  bool on = false;
  @override
  Future<bool> read() async => on;
  @override
  Future<void> write(bool value) async => on = value;
}

final class _DisplayPref implements PracticeDisplayPreference {
  @override
  Future<PracticeDisplaySettings> read() async =>
      const PracticeDisplaySettings();
  @override
  Future<void> write(PracticeDisplaySettings settings) async {}
}

void main() {
  for (final tag in const ['en', 'tr', 'ar']) {
    group('names and values ($tag)', () {
      testWidgets('practice screen: tempo slider and loop range', (t) async {
        final handle = t.ensureSemantics();
        final rig = Rig05f();
        await boot05f(
          t,
          _host(
            tag,
            PracticeLoopScreen(
              lesson: _lesson(),
              progress: Mem05f(),
              seed: 1,
              controllerFactory: rig.factory,
            ),
          ),
        );
        await waitForLocalizedFixture(
          t,
          languageTag: tag,
          anchor: find.byKey(const Key('practice-tempo-slider')),
          reason: 'practice screen',
        );
        final slider = find.byKey(const Key('practice-tempo-slider'));
        final name = _expected(t, slider, 'Tempo', 'Tempo');
        expect(name, isNotEmpty);
        final node = t.getSemantics(slider);
        final data = node.getSemanticsData();
        expect(data.label, contains(name), reason: 'tempo slider name');
        // The value is the BPM number, not a percentage of the range.
        expect(data.value, isNot(contains('%')), reason: data.value);
        expect(
          data.value,
          matches(RegExp(r'^[0-9]+$')),
          reason: 'value of ${node.toStringDeep()}',
        );

        // Loop on: the range slider appears.
        await t.ensureVisible(find.byKey(const Key('practice-loop')));
        await t.tap(find.byKey(const Key('practice-loop')));
        await t.pump();
        final range = find.byKey(const Key('practice-loop-range'));
        expect(range, findsOneWidget);
        final loopName = _expected(t, range, 'Loop', 'Döngü');
        final thumbs = _tree(t.getSemantics(range)).where(
          (n) => n.getSemanticsData().hasAction(SemanticsAction.increase),
        );
        expect(thumbs, isNotEmpty, reason: 'range slider thumbs');
        for (final th in thumbs) {
          expect(
            _words(th),
            contains(loopName),
            reason: 'loop thumb has no spoken name: ${_words(th)}',
          );
          expect(_words(th), matches(RegExp(r'[0-9]')));
        }
        await dispose05f(t, rig);
        handle.dispose();
      });

      testWidgets('settings: own-recording switch and display switch', (
        t,
      ) async {
        final handle = t.ensureSemantics();
        await t.pumpWidget(
          _host(
            tag,
            Scaffold(
              body: SingleChildScrollView(
                child: Column(
                  children: [
                    OwnRecordingSettingCard(preference: _Pref()),
                    PracticeDisplaySettingCard(
                      controller: PracticeDisplayController(
                        preference: _DisplayPref(),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        final own = find.byKey(const Key('settings-own-recording-switch'));
        await waitForLocalizedFixture(
          t,
          languageTag: tag,
          anchor: own,
          reason: 'settings',
        );
        await t.pump();
        // The card title is a small-caps kicker: the screen reader gets it
        // upper-cased in the locale's own rules.
        final title = appUpperCase(
          t.element(own),
          uiTextOf(t, own, OwnRecordingCopy.settingTitle),
        );
        expect(title, isNotEmpty);
        final node = t.getSemantics(own);
        expect(
          node.getSemanticsData().label,
          contains(title),
          reason: 'own-recording switch has no name: "${_words(node)}"',
        );
        // Control: the existing MergeSemantics switch keeps its name.
        final other = find.byKey(const Key('settings-left-handed-switch'));
        if (other.evaluate().isNotEmpty) {
          expect(t.getSemantics(other).label, isNotEmpty);
        }
        handle.dispose();
      });

      testWidgets('stage shelf: loop range slider', (t) async {
        final handle = t.ensureSemantics();
        final rig = Rig05f();
        final c = rig.factory(
          PracticeScore.parse('E2 F2 G2 A2 | B2 C3 D3 E3'),
          PracticeTempo(openBpm: 60, targetBpm: 60),
          const PassCriteria(minAccuracy: .8),
        );
        final listen = ReferenceListenController();
        addTearDown(listen.dispose);
        t.view.physicalSize = const Size(900, 3000);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        await t.pumpWidget(
          _host(
            tag,
            Scaffold(
              body: SingleChildScrollView(
                child: ToolShelf(
                  open: true,
                  onToggle: () {},
                  controller: c,
                  listen: listen,
                  pinned: false,
                  onPinned: (_) {},
                ),
              ),
            ),
          ),
        );
        await t.pump();
        c.loopBars = (first: 0, last: 1);
        await t.pump();
        final range = find.byKey(const Key('stage-loop-range'));
        await waitForLocalizedFixture(
          t,
          languageTag: tag,
          anchor: range,
          reason: 'shelf',
        );
        final loopName = _expected(t, range, 'Loop', 'Döngü');
        final thumbs = _tree(t.getSemantics(range)).where(
          (n) => n.getSemanticsData().hasAction(SemanticsAction.increase),
        );
        expect(thumbs, isNotEmpty);
        for (final th in thumbs) {
          expect(_words(th), contains(loopName), reason: _words(th));
        }
        await dispose05f(t, rig);
        handle.dispose();
      });
    });
  }

  group('calibration link is a 48 dp target', () {
    testWidgets('practice screen with the badge visible', (t) async {
      final handle = t.ensureSemantics();
      final rig = Rig05f();
      await boot05f(
        t,
        _host(
          'en',
          PracticeLoopScreen(
            lesson: _lesson(),
            progress: Mem05f(),
            seed: 1,
            controllerFactory: rig.factory,
          ),
        ),
      );
      await waitForLocalizedFixture(
        t,
        languageTag: 'en',
        anchor: find.byKey(const Key('practice-tempo-slider')),
        reason: 'practice screen',
      );
      final badge = find.byKey(const Key('practice-calibration-badge'));
      expect(badge, findsOneWidget, reason: 'badge must be visible here');
      final ink = find.ancestor(of: badge, matching: find.byType(InkWell));
      expect(ink, findsOneWidget);
      final size = t.getSize(ink);
      expect(size.height, greaterThanOrEqualTo(48), reason: '$size');
      expect(size.width, greaterThanOrEqualTo(48), reason: '$size');
      await expectLater(t, meetsGuideline(androidTapTargetGuideline));
      await expectLater(t, meetsGuideline(iOSTapTargetGuideline));
      await dispose05f(t, rig);
      handle.dispose();
    });
  });
}

String uiTextOf(WidgetTester t, Finder anchor, (String, String) copy) =>
    localized(t.element(anchor), copy.$1, copy.$2);
