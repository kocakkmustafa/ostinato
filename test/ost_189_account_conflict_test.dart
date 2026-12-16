// OST-189 (app slice): when the server answers 409 `purchase_account_conflict`
// the core throws `MotionPurchaseAccountConflict`. The membership page must
// then say, in the user's language, that the purchase is linked to another
// account, instead of the generic "could not verify" notice. Every other
// failure keeps the old notice. Price, plan and access rules are untouched.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motion_account/motion_account.dart';
import 'package:motion_entitlements/motion_entitlements.dart';
import 'package:ostinato/app/app_locale.dart';
import 'package:ostinato/app/membership_purchase_hub.dart';
import 'package:ostinato/app/ostinato_membership_page.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'support/localized_widget_ready.dart';

const _userId = '11111111-1111-1111-1111-111111111111';
const _monthly = 'com.yulalab.ostinato.individual.monthly';

const _conflictText =
    'This purchase is linked to another account. To use it, sign in with the '
    'account you bought it with.';

const _otherUserId = '22222222-2222-2222-2222-222222222222';

String _session([String id = _userId]) => jsonEncode({
  'access_token': 'local-test-token',
  'token_type': 'bearer',
  'user': {
    'id': id,
    'aud': 'authenticated',
    'created_at': '2026-09-24T00:00:00Z',
    'app_metadata': <String, dynamic>{},
  },
});

class _Store implements PurchaseAdapter {
  final controller = StreamController<StorePurchaseUpdate>.broadcast();

  @override
  Stream<StorePurchaseUpdate> get updates => controller.stream;
  @override
  Future<List<StoreProductRef>> fetchProducts(List<String> productIds) async =>
      const [
        StoreProductRef(
          productId: _monthly,
          platform: StorePlatform.ios,
          planId: 'monthly',
          localizedPrice: '₺149,99',
        ),
      ];
  @override
  Future<void> startPurchase(StoreProductRef offer) async {}
  @override
  Future<void> restore() async {}
  @override
  Future<void> complete(StorePurchaseUpdate update) async {}
}

class _Server implements ServerAdapter {
  _Server(this.error);

  final Object error;

  @override
  Future<EntitlementStatus?> verify(StorePurchaseEvidence evidence) async =>
      throw error;
}

class _Account extends MotionAccountClient {
  _Account(SupabaseClient client)
    : super(
        supabase: client,
        app: MotionApp.ostinato,
        emailRedirectTo: 'com.yulalab.ostinato://auth/callback',
      );

  @override
  Future<bool> hasActiveMembership() async => false;

  @override
  Future<MotionMembershipStatus> membershipStatus() async =>
      const MotionMembershipStatus(active: false, anyActive: false);

  @override
  Future<MotionAgeStatus> ageStatus() async => const MotionAgeStatus(
    declaration: MotionAgeDeclaration(
      birthYear: 1990,
      birthMonth: 1,
      countryCode: 'TR',
      policyVersion: MotionAgePolicy.version,
    ),
    consent: MotionParentalConsent.none,
  );
}

StorePurchaseUpdate _purchased() => const StorePurchaseUpdate(
  kind: StorePurchaseKind.purchased,
  localHandle: 'local-1',
  evidence: StorePurchaseEvidence(
    platform: StorePlatform.ios,
    originatingAppId: 'ostinato',
    productId: _monthly,
    verificationData: 'store-signed-proof',
  ),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(prepareRootTranslations);

  Future<String> verifyFails(
    WidgetTester t,
    Object error, {
    Future<void> Function(SupabaseClient client)? afterNotice,
  }) async {
    t.view.physicalSize = const Size(390, 2400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final client = SupabaseClient(
      'https://motion.example.invalid',
      'public-test-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    await client.auth.setInitialSession(_session());
    final store = _Store();
    await t.pumpWidget(
      MaterialApp(
        theme: ThemeData(platform: TargetPlatform.iOS),
        locale: const Locale('en'),
        supportedLocales: appSupportedLocales,
        localizationsDelegates: appLocalizationsDelegates,
        home: OstinatoMembershipPage(
          account: _Account(client),
          purchaseAdapter: store,
          serverAdapter: _Server(error),
        ),
      ),
    );
    await t.pumpAndSettle();
    store.controller.add(_purchased());
    await t.pumpAndSettle();
    if (afterNotice != null) {
      await afterNotice(client);
      await t.pumpAndSettle();
    }
    final generic = MotionAccountLocalizations.of(
      t.element(find.byType(OstinatoMembershipPage)),
    ).text(MotionAccountString.verificationUnavailable);
    addTearDown(() async {
      await t.pumpWidget(const MaterialApp(home: SizedBox()));
      client.dispose();
      await store.controller.close();
    });
    return generic;
  }

  testWidgets('account conflict: the linked-to-another-account notice shows, '
      'the generic one does not', (t) async {
    final generic = await verifyFails(t, const MotionPurchaseAccountConflict());
    expect(find.text(_conflictText), findsOneWidget);
    expect(find.text(generic), findsNothing);
    // The plans stay on the page: price and plan are untouched.
    expect(find.textContaining('₺149,99'), findsOneWidget);
  });

  testWidgets('the conflict notice goes away when the account changes', (
    t,
  ) async {
    final generic = await verifyFails(
      t,
      const MotionPurchaseAccountConflict(),
      afterNotice: (client) =>
          client.auth.setInitialSession(_session(_otherUserId)),
    );
    expect(find.text(_conflictText), findsNothing);
    expect(find.text(generic), findsNothing);
  });

  Future<MembershipPurchaseOutcome> hubOutcome(
    WidgetTester t,
    Object error,
  ) async {
    final client = SupabaseClient(
      'https://motion.example.invalid',
      'public-test-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    await client.auth.setInitialSession(_session());
    final store = _Store();
    final hub = MembershipPurchaseHub(
      account: _Account(client),
      store: store,
      server: _Server(error),
    )..start();
    final next = hub.outcomes.first;
    store.controller.add(_purchased());
    final outcome = await next;
    hub.dispose();
    client.dispose();
    await store.controller.close();
    return outcome;
  }

  testWidgets('hub: a conflict is its own outcome, no access, not a failure', (
    t,
  ) async {
    final outcome = await t.runAsync(
      () => hubOutcome(t, const MotionPurchaseAccountConflict()),
    );
    expect(outcome!.conflict, isTrue);
    expect(outcome.verified, isNull);
    expect(outcome.failed, isNot(true));
  });

  testWidgets('hub: any other error stays a plain failure', (t) async {
    final outcome = await t.runAsync(() => hubOutcome(t, StateError('boom')));
    expect(outcome!.conflict, isFalse);
    expect(outcome.failed, isTrue);
    expect(outcome.verified, isNull);
  });

  testWidgets('any other verification failure keeps the generic notice', (
    t,
  ) async {
    final generic = await verifyFails(t, StateError('boom'));
    expect(find.text(generic), findsOneWidget);
    expect(find.text(_conflictText), findsNothing);
  });

  testWidgets('a plain 409 that is not the conflict type keeps the generic '
      'notice', (t) async {
    final generic = await verifyFails(
      t,
      const FunctionsHttpException(status: 409),
    );
    expect(find.text(generic), findsOneWidget);
    expect(find.text(_conflictText), findsNothing);
  });
}
