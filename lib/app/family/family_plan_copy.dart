import '../ui_copy.dart';

/// Family plan screen (OS-52). Mirrored in `content/ui/family-plan.json`.
/// NOT APPROVED: see `docs/drafts/family-plan/sentences.md`.
abstract final class FamilyPlanCopy {
  static const UiCopy title = ('Family plan', 'Aile planı');

  static const UiCopy intro = (
    'One membership for up to four people. Everyone has their own account and progress; nobody sees anyone else’s.',
    'En fazla dört kişi için tek üyelik. Herkesin kendi hesabı ve ilerlemesi olur; kimse başkasınınkini görmez.',
  );

  static const UiCopy loadFailed = (
    'The family plan could not be loaded.',
    'Aile planı yüklenemedi.',
  );

  static const UiCopy retry = ('Try again', 'Yeniden dene');

  static const UiCopy off = (
    'The family plan is not available right now.',
    'Aile planı şu anda kullanılamıyor.',
  );

  static const UiCopy signInAgain = (
    'Sign in again to use the family plan.',
    'Aile planını kullanmak için yeniden giriş yap.',
  );

  static const UiCopy rateLimited = (
    'Too many tries. Wait a while, then try again.',
    'Çok fazla deneme yapıldı. Biraz bekleyip yeniden dene.',
  );

  static const UiCopy accountChanged = (
    'The signed-in account changed. Open this page again.',
    'Giriş yapılan hesap değişti. Bu sayfayı yeniden aç.',
  );

  static const UiCopy unsure = (
    'It is not certain that this was done. Check this page before you try again.',
    'İşlemin yapıldığı kesin değil. Yeniden denemeden önce bu sayfayı kontrol et.',
  );

  static const UiCopy ageRequired = (
    'To join or invite, first enter your birth month and year on the account page.',
    'Katılmak ya da davet etmek için önce hesap sayfasında doğum ayını ve yılını gir.',
  );

  static const UiCopy openAccount = ('Open account page', 'Hesap sayfasını aç');

  static const UiCopy restricted = (
    'This account cannot join or invite: it is waiting for a parent’s approval, or the age is under 13.',
    'Bu hesap katılamaz ya da davet edemez: ebeveyn onayı bekliyor ya da yaş 13’ün altında.',
  );

  static const UiCopy noPlanToInvite = (
    'This account has no active family plan.',
    'Bu hesapta etkin bir aile planı yok.',
  );

  static const UiCopy placesFull = (
    'All places are taken. Remove one first.',
    'Bütün yerler dolu. Önce birini çıkar.',
  );

  static const UiCopy alreadyMember = (
    'This account already has a place in a family plan.',
    'Bu hesabın zaten bir aile planında yeri var.',
  );

  static const UiCopy ownerCannotJoin = (
    'This account has its own family plan, so it cannot join with a code.',
    'Bu hesabın kendi aile planı var, bu yüzden kodla katılamaz.',
  );

  static const UiCopy inviteNotFound = (
    'This code did not work. Ask the plan owner for a new one.',
    'Bu kod işe yaramadı. Plan sahibinden yeni bir kod iste.',
  );

  static const UiCopy planInactive = (
    'The family plan behind this code is not active. Tell its owner; the code has not been used up.',
    'Bu kodun bağlı olduğu aile planı etkin değil. Plan sahibine haber ver; kod harcanmadı.',
  );

  static const UiCopy storeUnavailable = (
    'The store could not be asked about the plan. Try again later.',
    'Plan mağazadan doğrulanamadı. Daha sonra yeniden dene.',
  );

  static const UiCopy noPlan = (
    'There is no family plan on this account.',
    'Bu hesapta aile planı yok.',
  );

  static const UiCopy yourPlan = ('Your family plan', 'Aile planın');

  static const UiCopy activeUntil = (
    'Your plan is active until {v0}.',
    'Planın {v0} tarihine kadar etkin.',
  );

  static const UiCopy active = ('Your plan is active.', 'Planın etkin.');

  static const UiCopy inactive = (
    'Your plan is not active, so members have no access. If you renew it, they get access again without a new code.',
    'Planın etkin değil, bu yüzden üyelerin erişimi yok. Yenilersen yeni kod gerekmeden yeniden erişirler.',
  );

  static const UiCopy activeUnknown = (
    'The store could not be asked, so it is not known whether your plan is active.',
    'Mağazaya ulaşılamadı; planının etkin olup olmadığı bilinmiyor.',
  );

  static const UiCopy places = (
    'Places taken: {v0} of {v1}',
    'Dolu yer: {v0} / {v1}',
  );

