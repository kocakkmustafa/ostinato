// OST-100 (DEN-AE-16): hesap/üyelik, ebeveyn izni, ilk üç dakika, nota gözlemi
// ekranlarına dört erişilebilirlik kılavuzu. Üretim teması. Ağ yok: Supabase
// istemcisi `.invalid` adresli, sahte ağ geçidi ve mağaza. Bulgu çıkarsa
// `_findings` içine literal açıklamayla yazılır.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motion_account/motion_account.dart';
import 'package:motion_entitlements/motion_entitlements.dart';
import 'package:ostinato/app/age_gate_store.dart';
import 'package:ostinato/app/app_theme.dart';
import 'package:ostinato/app/first_minutes/first_three_minutes_screen.dart';
import 'package:ostinato/app/motion_account_bootstrap.dart'
    show AccountStartupFailure;
import 'package:ostinato/app/ostinato_membership_page.dart';
import 'package:ostinato/app/parental_consent/consent_token_store.dart';
import 'package:ostinato/app/parental_consent/parental_consent_controller.dart';
import 'package:ostinato/app/parental_consent/parental_consent_page.dart';
import 'package:ostinato/app/screens/guitar_note_observation_screen.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'support/labeled_control_guideline.dart';
import 'support/localized_widget_ready.dart';

/// Bilinen ürün bulguları: 'ekran/kılavuz' -> açıklama (skip nedeni).
const Map<String, String> _findings = <String, String>{};

final Map<String, AccessibilityGuideline Function()> _guidelines =
    <String, AccessibilityGuideline Function()>{
      'android-hedef': () => androidTapTargetGuideline,
      'ios-hedef': () => iOSTapTargetGuideline,
      'etiketli-hedef': () => labeledTapTargetGuideline,
      'metin-kontrast': () => textContrastGuideline,
      'etiketli-kontrol': () => labeledControlGuideline,
    };

const _userId = '11111111-1111-1111-1111-111111111111';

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
  _Store(this.offers);
  final List<StoreProductRef> offers;
  @override
  Stream<StorePurchaseUpdate> get updates => const Stream.empty();
  @override
  Future<List<StoreProductRef>> fetchProducts(List<String> productIds) async =>
      offers;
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

Future<_Account> _account({required bool active}) async {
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
  localizedPrice: id.endsWith('.yearly') ? '₺999,99' : '₺149,99',
);

class _Gateway implements ParentalConsentGateway {
  _Gateway(this.state);
  final MotionParentalConsent state;
  @override
  Future<MotionDeviceConsentStatus> request({
    required String deviceToken,
    required String parentEmail,
    required String locale,
  }) async =>
      const MotionDeviceConsentStatus(state: MotionParentalConsent.pending);
  @override
  Future<MotionDeviceConsentStatus> status(String deviceToken) async =>
      MotionDeviceConsentStatus(state: state);
  @override
  Future<void> signUpUnderThirteen({
    required String email,
    required String password,
    required MotionAgeDeclaration age,
    required String deviceToken,
  }) async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(prepareRootTranslations);

  setUp(() {
    final view = TestWidgetsFlutterBinding.ensureInitialized()
        .platformDispatcher
        .views
        .first;
    view.physicalSize = const Size(390, 844);
    view.devicePixelRatio = 1.0;
    addTearDown(view.resetPhysicalSize);
    addTearDown(view.resetDevicePixelRatio);
  });

  Future<void> guideline(
    WidgetTester t,
    String id,
    AccessibilityGuideline g,
    Brightness b,
    Widget home,
  ) async {
    final handle = t.ensureSemantics();
    await t.runAsync(() async {
      await t.pumpWidget(
        MaterialApp(theme: OstinatoThemes.forBrightness(b), home: home),
      );
      await Future<void>.delayed(const Duration(milliseconds: 250));
    });
    await t.pump();
    await t.pump(const Duration(milliseconds: 300));
    expect(t.takeException(), isNull, reason: '$id: kurulum istisnasız');
    expect(find.byType(Scaffold), findsWidgets, reason: '$id: çizildi');
    await expectLater(t, meetsGuideline(g));
    handle.dispose();
    await t.pumpWidget(const SizedBox());
    await t.pump();
  }

  // Üretim teması (`OstinatoThemes`), açık VE koyu.
  for (final b in Brightness.values) {
    for (final g in _guidelines.entries) {
      void screen(String name, Future<Widget> Function(WidgetTester) build) {
        final id = '$name/${b.name}/${g.key}';
        testWidgets('$id${_findings.containsKey(id) ? ' [BULGU]' : ''}', (
          t,
        ) async {
          final home = await t.runAsync(() => build(t));
          await guideline(t, id, g.value(), b, home!);
        }, skip: _findings.containsKey(id));
      }

      screen('uyelik-teklif', (t) async {
        final account = await _account(active: false);
        return OstinatoMembershipPage(
          account: account,
          purchaseAdapter: _Store([
            _ios('com.yulalab.ostinato.individual.monthly'),
            _ios('com.yulalab.ostinato.individual.yearly'),
          ]),
          serverAdapter: _Server(),
        );
      });

      screen('uyelik-aktif', (t) async {
        final account = await _account(active: true);
        return OstinatoMembershipPage(
          account: account,
          purchaseAdapter: _Store(const []),
          serverAdapter: _Server(),
        );
      });

      for (final state in const [
        MotionParentalConsent.approved,
        MotionParentalConsent.denied,
      ]) {
        screen('ebeveyn-izni-${state.name}', (t) async {
          final dir = Directory.systemTemp.createTempSync('ost-a11y-consent-');
          addTearDown(() => dir.deleteSync(recursive: true));
          final c = ParentalConsentController(
            gateway: _Gateway(state),
            tokenStore: ConsentTokenStore(directory: dir),
            markBlocked: () => AgeGateStore(directory: dir).markBlocked(),
            locale: 'tr',
          );
          addTearDown(c.dispose);
          return ParentalConsentPage(
            controller: c,
            clock: () => DateTime(2026, 11, 16),
            countryCode: 'tr',
          );
        });
      }

      screen(
        'ilk-uc-dakika',
        (t) async => FirstThreeMinutesScreen(
          onOpenLibrary: () {},
          portBuilder: (_) => null,
          nowUs: () => 0,
        ),
      );

      screen('nota-gozlemi', (t) async => const GuitarNoteObservationScreen());

      // Kendi MaterialApp'ini kurar; açık/koyu sistem parlaklığına göre seçer.
      testWidgets('hesap-baslatma-hatasi/${b.name}/${g.key}', (t) async {
        final handle = t.ensureSemantics();
        t.platformDispatcher.platformBrightnessTestValue = b;
        addTearDown(t.platformDispatcher.clearPlatformBrightnessTestValue);
        await t.pumpWidget(const AccountStartupFailure());
        await t.pump();
        expect(t.takeException(), isNull);
        await expectLater(t, meetsGuideline(g.value()));
        handle.dispose();
      });
    }
  }
}
