// O2-080-DAY: Google Play lost and found again without a restart of the app.
// The plugin's own classes run here from the wrapper down to the messages it
// sends to the phone; only the phone's answers are played. The plugin keeps a
// connection attempt that threw for ever, and one that was refused leaves it
// "not ready" for ever; a later reconnect of its own failed unseen.
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
// The messages are the plugin's inside; the played phone speaks them.
// ignore: implementation_imports
import 'package:in_app_purchase_android/src/messages.g.dart';
import 'package:ostinato/app/play_pending_billing.dart';

const _prefix = 'dev.flutter.pigeon.in_app_purchase_android.';
const _codec = InAppPurchaseApi.pigeonChannelCodec;

/// The phone's half of the plugin (`MethodCallHandlerImpl.java`).
class _Phone {
  /// What the next connection attempts get: null throws.
  PlatformBillingResponse? connects = PlatformBillingResponse.ok;
  bool ready = false;

  /// The billing library: a client whose start threw stays "connecting" and
  /// refuses every later start, until it is ended.
  bool stuck = false;

  /// The connection attempt gets no answer at all.
  bool silent = false;
  final calls = <String>[];

  void install() {
    for (final name in [
      'startConnection',
      'isReady',
      'endConnection',
      'queryPurchasesAsync',
      'queryProductDetailsAsync',
      'launchBillingFlow',
    ]) {
      _messenger.setMockMessageHandler('${_prefix}InAppPurchaseApi.$name', (
        _,
      ) async {
        calls.add(name);
        try {
          return _codec.encodeMessage([await _answer(name)]);
        } on PlatformException catch (e) {
          return _codec.encodeMessage([e.code, e.message, null]);
        }
      });
    }
  }

  Future<Object?> _answer(String name) async {
    switch (name) {
      case 'endConnection':
        ready = stuck = false;
      case 'startConnection':
        if (stuck) {
          return PlatformBillingResult(
            responseCode: PlatformBillingResponse.developerError,
            debugMessage: 'already connecting',
          );
        }
        if (silent) {
          stuck = true;
          return Completer<Object?>().future;
        }
        final answer = connects;
        if (answer == null) {
          stuck = true;
          throw PlatformException(code: 'error', message: 'no service');
        }
        ready = answer == PlatformBillingResponse.ok;
        return PlatformBillingResult(responseCode: answer, debugMessage: '');
      case 'isReady':
        return ready;
      case 'queryPurchasesAsync':
        return _purchases;
      case 'queryProductDetailsAsync':
        return PlatformProductDetailsResponse(
          billingResult: _purchases.billingResult,
          productDetails: [],
          unfetchedProductList: [],
        );
    }
    return null;
  }

  PlatformPurchasesResponse get _purchases => PlatformPurchasesResponse(
    billingResult: PlatformBillingResult(
      responseCode: PlatformBillingResponse.ok,
      debugMessage: '',
    ),
    purchases: [
      PlatformPurchase(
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
      ),
    ],
  );

  /// The phone tells the app something, through the engine's own buffers: they
  /// keep the zone a listener was set in, as on a phone.
  Future<void> _tell(String name, Object? what) async {
    ServicesBinding.instance.channelBuffers.push(
      '${_prefix}InAppPurchaseCallbackApi.$name',
      _codec.encodeMessage([what]),
      (_) {},
    );
    await pumpEventQueue();
  }

  Future<void> loseService() async {
    ready = false;
    await _tell('onBillingServiceDisconnected', 0);
  }

  Future<void> finishPurchase() async {
    await _tell('onPurchasesUpdated', _purchases);
  }

  int count(String name) => calls.where((c) => c == name).length;
}

TestDefaultBinaryMessenger get _messenger =>
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // One story in one test: the plugin is made only once in a run of the app.
  test('Google Play lost and found again', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final phone = _Phone()..install();
    final bought = <PurchaseDetails>[];

    // The start throws and nobody asks: no unhandled error of the app.
    phone.connects = null;
    var looked = 0;
    late final PlayPendingBilling billing;
    billing = PlayPendingBilling.connected(
      currentUserId: () => null,
      lookAgain: () {
        looked++;
        return billing.restorePurchases();
      },
    );
    await pumpEventQueue();
    expect(phone.count('startConnection'), 1);
    final listener = billing.purchaseStream.listen(bought.addAll);

    // Asked: one more attempt, and its failure is told. No other follows.
    final failed = throwsA(
      isA<PlatformException>().having((e) => e.message, 'why', 'no service'),
    );
    await expectLater(billing.isAvailable(), failed);
    await pumpEventQueue();
    expect(phone.count('startConnection'), 2);

    // The service is back; asked twice at once, it connects once.
    phone.connects = PlatformBillingResponse.ok;
    final both = [billing.isAvailable(), billing.isAvailable()];
    expect(await Future.wait(both), [true, true]);
    expect(phone.count('startConnection'), 3);
    expect(await billing.isAvailable(), isTrue);
    expect(phone.count('startConnection'), 3, reason: 'nothing to repair');

    // Purchases reach the listener from before, each of them once.
    await phone.finishPurchase();
    expect(bought, hasLength(1));
    await billing.restorePurchases();
    await pumpEventQueue();
    expect(bought, hasLength(3), reason: 'asked for two kinds of product');

    // Google Play goes away and the plugin's own reconnect throws, unseen.
    phone.connects = null;
    await phone.loseService();
    expect(phone.count('startConnection'), 4);
    await expectLater(billing.isAvailable(), failed);
    expect(phone.count('startConnection'), 5);

    // Refused instead of thrown: "not ready", also not for ever. "Restore
    // purchases" says so and is a way back by itself.
    phone.connects = PlatformBillingResponse.serviceUnavailable;
    expect(await billing.isAvailable(), isFalse);
    expect(phone.count('startConnection'), 6);
    await expectLater(
      billing.restorePurchases(),
      throwsA(isA<InAppPurchaseException>()),
    );
    expect(phone.count('startConnection'), 7);
    phone.connects = PlatformBillingResponse.ok;
    await billing.restorePurchases();
    await pumpEventQueue();
    expect(phone.count('startConnection'), 8);
    expect(bought, hasLength(5));

    // No answer at all: a new connection too, and the purchases of it are
    // looked at before the plans, once.
    phone
      ..connects = null
      ..silent = true;
    await phone.loseService();
    expect(phone.count('startConnection'), 9);
    phone.silent = false;
    phone.connects = PlatformBillingResponse.ok;
    expect(await billing.isAvailable(), isTrue);
    expect(phone.count('startConnection'), 10);
    phone.calls.clear();
    await billing.queryProductDetails({'ostinato_individual'});
    await billing.queryProductDetails({'ostinato_individual'});
    await pumpEventQueue();
    expect(looked, 1);
    expect(
      phone.calls.indexOf('queryPurchasesAsync'),
      lessThan(phone.calls.indexOf('queryProductDetailsAsync')),
    );
    expect(bought, hasLength(7));
    await phone.finishPurchase();
    expect(bought, hasLength(8));

    await listener.cancel();
    await phone.finishPurchase();
    expect(bought, hasLength(8));
    expect(phone.calls, isNot(contains('launchBillingFlow')));
  });
}
