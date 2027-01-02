import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/correction/compared_notes_card.dart';
import 'package:ostinato/app/correction/correction_panel.dart';
import 'package:ostinato/app/correction/heard_wrong_report.dart';
import 'package:ostinato/app/correction/speech_output.dart';
import 'package:ostinato/app/ostinato_release_policy.dart';

import '../support/practice_host.dart';
import 'take_builder.dart';

Widget _panel(SpeechOutput voice, List<dynamic> marks, {bool reader = false}) =>
    practiceHost(
      Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(accessibleNavigation: reader),
          child: Scaffold(
            body: SingleChildScrollView(
              child: CorrectionPanel(
                summary: take(marks.cast()),
                score: pitchScore,
                lesson: lesson,
                freeTempo: false,
                output: voice,
              ),
            ),
          ),
        ),
      ),
    );

void main() {
  test('the switch is closed until the sentences are approved', () {
    expect(ostinatoCorrectionAvailable, isFalse);
  });

  testWidgets('a clear take is said once, and leaving stops the voice', (
    t,
  ) async {
    final voice = SilentSpeechOutput();
    await t.pumpWidget(_panel(voice, [c, d, c, c, c, c, c, c]));
    await t.pump();
    expect(voice.spoken.single.text, startsWith('Bar 1: I expected F'));
    expect(find.byKey(const Key('correction-compare')), findsOneWidget);
    await t.tap(find.byKey(const Key('correction-say')));
    await t.pump();
    expect(voice.spoken, hasLength(2));
    await t.pumpWidget(const SizedBox());
    expect(voice.stops, 1);
  });

  testWidgets('below the confidence rule nothing is spoken or called '
      'different', (t) async {
    final voice = SilentSpeechOutput();
    await t.pumpWidget(_panel(voice, [d, d, u, u, u, u, u, u]));
    await t.pump();
    expect(voice.spoken, isEmpty);
    expect(find.byKey(const Key('correction-sentence')), findsNothing);
    expect(find.byKey(const Key('correction-unclear')), findsOneWidget);
    expect(find.textContaining('◆'), findsNothing);
  });

  testWidgets('with a screen reader nothing is spoken by itself, and each note '
      'is one sentence', (t) async {
    final handle = t.ensureSemantics();
    final voice = SilentSpeechOutput();
    await t.pumpWidget(_panel(voice, [c, d, u, c, c, c, c, c], reader: true));
    await t.pump();
    expect(voice.spoken, isEmpty);
    expect(find.byKey(const Key('correction-say')), findsOneWidget);
    expect(find.bySemanticsLabel('Bar 1: E, heard as written'), findsWidgets);
    expect(
      find.bySemanticsLabel(RegExp('^Bar 1: written F, heard ')),
      findsOne,
    );
    expect(find.bySemanticsLabel('Bar 1: G, could not hear'), findsOne);
    handle.dispose();
  });

  testWidgets('a phone without a voice says so', (t) async {
    await t.pumpWidget(
      _panel(SilentSpeechOutput(languages: {}), [c, d, c, c, c, c, c, c]),
    );
    await t.pump();
    expect(find.textContaining('has no voice'), findsOneWidget);
  });

  testWidgets('"heard wrong" copies numbers of the take and nothing else', (
    t,
  ) async {
    String? copied;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
    addTearDown(
      () => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await t.pumpWidget(_panel(SilentSpeechOutput(), [c, d, c, c, c, c, c, c]));
    await t.tap(find.byKey(const Key('correction-report')));
    await t.pump();
    expect(
      copied,
      heardWrongReport(
        take([c, d, c, c, c, c, c, c]),
        score: pitchScore,
        lessonId: lesson.id,
      ),
    );
    expect(copied, contains('1 | 41 | 42 | differentNote'));
    expect(find.textContaining('Nothing was sent'), findsOneWidget);
  });

  testWidgets('a rhythm line says early and late per beat', (t) async {
    final handle = t.ensureSemantics();
    await t.pumpWidget(
      practiceHost(
        Scaffold(
          body: ComparedNotesCard(
            summary: take(
              [c, d, d, u, c, c, c, c],
              rhythm: true,
              timing: {1: -200, 2: 200},
            ),
            score: rhythmScore,
          ),
        ),
      ),
    );
    expect(find.bySemanticsLabel('Bar 1: beat early'), findsOne);
    expect(find.bySemanticsLabel('Bar 1: beat late'), findsOne);
    expect(find.bySemanticsLabel('Bar 1: beat, could not hear'), findsOne);
    handle.dispose();
  });
}
