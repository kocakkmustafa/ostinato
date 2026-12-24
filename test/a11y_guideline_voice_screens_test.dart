// O2-158: the questions and the parts of a level test against the
// accessibility guidelines, in the app's own themes, light and dark. The
// pages and the Rust round are real; no microphone and no sound. Claim: "the
// guidelines hold in these states", nothing else.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_rust_bridge/flutter_rust_bridge_for_generated.dart'
    show ExternalLibrary;
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_theme.dart';
import 'package:ostinato/app/voice/voice_drill_screen.dart';
import 'package:ostinato/app/voice/voice_parts_screen.dart';
import 'package:ostinato/src/rust/frb_generated.dart';

import 'support/labeled_control_guideline.dart';
import 'support/voice_screen_rig.dart';

final Map<String, AccessibilityGuideline Function()> _guidelines =
    <String, AccessibilityGuideline Function()>{
      'android-target': () => androidTapTargetGuideline,
      'ios-target': () => iOSTapTargetGuideline,
      'labeled-target': () => labeledTapTargetGuideline,
      'text-contrast': () => textContrastGuideline,
      'labeled-control': () => labeledControlGuideline,
    };

Finder k(String key) => find.byKey(Key(key));

Widget _drill(String id) =>
    VoiceDrillScreen(lesson: voiceLesson(id), seed: 1, port: (_) => null);

Widget _parts(String id, {String? kept, bool broken = false}) {
  var state = kept == null ? voiceReady : voiceReady.partKept(id, kept);
  return VoicePartsScreen(
    lesson: voiceLesson(id),
    stopSignalsPassed: true,
    update: (change) async =>
        broken ? throw const FileSystemException('no') : state = change(state),
    loadPiece: (id) async => voiceLesson(id),
  );
}

void main() {
  setUpAll(() async {
    final (os, ext) = Platform.isMacOS ? ('macos', 'dylib') : ('linux', 'so');
    await RustLib.init(
      externalLibrary: ExternalLibrary.open(
        '${Directory.current.path}/build/native_assets/$os/'
        'libostinato_native.$ext',
      ),
    );
  });
  tearDownAll(RustLib.dispose);

  // state -> the page, the key that shows that it is in that state
  final states = <String, (Widget Function(), String)>{
    'situation': (() => _drill('voc-s1-m01-07'), 'voice-drill-situation'),
    'sound': (() => _drill('voc-s1-m02-01'), 'voice-drill-play-question'),
    'staff': (() => _drill('voc-s3-m13-01'), 'voice-drill-staff'),
    'feedback': (() => _drill('voc-s1-m01-07'), 'voice-drill-feedback'),
    'result': (() => _drill('voc-s1-m01-07'), 'voice-drill-verdict'),
    'parts-open': (() => _parts('voc-s1-test'), 'voice-part-scale-open'),
    'parts-kept': (
      () => _parts('voc-s1-test', kept: 'scale'),
      'voice-part-scale-kept',
    ),
    'parts-pool': (() => _parts('voc-s4-m19-21'), 'voice-part-song-open'),
    'parts-unreadable': (
      () => _parts('voc-s1-test', broken: true),
      'voice-unreadable',
    ),
  };

  for (final b in Brightness.values) {
    for (final MapEntry(key: name, value: (page, shown)) in states.entries) {
      for (final g in _guidelines.entries) {
        testWidgets('voice/${b.name}/$name/${g.key}', (t) async {
          final handle = t.ensureSemantics();
          try {
            t.view.physicalSize = const Size(375, 3000);
            t.view.devicePixelRatio = 1;
            addTearDown(t.view.reset);
            await t.pumpWidget(
              MaterialApp(theme: OstinatoThemes.forBrightness(b), home: page()),
            );
            await t.pumpAndSettle();
            while ((name == 'feedback' || name == 'result') &&
                k(shown).evaluate().isEmpty) {
              final next = k('voice-drill-next').evaluate().isNotEmpty;
              await t.tap(
                k(next ? 'voice-drill-next' : 'voice-drill-option-0'),
              );
              await t.pumpAndSettle();
            }
            expect(k(shown), findsOneWidget);
            expect(t.takeException(), isNull);
            await expectLater(t, meetsGuideline(g.value()));
          } finally {
            handle.dispose();
          }
        });
      }
    }
  }
}
