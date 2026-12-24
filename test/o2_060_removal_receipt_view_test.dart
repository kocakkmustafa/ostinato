// O2-060: what the person sees: the question at a sign-out, the receipt after a
// removal, and the words for a password the server did not change.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:motion_account/motion_account.dart';
import 'package:ostinato/app/account_ownership_epoch.dart';
import 'package:ostinato/app/account_removal/account_removal.dart';
import 'package:ostinato/app/account_removal/account_removal_copy.dart';
import 'package:ostinato/app/account_removal/removal_receipt.dart';
import 'package:ostinato/app/account_removal/removal_receipt_view.dart';
import 'package:ostinato/app/app_locale_preferences.dart';
import 'package:ostinato/app/app_theme.dart';
import 'package:ostinato/app/motion_account_bootstrap.dart';
import 'package:ostinato/app/ostinato_identity_gate.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'support/account_delete_fixture.dart';
import 'support/localized_widget_ready.dart';
import 'support/pump_until.dart';

Finder _copy((String, String) copy) => find.text(copy.$1);

const _backMessage = JSONMethodCodec();

Future<void> _back(WidgetTester t) async {
  await t.binding.defaultBinaryMessenger.handlePlatformMessage(
    'flutter/navigation',
    _backMessage.encodeMethodCall(const MethodCall('popRoute')),
    (_) {},
  );
  await t.pump();
}

/// The back gesture of newer Android versions, from its start to its end.
Future<void> _gesture(WidgetTester t) async {
  for (final call in [
    const MethodCall('startBackGesture', <String, Object?>{
      'touchOffset': <double>[5, 300],
      'progress': 0.0,
      'swipeEdge': 0,
    }),
    const MethodCall('commitBackGesture'),
  ]) {
    await t.binding.defaultBinaryMessenger.handlePlatformMessage(
      'flutter/backgesture',
      const StandardMethodCodec().encodeMethodCall(call),
      (_) {},
    );
  }
}

RemovalReceipts _receipts(WidgetTester t) {
  final receipts = RemovalReceipts(
    // The clock may give UTC; the receipt shows the day and time of the phone.
    now: () => DateTime(2026, 12, 23, 14, 5).toUtc(),
  );
  addTearDown(receipts.dispose);
  return receipts;
}

final class _English implements AppLocalePreferences {
  const _English();
  @override
  Future<String?> read() async => 'en';
  @override
  Future<void> write(String? languageTag) async {}
}

/// The order of main.dart: nothing of the gate or the receipt is built outside
/// the locale host, which gives them texts and a reading direction.
Widget _inLocale(Widget child) =>
    AppLocaleHost(preferences: const _English(), child: child);

/// Closes the page and lets the deadlines of its server calls end.
Future<void> _leave(WidgetTester t) async {
  await t.pumpWidget(const SizedBox());
  await t.pump(const Duration(seconds: 21));
}

