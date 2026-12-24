// O2-116: Settings names the version of the installed app. The number comes
// from the package through a channel; without an answer there is no line. The
// native side has its own tests (AppVersionChannelTest.kt, RunnerTests.swift).
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_locale.dart';
import 'package:ostinato/app/app_locale_preferences.dart';
import 'package:ostinato/app/app_theme_preferences.dart';
import 'package:ostinato/app/app_translation_catalog.dart';
import 'package:ostinato/app/content.dart';
import 'package:ostinato/app/cue_text.dart';
import 'package:ostinato/app/design/app_scope.dart';
import 'package:ostinato/app/screens/app_version_line.dart';
import 'package:ostinato/app/screens/settings_screen.dart';

import 'support/localized_widget_ready.dart';

const _line = Key('settings-app-version');

final class _Prefs implements AppLocalePreferences {
  @override
  Future<String?> read() async => null;
  @override
  Future<void> write(String? languageTag) async {}
}

final class _Theme implements AppThemePreferences {
  @override
  Future<AppThemePreference> read() async => AppThemePreference.system;
  @override
  Future<void> write(AppThemePreference preference) async {}
}

void _answer(Future<Object?>? Function(MethodCall call)? handler) =>
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(AppVersionLine.channel, handler);

Future<void> _pump(WidgetTester t, Locale locale, Widget child) async {
  await t.pumpWidget(
    MaterialApp(
      key: UniqueKey(),
      locale: locale,
      supportedLocales: appSupportedLocales,
      localizationsDelegates: appLocalizationsDelegates,
      home: child,
    ),
  );
  await t.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(prepareRootTranslations);
  tearDown(() => _answer(null));

  testWidgets('the installed version stands in all 14 languages', (t) async {
    final calls = <String>[];
    _answer((call) async {
      calls.add(call.method);
      return {'version': '3.4.5', 'build': '67'};
    });
    final shown = <String>{};
    for (final locale in ostinatoSupportedLocales) {
      await _pump(t, locale, const Scaffold(body: AppVersionLine()));
      final text = t.widget<Text>(find.byKey(_line)).data!;
      expect(text, contains('3.4.5 (67)'), reason: '$locale');
      shown.add(text.replaceAll(RegExp('[\u2066-\u2069]'), ''));
    }
    expect(shown, containsAll(['Version 3.4.5 (67)', 'Sürüm 3.4.5 (67)']));
    expect(calls, List.filled(14, 'read'));
  });

  for (final (what, handler)
      in <(String, Future<Object?>? Function(MethodCall)?)>[
        ('no channel', null),
        ('no answer', (_) async => null),
        ('an empty version', (_) async => {'version': '', 'build': '67'}),
        ('an error', (_) async => throw PlatformException(code: 'x')),
      ]) {
    testWidgets('$what: no line and no guess', (t) async {
      _answer(handler);
      await _pump(
        t,
        const Locale('en'),
        const Scaffold(body: AppVersionLine()),
      );
      expect(find.byKey(_line), findsNothing);
      expect(find.byType(Text), findsNothing);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('a version without a build number stands alone', (t) async {
    _answer((_) async => {'version': '3.4.5'});
    await _pump(t, const Locale('en'), const Scaffold(body: AppVersionLine()));
    expect(t.widget<Text>(find.byKey(_line)).data, contains('3.4.5'));
    expect(t.widget<Text>(find.byKey(_line)).data, isNot(contains('(')));
  });

  testWidgets('Settings has the line, and it fits at twice the text size', (
    t,
  ) async {
    _answer((_) async => {'version': '3.4.5', 'build': '67'});
    t.view.physicalSize = const Size(320, 9000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final repo = (await t.runAsync(ContentRepository.load))!;
    final cue = (await t.runAsync(CueTextResolver.load))!;
    final locale = AppLocaleController(preferences: _Prefs());
    final theme = AppThemeController(preferences: _Theme());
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
              locale: const Locale('en'),
              supportedLocales: appSupportedLocales,
              localizationsDelegates: appLocalizationsDelegates,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: const TextScaler.linear(2)),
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
    final line = t.getRect(find.byKey(_line));
    expect(line.left, greaterThanOrEqualTo(0));
    expect(line.right, lessThanOrEqualTo(320));
    expect(t.takeException(), isNull);
  });
}
