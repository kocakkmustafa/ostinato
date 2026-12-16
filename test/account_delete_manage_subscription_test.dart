import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motion_account/motion_account.dart';
import 'package:ostinato/app/account_connection.dart';
import 'package:ostinato/app/motion_account_bootstrap.dart';

import 'support/account_delete_fixture.dart';

// OST-229 (Ostinato half): the account deletion confirmation dialog offers the
// same "Manage store subscription" shortcut as the account page. Deleting the
// account does not cancel a store subscription, so the dialog points the user
// to the store's own page. Core#49 supplies the opt-in callback
// (onManageSubscriptionInDeleteDialog, pin 92a483d); this file pins the
// Ostinato wiring: same links (one source, OST-044 D), no new text, the dialog
// stays open, nothing is deleted by the shortcut. Price and subscription state
// are untouched; the app never writes to a store.
const _play = 'https://play.google.com/store/account/subscriptions';
const _apple = 'https://apps.apple.com/account/subscriptions';
const _label = 'Manage store subscription';
const _failure = 'Could not open the store subscription page.';

/// The shortcut inside the deletion dialog only. The account page itself shows
/// the same label (OST-044 D), so every lookup is scoped to the dialog.
final _dialogShortcut = find.descendant(
  of: find.byType(AlertDialog),
  matching: find.text(_label),
);

