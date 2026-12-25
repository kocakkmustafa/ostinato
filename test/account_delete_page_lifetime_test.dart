import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motion_account/motion_account.dart';
import 'package:ostinato/app/account_ownership_epoch.dart';
import 'package:ostinato/app/motion_account_bootstrap.dart';

import 'support/account_delete_fixture.dart';
import 'support/pump_until.dart';

void main() {
  // Zero is the plain run. The second run holds the deletion request for a real
  // 250 ms on both legs, as a loaded machine would: the test must wait on the
  // actual events, never on a fixed real-time budget (OST-240, as OST-220).
  for (final (latency, sameEpoch) in [
    for (final latency in const [Duration.zero, Duration(milliseconds: 250)])
      for (final sameEpoch in [false, true]) (latency, sameEpoch),
  ]) {
    final under = latency == Duration.zero
        ? ''
        : ' under ${latency.inMilliseconds} ms real transport latency';
    testWidgets(
      sameEpoch
          ? 'actual bound page same-E rebuild preserves draft and pending dialog$under'
          : 'actual bound page rebuild cannot let an E0 dialog spend E1$under',
      (tester) async {
        final h = (await tester.runAsync(
          () => AccountDeleteFixture.create(delayed: true),
        ))!;
        h.transport.realLatency = latency;
        final connection = (await tester.runAsync(() async {
          return bindMotionAccountRuntime(
            h.runtime,
            deletionCoordinator: h.coordinator,
            // This regression isolates real page/dialog admission. Other
            // tests exercise this same callback with actual account files.
            clearLocalData: (_) async {},
          );
        }))!;
        final ownership = connection.identityBoundary! as AccountOwnershipEpoch;
        Widget host() =>
            MaterialApp(home: Builder(builder: connection.pageBuilder));
        try {
          await tester.pumpWidget(host());
          await tester.pumpAndSettle();
          final oldState = tester.state(find.byType(MotionAccountPage));
          final before = ownership.revision;
          await tester.enterText(
            find.byType(TextField).first,
            'Retained draft',
          );
          await tester.tap(find.text('Delete Yula Lab account'));
          await tester.pumpAndSettle();
          expect(find.byType(AlertDialog), findsOneWidget);

          if (!sameEpoch) {
            await tester.runAsync(() => h.signIn(aliceUuid, 'A-session2'));
            expect(ownership.revision, greaterThan(before));
            expect(h.runtime.userId.value, aliceUuid);
            expect(h.runtime.phase.value, MotionIdentityPhase.verified);
            expect(h.runtime.passwordRecovery.value, isFalse);
          } else {
            expect(ownership.revision, before);
          }
          // Invoke the actual production connection.pageBuilder again, under
          // one retained Navigator. No Main key, copied builder or fake client.
          await tester.pumpWidget(host());
          await tester.pump();
          expect(find.byType(AlertDialog), findsOneWidget);
          if (sameEpoch) {
            expect(
              tester.state(find.byType(MotionAccountPage)),
              same(oldState),
            );
            expect(
              tester
                  .widget<TextField>(find.byType(TextField).first)
                  .controller!
                  .text,
              'Retained draft',
            );
          }

          await tester.tap(find.widgetWithText(FilledButton, 'Delete account'));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 400));
          await tester.pump();
          if (sameEpoch) {
            await pumpUntilEvent(
              tester,
              h.transport.started.future,
              'the same-epoch deletion request reaching the transport',
            );
          } else {
            // Nothing may be dispatched: the decision is the retired E0 page
            // leaving the tree (a wrong dispatch would end this wait instead).
            await pumpUntilTrue(
              tester,
              () => !oldState.mounted || h.transport.deleteRequests.isNotEmpty,
              'the retired E0 page leaving the tree',
            );
          }
          expect(find.byType(AlertDialog), findsNothing);
          // The actual Core request is held before cleanup or final sign-out.
          // Keyless E0->E1 must fail with real HTTP1, not a fixture timeout.
          expect(h.transport.deleteRequests.length, sameEpoch ? 1 : 0);
          if (sameEpoch) {
            expect(h.transport.deleteAuthorization, 'Bearer A-session1');
            expect(oldState.mounted, isTrue);
          } else {
            expect(oldState.mounted, isFalse);
            expect(h.client.auth.currentSession?.accessToken, 'A-session2');
          }
        } finally {
          await tester.pumpWidget(const SizedBox());
          h.transport.confirm();
          await pumpUntilTrue(
            tester,
            () =>
                h.transport.deleteRequests.isEmpty ||
                h.client.auth.currentSession == null,
            'the held Core request finishing its local sign-out',
          );
          if (h.transport.deleteRequests.isNotEmpty) {
            expect(
              h.client.auth.currentSession,
              isNull,
              reason: 'The held actual Core request must finish local sign-out',
            );
          }
          await tester.pump();
          await tester.runAsync(() async {
            await Future<void>.delayed(Duration.zero);
          });
          await tester.pump();
          await tester.runAsync(() async {
            // Core runtime.dispose is not idempotent. Dispose the binding once
            // and let the fixture release its client/files without a second call.
            h.ownership.dispose();
            connection.disposeBinding!();
            await h.close(runtimeAlreadyDisposed: true);
          });
        }
      },
    );
  }
}
