// "Help and feedback" row in Settings: opens the support page in the external
// browser (Turkish address for Turkish, English address otherwise). The
// launcher is injected, so no test opens a browser.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_locale.dart';
import 'package:ostinato/app/app_locale_preferences.dart';
import 'package:ostinato/app/app_message_ids.dart';
import 'package:ostinato/app/app_theme.dart';
import 'package:ostinato/app/app_theme_preferences.dart';
import 'package:ostinato/app/app_translation_catalog.dart';
import 'package:ostinato/app/content.dart';
import 'package:ostinato/app/cue_text.dart';
import 'package:ostinato/app/design/app_scope.dart';
import 'package:ostinato/app/legal_pages.dart';
import 'package:ostinato/app/screens/settings_help_row.dart';
import 'package:ostinato/app/screens/settings_screen.dart';

import 'support/localized_widget_ready.dart';

const _enLabel = 'Help and feedback';
const _trLabel = 'Yardım ve geri bildirim';
const _rowKey = Key('settings-help-feedback');
const _failedKey = Key('settings-help-feedback-failed');
final _enUri = Uri.parse('https://yulalab.com/en/support');
final _trUri = Uri.parse('https://yulalab.com/support');
final _deUri = Uri.parse('https://yulalab.com/de/support');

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
  required SupportPageLauncher launcher,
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
          child: SupportPageLauncherScope(
            launcher: launcher,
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

  test('supportPageUri: each of the 14 languages gets its own page', () {
    expect(supportPageUri('tr'), _trUri);
    expect(supportedLanguageTags, hasLength(14));
    for (final tag in supportedLanguageTags) {
      expect(
        '${supportPageUri(tag)}',
        tag == 'tr'
            ? 'https://yulalab.com/support'
            : 'https://yulalab.com/$tag/support',
      );
    }
    // A phone in a language the app does not have reads the English page.
    expect(supportPageUri(canonicalLanguageTag(const Locale('nl'))), _enUri);
  });

  for (final entry in {'en': _enUri, 'tr': _trUri, 'de': _deUri}.entries) {
    testWidgets('row is in Settings without an account and opens the page '
        '[${entry.key}]', (t) async {
      final opened = <Uri>[];
      await _pumpSettings(
        t,
        repo: repo,
        cue: cue,
        lang: entry.key,
        launcher: (uri) async {
          opened.add(uri);
          return true;
        },
      );
      final row = find.byKey(_rowKey);
      expect(row, findsOneWidget);
      // Directly after the microphone-health button.
      final mic = t.getRect(find.byKey(const Key('settings-mic-health')));
      expect(t.getRect(row).top, greaterThan(mic.bottom));
      await t.ensureVisible(row);
      await t.tap(row);
      await t.pump();
      expect(opened, [entry.value]);
      expect(find.byKey(_failedKey), findsNothing);
      expect(t.takeException(), isNull);
    });
  }

  for (final failure in {
    'returns false': (Uri _) async => false,
    'throws': (Uri _) async => throw StateError('no browser'),
  }.entries) {
    for (final lang in const ['en', 'tr']) {
      testWidgets('launcher that ${failure.key} shows the failure line '
          '[$lang]', (t) async {
        await _pumpSettings(
          t,
          repo: repo,
          cue: cue,
          lang: lang,
          launcher: failure.value,
        );
        expect(find.byKey(_failedKey), findsNothing);
        final row = find.byKey(_rowKey);
        await t.ensureVisible(row);
        await t.tap(row);
        await t.pump();
        await t.pump();
        final line = find.byKey(_failedKey);
        expect(line, findsOneWidget);
        final text = t.widget<Text>(line).data ?? '';
        expect(
          text,
          contains(
            lang == 'tr' ? 'yulalab.com/support' : 'yulalab.com/en/support',
          ),
        );
        expect(
          text,
          lang == 'tr'
              ? contains('Destek sayfası açılamadı')
              : contains('The support page could not be opened'),
        );
        expect(t.takeException(), isNull);
      });
    }
  }

  test('the row label exists in all 14 catalogs and is translated', () {
    final id = appMessageIds[(_enLabel, _trLabel)];
    expect(id, isNotNull, reason: 'label pair missing from the id table');
    final labels = <String, String>{};
    for (final tag in supportedLanguageTags) {
      final file = File('assets/l10n/$tag.json');
      final messages =
          (jsonDecode(file.readAsStringSync())
                  as Map<String, Object?>)['messages']!
              as Map<String, Object?>;
      final value = messages[id] as String?;
      expect(value, isNotNull, reason: '$tag has no label');
      expect(value!.trim(), isNotEmpty, reason: tag);
      labels[tag] = value;
    }
    expect(labels['en'], _enLabel);
    expect(labels['tr'], _trLabel);
    for (final tag in supportedLanguageTags) {
      if (tag == 'en' || tag == 'tr') continue;
      expect(labels[tag], isNot(_enLabel), reason: tag);
    }
  });

  for (final tag in supportedLanguageTags) {
    testWidgets('no overflow at scale 2.0 on 320 wide, row and failure line '
        '[$tag]', (t) async {
      await _pumpSettings(
        t,
        repo: repo,
        cue: cue,
        lang: tag,
        launcher: (_) async => false,
        scale: 2.0,
        size: const Size(320, 1800),
      );
      final row = find.byKey(_rowKey);
      expect(row, findsOneWidget);
      expect(find.byType(SettingsHelpRow), findsOneWidget);
      await t.ensureVisible(row);
      await t.tap(row);
      await t.pump();
      await t.pump();
      expect(find.byKey(_failedKey), findsOneWidget);
      expect(t.takeException(), isNull);
      final view = Rect.fromLTWH(0, 0, 320, 1800);
      for (final key in const [_rowKey, _failedKey]) {
        final rect = t.getRect(find.byKey(key));
        expect(rect.left, greaterThanOrEqualTo(view.left), reason: '$tag $key');
        expect(rect.right, lessThanOrEqualTo(view.right), reason: '$tag $key');
      }
    });
  }

  testWidgets('row label differs from English in a target language', (t) async {
    await _pumpSettings(
      t,
      repo: repo,
      cue: cue,
      lang: 'de',
      launcher: (_) async => true,
    );
    final row = find.byKey(_rowKey);
    expect(row, findsOneWidget);
    expect(find.text(_enLabel), findsNothing);
    expect(find.text(_trLabel), findsNothing);
  });
}
