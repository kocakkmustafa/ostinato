// O2-078: the learner can delete the summaries the sitting lesson's camera part
// leaves on the phone: by hand (Settings, Camera), with "Reset lesson
// progress", and with the removal of the account data (o2_060_*: the whole
// account folder goes, `sessions.jsonl` with it).
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/account_connection.dart';
import 'package:ostinato/app/account_data_directory.dart';
import 'package:ostinato/app/app_locale.dart';
import 'package:ostinato/app/app_translation_catalog.dart';
import 'package:ostinato/app/content.dart';
import 'package:ostinato/app/cue_text.dart';
import 'package:ostinato/app/design/app_scope.dart';
import 'package:ostinato/app/design/ostinato_theme.dart';
import 'package:ostinato/app/screens/review_screen.dart';
import 'package:ostinato/app/screens/settings_copy.dart';
import 'package:ostinato/app/screens/settings_screen.dart';
import 'package:ostinato/app/session_store.dart';

import 'support/localized_widget_ready.dart';

const _a = '11111111-1111-4111-8111-111111111111';
const _b = '22222222-2222-4222-8222-222222222222';

PersistedSession _summary() => PersistedSession.fromSummary(
  disciplineId: 'guitar',
  lessonId: 'gtr-s1-m01-02',
  summary: const SessionSummary(
    elapsedSeconds: 60,
    sampleCount: 40,
    outCount: 3,
  ),
  completedAt: DateTime(2026, 12, 23),
);

void main() {
  late ContentRepository repo;
  late CueTextResolver cues;
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    repo = await ContentRepository.load();
    cues = await CueTextResolver.load();
    await prepareRootTranslations();
  });

  Future<void> boot(
    WidgetTester t,
    String tag,
    Future<void> Function(String?)? delete, {
    String? account,
  }) async {
    t.view.physicalSize = const Size(420, 6000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      ContentRepositoryScope(
        repo: repo,
        cueText: cues,
        child: AccountScope(
          connection: null,
          currentUserId: account,
          child: MaterialApp(
            theme: ostinatoTheme(),
            locale: localeForLanguageTag(tag),
            supportedLocales: appSupportedLocales,
            localizationsDelegates: appLocalizationsDelegates,
            home: SettingsScreen(deleteCameraSummaries: delete),
          ),
        ),
      ),
    );
    await waitForLocalizedFixture(
      t,
      languageTag: tag,
      anchor: find.byType(SettingsScreen),
      reason: tag,
    );
    await t.pump();
  }

  final button = find.byKey(const Key('settings-camera-delete'));
  String label(WidgetTester t, Finder f) =>
      t.widget<Text>(find.descendant(of: f, matching: find.byType(Text))).data!;

  for (final tag in supportedLanguageTags) {
    testWidgets('$tag: asks first; cancel keeps, confirm deletes once', (
      t,
    ) async {
      final asked = <String?>[];
      await boot(t, tag, (id) async => asked.add(id), account: _a);
      expect(button, findsOneWidget);
      if (tag == 'tr') {
        expect(label(t, button), SettingsCopy.cameraDelete.$2);
      } else if (tag != 'en') {
        expect(label(t, button), isNot(SettingsCopy.cameraDelete.$1));
      }
      await t.ensureVisible(button);
      await t.tap(button);
      await t.pumpAndSettle();
      final body = t
          .widget<Text>(find.byKey(const Key('camera-delete-body')))
          .data!;
      if (tag == 'en') {
        expect(body, SettingsCopy.cameraDeleteBody.$1);
      } else {
        expect(body, isNot(SettingsCopy.cameraDeleteBody.$1));
      }
      await t.tap(find.byKey(const Key('camera-delete-cancel')));
      await t.pumpAndSettle();
      expect(asked, isEmpty);

      await t.tap(button);
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('camera-delete-confirm')));
      await t.pumpAndSettle();
      expect(asked, [_a]);
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.byType(SnackBar), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('a failure is said, never "deleted"', (t) async {
    await boot(t, 'en', (_) async => throw StateError('disk'));
    await t.ensureVisible(button);
    await t.tap(button);
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('camera-delete-confirm')));
    await t.pumpAndSettle();
    expect(find.text(SettingsCopy.cameraDeleteFailed.$1), findsOneWidget);
    expect(find.text(SettingsCopy.cameraDeleteDone.$1), findsNothing);
  });

  group('the files', () {
    late Directory root;
    setUp(() => root = Directory.systemTemp.createTempSync('o2_078_'));
    tearDown(() => root.deleteSync(recursive: true));
    SessionStore store(String? id) =>
        SessionStore(directoryProvider: () async => root, accountUserId: id);

    for (final id in [_a, null]) {
      testWidgets(
        'the button itself, ${id == null ? 'signed out' : 'signed in'}: '
        'the current summaries go, the others stay',
        (t) async {
          const channel = MethodChannel('plugins.flutter.io/path_provider');
          final messenger = t.binding.defaultBinaryMessenger;
          messenger.setMockMethodCallHandler(channel, (_) async => root.path);
          addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
          final other = id == null ? _a : null;
          // Plain files: the store's queue would stay in the zone that used it
          // last, and the test would wait for ever.
          File file(String? who) =>
              File('${accountDataDirectory(root, who).path}/sessions.jsonl');
          for (final who in [id, other]) {
            file(who)
              ..parent.createSync(recursive: true)
              ..writeAsStringSync('${jsonEncode(_summary().toJson())}\n');
          }
          await boot(t, 'en', null, account: id);
          await t.ensureVisible(button);
          await t.tap(button);
          await t.pumpAndSettle();
          await t.tap(find.byKey(const Key('camera-delete-confirm')));
          final done = find.text(SettingsCopy.cameraDeleteDone.$1);
          for (var i = 0; i < 50 && done.evaluate().isEmpty; i++) {
            await t.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 20)),
            );
            await t.pump(const Duration(milliseconds: 50));
          }
          expect(done, findsOneWidget);
          expect(file(id).existsSync(), isFalse);
          expect(file(other).existsSync(), isTrue);
        },
      );
    }

    test('by hand: only the summaries of this account go', () async {
      for (final id in [_a, _b, null]) {
        await store(id).save(_summary());
      }
      final progress = File(
        '${accountDataDirectory(root, _a).path}/v1_practice_progress.v1.json',
      )..writeAsStringSync('progress');

      await store(_a).reset();
      expect(await store(_a).lastSession(), isNull);
      expect(await store(_b).lastSession(), isNotNull);
      expect(await store(null).lastSession(), isNotNull);
      expect(progress.readAsStringSync(), 'progress');

      await store(_a).reset(); // nothing there: no error
      await store(null).reset();
      expect(await store(null).lastSession(), isNull);

      await store(_a).save(_summary());
      expect(await store(_a).lastSession(), isNotNull);
    });

    test('with "Reset lesson progress": gone too, others stay', () async {
      await store(_a).save(_summary());
      await store(_b).save(_summary());
      await ProgressResetSettingCard.resetDevice(
        _a,
        directoryProvider: () async => root,
      );
      expect(await store(_a).lastSession(), isNull);
      expect(await store(_b).lastSession(), isNotNull);
    });
  });
}
