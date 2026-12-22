// OST-119 (a)+(b): a token refresh gives the same account a new Session object;
// the membership page must still verify and complete a store purchase.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:motion_account/motion_account.dart';
import 'package:motion_entitlements/motion_entitlements.dart';
import 'package:ostinato/app/membership_purchase_hub.dart';
import 'package:ostinato/app/motion_account_bootstrap.dart';
import 'package:ostinato/app/ostinato_membership_page.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _userId = '11111111-1111-1111-1111-111111111111';
const _monthly = 'com.yulalab.ostinato.individual.monthly';

// The call with which the real Android store plugin connects to Google Play.
const _playConnect =
    'dev.flutter.pigeon.in_app_purchase_android.InAppPurchaseApi'
    '.startConnection';

String _session(String token) => jsonEncode({
  'access_token': token,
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

class _Store implements PurchaseAdapter {
  final controller = StreamController<StorePurchaseUpdate>.broadcast();
  final completed = <StorePurchaseUpdate>[];

  @override
  Stream<StorePurchaseUpdate> get updates => controller.stream;

  @override
  Future<List<StoreProductRef>> fetchProducts(List<String> ids) async => [
    const StoreProductRef(
      productId: _monthly,
      platform: StorePlatform.ios,
      planId: 'monthly',
      localizedPrice: '149,99',
    ),
  ];

  @override
  Future<void> startPurchase(StoreProductRef offer) async {}

  @override
  Future<void> restore() async {}

  @override
  Future<void> complete(StorePurchaseUpdate update) async =>
      completed.add(update);
}

class _Verifier implements ServerAdapter {
  @override
  Future<EntitlementStatus?> verify(StorePurchaseEvidence evidence) async =>
      EntitlementStatus(
        state: PurchaseState.entitled,
        userId: _userId,
        appId: 'ostinato',
        productId: evidence.productId,
        lastVerifiedAt: DateTime.now(),
        expiresAt: DateTime.now().add(const Duration(days: 30)),
        source: EntitlementSource.server,
      );
}

class _Account extends MotionAccountClient {
  _Account(SupabaseClient client)
    : super(
        supabase: client,
        app: MotionApp.ostinato,
        emailRedirectTo: 'com.yulalab.ostinato://auth/callback',
      );

  @override
  Future<MotionMembershipStatus> membershipStatus() async =>
      const MotionMembershipStatus(active: false, anyActive: false);

  @override
  Future<MotionAgeStatus> ageStatus() async => _adult;
}

StorePurchaseUpdate _update() => const StorePurchaseUpdate(
  kind: StorePurchaseKind.purchased,
  localHandle: 'handle-1',
  evidence: StorePurchaseEvidence(
    platform: StorePlatform.ios,
    originatingAppId: 'ostinato',
    productId: _monthly,
    verificationData: 'proof',
  ),
);

void main() {
  testWidgets(
    'token refresh (new Session, same userId) does not skip purchase complete()',
    (tester) async {
      final client = SupabaseClient(
        'https://motion.example.invalid',
        'public-test-key',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
      );
      await client.auth.setInitialSession(_session('token-1'));
      final store = _Store();
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(platform: TargetPlatform.iOS),
          home: OstinatoMembershipPage(
            account: _Account(client),
            purchaseAdapter: store,
            serverAdapter: _Verifier(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final before = client.auth.currentSession;
      await client.auth.setInitialSession(_session('token-2'));
      expect(identical(client.auth.currentSession, before), isFalse);
      expect(client.auth.currentUser?.id, _userId);

      store.controller.add(_update());
      await tester.pumpAndSettle();

      expect(store.completed, hasLength(1));
      await tester.pumpWidget(const MaterialApp(home: SizedBox()));
      client.dispose();
    },
  );

  testWidgets(
    'late Ask-to-Buy purchase after the membership page closed is still completed by the root listener',
    (tester) async {
      final client = SupabaseClient(
        'https://motion.example.invalid',
        'public-test-key',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
      );
      await client.auth.setInitialSession(_session('token-1'));
      final store = _Store();
      final account = _Account(client);
      // The app root owns the one listener, not the page.
      final hub = MembershipPurchaseHub(
        account: account,
        store: store,
        server: _Verifier(),
      )..start();
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(platform: TargetPlatform.iOS),
          home: OstinatoMembershipPage(account: account, purchaseHub: hub),
        ),
      );
      await tester.pumpAndSettle();

      // The user leaves; the parent approves later (pending -> purchased).
      await tester.pumpWidget(const MaterialApp(home: SizedBox()));
      store.controller.add(
        const StorePurchaseUpdate(
          kind: StorePurchaseKind.pending,
          localHandle: 'handle-1',
        ),
      );
      store.controller.add(_update());
      await tester.pumpAndSettle();

      expect(store.completed, hasLength(1));
      hub.dispose();
      client.dispose();
    },
  );

  testWidgets('store stream error reaches the outcomes stream', (tester) async {
    final client = SupabaseClient(
      'https://motion.example.invalid',
      'public-test-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    final store = _Store();
    final hub = MembershipPurchaseHub(
      account: _Account(client),
      store: store,
      server: _Verifier(),
    )..start();
    final errors = <Object>[];
    hub.outcomes.listen((_) {}, onError: errors.add);
    store.controller.addError(StateError('store down'));
    await tester.pump();
    expect(errors, hasLength(1));
    hub.dispose();
    client.dispose();
  });

  testWidgets('hub passes a store stream error on as an outcome error', (
    tester,
  ) async {
    final client = SupabaseClient(
      'https://motion.example.invalid',
      'public-test-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    final store = _Store();
    final hub = MembershipPurchaseHub(
      account: _Account(client),
      store: store,
      server: _Verifier(),
    )..start();
    final errors = <Object>[];
    hub.outcomes.listen((_) {}, onError: errors.add);
    store.controller.addError(Exception('store down'));
    await tester.pump();
    expect(errors, hasLength(1));
    hub.dispose();
    client.dispose();
  });

  test('app start-up starts the single purchase listener once', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    // This is the only case that builds the real store adapter (the plugin is
    // one static instance, so it must stay the only one in this file). With no
    // plugin behind the channel, its connect call ends a moment later in a
    // "channel-error" nobody owns: under load that landed inside this test, or
    // just after it had passed. Here the call is taken and stays open, like a
    // Play that is still connecting, so that error does not exist.
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final playAsked = Completer<void>();
    var playConnections = 0;
    messenger.setMockMessageHandler(_playConnect, (_) {
      playConnections++;
      if (!playAsked.isCompleted) playAsked.complete();
      return Completer<ByteData?>().future;
    });
    addTearDown(() => messenger.setMockMessageHandler(_playConnect, null));
    final root = Directory.systemTemp.createTempSync('ostinato_ost119_');
    final client = SupabaseClient(
      'https://motion.example.invalid',
      'public-test-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient((_) async => http.Response('{}', 200)),
    );
    final (_, connection) = await initializeMotionAccount(
      supportDirectory: root,
      startRuntime:
          ({
            required Future<void> Function(String userId) onDeletedAccount,
            required Future<Iterable<String>> Function() localAccountIds,
            required MotionMembershipCache membershipCache,
          }) async => MotionAccountRuntime.forTesting(
            client: client,
            app: MotionApp.ostinato,
            onDeletedAccount: onDeletedAccount,
            localAccountIds: localAccountIds,
            membershipCache: membershipCache,
          ),
    );
    expect(connection.startPurchaseListener, isNotNull);
    connection.startPurchaseListener!();
    connection.startPurchaseListener!();
    // Start-up reached the real store, over one connection. (The plugin is
    // static: this does not count listeners.)
    await playAsked.future;
    expect(playConnections, 1);
    connection.disposeBinding!();
    await client.dispose();
    root.deleteSync(recursive: true);
  });
}
