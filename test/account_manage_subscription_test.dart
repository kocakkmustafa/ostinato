import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/account_connection.dart';
import 'package:ostinato/app/motion_account_bootstrap.dart';
import 'package:ostinato/app/ostinato_membership_page.dart';

import 'support/account_delete_fixture.dart';

// OST-044 (D), H-6 (a): the account page offers a shortcut to the store's own
// subscription management, with the same links as the membership page (one
// source, OST-077 logic). No new text: Core's translated label and notice are
// reused. The shortcut inside the delete dialog and the refund guide are
// separate tickets (OST-229, OST-230).
const _play = 'https://play.google.com/store/account/subscriptions';
const _apple = 'https://apps.apple.com/account/subscriptions';
const _label = 'Manage store subscription';
const _failure = 'Could not open the store subscription page.';

void main() {
  test('store subscription links: one function, two stores', () {
    expect(storeSubscriptionsUri(TargetPlatform.android), Uri.parse(_play));
    expect(storeSubscriptionsUri(TargetPlatform.iOS), Uri.parse(_apple));
  });

  test('the links live in exactly one place in lib/', () {
    final hits = <String>[];
    for (final entity in Directory('lib').listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      if (entity.readAsStringSync().contains('account/subscriptions')) {
        hits.add(entity.path);
      }
    }
    expect(hits, ['lib/app/ostinato_membership_page.dart']);
  });

  /// Pumps the real account page of a signed-in user. The caller taps the
  /// visible label; [openUrl] stands in for the store opener.
  Future<void> pumpPage(
    WidgetTester tester, {
    required TargetPlatform platform,
    required Future<bool> Function(Uri) openUrl,
  }) async {
    final h = (await tester.runAsync(() => AccountDeleteFixture.create()))!;
    late final AccountConnection connection;
    await tester.runAsync(() async {
      connection = bindMotionAccountRuntime(
        h.runtime,
        deletionCoordinator: h.coordinator,
        clearLocalData: (_) async {},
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
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(platform: platform),
        home: Scaffold(body: Builder(builder: connection.pageBuilder)),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tapShortcut(WidgetTester tester) async {
    final label = find.text(_label);
    expect(label, findsOneWidget, reason: 'the shortcut is on the page');
    await tester.ensureVisible(label);
    await tester.tap(label);
    await tester.pumpAndSettle();
  }

  testWidgets('the shortcut opens the Play link on Android', (tester) async {
    final opened = <Uri>[];
    await pumpPage(
      tester,
      platform: TargetPlatform.android,
      openUrl: (uri) async {
        opened.add(uri);
        return true;
      },
    );
    await tapShortcut(tester);
    expect(opened, [Uri.parse(_play)]);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('on iOS the shortcut opens the App Store link', (tester) async {
    final opened = <Uri>[];
    await pumpPage(
      tester,
      platform: TargetPlatform.iOS,
      openUrl: (uri) async {
        opened.add(uri);
        return true;
      },
    );
    await tapShortcut(tester);
    expect(opened, [Uri.parse(_apple)]);
  });

  testWidgets('a store that cannot be opened shows the notice', (tester) async {
    await pumpPage(
      tester,
      platform: TargetPlatform.android,
      openUrl: (uri) async => false,
    );
    expect(find.text(_failure), findsNothing);
    await tapShortcut(tester);
    expect(find.text(_failure), findsOneWidget);
  });

  testWidgets('an opener that throws shows the notice and never throws', (
    tester,
  ) async {
    await pumpPage(
      tester,
      platform: TargetPlatform.android,
      openUrl: (uri) async => throw StateError('no browser'),
    );
    expect(find.text(_failure), findsNothing);
    await tapShortcut(tester);
    expect(find.text(_failure), findsOneWidget);
  });
}
