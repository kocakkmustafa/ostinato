// O2-065: the start button of the tuner. From the microphone repair of 1.0.3
// (`dff58090`, `microphone_second_start_test.dart`): after a stop it must be
// usable again as soon as nothing runs any more.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/tuner/tuner_analysis.dart';
import 'package:ostinato/app/tuner/tuner_controller.dart';
import 'package:ostinato/app/tuner/tuner_screen.dart';
import 'package:ostinato_audio/ostinato_audio.dart';

import 'support/practice_host.dart';

/// A headset source whose close takes until [closed] is completed.
final class _SlowCloseSource implements AudioSource {
  final closed = Completer<void>();
  final _status = StreamController<AudioSurfaceState>.broadcast();
  @override
  Stream<AudioChunk> get chunks => const Stream.empty();
  @override
  Stream<AudioSurfaceState> get status => _status.stream;
  @override
  Future<void> start({required int sampleRate}) async =>
      _status.add(const AudioCalibrating(AudioRoute.wiredHeadset));
  @override
  Future<void> stop() => closed.future;
}

void main() {
  group('tuner start button', () {
    Future<void> show(WidgetTester tester, TunerController controller) async {
      tester.view.physicalSize = const Size(420, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        practiceHost(TunerScreen(controller: controller)),
      );
      await tester.pump();
    }

    bool enabled(WidgetTester tester) =>
        tester
            .widget<ButtonStyleButton>(
              find.byKey(const Key('tuner-start-stop')),
            )
            .onPressed !=
        null;

    testWidgets('stopped while an analysis runs: enabled when it ends', (
      tester,
    ) async {
      final source = FakeAudioSource();
      final analysis = Completer<TunerAnalysis>();
      final controller = TunerController(
        source: source,
        analyzer: (_, _, _, _) => analysis.future,
      );
      await show(tester, controller);
      await tester.tap(find.byKey(const Key('tuner-start-stop')));
      await tester.pump();
      source.pushChunk(List<double>.filled(44100, 0.0005));
      await tester.pump();
      for (var i = 0; i < 8; i++) {
        source.pushChunk(List<double>.filled(44100 ~/ 4, 0.001));
        await tester.pump();
      }
      expect(controller.phase, TunerPhase.listening);
      await tester.tap(find.byKey(const Key('tuner-start-stop')));
      await tester.pump();
      expect(controller.isActive, isFalse);
      expect(enabled(tester), isFalse, reason: 'the analysis still runs');

      analysis.complete(
        const TunerAnalysis.refused(TunerRefusal.insufficientSamples),
      );
      await tester.pump();
      await tester.pump();
      expect(controller.canStart, isTrue);
      expect(enabled(tester), isTrue);
      await tester.tap(find.byKey(const Key('tuner-start-stop')));
      await tester.pump();
      expect(controller.isActive, isTrue);

      await tester.pumpWidget(const SizedBox());
      controller.dispose();
      await source.dispose();
    });

    testWidgets('closed by the tuner itself: told when the close has ended', (
      tester,
    ) async {
      final source = _SlowCloseSource();
      final controller = TunerController(source: source);
      await show(tester, controller);
      await tester.tap(find.byKey(const Key('tuner-start-stop')));
      await tester.pump();
      await tester.pump();
      expect(controller.phase, TunerPhase.unsupportedInput);
      var rebuilds = 0;
      controller.addListener(() => ++rebuilds);
      source.closed.complete();
      await tester.pump();
      expect(rebuilds, 1);

      await tester.pumpWidget(const SizedBox());
      controller.dispose();
      await source._status.close();
    });
  });
}
