// O2-052: the store subscription of a deleted account moves to another account
// only after the person presses "Restore purchases". The app therefore tells
// the server for every store event whether it answers that button. An event
// the store delivers by itself never carries the mark; when the server says a
// restore is needed, the page says so in one sentence and names the button.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motion_account/motion_account.dart';
import 'package:motion_entitlements/motion_entitlements.dart';
import 'package:ostinato/app/app_locale.dart';
import 'package:ostinato/app/app_translation_catalog.dart';
import 'package:ostinato/app/membership_copy.dart';
import 'package:ostinato/app/membership_purchase_hub.dart';
import 'package:ostinato/app/ostinato_membership_page.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'support/localized_widget_ready.dart';

const _userId = '11111111-1111-1111-1111-111111111111';
const _otherUserId = '22222222-2222-2222-2222-222222222222';
const _monthly = 'com.yulalab.ostinato.individual.monthly';

const _sentence =
    'This store subscription is not linked to your account yet. To use it '
    'here, choose “Restore purchases”.';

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

StorePurchaseUpdate _event(
  StorePurchaseKind kind, [
  String handle = 'local-1',
]) => StorePurchaseUpdate(
  kind: kind,
  localHandle: handle,
  evidence: const StorePurchaseEvidence(
    platform: StorePlatform.ios,
    originatingAppId: 'ostinato',
    productId: _monthly,
    verificationData: 'store-signed-proof',
  ),
);

class _Store implements PurchaseAdapter {
  final controller = StreamController<StorePurchaseUpdate>.broadcast();
  final completed = <String>[];

  /// What the store hands over while `restore()` runs.
  List<StorePurchaseUpdate> onRestore = const [];
  Completer<void>? restoreGate;
  Object? restoreError;
  Object? purchaseError;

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
  Future<void> startPurchase(StoreProductRef offer) async {
    if (purchaseError case final error?) throw error;
  }

  @override
  Future<void> restore() async {
    onRestore.forEach(controller.add);
    await restoreGate?.future;
    if (restoreError case final error?) throw error;
  }

  @override
  Future<void> complete(StorePurchaseUpdate update) async =>
      completed.add(update.localHandle);
}

/// Answers like the server for the purchase of a deleted account: it moves
/// only when the request says the person asked for it.
class _Server implements ServerAdapter {
  final asked = <bool?>[];
  bool conflict = false;
  bool ended = false;

  @override
  Future<EntitlementStatus?> verify(StorePurchaseEvidence evidence) async {
    asked.add(evidence.restoreRequested);
    if (conflict) throw const MotionPurchaseAccountConflict();
    if (evidence.restoreRequested == false && !ended) {
      throw const MotionPurchaseRestoreRequired();
    }
    return EntitlementStatus(
      state: ended ? PurchaseState.notEntitled : PurchaseState.entitled,
      userId: _userId,
      appId: 'ostinato',
      productId: evidence.productId,
      lastVerifiedAt: DateTime.utc(2026, 12, 22, 11),
      expiresAt: DateTime.utc(2100),
      source: EntitlementSource.server,
    );
  }
}

class _Account extends MotionAccountClient {
  bool active = false;
  _Account(SupabaseClient client)
    : super(
        supabase: client,
        app: MotionApp.ostinato,
        emailRedirectTo: 'com.yulalab.ostinato://auth/callback',
      );

  @override
  Future<bool> hasActiveMembership() async => active;

  @override
  Future<MotionMembershipStatus> membershipStatus() async =>
      MotionMembershipStatus(active: active, anyActive: active);

