// OST-099 (DEN-AE-09, 20, 22): ölçek matrisinin ikinci yarısı: alıştırma, test
// akışı, nota gözlemi, ebeveyn izni, üyelik. `a11y_overflow_scale_test.dart` ile
// aynı donanım (üretim teması, gerçek yazı tipleri, 360×640) ve aynı bekçiler
// (taşma istisnası yok, metin kırpılmıyor). Ağ yok: Supabase istemcisi
// `.invalid` adresli, sahte ağ geçidi ve mağaza.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motion_account/motion_account.dart';
import 'package:motion_entitlements/motion_entitlements.dart';
import 'package:ostinato/app/age_gate_store.dart';
import 'package:ostinato/app/content.dart';
import 'package:ostinato/app/cue_text.dart';
import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/drill/drill_screen.dart';
import 'package:ostinato/app/ostinato_membership_page.dart';
import 'package:ostinato/app/parental_consent/consent_token_store.dart';
import 'package:ostinato/app/parental_consent/parental_consent_controller.dart';
import 'package:ostinato/app/parental_consent/parental_consent_page.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/screens/guitar_note_observation_screen.dart';
import 'package:ostinato/app/test_flow/test_flow_screen.dart';
import 'package:ostinato/app/test_flow/test_flow_store.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'support/largest_text.dart';
import 'support/localized_widget_ready.dart';
import 'support/overflow_rig.dart';

/// Bilinen taşmalar: 'ekran [dil]/ölçek' -> açıklama. Boş; bulgu çıkarsa
/// ayrı bilete bağlanır, literal gerekçeyle burada yazılır.
const Map<String, String> _findings = <String, String>{};

V1Lesson _lesson(String course, String id) => V1Lesson.fromJson(
  jsonDecode(File('content/v1/$course/$id.json').readAsStringSync()),
);

final class _Checks implements V1LessonChecks {
  @override
  Future<Map<String, V1LessonCheck>> load() async => const {};
  @override
  Future<V1LessonCheck> record(
    String lessonId,
    V1CheckEvidence evidence, {
    DateTime? at,
  }) async => V1LessonCheck(
    lessonId: lessonId,
    evidence: evidence,
    at: at ?? DateTime.utc(2026, 12, 3),
  );
}

final class _Flow implements TestFlowProgress {
  @override
  Future<Map<int, TestSectionResult>> load(String lessonId) async => {};
  @override
  Future<TestSectionResult> record(
    String lessonId,
    int index, {
    required bool passed,
    DateTime? at,
  }) async =>
      TestSectionResult(index: index, passed: passed, at: DateTime.utc(2026));
}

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
  _Account({required SupabaseClient client, this.declared = true})
    : super(
        supabase: client,
        app: MotionApp.ostinato,
        emailRedirectTo: 'com.yulalab.ostinato://auth/callback',
      );

  /// OST-085: false gives an account whose age lookup works but that holds no
  /// age declaration (the "birth month and year first" state).
  final bool declared;

  @override
  Future<bool> hasActiveMembership() async => false;
  @override
  Future<MotionMembershipStatus> membershipStatus() async =>
      const MotionMembershipStatus(active: false, anyActive: false);
  @override
  Future<MotionAgeStatus> ageStatus() async {
    if (!declared) {
      return const MotionAgeStatus(
        declaration: null,
        consent: MotionParentalConsent.none,
      );
    }
    return const MotionAgeStatus(
      declaration: MotionAgeDeclaration(
        birthYear: 1990,
        birthMonth: 1,
        countryCode: 'TR',
        policyVersion: MotionAgePolicy.version,
      ),
      consent: MotionParentalConsent.none,
    );
  }
}

const _userId = '11111111-1111-1111-1111-111111111111';

Future<_Account> _undeclaredAccount() {
  return _account(declared: false);
}

Future<_Account> _account({bool declared = true}) async {
  final client = SupabaseClient(
    'https://motion.example.invalid',
    'public-test-key',
    authOptions: const AuthClientOptions(autoRefreshToken: false),
  );
  await client.auth.setInitialSession(
    jsonEncode({
      'access_token': 'local-test-token',
      'token_type': 'bearer',
      'user': {
        'id': _userId,
        'aud': 'authenticated',
        'created_at': '2026-09-24T00:00:00Z',
        'app_metadata': <String, dynamic>{},
      },
    }),
  );
  return _Account(client: client, declared: declared);
}

StoreProductRef _ios(String id) => StoreProductRef(
  productId: id,
  platform: StorePlatform.ios,
  planId: id.endsWith('.yearly') ? 'yearly' : 'monthly',
  localizedPrice: id.endsWith('.yearly') ? '₺999,99' : '₺149,99',
  // O2-059: the longer sentence, with the days that are free.
  freeTrialPeriod: id.endsWith('.yearly') ? 'P7D' : null,
);

class _Gateway implements ParentalConsentGateway {
  _Gateway([this.answer = MotionParentalConsent.denied]);
  final MotionParentalConsent answer;
  @override
  Future<MotionDeviceConsentStatus> request({
    required String deviceToken,
    required String parentEmail,
    required String locale,
  }) async =>
      const MotionDeviceConsentStatus(state: MotionParentalConsent.pending);
  @override
  Future<MotionDeviceConsentStatus> status(String deviceToken) async =>
      MotionDeviceConsentStatus(state: answer);
  @override
  Future<void> signUpUnderThirteen({
    required String email,
    required String password,
    required MotionAgeDeclaration age,
    required String deviceToken,
  }) async {}
}

