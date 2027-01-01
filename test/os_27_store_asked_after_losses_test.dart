// OS-27: the plugin's own tries after a loss come later each time and end. A
// person who asks does not wait for them: a membership page that is open with
// its plans buys, and loads its plans again, as soon as Google Play is back.
// The plugin and the adapter are the real ones; the phone's answers are played.
import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:in_app_purchase_android/billing_client_wrappers.dart';
import 'package:in_app_purchase_android/in_app_purchase_android.dart';
// The messages are the plugin's inside; the played phone speaks them.
// ignore: implementation_imports
import 'package:in_app_purchase_android/src/messages.g.dart';
import 'package:motion_entitlements/motion_entitlements.dart';
import 'package:ostinato/app/play_pending_billing.dart';

import 'support/o2_059_rig.dart';

const _prefix = 'dev.flutter.pigeon.in_app_purchase_android.';
const _codec = InAppPurchaseApi.pigeonChannelCodec;

class _Phone {
  /// Whether a connection is taken; if not it is refused.
  bool there = true;
  bool ready = false;

  /// A connection that was taken breaks again at once.
  bool breaks = false;
  int _handle = 0;

  /// The phone's half keeps the plans it has loaded, also when a connection
  /// ends, and sells no other.
  final _plans = <String>{};
  final calls = <String>[];

  int count(String name) => calls.where((c) => c == name).length;

