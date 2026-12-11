// OST-096 (DEN-AE-01, DEN-AE-02): in Arabic, tempo marks (♩=60) and arrow runs
// (5→7, E4→F4) are left-to-right notation inside a right-to-left sentence.
// Without direction isolation the bidi algorithm mirrors them: `♩=60` shows
// as `60=♩` and `5→7` as `7→5` (the arrow points the wrong way).
//
// The oracle is the real text engine: a TextPainter with an RTL base
// direction, and the on-screen x of every glyph of the notation run. A run
// reads left to right when those x positions strictly increase.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_locale.dart';
import 'package:ostinato/app/app_message_ids.dart';
import 'package:ostinato/app/app_translation_catalog.dart';
import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/practice/loop/practice_loop_screen.dart';
import 'package:ostinato/app/practice/loop/practice_marks.dart';
import 'package:ostinato/app/practice/loop/practice_outcome.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/practice/loop/practice_result_screen.dart';
import 'package:ostinato/app/practice/loop/practice_score.dart';
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';
import 'package:ostinato/app/practice/loop/v1_practice_list_screen.dart';
import 'package:ostinato/app/practice/setup/setup_profile_store.dart';

import 'support/localized_widget_ready.dart';
import 'support/ux_05f_rig.dart';
import 'support/l10n_union.dart';

const _lri = '\u2066', _pdi = '\u2069', _fsi = '\u2068';
bool _isControl(int unit) => unit >= 0x2066 && unit <= 0x2069;

/// Left x of each visible character in [s] between [start] and [end]
/// (exclusive), laid out under an RTL base direction.
List<double> _lefts(String s, int start, int end) {
  final tp = TextPainter(
    text: TextSpan(text: s, style: const TextStyle(fontSize: 14)),
    textDirection: TextDirection.rtl,
  )..layout(maxWidth: 4000);
  final xs = <double>[];
  for (var i = start; i < end; i++) {
    if (_isControl(s.codeUnitAt(i)) || s[i].trim().isEmpty) continue;
    final boxes = tp.getBoxesForSelection(
      TextSelection(baseOffset: i, extentOffset: i + 1),
    );
    if (boxes.isEmpty) continue;
    xs.add(boxes.first.left);
  }
  tp.dispose();
  return xs;
}

bool _readsLeftToRight(String s, int start, int end) {
  final xs = _lefts(s, start, end);
  for (var i = 1; i < xs.length; i++) {
    if (xs[i] <= xs[i - 1]) return false;
  }
  return true;
}

// Independent oracle patterns (they do not share code with lib/).
const _tok =
    '(?:♩\\.?\\s*=\\s*)?$_fsi?[A-Za-z0-9#♭♯]+(?:/[A-Za-z0-9#♭♯]+)*$_pdi?';
final _tempoRun = RegExp('♩\\.?\\s*=\\s*$_fsi?[0-9]+$_pdi?');
final _arrowRun = RegExp('$_tok(?:\\s?[→↔]\\s?$_tok)+');
final _arabicLetter = RegExp(r'[؀-ۿ]');

List<String> _outputs(AppTranslations ar, String id, (String, String) pair) {
  final values = <String, Object?>{
    for (final k in (appMessagePlaceholders[id] ?? const {}).keys) k: 60,
  };
  final message = ar.messages[id];
  if (message is String) {
    return [ar.text(pair.$1, pair.$2, values: values)];
  }
  return {
    for (final n in const [0, 1, 2, 3, 11, 100])
      ar.text(pair.$1, pair.$2, values: values, pluralCount: n),
  }.toList();
}

AppTranslations _load(String tag) {
  final json = l10nJson(tag);
  return AppTranslations.fromJson(localeForLanguageTag(tag), json);
}

Widget _arHost(Widget home) => MaterialApp(
  locale: const Locale('ar'),
  supportedLocales: appSupportedLocales,
  localizationsDelegates: appLocalizationsDelegates,
  home: home,
);

V1Lesson _lesson() => V1Lesson.fromJson(
  jsonDecode(File('content/v1/gtr/gtr-s1-m02-02.json').readAsStringSync()),
);

final _score = PracticeScore.parse('E2 F2 G2 F2 | E2 F2 G2 F2');

