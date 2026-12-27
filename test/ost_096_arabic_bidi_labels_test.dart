// OST-096: Arabic direction isolation, slider / switch spoken names and 48 dp
// tap targets on the ghost panel, the practice settings panel and the stage
// tool shelf. Not verified on a device (TalkBack / VoiceOver, Arabic screenshot).
import 'dart:ui' show Tristate;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_locale.dart';
import 'package:ostinato/app/app_translation_catalog.dart';
import 'package:ostinato/app/bidi_notation.dart';
import 'package:ostinato/app/practice/loop/ghost_screen.dart';
import 'package:ostinato/app/practice/loop/practice_loop_ghost_panel.dart';
import 'package:ostinato/app/practice/loop/practice_loop_settings_panel.dart';
import 'package:ostinato/app/practice/loop/practice_outcome.dart';
import 'package:ostinato/app/practice/loop/practice_score.dart';
import 'package:ostinato/app/practice/loop/practice_tempo_ladder.dart';
import 'package:ostinato/app/practice/loop/practice_transport.dart';
import 'package:ostinato/app/practice/loop/reference_listen.dart';
import 'package:ostinato/app/stage/tool_shelf.dart';

import 'support/l10n_union.dart';
import 'support/localized_widget_ready.dart';
import 'support/ux_05f_rig.dart';

const _lri = '\u2066', _pdi = '\u2069', _fsi = '\u2068';

Widget _host(String tag, Widget home) => MaterialApp(
  locale: localeForLanguageTag(tag),
  supportedLocales: appSupportedLocales,
  localizationsDelegates: appLocalizationsDelegates,
  home: home,
);

String _words(SemanticsNode n) {
  final d = n.getSemanticsData();
  return '${d.label} ${d.value}'.trim();
}

