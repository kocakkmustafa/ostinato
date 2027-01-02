import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/account_data_directory.dart';
import 'package:ostinato/app/app_locale.dart';
import 'package:ostinato/app/app_message_ids.dart';
import 'package:ostinato/app/app_translation_catalog.dart';
import 'package:ostinato/app/content.dart';
import 'package:ostinato/app/crash_report/crash_report.dart';
import 'package:ostinato/app/crash_report/crash_report_copy.dart';
import 'package:ostinato/app/crash_report/crash_report_release.dart';
import 'package:ostinato/app/crash_report/crash_report_setting_card.dart';
import 'package:ostinato/app/crash_report/stored_crash_report_consent.dart';
import 'package:ostinato/app/cue_text.dart';
import 'package:ostinato/app/design/app_scope.dart';
import 'package:ostinato/app/ostinato_release_policy.dart';
import 'package:ostinato/app/screens/settings_screen.dart';

import 'support/l10n_union.dart';
import 'support/localized_widget_ready.dart';

final class _Sender implements CrashReportSender {
  final List<String> sent = [];
  @override
  Future<void> send(Uri e, Map<String, String> h, String body) async =>
      sent.add(body);
}

final class _MemoryChoice implements CrashReportChoice {
  _MemoryChoice([this.stored = false]);
  bool stored;
  bool failWrite = false;
  @override
  Future<bool> granted() async => stored;
  @override
  Future<bool> mayGrant() async => true;
  @override
  Future<void> write(bool value) async {
    if (failWrite) throw const FileSystemException('read-only');
    stored = value;
  }
}

final _stack = StackTrace.fromString(
  '#0      Foo.bar (package:ostinato/app/foo.dart:1:1)\n',
);

CrashReporter _reporter(
  _Sender sender,
  CrashReportConsent consent, {
  bool restricted = false,
}) => CrashReporter(
  consent: consent,
  isRestricted: () async => restricted,
  sender: sender,
  endpoint: Uri.parse('https://example.invalid/x'),
  appVersion: '2.0.0',
  platform: 'ios',
  deviceToken: 'a' * 32,
);

