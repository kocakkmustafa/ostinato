// O2-072: with the microphone declined the metronome can still be started, in
// one tap from the "Listening is off" card. The real audio root, lease and
// channel adapter run over a native side that notes every call: this way may
// neither ask for the microphone nor open an input. What the phone's speaker
// really does (audio category, repeat without a gap) is the device's part.
import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motion_account/motion_account.dart';
import 'package:ostinato/app/app_locale.dart';
import 'package:ostinato/app/app_translation_catalog.dart';
import 'package:ostinato/app/audio/audio_input_controller.dart';
import 'package:ostinato/app/audio/mic_permission_gate.dart';
import 'package:ostinato/app/audio/native_audio_arbiter_channel.dart';
import 'package:ostinato/app/audio/practice_audio_lease.dart';
import 'package:ostinato/app/audio/practice_audio_root.dart';
import 'package:ostinato/app/design/ostinato_theme.dart';
import 'package:ostinato/app/practice/loop/metronome.dart';
import 'package:ostinato/app/practice/loop/practice_score.dart';
import 'package:ostinato/app/practice/loop/practice_session_controller.dart';
import 'package:ostinato/app/practice/loop/practice_transport.dart';
import 'package:ostinato/app/practice/loop/reference_listen.dart';
import 'package:ostinato/app/practice/setup/setup_profile_store.dart';
import 'package:ostinato/app/stage/listening_off_store.dart';
import 'package:ostinato/app/stage/stage_home_screen.dart';
import 'package:ostinato/app/stage/stage_metronome.dart';
import 'package:permission_handler/permission_handler.dart';

import 'support/fake_practice_audio_port.dart';
import 'support/localized_widget_ready.dart';
import 'support/slow_disk.dart';
import 'support/ux_05f_rig.dart';

const _arbiter = MethodChannel('com.yulalab.ostinato/practice_audio_v1');
const _capture = MethodChannel('com.yulalab.ostinato/audio_capture');
const _permissions = MethodChannel('flutter.baseflow.com/permissions/methods');
const _button = Key('stage-metronome-toggle');
final _token = 'a' * 32;

/// PracticeAudioArbiter as far as an output touches it.
final class _Native {
  _Native(WidgetTester t) {
    final m = t.binding.defaultBinaryMessenger;
    m.setMockMethodCallHandler(_arbiter, _on);
    m.setMockMethodCallHandler(_capture, (call) async {
      captureCalls.add(call.method);
      return call.method == 'ready' ? true : null;
    });
    m.setMockMethodCallHandler(_permissions, (call) async {
      permissionCalls.add(call.method);
      return null;
    });
    addTearDown(() {
      for (final c in [_arbiter, _capture, _permissions]) {
        m.setMockMethodCallHandler(c, null);
      }
    });
  }

  final captureCalls = <String>[];
  final permissionCalls = <String>[];
  final sides = <Object?>[];
  final staged = <Map<Object?, Object?>>[];
  int stops = 0;
  bool refuse = false;

  /// How long opening and closing take.
  Duration slow = Duration.zero;
  int _context = 0, _revision = 0, _leases = 0;
  Map<String, Object?>? _lease;
  bool get playing => _playing;
  bool _playing = false;

  /// A phone call, unplugged headphones: native closes and tells nobody.
  void closeByItself() {
    _lease = null;
    _playing = false;
    ++_revision;
  }

  Map<String, Object?> _state() => {
    'schemaVersion': 1,
    'ownerToken': _token,
    'engineGeneration': 1,
    'contextGeneration': _context,
    'stateRevision': _revision,
    'activeSide': _lease == null ? null : 'output',
    'activeLeaseGeneration': _lease?['leaseGeneration'],
    'inputPhase': 'clear',
    'outputPhase': _lease == null
        ? 'clear'
        : _playing
        ? 'playing'
        : 'reserved',
    'inputReleased': true,
    'outputReleased': _lease == null,
    'sessionReleased': _lease == null,
    'nativeOperationInFlight': false,
    'requiresExplicitRetry': false,
    'allClear': _lease == null,
  };

