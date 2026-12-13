// YENI-21: "Mikrofon sagligi". One place for the "I couldn't hear you" rescue
// hints, plus an honest look at what the app can see right now (microphone
// access, detected setup warnings). Real widget, fake probe and permission.
// No verdict, no figure, never "wrong".
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show SynchronousFuture;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_locale.dart';
import 'package:ostinato/app/app_message_ids.dart';
import 'package:ostinato/app/app_translation_catalog.dart';
import 'package:ostinato/app/content.dart';
import 'package:ostinato/app/cue_text.dart';
import 'package:ostinato/app/design/app_scope.dart';
import 'package:ostinato/app/design/ostinato_theme.dart';
import 'package:ostinato/app/practice/loop/hearing_hint.dart';
import 'package:ostinato/app/practice/loop/hearing_hint_copy.dart';
import 'package:ostinato/app/practice/setup/audio_environment.dart';
import 'package:ostinato/app/practice/setup/mic_health_copy.dart';
import 'package:ostinato/app/practice/setup/mic_health_screen.dart';
import 'package:ostinato/app/screens/settings_screen.dart';
import 'package:ostinato/app/ui_copy.dart';
import 'package:permission_handler/permission_handler.dart';

import 'support/localized_widget_ready.dart';

final class _Catalog extends LocalizationsDelegate<AppTranslations> {
  const _Catalog(this.tag);
  final String tag;
  @override
  bool isSupported(Locale locale) => true;
  @override
  Future<AppTranslations> load(Locale locale) => SynchronousFuture(
    AppTranslations.fromJson(
      locale,
      jsonDecode(File('assets/l10n/$tag.json').readAsStringSync()),
    ),
  );
  @override
  bool shouldReload(_Catalog old) => old.tag != tag;
}

final class _Probe extends AudioEnvironmentProbe {
  const _Probe(this.env);
  final AudioEnvironment env;
  @override
  Future<AudioEnvironment> read() async => env;
}

const _iso = AudioEnvironment(
  platform: 'ios',
  inputPorts: ['BuiltInMic'],
  micMode: MicMode.voiceIsolation,
);
const _btMic = AudioEnvironment(platform: 'ios', inputPorts: ['BluetoothHFP']);
const _calm = AudioEnvironment(
  platform: 'ios',
  inputPorts: ['BuiltInMic'],
  micMode: MicMode.standard,
);
const _iosOld = AudioEnvironment(platform: 'ios', inputPorts: ['BuiltInMic']);
const _android = AudioEnvironment(
  platform: 'android',
  inputPorts: ['TYPE_BUILTIN_MIC'],
);

String _in(String tag, UiCopy copy) {
  final messages =
      (jsonDecode(File('assets/l10n/$tag.json').readAsStringSync())
              as Map<String, dynamic>)['messages']
          as Map<String, dynamic>;
  return messages[appMessageIds[copy]] as String;
}

Future<void> _pump(
  WidgetTester t, {
  String tag = 'en',
  PermissionStatus? permission = PermissionStatus.granted,
  AudioEnvironment env = _calm,
  Future<bool> Function()? openSettings,
}) async {
  t.view.physicalSize = const Size(420, 4000);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  final locale = localeForLanguageTag(tag);
  await t.pumpWidget(
    MaterialApp(
      theme: ostinatoTheme(),
      locale: locale,
      supportedLocales: [locale],
      localizationsDelegates: [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        _Catalog(tag),
      ],
      home: MicrophoneHealthScreen(
        probe: _Probe(env),
        readPermission: () async => permission,
        openSettings: openSettings ?? () async => true,
      ),
    ),
  );
  await t.pump();
  await t.pump();
}

String _text(WidgetTester t, String key) =>
    t.widget<Text>(find.byKey(Key(key))).data ?? '';

Iterable<String> _allTexts(WidgetTester t) => t
    .widgetList<Text>(find.byType(Text))
    .map((w) => w.data ?? w.textSpan?.toPlainText() ?? '');

