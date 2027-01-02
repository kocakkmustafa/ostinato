// OS-52: the way into the family plan from the membership page.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/account_connection.dart';
import 'package:ostinato/app/family/cancel_help_screen.dart';
import 'package:ostinato/app/family/family_plan_screen.dart';
import 'package:ostinato/app/motion_account_bootstrap.dart';

import 'support/account_delete_fixture.dart';

void main() {
  /// Pumps the real membership page of a signed-in user.
  Future<void> pumpPage(WidgetTester tester, {bool? available}) async {
    final h = (await tester.runAsync(() => AccountDeleteFixture.create()))!;
    late final AccountConnection connection;
    Future<({int status, Object? body})> transport(
      Map<String, Object?> _,
    ) async => (status: 503, body: {'error': 'family_off'});
    await tester.runAsync(() async {
      connection = available == null
          ? bindMotionAccountRuntime(
              h.runtime,
              deletionCoordinator: h.coordinator,
              clearLocalData: (_) async {},
              familyPlanTransport: transport,
            )
          : bindMotionAccountRuntime(
              h.runtime,
              deletionCoordinator: h.coordinator,
              clearLocalData: (_) async {},
              familyPlanAvailable: available,
              familyPlanTransport: transport,
            );
    });
    addTearDown(() async {
      await tester.runAsync(() async {
        h.ownership.dispose();
        connection.disposeBinding!();
        await h.close(runtimeAlreadyDisposed: true);
      });
    });
    await tester.pumpWidget(
      MaterialApp(home: Builder(builder: connection.membershipPageBuilder!)),
    );
    await tester.pumpAndSettle();
  }

  final entry = find.byKey(const Key('ostinato-membership-family'));

  testWidgets('switched off: no way in, also with a server to ask', (
    tester,
  ) async {
    await pumpPage(tester);
    await tester.drag(find.byType(ListView), const Offset(0, -2000));
    await tester.pumpAndSettle();
    expect(entry, findsNothing);
  });

  testWidgets('switched on: the plan screen opens and closes', (tester) async {
    await pumpPage(tester, available: true);
    await tester.scrollUntilVisible(
      entry,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(entry);
    await tester.pumpAndSettle();
    expect(find.byType(FamilyPlanScreen), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(FamilyPlanScreen), findsNothing);
    final help = find.byKey(const Key('ostinato-membership-cancel-help'));
    await tester.scrollUntilVisible(
      help,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(help);
    await tester.pumpAndSettle();
    await tester.tap(help);
    await tester.pumpAndSettle();
    expect(find.byType(CancelHelpScreen), findsOneWidget);
  });
}
