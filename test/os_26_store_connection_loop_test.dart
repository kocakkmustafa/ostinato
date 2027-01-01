// OS-26: a Google Play that is not there is asked a few times, never for ever.
// The plugin answers "service disconnected" with a new connection and asks
// again, without looking whether that connection was refused: one question for
// the store's country connected thousands of times a minute until the app
// ended. The plugin's own classes run here down to the messages it sends to the
// phone; only the phone's answers are played.
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_android/billing_client_wrappers.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';
// The messages are the plugin's inside; the played phone speaks them.
// ignore: implementation_imports
import 'package:in_app_purchase_android/src/messages.g.dart';
import 'package:motion_account/motion_account.dart' show MotionAccountPage;
import 'package:motion_entitlements/motion_entitlements.dart';
import 'package:ostinato/app/motion_account_bootstrap.dart';
import 'package:ostinato/app/play_pending_billing.dart';

import 'support/account_delete_fixture.dart';

const _prefix = 'dev.flutter.pigeon.in_app_purchase_android.';
const _codec = InAppPurchaseApi.pigeonChannelCodec;

/// More connections than any case may make. The played phone falls silent
/// there, so an endless loop is a red count and not a test that hangs.
const _far = 200;

/// The phone's half of the plugin over a store that is there or not.
class _Phone {
  /// Whether a connection is taken; if not it is refused, as on a phone
  /// without Google Play.
  bool there = false;
  bool ready = false;

  /// The service goes away while the next question is on its way.
  bool losesNext = false;
  final calls = <String>[];

  int count(String name) => calls.where((c) => c == name).length;

  void install() {
    for (final name in [
      'startConnection',
      'isReady',
      'endConnection',
      'queryPurchasesAsync',
      'queryProductDetailsAsync',
      'launchBillingFlow',
      'acknowledgePurchase',
      'getBillingConfigAsync',
    ]) {
      _messenger.setMockMessageHandler('${_prefix}InAppPurchaseApi.$name', (_) {
        calls.add(name);
        if (count('startConnection') > _far) {
          return Completer<ByteData?>().future;
        }
        return Future.value(_codec.encodeMessage([_answer(name)]));
      });
    }
  }

  PlatformBillingResult _result([PlatformBillingResponse? code]) =>
      PlatformBillingResult(
        responseCode:
            code ??
            (ready
                ? PlatformBillingResponse.ok
                : PlatformBillingResponse.serviceDisconnected),
        debugMessage: '',
      );

  Object? _answer(String name) {
    if (losesNext && !name.endsWith('Connection') && name != 'isReady') {
      losesNext = ready = false;
      scheduleMicrotask(tellLost);
    }
    switch (name) {
      case 'endConnection':
        ready = false;
      case 'startConnection':
        ready = there;
        return _result(
          there ? null : PlatformBillingResponse.billingUnavailable,
        );
      case 'isReady':
        return ready;
      case 'queryPurchasesAsync':
        return PlatformPurchasesResponse(
          billingResult: _result(),
          purchases: [if (ready) _paid],
        );
      case 'queryProductDetailsAsync':
        return PlatformProductDetailsResponse(
          billingResult: _result(),
          productDetails: [],
          unfetchedProductList: [],
        );
      case 'getBillingConfigAsync':
        return PlatformBillingConfigResponse(
          billingResult: _result(),
          countryCode: ready ? 'TR' : '',
        );
      case 'launchBillingFlow' || 'acknowledgePurchase':
        return _result();
    }
    return null;
  }

  static final _paid = PlatformPurchase(
    packageName: 'com.yulalab.ostinato',
    purchaseTime: 0,
    purchaseToken: 'aaaa',
    signature: '',
    products: ['ostinato_individual'],
    isAutoRenewing: true,
    originalJson: '{}',
    developerPayload: '',
    isAcknowledged: false,
    quantity: 1,
    purchaseState: PlatformPurchaseState.purchased,
  );

  void _tell(String name, Object? what) =>
      ServicesBinding.instance.channelBuffers.push(
        '${_prefix}InAppPurchaseCallbackApi.$name',
        _codec.encodeMessage([what]),
        (_) {},
      );

  void tellLost() => _tell('onBillingServiceDisconnected', 0);

  void tellPaid() => _tell(
    'onPurchasesUpdated',
    PlatformPurchasesResponse(
      billingResult: _result(PlatformBillingResponse.ok),
      purchases: [_paid],
    ),
  );
}

