// OST-173: accessibility tests for the practice pause card (OST-159).
//
// The card (`_pausedCard` in practice_loop_screen.dart) replaces the stop
// button when a run goes to the background; it holds a note and two buttons
// ("Continue", "Start over"). The audit (PR #161, A11Y review) recommended
// five checks the existing `ost_159_arka_plan_ekran_test.dart` does not make:
//
//   1. both buttons are at least 48 x 48 (measured with `getSize`, on the
//      PRODUCTION theme `OstinatoThemes`, not the test theme whose buttons
//      are 64 x 40);
//   2. the note is a live region (announced when the card opens);
//   3. when the card opens, input focus is on / inside the card (the card
//      takes the place of the stop button, so focus could be lost). A widget
//      test sees keyboard / accessibility focus only; that the screen reader
//      cursor follows is checked on a device (🧪 D-SES3);
//   4. at 360 x 640 with 2.0 and 3.0 text scale the card stays inside the
//      screen horizontally (no clipped right edge);
//   5. Arabic (RTL): the card mirrors (icon on the start = right side) and
//      stays inside the screen.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_theme.dart';
import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/practice/loop/practice_loop_screen.dart';
import 'package:ostinato/app/practice/loop/practice_session_controller.dart';

import 'support/ux_05f_rig.dart';

V1Lesson _lesson() => V1Lesson.fromJson(
  jsonDecode(File('content/v1/gtr/gtr-s1-m02-02.json').readAsStringSync()),
);

/// The practice screen on the PRODUCTION theme (button minimum sizes, focus
/// styles) with a text scale and a locale (`ar` flips to RTL).
Widget _screen(Rig05f rig, {String locale = 'en', double scale = 1}) =>
    MaterialApp(
      theme: OstinatoThemes.light,
      locale: Locale(locale),
      supportedLocales: const [Locale('en'), Locale('tr'), Locale('ar')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      home: PracticeLoopScreen(
        lesson: _lesson(),
        progress: Mem05f(),
        seed: 1,
        controllerFactory: rig.factory,
      ),
    );

Future<void> _toBackground(WidgetTester t) async {
  t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
  t.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
  t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
  for (var i = 0; i < 6; i++) {
    await t.pump(const Duration(milliseconds: 20));
  }
}

/// Boots the screen, starts a run, goes to the background and returns once the
/// pause card is up.
Future<void> _openCard(
  WidgetTester t,
  Rig05f rig, {
  String locale = 'en',
  double scale = 1,
  Size size = const Size(360, 640),
}) async {
  await boot05f(
    t,
    _screen(rig, locale: locale, scale: scale),
    size: size,
  );
  await t.ensureVisible(find.byKey(const Key('practice-start')));
  await t.pump();
  await play05f(t);
  await listen05f(t, rig);
  expect(rig.controller!.phase, PracticePhase.running);
  await _toBackground(t);
  expect(rig.controller!.phase, PracticePhase.paused);
}

final _note = find.byKey(const Key('practice-paused-note'));
final _resume = find.byKey(const Key('practice-resume'));
final _restart = find.byKey(const Key('practice-restart'));

Future<void> _scrollCardIntoView(WidgetTester t) async {
  for (final f in [_note, _resume, _restart]) {
    await t.ensureVisible(f);
    await t.pump();
  }
}

void main() {
  testWidgets('1. both buttons are at least 48 x 48 (production theme)', (
    t,
  ) async {
    final rig = Rig05f();
    await _openCard(t, rig);
    await _scrollCardIntoView(t);
    for (final entry in {'Continue': _resume, 'Start over': _restart}.entries) {
      final size = t.getSize(entry.value);
      expect(size.height, greaterThanOrEqualTo(48), reason: '${entry.key} h');
      expect(size.width, greaterThanOrEqualTo(48), reason: '${entry.key} w');
    }
  });

  testWidgets('2. the note is a live region', (t) async {
    final handle = t.ensureSemantics();
    final rig = Rig05f();
    await _openCard(t, rig);
    await _scrollCardIntoView(t);
    final node = t.getSemantics(_note);
    final isLive = node.flagsCollection.isLiveRegion;
    final label = node.label;
    // Dispose BEFORE the end-of-test check (a tear-down runs too late).
    handle.dispose();
    expect(isLive, isTrue);
    expect(label, isNotEmpty, reason: 'the live region must say something');
  });

  testWidgets('3. focus is on or inside the card when it opens', (t) async {
    final rig = Rig05f();
    await _openCard(t, rig);
    await _scrollCardIntoView(t);
    final focus = FocusManager.instance.primaryFocus;
    expect(
      focus?.context,
      isNotNull,
      reason: 'nothing is focused: the stop button it replaced is gone',
    );
    final card = find
        .ancestor(of: _resume, matching: find.byType(Column))
        .evaluate()
        .first;
    var inside = identical(focus!.context, card);
    focus.context!.visitAncestorElements((e) {
      if (identical(e, card)) inside = true;
      return !inside;
    });
    expect(
      inside,
      isTrue,
      reason: 'focus should move to the note or the first button of the card',
    );
  });

  for (final scale in const [2.0, 3.0]) {
    testWidgets(
      '4. 360 x 640 at ${scale}x text: card stays inside the screen',
      (t) async {
        final rig = Rig05f();
        await _openCard(t, rig, scale: scale);
        await _scrollCardIntoView(t);
        for (final f in [_note, _resume, _restart]) {
          final r = t.getRect(f);
          expect(r.left, greaterThanOrEqualTo(0), reason: '$f left');
          expect(
            r.right,
            lessThanOrEqualTo(360),
            reason: '$f right ($scale x)',
          );
        }
        expect(t.takeException(), isNull, reason: 'no overflow at ${scale}x');
      },
    );
  }

  testWidgets('5. Arabic (RTL): the card mirrors and stays inside', (t) async {
    final rig = Rig05f();
    await _openCard(t, rig, locale: 'ar');
    await _scrollCardIntoView(t);
    expect(
      Directionality.of(t.element(_resume)),
      TextDirection.rtl,
      reason: 'precondition: the ar locale lays out right to left',
    );
    for (final entry in {
      _resume: Icons.play_arrow,
      _restart: Icons.restart_alt,
    }.entries) {
      final icon = t.getCenter(
        find.descendant(of: entry.key, matching: find.byIcon(entry.value)),
      );
      final label = t.getCenter(
        find.descendant(of: entry.key, matching: find.byType(Text)),
      );
      expect(
        icon.dx,
        greaterThan(label.dx),
        reason: 'the icon sits on the start (right) side in RTL',
      );
      final r = t.getRect(entry.key);
      expect(r.left, greaterThanOrEqualTo(0));
      expect(r.right, lessThanOrEqualTo(360));
    }
    expect(t.takeException(), isNull);
  });
}
