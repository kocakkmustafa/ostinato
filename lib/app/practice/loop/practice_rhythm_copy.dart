import '../../ui_copy.dart';

/// Copy for rhythm-only lines (A3 onset timing) on the practice and result
/// screens. Mirrored in `content/ui/practice-rhythm.json`; see
/// `test/ui_copy_catalog_test.dart`. A beat off the window is "early or
/// late", never "wrong".
abstract final class RhythmCopy {
  static const UiCopy earlyOrLate = ('Early or late', 'Erken ya da geç');
  static const UiCopy onTime = ('On time', 'Zamanında');
  static const UiCopy gateOnTime = (
    'On time ≥ {v0} (within ±{v1} ms)',
    'Zamanında ≥ {v0} (±{v1} ms içinde)',
  );
  static const UiCopy onTimeNote = (
    'On time counts only the beats I could hear; "couldn\'t hear" is reported apart.',
    'Zamanında oranı yalnız duyabildiğim vuruşları sayar; "duyamadım" ayrı raporlanır.',
  );
  static const UiCopy timingRelative = (
    '{v0} ms · relative',
    '{v0} ms · göreli',
  );
  static const UiCopy relativeNote = (
    'Latency is not calibrated on this output, so timing was measured against your own steady offset. Calibrate it to compare with the click exactly.',
    'Bu çıkışta gecikme kalibre edilmedi; zamanlama senin sabit kaymana göre ölçüldü. Klikle tam karşılaştırmak için kalibrasyon yap.',
  );
  static const UiCopy earlyLate = (
    'Early: {v0} · Late: {v1}',
    'Erken: {v0} · Geç: {v1}',
  );

  static const List<UiCopy> all = [
    earlyOrLate,
    onTime,
    gateOnTime,
    onTimeNote,
    timingRelative,
    relativeNote,
    earlyLate,
  ];
}

/// O2-143: the staff above the TAB. Mirrored in
/// `content/ui/practice-staff.json`; see `test/ui_copy_catalog_test.dart`.
/// The names of the note values are those of `DrillCopy`.
abstract final class PracticeStaffCopy {
  static const UiCopy showTab = ('Show the TAB', 'Tabı göster');
  static const UiCopy hideTab = ('Hide the TAB', 'Tabı gizle');
  static const UiCopy barOf = ('Bar {v0} of {v1}', 'Ölçü {v0} / {v1}');
  static const UiCopy previousBar = ('Previous bar', 'Önceki ölçü');
  static const UiCopy nextBar = ('Next bar', 'Sonraki ölçü');

  /// Spoken: bar, bar count, time signature.
  static const UiCopy staffBar = (
    'Staff, bar {v0} of {v1}, time signature {v2}',
    'Porte, ölçü {v0} / {v1}, ölçü işareti {v2}',
  );
  static const UiCopy keySharps = (
    'Key signature: sharps on {v0}',
    'Donanım: {v0} için diyez',
  );
  static const UiCopy dottedHalf = ('dotted half note', 'noktalı ikilik');
  static const UiCopy dottedEighth = (
    'dotted eighth note',
    'noktalı sekizlik',
  );
  static const UiCopy sixteenth = ('sixteenth note', 'on altılık');
  static const UiCopy dottedQuarterRest = (
    'dotted quarter rest',
    'noktalı dörtlük sus',
  );
  static const UiCopy eighthRest = ('eighth rest', 'sekizlik sus');
  static const UiCopy sixteenthRest = ('sixteenth rest', 'on altılık sus');

  /// The incomplete bar before bar 1.
  static const UiCopy pickup = ('Pickup', 'Ön çekim');

  /// Heading on the page of a lesson with two voices on one staff.
  static const UiCopy bothVoices = ('Both voices', 'İki ses birlikte');

  /// Spoken: the notes of one voice.
  static const UiCopy upperVoice = ('Upper voice: {v0}', 'Üst ses: {v0}');
  static const UiCopy lowerVoice = ('Lower voice: {v0}', 'Alt ses: {v0}');

  static const List<UiCopy> all = [
    showTab,
    hideTab,
    barOf,
    previousBar,
    nextBar,
    staffBar,
    keySharps,
    dottedHalf,
    dottedEighth,
    sixteenth,
    dottedQuarterRest,
    eighthRest,
    sixteenthRest,
    pickup,
    bothVoices,
    upperVoice,
    lowerVoice,
  ];
}