void main() {
  late Directory tmp;
  setUp(() => tmp = Directory.systemTemp.createTempSync('ost007_'));
  tearDown(() => tmp.deleteSync(recursive: true));
  File file() => File('${tmp.path}/${FileCrashReportConsent.fileName}');

  group('stored consent', () {
    test('default is no and nothing is written by reading', () async {
      final c = FileCrashReportConsent(directory: tmp);
      expect(await c.granted(), isFalse);
      expect(file().existsSync(), isFalse);
    });

    test('yes after write(true), no after write(false)', () async {
      final c = FileCrashReportConsent(directory: tmp);
      await c.write(true);
      expect(await c.granted(), isTrue);
      await c.write(false);
      expect(await c.granted(), isFalse);
      expect(File('${file().path}.tmp').existsSync(), isFalse);
    });

    test('a malformed file answers no and is not rewritten', () async {
      for (final bytes in [
        '{broken',
        '[]',
        '{"schemaVersion":2,"granted":true}',
        '{"schemaVersion":1,"granted":"yes"}',
        '{"schemaVersion":1}',
      ]) {
        file().writeAsStringSync(bytes);
        expect(
          await FileCrashReportConsent(directory: tmp).granted(),
          isFalse,
          reason: bytes,
        );
        expect(file().readAsStringSync(), bytes, reason: bytes);
      }
    });

    test('an unreadable directory answers no and never throws', () async {
      final c = FileCrashReportConsent(
        directory: Directory('${tmp.path}/missing/deeper'),
      );
      expect(await c.granted(), isFalse);
      // A path whose parent is a file cannot be read either.
      File('${tmp.path}/plain').writeAsStringSync('x');
      expect(
        await FileCrashReportConsent(
          directory: Directory('${tmp.path}/plain'),
        ).granted(),
        isFalse,
      );
    });

    test(
      'an existing but unreadable file answers no and never throws',
      () async {
        await FileCrashReportConsent(directory: tmp).write(true);
        Process.runSync('chmod', ['000', file().path]);
        addTearDown(() => Process.runSync('chmod', ['644', file().path]));
        expect(await FileCrashReportConsent(directory: tmp).granted(), isFalse);
      },
      skip:
          Platform.isWindows ||
              Process.runSync('id', ['-u']).stdout.toString().trim() == '0'
          ? 'a superuser reads a mode-000 file'
          : false,
    );

    test('the file holds only schemaVersion and granted', () async {
      await FileCrashReportConsent(directory: tmp).write(true);
      expect((jsonDecode(file().readAsStringSync()) as Map).keys.toSet(), {
        'schemaVersion',
        'granted',
      });
    });
  });

  group('reporter with the stored consent', () {
    test('nothing is sent while the choice is no', () async {
      final sender = _Sender();
      await _reporter(
        sender,
        FileCrashReportConsent(directory: tmp),
      ).report(StateError('x'), _stack);
      expect(sender.sent, isEmpty);
    });

    test('a yes on a restricted device still sends nothing', () async {
      final c = FileCrashReportConsent(directory: tmp);
      await c.write(true);
      final sender = _Sender();
      await _reporter(
        sender,
        c,
        restricted: true,
      ).report(StateError('x'), _stack);
      expect(sender.sent, isEmpty);
      await _reporter(sender, c).report(StateError('x'), _stack);
      expect(sender.sent, hasLength(1), reason: 'control: yes sends');
    });
  });

  group('release wiring', () {
    test('the iOS privacy manifest declares crash data exactly when the '
        'switch is open', () {
      final manifest = File(
        'ios/Runner/PrivacyInfo.xcprivacy',
      ).readAsStringSync();
      expect(
        manifest.contains(
          '<string>NSPrivacyCollectedDataTypeCrashData</string>',
        ),
        ostinatoCrashReportSenderConfigured,
      );
    });

    test('the flag is closed in this release', () {
      expect(ostinatoCrashReportSenderConfigured, isFalse);
    });

    test(
      'default flag (as main.dart uses it): denied and no-network',
      () async {
        final r = buildReleaseCrashReporter(
          storedConsent: _MemoryChoice(true),
          isRestricted: () async => false,
          appVersion: '2.0.0',
          platform: 'ios',
          deviceToken: 'a' * 32,
        );
        expect(await r.consent.granted(), isFalse);
        expect(r.consent, isA<DeniedCrashReportConsent>());
        expect(r.sender, isA<NoNetworkCrashReportSender>());
      },
    );

    test('flag false: consent answers no even if a yes is stored', () async {
      final r = buildReleaseCrashReporter(
        senderConfigured: false,
        storedConsent: _MemoryChoice(true),
        isRestricted: () async => false,
        appVersion: '2.0.0',
        platform: 'ios',
        deviceToken: 'a' * 32,
      );
      expect(await r.consent.granted(), isFalse);
      expect(r.consent, isA<DeniedCrashReportConsent>());
      expect(r.sender, isA<NoNetworkCrashReportSender>());
      expect(r.endpoint, Uri());
    });

    test('flag true: the stored choice is asked, by the real sender', () async {
      final choice = _MemoryChoice(true);
      final r = buildReleaseCrashReporter(
        senderConfigured: true,
        url: 'https://motion.example.invalid',
        publishableKey: 'public-test-key',
        storedConsent: choice,
        isRestricted: () async => false,
        appVersion: '2.0.0',
        platform: 'ios',
        deviceToken: 'a' * 32,
      );
      expect(r.consent, same(choice));
      expect(r.sender, isA<FunctionCrashReportSender>());
      expect(r.endpoint.host, 'motion.example.invalid');
    });
  });

  group('cleared with the account', () {
    test('account deletion removes the choice and its temp file', () async {
      const user = '7d9b2c31-4a5e-4f60-8b17-3c2d1e0f9a88';
      final account = accountDataDirectory(tmp, user);
      final choice = FileCrashReportConsent(directory: account);
      await choice.write(true);
      File(
        '${account.path}/${FileCrashReportConsent.fileName}.tmp',
      ).writeAsStringSync('{}');
      await deleteAccountData(tmp, user);
      expect(account.existsSync(), isFalse);
      expect(await choice.granted(), isFalse);
    });
  });

  group('settings row', () {
    Widget host(Widget child) => MaterialApp(
      locale: const Locale('en'),
      supportedLocales: appSupportedLocales,
      localizationsDelegates: appLocalizationsDelegates,
      home: Scaffold(body: child),
    );
    Finder row() => find.byKey(const Key('settings-crash-report'));
    Finder sw() => find.byKey(const Key('settings-crash-report-switch'));

    testWidgets('settings screen: row absent with the closed flag', (t) async {
      final repo = (await t.runAsync(ContentRepository.load))!;
      final cues = (await t.runAsync(CueTextResolver.load))!;
      t.view.physicalSize = const Size(390, 2400);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        ContentRepositoryScope(
          repo: repo,
          cueText: cues,
          child: MaterialApp(
            home: SettingsScreen(
              crashReportChoice: _MemoryChoice(true),
              crashReportRestricted: () async => false,
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(
        const SettingsScreen().crashReportRowVisible,
        ostinatoCrashReportSenderConfigured,
      );
      expect(row(), findsNothing);
    });

    testWidgets('settings screen: row present when shown and unrestricted', (
      t,
    ) async {
      final repo = (await t.runAsync(ContentRepository.load))!;
      final cues = (await t.runAsync(CueTextResolver.load))!;
      t.view.physicalSize = const Size(390, 2400);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        ContentRepositoryScope(
          repo: repo,
          cueText: cues,
          child: MaterialApp(
            home: SettingsScreen(
              crashReportRowVisible: true,
              crashReportChoice: _MemoryChoice(),
              crashReportRestricted: () async => false,
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(row(), findsOneWidget);
    });

    testWidgets('unrestricted: switch shows the stored choice, tap writes', (
      t,
    ) async {
      final choice = _MemoryChoice(true);
      await t.pumpWidget(
        host(
          CrashReportSettingCard(
            choice: choice,
            isRestricted: () async => false,
          ),
        ),
      );
      await waitForLocalizedFixture(
        t,
        languageTag: 'en',
        anchor: row(),
        reason: 'crash report row',
      );
      await t.pumpAndSettle();
      expect(t.widget<Switch>(sw()).value, isTrue);
      await t.tap(sw());
      await t.pumpAndSettle();
      expect(choice.stored, isFalse);
      expect(t.widget<Switch>(sw()).value, isFalse);
      await t.tap(sw());
      await t.pumpAndSettle();
      expect(choice.stored, isTrue);
    });

    testWidgets('a failed write shows the real stored state', (t) async {
      final choice = _MemoryChoice(false)..failWrite = true;
      await t.pumpWidget(
        host(
          CrashReportSettingCard(
            choice: choice,
            isRestricted: () async => false,
          ),
        ),
      );
      await waitForLocalizedFixture(
        t,
        languageTag: 'en',
        anchor: row(),
        reason: 'crash report row',
      );
      await t.pumpAndSettle();
      await t.tap(sw());
      await t.pumpAndSettle();
      expect(t.widget<Switch>(sw()).value, isFalse);
      expect(choice.stored, isFalse);
    });

    testWidgets('restricted device: row absent', (t) async {
      await t.pumpWidget(
        host(
          CrashReportSettingCard(
            choice: _MemoryChoice(true),
            isRestricted: () async => true,
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(row(), findsNothing);
      expect(sw(), findsNothing);
    });

    testWidgets('restricted read still pending: row hidden', (t) async {
      final never = Future<bool>.delayed(const Duration(days: 1), () => false);
      await t.pumpWidget(
        host(
          CrashReportSettingCard(
            choice: _MemoryChoice(),
            isRestricted: () => never,
          ),
        ),
      );
      await t.pump();
      expect(row(), findsNothing);
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(days: 2));
    });
  });

  group('copy in 14 languages', () {
    test('title and body are in the id table and all 14 catalogs', () {
      for (final tag in supportedLanguageTags) {
        final messages = l10nMessages(tag);
        for (final pair in CrashReportCopy.all) {
          final id = appMessageIds[pair];
          expect(id, isNotNull, reason: pair.$1);
          expect(messages[id], isA<String>(), reason: '$tag ${pair.$1}');
          expect((messages[id] as String).trim(), isNotEmpty);
        }
      }
    });

    test('the title names Yula Lab in every language', () {
      for (final tag in supportedLanguageTags) {
        final id = appMessageIds[CrashReportCopy.settingTitle];
        expect(
          l10nMessages(tag)[id] as String,
          contains('Yula Lab'),
          reason: tag,
        );
      }
    });

    test('the English body names every payload field group and no promise', () {
      final body = CrashReportCopy.settingBody.$1.toLowerCase();
      for (final word in [
        'app name and version',
        'ios or android',
        'error type',
        'file, line and function',
        'random code',
        'never saved',
        'age limit',
      ]) {
        expect(body, contains(word));
      }
      for (final banned in [
        'anonymous',
        'anonymously',
        'delete',
        'retain',
        'soon',
        'yet',
        'currently',
        'for now',
      ]) {
        expect(body.contains(banned), isFalse, reason: banned);
      }
    });
  });
}