  void install(TestDefaultBinaryMessenger messenger) {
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
      messenger.setMockMessageHandler('${_prefix}InAppPurchaseApi.$name', (
        message,
      ) async {
        calls.add(name);
        final said = _codec.decodeMessage(message) as List?;
        return _codec.encodeMessage([_answer(name, said)]);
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

  Object? _answer(String name, List<Object?>? said) {
    switch (name) {
      case 'startConnection':
        _handle = said!.first! as int;
        ready = there;
        if (there && breaks) Timer(const Duration(milliseconds: 20), lose);
        return _result(
          there ? null : PlatformBillingResponse.billingUnavailable,
        );
      case 'endConnection':
        ready = false;
      case 'isReady':
        return ready;
      case 'queryPurchasesAsync':
        return PlatformPurchasesResponse(
          billingResult: _result(),
          purchases: [],
        );
      case 'queryProductDetailsAsync':
        // One-time products are asked for apart; there are none.
        final subs =
            (said!.first! as List)
                .cast<PlatformQueryProduct>()
                .first
                .productType ==
            PlatformProductType.subs;
        if (ready && subs) _plans.add(monthly);
        return PlatformProductDetailsResponse(
          billingResult: _result(),
          productDetails: [if (ready && subs) _plan],
          unfetchedProductList: [],
        );
      case 'getBillingConfigAsync':
        return PlatformBillingConfigResponse(
          billingResult: _result(),
          countryCode: ready ? 'TR' : '',
        );
      case 'launchBillingFlow':
        final what = said!.first! as PlatformBillingFlowParams;
        expectSync(
          _plans,
          contains(what.product),
          reason: 'a plan it never saw',
        );
        return _result();
      case 'acknowledgePurchase':
        return _result();
    }
    return null;
  }

  static final _plan = PlatformProductDetails(
    description: '',
    name: '',
    productId: monthly,
    productType: PlatformProductType.subs,
    title: '',
    subscriptionOfferDetails: [
      PlatformSubscriptionOfferDetails(
        basePlanId: 'monthly',
        offerToken: 'token',
        offerTags: [],
        pricingPhases: [
          PlatformPricingPhase(
            billingCycleCount: 0,
            recurrenceMode: PlatformRecurrenceMode.infiniteRecurring,
            priceAmountMicros: 1000000,
            billingPeriod: 'P1M',
            formattedPrice: '€1',
            priceCurrencyCode: 'EUR',
          ),
        ],
      ),
    ],
  );

  void lose() {
    ready = false;
    ServicesBinding.instance.channelBuffers.push(
      '${_prefix}InAppPurchaseCallbackApi.onBillingServiceDisconnected',
      _codec.encodeMessage([_handle]),
      (_) {},
    );
  }
}

final _paid = GooglePlayPurchaseDetails.fromPurchase(
  const PurchaseWrapper(
    orderId: 'order-1',
    packageName: 'com.yulalab.ostinato',
    purchaseTime: 0,
    purchaseToken: 'aaaa',
    signature: '',
    products: [monthly],
    isAutoRenewing: true,
    originalJson: '{}',
    isAcknowledged: false,
    purchaseState: PurchaseStateWrapper.purchased,
  ),
).single;

/// What a person or the app can ask while a page is open.
typedef _Open = ({
  PlayPendingBilling billing,
  FlutterPurchaseAdapter page,
  StoreProductRef offer,
});

final _asks = <String, Future<void> Function(_Open)>{
  'a tap on buy': (it) => it.page.startPurchase(it.offer),
  'the plans, loaded again': (it) async =>
      expectSync(await it.page.fetchProducts([monthly]), hasLength(1)),
  'a payment that is finished': (it) => it.billing.completePurchase(_paid),
  'the country': (it) async =>
      expectSync(await PlayPendingBilling.storefrontCountry(), 'TR'),
};

void main() {
  late _Phone phone;

  final stories = <String, Future<void> Function(WidgetTester t)>{};
  void story(String name, Future<void> Function(WidgetTester t) body) =>
      stories[name] = body;

  /// Lets time pass until [asked] has ended; fails when it takes longer than a
  /// person waits.
  Future<void> ended(WidgetTester t, Future<void> asked) async {
    Object? error;
    var done = false;
    asked.then<void>((_) => done = true, onError: (Object e) => error = e);
    for (var step = 0; step < 100 && !done && error == null; step++) {
      await t.pump(const Duration(milliseconds: 50));
    }
    if (error case final error?) throw error;
    if (!done) throw StateError('no answer after 5 s');
  }

  /// A page whose plans are loaded, on a fresh and healthy connection.
  Future<_Open> open(WidgetTester t) async {
    final billing = PlayPendingBilling.connected(currentUserId: () => alice);
    final page = FlutterPurchaseAdapter(
      appId: 'ostinato',
      currentUserId: () => alice,
      billing: billing,
    );
    late StoreProductRef offer;
    await ended(t, () async {
      offer = (await page.fetchProducts([monthly])).single;
    }());
    return (billing: billing, page: page, offer: offer);
  }

  /// [times] losses in a row, each after the plugin's own try.
  Future<void> lose(WidgetTester t, int times) async {
    for (var time = 1; time <= times; time++) {
      phone.lose();
      await t.pump();
      if (time == times) return;
      await t.pump(const Duration(seconds: 31));
      expect(phone.ready, isTrue, reason: 'back after loss $time');
    }
  }

  for (final MapEntry(key: what, value: ask) in _asks.entries) {
    for (final times in [1, 3, 4, 5, 7]) {
      story('$what, at once after $times losses in a row', (t) async {
        final it = await open(t);
        if (times <= 5) {
          await lose(t, times);
        } else {
          // Nobody asked for a long time; it was asked before, too.
          await lose(t, 5);
          for (var more = 5; more < times; more++) {
            await t.pump(const Duration(minutes: 5));
            await ended(t, it.billing.isAvailable());
            phone.lose();
            await t.pump();
          }
        }
        phone.calls.clear();
        await ended(t, ask(it));
        expect(phone.count('startConnection'), lessThanOrEqualTo(1));
        // The phone goes on with the client that loaded the plans.
        expect(phone.count('endConnection'), 0);
      });
    }
  }

  for (final what in ['a tap on buy', 'a payment that is finished']) {
    story('$what, when the try after a loss was refused and the store has come '
        'back since', (t) async {
      final it = await open(t);
      phone.there = false;
      await lose(t, 1);
      await t.pump(const Duration(minutes: 1));
      var failed = false;
      await ended(t, _asks[what]!(it)).then(
        (_) {},
        onError: (Object _) {
          failed = true;
        },
      );
      expect(failed, isTrue, reason: 'the store is not there');
      phone.there = true;
      phone.calls.clear();
      await ended(t, _asks[what]!(it));
      expect(phone.count('startConnection'), lessThanOrEqualTo(2));
    });
  }

  story('a store that breaks every connection: each question makes a few and '
      'then nothing goes on behind it', (t) async {
    final it = await open(t);
    phone.breaks = true;
    await lose(t, 1);
    await t.pump(const Duration(minutes: 5));
    for (final MapEntry(key: what, value: ask) in _asks.entries) {
      phone.calls.clear();
      await ended(t, ask(it)).then((_) {}, onError: (Object _) {});
      // What a new connection of its own may still try ends here.
      await t.pump(const Duration(minutes: 5));
      expect(
        phone.count('startConnection'),
        lessThanOrEqualTo(2),
        reason: what,
      );
      final made = phone.calls.length;
      await t.pump(const Duration(minutes: 10));
      expect(phone.calls, hasLength(made), reason: what);
    }
  });

  // One test for all: the plugin is made only once in a run of the app, and it
  // stays with the clock of the test that made it.
  testWidgets('a store that is asked after losses answers at once', (t) async {
    phone = _Phone()..install(t.binding.defaultBinaryMessenger);
    final failed = <String>[];
    for (final MapEntry(key: name, value: body) in stories.entries) {
      try {
        await body(t);
      } on Object catch (error) {
        failed.add('$name: ${'$error'.split('\n').first}');
      }
      // What still waits for its time ends before the next story.
      phone
        ..there = true
        ..breaks = false;
      await t.pump(const Duration(minutes: 2));
    }
    expect(stories, hasLength(23));
    expect(failed, isEmpty);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));
}
