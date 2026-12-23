import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/audio/audio_input_controller.dart';
import 'package:ostinato/app/practice/loop/ghost_screen.dart';
import 'package:ostinato/app/practice/loop/practice_loop_strip_area.dart';
import 'package:ostinato/app/practice/loop/practice_score.dart';
import 'package:ostinato/app/practice/loop/practice_session_controller.dart';
import 'package:ostinato/app/practice/loop/practice_transport.dart';

import 'support/practice_host.dart';

final class _PageProbe extends CustomPainter {
  int paints = 0;

  @override
  void paint(Canvas canvas, Size size) => paints++;

  @override
  bool shouldRepaint(_PageProbe old) => false;
}

/// O2-113: what one moving frame of the practice strip costs, counted, not
/// timed. The times are measured on a device (`tool/speed_check/`).
void main() {
  testWidgets('a moving strip paints itself, not the page, and frees its text', (
    tester,
  ) async {
    final score = PracticeScore.parse('E2 F2 G2 F2 | E2 F2 G2 F2');
    final audio = AudioInputController();
    final c = PracticeSessionController(
      score: score,
      tempo: PracticeTempo(openBpm: 60, targetBpm: 60),
      audio: audio,
    );
    addTearDown(c.dispose);
    addTearDown(audio.dispose);
    final page = _PageProbe();
    late StateSetter rebuild;
    await tester.pumpWidget(
      practiceHost(
        Scaffold(
          body: CustomPaint(
            painter: page,
            child: StatefulBuilder(
              builder: (context, setState) {
                rebuild = setState;
                return PracticeStripArea(
                  c: c,
                  score: score,
                  guides: Guide.values.toSet(),
                  timingReady: true,
                  stepHidesLine: false,
                  previewing: false,
                  previewWanted: false,
                  showNoteNames: false,
                  onCalibrate: () {},
                );
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    var made = 0, freed = 0;
    void count(ObjectEvent event) {
      if (event.object is! TextPainter) return;
      if (event is ObjectCreated) made++;
      if (event is ObjectDisposed) freed++;
    }

    final strip = tester.renderObject<RenderRepaintBoundary>(
      find
          .ancestor(
            of: find.byKey(const Key('practice-tab-strip')),
            matching: find.byType(RepaintBoundary),
          )
          .first,
    )..debugResetMetrics();
    final before = page.paints;
    FlutterMemoryAllocations.instance.addListener(count);
    for (var i = 1; i <= 10; i++) {
      rebuild(() => c.displayBeat = i / 60);
      await tester.pump(const Duration(milliseconds: 16));
    }
    FlutterMemoryAllocations.instance.removeListener(count);

    expect(page.paints, before, reason: 'the page around the strip');
    expect(strip.debugAsymmetricPaintCount, 10, reason: 'control: it moved');
    expect(made, greaterThanOrEqualTo(10), reason: 'control: labels drawn');
    expect(freed, made);
  });
}
