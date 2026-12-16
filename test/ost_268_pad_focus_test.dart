// OST-268 — after "Start" the tap pad takes focus when the round was started
// from the keyboard / focus navigation (FocusManager highlight mode
// "traditional") or with assistive navigation on (accessibleNavigation). A
// touch start leaves focus exactly where it was. The request is made once, at
// the pad's first showing, and always before the first tap window opens.
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_locale.dart';
import 'package:ostinato/app/app_theme.dart';
import 'package:ostinato/app/audio/practice_audio_lease.dart';
import 'package:ostinato/app/first_minutes/first_minutes_controller.dart';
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

/// Counts focus requests and notes the clock when focus first arrived.
final class _PadNode extends FocusNode {
  _PadNode(this._clock) : super(debugLabel: 'test pad');
  final int Function() _clock;
  int requests = 0;
  int? gainedAtUs;

  @override
  void requestFocus([FocusNode? node]) {
    requests++;
    super.requestFocus(node);
  }

  @override
  void notifyListeners() {
    if (hasFocus) gainedAtUs ??= _clock();
    super.notifyListeners();
  }
}

const Key _pad = Key('fm-tap-pad');
const Key _start = Key('fm-start-beat');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(prepareRootTranslations);

  late _Port port;
  late _PadNode node;
  var clockUs = 0;

  setUp(() {
    final b = TestWidgetsFlutterBinding.ensureInitialized();
    b.platformDispatcher.views.first.physicalSize = const Size(375, 812);
    b.platformDispatcher.views.first.devicePixelRatio = 1.0;
    addTearDown(b.platformDispatcher.views.first.resetPhysicalSize);
    addTearDown(b.platformDispatcher.views.first.resetDevicePixelRatio);
    port = _Port(PracticeAudioLease(port: FakePracticeAudioPort()));
    clockUs = 0;
    node = _PadNode(() => clockUs);
  });

  Widget host({bool assistive = false}) => MaterialApp(
    locale: const Locale('en'),
    supportedLocales: appSupportedLocales,
    localizationsDelegates: appLocalizationsDelegates,
    theme: OstinatoThemes.forBrightness(Brightness.light),
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(accessibleNavigation: assistive),
      child: child!,
    ),
    home: FirstThreeMinutesScreen(
      onOpenLibrary: () {},
      portBuilder: (_) => port,
      nowUs: () => clockUs,
      padFocusNode: node,
    ),
  );

  String en(UiCopy c) => c.$1;

  /// The rhythm stage with "Start" on screen (round not started).
  Future<void> openRhythm(WidgetTester t, {bool assistive = false}) async {
    await t.pumpWidget(host(assistive: assistive));
    await waitForLocalizedFixture(
      t,
      languageTag: 'en',
      anchor: find.byKey(const Key('fm-choice-title')),
      reason: 'first minutes',
    );
    await t.tap(find.byKey(const Key('fm-choice-tap')));
    await t.pump();
    clockUs = 0;
    expect(find.byKey(_start), findsOneWidget);
  }

  bool startHasFocus() {
    final ctx = FocusManager.instance.primaryFocus?.context;
    if (ctx == null) return false;
    var inside = false;
    ctx.visitAncestorElements((e) {
      if (e.widget.key == _start) inside = true;
      return !inside;
    });
    return inside;
  }

  /// Tab until "Start" has focus: this is the keyboard path.
  Future<void> focusStartByKeyboard(WidgetTester t) async {
    for (var i = 0; i < 6 && !startHasFocus(); i++) {
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.pump();
    }
    expect(startHasFocus(), isTrue, reason: 'Tab never reached Start');
    expect(
      FocusManager.instance.highlightMode,
      FocusHighlightMode.traditional,
      reason: 'the keyboard path must be in traditional mode',
    );
  }

  String shownCount(WidgetTester t) =>
      t.widget<Text>(find.byKey(const Key('fm-tap-count'))).data!;

  String countText(int taps) => en(
    FirstMinutesCopy.tapCount,
  ).replaceAll('{v0}', '$taps').replaceAll('{v1}', '4');

  // The first tap window opens after the listening beats (clip start = 0).
  const firstWindowUs = kListenBeats * 60 * 1000000 ~/ kFirstMinutesBpm;

  testWidgets('keyboard Start: the pad has focus before the first window', (
    t,
  ) async {
    await openRhythm(t);
    await focusStartByKeyboard(t);
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    // The clock stands at a known early value while the pad's first frames
    // run; it is not moved again until focus has been checked.
    const startUs = 1000;
    clockUs = startUs;
    await t.pump();
    await t.pump();
    expect(find.byKey(_pad), findsOneWidget);
    expect(node.hasFocus, isTrue, reason: 'focus did not move to the pad');
    expect(node.requests, 1);
    // Time order: focus was taken in the pad's first frames (the clock still
    // read startUs), far before the first tap window can open.
    expect(node.gainedAtUs, startUs, reason: 'focus came late');
    expect(startUs, lessThan(firstWindowUs));
    expect(shownCount(t), countText(0));
    // And the window still opens afterwards: a key tap there counts.
    clockUs = firstWindowUs + 10000;
    await t.sendKeyDownEvent(LogicalKeyboardKey.space);
    await t.pump();
    await t.sendKeyUpEvent(LogicalKeyboardKey.space);
    await t.pump();
    expect(shownCount(t), countText(1));
  });

  testWidgets('touch Start: focus is not moved to the pad', (t) async {
    await openRhythm(t);
    await t.tap(find.byKey(_start));
    expect(
      FocusManager.instance.highlightMode,
      FocusHighlightMode.touch,
      reason: 'a tap must leave the touch highlight mode on',
    );
    await t.pump();
    await t.pump();
    expect(find.byKey(_pad), findsOneWidget);
    expect(node.hasFocus, isFalse, reason: 'touch start grabbed focus');
    expect(node.requests, 0);
    // A touch tap still counts exactly as before.
    clockUs = firstWindowUs + 10000;
    await t.tap(find.byKey(_pad));
    await t.pump();
    expect(shownCount(t), countText(1));
    expect(node.requests, 0);
  });

  testWidgets('assistive navigation on: the pad takes focus, once', (t) async {
    await openRhythm(t, assistive: true);
    // A touch-style activation (what a screen reader's double tap does).
    await t.tap(find.byKey(_start));
    expect(
      FocusManager.instance.highlightMode,
      FocusHighlightMode.touch,
      reason: 'the activation itself must not be a keyboard event',
    );
    await t.pump();
    await t.pump();
    expect(find.byKey(_pad), findsOneWidget);
    expect(node.hasFocus, isTrue);
    expect(node.requests, 1);
    expect(node.gainedAtUs!, lessThan(firstWindowUs));
  });

  testWidgets('rebuilds never ask for focus again', (t) async {
    await openRhythm(t);
    await focusStartByKeyboard(t);
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await t.pump();
    await t.pump();
    expect(node.requests, 1);
    // Focus moves away on purpose (Tab leaves the pad)...
    await t.sendKeyEvent(LogicalKeyboardKey.tab);
    await t.pump();
    expect(node.hasFocus, isFalse);
    // ...then the screen rebuilds many times (every tap does).
    for (var i = 0; i < 3; i++) {
      clockUs = firstWindowUs + i * 750000;
      await t.tap(find.byKey(_pad));
      await t.pump();
    }
    expect(shownCount(t), countText(3));
    expect(node.requests, 1, reason: 'a rebuild asked for focus again');
    expect(node.hasFocus, isFalse, reason: 'focus was pulled back');
  });
}
