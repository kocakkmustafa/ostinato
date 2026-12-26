// O2-078: the learner can delete the summaries the sitting lesson's camera part
// leaves on the phone: by hand (Settings, Camera), with "Reset lesson
// progress", with the removal of the account data at a sign-out and with the
// deletion of the account. They live in a folder of their own, which is kept
// out of the device backup.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/account_connection.dart';
import 'package:ostinato/app/account_data_directory.dart';
import 'package:ostinato/app/account_removal/account_removal.dart';
import 'package:ostinato/app/account_removal/removal_receipt.dart';
import 'package:ostinato/app/app_locale.dart';
import 'package:ostinato/app/app_translation_catalog.dart';
import 'package:ostinato/app/content.dart';
import 'package:ostinato/app/cue_text.dart';
import 'package:ostinato/app/design/app_scope.dart';
import 'package:ostinato/app/app_theme.dart';
import 'package:ostinato/app/design/ostinato_theme.dart';
import 'package:ostinato/app/design/ostinato_tokens.dart';
import 'package:ostinato/app/screens/review_screen.dart';
import 'package:ostinato/app/screens/settings_copy.dart';
import 'package:ostinato/app/screens/settings_screen.dart';
import 'package:ostinato/app/session_store.dart';

import 'support/localized_widget_ready.dart';

const _a = '11111111-1111-4111-8111-111111111111';
const _b = '22222222-2222-4222-8222-222222222222';
const _a2 = '33333333-3333-4333-8333-333333333333';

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

/// Android's largest text: small text doubles, larger text grows less. After
/// Android's table for 2.0, from memory; the desk's picture of the button fits
/// it (14 becomes 26). Above 30 it is only roughly right.
class _AndroidLargest extends TextScaler {
  const _AndroidLargest();
  static const _from = [0.0, 8.0, 10.0, 12.0, 14.0, 18.0, 20.0, 24.0, 30.0];
  static const _to = [0.0, 16.0, 20.0, 24.0, 26.0, 30.0, 34.0, 36.0, 38.0];

  @override
  double scale(double size) {
    for (var i = 1; i < _from.length; i++) {
      if (size <= _from[i]) {
        final part = (size - _from[i - 1]) / (_from[i] - _from[i - 1]);
        return _to[i - 1] + part * (_to[i] - _to[i - 1]);
      }
    }
    return size + 8;
  }

