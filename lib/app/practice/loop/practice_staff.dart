import 'practice_score.dart';

/// O2-143: the staff of a guitar line, worked out from the notes the TAB strip
/// already has ([PracticeScore]); there is no second list of notes. Pure Dart.

/// From [fromBar] (0-based) on: this key signature and time signature.
final class StaffSection {
  const StaffSection({required this.fromBar, this.sharps = 0, this.meter});

  final int fromBar;

  /// Sharps of the key signature, in their written order (F, C, …).
  final int sharps;

  /// Null = the time signature written before the line.
  final ({int top, int bottom})? meter;
}

/// How one lesson shows its staff.
final class PracticeStaffPlan {
  const PracticeStaffPlan({
    this.tabHidden = false,
    this.sections = const [StaffSection(fromBar: 0)],
  });

  /// The lesson says "the TAB is hidden": closed until the learner opens it.
  final bool tabHidden;
  final List<StaffSection> sections;

  StaffSection sectionAt(int bar) =>
      sections.lastWhere((s) => s.fromBar <= bar, orElse: () => sections.first);
}

/// The lessons of the practice screen whose text has the learner read from
/// written music. Key, second time signature and "the TAB is hidden" stand
/// only in the lesson TEXT, so they are repeated here;
/// `test/o2_143_staff_test.dart` holds every entry against that text.
/// `gtr-s4-m18-07` (two voices) is not here: it needs the chord engine and
/// never opens the practice screen.
const Map<String, PracticeStaffPlan> practiceStaffPlans = {
  'gtr-s4-m18-01': PracticeStaffPlan(tabHidden: true),
  'gtr-s4-m18-02': PracticeStaffPlan(tabHidden: true),
  'gtr-s4-m18-03': PracticeStaffPlan(),
  'gtr-s4-m18-04': PracticeStaffPlan(),
  // "Read the G major line, then the D major line, eight bars each."
  'gtr-s4-m18-05': PracticeStaffPlan(
    sections: [
      StaffSection(fromBar: 0, sharps: 1),
      StaffSection(fromBar: 8, sharps: 2),
    ],
  ),
  // "play the 3/4 line and the 6/8 line, eight bars each"
  'gtr-s4-m18-06': PracticeStaffPlan(
    sections: [
      StaffSection(fromBar: 0),
      StaffSection(fromBar: 8, meter: (top: 6, bottom: 8)),
    ],
  ),
  'gtr-s4-m18-09': PracticeStaffPlan(),
  // "D major has two sharps, F♯ and C♯."
  'gtr-s4-m18-13': PracticeStaffPlan(
    sections: [StaffSection(fromBar: 0, sharps: 2)],
  ),
  'gtr-s4-m19a-13': PracticeStaffPlan(),
  'gtr-s4-m19a-17': PracticeStaffPlan(),
};

enum StaffAccidental { sharp, flat, natural }

/// Written lengths in quarter-note beats.
enum StaffValue {
  whole(4),
  dottedHalf(3),
  half(2),
  dottedQuarter(1.5),
  quarter(1),
  eighth(.5);

  const StaffValue(this.beats);
  final double beats;

  bool get dotted => this == dottedHalf || this == dottedQuarter;
  bool get hollow => beats >= 2;
  bool get stemmed => this != whole;

  static StaffValue? of(double beats) {
    for (final v in values) {
      if ((v.beats - beats).abs() < 1e-9) return v;
    }
    return null;
  }
}

/// A note ([event], [step]) or a rest (both null).
final class StaffSymbol {
  const StaffSymbol({
    required this.startBeat,
    required this.value,
    this.event,
    this.step,
    this.accidental,
  });

  final double startBeat;
  final StaffValue value;
  final PracticeEvent? event;

  /// Half line spaces above the bottom line, as WRITTEN: guitar is written one
  /// octave above the sound, so open string 3 (G3) stands on the second line.
  final int? step;

  /// The sign in front of the note, only where it is written.
  final StaffAccidental? accidental;

  bool get isRest => event == null;
}

final class StaffBar {
  const StaffBar({
    required this.index,
    required this.startBeat,
    required this.sharps,
    required this.meter,
    required this.symbols,
    required this.beams,
  });