  static const UiCopy place = ('Place {v0}', '{v0}. yer');

  static const UiCopy joinedOn = ('Joined on {v0}', '{v0} tarihinde katıldı');

  static const UiCopy invitedUntil = (
    'Invited. The code works until {v0}.',
    'Davet edildi. Kod {v0} tarihine kadar geçerli.',
  );

  static const UiCopy labelField = (
    'Who is it for? (your note, optional)',
    'Kimin için? (senin notun, isteğe bağlı)',
  );

  static const UiCopy invite = ('Create invitation code', 'Davet kodu oluştur');

  static const UiCopy codeNote = (
    'Give this code to the person. It works once, for 7 days, and is shown only now.',
    'Bu kodu o kişiye ver. Bir kez kullanılır, 7 gün geçerlidir ve yalnız şimdi gösterilir.',
  );

  static const UiCopy copyCode = ('Copy code', 'Kodu kopyala');

  static const UiCopy codeCopied = ('Code copied.', 'Kod kopyalandı.');

  static const UiCopy remove = ('Remove', 'Çıkar');

  static const UiCopy cancelInvite = ('Cancel invitation', 'Daveti iptal et');

  static const UiCopy removeAsk = (
    'Remove this person? Their access through your plan ends. On a phone without a network this can take up to 7 days.',
    'Bu kişi çıkarılsın mı? Planın üzerinden erişimi sona erer. İnternetsiz bir telefonda bu 7 günü bulabilir.',
  );

  static const UiCopy cancelInviteAsk = (
    'Cancel this invitation? The code stops working.',
    'Bu davet iptal edilsin mi? Kod artık çalışmaz.',
  );

  static const UiCopy memberActive = (
    'You have a place in a family plan.',
    'Bir aile planında yerin var.',
  );

  static const UiCopy memberInactive = (
    'You have a place in a family plan, but it gives no access now: the plan has ended, or this account is limited.',
    'Bir aile planında yerin var ama şu anda erişim sağlamıyor: plan sona ermiş ya da bu hesap sınırlı.',
  );

  static const UiCopy memberUnknown = (
    'You have a place in a family plan. Whether the plan is active could not be checked.',
    'Bir aile planında yerin var. Planın etkin olup olmadığı kontrol edilemedi.',
  );

  static const UiCopy ownSubscription = (
    'Your own subscription is still running. You keep being charged until you cancel it in the store.',
    'Kendi aboneliğin sürüyor. Mağazadan iptal edene kadar ücret alınmaya devam eder.',
  );

  static const UiCopy leave = ('Leave family plan', 'Aile planından ayrıl');

  static const UiCopy leaveAsk = (
    'Leave this family plan? To come back you need a new code.',
    'Bu aile planından ayrılmak istiyor musun? Dönmek için yeni bir kod gerekir.',
  );

  static const UiCopy joinTitle = ('Join with a code', 'Kodla katıl');

  static const UiCopy codeField = ('Invitation code', 'Davet kodu');

  static const UiCopy join = ('Join', 'Katıl');

  static const UiCopy restoreNote = (
    'If you bought a family plan before, restore it here.',
    'Daha önce aile planı satın aldıysan buradan geri yükle.',
  );

  static const UiCopy helpLink = (
    'How to cancel or get a refund',
    'İptal ve iade nasıl yapılır',
  );

  static const List<UiCopy> all = [
    title,
    intro,
    loadFailed,
    retry,
    off,
    signInAgain,
    rateLimited,
    accountChanged,
    unsure,
    ageRequired,
    openAccount,
    restricted,
    noPlanToInvite,
    placesFull,
    alreadyMember,
    ownerCannotJoin,
    inviteNotFound,
    planInactive,
    storeUnavailable,
    noPlan,
    yourPlan,
    activeUntil,
    active,
    inactive,
    activeUnknown,
    places,
    place,
    joinedOn,
    invitedUntil,
    labelField,
    invite,
    codeNote,
    copyCode,
    codeCopied,
    remove,
    cancelInvite,
    removeAsk,
    cancelInviteAsk,
    memberActive,
    memberInactive,
    memberUnknown,
    ownSubscription,
    leave,
    leaveAsk,
    joinTitle,
    codeField,
    join,
    restoreNote,
    helpLink,
  ];
}

/// Cancel and refund help, from `docs/drafts/membership-help/` with its sources.
/// NOT APPROVED. Mirrored in `content/ui/cancel-help.json`.
abstract final class CancelHelpCopy {
  static const UiCopy both = (
    'You bought through the store, so you cancel and ask for a refund there.',
    'Satın alma mağaza üzerinden yapıldığı için iptal ve iade de mağazada yapılır.',
  );

