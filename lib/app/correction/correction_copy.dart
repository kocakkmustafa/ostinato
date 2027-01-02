import '../ui_copy.dart';

/// Sentences spoken after a take that names a note. NOT APPROVED: listed in
/// `NOT_APPROVED.md` beside this file; no screen uses them yet.
abstract final class CorrectionCopy {
  static const UiCopy otherNote = (
    'Bar {v0}: I expected {v1} and heard {v2}. Play that bar slowly and let each note ring.',
    'Ölçü {v0}: {v1} bekliyordum, {v2} duydum. O ölçüyü yavaş çal ve her notanın tınlamasına izin ver.',
  );
  static const UiCopy octaveHigher = (
    'Bar {v0}: {v1} sounded an octave higher. Check which string and fret you used.',
    'Ölçü {v0}: {v1} bir oktav tiz duyuldu. Hangi teli ve perdeyi kullandığına bak.',
  );
  static const UiCopy octaveLower = (
    'Bar {v0}: {v1} sounded an octave lower. Check which string and fret you used.',
    'Ölçü {v0}: {v1} bir oktav pes duyuldu. Hangi teli ve perdeyi kullandığına bak.',
  );
  static const UiCopy offPitch = (
    'Bar {v0}: {v1} sounded a little off. Check the tuning, then try again.',
    'Ölçü {v0}: {v1} biraz kaymış duyuldu. Akordu kontrol edip tekrar dene.',
  );

  static const List<UiCopy> all = [
    otherNote,
    octaveHigher,
    octaveLower,
    offPitch,
  ];
}
