// OST-167 (OST-148 finding): the welcome screen's last button said "Open the
// library" even when the stage home is the root (there is no library then).
// With the stage open it shows the existing, already translated "Start"; with
// the flag closed it stays "Open the library" (nothing changes for the
// shipped build). No new string: both pairs are in the catalog.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_locale.dart';
import 'package:ostinato/app/app_message_ids.dart';
import 'package:ostinato/app/app_translation_catalog.dart';
import 'package:ostinato/app/content.dart';
import 'package:ostinato/app/cue_text.dart';
import 'package:ostinato/app/design/app_scope.dart';
import 'package:ostinato/app/onboarding_store.dart';
import 'package:ostinato/app/screens/onboarding_screen.dart';
import 'package:ostinato/app/ui_copy.dart';

import 'support/localized_widget_ready.dart';

const UiCopy _start = ('Start', 'Başlat');
const UiCopy _openLibrary = ('Open the library', 'Kütüphaneyi aç');

/// The word for "library" in each shipped language (lower case).
final Map<String, RegExp> _library = {
  'en': RegExp('library'),
  'tr': RegExp('kütüphane'),
  'ar': RegExp('مكتبة|المكتبة'),
  'de': RegExp('bibliothek'),
  'es-419': RegExp('biblioteca'),
  'fr': RegExp('bibliothèque'),
  'hi': RegExp('लाइब्रेरी'),
  'id': RegExp('perpustakaan'),
  'it': RegExp('libreria'),
  'ja': RegExp('ライブラリ'),
  'ko': RegExp('라이브러리'),
  'pl': RegExp('bibliotek'),
  'pt-BR': RegExp('biblioteca'),
  'zh-Hans': RegExp('资料库|课程库'),
};

String? _shown(String tag, UiCopy pair) {
  if (tag == 'en') return pair.$1;
  if (tag == 'tr') return pair.$2;
  final id = appMessageIds[pair];
  if (id == null) return null;
  final messages =
      (jsonDecode(File('assets/l10n/$tag.json').readAsStringSync())
              as Map<String, dynamic>)['messages']
          as Map<String, dynamic>;
  return messages[id] as String?;
}

void main() {
  setUpAll(prepareRootTranslations);
  TestWidgetsFlutterBinding.ensureInitialized();

  late ContentRepository repo;
  late CueTextResolver cueText;
  setUpAll(() async {
    repo = await ContentRepository.load();
    cueText = await CueTextResolver.load();
  });

  setUp(() {
    final b = TestWidgetsFlutterBinding.ensureInitialized();
    b.platformDispatcher.views.first.physicalSize = const Size(375, 812);
    b.platformDispatcher.views.first.devicePixelRatio = 1.0;
    addTearDown(b.platformDispatcher.views.first.resetPhysicalSize);
    addTearDown(b.platformDispatcher.views.first.resetDevicePixelRatio);
  });

  Future<void> toLastStep(WidgetTester t, {required bool stageOpen}) async {
    await t.pumpWidget(
      ContentRepositoryScope(
        repo: repo,
        cueText: cueText,
        child: MaterialApp(
          locale: const Locale('en'),
          supportedLocales: appSupportedLocales,
          localizationsDelegates: appLocalizationsDelegates,
          home: OnboardingScreen(
            repo: repo,
            store: InMemoryOnboardingStore(),
            onFinished: () {},
            stageHomeOpen: stageOpen,
          ),
        ),
      ),
    );
    await waitForLocalizedFixture(
      t,
      languageTag: 'en',
      anchor: find.byKey(const Key('onboarding-primary')),
      reason: 'onboarding',
    );
    for (var i = 0; i < 2; i++) {
      await t.tap(find.byKey(const Key('onboarding-primary')));
      await t.pump();
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));
    }
    expect(find.byKey(const Key('onboarding-sensors-title')), findsOneWidget);
  }

  String primaryLabel(WidgetTester t) => t
      .widget<Text>(
        find.descendant(
          of: find.byKey(const Key('onboarding-primary')),
          matching: find.byType(Text),
        ),
      )
      .data!;

  testWidgets('stage closed: the last button still says "Open the library"', (
    t,
  ) async {
    await toLastStep(t, stageOpen: false);
    expect(primaryLabel(t), _openLibrary.$1);
    expect(t.takeException(), isNull);
  });

  testWidgets('stage open: the last button says "Start", no library', (
    t,
  ) async {
    await toLastStep(t, stageOpen: true);
    expect(primaryLabel(t), _start.$1);
    expect(find.textContaining('library'), findsNothing);
    expect(find.textContaining('Library'), findsNothing);
    expect(t.takeException(), isNull);
  });

  test('every language is covered by the library word table', () {
    expect(_library.keys.toSet(), supportedLanguageTags.toSet());
  });

  for (final tag in supportedLanguageTags) {
    test('$tag: the stage-open label is translated and names no library', () {
      final text = _shown(tag, _start);
      expect(text, isNotNull, reason: '$tag: "Start" is missing');
      expect(text, isNotEmpty);
      expect(
        _library[tag]!.hasMatch(text!.toLowerCase()),
        isFalse,
        reason: '$tag: "$text" names the library',
      );
    });

    test('$tag: the closed-flag label is still in the catalog', () {
      expect(_shown(tag, _openLibrary), isNotNull, reason: tag);
    });
  }
}
