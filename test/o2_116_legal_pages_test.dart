// O2-116: the membership page opens the terms and the privacy page in the
// language of the app. The site has Turkish without a language in the path and
// the 13 others under their own tag.
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motion_account/motion_account.dart';
import 'package:motion_entitlements/motion_entitlements.dart';
import 'package:ostinato/app/app_locale.dart';
import 'package:ostinato/app/app_translation_catalog.dart';
import 'package:ostinato/app/ostinato_membership_page.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'support/localized_widget_ready.dart';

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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(prepareRootTranslations);

  test('no other file of the app writes an address of the site', () {
    final written = [
      for (final f in Directory('lib').listSync(recursive: true))
        if (f is File &&
            f.path.endsWith('.dart') &&
            f.readAsStringSync().contains('https://yulalab.com'))
          f.path,
    ];
    expect(written, ['lib/app/legal_pages.dart']);
  });

  testWidgets('terms and privacy open in each of the 14 languages', (t) async {
    const channel = MethodChannel('plugins.flutter.io/url_launcher');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final opened = <String>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method != 'launch') return null;
      opened.add((call.arguments as Map)['url'] as String);
      return true;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    t.view.physicalSize = const Size(390, 3200);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final client = SupabaseClient(
      'https://motion.example.invalid',
      'public-test-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );

    expect(ostinatoSupportedLocales, hasLength(14));
    for (final locale in ostinatoSupportedLocales) {
      final tag = canonicalLanguageTag(locale);
      opened.clear();
      await t.pumpWidget(
        MaterialApp(
          key: ValueKey(tag),
          locale: locale,
          supportedLocales: appSupportedLocales,
          localizationsDelegates: appLocalizationsDelegates,
          home: OstinatoMembershipPage(
            account: MotionAccountClient(
              supabase: client,
              app: MotionApp.ostinato,
              emailRedirectTo: 'com.yulalab.ostinato://auth/callback',
            ),
            purchaseAdapter: _Store(),
            serverAdapter: _Server(),
          ),
        ),
      );
      await t.pumpAndSettle();
      final context = t.element(find.byType(OstinatoMembershipPage));
      for (final label in [
        MotionAccountString.termsOfUse,
        MotionAccountString.privacyPolicyTitle,
      ]) {
        final link = find.widgetWithText(
          TextButton,
          MotionAccountLocalizations.of(context).text(label),
        );
        await t.ensureVisible(link);
        await t.tap(link);
        await t.pumpAndSettle();
      }
      final site = tag == 'tr'
          ? 'https://yulalab.com'
          : 'https://yulalab.com/$tag';
      expect(opened, ['$site/terms', '$site/privacy/motion'], reason: tag);
    }
    await t.pumpWidget(const SizedBox());
    // Not awaited: its Future does not end in the fake time of a widget test.
    unawaited(client.dispose());
  });
}