  final int index;
  final double startBeat;
  final int sharps;
  final ({int top, int bottom}) meter;
  final List<StaffSymbol> symbols;

  /// Eighths joined by a beam: index lists into [symbols], two or more each.
  final List<List<int>> beams;
}

final RegExp _name = RegExp(r'^([A-G])([#b♯♭]?)(\d)$');

/// Order in which the sharps of a key signature are written.
const String _sharpOrder = 'FCGDAEB';

/// Written treble step of a sounding guitar pitch (`G3` → 2, second line).
int guitarStaffStep(String letter, int octave) =>
    'CDEFGAB'.indexOf(letter) + (octave + 1) * 7 - 30;

/// The bars of [score] on a staff, or null when a note or a rest cannot be
/// written faithfully (then nothing is guessed and the TAB stays).
List<StaffBar>? engraveStaff(PracticeScore score) {
  final plan = score.staff;
  if (plan == null) return null;
  final perBar = score.beatsPerBar.toDouble();
  final bars = <StaffBar>[];
  for (var b = 0; b < score.barCount; b++) {
    final section = plan.sectionAt(b);
    final meter = section.meter ?? score.meter;
    if (meter.top * 4 / meter.bottom != perBar) return null;
    final start = b * perBar, end = start + perBar;
    final symbols = <StaffSymbol>[];
    // Shift in force per written step: a sign holds until the bar line.
    final inForce = <int, int>{};
    var at = start;
    bool restTo(double to) {
      while (to - at > 1e-9) {
        final gap = to - at;
        // A half rest only on an even beat, so the beat stays visible.
        final half = gap >= 2 - 1e-9 && (at - start) % 2 == 0;
        final value = half
            ? StaffValue.half
            : gap >= 1 - 1e-9
            ? StaffValue.quarter
            : null;
        if (value == null) return false;
        symbols.add(StaffSymbol(startBeat: at, value: value));
        at += value.beats;
      }
      return true;
    }

    for (final e in score.startingIn(start, end)) {
      final match = e.pitchName == null ? null : _name.firstMatch(e.pitchName!);
      final value = StaffValue.of(e.durationBeats);
      if (match == null || value == null || e.endBeat > end + 1e-9) return null;
      if (!restTo(e.startBeat)) return null;
      final letter = match[1]!;
      final step = guitarStaffStep(letter, int.parse(match[3]!));
      final shift = switch (match[2]) {
        '#' || '♯' => 1,
        'b' || '♭' => -1,
        _ => 0,
      };
      final keyShift = _sharpOrder.indexOf(letter) < section.sharps ? 1 : 0;
      final sounding = inForce[step] ?? keyShift;
      if (shift != sounding) inForce[step] = shift;
      symbols.add(
        StaffSymbol(
          startBeat: e.startBeat,
          value: value,
          event: e,
          step: step,
          accidental: shift == sounding
              ? null
              : switch (shift) {
                  1 => StaffAccidental.sharp,
                  -1 => StaffAccidental.flat,
                  _ => StaffAccidental.natural,
                },
        ),
      );
      at = e.endBeat;
    }
    if (!restTo(end)) return null;
    bars.add(
      StaffBar(
        index: b,
        startBeat: start,
        sharps: section.sharps,
        meter: meter,
        symbols: List.unmodifiable(symbols),
        beams: _beams(symbols, start, meter),
      ),
    );
  }
  return List.unmodifiable(bars);
}

/// Neighbouring eighths inside one felt beat: a quarter, or a dotted quarter
/// in 6/8.
List<List<int>> _beams(
  List<StaffSymbol> symbols,
  double start,
  ({int top, int bottom}) meter,
) {
  final beat = meter.bottom == 8 && meter.top % 3 == 0 ? 1.5 : 1.0;
  final groups = <int, List<int>>{};
  for (var i = 0; i < symbols.length; i++) {
    final s = symbols[i];
    if (s.isRest || s.value != StaffValue.eighth) continue;
    groups.putIfAbsent(((s.startBeat - start) / beat).floor(), () => []).add(i);
  }
  return [
    for (final g in groups.values)
      // Only an unbroken run is joined; `e q e` keeps its flags.
      if (g.length > 1 && g.last - g.first == g.length - 1) g,
  ];
}