TestDefaultBinaryMessenger get _messenger =>
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('the store', _store);

  testWidgets(
    'the pages that need the country ask through this store on Android, and '
    'as Core does on an iPhone',
    (t) async {
      final h = (await t.runAsync(AccountDeleteFixture.create))!;
      final connection = bindMotionAccountRuntime(
        h.runtime,
        deletionCoordinator: h.coordinator,
        clearLocalData: (_) async {},
      );
      late BuildContext host;
      await t.pumpWidget(
        Builder(
          builder: (context) {
            host = context;
            return const SizedBox();
          },
        ),
      );
      final page = connection.pageBuilder(host);
      await t.pumpWidget(MaterialApp(home: page));
      expect(
        t
            .widget<MotionAccountPage>(find.byType(MotionAccountPage))
            .storefrontCountry,
        defaultTargetPlatform == TargetPlatform.android
            ? PlayPendingBilling.storefrontCountry
            : motionStorefrontCountry,
      );
      // The parent page opens from inside; its call is read.
      final source = File(
        'lib/app/motion_account_bootstrap.dart',
      ).readAsStringSync();
      final call = source.substring(source.indexOf('ParentalConsentPage('));
      expect(
        call.substring(0, call.indexOf(';')),
        contains('storefrontCountry: storefrontCountry'),
      );
      await t.pumpWidget(const SizedBox());
      connection.disposeBinding!();
      await t.runAsync(() => h.close(runtimeAlreadyDisposed: true));
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.android,
      TargetPlatform.iOS,
    }),
  );
}

void _store() {
  late _Phone phone;
  setUp(() {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    phone = _Phone()..install();
  });
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  /// The plugin is made only once in a run, so later cases begin with a store
  /// that has just been found again.
  Future<PlayPendingBilling> connected() async {
    final billing = PlayPendingBilling.connected(currentUserId: () => null);
    phone.there = true;
    expect(await billing.isAvailable(), isTrue);
    phone.calls.clear();
    return billing;
  }

  test('a refused store and its country: one connection, not a loop', () async {
    PlayPendingBilling.connected(currentUserId: () => null);
    await pumpEventQueue();
    expect(phone.count('startConnection'), 1);
    // As Core's own account page asks, and as the app's pages ask.
    expect(await motionStorefrontCountry(), isNull);
    await pumpEventQueue();
    expect(phone.count('startConnection'), 1);
    expect(await PlayPendingBilling.storefrontCountry(), isNull);
    await pumpEventQueue();
    expect(phone.count('startConnection'), 1);
    expect(phone.count('getBillingConfigAsync'), lessThan(10));
  });

  test('a store that goes away in the middle of a question and stays away: '
      'the question fails, nothing goes on behind it', () async {
    final billing = await connected();
    final purchase = GooglePlayPurchaseDetails.fromPurchase(
      const PurchaseWrapper(
        orderId: 'order-1',
        packageName: 'com.yulalab.ostinato',
        purchaseTime: 0,
        purchaseToken: 'aaaa',
        signature: '',
        products: ['ostinato_individual'],
        isAutoRenewing: true,
        originalJson: '{}',
        isAcknowledged: false,
        purchaseState: PurchaseStateWrapper.purchased,
      ),
    ).single;
    final plan = ProductDetails(
      id: 'ostinato_individual',
      title: '',
      description: '',
      price: '1',
      rawPrice: 1,
      currencyCode: 'EUR',
    );
    for (final (name, ask) in <(String, Future<Object?> Function())>[
      (
        'plans',
        () async {
          // The plugin puts the failure into its answer.
          final answer = await billing.queryProductDetails({'x'});
          if (answer.error case final error?) throw StateError(error.code);
          return answer;
        },
      ),
      ('restore', billing.restorePurchases),
      (
        'payment',
        () => billing.buyNonConsumable(
          purchaseParam: PurchaseParam(productDetails: plan),
        ),
      ),
      // Not "done": the hub keeps the purchase and tells the store again.
      ('finish', () => billing.completePurchase(purchase)),
    ]) {
      phone.there = true;
      expect(await billing.isAvailable(), isTrue, reason: name);
      phone.calls.clear();
      phone
        ..there = false
        ..losesNext = true;
      await expectLater(ask(), throwsA(anything), reason: name);
      await pumpEventQueue();
      // The plugin's own one after the loss.
      expect(phone.count('startConnection'), 1, reason: name);
      final asked = phone.calls.length;
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(phone.calls, hasLength(asked), reason: '$name: still going on');
    }
  });

  test('a store that is lost for a moment: the question is answered', () async {
    final billing = await connected();
    phone.losesNext = true;
    final answer = await billing.queryProductDetails({'x'});
    expect(answer.error, isNull);
    expect(phone.count('startConnection'), 1);
    phone.losesNext = true;
    expect(await PlayPendingBilling.storefrontCountry(), 'TR');
    expect(phone.count('startConnection'), 2);
  });

  test('a payment is told once', () async {
    final billing = await connected();
    final told = <PurchaseDetails>[];
    final listener = billing.purchaseStream.listen(told.addAll);
    addTearDown(listener.cancel);
    phone.tellPaid();
    await pumpEventQueue();
    expect(told, hasLength(1));
    expect(told.single.status, PurchaseStatus.purchased);
  });
}
