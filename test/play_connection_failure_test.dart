// The real Google Play plugin without a phone behind it: its connection fails.
// That failure is no unhandled error of the app, and whoever asks the store
// afterwards still hears of it.
//
// One test in this file: the plugin connects once in a process.
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/motion_account_bootstrap.dart';
import 'package:ostinato/app/ostinato_membership_page.dart';

import 'support/account_delete_fixture.dart';

void main() {
  testWidgets('a failed connection to Google Play stays with the store', (
    tester,
  ) async {
    final h = (await tester.runAsync(() => AccountDeleteFixture.create()))!;
    final connection = (await tester.runAsync(
      () async => bindMotionAccountRuntime(
        h.runtime,
        deletionCoordinator: h.coordinator,
        clearLocalData: (_) async {},
      ),
    ))!;
    try {
      late BuildContext host;
      await tester.pumpWidget(
        Builder(
          builder: (context) {
            host = context;
            return const SizedBox();
          },
        ),
      );
      final page =
          connection.membershipPageBuilder!(host) as OstinatoMembershipPage;
      // Nobody asks the store while the connection fails.
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 200)),
      );
      // The answer of the plugin is worked off with the next frame.
      await tester.pump();
      expect(tester.takeException(), isNull);
      Object? told;
      await tester.runAsync(() async {
        try {
          await page.purchaseHub!.store.fetchProducts(['any']);
        } on Object catch (error) {
          told = error;
        }
      });
      expect(told, isA<PlatformException>());
    } finally {
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(() async {
        connection.disposeBinding!();
        await h.close(runtimeAlreadyDisposed: true);
      });
    }
  });
}
