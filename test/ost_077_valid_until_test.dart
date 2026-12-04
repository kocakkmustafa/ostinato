// OST-077 PR-2 — the membership page shows, for an active member, the date the
// membership is valid until, read (read-only) from the member's OWN entitlement
// row; and, for someone choosing a plan, the free scope line (only when the
// data says every course has the same free level). Price, plan, subscription
// and trial are not touched. The date never decides access: the active answer
// stays the server's `membershipStatus()`; the device clock only HIDES a date
// that is already in the past.
//
// Access rule behind the read (Core pin 92a483d0): RLS `motion_entitlements_
// select_own` (user_id = auth.uid()) plus the column grant `(user_id, app_id,
// store, product_id, state, expires_at, verified_at)`; `original_transaction_
// id` is closed to the client, so it is never selected.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:motion_account/motion_account.dart';
import 'package:motion_entitlements/motion_entitlements.dart';
import 'package:ostinato/app/app_locale.dart';
import 'package:ostinato/app/app_translation_catalog.dart';
import 'package:ostinato/app/course_access.dart';
import 'package:ostinato/app/ostinato_membership_page.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'support/localized_widget_ready.dart';

const _userId = '11111111-1111-1111-1111-111111111111';
const _monthly = 'com.yulalab.ostinato.individual.monthly';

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
  @override
  Stream<StorePurchaseUpdate> get updates => const Stream.empty();
  @override
  Future<List<StoreProductRef>> fetchProducts(List<String> productIds) async =>
      [
        const StoreProductRef(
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
  @override
  Future<EntitlementStatus?> verify(StorePurchaseEvidence evidence) async =>
      null;
}

class _Account extends MotionAccountClient {
  _Account({required SupabaseClient client, required this.active})
    : super(
        supabase: client,
        app: MotionApp.ostinato,
        emailRedirectTo: 'com.yulalab.ostinato://auth/callback',
      );

  final bool active;

  @override
  Future<bool> hasActiveMembership() async => active;

  @override
  Future<MotionMembershipStatus> membershipStatus() async =>
      MotionMembershipStatus(active: active, anyActive: active);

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

typedef _Handler = Future<http.Response> Function(http.Request request);

/// A client whose HTTP transport is [handler]; every request is recorded.
Future<(_Account, List<http.Request>)> _account({
  required bool active,
  required _Handler handler,
}) async {
  final seen = <http.Request>[];
  final client = SupabaseClient(
    'https://motion.example.invalid',
    'public-test-key',
    authOptions: const AuthClientOptions(autoRefreshToken: false),
    httpClient: MockClient((request) {
      seen.add(request);
      return handler(request);
    }),
  );
  await client.auth.setInitialSession(_session());
  return (_Account(client: client, active: active), seen);
}

_Handler _rows(List<Map<String, Object?>> rows) =>
    (request) async => http.Response(
      jsonEncode(rows),
      200,
      headers: {'content-type': 'application/json; charset=utf-8'},
      request: request,
    );

Map<String, Object?> _row(
  String state,
  Object? expiresAt, {
  String app = 'ostinato',
}) => {'app_id': app, 'state': state, 'expires_at': expiresAt};

String _in(int days) =>
    DateTime.now().toUtc().add(Duration(days: days)).toIso8601String();

bool _entitlementCall(http.Request r) =>
    r.url.path.endsWith('/motion_entitlements');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(prepareRootTranslations);

  Future<(_Account, List<http.Request>)> pump(
    WidgetTester t, {
    required bool active,
    required _Handler handler,
  }) async {
    t.view.physicalSize = const Size(390, 2400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final made = await _account(active: active, handler: handler);
    await t.pumpWidget(
      MaterialApp(
        theme: ThemeData(platform: TargetPlatform.iOS),
        locale: const Locale('en'),
        supportedLocales: appSupportedLocales,
        localizationsDelegates: appLocalizationsDelegates,
        home: OstinatoMembershipPage(
          account: made.$1,
          purchaseAdapter: _Store(),
          serverAdapter: _Server(),
        ),
      ),
    );
    await t.pumpAndSettle();
    return made;
  }

  Future<void> down(WidgetTester t, _Account a) async {
    await t.pumpWidget(const MaterialApp(home: SizedBox()));
    a.supabase.dispose();
  }

  /// The sentence the page must show for [iso] (date only, no time).
  String validUntil(WidgetTester t, String iso) {
    final context = t.element(find.byType(OstinatoMembershipPage));
    final date = MaterialLocalizations.of(
      context,
    ).formatMediumDate(DateTime.parse(iso).toLocal());
    return 'Your membership is valid until $date.';
  }

  final anyValidUntil = find.textContaining('Your membership is valid until');
  const activeLine = 'Your membership is active in this app.';

  testWidgets('one read-only GET of exactly three columns, own rows only', (
    t,
  ) async {
    final (a, seen) = await pump(
      t,
      active: true,
      handler: _rows([_row('active', _in(40))]),
    );
    final calls = seen.where(_entitlementCall).toList();
    expect(calls, hasLength(1));
    final r = calls.single;
    expect(r.method, 'GET');
    expect(r.url.queryParameters['select'], 'app_id,state,expires_at');
    expect(r.url.queryParameters['app_id'], 'in.("ostinato","motion_plus")');
    // The closed column and any user filter stay out (RLS scopes the rows).
    expect(r.url.toString(), isNot(contains('original_transaction_id')));
    expect(r.url.queryParameters.containsKey('user_id'), isFalse);
    // No write verb reaches the table.
    expect(
      seen.where((q) => _entitlementCall(q) && q.method != 'GET'),
      isEmpty,
    );
    await down(t, a);
  });

  testWidgets('an active member sees the date (date only, no renewal claim)', (
    t,
  ) async {
    final iso = _in(40);
    final (a, _) = await pump(
      t,
      active: true,
      handler: _rows([_row('active', iso)]),
    );
    expect(find.text(activeLine), findsOneWidget);
    expect(find.text(validUntil(t, iso)), findsOneWidget);
    final shown = t.widget<Text>(anyValidUntil).data!;
    expect(shown.toLowerCase(), isNot(contains('renew')));
    expect(shown, isNot(contains(':')), reason: 'a date, never a time');
    await down(t, a);
  });

  testWidgets('a Motion+ row counts; several rows show the latest date', (
    t,
  ) async {
    final later = _in(300);
    final (a, _) = await pump(
      t,
      active: true,
      handler: _rows([
        _row('active', _in(20)),
        _row('active', later, app: 'motion_plus'),
        _row('active', _in(90)),
      ]),
    );
    expect(find.text(validUntil(t, later)), findsOneWidget);
    await down(t, a);
  });

  for (final (name, rows) in <(String, List<Map<String, Object?>>)>[
    ('grace', [_row('grace', _in(5))]),
    ('expired', [_row('expired', _in(5))]),
    ('revoked', [_row('revoked', _in(5))]),
    ('a date already past on the device clock', [_row('active', _in(-3))]),
    ('no row', const []),
    ('a null date', [_row('active', null)]),
    ('an unreadable date', [_row('active', 'not-a-date')]),
  ]) {
    testWidgets('no date line for $name; no invented date', (t) async {
      final (a, _) = await pump(t, active: true, handler: _rows(rows));
      expect(anyValidUntil, findsNothing);
      expect(find.text(activeLine), findsOneWidget);
      await down(t, a);
    });
  }

  testWidgets('not an active member: nothing is read, no date', (t) async {
    final (a, seen) = await pump(
      t,
      active: false,
      handler: _rows([_row('active', _in(40))]),
    );
    expect(seen.where(_entitlementCall), isEmpty);
    expect(anyValidUntil, findsNothing);
    await down(t, a);
  });

  for (final (name, handler) in <(String, _Handler)>[
    ('offline', (_) async => throw http.ClientException('offline')),
    ('403', (_) async => http.Response('{"message":"denied"}', 403)),
    ('a hung read', (_) => Completer<http.Response>().future),
  ]) {
    testWidgets('$name: no date, no crash, status text unchanged', (t) async {
      final (a, _) = await pump(t, active: true, handler: handler);
      // A hung read gives up after its own short time limit.
      await t.pump(const Duration(seconds: 7));
      await t.pumpAndSettle();
      expect(anyValidUntil, findsNothing);
      expect(find.text(activeLine), findsOneWidget);
      expect(t.takeException(), isNull);
      await down(t, a);
    });
  }

  testWidgets(
    'choosing a plan: the free scope line shows (gtr and ear agree)',
    (t) async {
      final (a, _) = await pump(t, active: false, handler: _rows(const []));
      expect(
        find.text('Level 1 is free · later levels need a membership'),
        findsOneWidget,
      );
      await down(t, a);
    },
  );

  testWidgets('an active member does not get the free scope line', (t) async {
    final (a, _) = await pump(t, active: true, handler: _rows(const []));
    expect(
      find.text('Level 1 is free · later levels need a membership'),
      findsNothing,
    );
    await down(t, a);
  });

  testWidgets('price, plan and store price string are untouched', (t) async {
    final (a, _) = await pump(t, active: false, handler: _rows(const []));
    expect(find.textContaining('₺149,99'), findsOneWidget);
    expect(
      find.byKey(const Key('ostinato-offer-$_monthly-monthly')),
      findsOneWidget,
    );
    await down(t, a);
  });

  group('v1CommonFreeLevel (free-scope line source)', () {
    test('the shipped map: one common free level', () {
      expect(v1CommonFreeLevel(paidFeaturesAvailable: true), 1);
    });
    test('sales closed or no course: no level', () {
      expect(v1CommonFreeLevel(paidFeaturesAvailable: false), isNull);
      expect(
        v1CommonFreeLevel(paidFeaturesAvailable: true, freeStages: const {}),
        isNull,
      );
    });
    test('courses that disagree: no level', () {
      expect(
        v1CommonFreeLevel(
          paidFeaturesAvailable: true,
          freeStages: const {
            'gtr': {'s1'},
            'ear': {'s2'},
          },
        ),
        isNull,
      );
    });
    test('a course with two free stages, none, or a bad id: no level', () {
      for (final stages in const [
        {'s1', 's2'},
        <String>{},
        {'s'},
        {'x1'},
      ]) {
        expect(
          v1CommonFreeLevel(
            paidFeaturesAvailable: true,
            freeStages: {'gtr': stages},
          ),
          isNull,
          reason: '$stages',
        );
      }
    });
  });
}