void main() {
  late AccountDeleteFixture h;
  late AccountConnection connection;
  late List<String> cleared;

  /// Pumps the real account page of a signed-in user. [route] puts the page on
  /// its own route so a test can remove it while its dialog stays open.
  Future<GlobalKey<NavigatorState>> pump(
    WidgetTester tester, {
    TargetPlatform platform = TargetPlatform.android,
    required Future<bool> Function(Uri) openUrl,
    double textScale = 1,
    Size? size,
    bool route = false,
  }) async {
    if (size != null) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
    }
    h = (await tester.runAsync(() => AccountDeleteFixture.create()))!;
    cleared = [];
    await tester.runAsync(() async {
      connection = bindMotionAccountRuntime(
        h.runtime,
        deletionCoordinator: h.coordinator,
        clearLocalData: (userId) async => cleared.add(userId),
        openUrl: openUrl,
      );
    });
    addTearDown(() async {
      await tester.runAsync(() async {
        // Core runtime.dispose is not idempotent: dispose the binding once and
        // let the fixture release its client and files without a second call.
        h.ownership.dispose();
        connection.disposeBinding!();
        await h.close(runtimeAlreadyDisposed: true);
      });
    });
    final navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigator,
        theme: ThemeData(platform: platform),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: route
            ? const Scaffold(body: Text('home'))
            : Scaffold(body: Builder(builder: connection.pageBuilder)),
      ),
    );
    await tester.pumpAndSettle();
    return navigator;
  }

  Future<void> openDeleteDialog(WidgetTester tester) async {
    final entry = find.text('Delete Yula Lab account');
    await tester.ensureVisible(entry);
    await tester.pumpAndSettle();
    await tester.tap(entry);
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
  }

  /// No request left the app and no local data was cleared.
  void expectNothingDeleted() {
    expect(h.transport.deleteRequests, isEmpty);
    expect(cleared, isEmpty);
  }

  testWidgets('(a)(b) the dialog shows the shortcut; Android opens Play', (
    tester,
  ) async {
    final opened = <Uri>[];
    await pump(
      tester,
      platform: TargetPlatform.android,
      openUrl: (uri) async {
        opened.add(uri);
        return true;
      },
    );
    await openDeleteDialog(tester);
    expect(_dialogShortcut, findsOneWidget);
    await tester.tap(_dialogShortcut);
    await tester.pumpAndSettle();
    expect(opened, [Uri.parse(_play)]);
    expect(find.text(_failure), findsNothing);
  });

  testWidgets('(b) on iOS the dialog shortcut opens the App Store link', (
    tester,
  ) async {
    final opened = <Uri>[];
    await pump(
      tester,
      platform: TargetPlatform.iOS,
      openUrl: (uri) async {
        opened.add(uri);
        return true;
      },
    );
    await openDeleteDialog(tester);
    await tester.tap(_dialogShortcut);
    await tester.pumpAndSettle();
    expect(opened, [Uri.parse(_apple)]);
  });

  testWidgets('(c) the shortcut keeps the dialog open and deletes nothing', (
    tester,
  ) async {
    var calls = 0;
    await pump(
      tester,
      openUrl: (uri) async {
        calls++;
        return true;
      },
    );
    await openDeleteDialog(tester);
    await tester.tap(_dialogShortcut);
    await tester.pumpAndSettle();
    expect(calls, 1);
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Delete account'), findsOneWidget);
    expectNothingDeleted();
    // Cancel still works and the account is still there.
    await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expectNothingDeleted();
  });

  for (final failure in <String, Future<bool> Function(Uri)>{
    'returns false': (uri) async => false,
    'throws': (uri) async => throw StateError('no browser'),
  }.entries) {
    testWidgets('(d) an opener that ${failure.key} shows the notice', (
      tester,
    ) async {
      await pump(tester, openUrl: failure.value);
      await openDeleteDialog(tester);
      expect(find.text(_failure), findsNothing);
      await tester.tap(_dialogShortcut);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      // The notice is raised by the page's messenger, so it exists while the
      // dialog is open. Whether it is readable above the dialog barrier is a
      // device check (PR checklist), not something this test can see.
      expect(find.text(_failure), findsOneWidget);
      expect(find.byType(AlertDialog), findsOneWidget);
      expectNothingDeleted();
    });
  }

  testWidgets('(e) Core default: the page callback alone adds no shortcut', (
    tester,
  ) async {
    // Guards the pin: Core must keep the dialog unchanged when only the
    // page-level callback is given, so the opt-in stays opt-in.
    final opened = <Uri>[];
    h = (await tester.runAsync(() => AccountDeleteFixture.create()))!;
    addTearDown(() async {
      await tester.runAsync(() async {
        await h.close();
      });
    });
    await tester.pumpWidget(
      MaterialApp(
        home: MotionAccountPage(
          account: h.runtime.account,
          clearLocalData: (_) async {},
          // As in production (bindMotionAccountRuntime): Core's default (true)
          // starts a membership check whose 10 s deadline timer outlives the
          // test ("Timer is still pending", seen at c2 and c4 of OST-229).
          membershipAvailable: false,
          onManageSubscription: () => opened.add(Uri()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await openDeleteDialog(tester);
    expect(_dialogShortcut, findsNothing);
    expect(opened, isEmpty);
  });

  testWidgets('(f) a dialog that outlives its page does nothing on tap', (
    tester,
  ) async {
    final opened = <Uri>[];
    final navigator = await pump(
      tester,
      route: true,
      openUrl: (uri) async {
        opened.add(uri);
        return true;
      },
    );
    final pageRoute = MaterialPageRoute<void>(
      builder: (context) => Scaffold(body: connection.pageBuilder(context)),
    );
    unawaited(navigator.currentState!.push(pageRoute));
    await tester.pumpAndSettle();
    await openDeleteDialog(tester);
    // The page is gone (host context unmounted) while its dialog stays.
    navigator.currentState!.removeRoute(pageRoute);
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(
      find.byType(MotionAccountPage),
      findsNothing,
      reason: 'the page is really gone, only its dialog is left',
    );
    await tester.tap(_dialogShortcut);
    await tester.pumpAndSettle();
    // Without the mounted guard the closure would read a dead context and the
    // error would surface here (the call is not swallowed).
    expect(tester.takeException(), isNull);
    expect(opened, isEmpty, reason: 'no store call from a dead page');
    expectNothingDeleted();
  });

  testWidgets('(g) 2x text on a small screen keeps the shortcut reachable', (
    tester,
  ) async {
    final opened = <Uri>[];
    await pump(
      tester,
      textScale: 2,
      size: const Size(320, 480),
      openUrl: (uri) async {
        opened.add(uri);
        return true;
      },
    );
    await openDeleteDialog(tester);
    expect(tester.takeException(), isNull, reason: 'no overflow');
    await tester.ensureVisible(_dialogShortcut);
    await tester.pumpAndSettle();
    await tester.tap(_dialogShortcut);
    await tester.pumpAndSettle();
    expect(opened, [Uri.parse(_play)]);
    expect(tester.takeException(), isNull);
  });
}