  Future<Object?> _on(MethodCall call) async {
    final args = call.arguments as Map<Object?, Object?>;
    switch (call.method) {
      case 'bind':
        return {
          'schemaVersion': 1,
          'ownerToken': _token,
          'engineGeneration': 1,
          'contextGeneration': _context,
          'stateRevision': _revision,
        };
      case 'readAllAudioState':
        return _state();
      case 'fenceContext':
        closeByItself();
        ++_context;
        return {
          'status': 'closed',
          'contextGeneration': _context,
          'stateRevision': _revision,
          'snapshot': _state(),
        };
      case 'stageReference':
        // Both platforms refuse a new clip while one is opening or closing.
        if (_lease != null) throw PlatformException(code: 'audio_busy');
        staged.add(args);
        return {'assetId': 'ref-${staged.length}'};
      case 'reserve':
        sides.add(args['side']);
        _lease = {'leaseId': args['leaseId'], 'leaseGeneration': ++_leases};
        return {..._lease!, 'status': 'reserved', 'stateRevision': ++_revision};
      case 'startOutput':
        if (slow > Duration.zero) await Future<void>.delayed(slow);
        if (refuse) throw PlatformException(code: 'output_failed');
        _playing = true;
        return {..._lease!, 'status': 'playing', 'stateRevision': ++_revision};
      case 'closeAll':
        if (slow > Duration.zero) await Future<void>.delayed(slow);
        ++stops;
        closeByItself();
        return {'status': 'closed', 'snapshot': _state()};
    }
    throw PlatformException(code: 'unexpected_${call.method}');
  }
}

Future<void> _settle(WidgetTester t, [int rounds = 12]) async {
  for (var i = 0; i < rounds; i++) {
    await t.pump(const Duration(milliseconds: 50));
  }
}

/// The stage with the microphone declined: Play was tapped once and refused.
Future<(_Native, Rig05f)> _declined(
  WidgetTester t, {
  PermissionStatus answer = PermissionStatus.permanentlyDenied,
  String locale = 'en',
  double textScale = 1,
  Size size = const Size(390, 844),
  Future<PermissionStatus> Function()? micStatus,
  bool play = true,
}) async {
  final native = _Native(t);
  final rig = Rig05f(permission: answer);
  final user = ValueNotifier<String?>(null);
  final phase = ValueNotifier(MotionIdentityPhase.signedOut);
  addTearDown(user.dispose);
  addTearDown(phase.dispose);
  t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  await boot05f(
    t,
    OstinatoAudioRoot(
      userId: user,
      phase: phase,
      testCaptureArbiter: NativeAudioArbiterChannel(),
      allowTestAcquisition: true,
      builder: (host) => host.wrap(
        builder: (observer) => MaterialApp(
          navigatorObservers: [observer],
          theme: ostinatoTheme(),
          locale: localeForLanguageTag(locale),
          supportedLocales: appSupportedLocales,
          localizationsDelegates: appLocalizationsDelegates,
          builder: (c, child) => MediaQuery(
            data: MediaQuery.of(
              c,
            ).copyWith(textScaler: TextScaler.linear(textScale)),
            child: Builder(builder: (c) => ostinatoAppBuilder(c, child)),
          ),
          home: StageHomeScreen(
            catalog: catalog05f(),
            progressFactory: (_) => Mem05f(),
            checksFactory: (_) => Checks05f(),
            controllerFactory: rig.factory,
            seed: 1,
            setupStore: MemorySetupProfileStore(),
            micStatus: micStatus ?? () async => answer,
            listeningOffStore: MemoryListeningOffStore(),
            earScreenBuilder: (_) => const Scaffold(body: Text('ear')),
          ),
        ),
      ),
    ),
    size: size,
  );
  await waitForLocalizedFixture(
    t,
    languageTag: locale,
    anchor: find.byType(StageHomeScreen),
    reason: locale,
  );
  await settleStageLoad(t);
  if (play) {
    final start = find.byKey(const Key('practice-start'));
    await t.ensureVisible(start);
    await t.pump();
    await t.tap(start);
    await _settle(t);
    expect(find.byKey(const Key('stage-listening-off')), findsOneWidget);
  }
  return (native, rig);
}

/// Unmounts also after a failed expectation: the isolate has one audio owner.
void _case(String name, Future<void> Function(WidgetTester t) body) =>
    testWidgets(name, (t) async {
      try {
        await body(t);
      } finally {
        await t.pumpWidget(const SizedBox());
        await _settle(t);
      }
    });

Finder _inCard(Finder what) => find.descendant(
  of: find.byKey(const Key('stage-listening-off')),
  matching: what,
);

