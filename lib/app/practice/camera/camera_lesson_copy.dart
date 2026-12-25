import '../../ui_copy.dart';

/// K8 camera lesson copy. Mirrored in `content/ui/camera-lesson.json`; see
/// `test/ui_copy_catalog_test.dart`.
abstract final class CameraLessonCopy {
  static const UiCopy section = ('Camera hint', 'Kamera ipucu');
  static const UiCopy intro = (
    'While you hold the position, the camera can give a hint when you lean away from how you first sat. It gives no score. The image is processed on this device.',
    'Konumu korurken kamera, ilk oturuşuna göre eğildiğinde ipucu verebilir. Puan vermez. Görüntü bu cihazda işlenir.',
  );
  static const UiCopy start = ('Start with the camera', 'Kamerayla başla');
  static const UiCopy bannerHint = (
    'This lesson has a camera hint for your upper body. The camera only gives hints: tick the checklist yourself; the lesson is saved as practised by yourself.',
    'Bu derste gövden için kamera ipucu var. Kamera yalnız ipucu verir: kontrol listesini kendin işaretle; ders kendi çalışman olarak kaydedilir.',
  );
  static const UiCopy chipHint = (
    'Checklist · camera hint',
    'Kontrol listesi · kamera ipucu',
  );
  static const UiCopy starting = ('Opening the camera…', 'Kamera açılıyor…');
  static const UiCopy notVisible = (
    'The camera can’t see you clearly. Both shoulders and both hips need to be in view, in good light.',
    'Kamera seni net göremiyor. İki omzun ve iki kalçan iyi ışıkta görüntüde olmalı.',
  );
  static const UiCopy watching = (
    'Camera on · no hint so far',
    'Kamera açık · şimdilik ipucu yok',
  );

  /// While the learner's own first position is taken as the reference.
  static const UiCopy takingReference = (
    'Sit comfortably and stay still for a moment. The camera compares later positions with this one.',
    'Rahatça otur ve bir an kıpırdama. Kamera sonraki duruşlarını bununla karşılaştırır.',
  );

  /// The one hint: no number, no comparison with other people (O2-077).
  static const UiCopy hintSitUp = (
    'Try to sit up a little.',
    'Biraz doğrulmayı dene.',
  );

  /// The status once a hint was given: [watching] would no longer be true.
  static const UiCopy quietAfterHint = (
    'Camera on · quiet again after the hint',
    'Kamera açık · ipucundan sonra yine sessiz',
  );

  /// The review after the hold: no verdict, no share, no other people.
  static const UiCopy reviewOwn = (
    'The camera only watches for a lean away from how you first sat. It gives no score. Tick the checklist yourself.',
    'Kamera yalnız ilk oturuşuna göre eğilip eğilmediğine bakar. Puan vermez. Kontrol listesini kendin işaretle.',
  );
  static const UiCopy timeLeft = ('{v0} s left', '{v0} sn kaldı');
  static const UiCopy timeUp = (
    'Time is up. Go back and tick the checklist.',
    'Süre doldu. Derse dönüp kontrol listesini işaretle.',
  );
  static const UiCopy denied = (
    "Camera access is off. You can turn it on in the phone's settings, or use the checklist without the camera.",
    'Kamera izni kapalı. Telefonun ayarlarından açabilir ya da kontrol listesini kamerasız kullanabilirsin.',
  );
  static const UiCopy unavailable = (
    'The camera could not start. You can use the checklist without the camera.',
    'Kamera açılamadı. Kontrol listesini kamerasız kullanabilirsin.',
  );
  static const UiCopy back = ('Back to the lesson', 'Derse dön');
  static const UiCopy drillFirst = (
    'Pass the questions first; then the lesson can be marked done.',
    'Önce soruları geç; sonra ders yapıldı olarak işaretlenebilir.',
  );

  // The hand lesson's mirror (no hint).
  static const UiCopy mirrorSection = ('Camera mirror', 'Kamera aynası');
  static const UiCopy mirrorIntro = (
    'While you hold the position, the front camera shows your hands like a mirror. It gives no hint and no score. The image is processed on this device.',
    'Konumu korurken ön kamera ellerini ayna gibi gösterir. İpucu da puan da vermez. Görüntü bu cihazda işlenir.',
  );
  static const UiCopy mirrorStart = ('Open the mirror', 'Aynayı aç');
  static const UiCopy mirrorBanner = (
    'This lesson has a camera mirror for your hands. The mirror gives no hints: tick the checklist yourself; the lesson is saved as practised by yourself.',
    'Bu derste ellerin için kamera aynası var. Ayna ipucu vermez: kontrol listesini kendin işaretle; ders kendi çalışman olarak kaydedilir.',
  );
  static const UiCopy mirrorChip = (
    'Checklist · camera mirror',
    'Kontrol listesi · kamera aynası',
  );
  static const UiCopy mirrorLive = (
    'Mirror on · compare your hands with the checklist.',
    'Ayna açık · ellerini kontrol listesiyle karşılaştır.',
  );