  @override
  Future<MotionMembershipStatus> refreshMembershipStatus() async =>
      membershipStatus();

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

Future<SupabaseClient> _client({bool signedIn = true}) async {
  final client = SupabaseClient(
    'https://motion.example.invalid',
    'public-test-key',
    authOptions: const AuthClientOptions(autoRefreshToken: false),
  );
  if (signedIn) await client.auth.setInitialSession(_session());
  return client;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(prepareRootTranslations);

  group('hub', () {
    late SupabaseClient client;
    late _Store store;
    late _Server server;
    late MembershipPurchaseHub hub;
    late DateTime now;
    late List<MembershipPurchaseOutcome> seen;

    setUp(() async {
      client = await _client();
      store = _Store();
      server = _Server();
      now = DateTime.utc(2026, 12, 22, 12);
      hub = MembershipPurchaseHub(
        account: _Account(client),
        store: store,
        server: server,
        now: () => now,
      )..start();
      seen = [];
      hub.outcomes.listen(seen.add);
    });

    tearDown(() async {
      hub.dispose();
      await client.dispose();
      await store.controller.close();
    });

    Future<void> deliver(StorePurchaseUpdate update) async {
      store.controller.add(update);
      await pumpEventQueue();
    }

    test(
      'an event by itself says "not asked" and is left with the store',
      () async {
        for (final kind in [
          StorePurchaseKind.purchased,
          StorePurchaseKind.restored,
        ]) {
          await deliver(_event(kind));
        }
        expect(server.asked, [false, false]);
        expect(store.completed, isEmpty);
        expect(seen, hasLength(2));
        for (final outcome in seen) {
          expect(outcome.restoreRequired, isTrue);
          expect(outcome.verified, isNull);
          expect(outcome.conflict, isFalse);
          expect(outcome.failed, isNot(true));
        }
      },
    );

    test(
      'the same event again is refused again, then the button works',
      () async {
        await deliver(_event(StorePurchaseKind.purchased));
        await deliver(_event(StorePurchaseKind.purchased));
        expect(server.asked, [false, false]);
        store.onRestore = [_event(StorePurchaseKind.restored, 'local-2')];
        await hub.restore();
        await pumpEventQueue();
        expect(server.asked, [false, false, true]);
        expect(seen.last.verified, isNotNull);
        expect(store.completed, ['local-2']);
      },
    );

    test('an event that arrives a moment after the restore call still answers '
        'the button; much later it does not', () async {
      await hub.restore();
      now = now.add(const Duration(seconds: 30));
      await deliver(_event(StorePurchaseKind.restored));
      now = now.add(const Duration(minutes: 5));
      await deliver(_event(StorePurchaseKind.restored));
      expect(server.asked, [true, false]);
    });

    test('a slow store (sign-in sheet) does not close the window', () async {
      store.restoreGate = Completer<void>();
      final pressed = hub.restore();
      now = now.add(const Duration(minutes: 10));
      await deliver(_event(StorePurchaseKind.restored));
      store.restoreGate!.complete();
      await pressed;
      await deliver(_event(StorePurchaseKind.restored));
      expect(server.asked, [true, true]);
    });

    test('a purchase event during the restore stays unmarked', () async {
      store.onRestore = [_event(StorePurchaseKind.purchased)];
      await hub.restore();
      await pumpEventQueue();
      expect(server.asked, [false]);
    });

    test('the button of one person says nothing for the next one on the same '
        'phone', () async {
      await hub.restore();
      await client.auth.setInitialSession(_session(_otherUserId));
      await deliver(_event(StorePurchaseKind.restored));
      expect(server.asked, [false]);
    });

    test('the refusal is remembered for its account until a restore', () async {
      expect(hub.restoreRequired, isFalse);
      await deliver(_event(StorePurchaseKind.purchased));
      expect(hub.restoreRequired, isTrue);
      await client.auth.setInitialSession(_session(_otherUserId));
      expect(hub.restoreRequired, isFalse);
      await client.auth.setInitialSession(_session());
      expect(hub.restoreRequired, isTrue);
      await hub.restore();
      expect(hub.restoreRequired, isTrue, reason: 'nothing was restored yet');
      await deliver(_event(StorePurchaseKind.restored));
      expect(hub.restoreRequired, isFalse);
    });

    test(
      'a right that ended meanwhile is finished and asks for nothing',
      () async {
        await deliver(_event(StorePurchaseKind.purchased));
        expect(store.completed, isEmpty);
        server.ended = true;
        await deliver(_event(StorePurchaseKind.purchased));
        expect(store.completed, ['local-1']);
        expect(hub.restoreRequired, isFalse);
        expect(seen.last.verified, isNull);
      },
    );

    test('a purchase of another living account ends the request', () async {
      await deliver(_event(StorePurchaseKind.purchased));
      server.conflict = true;
      await deliver(_event(StorePurchaseKind.purchased));
      expect(hub.restoreRequired, isFalse);
    });

    test('signed out, the button marks nothing', () async {
      final guest = await _client(signedIn: false);
      final guestHub = MembershipPurchaseHub(
        account: _Account(guest),
        store: store,
        server: server,
      );
      hub.dispose();
      guestHub.start();
      await guestHub.restore();
      await guest.auth.setInitialSession(_session());
      await deliver(_event(StorePurchaseKind.restored));
      expect(server.asked, [false]);
      guestHub.dispose();
      await guest.dispose();
    });

    test('a failed store call is passed on; what it did deliver counts as '
        'asked for', () async {
      store
        ..onRestore = [_event(StorePurchaseKind.restored)]
        ..restoreError = StateError('store');
      await expectLater(hub.restore(), throwsStateError);
      await pumpEventQueue();
      expect(server.asked, [true]);
    });
  });

  Future<(_Store, _Server)> page(
    WidgetTester t, {
    String tag = 'en',
    double textScale = 1,
    StorePurchaseUpdate? early,
    bool active = false,
  }) async {
    t.view.physicalSize = const Size(390, 6000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final client = await _client();
    final store = _Store();
    final server = _Server();
    final account = _Account(client)..active = active;
    // The app root's hub: it listens from launch, before the page opens.
    final hub = MembershipPurchaseHub(
      account: account,
      store: store,
      server: server,
    )..start();
    if (early != null) {
      store.controller.add(early);
      await t.pump();
      expect(server.asked, [false]);
    }
    final locale = ostinatoSupportedLocales.firstWhere(
      (l) => canonicalLanguageTag(l) == tag,
    );
    await t.pumpWidget(
      MaterialApp(
        theme: ThemeData(platform: TargetPlatform.iOS),
        locale: locale,
        supportedLocales: appSupportedLocales,
        localizationsDelegates: appLocalizationsDelegates,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: OstinatoMembershipPage(account: account, purchaseHub: hub),
      ),
    );
    await t.pumpAndSettle();
    addTearDown(() async {
      await t.pumpWidget(const MaterialApp(home: SizedBox()));
      hub.dispose();
      unawaited(client.dispose());
      unawaited(store.controller.close());
    });
    return (store, server);
  }

  testWidgets('page: the sentence shows after an event by itself, the button '
      'restores and the sentence goes', (t) async {
    final (store, server) = await page(t);
    store.controller.add(_event(StorePurchaseKind.purchased));
    await t.pumpAndSettle();
    expect(find.text(_sentence), findsOneWidget);
    // Nothing was opened and the plans are still there.
    expect(find.textContaining('₺149,99'), findsOneWidget);

    store.onRestore = [_event(StorePurchaseKind.restored, 'local-2')];
    await t.tap(find.widgetWithText(OutlinedButton, 'Restore purchases'));
    await t.pumpAndSettle();
    expect(server.asked, [false, true]);
    expect(store.completed, ['local-2']);
    expect(find.text(_sentence), findsNothing);
    expect(find.textContaining('₺149,99'), findsNothing);
  });

  testWidgets('page: a refusal from before it opened is shown, and again when '
      'the store refuses the plan it already holds', (t) async {
    final (store, server) = await page(
      t,
      early: _event(StorePurchaseKind.purchased),
    );
    expect(find.text(_sentence), findsOneWidget);

    store.purchaseError = StateError('storekit_duplicate_product_object');
    await t.tap(find.widgetWithText(FilledButton, 'Choose'));
    await t.pumpAndSettle();
    expect(find.text(_sentence), findsOneWidget);

    store
      ..purchaseError = null
      ..controller.add(_event(StorePurchaseKind.canceled));
    await t.pumpAndSettle();
    expect(find.text(_sentence), findsNothing);
    store.controller.add(_event(StorePurchaseKind.failed));
    await t.pumpAndSettle();
    expect(find.text(_sentence), findsOneWidget);

    store.onRestore = [_event(StorePurchaseKind.restored, 'local-2')];
    await t.tap(find.widgetWithText(OutlinedButton, 'Restore purchases'));
    await t.pumpAndSettle();
    expect(server.asked, [false, true]);
    expect(find.text(_sentence), findsNothing);
  });

  testWidgets('page: a member never sees the sentence', (t) async {
    final (store, _) = await page(
      t,
      early: _event(StorePurchaseKind.purchased),
      active: true,
    );
    expect(find.text(_sentence), findsNothing);
    store.controller.add(_event(StorePurchaseKind.purchased));
    await t.pumpAndSettle();
    expect(find.text(_sentence), findsNothing);
  });

  // In every language the sentence names the button with the very words that
  // stand on it.
  for (final locale in ostinatoSupportedLocales) {
    final tag = canonicalLanguageTag(locale);
    testWidgets('$tag: own sentence, the words of the button, large text', (
      t,
    ) async {
      final (store, _) = await page(t, tag: tag, textScale: 2);
      store.controller.add(_event(StorePurchaseKind.purchased));
      await t.pumpAndSettle();
      final button = MotionAccountLocalizations.of(
        t.element(find.byType(OstinatoMembershipPage)),
      ).text(MotionAccountString.restorePurchases);
      expect(find.widgetWithText(OutlinedButton, button), findsOneWidget);
      final said = t
          .widget<Text>(
            find.byKey(const Key('ostinato-membership-restore-required')),
          )
          .data!;
      expect(said, contains(button));
      expect(said, isNot(contains('{v0}')));
      if (tag != 'en') {
        expect(
          said,
          isNot(MembershipCopy.restoreRequired.$1.replaceAll('{v0}', button)),
        );
      }
      expect(t.takeException(), isNull);
    });
  }
}
