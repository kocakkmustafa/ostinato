// O2-096: after the server confirmed the deletion of the account, one sentence
// says so above the app, is read aloud by the screen reader and stays until it
// is closed. Nothing is said while nothing was confirmed.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motion_account/motion_account.dart';
import 'package:ostinato/app/account_deleted_notice.dart';
import 'package:ostinato/app/app_locale.dart';
import 'package:ostinato/app/app_translation_catalog.dart';
import 'package:ostinato/app/motion_account_bootstrap.dart';
import 'package:ostinato/app/practice/setup/mic_failure_text.dart';

import 'support/account_delete_fixture.dart';
import 'support/pump_until.dart';

const _done = 'Your Yula Lab account is deleted.';

final class _DiskBundle extends CachingAssetBundle {
  @override
  Future<String> loadString(String key, {bool cache = true}) async =>
      File(key).readAsStringSync();

  @override
  Future<ByteData> load(String key) async =>
      ByteData.sublistView(File(key).readAsBytesSync());
}

Future<void> _mount(
  WidgetTester tester,
  ValueNotifier<AccountDeleted?> deleted, {
  Locale locale = const Locale('en'),
  Size size = const Size(800, 600),
  double scale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final bundle = _DiskBundle();
  await tester.runAsync(
    () => AppTranslationsDelegate(bundle: bundle).load(locale),
  );
  await tester.pumpWidget(
    MediaQuery(
      data: MediaQueryData(size: size, textScaler: TextScaler.linear(scale)),
      child: Localizations(
        key: ValueKey((locale, deleted)),
        locale: locale,
        delegates: [
          AppTranslationsDelegate(bundle: bundle),
          ...appLocalizationsDelegates.skip(1),
        ],
        child: AccountDeletedNotice(
          deleted: deleted,
          child: const SizedBox(key: Key('child')),
        ),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  testWidgets('says it once, aloud, until it is closed', (tester) async {
    final deleted = ValueNotifier<AccountDeleted?>(null);
    addTearDown(deleted.dispose);
    await _mount(tester, deleted);
    expect(find.byType(TextButton), findsNothing);

    deleted.value = AccountDeleted.done;
    await tester.pump();
    expect(find.text(_done), findsOneWidget);
    expect(
      find.ancestor(
        of: find.text(_done),
        matching: find.byWidgetPredicate(
          (w) => w is Semantics && w.properties.liveRegion == true,
        ),
      ),
      findsOneWidget,
    );
    await tester.pump(const Duration(minutes: 5));
    expect(find.text(_done), findsOneWidget, reason: 'no timer hides it');

    await tester.tap(find.text('Close'));
    await tester.pump();
    expect(find.text(_done), findsNothing);
    expect(deleted.value, isNull);
    expect(find.byKey(const Key('child')), findsOneWidget);
  });

  testWidgets('files still on the device: the shared sentence says so', (
    tester,
  ) async {
    final deleted = ValueNotifier<AccountDeleted?>(
      AccountDeleted.localFilesPending,
    );
    addTearDown(deleted.dispose);
    await _mount(tester, deleted);
    final shared = MotionAccountLocalizations.of(
      tester.element(find.byType(TextButton)),
    ).text(MotionAccountString.cleanupPending);
    expect(find.text(shared), findsOneWidget);
    expect(find.text(_done), findsNothing);
  });

  testWidgets('every language, narrow screen, double text size: fits', (
    tester,
  ) async {
    for (final value in AccountDeleted.values) {
      final deleted = ValueNotifier<AccountDeleted?>(value);
      addTearDown(deleted.dispose);
      for (final locale in appSupportedLocales) {
        await _mount(
          tester,
          deleted,
          locale: locale,
          size: const Size(320, 640),
          scale: 2,
        );
        expect(tester.takeException(), isNull, reason: '$locale $value');
        expect(find.byType(TextButton), findsOneWidget, reason: '$locale');
        if (value == AccountDeleted.done && locale.languageCode != 'en') {
          expect(find.text(_done), findsNothing, reason: '$locale');
        }
      }
    }
  });

  for (final filesFail in [false, true]) {
    test(
      filesFail
          ? 'confirmed, files stay: reported as pending'
          : 'confirmed and cleaned: reported as done',
      () async {
        final h = await AccountDeleteFixture.create();
        addTearDown(h.close);
        final said = <bool>[];
        final deletion = h
            .pageClient(
              onDeleted: ({required localFilesPending}) =>
                  said.add(localFilesPending),
            )
            .deleteCommonAccount(
              afterRemoteDelete: (_) async {
                expect(said, isEmpty, reason: 'nothing said before the end');
                if (filesFail) throw const FileSystemException('held');
              },
            );
        if (filesFail) {
          await expectLater(deletion, throwsA(isA<MotionLocalCleanupPending>()));
        } else {
          await deletion;
        }
        expect(said, [filesFail]);
      },
    );
  }

  test('refused by the server: nothing is said', () async {
    final h = await AccountDeleteFixture.create();
    addTearDown(h.close);
    h.transport.receiptStatus = 500;
    final said = <bool>[];
    await expectLater(
      h
          .pageClient(
            onDeleted: ({required localFilesPending}) =>
                said.add(localFilesPending),
          )
          .deleteCommonAccount(afterRemoteDelete: (_) async {}),
      throwsA(anything),
    );
    expect(said, isEmpty);
  });

  testWidgets('the account page of the app reports it', (tester) async {
    final h = (await tester.runAsync(AccountDeleteFixture.create))!;
    final connection = (await tester.runAsync(
      () async => bindMotionAccountRuntime(
        h.runtime,
        deletionCoordinator: h.coordinator,
        clearLocalData: (_) async {},
      ),
    ))!;
    try {
      await tester.pumpWidget(
        MaterialApp(home: Builder(builder: connection.pageBuilder)),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete Yula Lab account'));
      await tester.pumpAndSettle();
      expect(connection.accountDeleted!.value, isNull);
      await tester.tap(find.widgetWithText(FilledButton, 'Delete account'));
      await tester.pump();
      await pumpUntilTrue(
        tester,
        () => connection.accountDeleted!.value != null,
        'the confirmed deletion reaching the notice',
      );
      expect(connection.accountDeleted!.value, AccountDeleted.done);
      // Signing in again: the sentence was about the account that is gone.
      h.transport.signInUserId = bobUuid;
      h.transport.signInAccessToken = 'B-session1';
      await tester.runAsync(
        () => h.client.auth.signInWithPassword(
          email: 'b@example.invalid',
          password: 'fixture-only',
        ),
      );
      await pumpUntilTrue(
        tester,
        () => connection.accountDeleted!.value == null,
        'the notice going away with the new sign-in',
      );
    } finally {
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(() async {
        h.ownership.dispose();
        connection.disposeBinding!();
        await h.close(runtimeAlreadyDisposed: true);
      });
    }
  });

  testWidgets('a microphone that did not open: no other app is blamed', (
    tester,
  ) async {
    late BuildContext context;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (c) {
            context = c;
            return const SizedBox();
          },
        ),
      ),
    );
    for (final code in [null, 'busy', 'stream_ended', 'anything']) {
      expect(
        micFailureText(context, code),
        'The microphone could not be opened, or it stopped. Try again.',
      );
    }
    expect(
      micFailureText(context, 'input_changed'),
      contains('the sound input changed'),
    );
  });
}
