// OS-27: Google Play asks for one-time products and subscriptions apart, and
// each list can fail. The plugin writes "ok" over that and hands on an empty
// list, and "not named" clears the mark of a purchase that waits for approval.
// The plugin, the adapter, the hub and the disk are the real ones here; only
// the phone's answers are played.
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
// The messages are the plugin's inside; the played phone speaks them.
// ignore: implementation_imports
import 'package:in_app_purchase_android/src/messages.g.dart';
import 'package:motion_entitlements/motion_entitlements.dart';
import 'package:ostinato/app/membership_purchase_hub.dart';
import 'package:ostinato/app/pending_purchase_store.dart';
import 'package:ostinato/app/play_pending_billing.dart';

import 'support/o2_059_rig.dart';

const _codec = InAppPurchaseApi.pigeonChannelCodec;

/// The phone's half of the plugin, always connected.
class _Phone {
  /// What each list is answered with.
  var oneTime = PlatformBillingResponse.ok;
  var subscriptions = PlatformBillingResponse.ok;

  /// The subscription the store names, when its list is answered.
  PlatformPurchaseState? holds;

  static PlatformBillingResult _result(PlatformBillingResponse code) =>
      PlatformBillingResult(responseCode: code, debugMessage: '');

  void install() {
    for (final name in [
      'startConnection',
      'isReady',
      'queryPurchasesAsync',
      'acknowledgePurchase',
    ]) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMessageHandler(
            'dev.flutter.pigeon.in_app_purchase_android.InAppPurchaseApi.$name',
            (message) async => _codec.encodeMessage([
              switch (name) {
                'isReady' => true,
                'queryPurchasesAsync' => _list(
                  (_codec.decodeMessage(message)! as List).single
                      as PlatformProductType,
                ),
                _ => _result(PlatformBillingResponse.ok),
              },
            ]),
          );
    }
  }

  PlatformPurchasesResponse _list(PlatformProductType type) {
    final subs = type == PlatformProductType.subs;
    final code = subs ? subscriptions : oneTime;
    return PlatformPurchasesResponse(
      billingResult: _result(code),
      purchases: [
        if (subs && code == PlatformBillingResponse.ok)
          if (holds case final state?)
            PlatformPurchase(
              packageName: 'com.yulalab.ostinato',
              purchaseTime: 0,
              purchaseToken: 'aaaa',
              signature: '',
              products: [monthly],
              isAutoRenewing: true,
              originalJson: '{}',
              developerPayload: '',
              isAcknowledged: false,
              quantity: 1,
              purchaseState: state,
            ),
      ],
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory root;
  late _Phone phone;
  late PendingPurchaseStore disk;
  late MembershipPurchaseHub hub;
  late FakeServer server;

  setUp(() async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    root = Directory.systemTemp.createTempSync('failed_list');
    phone = _Phone()..install();
    disk = PendingPurchaseStore(root);
    await disk.note(alice);
    final client = await clientFor(alice);
    hub = MembershipPurchaseHub(
      account: FakeAccount(client),
      store: FlutterPurchaseAdapter(
        appId: 'ostinato',
        currentUserId: () => alice,
        billing: PlayPendingBilling.connected(currentUserId: () => alice),
      ),
      server: server = FakeServer(),
      asksStoreForUnfinished: true,
      pendingStore: disk,
    )..start();
    addTearDown(() async {
      hub.dispose();
      await client.dispose();
    });
  });
  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    root.deleteSync(recursive: true);
  });

  for (final code in [
    PlatformBillingResponse.networkError,
    PlatformBillingResponse.serviceUnavailable,
    PlatformBillingResponse.error,
  ]) {
    test('a list that failed (${code.name}) is no answer: the purchase waits '
        'on; a list that is answered without it lets it go', () async {
      phone.subscriptions = code;
      await hub.catchUp(force: true);
      expect(hub.purchasePending, isTrue);
      expect(await disk.waits(alice), isTrue);
      await expectLater(hub.restore(), throwsA(anything));

      phone.subscriptions = PlatformBillingResponse.ok;
      await hub.catchUp();
      expect(hub.purchasePending, isFalse);
      expect(await disk.waits(alice), isFalse);
      await hub.restore();
    });
  }

  test('one list failed, the other names a paid purchase: it is handed '
      'over', () async {
    phone
      ..oneTime = PlatformBillingResponse.networkError
      ..holds = PlatformPurchaseState.purchased;
    await hub.catchUp(force: true);
    await pumpEventQueue();
    expect(server.asked.map((e) => e.productId), [monthly]);
  });
}