int _litDot(WidgetTester t) {
  for (var b = 0; b < 12; b++) {
    final dot = _inCard(find.byKey(Key('metronome-dot-$b')));
    if (dot.evaluate().isEmpty) return -1;
    final box = t.widget<AnimatedContainer>(dot).decoration! as BoxDecoration;
    if (box.color != Colors.transparent) return b;
  }
  return -1;
}

/// One tap starts it, one tap stops it; the microphone is left alone.
Future<void> _startAndStop(WidgetTester t, _Native native, Rig05f rig) async {
  final asked = rig.permissionCalls;
  final phase = rig.controller!.phase;
  native.captureCalls.clear();
  native.permissionCalls.clear();
  final button = find.byKey(_button);
  // Large text: the page scrolls and Play sits below; back to the card, never
  // inside its own bounded block.
  t.state<ScrollableState>(find.byType(Scrollable).first).position.jumpTo(0);
  await t.pump();
  final card = t.getTopLeft(find.byKey(const Key('stage-listening-off')));
  expect(card.dy, greaterThanOrEqualTo(0));
  expect(t.getTopLeft(button).dy, greaterThan(card.dy));
  expect(button.hitTestable(), findsOneWidget, reason: 'in reach at once');
  await t.tap(button);
  await _settle(t);
  expect(native.playing, isTrue);
  expect(native.staged.single['loop'], isTrue);
  // It goes on until it is stopped.
  await t.pump(const Duration(minutes: 3));
  await _settle(t);
  expect(native.playing, isTrue);
  expect(button.hitTestable(), findsOneWidget, reason: 'Stop is in reach');
  await t.tap(button);
  await _settle(t);
  expect(native.playing, isFalse);
  expect(native.stops, 1);
  expect(native.sides, ['output']);
  expect(native.captureCalls, isEmpty);
  expect(native.permissionCalls, isEmpty);
  expect(rig.permissionCalls, asked);
  // No run began and nothing was measured.
  expect(rig.controller!.phase, phase);
  expect(phase, PracticePhase.failed);
  expect(rig.controller!.summary, isNull);
  expect(t.takeException(), isNull);
}

