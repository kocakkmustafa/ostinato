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

import 'support/account_delete_fixture.dart';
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

/// OST-216 sabotaj örneği: bilerek kusurlu hesap formu. Alanlar etiketli ama
/// 12 px'lik, etiketsiz bir düğme var (etiketsiz hedef; `labeledTapTargetGuideline`
/// ile doğrulanır). Gerçek formla aynı metinleri taşır, ama bu tanık yalnız
/// `expectRed` ile çalışır; [_expectSignInForm] / [_openRegisterForm]
/// doğrulamalarından geçirilmez.
class _DefectiveAccountForm extends StatefulWidget {
  const _DefectiveAccountForm();
  @override
  State<_DefectiveAccountForm> createState() => _DefectiveAccountFormState();
}

class _DefectiveAccountFormState extends State<_DefectiveAccountForm> {
  bool _register = false;
  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(_register ? 'Create account' : 'Sign in'),
          const TextField(decoration: InputDecoration(labelText: 'Email')),
          const TextField(
            obscureText: true,
            decoration: InputDecoration(labelText: 'Password'),
          ),
          if (_register)
            const SizedBox(
              key: ValueKey('motion-birth-year'),
              height: 48,
              child: Text('Birth year'),
            ),
          FilledButton(
            onPressed: () {},
            child: Text(_register ? 'Create account' : 'Sign in'),
          ),
          TextButton(
            onPressed: () => setState(() => _register = !_register),
            child: Text(
              _register ? 'I already have an account' : 'Create a new account',
            ),
          ),
          IconButton(
            onPressed: () {},
            iconSize: 12,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
            icon: const Icon(Icons.help_outline),
          ),
        ],
      ),
    ),
  );
}

/// Hesap sayfası, Ostinato'nun KENDİ sarmalaması üzerinden
/// ([bindMotionAccountRuntime].pageBuilder), çıkış yapmış oturumda: giriş formu.
/// Bağlantı gerçek `bindMotionAccountRuntime` ile kurulur (fixture içinde);
/// aktarım sahte HTTP, Auth/runtime/istemci gerçek Core. Temizlik, çağıranın
/// verdiği [cleanups] listesine eklenir ve test sonunda çalışır.
Future<Widget> _wrappedAccountForm(
  WidgetTester t,
  List<Future<void> Function(WidgetTester)> cleanups,
) async {
  final h = await AccountDeleteFixture.create();
  cleanups.add((tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(() async {
      h.connection.disposeBinding!();
      await h.close(runtimeAlreadyDisposed: true);
    });
  });
  await h.signOut();
  return Builder(builder: h.connection.pageBuilder);
}

/// Boş/yanlış sayfa kılavuzu kendiliğinden geçerdi: giriş formu GERÇEKTEN açık.
Future<void> _expectSignInForm(WidgetTester t) async {
  expect(
    find.widgetWithText(TextField, 'Email'),
    findsOneWidget,
    reason: 'giriş formu: e-posta alanı',
  );
  expect(
    find.widgetWithText(TextField, 'Password'),
    findsOneWidget,
    reason: 'giriş formu: şifre alanı',
  );
  expect(
    find.widgetWithText(FilledButton, 'Sign in'),
    findsOneWidget,
    reason: 'giriş formu: giriş düğmesi',
  );
}

