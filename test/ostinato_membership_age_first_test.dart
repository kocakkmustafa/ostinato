// OST-085 (client slice 1): an account with no age declaration is asked for
// its birth month and year before a purchase can start.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motion_account/motion_account.dart';
import 'package:motion_entitlements/motion_entitlements.dart';
import 'package:ostinato/app/membership_copy.dart';
import 'package:ostinato/app/membership_resume.dart';
import 'package:ostinato/app/ostinato_membership_page.dart';
import 'package:ostinato/app/ostinato_release_policy.dart';
import 'package:ostinato/app/parental_consent/purchase_rule.dart';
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

class _Store implements PurchaseAdapter {
  final requested = <List<String>>[];
  StoreProductRef? purchased;
  var restored = 0;

  @override
  Stream<StorePurchaseUpdate> get updates => const Stream.empty();

  @override
  Future<List<StoreProductRef>> fetchProducts(List<String> productIds) async {
    requested.add(productIds);
    return [_ios(_monthly), _ios(_yearly)];
  }

  @override
  Future<void> startPurchase(StoreProductRef offer) async => purchased = offer;

  @override
  Future<void> restore() async => restored++;

  @override
  Future<void> complete(StorePurchaseUpdate update) async {}
}

class _Server implements ServerAdapter {
  @override
  Future<EntitlementStatus?> verify(StorePurchaseEvidence evidence) async =>
      null;
}

const _declared = MotionAgeStatus(
  declaration: MotionAgeDeclaration(
    birthYear: 1990,
    birthMonth: 1,
    countryCode: 'TR',
    policyVersion: MotionAgePolicy.version,
  ),
  consent: MotionParentalConsent.none,
);
const _undeclared = MotionAgeStatus(
  declaration: null,
  consent: MotionParentalConsent.none,
);

class _Account extends MotionAccountClient {
  _Account({required SupabaseClient client, required this.active})
    : super(
        supabase: client,
        app: MotionApp.ostinato,
        emailRedirectTo: 'com.yulalab.ostinato://auth/callback',
      );

  bool active;

  /// Null makes the age lookup fail.
  MotionAgeStatus? age = _undeclared;

  @override
  Future<bool> hasActiveMembership() async => active;

  @override
  Future<MotionMembershipStatus> membershipStatus() async =>
      MotionMembershipStatus(active: active, anyActive: active);

  @override
  Future<MotionAgeStatus> ageStatus() async {
    final value = age;
    if (value == null) throw StateError('age lookup failed');
    return value;
  }
}

Future<_Account> _account({bool active = false}) async {
  final client = SupabaseClient(
    'https://motion.example.invalid',
    'public-test-key',
    authOptions: const AuthClientOptions(autoRefreshToken: false),
  );
  await client.auth.setInitialSession(_session());
  return _Account(client: client, active: active);
}

StoreProductRef _ios(String id) => StoreProductRef(
  productId: id,
  platform: StorePlatform.ios,
  planId: id.endsWith('.yearly') ? 'yearly' : 'monthly',
  localizedPrice: id.endsWith('.yearly') ? '999,99' : '149,99',
);

const _ageSentence = Key('ostinato-membership-age-first');
const _ageButton = Key('ostinato-membership-age-first-button');

