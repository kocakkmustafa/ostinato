// O2-155 (with OST-099): the age question of the ear course (`EarAgeCard`) runs
// over nothing and cuts nothing at the huge text sizes, in all four of its
// states, and each state is really drawn.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/content.dart';
import 'package:ostinato/app/cue_text.dart';
import 'package:ostinato/app/voice/ear_singing.dart';
import 'package:ostinato/app/voice/voice_state.dart';

import 'support/ear_singing_rig.dart';
import 'support/localized_widget_ready.dart';
import 'support/overflow_rig.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('age question of the ear course: huge text runs over nothing', (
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

    Future<EarSinging> started(EarSingingRig rig) async {
      final singing = rig();
      addTearDown(singing.dispose);
      await singing.start();
      return singing;
    }

    final takenBack = await started(EarSingingRig());
    await takenBack.answer(adult: false);
    final unreadable = EarSinging(
      load: () async => throw const FormatException('broken'),
      update: (change) async => change(const VoiceState()),
      accountAdult: () async => null,
      restricted: () async => false,
    );
    addTearDown(unreadable.dispose);
    await unreadable.start();
    final states = <String, EarSinging>{
      'ear-age-question': await started(EarSingingRig()),
      'ear-age-undo': takenBack,
      'ear-age-under': await started(
        EarSingingRig(kept: const VoiceState(adult: false)),
      ),
      'ear-age-unreadable': unreadable,
    };

    final failures = <String>[];
    for (final lang in overflowLanguages) {
      for (final (scale, width) in overflowCases) {
        for (final MapEntry(key: shown, value: singing) in states.entries) {
          final id = '$shown [$lang]/${scale}x$width';
          await pumpOverflowScreen(
            t,
            // As on the lesson page, which scrolls.
            screen: Scaffold(
              body: SafeArea(
                child: SingleChildScrollView(
                  child: EarAgeCard(singing: singing),
                ),
              ),
            ),
            repo: repo,
            cue: cue,
            language: lang,
            scale: scale,
            width: width,
          );
          if (find.byKey(Key(shown)).evaluate().length != 1) {
            failures.add('$id: not drawn');
          }
          final error = t.takeException();
          if (error != null) failures.add('$id: overflow: $error');
          final clipped = clippedParagraphs(t);
          if (clipped.isNotEmpty) failures.add('$id: cut text: $clipped');
          await t.pumpWidget(const SizedBox());
          await t.pump();
        }
      }
    }
    expect(failures, isEmpty, reason: failures.join('\n'));
  });
}