  static const UiCopy cancelTitle = (
    'Cancel your subscription',
    'Aboneliği iptal etme',
  );

  static const UiCopy refundTitle = ('Ask for a refund', 'İade isteme');

  static const UiCopy appleOpen = (
    'Open Settings, tap your name, then tap Subscriptions.',
    'Ayarlar’ı aç, adına dokun, ardından Abonelikler’e dokun.',
  );

  static const UiCopy appleChoose = (
    'Choose the subscription and tap Cancel Subscription; you may need to scroll down to find it.',
    'Aboneliği seç ve iptal düğmesine dokun; düğmeyi görmek için aşağı kaydırman gerekebilir.',
  );

  static const UiCopy appleCancelled = (
    'If there is no Cancel button, or you see an expiry message in red, the subscription is already cancelled.',
    'İptal düğmesi yoksa ya da bitiş tarihi kırmızı yazıyorsa abonelik zaten iptal edilmiştir.',
  );

  static const UiCopy appleTrial = (
    'If you are on a free or discounted trial and do not want it to renew, cancel at least 24 hours before it ends.',
    'Ücretsiz ya da indirimli deneme kullanıyorsan ve sürmesini istemiyorsan, bitmeden en az 24 saat önce iptal et.',
  );

  static const UiCopy appleMissing = (
    'If you cannot see the subscription, sign in with the Apple Account shown on Apple’s receipt and look again.',
    'Aboneliği göremiyorsan, Apple’ın gönderdiği makbuzdaki Apple Hesabı ile giriş yapıp yeniden bak.',
  );

  static const UiCopy appleSignIn = (
    'Sign in at reportaproblem.apple.com with your Apple Account.',
    'reportaproblem.apple.com adresinde Apple Hesabınla giriş yap.',
  );

  static const UiCopy appleRequest = (
    'Choose to request a refund and a reason, then pick the subscription and submit.',
    'Para iadesi isteme seçeneğini ve nedenini seç, sonra aboneliği seçip gönder.',
  );

  static const UiCopy appleAnswer = (
    'An update can take 24 to 48 hours. Apple makes the decision.',
    'Yanıt 24 ile 48 saat sürebilir. Kararı Apple verir.',
  );

  static const UiCopy applePending = (
    'You cannot ask for a refund while the charge is still pending.',
    'Ödeme beklemedeyken iade istenemez.',
  );

  static const UiCopy playOpen = (
    'Open your subscriptions in Google Play, choose the subscription, tap Cancel subscription and follow the steps on screen.',
    'Google Play’de aboneliklerini aç, aboneliği seç, “Aboneliği iptal et”e dokun ve ekrandaki adımları izle.',
  );

  static const UiCopy playMissing = (
    'If you do not see the subscription, make sure you are signed in to the Google Account you bought it with.',
    'Aboneliği görmüyorsan, satın alırken kullandığın Google Hesabı ile giriş yaptığından emin ol.',
  );

  static const UiCopy playRemove = (
    'Removing the app does not cancel the subscription.',
    'Uygulamayı kaldırmak aboneliği iptal etmez.',
  );

  static const UiCopy playFirst = (
    'Cancel the subscription first: cancelling alone does not refund what you paid.',
    'Önce aboneliği iptal et: iptal tek başına ödediğin parayı geri getirmez.',
  );

  static const UiCopy playWindow = (
    'Within 48 hours of the purchase you can ask Google Play for a refund; the outcome depends on the purchase.',
    'Satın almadan sonraki 48 saat içinde Google Play’den iade isteyebilirsin; sonuç satın alma ayrıntılarına bağlıdır.',
  );

  static const UiCopy playLater = (
    'After 48 hours, contact us.',
    '48 saat geçtiyse bize yaz.',
  );

  static const UiCopy playAnswer = (
    'Google’s decision usually takes 1 to 4 days.',
    'Google’ın karar vermesi genellikle 1 ile 4 gün sürer.',
  );

  static const List<UiCopy> all = [
    both,
    cancelTitle,
    refundTitle,
    appleOpen,
    appleChoose,
    appleCancelled,
    appleTrial,
    appleMissing,
    appleSignIn,
    appleRequest,
    appleAnswer,
    applePending,
    playOpen,
    playMissing,
    playRemove,
    playFirst,
    playWindow,
    playLater,
    playAnswer,
  ];
}
