// OST-083: the app's membership page works with Core's opt-in membership
// cache. Money is asked for only after the SERVER's answer (not a remembered
// one), and a purchase or restore the server verified makes the next read ask
// the server again, so a remembered "no" never keeps a paying user locked out.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:motion_account/motion_account.dart';
import 'package:motion_entitlements/motion_entitlements.dart';
import 'package:ostinato/app/ostinato_membership_page.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _userId = '11111111-1111-1111-1111-111111111111';
const _monthly = 'com.yulalab.ostinato.individual.monthly';
const _yearly = 'com.yulalab.ostinato.individual.yearly';

String _session() => jsonEncode({
  'access_token': 'local-test-token',
  'token_type': 'bearer',
  'user': {
    'id': _userId,
    'aud': 'authenticated',
    'created_at': '2026-09-24T00:00:00Z',
    'app_metadata': <String, dynamic>{},
  },
});

const _adult = MotionAgeStatus(
  declaration: MotionAgeDeclaration(
    birthYear: 1990,
    birthMonth: 1,
    countryCode: 'TR',
    policyVersion: MotionAgePolicy.version,
  ),
  consent: MotionParentalConsent.none,
);

StoreProductRef _ios(String id) => StoreProductRef(
  productId: id,
  platform: StorePlatform.ios,
  planId: id.endsWith('.yearly') ? 'yearly' : 'monthly',
  localizedPrice: id.endsWith('.yearly') ? '₺999,99' : '₺149,99',
);

/// A store whose purchase updates the test pushes by hand.
class _Store implements PurchaseAdapter {
  final controller = StreamController<StorePurchaseUpdate>.broadcast();
  StoreProductRef? purchased;

  @override
  Stream<StorePurchaseUpdate> get updates => controller.stream;

  @override
  Future<List<StoreProductRef>> fetchProducts(List<String> productIds) async =>
      [_ios(_monthly), _ios(_yearly)];

  @override
  Future<void> startPurchase(StoreProductRef offer) async => purchased = offer;

  @override
  Future<void> restore() async {}

  @override
  Future<void> complete(StorePurchaseUpdate update) async {}
}

/// Answers every verification with a server-verified entitlement, or with
/// nothing (not verified) when [verifies] is false.
class _Verifier implements ServerAdapter {
  bool verifies = true;

  /// The check itself fails (server unreachable after the store charged).
  bool unavailable = false;

  @override
  Future<EntitlementStatus?> verify(StorePurchaseEvidence evidence) async =>
      unavailable
      ? throw StateError('verification unavailable')
      : verifies
      ? EntitlementStatus(
          state: PurchaseState.entitled,
          userId: _userId,
          appId: 'ostinato',
          productId: evidence.productId,
          lastVerifiedAt: DateTime.now(),
          expiresAt: DateTime.now().add(const Duration(days: 30)),
          source: EntitlementSource.server,
        )
      : null;
}

StorePurchaseUpdate _update(StorePurchaseKind kind) => StorePurchaseUpdate(
  kind: kind,
  localHandle: 'handle-1',
  evidence: const StorePurchaseEvidence(
    platform: StorePlatform.ios,
    originatingAppId: 'ostinato',
    productId: _monthly,
    verificationData: 'proof',
  ),
);

/// Records which membership calls the page makes; the answers are scripted.
class _Recording extends MotionAccountClient {
  _Recording(SupabaseClient client)
    : super(
        supabase: client,
        app: MotionApp.ostinato,
        emailRedirectTo: 'com.yulalab.ostinato://auth/callback',
      );

  final calls = <String>[];
  bool statusActive = false;
  bool refreshActive = false;

  @override
  Future<MotionMembershipStatus> membershipStatus() async {
    calls.add('status');
    return MotionMembershipStatus(
      active: statusActive,
      anyActive: statusActive,
    );
  }

  @override
  Future<MotionMembershipStatus> refreshMembershipStatus() async {
    calls.add('refresh');
    return MotionMembershipStatus(
      active: refreshActive,
      anyActive: refreshActive,
    );
  }

  @override
  void invalidateMembershipCache() => calls.add('invalidate');

  @override
  Future<MotionAgeStatus> ageStatus() async => _adult;
}

Future<SupabaseClient> _signedIn({http.Client? http}) async {
  final client = SupabaseClient(
    'https://motion.example.invalid',
    'public-test-key',
    authOptions: const AuthClientOptions(autoRefreshToken: false),
    httpClient: http,
  );
  await client.auth.setInitialSession(_session());
  return client;
}

Future<void> _open(
  WidgetTester tester,
  MotionAccountClient account,
  _Store store,
  _Verifier verifier,
) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(platform: TargetPlatform.iOS),
      home: OstinatoMembershipPage(
        account: account,
        purchaseAdapter: store,
        serverAdapter: verifier,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// The page talks to a real client over the HTTP stub: its answers arrive on
/// the real event loop, so the test lets that run between frames.
Future<void> _letRealIoRun(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 30)),
    );
    await tester.pump();
  }
}

Future<void> _openReal(
  WidgetTester tester,
  MotionAccountClient account,
  _Store store,
) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(platform: TargetPlatform.iOS),
      home: OstinatoMembershipPage(
        account: account,
        purchaseAdapter: store,
        serverAdapter: _Verifier(),
      ),
    ),
  );
  await _letRealIoRun(tester);
}