/// Kayıt formuna geçer (kullanıcının dokunuşu) ve yaş alanıyla açıldığını doğrular.
Future<void> _openRegisterForm(WidgetTester t) async {
  await _expectSignInForm(t);
  await t.tap(find.text('Create a new account'));
  await t.pumpAndSettle();
  expect(
    find.byKey(const ValueKey('motion-birth-year')),
    findsOneWidget,
    reason: 'kayıt formu: doğum yılı alanı',
  );
  expect(
    find.widgetWithText(FilledButton, 'Create account'),
    findsOneWidget,
    reason: 'kayıt formu: hesap oluştur düğmesi',
  );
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
    Widget home, {
    // Ekranı kılavuza sokmadan önce kullanıcı adımı (ör. kayıt formuna geçiş)
    // ve "gerçekten o form açık" doğrulaması: boş bir sayfa kılavuzu
    // kendiliğinden geçerdi (anlamsız yeşil olmasın).
    Future<void> Function(WidgetTester)? after,
  }) async {
    final handle = t.ensureSemantics();
    await t.runAsync(() async {
      await t.pumpWidget(
        MaterialApp(theme: OstinatoThemes.forBrightness(b), home: home),
      );
      await Future<void>.delayed(const Duration(milliseconds: 250));
    });
    await t.pump();
    await t.pump(const Duration(milliseconds: 300));
    if (after != null) await after(t);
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
      void screen(
        String name,
        Future<Widget> Function(WidgetTester) build, {
        Future<void> Function(WidgetTester)? after,
      }) {
        final id = '$name/${b.name}/${g.key}';
        testWidgets('$id${_findings.containsKey(id) ? ' [BULGU]' : ''}', (
          t,
        ) async {
          final home = await t.runAsync(() => build(t));
          await guideline(t, id, g.value(), b, home!, after: after);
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

      // OST-216: kayıt + giriş formu (MotionAccountPage, Ostinato sarmalaması).
      for (final form in <(String, Future<void> Function(WidgetTester))>[
        ('hesap-giris', _expectSignInForm),
        ('hesap-kayit', _openRegisterForm),
      ]) {
        final id = '${form.$1}/${b.name}/${g.key}';
        testWidgets('$id [gerçek sarmalama]', (t) async {
          final cleanups = <Future<void> Function(WidgetTester)>[];
          try {
            final home = await t.runAsync(
              () => _wrappedAccountForm(t, cleanups),
            );
            await guideline(t, id, g.value(), b, home!, after: form.$2);
          } finally {
            for (final c in cleanups) {
              await c(t);
            }
          }
        });
      }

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

  // Sabotaj tanıkları: her kılavuz, bilinçli kusurlu bir parçayı GERÇEKTEN
  // kırmızı yapar. Bu olmasa yukarıdaki yeşiller "kılavuz hiçbir şeyi
  // yakalamıyor" ihtimalinden ayırt edilemezdi. Kalıcıdır; silme.
  group('sabotaj tanıkları (kılavuz kusuru yakalar)', () {
    Future<void> expectRed(
      WidgetTester t,
      Widget body,
      AccessibilityGuideline g,
    ) async {
      final handle = t.ensureSemantics();
      await t.pumpWidget(
        MaterialApp(
          theme: OstinatoThemes.forBrightness(Brightness.light),
          home: body,
        ),
      );
      await t.pump();
      expect(t.takeException(), isNull);
      await expectLater(t, doesNotMeetGuideline(g));
      handle.dispose();
    }

    testWidgets('etiketsiz dokunulabilir düğme → etiketli-hedef kırmızı', (
      t,
    ) async {
      await expectRed(
        t,
        Scaffold(
          body: Center(
            child: IconButton(onPressed: () {}, icon: const Icon(Icons.close)),
          ),
        ),
        labeledTapTargetGuideline,
      );
    });

    // Not: Flutter, görünüm kenarına değen düğümleri atlar; küçük hedef bu
    // yüzden ORTADA durur (kenarda kırmızı olmaz, tanık boş kalırdı).
    testWidgets('12 px hedef → android-hedef kırmızı', (t) async {
      await expectRed(
        t,
        Scaffold(
          body: Align(
            alignment: Alignment.center,
            child: Semantics(
              label: 'küçük',
              button: true,
              onTap: () {},
              child: const SizedBox(width: 12, height: 12),
            ),
          ),
        ),
        androidTapTargetGuideline,
      );
    });

    testWidgets('12 px hedef → ios-hedef kırmızı', (t) async {
      await expectRed(
        t,
        Scaffold(
          body: Align(
            alignment: Alignment.center,
            child: Semantics(
              label: 'küçük',
              button: true,
              onTap: () {},
              child: const SizedBox(width: 12, height: 12),
            ),
          ),
        ),
        iOSTapTargetGuideline,
      );
    });

    testWidgets('beyaz üstünde açık gri metin → metin-kontrast kırmızı', (
      t,
    ) async {
      await expectRed(
        t,
        const Scaffold(
          backgroundColor: Colors.white,
          body: Center(
            child: Text(
              'Düşük kontrast',
              style: TextStyle(color: Color(0xFFCCCCCC), fontSize: 14),
            ),
          ),
        ),
        textContrastGuideline,
      );
    });

    testWidgets('etiketsiz anahtar → etiketli-kontrol kırmızı', (t) async {
      await expectRed(
        t,
        Scaffold(
          body: Center(child: Switch(value: false, onChanged: (_) {})),
        ),
        labeledControlGuideline,
      );
    });

    testWidgets('kusurlu hesap formu (etiketsiz ikon düğmesi) kırmızı', (
      t,
    ) async {
      await expectRed(
        t,
        const _DefectiveAccountForm(),
        labeledTapTargetGuideline,
      );
    });
  });
}