void main() {
  setUp(() {
    resetAudioCaptureCoordinatorForTest();
    MicPermissionGate.resetForTest();
    MicPermissionGate.knownGranted = true; // the rig answers instead
  });

  for (final answer in [
    PermissionStatus.denied,
    PermissionStatus.permanentlyDenied,
    PermissionStatus.restricted,
  ]) {
    _case('one tap on the card starts it, one stops it: ${answer.name}', (
      t,
    ) async {
      final (native, rig) = await _declined(t, answer: answer);
      await _startAndStop(t, native, rig);
    });
  }

  for (final (name, locale, scale, size) in [
    ('largest text', 'en', 3.12, const Size(390, 844)),
    ('largest text, small phone', 'de', 3.12, const Size(375, 667)),
    ('Arabic', 'ar', 1.0, const Size(390, 844)),
    ('Arabic, largest text', 'ar', 3.12, const Size(390, 844)),
    ('small phone', 'fr', 1.0, const Size(360, 640)),
  ]) {
    _case('the same: $name', (t) async {
      final (native, rig) = await _declined(
        t,
        locale: locale,
        textScale: scale,
        size: size,
      );
      final card = find.byKey(const Key('stage-listening-off'));
      expect(
        Directionality.of(t.element(card)),
        locale == 'ar' ? TextDirection.rtl : TextDirection.ltr,
      );
      await _startAndStop(t, native, rig);
    });
  }

  Future<void> tapToggle(WidgetTester t) async {
    await t.tap(find.byKey(_button));
    await _settle(t);
  }

  _case('it shows the beats and takes another tempo from the first beat', (
    t,
  ) async {
    final (native, rig) = await _declined(t);
    final bpm = rig.controller!.tempo.bpm;
    expect(_litDot(t), -1);
    await tapToggle(t);
    final beat = Duration(microseconds: 60000000 ~/ bpm);
    final seen = <int>{};
    for (var i = 0; i < 16; i++) {
      seen.add(_litDot(t));
      await t.pump(beat ~/ 2);
    }
    expect(seen.length, greaterThan(2));
    expect(seen, isNot(contains(-1)));
    final samples = native.staged.single['samples']! as Float32List;
    expect(samples.length % (kReferenceSampleRate * 60 / bpm).round(), 0);

    await t.tap(find.byKey(const Key('stage-metronome-faster')));
    await t.tap(find.byKey(const Key('stage-metronome-faster')));
    await t.pump();
    final faster = rig.controller!.tempo.bpm;
    expect(faster, greaterThan(bpm));
    expect(
      t.widget<Text>(find.byKey(const Key('stage-metronome-tempo'))).data,
      contains('$faster'),
    );
    expect(native.staged, hasLength(1), reason: 'the taps are gathered');
    await _settle(t);
    expect(native.staged, hasLength(2));
    expect(native.playing, isTrue);
    await t.tap(find.byKey(const Key('stage-metronome-slower')));
    await tapToggle(t);
    expect(native.playing, isFalse);
    expect(native.staged, hasLength(2), reason: 'no restart after Stop');
  });

  _case('closed by the phone: the button is back and starts again', (t) async {
    final (native, _) = await _declined(t);
    await tapToggle(t);
    expect(find.text('Stop the metronome'), findsOneWidget);
    native.closeByItself();
    await t.pump(const Duration(seconds: 1));
    await _settle(t);
    expect(find.text('Start the metronome'), findsOneWidget);
    await tapToggle(t);
    expect(native.playing, isTrue);
  });

  _case('refused by the phone: it says so, and the next tap works', (t) async {
    final (native, _) = await _declined(t);
    final line = find.byKey(const Key('stage-metronome-unavailable'));
    native.refuse = true;
    await tapToggle(t);
    expect(line, findsOneWidget);
    expect(native.playing, isFalse);
    native.refuse = false;
    await tapToggle(t);
    expect(line, findsNothing);
    expect(native.playing, isTrue);
  });

  _case('quick taps on a slow phone: no refusal, the last tap counts', (
    t,
  ) async {
    final (native, _) = await _declined(t);
    native.slow = const Duration(milliseconds: 250);
    final button = find.byKey(_button);
    final line = find.byKey(const Key('stage-metronome-unavailable'));
    // Start, Stop, Start while it opens; then Stop, Start while it closes.
    for (final gap in [40, 40, 900, 40, 1500]) {
      await t.tap(button);
      await t.pump(Duration(milliseconds: gap));
      expect(line, findsNothing);
    }
    expect(native.playing, isTrue);
    // Tempo taps that fall into the restart of the one before.
    for (var i = 0; i < 4; i++) {
      await t.tap(find.byKey(const Key('stage-metronome-slower')));
      await t.pump(const Duration(milliseconds: 300));
      expect(find.text('Stop the metronome'), findsOneWidget);
    }
    await _settle(t, 40);
    expect(line, findsNothing);
    expect(native.playing, isTrue);
    native.slow = Duration.zero;
    await tapToggle(t);
    expect(native.playing, isFalse);
  });

  _case('an open layer ends it: its Stop is behind the layer', (t) async {
    final (native, _) = await _declined(t);
    await tapToggle(t);
    expect(native.playing, isTrue);
    await t.tap(find.byKey(const Key('stage-handle-setup')));
    await _settle(t);
    expect(native.playing, isFalse);
  });

  _case('the live region of the card keeps still while it plays', (t) async {
    final handle = t.ensureSemantics();
    await _declined(t);
    final card = find.bySemanticsLabel(RegExp('^Listening is off'));
    final before = t.getSemantics(card.first).label;
    await tapToggle(t);
    for (var i = 0; i < 6; i++) {
      final node = t.getSemantics(card.first);
      expect(node.label, before);
      expect(node.label, isNot(contains('Beat')));
      await t.pump(const Duration(milliseconds: 400));
    }
    handle.dispose();
  });

  _case('Tools opened while it plays: Stop is in view, also on its side', (
    t,
  ) async {
    final (native, _) = await _declined(t, size: const Size(844, 390));
    final button = find.byKey(_button);
    await t.ensureVisible(button);
    await t.pump();
    await tapToggle(t);
    expect(native.playing, isTrue);
    final tools = find.byKey(const Key('stage-shelf-toggle'));
    await t.ensureVisible(tools);
    await t.pump();
    await t.tap(tools);
    await _settle(t);
    expect(button.hitTestable(), findsOneWidget);
    await tapToggle(t);
    expect(native.playing, isFalse);
  });

  _case('at the end of the tempo range the button says so', (t) async {
    final (_, rig) = await _declined(t);
    await tapToggle(t);
    final faster = find.byKey(const Key('stage-metronome-faster'));
    final run = rig.controller!;
    run.tempo = run.tempo.withBpm(300);
    await _settle(t);
    expect(t.widget<IconButton>(faster).onPressed, isNull);
    await t.tap(find.byKey(const Key('stage-metronome-slower')));
    await _settle(t);
    expect(t.widget<IconButton>(faster).onPressed, isNotNull);
  });

  _case('the background ends it', (t) async {
    final (native, _) = await _declined(t);
    await tapToggle(t);
    expect(native.playing, isTrue);
    for (final (state, playing) in [
      (AppLifecycleState.inactive, null),
      (AppLifecycleState.hidden, null),
      (AppLifecycleState.paused, false),
      (AppLifecycleState.hidden, false),
      (AppLifecycleState.inactive, false),
      (AppLifecycleState.resumed, false),
    ]) {
      t.binding.handleAppLifecycleStateChanged(state);
      await _settle(t);
      if (playing != null) expect(native.playing, playing, reason: '$state');
    }
    expect(find.text('Start the metronome'), findsOneWidget);
  });

  _case('Play silences it before the microphone is asked', (t) async {
    final (native, rig) = await _declined(t);
    await tapToggle(t);
    expect(native.playing, isTrue);
    final asked = rig.permissionCalls;
    final play = find.byKey(const Key('practice-start'));
    await t.ensureVisible(play);
    await t.tap(play);
    await _settle(t);
    expect(rig.permissionCalls, asked + 1);
    expect(native.playing, isFalse);
  });

  _case('Tools has it with the microphone allowed, and it never sounds '
      'without its Stop', (t) async {
    final (native, rig) = await _declined(
      t,
      answer: PermissionStatus.granted,
      play: false,
    );
    expect(find.byKey(_button), findsNothing);
    final tools = find.byKey(const Key('stage-shelf-toggle'));
    await t.tap(tools);
    await _settle(t);
    await t.ensureVisible(find.byKey(_button));
    await tapToggle(t);
    expect(native.playing, isTrue);
    expect(native.sides, ['output']);
    expect(rig.permissionCalls, 0);
    // The button of the line stays what it was.
    expect(find.byKey(const Key('reference-stop')), findsNothing);
    await t.ensureVisible(tools);
    await t.tap(tools);
    await _settle(t);
    expect(find.byKey(_button), findsNothing);
    expect(native.playing, isFalse);
  });

  _case('from the card into Tools and back it goes on', (t) async {
    final (native, _) = await _declined(t);
    await tapToggle(t);
    final tools = find.byKey(const Key('stage-shelf-toggle'));
    for (var i = 0; i < 2; i++) {
      await t.ensureVisible(tools);
      await t.tap(tools);
      await _settle(t);
      expect(find.byKey(_button), findsOneWidget);
      expect(native.playing, isTrue);
    }
    expect(native.staged, hasLength(1));
  });

  _case('short screens: a note for a label, read out with the words', (
    t,
  ) async {
    final handle = t.ensureSemantics();
    await _declined(t, size: const Size(360, 640));
    expect(find.text('Start the metronome'), findsNothing);
    expect(
      t.getSemantics(find.byKey(_button)),
      isSemantics(label: 'Start the metronome', isButton: true),
    );
    await tapToggle(t);
    expect(
      t.getSemantics(find.byKey(_button)),
      isSemantics(label: 'Stop the metronome', isButton: true),
    );
    handle.dispose();
  });

  test('one bar is as long as its beats, with a click on each', () {
    for (final (bpm, beats, spacing, clicks) in [
      (60, 4, ClickBars.quarter, 4),
      (73, 3, ClickBars.quarter, 3),
      (90, 3, 3, 2), // 6/8 in two
    ]) {
      final bar = metronomeBar(
        bpm: bpm,
        beatsPerBar: beats,
        spacing: spacing,
        sampleRate: kReferenceSampleRate,
      );
      expect(bar.length, (kReferenceSampleRate * 60 / bpm).round() * beats);
      final step = bar.length ~/ clicks;
      for (var c = 0; c < clicks; c++) {
        final from = c * step;
        expect(
          bar.sublist(from, from + 400).any((v) => v.abs() > 0.1),
          isTrue,
          reason: '$bpm click $c',
        );
        // Silent before the next one: the repeat cuts no sound.
        expect(
          bar.sublist(from + step - 400, from + step).every((v) => v == 0),
          isTrue,
          reason: '$bpm before click ${c + 1}',
        );
      }
    }
  });

  testWidgets('a lesson without a tempo: the metronome has its own', (t) async {
    final rig = Rig05f();
    final run = PracticeSessionController(
      score: PracticeScore.parse('E2 G2 A2 C3'),
      tempo: PracticeTempo(openBpm: 80, targetBpm: 100),
      audio: rig.audio,
      freeTempo: true,
    );
    final port = _LoopPort(PracticeAudioLease(port: FakePracticeAudioPort()));
    final listen = ReferenceListenController();
    final m = StageMetronome(listen, () => port)..attach(run);
    expect(m.bpm, 60);
    m.toggle();
    await _settle(t);
    expect(port.lengths, [kReferenceSampleRate * run.score.beatsPerBar]);
    m.step(5);
    await _settle(t);
    expect(m.bpm, 65);
    expect(port.lengths, hasLength(2));
    for (var i = 0; i < 80; i++) {
      m.step(-5);
    }
    expect(m.bpm, kMetronomeMinBpm);
    for (var i = 0; i < 80; i++) {
      m.step(5);
    }
    expect(m.bpm, kMetronomeMaxBpm);
    expect(run.tempo.bpm, 80, reason: 'the lesson keeps its own');
    expect(run.metronomeSound, isFalse);
    m.stop();
    await _settle(t);
    expect(m.on, isFalse);
    expect(port.lease.phase, PracticeAudioLeasePhase.idle);
    m.dispose();
    listen.dispose();
    run.dispose();
    await t.runAsync(rig.audio.dispose);
  });

  testWidgets('another sound while it opens: its button is free', (t) async {
    final rig = Rig05f();
    PracticeSessionController lesson() => PracticeSessionController(
      score: PracticeScore.parse('E2 G2 A2 C3'),
      tempo: PracticeTempo(openBpm: 80, targetBpm: 100),
      audio: rig.audio,
    );
    final run = lesson(), next = lesson();
    final listen = ReferenceListenController();
    final m = StageMetronome(listen, () => null)..attach(run);
    // A refusal belongs to the lesson that was tried.
    m.toggle();
    await t.pump();
    expect(m.failed, isTrue);
    m.attach(next);
    expect(m.failed, isFalse);

    final port = _LoopPort(PracticeAudioLease(port: FakePracticeAudioPort()));
    final gate = Completer<({Float32List samples, int sampleRate})>();
    unawaited(listen.playClip(port, () => gate.future, tag: metronomeTag));
    expect(m.on, isTrue);
    var told = 0;
    m.addListener(() => told++);
    unawaited(listen.playClip(port, () => gate.future, tag: 'line'));
    expect(m.on, isFalse);
    expect(told, greaterThan(0));
    await listen.stop();
    m.dispose();
    listen.dispose();
    run.dispose();
    next.dispose();
    await t.runAsync(rig.audio.dispose);
  });

  testWidgets('a port that cannot repeat says unavailable', (t) async {
    final listen = ReferenceListenController();
    await listen.playClip(
      _OncePort(),
      () async => (samples: Float32List(4), sampleRate: kReferenceSampleRate),
      loop: true,
    );
    expect(listen.state, ReferenceListenState.unavailable);
    listen.dispose();
  });
}

final class _OncePort implements ReferencePlaybackPort {
  @override
  Future<String?> stage(Float32List samples, int sampleRate) =>
      throw StateError('a sound with an end');
  @override
  Future<PracticeAudioTicket?> open(String assetId) =>
      throw StateError('not staged');
  @override
  Future<void> release(PracticeAudioTicket ticket) async {}
}

final class _LoopPort implements LoopingPlaybackPort {
  _LoopPort(this.lease);
  final PracticeAudioLease lease;
  final lengths = <int>[];

  @override
  Future<String?> stage(Float32List samples, int sampleRate) =>
      throw StateError('the metronome repeats');

  @override
  Future<String?> stageLoop(Float32List samples, int sampleRate) async {
    lengths.add(samples.length);
    return 'ref-${lengths.length}';
  }

  @override
  Future<PracticeAudioTicket?> open(String assetId) async =>
      (await lease.acquire(
        PracticeAudioSide.output,
        context: lease.captureContext(),
        assetId: assetId,
      )).ticket;

  @override
  Future<bool> stillPlaying(PracticeAudioTicket ticket) async =>
      lease.holds(ticket);

  @override
  Future<void> release(PracticeAudioTicket ticket) async {
    await lease.release(ticket);
  }
}
