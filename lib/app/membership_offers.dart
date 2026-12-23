import 'package:motion_entitlements/motion_entitlements.dart';

/// The plans the page may show from what the store answered (O2-059).
///
/// Only the monthly and the yearly Ostinato plan, each once and only with a
/// readable price above zero. Two plans of one store account always carry the
/// same currency; when they do not, the answer is mixed up (a storefront that
/// just changed) and nothing is offered until the store is asked again.
List<StoreProductRef> sellableOffers(Iterable<StoreProductRef> offers) {
  final kept = <String, StoreProductRef>{};
  for (final offer in offers) {
    if (FlutterPurchaseAdapter.isMotionPlusProduct(offer.productId)) continue;
    if (offer.planId != 'monthly' && offer.planId != 'yearly') continue;
    if (!_hasPrice(offer.localizedPrice)) continue;
    kept.putIfAbsent(offer.planId, () => offer);
  }
  final currencies = {
    for (final offer in kept.values) currencyMark(offer.localizedPrice),
  };
  if (currencies.length > 1) return const [];
  return kept.values.toList(growable: false);
}

final _digit = RegExp(r'\p{Nd}', unicode: true);

/// Zero in the number systems the stores write prices with.
const _zeros = {'0', '٠', '۰', '०', '０'};

bool _hasPrice(String price) =>
    _digit.allMatches(price).any((m) => !_zeros.contains(m[0]));

/// What names the currency in a price of the store: the symbol with the
/// letters before it (`US$`), else the ISO code, else the first letters (`Rp`,
/// `zł`). The store sends no currency code. Empty when there is none.
String currencyMark(String price) {
  final symbol = RegExp(
    r'[A-Z]{0,3}\p{Sc}',
    unicode: true,
  ).firstMatch(price)?[0];
  if (symbol != null) return symbol;
  final code = RegExp(r'\b[A-Z]{3}\b').firstMatch(price)?[0];
  if (code != null) return code;
  return RegExp(r'\p{L}+', unicode: true).firstMatch(price)?[0] ?? '';
}
