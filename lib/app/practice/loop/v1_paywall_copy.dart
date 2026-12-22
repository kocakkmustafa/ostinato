import '../../ui_copy.dart';

/// v1 paywall copy (course list notice, the paid-lesson mark and the
/// onboarding note used while Motion+ is not offered). Mirrored
/// in `content/ui/v1-paywall.json`; see `test/ui_copy_catalog_test.dart`.
abstract final class V1PaywallCopy {
  static const UiCopy freeScope = (
    'Level {v0} is free · later levels need a membership',
    'Seviye {v0} ücretsiz · sonraki seviyeler üyelik gerektirir',
  );

  /// What a membership adds, above the plans (instead of Core's sentence
  /// about guided sessions, which this app does not have).
  static const UiCopy benefit = (
    'Opens the later levels of the Ostinato courses.',
    'Ostinato kurslarının sonraki seviyelerini açar.',
  );
  static const UiCopy membershipMark = ('Membership', 'Üyelik');

  /// `V1HomeCopy.welcomeNote` without Motion+ (founder, 2026-11-02: the v1
  /// submission sells only the Ostinato plans).
  static const UiCopy welcomeNoteOstinatoOnly = (
    'To pass a measured lesson, enough of its notes or beats must be correct. Level 1 needs the smallest share, level 4 the largest. Level 1 of each course is free; later levels need an Ostinato membership.',
    'Ölçülen bir dersi geçmek için notalarının ya da vuruşlarının yeterli bir kısmı doğru olmalı. En düşük oran 1. seviyede, en yüksek oran 4. seviyede istenir. Her kursun 1. seviyesi ücretsizdir; sonraki seviyeler Ostinato üyeliği gerektirir.',
  );

  static const List<UiCopy> all = [
    freeScope,
    benefit,
    membershipMark,
    welcomeNoteOstinatoOnly,
  ];
}
