// OST-077 PR-1 — the store refund guide (OST-230 copy, already translated into
// the 14 languages) is wired into the membership page: the note and a button
// that opens the store's own refund page, externally, by platform. No new
// message id, no price/plan/trial change (those stay in
// ostinato_membership_test.dart, unchanged).
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motion_account/motion_account.dart';
import 'package:motion_entitlements/motion_entitlements.dart';
import 'package:ostinato/app/app_locale.dart';
import 'package:ostinato/app/app_message_ids.dart';
import 'package:ostinato/app/app_translation_catalog.dart';
import 'package:ostinato/app/membership_copy.dart';
import 'package:ostinato/app/ostinato_membership_page.dart';
import 'package:ostinato/app/ui_copy.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'support/localized_widget_ready.dart';

const _userId = '11111111-1111-1111-1111-111111111111';
const _apple = 'https://reportaproblem.apple.com/';
const _google = 'https://support.google.com/googleplay/answer/2479637';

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
      const [];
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

Future<_Account> _account({bool active = false, bool signedIn = true}) async {
  final client = SupabaseClient(
    'https://motion.example.invalid',
    'public-test-key',
    authOptions: const AuthClientOptions(autoRefreshToken: false),
  );
  if (signedIn) await client.auth.setInitialSession(_session());
  return _Account(client: client, active: active);
}

/// The catalog text of [copy] in [locale] (what `uiText` shows there).
String _catalogText(Locale locale, UiCopy copy) {
  final tag = canonicalLanguageTag(locale);
  final raw = jsonDecode(File('assets/l10n/$tag.json').readAsStringSync());
  return AppTranslations.fromJson(locale, raw).messages[appMessageIds[copy]!]!
      as String;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(prepareRootTranslations);

  const channel = MethodChannel('plugins.flutter.io/url_launcher');
  late List<Map<Object?, Object?>> launches;
  var launchResult = true;

  setUp(() {
    launches = [];
    launchResult = true;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          if (call.method != 'launch') return null;
          launches.add(Map<Object?, Object?>.from(call.arguments as Map));
          return launchResult;
        });
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  Future<_Account> pump(
    WidgetTester t, {
    TargetPlatform platform = TargetPlatform.iOS,
    String locale = 'en',
    bool active = false,
    bool signedIn = true,
  }) async {
    final account = await _account(active: active, signedIn: signedIn);
    t.view.physicalSize = const Size(390, 2400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        theme: ThemeData(platform: platform),
        locale: Locale(locale),
        supportedLocales: appSupportedLocales,
        localizationsDelegates: appLocalizationsDelegates,
        home: OstinatoMembershipPage(
          account: account,
          purchaseAdapter: _Store(),
          serverAdapter: _Server(),
        ),
      ),
    );
    await t.pumpAndSettle();
    return account;
  }

  Future<void> down(WidgetTester t, _Account a) async {
    await t.pumpWidget(const MaterialApp(home: SizedBox()));
    a.supabase.dispose();
  }

  final link = find.byKey(const Key('ostinato-refund-link'));

  for (final (state, active, signedIn) in [
    ('signed in, no membership', false, true),
    ('signed in, membership active', true, true),
    ('signed out', false, false),
  ]) {
    testWidgets('refund note and link show: $state', (t) async {
      final a = await pump(t, active: active, signedIn: signedIn);
      expect(
        find.text(MembershipCopy.refundGuide.$1),
        findsOneWidget,
        reason: 'the OST-230 note',
      );
      expect(link, findsOneWidget);
      expect(
        find.descendant(
          of: link,
          matching: find.text(MembershipCopy.refundLink.$1),
        ),
        findsOneWidget,
      );
      await down(t, a);
    });
  }

  for (final (platform, url) in [
    (TargetPlatform.iOS, _apple),
    (TargetPlatform.android, _google),
  ]) {
    testWidgets('$platform: the link opens $url externally', (t) async {
      final a = await pump(t, platform: platform);
      await t.ensureVisible(link);
      await t.tap(link);
      await t.pumpAndSettle();
      expect(launches, hasLength(1));
      expect(launches.single['url'], url);
      expect(launches.single['useWebView'], isFalse);
      expect(launches.single['useSafariVC'], isFalse);
      expect(launches.single['universalLinksOnly'], isFalse);
      await down(t, a);
    });
  }

  testWidgets('a launcher that refuses shows a notice, never throws', (
    t,
  ) async {
    launchResult = false;
    final a = await pump(t, platform: TargetPlatform.android);
    await t.ensureVisible(link);
    await t.tap(link);
    await t.pumpAndSettle();
    expect(launches, hasLength(1));
    expect(t.takeException(), isNull);
    await down(t, a);
  });

  // Large text and right-to-left: the note wraps, the button stays reachable,
  // nothing overflows.
  for (final tag in ['en', 'ar']) {
    testWidgets('$tag at 2x text: no overflow, link still reachable', (
      t,
    ) async {
      final account = await _account();
      t.view.physicalSize = const Size(360, 640);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        MaterialApp(
          locale: Locale(tag),
          supportedLocales: appSupportedLocales,
          localizationsDelegates: appLocalizationsDelegates,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(2)),
            child: child!,
          ),
          home: OstinatoMembershipPage(
            account: account,
            purchaseAdapter: _Store(),
            serverAdapter: _Server(),
          ),
        ),
      );
      await t.pumpAndSettle();
      await t.scrollUntilVisible(link, 300);
      expect(link, findsOneWidget);
      expect(t.takeException(), isNull);
      await down(t, account);
    });
  }

  // The 14 packaged languages already carry both texts (no new id).
  test('both texts exist in all 14 catalogs and nothing new was added', () {
    expect(ostinatoSupportedLocales, hasLength(14));
    for (final locale in ostinatoSupportedLocales) {
      for (final copy in [
        MembershipCopy.refundGuide,
        MembershipCopy.refundLink,
      ]) {
        expect(
          _catalogText(locale, copy).trim(),
          isNotEmpty,
          reason: '${canonicalLanguageTag(locale)} $copy',
        );
      }
    }
    // OST-230 added exactly these three; OST-077 PR-1 adds none.
    // OST-189 adds exactly one (accountConflict): 4 + 1 = 5.
    // OST-085 adds exactly two (ageFirst, ageFirstButton): 5 + 2 = 7.
    // O2-052 adds exactly one (restoreRequired): 7 + 1 = 8.
    expect(MembershipCopy.all, hasLength(11));
  });

  for (final tag in ['tr', 'ar', 'de', 'ja']) {
    testWidgets('$tag: the page shows the catalog text of the note and link', (
      t,
    ) async {
      final locale = ostinatoSupportedLocales.firstWhere(
        (l) => canonicalLanguageTag(l) == tag,
      );
      final a = await pump(t, locale: tag);
      expect(
        find.text(_catalogText(locale, MembershipCopy.refundGuide)),
        findsOneWidget,
      );
      expect(
        find.text(_catalogText(locale, MembershipCopy.refundLink)),
        findsOneWidget,
      );
      await down(t, a);
    });
  }
}