Future<void> _pump(
  WidgetTester tester,
  _Account account,
  _Store store, {
  MembershipResume? resume,
  bool withAccountPage = true,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: ThemeData(platform: TargetPlatform.iOS),
      home: OstinatoMembershipPage(
        account: account,
        resume: resume,
        purchaseAdapter: store,
        serverAdapter: _Server(),
        accountPageBuilder: withAccountPage
            ? (context) => Scaffold(
                appBar: AppBar(),
                body: TextButton(
                  key: const Key('fake-declare'),
                  onPressed: () {
                    account.age = _declared;
                    Navigator.of(context).pop();
                  },
                  child: const Text('fake account page'),
                ),
              )
            : null,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _end(WidgetTester tester, _Account account) async {
  await tester.pumpWidget(const MaterialApp(home: SizedBox()));
  account.supabase.dispose();
}

void main() {
  group('ostinatoPurchaseDecision, declaration answer', () {
    final today = DateTime(2026, 11, 16);
    MotionAgeStatus status(int year) => MotionAgeStatus(
      declaration: MotionAgeDeclaration(
        birthYear: year,
        birthMonth: 5,
        countryCode: 'TR',
        policyVersion: MotionAgePolicy.version,
      ),
      consent: MotionParentalConsent.none,
    );
    ({bool restricted, bool storeDecides, bool declarationMissing}) decide(
      MotionAgeStatus? age, {
      bool open = false,
    }) => ostinatoPurchaseDecision(
      age,
      today,
      ostinatoTeenPurchasePolicy,
      parentalConsentOpen: open,
    );

    test('declared adult and teen: never missing, rule unchanged', () {
      for (final year in [1990, 2011]) {
        final d = decide(status(year));
        expect(d.declarationMissing, isFalse, reason: '$year');
        expect(d.restricted, decide(status(year), open: true).restricted);
      }
      expect(decide(status(1990)).restricted, isFalse);
    });

    test('under 13: restricted with the flag closed, never missing', () {
      final closed = decide(status(2018));
      expect(closed.restricted, isTrue);
      expect(closed.declarationMissing, isFalse);
      final open = decide(status(2018), open: true);
      expect(open.restricted, isTrue);
      expect(open.declarationMissing, isFalse);
    });

    test('failed lookup (null) answers exactly as before', () {
      expect(decide(null), (
        restricted: false,
        storeDecides: false,
        declarationMissing: false,
      ));
    });

    test('lookup worked but no declaration: declarationMissing', () {
      final d = decide(_undeclared);
      expect(d.declarationMissing, isTrue);
      expect(d.restricted, isFalse);
      expect(decide(_undeclared, open: true).declarationMissing, isTrue);
    });
  });

  group('membership page, undeclared account', () {
    testWidgets('non-member: no offers, sentence and button, button opens '
        'the account page, coming back with a declaration shows the offers', (
      tester,
    ) async {
      final account = await _account();
      final store = _Store();
      await _pump(tester, account, store);
      expect(store.requested, isEmpty);
      expect(find.widgetWithText(FilledButton, 'Choose'), findsNothing);
      expect(find.byKey(_ageSentence), findsOneWidget);
      expect(find.text(MembershipCopy.ageFirst.$1), findsOneWidget);
      expect(find.text(MembershipCopy.ageFirstButton.$1), findsOneWidget);
      // Restore does not depend on the offers.
      await tester.tap(find.text('Restore purchases'));
      await tester.pumpAndSettle();
      expect(store.restored, 1);

      await tester.tap(find.byKey(_ageButton));
      await tester.pumpAndSettle();
      expect(find.text('fake account page'), findsOneWidget);
      await tester.tap(find.byKey(const Key('fake-declare')));
      await tester.pumpAndSettle();
      expect(find.byKey(_ageSentence), findsNothing);
      expect(find.widgetWithText(FilledButton, 'Choose'), findsNWidgets(2));
      expect(store.requested, hasLength(1));
      await _end(tester, account);
    });

    testWidgets('no account page given: the button does nothing', (
      tester,
    ) async {
      final account = await _account();
      await _pump(tester, account, _Store(), withAccountPage: false);
      await tester.tap(find.byKey(_ageButton));
      await tester.pumpAndSettle();
      expect(find.byKey(_ageSentence), findsOneWidget);
      await _end(tester, account);
    });

    testWidgets('active member sees the membership as today', (tester) async {
      final account = await _account(active: true);
      await _pump(tester, account, _Store());
      expect(find.byKey(_ageSentence), findsNothing);
      expect(find.byKey(_ageButton), findsNothing);
      expect(
        find.text('Your membership is active in this app.'),
        findsOneWidget,
      );
      expect(find.text('Restore purchases'), findsOneWidget);
      await _end(tester, account);
    });

    testWidgets('a resumed purchase intent does not call the store', (
      tester,
    ) async {
      final account = await _account();
      final store = _Store();
      final resume = MembershipResume()
        ..hold(
          const MembershipIntent.purchase(
            productId: _monthly,
            planId: 'monthly',
          ),
        );
      await _pump(tester, account, store, resume: resume);
      expect(store.purchased, isNull);
      expect(store.requested, isEmpty);
      expect(resume.pending, isNull);
      expect(find.byKey(_ageSentence), findsOneWidget);
      await _end(tester, account);
    });

    testWidgets('a failed age lookup behaves as today (offers show)', (
      tester,
    ) async {
      final account = await _account()
        ..age = null;
      final store = _Store();
      await _pump(tester, account, store);
      expect(find.byKey(_ageSentence), findsNothing);
      expect(find.widgetWithText(FilledButton, 'Choose'), findsNWidgets(2));
      await tester.tap(find.widgetWithText(FilledButton, 'Choose').first);
      await tester.pump();
      await tester.pump();
      expect(store.purchased?.productId, _monthly);
      await _end(tester, account);
    });

    testWidgets('a declared adult still buys', (tester) async {
      final account = await _account()
        ..age = _declared;
      final store = _Store();
      await _pump(tester, account, store);
      expect(find.byKey(_ageSentence), findsNothing);
      await tester.tap(find.widgetWithText(FilledButton, 'Choose').first);
      await tester.pump();
      await tester.pump();
      expect(store.purchased?.productId, _monthly);
      await _end(tester, account);
    });
  });
}
