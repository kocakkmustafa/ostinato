// OS-27: a Google Play that takes the connection and breaks it again, over and
// over. The plugin connects at once after every loss; here the tries come later
// each time and end, until somebody asks for the store or it has been quiet.
import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
// The messages are the plugin's inside; the played phone speaks them.
// ignore: implementation_imports
import 'package:in_app_purchase_android/src/messages.g.dart';
import 'package:ostinato/app/play_pending_billing.dart';

const _prefix = 'dev.flutter.pigeon.in_app_purchase_android.';
const _codec = InAppPurchaseApi.pigeonChannelCodec;

/// So an endless loop is a red count and not a test that hangs.
const _far = 200;

void main() {
  // One story in one test: the plugin is made only once in a run of the app.
  testWidgets(
    'a connection that breaks again and again is tried later each time, then '
    'only when somebody asks',
    (t) async {
      final messenger = t.binding.defaultBinaryMessenger;
      var starts = 0;
      var breaks = true;
      var ready = false;
      void lose(int handle) {
        ready = false;
        ServicesBinding.instance.channelBuffers.push(
          '${_prefix}InAppPurchaseCallbackApi.onBillingServiceDisconnected',
          _codec.encodeMessage([handle]),
          (_) {},
        );
      }

      late int handle;
      for (final name in ['startConnection', 'isReady', 'endConnection']) {
        messenger.setMockMessageHandler('${_prefix}InAppPurchaseApi.$name', (
          message,
        ) async {
          switch (name) {
            case 'startConnection':
              if (++starts > _far) return Completer<ByteData?>().future;
              handle = (_codec.decodeMessage(message)! as List).first as int;
              ready = true;
              // After the answer, as on a phone.
              if (breaks) {
                Timer(const Duration(milliseconds: 50), () => lose(handle));
              }
              return _codec.encodeMessage([
                PlatformBillingResult(
                  responseCode: PlatformBillingResponse.ok,
                  debugMessage: '',
                ),
              ]);
            case 'endConnection':
              ready = false;
          }
          return _codec.encodeMessage([name == 'isReady' ? ready : null]);
        });
      }

      final billing = PlayPendingBilling.connected(currentUserId: () => null);
      // In steps, so that what one step sets off has its time.
      Future<void> pass(int seconds) async {
        for (var step = 0; step < seconds * 10; step++) {
          await t.pump(const Duration(milliseconds: 100));
        }
      }

      final by = <int, int>{};
      var gone = 0;
      for (final at in [1, 2, 6, 8, 36, 40, 600]) {
        await pass(at - gone);
        by[gone = at] = starts;
      }
      // At once, then a second, five seconds and half a minute later.
      expect(by, {1: 2, 2: 3, 6: 3, 8: 4, 36: 4, 40: 5, 600: 5});

      // Asked for, the store is found again.
      breaks = false;
      expect(await billing.isAvailable(), isTrue);
      expect(starts, 6);

      // After a quiet minute a loss is a first one again.
      for (var time = 0; time < 6; time++) {
        await t.pump(const Duration(minutes: 1));
        lose(handle);
        await t.pump();
        expect(starts, 7 + time);
        expect(await billing.isAvailable(), isTrue);
      }

      // Somebody asks while a try is waiting: the new connection is the only
      // one, the older one does not come back beside it.
      lose(handle);
      await t.pump();
      expect(starts, 12);
      expect(await billing.isAvailable(), isTrue);
      expect(starts, 13);
      await t.pump(const Duration(minutes: 2));
      expect(starts, 13);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );
}