Future<void> _close(WidgetTester tester, SupabaseClient client) async {
  await tester.pumpWidget(const MaterialApp(home: SizedBox()));
  client.dispose();
}

void main() {
  group('before money is asked for', () {
    testWidgets('Choose asks the server, not a remembered answer', (
      tester,
    ) async {
      final client = await _signedIn();
      final account = _Recording(client);
      final store = _Store();
      await _open(tester, account, store, _Verifier());
      expect(account.calls, ['status'], reason: 'the page load may use it');
      await tester.tap(find.widgetWithText(FilledButton, 'Choose').first);
      await tester.pump();
      await tester.pump();
      expect(account.calls, ['status', 'refresh']);
      expect(store.purchased?.productId, _monthly);
      await _close(tester, client);
    });

    testWidgets('a membership bought elsewhere stops the purchase', (
      tester,
    ) async {
      final client = await _signedIn();
      final account = _Recording(client)..refreshActive = true;
      final store = _Store();
      await _open(tester, account, store, _Verifier());
      await tester.tap(find.widgetWithText(FilledButton, 'Choose').first);
      await tester.pump();
      await tester.pump();
      expect(account.calls, ['status', 'refresh']);
      expect(store.purchased, isNull, reason: 'the server said it is active');
      await _close(tester, client);
    });
  });

  group('after the store reports a purchase', () {
    for (final kind in [
      StorePurchaseKind.purchased,
      StorePurchaseKind.restored,
    ]) {
      testWidgets('a server-verified $kind makes the next read ask again', (
        tester,
      ) async {
        final client = await _signedIn();
        final account = _Recording(client);
        final store = _Store();
        await _open(tester, account, store, _Verifier());
        account.calls.clear();
        store.controller.add(_update(kind));
        await tester.pumpAndSettle();
        expect(account.calls, ['invalidate']);
        await _close(tester, client);
      });
    }

    testWidgets(
      'a check that fails after the store charged still makes the next read '
      'ask again',
      (tester) async {
        final client = await _signedIn();
        final account = _Recording(client);
        final store = _Store();
        await _open(tester, account, store, _Verifier()..unavailable = true);
        account.calls.clear();
        store.controller.add(_update(StorePurchaseKind.purchased));
        await tester.pumpAndSettle();
        expect(account.calls, ['invalidate']);
        await _close(tester, client);
      },
    );

    testWidgets('a purchase the server did not verify changes nothing', (
      tester,
    ) async {
      final client = await _signedIn();
      final account = _Recording(client);
      final store = _Store();
      await _open(tester, account, store, _Verifier()..verifies = false);
      account.calls.clear();
      store.controller.add(_update(StorePurchaseKind.purchased));
      await tester.pumpAndSettle();
      expect(account.calls, isEmpty);
      await _close(tester, client);
    });

    for (final kind in [
      StorePurchaseKind.pending,
      StorePurchaseKind.canceled,
      StorePurchaseKind.failed,
    ]) {
      testWidgets('$kind changes nothing', (tester) async {
        final client = await _signedIn();
        final account = _Recording(client);
        final store = _Store();
        await _open(tester, account, store, _Verifier());
        account.calls.clear();
        store.controller.add(_update(kind));
        await tester.pumpAndSettle();
        expect(account.calls, isEmpty);
        await _close(tester, client);
      });
    }
  });

  testWidgets(
    'with the real cache: a remembered "no" does not outlive a verified purchase',
    (tester) async {
      // The server says "no" until the purchase is verified, then "yes".
      var membershipCalls = 0;
      var active = false;
      final client = await _signedIn(
        http: MockClient((request) async {
          if (request.url.path.endsWith('/motion-check-membership')) {
            membershipCalls++;
            return http.Response(
              jsonEncode({
                'active': active,
                'anyActive': active,
                'motionPlusTrialAvailable': false,
              }),
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response('{}', 200);
        }),
      );
      final account = _RealCacheAccount(client, MotionMembershipCache());
      final store = _Store();
      await _openReal(tester, account, store);
      await tester.tap(find.widgetWithText(FilledButton, 'Choose').first);
      await _letRealIoRun(tester);
      expect(membershipCalls, 2, reason: 'load, then the pre-purchase check');
      expect(store.purchased?.productId, _monthly);

      active = true; // the store charged; the server now sees the purchase
      store.controller.add(_update(StorePurchaseKind.purchased));
      await _letRealIoRun(tester);

      final next = (await tester.runAsync(() => account.membershipStatus()))!;
      expect(next.active, isTrue, reason: 'asked the server, not the cache');
      expect(membershipCalls, 3);
      await _close(tester, client);
    },
  );
}

class _RealCacheAccount extends MotionAccountClient {
  _RealCacheAccount(SupabaseClient client, MotionMembershipCache cache)
    : super(
        supabase: client,
        app: MotionApp.ostinato,
        emailRedirectTo: 'com.yulalab.ostinato://auth/callback',
        membershipCache: cache,
      );

  @override
  Future<MotionAgeStatus> ageStatus() async => _adult;
}