  // The optional mirror rehearsal of the measured lessons.
  static const UiCopy rehearsalStrumming = (
    'Before you play, you can open the camera mirror for {v0} seconds and watch your strumming hand: it stays loose and keeps moving down and up. The camera asks for permission when you open it. The mirror gives no hint and no score. The image is processed on this device.',
    'Çalmadan önce kamera aynasını {v0} saniye açıp vuruş yapan elini izleyebilirsin: el gevşek kalır, aşağı yukarı gitmeyi sürdürür. Kamera, aynayı açtığında izin ister. Ayna ipucu da puan da vermez. Görüntü bu cihazda işlenir.',
  );
  static const UiCopy rehearsalLiveStrumming = (
    'Mirror on · watch your strumming hand.',
    'Ayna açık · vuruş yapan elini izle.',
  );
  // The same card on "Keep fingers close" and "Thumb and three fingers".
  static const UiCopy rehearsalFretting = (
    'Before you play, you can open the camera mirror for {v0} seconds, try 1-2-3-4 slowly and watch your fretting hand: unused fingertips stay close to the strings. The camera asks for permission when you open it. The mirror gives no hint and no score. The image is processed on this device.',
    'Çalmadan önce kamera aynasını {v0} saniye açıp 1-2-3-4’ü yavaşça deneyerek perdeye basan elini izleyebilirsin: kullanmadığın parmak uçları tellere yakın kalır. Kamera, aynayı açtığında izin ister. Ayna ipucu da puan da vermez. Görüntü bu cihazda işlenir.',
  );
  static const UiCopy rehearsalLiveFretting = (
    'Mirror on · watch your fretting hand.',
    'Ayna açık · perdeye basan elini izle.',
  );
  static const UiCopy rehearsalPlucking = (
    'Before you play, you can open the camera mirror for {v0} seconds and watch your plucking hand: the thumb rests on its bass string before it plucks, and the hand stays still. The camera asks for permission when you open it. The mirror gives no hint and no score. The image is processed on this device.',
    'Çalmadan önce kamera aynasını {v0} saniye açıp telleri çeken elini izleyebilirsin: başparmak, çekmeden önce bas teline yerleşir; el yerinde kalır. Kamera, aynayı açtığında izin ister. Ayna ipucu da puan da vermez. Görüntü bu cihazda işlenir.',
  );
  static const UiCopy rehearsalLivePlucking = (
    'Mirror on · watch your plucking hand.',
    'Ayna açık · telleri çeken elini izle.',
  );
  // The rehearsal has no checklist: its own end-of-time and failure lines.
  static const UiCopy rehearsalTimeUp = (
    'Time is up. Go back and start your practice.',
    'Süre doldu. Geri dön ve çalışmana başla.',
  );
  static const UiCopy rehearsalDenied = (
    "Camera access is off. You can turn it on in the phone's settings, or go back and practise without the mirror.",
    'Kamera izni kapalı. Telefonun ayarlarından açabilir ya da geri dönüp aynasız çalışabilirsin.',
  );
  static const UiCopy rehearsalUnavailable = (
    'The camera could not start. You can go back and practise without the mirror.',
    'Kamera açılamadı. Geri dönüp aynasız çalışabilirsin.',
  );

  static const List<UiCopy> all = [
    section,
    intro,
    start,
    bannerHint,
    chipHint,
    starting,
    notVisible,
    watching,
    takingReference,
    hintSitUp,
    quietAfterHint,
    reviewOwn,
    timeLeft,
    timeUp,
    denied,
    unavailable,
    back,
    drillFirst,
    mirrorSection,
    mirrorIntro,
    mirrorStart,
    mirrorBanner,
    mirrorChip,
    mirrorLive,
    rehearsalStrumming,
    rehearsalLiveStrumming,
    rehearsalFretting,
    rehearsalLiveFretting,
    rehearsalPlucking,
    rehearsalLivePlucking,
    rehearsalTimeUp,
    rehearsalDenied,
    rehearsalUnavailable,
  ];
}