void main() {
  late ContentRepository repo;
  late CueTextResolver cues;
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    repo = await ContentRepository.load();
    cues = await CueTextResolver.load();
    await prepareRootTranslations();
  });

  group('permission', () {
    testWidgets('off: says so, has the Settings button that works', (t) async {
      var opened = 0;
      await _pump(
        t,
        permission: PermissionStatus.permanentlyDenied,
        openSettings: () async {
          opened++;
          return true;
        },
      );
      expect(_text(t, 'mic-health-permission'), HearingHintCopy.permission.$1);
      await t.tap(find.byKey(const Key('mic-health-open-settings')));
      expect(opened, 1);
    });
    testWidgets('on: says it is on, no Settings button', (t) async {
      await _pump(t);
      expect(_text(t, 'mic-health-permission'), MicHealthCopy.permissionOn.$1);
      expect(find.byKey(const Key('mic-health-open-settings')), findsNothing);
    });
    testWidgets('restricted: its own honest line, no Settings button', (
      t,
    ) async {
      await _pump(t, permission: PermissionStatus.restricted);
      expect(
        _text(t, 'mic-health-permission'),
        MicHealthCopy.permissionRestricted.$1,
      );
      expect(find.byKey(const Key('mic-health-open-settings')), findsNothing);
    });
    testWidgets('limited: does not claim "off" or "on"', (t) async {
      await _pump(t, permission: PermissionStatus.limited);
      expect(
        _text(t, 'mic-health-permission'),
        MicHealthCopy.permissionUnknown.$1,
      );
    });
    testWidgets('unreadable: does not guess', (t) async {
      await _pump(t, permission: null);
      expect(
        _text(t, 'mic-health-permission'),
        MicHealthCopy.permissionUnknown.$1,
      );
      expect(find.byKey(const Key('mic-health-open-settings')), findsNothing);
    });
  });

  group('detected setup warnings', () {
    testWidgets('Voice Isolation is listed', (t) async {
      await _pump(t, env: _iso);
      expect(
        find.byKey(const Key('mic-health-warning-voiceIsolation')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('mic-health-nothing')), findsNothing);
    });
    testWidgets('a Bluetooth microphone is listed', (t) async {
      await _pump(t, env: _btMic);
      expect(
        find.byKey(const Key('mic-health-warning-bluetoothMic')),
        findsOneWidget,
      );
    });
    testWidgets('nothing detected: says only that, lists no warning', (
      t,
    ) async {
      await _pump(t);
      expect(_text(t, 'mic-health-nothing'), MicHealthCopy.nothingDetected.$1);
      for (final w in SetupWarning.values) {
        expect(find.byKey(Key('mic-health-warning-${w.name}')), findsNothing);
      }
    });
    testWidgets('unknown environment: says it could not read, no "all fine"', (
      t,
    ) async {
      await _pump(t, env: AudioEnvironment.unknown);
      expect(find.byKey(const Key('mic-health-nothing')), findsNothing);
      expect(
        _text(t, 'mic-health-unreadable'),
        MicHealthCopy.settingsUnreadable.$1,
      );
    });
    testWidgets('Android: the Mic Mode is not read, so no "all fine" claim', (
      t,
    ) async {
      await _pump(t, env: _android);
      expect(find.byKey(const Key('mic-health-nothing')), findsNothing);
      expect(find.byKey(const Key('mic-health-unreadable')), findsNothing);
      expect(find.byKey(const Key('mic-health-tip-micMode')), findsNothing);
      expect(
        find.byKey(const Key('mic-health-tip-headsetMic')),
        findsOneWidget,
      );
    });
    testWidgets('iOS where the Mic Mode could not be read: no claim', (
      t,
    ) async {
      await _pump(t, env: _iosOld);
      expect(find.byKey(const Key('mic-health-nothing')), findsNothing);
    });
  });

  group('the rescue hints, in one place', () {
    testWidgets('every hint except permission is listed with its own text', (
      t,
    ) async {
      await _pump(t);
      for (final h in HearingHint.values) {
        if (h == HearingHint.permission) continue;
        expect(
          _text(t, 'mic-health-tip-${h.name}'),
          HearingHintCopy.forHint(h).$1,
          reason: h.name,
        );
      }
      expect(find.byKey(const Key('mic-health-tip-permission')), findsNothing);
    });
  });

  group('14 languages, no verdict', () {
    testWidgets('renders in tr, ar and en from the catalogs', (t) async {
      for (final tag in ['tr', 'ar', 'en']) {
        await _pump(t, tag: tag, env: _iso);
        expect(_text(t, 'mic-health-title'), _in(tag, MicHealthCopy.title));
        expect(
          _text(t, 'mic-health-tip-micMode'),
          _in(tag, HearingHintCopy.micMode),
          reason: tag,
        );
        expect(
          _text(t, 'mic-health-permission'),
          _in(tag, MicHealthCopy.permissionOn),
          reason: tag,
        );
        expect(t.takeException(), isNull, reason: tag);
      }
    });
    testWidgets('every language builds without an error', (t) async {
      for (final tag in supportedLanguageTags) {
        await _pump(
          t,
          tag: tag,
          env: _iso,
          permission: PermissionStatus.denied,
        );
        expect(
          find.byKey(const Key('mic-health-title')),
          findsOneWidget,
          reason: tag,
        );
        expect(t.takeException(), isNull, reason: tag);
      }
    });
    testWidgets('no "wrong" / "yanlış" on screen (en, tr)', (t) async {
      final bad = RegExp(r'wrong|yanlış', caseSensitive: false);
      for (final tag in ['en', 'tr']) {
        await _pump(
          t,
          tag: tag,
          env: _iso,
          permission: PermissionStatus.denied,
        );
        for (final s in _allTexts(t)) {
          expect(bad.hasMatch(s), isFalse, reason: '$tag: $s');
        }
      }
    });
    testWidgets('no figure on screen', (t) async {
      await _pump(t, env: _iso);
      final figure = RegExp(r'\p{Nd}|%', unicode: true);
      for (final s in _allTexts(t)) {
        expect(figure.hasMatch(s), isFalse, reason: s);
      }
    });
  });

  group('entry from Settings', () {
    testWidgets('the Settings row opens the screen', (t) async {
      // The real screen reads the system permission: answer it ("granted").
      const channel = MethodChannel('flutter.baseflow.com/permissions/methods');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async => 1);
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null),
      );
      t.view.physicalSize = const Size(420, 4000);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      await t.pumpWidget(
        ContentRepositoryScope(
          repo: repo,
          cueText: cues,
          child: MaterialApp(
            theme: ostinatoTheme(),
            locale: localeForLanguageTag('tr'),
            supportedLocales: appSupportedLocales,
            localizationsDelegates: appLocalizationsDelegates,
            home: const SettingsScreen(),
          ),
        ),
      );
      await waitForLocalizedFixture(
        t,
        languageTag: 'tr',
        anchor: find.byType(SettingsScreen),
        reason: 'tr',
      );
      final row = find.byKey(const Key('settings-mic-health'));
      await t.ensureVisible(row);
      await t.pump();
      await t.tap(row);
      await t.pumpAndSettle();
      expect(find.byType(MicrophoneHealthScreen), findsOneWidget);
      expect(_text(t, 'mic-health-title'), 'Mikrofon sağlığı');
    });
  });
}
