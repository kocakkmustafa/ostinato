// YENI-27: languages with no recorded native reader show an honest note in
// Settings, directly under the language selector. The record lives in code
// (`translation_review.dart`); en and tr are the source languages.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_locale.dart';
import 'package:ostinato/app/app_locale_preferences.dart';
import 'package:ostinato/app/app_theme.dart';
import 'package:ostinato/app/app_theme_preferences.dart';
import 'package:ostinato/app/app_translation_catalog.dart';
import 'package:ostinato/app/content.dart';
import 'package:ostinato/app/cue_text.dart';
import 'package:ostinato/app/design/app_scope.dart';
import 'package:ostinato/app/screens/settings_screen.dart';
import 'package:ostinato/app/screens/translation_review_note.dart';
import 'package:ostinato/app/translation_review.dart';

import 'support/localized_widget_ready.dart';

const _enText =
    'This translation has not been reviewed by a native speaker yet. '
    'If a sentence is unclear, the English text is the reference.';
const _noteKey = Key('translation-review-note');

final class _MemoryPrefs implements AppLocalePreferences {
  String? tag;
  @override
  Future<String?> read() async => tag;
  @override
  Future<void> write(String? languageTag) async => tag = languageTag;
}

final class _MemoryTheme implements AppThemePreferences {
  AppThemePreference value = AppThemePreference.system;
  @override
  Future<AppThemePreference> read() async => value;
  @override
  Future<void> write(AppThemePreference preference) async => value = preference;
}

Future<void> _pumpSettings(
  WidgetTester t, {
  required ContentRepository repo,
  required CueTextResolver cue,
  required String lang,
  double scale = 1.0,
  Size size = const Size(390, 1600),
}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1.0;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  final locale = AppLocaleController(preferences: _MemoryPrefs());
  final theme = AppThemeController(preferences: _MemoryTheme());
  addTearDown(locale.dispose);
  addTearDown(theme.dispose);
  await t.runAsync(() async {
    await locale.load();
    await theme.load();
  });
  await t.pumpWidget(
    ContentRepositoryScope(
      repo: repo,
      cueText: cue,
      child: AppLocaleScope(
        controller: locale,
        child: AppThemeScope(
          controller: theme,
          child: MaterialApp(
            theme: OstinatoThemes.forBrightness(Brightness.light),
            locale: localeForLanguageTag(lang),
            supportedLocales: appSupportedLocales,
            localizationsDelegates: appLocalizationsDelegates,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            home: const SettingsScreen(),
          ),
        ),
      ),
    ),
  );
  await t.pump();
  await t.pump();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ContentRepository repo;
  late CueTextResolver cue;
  setUpAll(() async {
    await prepareRootTranslations();
    repo = await ContentRepository.load();
    cue = await CueTextResolver.load();
  });

  test('the record covers exactly the 14 supported tags', () {
    expect(supportedLanguageTags, hasLength(14));
    expect(translationReviewStates.keys.toSet(), supportedLanguageTags.toSet());
    for (final tag in supportedLanguageTags) {
      final expected = (tag == 'en' || tag == 'tr')
          ? TranslationReviewState.source
          : TranslationReviewState.reviewPending;
      expect(translationReviewStates[tag], expected, reason: tag);
      expect(
        translationReviewPending(tag),
        expected == TranslationReviewState.reviewPending,
        reason: tag,
      );
    }
    expect(
      translationReviewStates.values.where(
        (s) => s == TranslationReviewState.nativeReviewed,
      ),
      isEmpty,
    );
    expect(translationReviewPending('xx'), isFalse);
    expect(translationReviewPending(''), isFalse);
  });

  final pending = [
    for (final tag in supportedLanguageTags)
      if (tag != 'en' && tag != 'tr') tag,
  ];

  for (final tag in pending) {
    testWidgets('note shows in its own language under the selector [$tag]', (
      t,
    ) async {
      await _pumpSettings(t, repo: repo, cue: cue, lang: tag);
      final note = find.byKey(_noteKey);
      expect(note, findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('app-language-settings')),
          matching: note,
        ),
        findsOneWidget,
      );
      final text = t.widget<Text>(note).data ?? '';
      expect(text.trim(), isNotEmpty);
      expect(text, isNot(_enText));
      // Directly under the selector.
      final selector = t.getRect(find.byKey(const Key('app-language-select')));
      final noteRect = t.getRect(note);
      expect(noteRect.top, greaterThanOrEqualTo(selector.bottom));
    });
  }

  for (final tag in const ['en', 'tr']) {
    testWidgets('note is absent for the source language [$tag]', (t) async {
      await _pumpSettings(t, repo: repo, cue: cue, lang: tag);
      expect(find.byKey(const Key('app-language-settings')), findsOneWidget);
      expect(find.byKey(_noteKey), findsNothing);
    });
  }

  for (final tag in pending) {
    testWidgets('no overflow at scale 2.0 on 320 wide [$tag]', (t) async {
      await _pumpSettings(
        t,
        repo: repo,
        cue: cue,
        lang: tag,
        scale: 2.0,
        size: const Size(320, 1800),
      );
      expect(t.takeException(), isNull);
      final note = find.byKey(_noteKey);
      expect(note, findsOneWidget);
      expect(find.byType(TranslationReviewNote), findsOneWidget);
      final card = t.getRect(find.byKey(const Key('app-language-settings')));
      final rect = t.getRect(note);
      expect(
        card.inflate(0.5).contains(rect.topLeft) &&
            card.inflate(0.5).contains(rect.bottomRight),
        isTrue,
        reason: '$tag note $rect outside card $card',
      );
    });
  }

  testWidgets('the Arabic note renders right to left', (t) async {
    await _pumpSettings(t, repo: repo, cue: cue, lang: 'ar');
    expect(t.takeException(), isNull);
    final note = find.byKey(_noteKey);
    expect(note, findsOneWidget);
    expect(Directionality.of(t.element(note)), TextDirection.rtl);
  });
}
