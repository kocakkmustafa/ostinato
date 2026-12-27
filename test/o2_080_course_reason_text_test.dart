// O2-080 (return from the device desk, 2026-12-27): on the course page the line
// that says why a lesson is locked kept its normal size at the largest text,
// and the words of the wide main button began at its very edge.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_theme.dart';
import 'package:ostinato/app/content.dart';
import 'package:ostinato/app/cue_text.dart';
import 'package:ostinato/app/design/ostinato_tokens.dart';
import 'package:ostinato/app/design/widgets.dart';
import 'package:ostinato/app/screens/course_screen.dart';

import 'support/largest_text.dart';
import 'support/localized_widget_ready.dart';
import 'support/overflow_rig.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ContentRepository repo;
  late CueTextResolver cue;

  setUpAll(() async {
    await loadRealFonts();
    await prepareRootTranslations();
    repo = await ContentRepository.load();
    cue = await CueTextResolver.load();
  });
  setUp(() {
    pinViewport360x640();
    addTearDown(resetViewport);
  });

  for (final lang in ['en', 'de', 'ar']) {
    testWidgets('the reason under a lesson grows with the text [$lang]', (
      t,
    ) async {
      final guitar = repo.disciplines.firstWhere((d) => d.id == 'guitar');
      final counts = <int>{};
      for (final scale in const <TextScaler>[
        TextScaler.noScaling,
        AndroidLargestText(),
        TextScaler.linear(iosLargestText),
      ]) {
        await pumpOverflowScreen(
          t,
          screen: CourseScreenRoute(
            discipline: guitar,
            course: guitar.courses.first,
          ),
          repo: repo,
          cue: cue,
          language: lang,
          scale: scale,
          width: 360,
        );
        // The reason is the only text of the page in two parts.
        final reasons = [
          for (final p in shownParagraphs(t))
            if (p.text case TextSpan(children: [_, _, ...])) p,
          for (final p in shownParagraphs(t))
            if (p.text case TextSpan(
              children: [TextSpan(children: [_, _, ...])],
            ))
              p,
        ];
        counts.add(reasons.length);
        for (final p in reasons) {
          expect(
            p.textScaler.scale(OstinatoType.captionPlus),
            closeTo(scale.scale(OstinatoType.captionPlus), 0.01),
            reason: '$scale: "${p.text.toPlainText()}"',
          );
        }
        await t.pumpWidget(const SizedBox());
      }
      expect(counts, hasLength(1), reason: 'the same lines at every size');
      expect(counts.single, greaterThan(0));
    });
  }

  testWidgets("the reason is bold with the phone's bold text", (t) async {
    t.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(boldText: true);
    addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final guitar = repo.disciplines.firstWhere((d) => d.id == 'guitar');
    await pumpOverflowScreen(
      t,
      screen: CourseScreenRoute(
        discipline: guitar,
        course: guitar.courses.first,
      ),
      repo: repo,
      cue: cue,
      language: 'en',
      scale: TextScaler.noScaling,
      width: 360,
    );
    final line = shownParagraphs(
      t,
    ).firstWhere((p) => p.text.toPlainText().endsWith('Read why ›'));
    final weights = <FontWeight?>[];
    void visit(InlineSpan span, TextStyle above) {
      final style = above.merge(span.style);
      if (span is! TextSpan) return;
      if (span.text != null) weights.add(style.fontWeight);
      for (final child in span.children ?? const <InlineSpan>[]) {
        visit(child, style);
      }
    }

    visit(line.text, const TextStyle());
    expect(weights, [FontWeight.bold, FontWeight.bold]);
  });

  test('no bare RichText in lib', () {
    final bare = RegExp(r'\bRichText\(');
    expect(
      [
        for (final f in Directory('lib').listSync(recursive: true))
          if (f is File && f.path.endsWith('.dart'))
            if (bare.hasMatch(f.readAsStringSync())) f.path,
      ],
      isEmpty,
      reason: 'Text.rich takes the size, RichText does not',
    );
  });

  for (final scale in const <TextScaler>[
    TextScaler.noScaling,
    AndroidLargestText(),
    TextScaler.linear(iosLargestText),
  ]) {
    testWidgets('the words of the main button keep a side space, $scale', (
      t,
    ) async {
      await t.pumpWidget(
        MaterialApp(
          theme: OstinatoThemes.light,
          home: MediaQuery(
            data: MediaQueryData(textScaler: scale),
            child: Scaffold(
              body: Center(
                child: PrimaryButton(
                  label: 'Connect a keyboard over Bluetooth, once more please',
                  onPressed: () {},
                ),
              ),
            ),
          ),
        ),
      );
      final button = t.getRect(find.byType(FilledButton));
      final words = shownParagraphs(t, find.byType(PrimaryButton)).single;
      expect(
        words.constraints.maxWidth,
        lessThanOrEqualTo(button.width - 2 * OstinatoSpace.sm),
      );
    });
  }
}