void main() {
  group('ar catalog: placeholder values are isolated', () {
    late AppTranslations ar;
    setUpAll(
      () => ar = AppTranslations.fromJson(
        localeForLanguageTag('ar'),
        l10nJson('ar'),
      ),
    );

    String t(String en, String tr, Map<String, Object?> v) =>
        ar.text(en, tr, values: v);

    test('loop bars: both numbers wrapped in FSI..PDI', () {
      final s = t('Loop: bars {v0}–{v1}', 'Döngü: {v0}–{v1}. ölçüler', {
        'v0': 3,
        'v1': 4,
      });
      expect(RegExp(_fsi).allMatches(s).length, 2, reason: s);
      expect(s, contains('$_fsi${'3'}$_pdi'.replaceAll('3', _digits(s, 0))));
    });

    test('tempo line: BPM, percent and target each wrapped', () {
      final s = t(
        'Tempo ♩={v0} · {v1} of the target {v2}',
        'Tempo ♩={v0} · hedef {v2} temposunun {v1}',
        {'v0': 60, 'v1': '75%', 'v2': 80},
      );
      expect(RegExp(_fsi).allMatches(s).length, 3, reason: s);
      expect(
        RegExp(_pdi).allMatches(s).length,
        greaterThanOrEqualTo(3),
        reason: s,
      );
    });

    test('notation passed as a value keeps its characters inside FSI', () {
      final s = t('Loop: bars {v0}–{v1}', 'Döngü: {v0}–{v1}. ölçüler', {
        'v0': 'E4→F4',
        'v1': 'Am7',
      });
      expect(s, contains('${_fsi}E4→F4$_pdi'));
      expect(s, contains('${_fsi}Am7$_pdi'));
    });

    test('other languages: no isolate characters are added', () {
      final en = AppTranslations.fromJson(
        localeForLanguageTag('en'),
        l10nJson('en'),
      );
      final s = en.text(
        'Loop: bars {v0}–{v1}',
        'Döngü: {v0}–{v1}. ölçüler',
        values: {'v0': 3, 'v1': 4},
      );
      expect(s, isNot(contains(_fsi)));
    });
  });

  group('isolateLtrRun', () {
    test('wraps a number range, is idempotent, skips empty', () {
      expect(isolateLtrRun('1–2'), '${_lri}1–2$_pdi');
      expect(isolateLtrRun('${_lri}1–2$_pdi'), '${_lri}1–2$_pdi');
      expect(isolateLtrRun(''), '');
    });
  });

  for (final tag in const ['en', 'ar']) {
    group('stage tool shelf ($tag)', () {
      testWidgets('switch names, loop range read order, 48 dp', (t) async {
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
        await waitForLocalizedFixture(
          t,
          languageTag: tag,
          anchor: find.byKey(const Key('stage-loop')),
          reason: 'shelf',
        );
        for (final k in const ['stage-pin-metronome', 'stage-loop']) {
          final n = t.getSemantics(find.byKey(Key(k)));
          expect(n.getSemanticsData().label, isNotEmpty, reason: k);
          expect(
            n.getSemanticsData().flagsCollection.isToggled != Tristate.none,
            isTrue,
            reason: k,
          );
        }
        // The subtitle "1–2": under Arabic it is isolated so it reads 1, 2.
        final loopLabel = t
            .getSemantics(find.byKey(const Key('stage-loop')))
            .getSemanticsData()
            .label;
        if (tag == 'ar') {
          expect(loopLabel, contains('${_lri}1–2$_pdi'), reason: loopLabel);
        } else {
          expect(loopLabel, contains('1–2'));
          expect(loopLabel, isNot(contains(_lri)));
        }
        await expectLater(t, meetsGuideline(androidTapTargetGuideline));
        await dispose05f(t, rig);
        handle.dispose();
      });
    });

    group('ghost panel ($tag)', () {
      testWidgets('switch name and 48 dp', (t) async {
        final handle = t.ensureSemantics();
        await t.pumpWidget(
          _host(
            tag,
            Scaffold(
              body: PracticeGhostPanel(
                ghostOn: true,
                ghost: const GhostState(stage: GhostStage.recall),
                onToggle: (_) {},
                onGhost: (_) {},
              ),
            ),
          ),
        );
        await waitForLocalizedFixture(
          t,
          languageTag: tag,
          anchor: find.byKey(const Key('ghost-toggle')),
          reason: 'ghost',
        );
        final n = t.getSemantics(find.byKey(const Key('ghost-toggle')));
        expect(_words(n), isNotEmpty);
        expect(
          n.getSemanticsData().flagsCollection.isToggled != Tristate.none,
          isTrue,
        );
        await expectLater(t, meetsGuideline(androidTapTargetGuideline));
        handle.dispose();
      });
    });

    group('practice settings panel ($tag)', () {
      testWidgets('every switch and the slider have a name; 48 dp', (t) async {
        final handle = t.ensureSemantics();
        final rig = Rig05f();
        final tempo = PracticeTempo(openBpm: 60, targetBpm: 80);
        final c = rig.factory(
          PracticeScore.parse('E2 F2 G2 A2 | B2 C3 D3 E3'),
          tempo,
          const PassCriteria(minAccuracy: .8),
        );
        t.view.physicalSize = const Size(900, 3000);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        c.loopBars = (first: 0, last: 1);
        await t.pumpWidget(
          _host(
            tag,
            Scaffold(
              body: SingleChildScrollView(
                child: PracticeSettingsPanel(
                  c: c,
                  score: c.score,
                  tempoSign: (text) => text,
                  ladder: TempoLadder(available: true, enabled: true),
                  freeTempo: false,
                  stageMode: false,
                  onLadderEnabled: (_) {},
                ),
              ),
            ),
          ),
        );
        await waitForLocalizedFixture(
          t,
          languageTag: tag,
          anchor: find.byKey(const Key('practice-tempo-slider')),
          reason: 'settings panel',
        );
        for (final k in const [
          'practice-tempo-ladder',
          'practice-wait-mode',
          'practice-metronome-sound',
          'practice-loop',
        ]) {
          final n = t.getSemantics(find.byKey(Key(k)));
          expect(n.getSemanticsData().label, isNotEmpty, reason: k);
          expect(
            n.getSemanticsData().flagsCollection.isToggled != Tristate.none,
            isTrue,
            reason: k,
          );
        }
        final slider = t.getSemantics(
          find.byKey(const Key('practice-tempo-slider')),
        );
        expect(slider.getSemanticsData().label, isNotEmpty);
        expect(slider.getSemanticsData().value, matches(RegExp(r'^[0-9]+$')));
        await expectLater(t, meetsGuideline(androidTapTargetGuideline));
        await dispose05f(t, rig);
        handle.dispose();
      });
    });
  }
}

/// The text the Arabic catalog renders for [n] in `s` (Arabic-Indic digits
/// are possible); returns the first run between FSI and PDI.
String _digits(String s, int n) {
  final m = RegExp('$_fsi([^$_pdi]*)$_pdi').allMatches(s).toList();
  return m[n].group(1)!;
}
