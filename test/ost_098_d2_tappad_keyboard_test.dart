// OST-098 D2 — the first-three-minutes tap pad answers an external keyboard.
// Decision (Orchestration 2026-12-03 19:16, PLAN 8b): the FIRST key-down of
// Space or Enter is a tap, taken on the same clock as a touch; key repeats and
// key-ups are not taps; the scoring thresholds and the touch path are
// unchanged; the pad claims no keyboard-specific sensitivity.
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_locale.dart';
import 'package:ostinato/app/app_theme.dart';
import 'package:ostinato/app/audio/practice_audio_lease.dart';
import 'package:ostinato/app/first_minutes/first_minutes_copy.dart';
import 'package:ostinato/app/first_minutes/first_three_minutes_screen.dart';
import 'package:ostinato/app/practice/loop/reference_listen.dart';
import 'package:ostinato/app/ui_copy.dart';

import 'support/fake_practice_audio_port.dart';
import 'support/localized_widget_ready.dart';

final class _Port implements ReferencePlaybackPort {
  _Port(this.lease);
  final PracticeAudioLease lease;
  final staged = <int>[];

  @override
  Future<String?> stage(Float32List samples, int sampleRate) async {
    staged.add(samples.length);
    return 'ref-${staged.length}';
  }

  @override
  Future<PracticeAudioTicket?> open(String assetId) async =>
      (await lease.acquire(
        PracticeAudioSide.output,
        context: lease.captureContext(),
        assetId: assetId,
      )).ticket;

  @override
  Future<void> release(PracticeAudioTicket ticket) => lease.release(ticket);
}

