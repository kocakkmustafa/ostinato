// O2-062-T1: on Android a record-only capture (tuner, room step, note
// observer) is told once that the system silenced its microphone, for example
// for a call or another recording app. Each surface closes the microphone,
// says so with its existing text, keeps no half result and waits for a tap.
// Fake channel only; the native decision is tested in Kotlin, a real call is
// device step B.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/audio/audio_capture_channel.dart';
import 'package:ostinato/app/audio/audio_input_controller.dart';
import 'package:ostinato/app/audio/guitar_note_observation_controller.dart';
import 'package:ostinato/app/practice/setup/audio_environment.dart';
import 'package:ostinato/app/practice/setup/setup_profile_store.dart';
import 'package:ostinato/app/practice/setup/setup_wizard_screen.dart';
import 'package:ostinato/app/screens/guitar_note_observation_screen.dart';
import 'package:ostinato/app/tuner/tuner_analysis.dart';
import 'package:ostinato/app/tuner/tuner_check_memory.dart';
import 'package:ostinato/app/tuner/tuner_controller.dart';
import 'package:ostinato/app/tuner/tuner_guidance.dart';
import 'package:ostinato/app/tuner/tuner_screen.dart';
import 'package:ostinato_audio/ostinato_audio.dart';
import 'package:permission_handler/permission_handler.dart';

import 'support/practice_host.dart';

const _silenced = 'microphone_silenced';
const _rate = 44100;

/// The fake channel with a close that takes time, as the native one does
/// (reader exit, release, channel round trips).
final class _SlowCloseChannel
    implements AudioCaptureChannel, AudioCaptureCloseControl {
  final inner = FakeAudioCaptureChannel();
  int _us = 0;

  bool get isRunning => inner.isRunning;

  void feed(int samples, double level) {
    inner.pushChunk(
      Float64List(samples)..fillRange(0, samples, level),
      sampleRate: _rate,
      tNativeUs: _us,
    );
    _us += samples * 1000000 ~/ _rate;
  }

  @override
  Stream<RawAudioEvent> get events => inner.events;
  @override
  String? get attemptId => inner.attemptId;
  @override
  Future<void> start({required int sampleRate}) =>
      inner.start(sampleRate: sampleRate);
  @override
  Future<void> stop() async {
    await Future<void>.delayed(const Duration(milliseconds: 300));
    await inner.stop();
  }

  @override
  Future<AudioCaptureCloseState> readCloseState() => inner.readCloseState();
  @override
  Future<void> stopAttempt(String attemptId) => stop();
  @override
  Future<void> retryStopAttempt(String attemptId) => stop();
}

final class _Probe extends AudioEnvironmentProbe {
  const _Probe();
  @override
  Future<AudioEnvironment> read() async => AudioEnvironment.unknown;
}

AudioInputController _input(AudioCaptureChannel channel) =>
    AudioInputController(
      channel: channel,
      requestMicrophonePermission: () async => PermissionStatus.granted,
      pcmDeliveryTimeout: const Duration(minutes: 5),
    );

String _text(WidgetTester tester, String key) {
  final found = find.byKey(Key(key));
  final own = tester.widget(found);
  if (own is Text) return own.data!;
  final inner = find.descendant(of: found, matching: find.byType(Text));
  return tester.widget<Text>(inner.first).data!;
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 20));
  }
}

Future<void> _tap(WidgetTester tester, String key) async {
  final found = find.byKey(Key(key));
  await tester.ensureVisible(found);
  await tester.pump();
  await tester.tap(found);
  await _settle(tester);
}

/// The microphone is taken and given back, and the app comes to the front:
/// none of it may start a capture.
Future<void> _loseMicrophone(
  WidgetTester tester,
  _SlowCloseChannel channel,
) async {
  expect(channel.isRunning, isTrue);
  channel.inner.pushInterruption(_silenced);
  await _settle(tester);
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump();
  expect(channel.isRunning, isFalse);
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  await tester.pump(const Duration(seconds: 5));
  expect(channel.isRunning, isFalse, reason: 'only a tap starts again');
}

