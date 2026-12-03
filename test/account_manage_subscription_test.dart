import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motion_account/motion_account.dart';
import 'package:ostinato/app/motion_account_bootstrap.dart';
import 'package:ostinato/app/ostinato_membership_page.dart';

import 'support/account_delete_fixture.dart';

// OST-044 (D), H-6 (a): the account page offers a shortcut to the store's own
// subscription management, with the same links as the membership page (one
// source, OST-077 logic). No new text: Core's translated label is reused. The
// shortcut inside the delete dialog and the refund guide are separate tickets.
const _play = 'https://play.google.com/store/account/subscriptions';
const _apple = 'https://apps.apple.com/account/subscriptions';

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

  Future<MotionAccountPage> pumpPage(
    WidgetTester tester, {
    required TargetPlatform platform,
    required Future<bool> Function(Uri) openUrl,
  }) async {
    final h = (await tester.runAsync(() => AccountDeleteFixture.create()))!;
    final connection = (await tester.runAsync(
      () async => bindMotionAccountRuntime(
        h.runtime,
        deletionCoordinator: h.coordinator,
        clearLocalData: (_) async {},
        openUrl: openUrl,
      ),
    ))!;
    addTearDown(() async {
      connection.disposeBinding!();
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(platform: platform),
        home: Scaffold(body: Builder(builder: connection.pageBuilder)),
      ),
    );
    await tester.pumpAndSettle();
    return tester.widget<MotionAccountPage>(find.byType(MotionAccountPage));
  }

  testWidgets('the account page passes the shortcut and opens the Play link', (
    tester,
  ) async {
    final opened = <Uri>[];
    final page = await pumpPage(
      tester,
      platform: TargetPlatform.android,
      openUrl: (uri) async {
        opened.add(uri);
        return true;
      },
    );
    expect(page.onManageSubscription, isNotNull);
    page.onManageSubscription!();
    await tester.pumpAndSettle();
    expect(opened, [Uri.parse(_play)]);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('on iOS it opens the App Store link', (tester) async {
    final opened = <Uri>[];
    final page = await pumpPage(
      tester,
      platform: TargetPlatform.iOS,
      openUrl: (uri) async {
        opened.add(uri);
        return true;
      },
    );
    page.onManageSubscription!();
    await tester.pumpAndSettle();
    expect(opened, [Uri.parse(_apple)]);
  });

  testWidgets('a store that cannot be opened shows a notice, never throws', (
    tester,
  ) async {
    final page = await pumpPage(
      tester,
      platform: TargetPlatform.android,
      openUrl: (uri) async => false,
    );
    page.onManageSubscription!();
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsOneWidget);

    final thrown = await pumpPage(
      tester,
      platform: TargetPlatform.android,
      openUrl: (uri) async => throw StateError('no browser'),
    );
    thrown.onManageSubscription!();
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsOneWidget);
  });
}