const Key _pad = Key('fm-tap-pad');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(prepareRootTranslations);

  late _Port port;
  var clockUs = 0;
  var library = 0;

  setUp(() {
    final b = TestWidgetsFlutterBinding.ensureInitialized();
    b.platformDispatcher.views.first.physicalSize = const Size(375, 812);
    b.platformDispatcher.views.first.devicePixelRatio = 1.0;
    addTearDown(b.platformDispatcher.views.first.resetPhysicalSize);
    addTearDown(b.platformDispatcher.views.first.resetDevicePixelRatio);
    port = _Port(PracticeAudioLease(port: FakePracticeAudioPort()));
    clockUs = 0;
    library = 0;
  });

  Widget host() => MaterialApp(
    locale: const Locale('en'),
    supportedLocales: appSupportedLocales,
    localizationsDelegates: appLocalizationsDelegates,
    theme: OstinatoThemes.forBrightness(Brightness.light),
    home: FirstThreeMinutesScreen(
      onOpenLibrary: () => library++,
      portBuilder: (_) => port,
      nowUs: () => clockUs,
    ),
  );

  String en(UiCopy c) => c.$1;

  /// "Tap the rhythm" → the round is running and the pad is on screen.
  Future<void> startRound(WidgetTester t) async {
    await t.pumpWidget(host());
    await waitForLocalizedFixture(
      t,
      languageTag: 'en',
      anchor: find.byKey(const Key('fm-choice-title')),
      reason: 'first minutes',
    );
    await t.tap(find.byKey(const Key('fm-choice-tap')));
    await t.pump();
    clockUs = 0;
    await t.tap(find.byKey(const Key('fm-start-beat')));
    await t.pump();
    await t.pump();
    expect(find.byKey(_pad), findsOneWidget);
  }

  bool padHasFocus(WidgetTester t) =>
      Focus.maybeOf(t.element(find.byKey(_pad)))?.hasFocus ?? false;

  /// Tab until the pad has focus (it is reachable by keyboard at all).
  Future<void> focusPad(WidgetTester t) async {
    for (var i = 0; i < 6 && !padHasFocus(t); i++) {
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.pump();
    }
    expect(padHasFocus(t), isTrue, reason: 'Tab never reached the tap pad');
  }

  String countText(int taps) => en(
    FirstMinutesCopy.tapCount,
  ).replaceAll('{v0}', '$taps').replaceAll('{v1}', '4');

  String shownCount(WidgetTester t) =>
      t.widget<Text>(find.byKey(const Key('fm-tap-count'))).data!;

  /// One keyboard tap = key down + key up of [key] at clock [atUs].
  Future<void> keyTap(WidgetTester t, LogicalKeyboardKey key, int atUs) async {
    clockUs = atUs;
    await t.sendKeyDownEvent(key);
    await t.pump();
    await t.sendKeyUpEvent(key);
    await t.pump();
  }

  testWidgets('Tab focuses the tap pad, and the next Tab leaves it', (t) async {
    await startRound(t);
    await focusPad(t);
    await t.sendKeyEvent(LogicalKeyboardKey.tab);
    await t.pump();
    expect(padHasFocus(t), isFalse, reason: 'focus trap on the tap pad');
    // Shift+Tab goes back to it, then away again.
    await t.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await t.sendKeyEvent(LogicalKeyboardKey.tab);
    await t.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await t.pump();
    expect(padHasFocus(t), isTrue);
    await t.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await t.sendKeyEvent(LogicalKeyboardKey.tab);
    await t.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await t.pump();
    expect(padHasFocus(t), isFalse);
  });

  testWidgets('held Space is exactly one tap; key up alone is none', (t) async {
    await startRound(t);
    await focusPad(t);
    expect(shownCount(t), countText(0));

    // A key up on its own (the press began elsewhere) is not a tap.
    await t.sendKeyUpEvent(LogicalKeyboardKey.space);
    await t.pump();
    expect(shownCount(t), countText(0));

    // Key down, then the operating system's repeats, then key up: ONE tap.
    clockUs = 4 * 750000;
    expect(
      await t.sendKeyDownEvent(LogicalKeyboardKey.space),
      isTrue,
      reason: 'the pad must claim Space so nothing else acts on it',
    );
    await t.pump();
    expect(shownCount(t), countText(1));
    for (var i = 0; i < 5; i++) {
      clockUs += 30000;
      await t.sendKeyRepeatEvent(LogicalKeyboardKey.space);
      await t.pump();
    }
    await t.sendKeyUpEvent(LogicalKeyboardKey.space);
    await t.pump();
    expect(shownCount(t), countText(1), reason: 'repeats/up were counted');

    // A repeat that arrives without any key down is not a tap either.
    await t.sendKeyRepeatEvent(LogicalKeyboardKey.enter);
    await t.pump();
    expect(shownCount(t), countText(1));
    expect(t.takeException(), isNull);
  });

  testWidgets('Enter key down is one tap on the same clock as a touch', (
    t,
  ) async {
    await startRound(t);
    await focusPad(t);
    await keyTap(t, LogicalKeyboardKey.enter, 4 * 750000 + 10000);
    expect(shownCount(t), countText(1));
    // A touch at the same clock value lands the same way: same ring offset.
    final keyRing = t.getCenter(find.byKey(const Key('fm-tap-mark-0')));
    clockUs = 5 * 750000 + 10000;
    await t.tap(find.byKey(_pad));
    await t.pump();
    expect(shownCount(t), countText(2));
    final touchRing = t.getCenter(find.byKey(const Key('fm-tap-mark-1')));
    expect(
      (keyRing.dx - t.getCenter(find.byKey(const Key('fm-beat-dot-0'))).dx),
      closeTo(
        touchRing.dx - t.getCenter(find.byKey(const Key('fm-beat-dot-1'))).dx,
        0.01,
      ),
      reason: 'same clock → same deviation from the beat',
    );
  });

  testWidgets('keyboard and touch taps are scored by the same thresholds', (
    t,
  ) async {
    Future<String> summaryAfter(
      List<int> offsetsMs, {
      required bool keyboard,
    }) async {
      await startRound(t);
      if (keyboard) await focusPad(t);
      for (var i = 0; i < offsetsMs.length; i++) {
        final at = (4 + i) * 750000 + offsetsMs[i] * 1000;
        if (keyboard) {
          await keyTap(t, LogicalKeyboardKey.space, at);
        } else {
          clockUs = at;
          await t.tap(find.byKey(_pad));
          await t.pump();
        }
      }
      await t.pump(const Duration(seconds: 9));
      expect(find.byKey(const Key('fm-variation-title')), findsOneWidget);
      return t.widget<Text>(find.byKey(const Key('fm-variation-try1'))).data!;
    }

    for (final offsets in [
      [10, -12, 8, 0], // steady
      [-40, 40, -40, 40], // looser
    ]) {
      final byTouch = await summaryAfter(offsets, keyboard: false);
      await t.pumpWidget(const SizedBox());
      final byKey = await summaryAfter(offsets, keyboard: true);
      await t.pumpWidget(const SizedBox());
      expect(byKey, byTouch, reason: 'offsets $offsets');
    }
    expect(t.takeException(), isNull);
  });

  testWidgets(
    'Space/Enter on the pad neither scroll nor press another button',
    (t) async {
      // A short window so the page scrolls: any scroll by the key would show.
      final b = TestWidgetsFlutterBinding.ensureInitialized();
      b.platformDispatcher.views.first.physicalSize = const Size(375, 380);
      await startRound(t);
      await focusPad(t);
      final scroll = t.state<ScrollableState>(find.byType(Scrollable).first);
      final before = scroll.position.pixels;
      for (final key in [LogicalKeyboardKey.space, LogicalKeyboardKey.enter]) {
        await keyTap(t, key, 4 * 750000);
      }
      expect(scroll.position.pixels, before, reason: 'the page scrolled');
      expect(library, 0);
      expect(find.byKey(const Key('fm-rhythm-title')), findsOneWidget);
      expect(find.byKey(_pad), findsOneWidget, reason: 'the stage changed');
    },
  );

  testWidgets('only Space and Enter are claimed: other keys pass through', (
    t,
  ) async {
    await startRound(t);
    await focusPad(t);
    expect(await t.sendKeyDownEvent(LogicalKeyboardKey.keyA), isFalse);
    await t.sendKeyUpEvent(LogicalKeyboardKey.keyA);
    expect(shownCount(t), countText(0), reason: 'a stray key was a tap');
  });

  testWidgets('the pad keeps its label and copy: no keyboard claim', (t) async {
    await startRound(t);
    expect(find.text(en(FirstMinutesCopy.tapPad)), findsOneWidget);
    expect(
      find.bySemanticsLabel(en(FirstMinutesCopy.tapPadLabel)),
      findsOneWidget,
    );
    for (final copy in FirstMinutesCopy.all) {
      for (final text in [copy.$1, copy.$2]) {
        expect(
          text.toLowerCase(),
          isNot(anyOf(contains('keyboard'), contains('klavye'))),
          reason: 'the copy must not mention a keyboard path',
        );
      }
    }
  });
}
