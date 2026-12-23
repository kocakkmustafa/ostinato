// O2-059: one account, one store and one server for the purchase tests. The
// store and the server are played; every rule under test is the app's own.
import 'dart:async';
import 'dart:convert';

import 'package:motion_account/motion_account.dart';
import 'package:motion_entitlements/motion_entitlements.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const alice = '11111111-1111-1111-1111-111111111111';
const bob = '22222222-2222-2222-2222-222222222222';
const monthly = 'com.yulalab.ostinato.individual.monthly';
const yearly = 'com.yulalab.ostinato.individual.yearly';

String sessionOf(String id) => jsonEncode({
  'access_token': 'local-test-token',
  'token_type': 'bearer',
  'user': {
    'id': id,
    'aud': 'authenticated',
    'created_at': '2026-09-24T00:00:00Z',
    'app_metadata': <String, dynamic>{},
  },
});

StoreProductRef plan(
  String planId,
  String price, {
  String? trial,
  String? productId,
}) => StoreProductRef(
  productId: productId ?? (planId == 'yearly' ? yearly : monthly),
  platform: StorePlatform.ios,
  planId: planId,
  localizedPrice: price,
  freeTrialPeriod: trial,
);

/// One store event. [purchase] names the purchase, [handle] this delivery.
StorePurchaseUpdate event(
  StorePurchaseKind kind, {
  String handle = 'local-1',
  String purchase = 'purchase-1',
}) => StorePurchaseUpdate(
  kind: kind,
  localHandle: handle,
  evidence:
      kind == StorePurchaseKind.purchased || kind == StorePurchaseKind.restored
      ? StorePurchaseEvidence(
          platform: StorePlatform.ios,
          originatingAppId: 'ostinato',
          productId: monthly,
          verificationData: 'proof-of-$purchase',
          transactionId: purchase,
        )
      : null,
);

class FakeStore implements PurchaseAdapter {
  final controller = StreamController<StorePurchaseUpdate>.broadcast();
  final completed = <String>[];
  final bought = <StoreProductRef>[];
  int restores = 0;
  int fetches = 0;
  List<StoreProductRef> plans = [
    plan('monthly', '₺149,99'),
    plan('yearly', '₺999,99'),
  ];

  /// While set, the prices wait for it.
  Completer<void>? priceGate;
  Object? priceError;
  Object? restoreError;

  /// While set, "Restore purchases" waits for it.
  Completer<void>? restoreGate;

  /// What the store hands over when it is asked.
  List<StorePurchaseUpdate> held = [];

  @override
  Stream<StorePurchaseUpdate> get updates => controller.stream;

  @override
  Future<List<StoreProductRef>> fetchProducts(List<String> productIds) async {
    fetches++;
    final answer = plans;
    await priceGate?.future;
    if (priceError case final error?) throw error;
    return answer;
  }

  /// While set, a payment is asked for and does not start.
  Object? buyError;

  @override
  Future<void> startPurchase(StoreProductRef offer) async {
    bought.add(offer);
    if (buyError case final error?) throw error;
  }

  @override
  Future<void> restore() async {
    restores++;
    await restoreGate?.future;
    if (restoreError case final error?) throw error;
    held.forEach(controller.add);
  }

  /// While set, the store answers "finished" only after it.
  Completer<void>? completeGate;
  Object? completeError;

  @override
  Future<void> complete(StorePurchaseUpdate update) async {
    await completeGate?.future;
    if (completeError case final error?) throw error;
    completed.add(update.localHandle);
  }
}

enum Answer { active, ended, ageRequired, offline, refused, conflict }

class FakeServer implements ServerAdapter {
  Answer answer = Answer.active;
  final asked = <StorePurchaseEvidence>[];

  /// The server's clock; the page tests run on the real one of the computer.
  DateTime verifiedAt = DateTime.utc(2026, 12);

  /// While set, the answer waits for it.
  Completer<void>? gate;

  @override
  Future<EntitlementStatus?> verify(StorePurchaseEvidence evidence) async {
    asked.add(evidence);
    final now = answer;
    await gate?.future;
    switch (now) {
      case Answer.ageRequired:
        // "Restore purchases" never asks for an age.
        if (evidence.restoreRequested == false) {
          throw const MotionPurchaseAgeRequired();
        }
      case Answer.offline:
        throw StateError('offline');
      case Answer.refused:
        throw const FunctionsHttpException(status: 403);
      case Answer.conflict:
        throw const MotionPurchaseAccountConflict();
      case Answer.active || Answer.ended:
        break;
    }
    return EntitlementStatus(
      state: now == Answer.ended
          ? PurchaseState.notEntitled
          : PurchaseState.entitled,
      userId: alice,
      appId: 'ostinato',
      productId: evidence.productId,
      lastVerifiedAt: verifiedAt,
      expiresAt: DateTime.utc(2100),
      source: EntitlementSource.server,
    );
  }
}

class FakeCheck implements NewPurchaseCheck {
  NewPurchasePermission answer = NewPurchasePermission.allowed;

  /// While set, the answer waits for it.
  Completer<void>? gate;
  int asked = 0;

  @override
  Future<NewPurchasePermission> newPurchasePermission() async {
    asked++;
    await gate?.future;
    return answer;
  }
}

const declared = MotionAgeStatus(
  declaration: MotionAgeDeclaration(
    birthYear: 1990,
    birthMonth: 1,
    countryCode: 'TR',
    policyVersion: MotionAgePolicy.version,
  ),
  consent: MotionParentalConsent.none,
);
const undeclared = MotionAgeStatus(
  declaration: null,
  consent: MotionParentalConsent.none,
);

class FakeAccount extends MotionAccountClient {
  FakeAccount(SupabaseClient client)
    : super(
        supabase: client,
        app: MotionApp.ostinato,
        emailRedirectTo: 'com.yulalab.ostinato://auth/callback',
      );

  bool active = false;

  /// True: the membership question fails.
  bool offline = false;

  /// What the phone remembers of an earlier answer.
  bool remembered = false;
  MotionAgeStatus age = declared;
  int refreshed = 0;
  int asked = 0;

  /// While set, the membership answer waits for it.
  Completer<void>? gate;

  @override
  Future<bool> hasActiveMembership() async => (await membershipStatus()).active;

  @override
  Future<MotionMembershipStatus> membershipStatus() async {
    asked++;
    final now = active;
    await gate?.future;
    if (offline) throw StateError('offline');
    return MotionMembershipStatus(active: now, anyActive: now);
  }

  @override
  Future<MotionMembershipStatus> refreshMembershipStatus() {
    refreshed++;
    return membershipStatus();
  }

  @override
  Future<MotionMembershipStatus?> cachedMembershipStatus() async => remembered
      ? const MotionMembershipStatus(active: true, anyActive: true)
      : null;

  @override
  Future<MotionAgeStatus> ageStatus() async => age;
}

Future<SupabaseClient> clientFor(String? userId) async {
  final client = SupabaseClient(
    'https://motion.example.invalid',
    'public-test-key',
    authOptions: const AuthClientOptions(autoRefreshToken: false),
  );
  if (userId != null) await client.auth.setInitialSession(sessionOf(userId));
  return client;
}
