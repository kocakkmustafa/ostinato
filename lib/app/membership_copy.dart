import 'ui_copy.dart';

/// Ostinato membership page copy. Mirrored in `content/ui/membership.json`;
/// see `test/ui_copy_catalog_test.dart`.
abstract final class MembershipCopy {
  /// Shown when a signed-out user chooses a plan or restores purchases.
  static const UiCopy signInFirst = (
    'Sign in or create an account first: your membership is tied to your account, so it works on every device where you sign in.',
    'Önce giriş yap ya da hesap oluştur: üyeliğin hesabına bağlıdır, böylece giriş yaptığın her cihazda geçerli olur.',
  );

  /// Refund guide (OST-230). A purchase is made in the App Store or Google
  /// Play, so a refund is asked there. Information only: it promises no
  /// outcome and changes neither the price nor the plan terms.
  static const UiCopy refundGuide = (
    'Purchases are made through the App Store or Google Play, so refund requests are made in that store and the store decides the outcome. This note does not change the price or the terms of your plan.',
    'Satın alma App Store ya da Google Play üzerinden yapıldığı için iade isteği de o mağazada yapılır; sonucu mağaza belirler. Bu not fiyatı ya da abonelik koşullarını değiştirmez.',
  );

  /// Label of the button that opens the store's own refund page (the screen
  /// picks the page by platform).
  static const UiCopy refundLink = (
    'Request a refund in the store',
    'Mağazada iade iste',
  );

  /// Date an active membership is valid until (OST-077). `{v0}` is a date in
  /// the locale's own format, never a time. It says "valid until", not that
  /// the plan renews: the server keeps no auto-renew flag, so nothing here
  /// promises a renewal (the store terms below it say how renewal works).
  static const UiCopy validUntil = (
    'Your membership is valid until {v0}.',
    'Üyeliğin {v0} tarihine kadar geçerli.',
  );

  /// OST-189: the server found the store purchase already linked to another
  /// account (409 `purchase_account_conflict`). Says what to do; opens nothing.
  static const UiCopy accountConflict = (
    'This purchase is linked to another account. To use it, sign in with the account you bought it with.',
    'Bu abonelik başka bir hesaba bağlı. Kullanmak için satın aldığın hesapla giriş yap.',
  );

  /// O2-052: the store purchase belongs to an account that no longer exists;
  /// it moves only when the person asks. {v0} is the label of the button.
  static const UiCopy restoreRequired = (
    'To use this store subscription with your account, choose “{v0}”.',
    'Bu mağaza aboneliğini hesabında kullanmak için “{v0}” düğmesine dokun.',
  );

  /// OST-085: an account with no age declaration that is not a member is asked
  /// for its birth month and year before the plans are shown. Says only what is
  /// asked and why.
  static const UiCopy ageFirst = (
    'To show the right membership options, Ostinato first needs your birth month and year.',
    'Doğru üyelik seçeneklerini gösterebilmemiz için önce doğum ay ve yılını girmen gerekiyor.',
  );

  /// Label of the button that opens the account page, where the birth month
  /// and year are entered.
  static const UiCopy ageFirstButton = (
    'Enter birth month and year',
    'Doğum ay ve yılını gir',
  );

  /// O2-059: the store waits for somebody's approval (a parent, or a slow way
  /// to pay). It can take days and can be refused, so it says only what
  /// happens after a yes.
  static const UiCopy pendingApproval = (
    'This purchase is waiting for approval in the store. Once it is approved, your membership opens by itself; you do not need to buy it again.',
    'Bu satın alma mağazada onay bekliyor. Onaylanınca üyeliğin kendiliğinden açılır; yeniden satın alman gerekmez.',
  );

  /// O2-059: the store knows the purchase, and it is over.
  static const UiCopy purchaseEnded = (
    'The store says this purchase has ended or was refunded, so it does not open a membership.',
    'Mağazaya göre bu satın almanın süresi doldu ya da ücreti iade edildi; bu yüzden üyelik açmıyor.',
  );

  /// O2-059: paid, but the server needs a stated age first. The button below
  /// it is [ageFirstButton].
  static const UiCopy purchaseNeedsAge = (
    'We received your purchase. Enter your birth month and year to finish it; you do not need to buy it again.',
    'Satın alman bize ulaştı. Tamamlamak için doğum ay ve yılını gir; yeniden satın alman gerekmez.',
  );

  static const List<UiCopy> all = [
    signInFirst,
    refundGuide,
    refundLink,
    validUntil,
    accountConflict,
    restoreRequired,
    ageFirst,
    ageFirstButton,
    pendingApproval,
    purchaseEnded,
    purchaseNeedsAge,
  ];
}
