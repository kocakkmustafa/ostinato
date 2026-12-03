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

  static const List<UiCopy> all = [signInFirst, refundGuide, refundLink];
}