typedef _Build = Future<Widget> Function(WidgetTester t);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ContentRepository repo;
  late CueTextResolver cue;
  setUpAll(() async {
    await loadRealFonts();
    await prepareRootTranslations();
    repo = await ContentRepository.load();
    cue = await CueTextResolver.load();
  });

  setUp(() {
    pinViewport360x640();
    addTearDown(resetViewport);
  });

  final Map<String, _Build> screens = <String, _Build>{
    'alistirma-drill': (t) async => DrillScreen(
      drill: _lesson('gtr', 'gtr-s2-m09-02').practice.drill!,
      title: 'Drill',
      seed: 11,
    ),
    'test-akisi': (t) async => TestFlowScreen(
      lesson: _lesson('ear', 'ear-s2-m08-06'),
      store: _Flow(),
      checks: _Checks(),
      runPart: (context, part) async => true,
    ),
    'nota-gozlemi': (t) async => const GuitarNoteObservationScreen(),
    'ebeveyn-izni': (t) async {
      final dir = Directory.systemTemp.createTempSync('ost-overflow-consent-');
      addTearDown(() => dir.deleteSync(recursive: true));
      final c = ParentalConsentController(
        gateway: _Gateway(),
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
    },
    // O2-080: the parent has said yes, so the form with its two boxes is open.
    'ebeveyn-izni-onayli': (t) async {
      final dir = Directory.systemTemp.createTempSync('o2-080-consent-');
      addTearDown(() => dir.deleteSync(recursive: true));
      final tokens = ConsentTokenStore(directory: dir);
      final c = ParentalConsentController(
        gateway: _Gateway(MotionParentalConsent.approved),
        tokenStore: tokens,
        markBlocked: () => AgeGateStore(directory: dir).markBlocked(),
        locale: 'tr',
      );
      addTearDown(c.dispose);
      await t.runAsync(() async {
        await tokens.readOrCreate();
        await c.refresh();
      });
      expect(c.phase, ConsentPhase.approved);
      return ParentalConsentPage(
        controller: c,
        clock: () => DateTime(2026, 11, 16),
        countryCode: 'tr',
      );
    },
    'uyelik-teklif': (t) async {
      final account = (await t.runAsync(_account))!;
      return OstinatoMembershipPage(
        account: account,
        purchaseAdapter: _Store([
          _ios('com.yulalab.ostinato.individual.monthly'),
          _ios('com.yulalab.ostinato.individual.yearly'),
        ]),
        serverAdapter: _Server(),
      );
    },
    // OST-085: the sentence and the button shown instead of the plans.
    'uyelik-yas-once': (t) async {
      final account = (await t.runAsync(_undeclaredAccount))!;
      return OstinatoMembershipPage(
        account: account,
        purchaseAdapter: _Store(const []),
        serverAdapter: _Server(),
        accountPageBuilder: (_) => const SizedBox(),
      );
    },
  };

  for (final s in screens.entries) {
    for (final lang in overflowLanguages) {
      for (final (scale, width) in overflowCases) {
        final id = '${s.key} [$lang]/${scale}x$width';
        testWidgets('$id${_findings.containsKey(id) ? ' [BULGU]' : ''}', (
          t,
        ) async {
          final home = await s.value(t);
          await pumpOverflowScreen(
            t,
            screen: home,
            repo: repo,
            cue: cue,
            language: lang,
            scale: scale,
            width: width,
          );
          // Asenkron yükleme (ürünler, durum) gerçek IO ile bitsin.
          await t.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 250)),
          );
          await t.pump();
          await t.pump(const Duration(milliseconds: 300));
          if (s.key == 'ebeveyn-izni-onayli') {
            // A chosen month and year, shown in their boxes.
            for (final (value, isMonth) in [(11, true), (2014, false)]) {
              final box = find.byWidgetPredicate(
                (w) =>
                    w is DropdownButton<int> &&
                    (w.items!.first.value == 1) == isMonth,
              );
              // The list builds only what is near the screen.
              await t.scrollUntilVisible(
                box,
                200,
                scrollable: find.byType(Scrollable).first,
              );
              expect(box, findsOneWidget, reason: id);
              t.widget<DropdownButton<int>>(box).onChanged!(value);
              await t.pump();
              expect(t.widget<DropdownButton<int>>(box).value, value);
            }
          }
          final error = t.takeException();
          final clipped = clippedParagraphs(t);
          if (s.key == 'uyelik-yas-once') {
            // The measured screen must really be the age-first state.
            expect(
              find.byKey(const Key('ostinato-membership-age-first')),
              findsOneWidget,
              reason: id,
            );
          }
          clipped.addAll(await faultsToTheEnd(t));
          await t.pumpWidget(const SizedBox());
          await t.pump();
          expect(error, isNull, reason: '$id: taşma/istisna: $error');
          expect(clipped, isEmpty, reason: '$id: kırpılan metin: $clipped');
        }, skip: _findings.containsKey(id));
      }
    }
  }
}
