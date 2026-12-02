import '../../ui_copy.dart';

/// OST-159 (karar H-15) copy: the card shown when a run went to the
/// background and PAUSED. Neutral: no numbers, no verdict, no promise words.
/// EN/TR source pairs; the same pairs are in `content/ui/practice-pause.json`,
/// their message ids in `lib/app/app_message_ids.dart` and the 14 catalogs hold
/// the translations.
abstract final class PracticePauseCopy {
  static const UiCopy title = (
    'Practice paused. The time you were away is not counted.',
    'Tur duraklatıldı. Uzakta geçen süre sayılmaz.',
  );
  static const UiCopy continueBar = (
    'Continue from the start of this bar',
    'Bu ölçünün başından sürdür',
  );
  static const UiCopy startOver = ('Start over', 'Baştan başla');

  static const List<UiCopy> all = [title, continueBar, startOver];
}