/// The host as in the app: above the MaterialApp of the pages.
Future<void> _pumpHost(WidgetTester t, RemovalReceipts receipts) async {
  await t.pumpWidget(
    MediaQuery(
      data: const MediaQueryData(size: Size(800, 600)),
      child: _inLocale(
        RemovalReceiptHost(
          receipts: receipts,
          child: MaterialApp(
            theme: OstinatoThemes.light,
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () => Navigator.of(context).push<void>(
                    MaterialPageRoute(builder: (_) => const Text('page two')),
                  ),
                  child: const Text('page one'),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  // The locale is published after its preference was read.
  await t.pump();
  await t.pump();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(prepareRootTranslations);

  group('receipt', () {
    testWidgets('of a deletion: what, when, what stays, how to come back', (
      t,
    ) async {
      final receipts = _receipts(t);
      await _pumpHost(t, receipts);
      expect(find.byKey(const Key('removal-receipt')), findsNothing);
      receipts.add(
        RemovalKind.accountDeleted,
        finished: true,
        accountUserId: aliceUuid,
      );
      await t.pumpAndSettle();
      expect(_copy(AccountRemovalCopy.deletedTitle), findsOneWidget);
      expect(
        find.textContaining(
          RegExp(r'^Removed from this phone: Dec 23, 2026 2:05\sPM$'),
        ),
        findsOneWidget,
      );
      expect(
        find.text('Receipt number: ${deletionReceiptNumber(aliceUuid)}'),
        findsOneWidget,
      );
      for (final copy in [
        AccountRemovalCopy.deletedWhat,
        AccountRemovalCopy.stays,
        AccountRemovalCopy.deletedReturn,
        AccountRemovalCopy.deletedSubscription,
        AccountRemovalCopy.numberUse,
      ]) {
        expect(_copy(copy), findsOneWidget);
      }
      expect(_copy(AccountRemovalCopy.unfinished), findsNothing);

      Map<Object?, Object?>? clipboard;
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            clipboard = call.arguments as Map<Object?, Object?>;
          }
          return null;
        },
      );
      addTearDown(
        () => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      final copy = find.byKey(const Key('removal-receipt-copy'));
      await t.ensureVisible(copy);
      await t.tap(copy);
      await t.pumpAndSettle();
      expect(_copy(AccountRemovalCopy.copied), findsOneWidget);
      final text = clipboard!['text']! as String;
      expect(text, contains(deletionReceiptNumber(aliceUuid)));
      expect(text, contains(AccountRemovalCopy.deletedReturn.$1));
      expect(text, isNot(contains(aliceUuid)));
      expect(text, isNot(contains('@')));

      final close = find.byKey(const Key('removal-receipt-close'));
      await t.ensureVisible(close);
      await t.tap(close);
      await t.pumpAndSettle();
      expect(find.byKey(const Key('removal-receipt')), findsNothing);
      expect(find.text('page one'), findsOneWidget);
    });

    testWidgets('of a sign-out; unfinished; copying fails', (t) async {
      final receipts = _receipts(t);
      await _pumpHost(t, receipts);
      receipts.add(
        RemovalKind.signedOut,
        accountUserId: aliceUuid,
        finished: false,
      );
      await t.pumpAndSettle();
      expect(_copy(AccountRemovalCopy.removedTitle), findsOneWidget);
      expect(_copy(AccountRemovalCopy.unfinished), findsOneWidget);
      expect(_copy(AccountRemovalCopy.removedReturn), findsOneWidget);
      expect(find.textContaining('Receipt number'), findsNothing);
      expect(find.textContaining('Dec 23'), findsNothing);
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async => call.method == 'Clipboard.setData'
            ? throw PlatformException(code: 'none')
            : null,
      );
      final copy = find.byKey(const Key('removal-receipt-copy'));
      await t.ensureVisible(copy);
      await t.tap(copy);
      await t.pumpAndSettle();
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      );
      expect(_copy(AccountRemovalCopy.copyFailed), findsOneWidget);
    });

    testWidgets('back closes the receipt first, then the page', (t) async {
      final receipts = _receipts(t);
      await _pumpHost(t, receipts);
      await t.tap(find.text('page one'));
      await t.pumpAndSettle();
      receipts
        ..add(RemovalKind.signedOut, accountUserId: aliceUuid, finished: true)
        ..add(
          RemovalKind.accountDeleted,
          finished: true,
          accountUserId: bobUuid,
        );
      await t.pumpAndSettle();
      expect(_copy(AccountRemovalCopy.removedTitle), findsOneWidget);
      await _back(t);
      expect(_copy(AccountRemovalCopy.deletedTitle), findsOneWidget);
      await _back(t);
      await t.pumpAndSettle();
      expect(find.byKey(const Key('removal-receipt')), findsNothing);
      expect(find.text('page two'), findsOneWidget);
      await _back(t);
      await t.pumpAndSettle();
      expect(find.text('page one'), findsOneWidget);
    });

    testWidgets('Android asks the app about back while a receipt is open', (
      t,
    ) async {
      final asks = <Object?>[];
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'SystemNavigator.setFrameworkHandlesBack') {
            asks.add(call.arguments);
          }
          return null;
        },
      );
      addTearDown(
        () => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      final receipts = _receipts(t);
      await _pumpHost(t, receipts);
      asks.clear();
      receipts.add(
        RemovalKind.signedOut,
        accountUserId: aliceUuid,
        finished: true,
      );
      await t.pumpAndSettle();
      expect(asks, isNotEmpty);
      expect(asks.last, isTrue);

      await _gesture(t);
      await t.pumpAndSettle();
      expect(receipts.value, isNull);
      expect(find.text('page one'), findsOneWidget);
    }, variant: TargetPlatformVariant.only(TargetPlatform.android));

    testWidgets('a back gesture leaves the page below open', (t) async {
      final receipts = _receipts(t);
      await _pumpHost(t, receipts);
      await t.tap(find.text('page one'));
      await t.pumpAndSettle();
      receipts.add(
        RemovalKind.signedOut,
        accountUserId: aliceUuid,
        finished: true,
      );
      await t.pumpAndSettle();
      await _gesture(t);
      await t.pumpAndSettle();
      expect(receipts.value, isNull);
      expect(find.text('page two'), findsOneWidget);
      // Without a receipt the page has its own gesture again.
      await _gesture(t);
      await t.pumpAndSettle();
      expect(find.text('page two'), findsNothing);
      expect(find.text('page one'), findsOneWidget);
    }, variant: TargetPlatformVariant.only(TargetPlatform.android));

    testWidgets('a receipt that waits before the first frame asks too', (
      t,
    ) async {
      final asks = <Object?>[];
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'SystemNavigator.setFrameworkHandlesBack') {
            asks.add(call.arguments);
          }
          return null;
        },
      );
      addTearDown(
        () => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      final receipts = _receipts(t)
        ..add(RemovalKind.signedOut, accountUserId: aliceUuid, finished: true);
      await _pumpHost(t, receipts);
      await t.pumpAndSettle();
      expect(asks.last, isTrue);
    }, variant: TargetPlatformVariant.only(TargetPlatform.android));

    testWidgets('after closing, a keyboard works on the page again', (t) async {
      final receipts = _receipts(t);
      await _pumpHost(t, receipts);
      receipts.add(
        RemovalKind.signedOut,
        accountUserId: aliceUuid,
        finished: true,
      );
      await t.pumpAndSettle();
      receipts.dismiss();
      await t.pumpAndSettle();
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.sendKeyEvent(LogicalKeyboardKey.enter);
      await t.pumpAndSettle();
      expect(find.text('page two'), findsOneWidget);
    });

    testWidgets('a keyboard reaches both buttons', (t) async {
      final receipts = _receipts(t);
      await _pumpHost(t, receipts);
      receipts.add(
        RemovalKind.signedOut,
        accountUserId: aliceUuid,
        finished: true,
      );
      await t.pumpAndSettle();
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.pumpAndSettle();
      await t.sendKeyEvent(LogicalKeyboardKey.enter);
      await t.pumpAndSettle();
      expect(receipts.value, isNull);
    });

    testWidgets('new receipts of a new start are followed', (t) async {
      final old = _receipts(t);
      final receipts = _receipts(t);
      await _pumpHost(t, old);
      await _pumpHost(t, receipts);
      old.add(RemovalKind.signedOut, accountUserId: aliceUuid, finished: true);
      await t.pump();
      expect(find.byKey(const Key('removal-receipt')), findsNothing);
      receipts.add(
        RemovalKind.signedOut,
        accountUserId: aliceUuid,
        finished: true,
      );
      await t.pump();
      expect(find.byKey(const Key('removal-receipt')), findsOneWidget);
    });
  });

  group('account page', () {
    late AccountDeleteFixture h;
    late RemovalReceipts receipts;
    late AccountRemoval removal;

    Future<Widget> page(WidgetTester t, {bool sync = false}) async {
      h = (await t.runAsync(AccountDeleteFixture.create))!;
      await t.runAsync(h.seedFiles);
      receipts = _receipts(t);
      removal = AccountRemoval(
        root: h.root,
        receipts: receipts,
        sweepRecordings: () async {},
      );
      // The production page over the fixture's runtime.
      final connection = bindMotionAccountRuntime(
        h.runtime,
        clearLocalData: h.clearLocal,
        deletionCoordinator: AccountDeletionCoordinator.forRoot(h.root),
        progressSyncAvailable: sync,
        removal: removal,
      );
      expect(connection.removalReceipts, same(receipts));
      addTearDown(() async {
        removal.dispose();
        connection.identityBoundary is AccountOwnershipEpoch
            ? (connection.identityBoundary! as AccountOwnershipEpoch).dispose()
            : null;
        await t.binding.runAsync(h.close);
      });
      return _inLocale(
        OstinatoIdentityGate(
          runtime: h.runtime,
          removalReceipts: receipts,
          child: MaterialApp(home: Builder(builder: connection.pageBuilder)),
        ),
      );
    }

    Future<void> tapSignOut(WidgetTester t) async {
      final button = find.widgetWithText(OutlinedButton, 'Sign out');
      await pumpUntilTrue(
        t,
        () => button.evaluate().isNotEmpty,
        'the account page',
      );
      await t.ensureVisible(button);
      await t.tap(button);
      await pumpUntilTrue(
        t,
        () => _copy(AccountRemovalCopy.askTitle).evaluate().isNotEmpty,
        'the question',
      );
      await t.pump(const Duration(milliseconds: 400));
    }

    testWidgets('asks, removes, and shows the receipt', (t) async {
      await t.pumpWidget(await page(t));
      await tapSignOut(t);
      expect(_copy(AccountRemovalCopy.askHistory), findsOneWidget);
      await t.tap(find.byKey(const Key('sign-out-cancel')));
      await t.pump(const Duration(milliseconds: 400));
      expect(h.runtime.userId.value, aliceUuid);

      await tapSignOut(t);
      await t.tap(find.byKey(const Key('sign-out-remove')));
      await pumpUntilTrue(
        t,
        () => _copy(AccountRemovalCopy.removedTitle).evaluate().isNotEmpty,
        'the receipt',
      );
      expect(h.runtime.userId.value, isNull);
      final left = h.root
          .listSync(recursive: true)
          .map((entry) => entry.path)
          .toList();
      expect(left.where((path) => path.contains(aliceUuid)), isEmpty);
      expect(left.where((path) => path.contains(bobUuid)), hasLength(2));
      expect(File('${h.root.path}/guest.txt').existsSync(), isTrue);
      await _leave(t);
    });

    testWidgets('keeps the data when asked; other words with sync', (t) async {
      await t.pumpWidget(await page(t, sync: true));
      await tapSignOut(t);
      expect(_copy(AccountRemovalCopy.askHistorySync), findsOneWidget);
      expect(_copy(AccountRemovalCopy.askHistory), findsNothing);
      await t.tap(find.byKey(const Key('sign-out-keep')));
      await pumpUntilTrue(
        t,
        () => h.runtime.userId.value == null,
        'the sign-out',
      );
      expect(receipts.value, isNull);
      expect(
        File('${h.root.path}/accounts/$aliceUuid/sentinel.txt').existsSync(),
        isTrue,
      );
      await _leave(t);
    });
  });

  group('new password', () {
    /// The page the reset link opens, over a server that wants [code].
    Future<SupabaseClient> open(WidgetTester t, String code) async {
      final client = SupabaseClient(
        'https://motion.example.invalid',
        'public-test-key',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
        httpClient: MockClient((request) async {
          final change = request.method == 'PUT';
          return http.Response(
            jsonEncode(
              change
                  ? {'code': code, 'message': 'server words'}
                  : <String, Object>{},
            ),
            change ? 400 : 200,
            headers: {
              'content-type': 'application/json',
              'x-supabase-api-version': '2024-01-01',
            },
          );
        }),
      );
      await t.runAsync(
        () => client.auth.setInitialSession(
          jsonEncode({
            'access_token': 'a' * 32,
            'token_type': 'bearer',
            'user': {
              'id': aliceUuid,
              'aud': 'authenticated',
              'created_at': '2026-09-24T00:00:00Z',
              'app_metadata': <String, Object>{},
            },
          }),
        ),
      );
      final runtime = MotionAccountRuntime.forTesting(
        client: client,
        app: MotionApp.ostinato,
        onDeletedAccount: (_) async {},
      );
      final root = (await t.runAsync(
        () => Directory.systemTemp.createTemp('ostinato-password-'),
      ))!;
      final connection = bindMotionAccountRuntime(
        runtime,
        parentalConsentEnabled: false,
        clearLocalData: (_) async {},
        deletionCoordinator: AccountDeletionCoordinator.forRoot(root),
      );
      addTearDown(() async {
        connection.disposeBinding!();
        // Its streams belong to the fake clock of the test: not awaited.
        unawaited(client.dispose());
        root.deleteSync(recursive: true);
      });
      await t.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) {
              final page =
                  (connection.pageBuilder(context) as dynamic).child
                      as MotionAccountPage;
              return MotionAccountPage(
                account: page.account,
                initialPasswordRecovery: true,
              );
            },
          ),
        ),
      );
      await t.pump();
      await t.enterText(find.byType(TextField), 'b' * 12);
      await t.tap(find.text('Save password'));
      return client;
    }

    testWidgets('a session that is too old: says so and offers the way out', (
      t,
    ) async {
      final client = await open(t, 'reauthentication_needed');
      await pumpUntilTrue(
        t,
        () => _copy(AccountRemovalCopy.recentTitle).evaluate().isNotEmpty,
        'the explanation',
      );
      await t.pump(const Duration(milliseconds: 400));
      expect(_copy(AccountRemovalCopy.recentBody), findsOneWidget);
      expect(find.textContaining('server words'), findsNothing);
      expect(client.auth.currentUser, isNotNull);
      await t.tap(find.byKey(const Key('recent-sign-in-sign-out')));
      await pumpUntilTrue(
        t,
        () => client.auth.currentUser == null,
        'the sign-out',
      );
      await _leave(t);
    });

    testWidgets('any other refusal keeps the page\'s own words', (t) async {
      await open(t, 'same_password');
      await pumpUntilTrue(
        t,
        () => find.byType(LinearProgressIndicator).evaluate().isEmpty,
        'the answer',
      );
      expect(_copy(AccountRemovalCopy.recentTitle), findsNothing);
      expect(t.takeException(), isNull);
      await _leave(t);
    });
  });
}
