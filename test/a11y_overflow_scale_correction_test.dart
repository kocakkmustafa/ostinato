// OS-38: the correction card, the sound-check offer and the sound check at the
// largest text sizes, in every language: nothing overflows and nothing is cut.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/content.dart';
import 'package:ostinato/app/correction/compared_notes_card.dart';
import 'package:ostinato/app/correction/correction_panel.dart';
import 'package:ostinato/app/correction/sound_check_offer.dart';
import 'package:ostinato/app/correction/sound_check_screen.dart';
import 'package:ostinato/app/correction/speech_output.dart';
import 'package:ostinato/app/cue_text.dart';
import 'package:ostinato/app/practice/loop/reference_listen.dart';
import 'package:ostinato/app/practice/setup/setup_profile_store.dart';

import 'correction/take_builder.dart';
import 'support/localized_widget_ready.dart';
import 'support/overflow_rig.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('correction screens: no overflow or clipping in large text', (
    t,
  ) async {
    await t.runAsync(() async {
      await loadRealFonts();
      await prepareRootTranslations();
    });
    final repo = (await t.runAsync(() => ContentRepository.load()))!;
    final cue = (await t.runAsync(() => CueTextResolver.load()))!;
    addTearDown(resetViewport);
    pinViewport360x640();

    final screens = <String, (Widget, Type)>{
      'result': (
        Scaffold(
          body: SafeArea(
            child: SingleChildScrollView(
              child: Column(
                children: [
                  SoundCheckOffer(
                    profile: SetupProfile.empty,
                    store: MemorySetupProfileStore(),
                    listen: ReferenceListenController(),
                    busy: () => true,
                    onClosed: () async {},
                  ),
                  CorrectionPanel(
                    summary: take([c, d, u, c, c, c, c, c]),
                    score: pitchScore,
                    lesson: lesson,
                    freeTempo: false,
                    output: SilentSpeechOutput(languages: {}),
                  ),
                ],
              ),
            ),
          ),
        ),
        ComparedNotesCard,
      ),
      'sound check': (
        SoundCheckScreen(store: MemorySetupProfileStore()),
        SoundCheckScreen,
      ),
    };

    final failures = <String>[];
    for (final lang in overflowLanguages) {
      for (final (scale, width) in overflowCases) {
        for (final MapEntry(:key, value: (screen, drawn)) in screens.entries) {
          final id = '$key [$lang]/${scale}x$width';
          await pumpOverflowScreen(
            t,
            screen: screen,
            repo: repo,
            cue: cue,
            language: lang,
            scale: scale,
            width: width,
          );
          if (find.byType(drawn).evaluate().length != 1) {
            failures.add('$id: not drawn');
          }
          final error = t.takeException();
          if (error != null) failures.add('$id: overflow/exception: $error');
          final clipped = clippedParagraphs(t);
          if (clipped.isNotEmpty) failures.add('$id: clipped: $clipped');
          await t.pumpWidget(const SizedBox());
          // The sound check's question about the audio route times out.
          await t.pump(const Duration(seconds: 1));
        }
      }
    }
    expect(failures, isEmpty, reason: failures.join('\n'));
  });
}