void main() {
  group('catalog: Arabic strings', () {
    late AppTranslations ar;
    late Map<String, (String, String)> pairOf;
    setUpAll(() {
      ar = _load('ar');
      pairOf = {for (final e in appMessageIds.entries) e.value: e.key};
    });

    test('Target tempo ♩={v0} reads ♩ = 6 0 left to right', () {
      final s = ar.text(
        'Target tempo ♩={v0} (module transition)',
        'Hedef tempo ♩={v0} (modül geçişi)',
        values: {'v0': 60},
      );
      final i = s.indexOf('♩');
      expect(i, greaterThanOrEqualTo(0));
      expect(_readsLeftToRight(s, i, s.indexOf('60') + 2), isTrue, reason: s);
    });

    test('every ♩=number in the Arabic catalog reads left to right', () {
      var runs = 0;
      final bad = <String>[];
      for (final e in ar.messages.entries) {
        final pair = pairOf[e.key];
        if (pair == null) continue;
        final raw = e.value is String
            ? e.value as String
            : (e.value as Map<String, String>).values.join('\n');
        if (!raw.contains('♩')) continue;
        for (final s in _outputs(ar, e.key, pair)) {
          for (final m in _tempoRun.allMatches(s)) {
            runs++;
            if (!_readsLeftToRight(s, m.start, m.end)) bad.add(m.group(0)!);
          }
        }
      }
      // ignore: avoid_print
      print('TEMPO runs=$runs mirrored=${bad.length}');
      expect(runs, greaterThan(1500));
      expect(bad, isEmpty, reason: '${bad.length} mirrored ♩= runs');
    });

    test('LTR→LTR arrow runs read left to right; Arabic-adjacent arrows '
        'stay as they are', () {
      var runs = 0, untouched = 0;
      final bad = <String>[];
      final left = <String>[];
      for (final e in ar.messages.entries) {
        final pair = pairOf[e.key];
        if (pair == null) continue;
        final raw = e.value is String
            ? e.value as String
            : (e.value as Map<String, String>).values.join('\n');
        if (!raw.contains('→') && !raw.contains('↔')) continue;
        for (final s in _outputs(ar, e.key, pair)) {
          final covered = <int>{};
          for (final m in _arrowRun.allMatches(s)) {
            runs++;
            for (var i = m.start; i < m.end; i++) {
              covered.add(i);
            }
            if (!_readsLeftToRight(s, m.start, m.end)) bad.add(m.group(0)!);
          }
          for (var i = 0; i < s.length; i++) {
            if ((s[i] == '→' || s[i] == '↔') && !covered.contains(i)) {
              untouched++;
              var b = i - 1;
              while (b > 0 &&
                  (s[b].trim().isEmpty || _isControl(s.codeUnitAt(b)))) {
                b--;
              }
              var a = i + 1;
              while (a < s.length - 1 &&
                  (s[a].trim().isEmpty || _isControl(s.codeUnitAt(a)))) {
                a++;
              }
              final before = b >= 0 ? s[b] : '';
              final after = a < s.length ? s[a] : '';
              left.add(
                s.substring(
                  i < 8 ? 0 : i - 8,
                  i + 8 > s.length ? s.length : i + 8,
                ),
              );
              expect(
                _arabicLetter.hasMatch(before) || _arabicLetter.hasMatch(after),
                isTrue,
                reason: 'uncovered arrow without Arabic letter: $s',
              );
            }
          }
        }
      }
      // ignore: avoid_print
      print(
        'ARROW runs=$runs mirrored=${bad.length} arabic-adjacent=$untouched',
      );
      // ignore: avoid_print
      print('ARROW-ADJ ${left.join(' | ')}');
      expect(runs, greaterThan(80));
      expect(bad, isEmpty, reason: '${bad.length} mirrored arrow runs');
      expect(untouched, 7, reason: 'whitelist: arrows touching Arabic letters');
    });

    test('catalog counts (for the report)', () {
      var tempoStrings = 0, tempoIsolated = 0, arrowStrings = 0;
      var arrowsInside = 0, arrowsOutside = 0;
      final plain = <String>[];
      for (final e in ar.messages.entries) {
        final pair = pairOf[e.key];
        if (pair == null) continue;
        for (final s in _outputs(ar, e.key, pair).take(1)) {
          if (s.contains('♩')) {
            tempoStrings++;
            if (s.contains('$_lri♩')) {
              tempoIsolated++;
            } else {
              plain.add(s);
            }
          }
          if (s.contains('→') || s.contains('↔')) {
            arrowStrings++;
            var depth = 0;
            for (var i = 0; i < s.length; i++) {
              if (s[i] == _lri || s[i] == _fsi) depth++;
              if (s[i] == _pdi && depth > 0) depth--;
              if (s[i] == '→' || s[i] == '↔') {
                if (depth > 0) {
                  arrowsInside++;
                } else {
                  arrowsOutside++;
                  // ignore: avoid_print
                  print(
                    'ARROW-OUT ${s.substring(i < 12 ? 0 : i - 12, i + 12 > s.length ? s.length : i + 12)}',
                  );
                }
              }
            }
          }
        }
      }
      // ignore: avoid_print
      print(
        'COUNTS ♩-strings=$tempoStrings isolated=$tempoIsolated '
        'notIsolated=${plain.length}',
      );
      // ignore: avoid_print
      print(
        'COUNTS arrow-strings=$arrowStrings arrows-isolated=$arrowsInside '
        'arrows-left-alone=$arrowsOutside',
      );
      for (final s in plain) {
        // ignore: avoid_print
        print('NOT-ISOLATED $s');
      }
      expect(tempoIsolated, greaterThan(1600));
    });

    test('the other 13 languages: text() equals the catalog value byte for '
        'byte', () {
      for (final tag in supportedLanguageTags) {
        if (tag == 'ar') continue;
        final t = _load(tag);
        var checked = 0;
        for (final e in t.messages.entries) {
          final pair = pairOf[e.key];
          final v = e.value;
          if (pair == null ||
              v is! String ||
              (appMessagePlaceholders[e.key] ?? const {}).isNotEmpty) {
            continue;
          }
          checked++;
          expect(t.text(pair.$1, pair.$2), v, reason: '$tag ${e.key}');
        }
        expect(checked, greaterThan(1000), reason: tag);
      }
    });
  });

  group('screens (ar): the tempo mark reads ♩ = 6 0', () {
    setUpAll(prepareRootTranslations);
    testWidgets('practice screen: practice-tempo-label', (t) async {
      final rig = Rig05f();
      await boot05f(
        t,
        _arHost(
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
        languageTag: 'ar',
        anchor: find.byKey(const Key('practice-tempo-label')),
        reason: 'practice screen',
      );
      final s = t.widget<Text>(find.byKey(const Key('practice-tempo-label')));
      final text = s.data!;
      expect(text, contains('♩='));
      expect(
        _readsLeftToRight(text, 0, text.length),
        isTrue,
        reason: 'shown: $text',
      );
      await dispose05f(t, rig);
    });

    testWidgets('result screen: tempo line', (t) async {
      t.view.physicalSize = const Size(390, 1400);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        _arHost(
          PracticeResultScreen(
            lesson: _lesson(),
            score: _score,
            summary: PracticeRunSummary.of(
              score: _score,
              outcomes: [
                for (var i = 0; i < 8; i++)
                  NoteOutcome(
                    eventIndex: i,
                    bar: _score.events[i].bar,
                    pass: 0,
                    mark: PracticeMark.correct,
                    expectedMidi: _score.events[i].midi,
                  ),
              ],
              bpm: 60,
              openBpm: 50,
              targetBpm: 80,
              completed: true,
              loopUsed: false,
              waitUsed: false,
              criteria: const PassCriteria(minAccuracy: .8),
            ),
            stage: true,
          ),
        ),
      );
      await waitForLocalizedFixture(
        t,
        languageTag: 'ar',
        anchor: find.byType(PracticeResultScreen),
        reason: 'result screen',
      );
      final texts = [
        for (final w in t.widgetList<Text>(find.textContaining('♩=')))
          w.data ?? w.textSpan?.toPlainText() ?? '',
      ];
      expect(texts, isNotEmpty);
      for (final s in texts) {
        for (final m in RegExp('♩=[^\\n]*').allMatches(s)) {
          final run = RegExp(
            '♩=\\S*(?: / \\S*)?',
          ).firstMatch(s.substring(m.start))!;
          expect(
            _readsLeftToRight(s, m.start, m.start + run.end),
            isTrue,
            reason: 'shown: $s',
          );
        }
      }
    });

    testWidgets('lesson list: completed badge "COMPLETED · ♩=60"', (t) async {
      t.view.physicalSize = const Size(900, 4000);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final catalog = await V1CourseCatalog.load();
      final first = catalog.lessons.first.id;
      await t.pumpWidget(
        _arHost(
          V1PracticeListScreen(
            catalog: Future.value(catalog),
            progressFactory: (_) => _Progress({
              first: V1PracticeRecord(
                lessonId: first,
                runs: 3,
                passedAt: DateTime.utc(2026),
                passedBpm: 60,
                completedAt: DateTime.utc(2026),
                completedBpm: 60,
              ),
            }),
            checksFactory: (_) => _NoChecks(),
            setupStore: MemorySetupProfileStore(),
            paidFeaturesAvailable: true,
          ),
        ),
      );
      await t.pumpAndSettle();
      await waitForLocalizedFixture(
        t,
        languageTag: 'ar',
        anchor: find.byType(V1PracticeListScreen),
        reason: 'list screen',
      );
      await t.pumpAndSettle();
      final badge = [
        for (final w in t.widgetList<Text>(find.byType(Text)))
          if ((w.data ?? '').contains('♩=')) w.data!,
      ];
      expect(badge, isNotEmpty, reason: 'no ♩= badge on the list');
      for (final s in badge) {
        final i = s.indexOf('♩');
        final m = RegExp('♩=$_fsi?[0-9]+$_pdi?').firstMatch(s.substring(i))!;
        expect(_readsLeftToRight(s, i, i + m.end), isTrue, reason: 'shown: $s');
      }
    });
  });
}

final class _Progress implements V1PracticeProgress {
  _Progress(this.records);
  final Map<String, V1PracticeRecord> records;
  @override
  Future<Map<String, V1PracticeRecord>> load() async => records;
  @override
  Future<V1PracticeRecord> recordRun(
    String lessonId,
    PracticeRunSummary summary, {
    DateTime? at,
  }) => throw UnimplementedError();
}

final class _NoChecks implements V1LessonChecks {
  @override
  Future<Map<String, V1LessonCheck>> load() async => const {};
  @override
  Future<V1LessonCheck> record(
    String lessonId,
    V1CheckEvidence evidence, {
    DateTime? at,
  }) async => V1LessonCheck(
    lessonId: lessonId,
    evidence: evidence,
    at: at ?? DateTime.utc(2026, 11, 3),
  );
}
