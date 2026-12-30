import '../ui_copy.dart';

/// ADR-008 parent-approval screen copy that Core's account strings do not
/// cover. EN and TR source pairs, mirrored in
/// `content/ui/parental-consent.json` (see `test/ui_copy_catalog_test.dart`);
/// the other twelve languages come from the 14-catalog id table. The screen
/// sits behind `ostinatoParentalConsentEnabled`, closed. Everything else on
/// the screen reuses Core's fourteen-language `MotionAccountString` copy.
/// Neutral wording: no "wrong", no "soon", no blame.
abstract final class ParentalConsentCopy {
  static const UiCopy checkApproval = ('Check approval', 'Onayı kontrol et');
  static const UiCopy dailyLimit = (
    'Too many requests were sent today. Please try again tomorrow.',
    'Bugün çok fazla istek gönderildi. Lütfen yarın tekrar dene.',
  );
  static const UiCopy unavailable = (
    'We could not confirm the status just now. If you sent a request, it may have gone through. Please check again later.',
    'Şu anda durumu doğrulayamadık. Bir istek gönderdiysen iletilmiş olabilir. Lütfen daha sonra tekrar kontrol et.',
  );
  static const UiCopy approved = (
    'Your parent or guardian approved. You can create your account now.',
    'Ebeveynin ya da vasin onayladı. Artık hesabını oluşturabilirsin.',
  );
  static const UiCopy denied = (
    'Your parent or guardian did not approve this request. An account can’t be created on this device.',
    'Ebeveynin ya da vasin bu isteği onaylamadı. Bu cihazda hesap oluşturulamıyor.',
  );

  /// The chosen birth month is not one this request can be about.
  static const UiCopy checkBirthDate = (
    'This birth month and year do not fit this request. Please check them.',
    'Bu doğum ayı ve yılı bu isteğe uymuyor. Lütfen kontrol et.',
  );

  static const List<UiCopy> all = [
    checkApproval,
    dailyLimit,
    unavailable,
    approved,
    denied,
    checkBirthDate,
  ];
}