  @override
  double get textScaleFactor => 2;
}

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
    TextScaler? scaler,
    double width = 420,
  }) async {
    t.view.physicalSize = Size(width, scaler == null ? 6000 : 16000);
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
            // With a text size, the theme of the app itself.
            theme: scaler == null ? ostinatoTheme() : OstinatoThemes.light,
            builder: scaler == null
                ? null
                : (context, child) {
                    final media = MediaQuery.of(
                      context,
                    ).copyWith(textScaler: scaler);
                    return MediaQuery(
                      data: media,
                      child: Theme(
                        data: OstinatoThemes.accessible(
                          Theme.of(context),
                          media,
                        ),
                        child: child!,
                      ),
                    );
                  },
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

  // Every language: the longest (Italian) and the one the desk saw (English)
  // are both in, whatever a later wording makes the longest.
  for (final tag in supportedLanguageTags) {
    for (final (name, scaler) in const [
      ('Android', _AndroidLargest() as TextScaler),
      ('twice', TextScaler.linear(2)),
      ('iPhone', TextScaler.linear(3.1)),
    ]) {
      testWidgets('$tag, largest text ($name): the delete buttons keep their '
          'words off the outline', (t) async {
        await boot(t, tag, null, scaler: scaler, width: 360);
        for (final f in [
          button,
          find.byKey(const Key('settings-progress-reset')),
        ]) {
          final outline = t.getRect(
            find.descendant(of: f, matching: find.byType(Material)),
          );
          final words = t.getRect(
            find.descendant(of: f, matching: find.byType(RichText)),
          );
          expect(words.top - outline.top, greaterThanOrEqualTo(8));
          expect(outline.bottom - words.bottom, greaterThanOrEqualTo(8));
          expect(words.left - outline.left, greaterThanOrEqualTo(8));
          expect(outline.right - words.right, greaterThanOrEqualTo(8));
          final shape =
              t
                      .widget<Material>(
                        find.descendant(of: f, matching: find.byType(Material)),
                      )
                      .shape!
                  as RoundedRectangleBorder;
          expect(
            shape.borderRadius.resolve(TextDirection.ltr).topLeft.x,
            lessThanOrEqualTo(OstinatoRadius.xl),
            reason: 'ends as round as the button is high cut the first line',
          );
        }
        expect(t.takeException(), isNull);
      });
    }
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
              File('${root.path}/camera_summaries/${who ?? 'local'}.jsonl');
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

    List<String> files() => [
      for (final entry in root.listSync(recursive: true))
        if (entry is File) entry.path.substring(root.path.length + 1),
    ]..sort();
    String line(String lesson) =>
        jsonEncode(_summary().toJson()..['lessonId'] = lesson);

    test('an older file in the account folder is taken in', () async {
      final old = File('${accountDataDirectory(root, _a).path}/sessions.jsonl')
        ..parent.createSync(recursive: true)
        ..writeAsStringSync(line('old'));
      expect((await store(_a).lastSession())!.lessonId, 'old');
      expect(files(), ['camera_summaries/$_a.jsonl']);

      old.writeAsStringSync(line('older'));
      expect((await store(_a).lastSession())!.lessonId, 'old');
      expect(files(), ['camera_summaries/$_a.jsonl']);
      await store(_a).reset();
      expect(files(), isEmpty);
    });

    test('with the account: its own go, the others stay', () async {
      for (final id in [_a, _b, null]) {
        await store(id).save(_summary());
      }
      expect(await localAccountIds(root), [_a, _b]);
      await deleteAccountData(root, _a);
      expect(files(), [
        'camera_summaries/$_b.jsonl',
        'camera_summaries/local.jsonl',
      ]);
      await expectLater(store(_a).save(_summary()), throwsStateError);
      expect(await localAccountIds(root), [_b]);
    });

    for (final failed in [false, true]) {
      test(
        'sign-out with removal, ${failed ? 'failed: back' : 'gone'}',
        () async {
          for (final id in [_a2, _b, null]) {
            await store(id).save(_summary());
          }
          final removal = AccountRemoval(
            root: root,
            receipts: RemovalReceipts(),
            sweepRecordings: () async {},
          );
          final done = removal.signOutAndRemove(
            accountUserId: _a2,
            sameSession: () => failed,
            signOut: () async {
              // Set aside with the account folder, so one start can finish it.
              expect(
                files(),
                contains('accounts/$_a2.removing-1/sessions.jsonl'),
              );
              expect(files(), isNot(contains('camera_summaries/$_a2.jsonl')));
              if (failed) throw const SocketException('offline');
            },
          );
          await (failed
              ? expectLater(done, throwsA(isA<SocketException>()))
              : done);
          expect(files(), [
            'camera_summaries/$_b.jsonl',
            if (failed) 'camera_summaries/$_a2.jsonl',
            'camera_summaries/local.jsonl',
          ]);
        },
      );
    }

    // The copies of damaged files are of no use on another phone.
    const name = 'v1_practice_progress.v1.json.corrupt-2026-12-03';
    String copy(String who) => 'device_only/damaged/$who/$name';
    void seedCopies(Iterable<String?> ids) {
      for (final id in ids) {
        File('${accountDataDirectory(root, id).path}/$name')
          ..parent.createSync(recursive: true)
          ..writeAsStringSync('$id');
      }
    }

    // O2-087: with a copy goes the mark that no screen has told of it yet.
    const markName = 'v1_practice_progress.v1.json.untold';
    String mark(String who) => 'device_only/damaged/$who/$markName';
    void seedMarks(Iterable<String> ids) {
      for (final id in ids) {
        File('${root.path}/${mark(id)}').createSync(recursive: true);
      }
    }

    test(
      'damaged copies of an older build leave the backup at the start',
      () async {
        seedCopies([_b, null]);
        await settleDamagedCopies(root);
        expect(files(), [copy(_b), copy('local')]);
        expect(File('${root.path}/${copy(_b)}').readAsStringSync(), _b);
        await settleDamagedCopies(root); // nothing left to do
        expect(files(), [copy(_b), copy('local')]);
        await settleDamagedCopies(Directory('${root.path}/none')); // no error
      },
    );

    // O2-116: nothing may wait for the summaries to be asked for.
    test('summaries of an older build leave the backup at the start', () async {
      for (final id in [_b, null]) {
        File('${accountDataDirectory(root, id).path}/sessions.jsonl')
          ..parent.createSync(recursive: true)
          ..writeAsStringSync(line('$id'));
      }
      final moved = [
        'camera_summaries/$_b.jsonl',
        'camera_summaries/local.jsonl',
      ];
      await settleDamagedCopies(root);
      expect(files(), moved);
      expect((await store(_b).lastSession())!.lessonId, _b);
      expect((await store(null).lastSession())!.lessonId, 'null');
      await settleDamagedCopies(root); // nothing left to do
      expect(files(), moved);
      expect(await localAccountIds(root), [_b]);
    });

    test('summaries that cannot be moved hold nothing back', () async {
      seedCopies([_b]);
      File('${accountDataDirectory(root, _b).path}/sessions.jsonl')
        ..parent.createSync(recursive: true)
        ..writeAsStringSync(line('old'));
      // A plain file stands where the folder of the summaries has to be.
      File('${root.path}/camera_summaries').writeAsStringSync('x');
      await settleDamagedCopies(root);
      expect(files(), [
        'accounts/$_b/sessions.jsonl',
        'camera_summaries',
        copy(_b),
      ]);
    });

    test('one account that fails does not hold the others back', () async {
      seedCopies([_a, _b, null]);
      // A plain file stands where the folder of the first account has to be.
      File('${root.path}/device_only/damaged/$_a')
        ..parent.createSync(recursive: true)
        ..writeAsStringSync('x');
      await settleDamagedCopies(root);
      expect(files(), [
        'accounts/$_a/$name',
        'device_only/damaged/$_a',
        copy(_b),
        copy('local'),
      ]);
    });

    test('a copy never takes the place of another one', () async {
      seedCopies([null]);
      await settleDamagedCopies(root);
      seedCopies([_b]);
      File('${root.path}/$name').writeAsStringSync('second');
      await settleDamagedCopies(root);
      expect(files(), [copy(_b), copy('local'), '${copy('local')}-2']);
      expect(File('${root.path}/${copy('local')}').readAsStringSync(), 'null');
      expect(
        File('${root.path}/${copy('local')}-2').readAsStringSync(),
        'second',
      );
    });

    test('damaged copies go with their account, the others stay', () async {
      const gone = '44444444-4444-4444-8444-444444444444';
      seedCopies([gone, _b, null]);
      await settleDamagedCopies(root);
      seedMarks([gone, _b]);
      await deleteAccountData(root, gone);
      expect(files(), [copy(_b), mark(_b), copy('local')]);
    });

    for (final failed in [false, true]) {
      test(
        'damaged copies at a sign-out with removal, failed: $failed',
        () async {
          const id = '55555555-5555-4555-8555-555555555555';
          seedCopies([id, _b]);
          await settleDamagedCopies(root);
          seedMarks([id, _b]);
          final done =
              AccountRemoval(
                root: root,
                receipts: RemovalReceipts(),
                sweepRecordings: () async {},
              ).signOutAndRemove(
                accountUserId: id,
                sameSession: () => failed,
                signOut: () async {
                  expect(files(), [
                    'accounts/$id.removing-1/$name',
                    'accounts/$id.removing-1/$markName',
                    copy(_b),
                    mark(_b),
                  ]);
                  if (failed) throw const SocketException('offline');
                },
              );
          await (failed
              ? expectLater(done, throwsA(isA<SocketException>()))
              : done);
          expect(files(), [
            copy(_b),
            mark(_b),
            if (failed) ...[copy(id), mark(id)],
          ]);
        },
      );
    }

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