void _tall(WidgetTester tester) {
  tester.view.physicalSize = const Size(420, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  setUp(resetAudioCaptureCoordinatorForTest);

  testWidgets('tuner: says the microphone stopped and waits for a tap', (
    tester,
  ) async {
    _tall(tester);
    final channel = _SlowCloseChannel();
    final audio = _input(channel);
    final memory = TunerCheckMemory();
    final late = Completer<TunerAnalysis>();
    var analyses = 0;
    TunerAnalysis heard(double hz) =>
        TunerAnalysis.reading(TunerPitch(f0Hz: hz, confident: true));
    final tuner = TunerController(
      source: audio,
      memory: memory,
      // First a low A string, then an analysis that is still running when the
      // microphone goes.
      analyzer: (_, _, _, _) =>
          analyses++ == 0 ? Future.value(heard(109)) : late.future,
    );
    await tester.pumpWidget(practiceHost(TunerScreen(controller: tuner)));
    await _tap(tester, 'tuner-start-stop');
    channel.inner.pushRouteChange('android:TYPE_BUILTIN_MIC');
    await _settle(tester);
    channel.feed(_rate, .0005);
    for (var i = 0; i < 12 && analyses < 2; i++) {
      channel.feed(_rate ~/ 4, .001);
      await _settle(tester);
    }
    expect(analyses, 2);
    expect(tuner.readout.kind, TunerReadoutKind.measured);
    expect(memory.today!.inTune, 0);

    await _loseMicrophone(tester, channel);
    late.complete(heard(110));
    await _settle(tester);
    expect(tuner.phase, TunerPhase.unavailable);
    expect(tuner.readout.kind, isNot(TunerReadoutKind.measured));
    expect(tuner.trace, isEmpty);
    expect(memory.today!.inTune, 0, reason: 'the late reading is dropped');
    expect(
      find.textContaining('The microphone stopped or could not open'),
      findsOneWidget,
    );

    await _tap(tester, 'tuner-start-stop');
    expect(channel.isRunning, isTrue);

    // Taken again with no analysis running: the end of the slow close alone
    // must enable the button.
    await _loseMicrophone(tester, channel);
    await _tap(tester, 'tuner-start-stop');
    expect(channel.isRunning, isTrue);
    await tester.pumpWidget(const SizedBox());
    tuner.dispose();
    await tester.pump(const Duration(milliseconds: 400));
    await audio.dispose();
    await tester.runAsync(channel.inner.dispose);
  });

  testWidgets('room step: says another app took it, keeps no room value', (
    tester,
  ) async {
    _tall(tester);
    final channel = _SlowCloseChannel();
    final store = MemorySetupProfileStore();
    await tester.pumpWidget(
      practiceHost(
        SetupWizardScreen(
          start: SetupStep.room,
          store: store,
          audioFactory: () => _input(channel),
          environment: const _Probe(),
        ),
      ),
    );
    await _settle(tester);
    await _tap(tester, 'setup-primary');
    channel.inner.pushRouteChange('android:TYPE_BUILTIN_MIC');
    // Half of the quiet part is measured when the microphone goes silent.
    for (var i = 0; i < 10; i++) {
      channel.feed(4410, 0);
    }
    await _settle(tester);
    expect(_text(tester, 'setup-room-status'), contains('Stay quiet'));

    await _loseMicrophone(tester, channel);
    expect(
      _text(tester, 'setup-room-status'),
      'The microphone stopped (the input changed or another app took it). '
      'Start again.',
    );
    expect(store.profile.room, isNull);
    expect(store.profile.roomStep, isNull);

    await _tap(tester, 'setup-primary');
    expect(channel.isRunning, isTrue);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 400));
    expect(channel.isRunning, isFalse);
    await tester.runAsync(channel.inner.dispose);
  });

  testWidgets('note observer: says it stopped, shows no note, waits', (
    tester,
  ) async {
    _tall(tester);
    final channel = _SlowCloseChannel();
    final audio = _input(channel);
    final observer = GuitarNoteObservationController(
      config: GuitarObservationConfig.fromJson(
        jsonDecode(
              File(
                'assets/config/guitar-observation.v2.json',
              ).readAsStringSync(),
            )
            as Map<String, dynamic>,
      ),
      source: audio,
      analyzer: (_, _, _, _) async => const GuitarNoteObservationResult(
        reason: GuitarSingleNoteReason.observed,
        totalWindows: 3,
        reliableWindows: 3,
        observation: GuitarNoteObservation(
          hz: 220,
          midi: 57,
          centsFromCenter: 0,
        ),
      ),
    );
    await tester.pumpWidget(
      practiceHost(GuitarNoteObservationScreen(controller: observer)),
    );
    await _settle(tester);
    await _tap(tester, 'note-session-acknowledge');
    await _tap(tester, 'observation-start-stop');
    channel.inner.pushRouteChange('android:TYPE_BUILTIN_MIC');
    await _settle(tester);
    channel.feed(2 * _rate, .0001);
    await _settle(tester);
    for (var i = 0; i < 6 && observer.observation == null; i++) {
      channel.feed(8192, .2);
      await _settle(tester);
    }
    expect(observer.observation, isNotNull);

    await _loseMicrophone(tester, channel);
    expect(observer.phase, NoteObservationPhase.unavailable);
    expect(observer.observation, isNull);
    expect(
      _text(tester, 'observation-status'),
      contains('Note observation stopped or could not open'),
    );

    await _tap(tester, 'observation-start-stop');
    expect(channel.isRunning, isTrue);
    await tester.pumpWidget(const SizedBox());
    observer.dispose();
    await tester.pump(const Duration(milliseconds: 400));
    await audio.dispose();
    await tester.runAsync(channel.inner.dispose);
  });

  test('the native message reaches Dart with its reason', () async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const method = MethodChannel('com.yulalab.ostinato/audio_capture');
    const events = MethodChannel('com.yulalab.ostinato/audio_capture/events');
    messenger.setMockMethodCallHandler(events, (_) async => null);
    messenger.setMockMethodCallHandler(method, (call) async => true);
    addTearDown(() {
      messenger.setMockMethodCallHandler(events, null);
      messenger.setMockMethodCallHandler(method, null);
    });
    final channel = MethodChannelAudioCaptureChannel();
    await channel.prepare();
    final received = <RawAudioEvent>[];
    final sub = channel.events.listen(received.add);
    await messenger.handlePlatformMessage(
      events.name,
      const StandardMethodCodec().encodeSuccessEnvelope({
        'type': 'interrupted',
        'attemptId': channel.attemptId,
        'reason': _silenced,
      }),
      (_) {},
    );
    await pumpEventQueue();
    expect((received.single as RawInterruptedEvent).reason, _silenced);
    await sub.cancel();
  });
}
