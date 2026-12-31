// OS-26: the manager between the plugin and Google Play changes only how often
// a question is repeated; everything else reaches the plugin's own manager.
import 'package:flutter_test/flutter_test.dart';
import 'package:in_app_purchase_android/billing_client_wrappers.dart';
// Its type is not exported by the plugin.
// ignore: implementation_imports
import 'package:in_app_purchase_android/src/billing_client_wrappers/pending_purchases_params_wrapper.dart';
import 'package:ostinato/app/play_bounded_billing.dart';

/// The plugin's own manager, with a store that is never connected.
class _Plugin extends BillingClientManager {
  _Plugin() : super(billingClientFactory: (_, _) => _Client());

  final told = <Object>[];

  @override
  Future<void> reconnectWithBillingChoiceMode(BillingChoiceMode mode) async =>
      told.add(mode);

  @override
  Future<void> reconnectWithPendingPurchasesParams(
    PendingPurchasesParamsWrapper params,
  ) async => told.add(params);
}

class _Client extends BillingClient {
  _Client() : super((_) {}, null);

  var asked = 0;
  var ended = 0;

  @override
  Future<BillingResultWrapper> startConnection({
    required OnBillingServiceDisconnected onBillingServiceDisconnected,
    BillingChoiceMode billingChoiceMode = BillingChoiceMode.playBillingOnly,
    PendingPurchasesParamsWrapper? pendingPurchasesParams,
  }) async => const BillingResultWrapper(
    responseCode: BillingResponse.billingUnavailable,
  );

  @override
  Future<bool> isReady() async => false;

  @override
  Future<void> endConnection() async => ended++;

  @override
  Future<BillingResultWrapper> acknowledgePurchase(String token) async {
    asked++;
    return const BillingResultWrapper(
      responseCode: BillingResponse.serviceDisconnected,
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _Plugin plugin;
  late BoundedBillingManager bounded;
  setUp(() => bounded = BoundedBillingManager(plugin = _Plugin()));

  test('four times asked, then it says so', () async {
    await expectLater(
      bounded.runWithClient((client) => client.acknowledgePurchase('a')),
      throwsA(
        isA<Exception>().having((e) => '$e', 'why', contains('not connected')),
      ),
    );
    expect((plugin.client as _Client).asked, 4);
    expect(
      await bounded.runWithClientNonRetryable((client) => client.isReady()),
      isFalse,
    );
  });

  test('all else is the plugin\'s own', () async {
    expect(bounded.client, same(plugin.client));
    expect(bounded.purchasesUpdatedStream, same(plugin.purchasesUpdatedStream));
    expect(
      bounded.userChoiceDetailsStream,
      same(plugin.userChoiceDetailsStream),
    );

    const choice = UserChoiceDetailsWrapper(
      originalExternalTransactionId: '',
      externalTransactionToken: 'token',
      products: [],
    );
    final chosen = plugin.userChoiceDetailsStream.first;
    bounded.onUserChoiceAlternativeBilling(choice);
    expect(await chosen, same(choice));

    const params = PendingPurchasesParamsWrapper(enablePrepaidPlans: true);
    await bounded.reconnectWithBillingChoiceMode(
      BillingChoiceMode.alternativeBillingOnly,
    );
    await bounded.reconnectWithPendingPurchasesParams(params);
    expect(plugin.told, [BillingChoiceMode.alternativeBillingOnly, params]);

    bounded.dispose();
    expect((plugin.client as _Client).ended, 1);
  });
}
