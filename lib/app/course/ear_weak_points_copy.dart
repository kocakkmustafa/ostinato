import '../ui_copy.dart';

/// OST-080 PR-2 — copy of the ear-course card "exercises you found tricky".
///
/// The card restates the learner's own recent first-try results, kept on this
/// device only (`EarWeakPointsStore`). No promise and no diagnosis; counts
/// come from placeholders, never from the copy: `{v0}` lesson title, `{v1}`
/// first tries right, `{v2}` first tries counted. Whether and where the card
/// shows is the interface owner's (OST-080 hand-over note). The JSON mirror is
/// `content/ui/ear-weak-points.json`.
abstract final class EarWeakPointsCopy {
  /// Card heading.
  static const UiCopy title = (
    'Exercises you found tricky',
    'Zorlandığın alıştırmalar',
  );

  /// One row: `{v0}` lesson title, `{v1}` right, `{v2}` counted.
  static const UiCopy row = (
    '{v0}: {v1} of {v2} right on the first try in your recent practice',
    '{v0}: son çalışmalarında ilk denemede {v2} sorudan {v1} tanesi doğru',
  );

  /// Row action: practise that lesson's drill again.
  static const UiCopy action = ('Practise again', 'Yeniden çalış');

  /// Footnote under the card: where the numbers come from.
  static const UiCopy note = (
    'Based only on your recent practice on this device.',
    'Yalnız bu cihazdaki son çalışmalarına bakar.',
  );

  /// Accessibility label of the row action; `{v0}` lesson title.
  static const UiCopy actionLabel = (
    'Practise again: {v0}',
    'Yeniden çalış: {v0}',
  );

  static const List<UiCopy> all = [title, row, action, note, actionLabel];
}
