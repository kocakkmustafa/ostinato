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
    this.markSigns = false,
    this.chords = const [],
    this.sections = const [StaffSection(fromBar: 0)],
  });

  /// The lesson says "the TAB is hidden": closed until the learner opens it.
  final bool tabHidden;

  /// The lesson is about ♯, ♭ and ♮: they stand out in colour.
  final bool markSigns;

  /// Notes below a note of the line that the second, unmeasured run plays
  /// with it. The measured run plays the line alone.
  final List<({int bar, double beat, List<String> below})> chords;
  final List<StaffSection> sections;

  StaffSection sectionAt(int bar) =>
      sections.lastWhere((s) => s.fromBar <= bar, orElse: () => sections.first);
}

/// The lessons of the practice screen whose text has the learner read from
/// written music. Key, second time signature and "the TAB is hidden" stand
/// only in the lesson TEXT, so they are repeated here;
/// `test/o2_143_staff_test.dart` holds every entry against that text.
/// `gtr-s4-m18-07` (two voices) is not here: it needs the chord engine and
/// never opens the practice screen; its lesson page shows [twoVoiceLine].
const Map<String, PracticeStaffPlan> practiceStaffPlans = {
  // "The score and fingering on screen are an Ostinato edition."
  'gtr-s3-m12-11': PracticeStaffPlan(),
  'gtr-s4-m18-01': PracticeStaffPlan(tabHidden: true),
  'gtr-s4-m18-02': PracticeStaffPlan(tabHidden: true),
  'gtr-s4-m18-03': PracticeStaffPlan(),
  // "accidentals highlighted on the staff"
  'gtr-s4-m18-04': PracticeStaffPlan(markSigns: true),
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
  // "open strings 4, 3 and 2 in bar 8; open string 3, string 2 at fret 1 and
  // open string 1 in bar 16"; the top note is in the line.
  'gtr-s4-m19a-13': PracticeStaffPlan(
    chords: [
      (bar: 7, beat: 1, below: ['D3', 'G3']),
      (bar: 15, beat: 1, below: ['G3', 'C4']),
    ],
  ),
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
  dottedEighth(.75),
  eighth(.5),
  sixteenth(.25);

  const StaffValue(this.beats);
  final double beats;

  bool get dotted =>
      this == dottedHalf || this == dottedQuarter || this == dottedEighth;

  /// Flags, or beams where neighbours are joined.
  int get flags => switch (this) {
    dottedEighth || eighth => 1,
    sixteenth => 2,
    _ => 0,
  };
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
    this.below = const [],
    this.voice,
  });

  final double startBeat;
  final StaffValue value;
  final PracticeEvent? event;

  /// Half line spaces above the bottom line, as WRITTEN: guitar is written one
  /// octave above the sound, so open string 3 (G3) stands on the second line.
  final int? step;

  /// The sign in front of the note, only where it is written.
  final StaffAccidental? accidental;

  /// Notes on the same stem that are not part of the measured line.
  final List<({String name, int step})> below;

  /// Two voices on one staff: 1 = upper (stems up), 0 = lower (stems down).
  final int? voice;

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

  /// Short notes joined by a beam: index lists into [symbols], two or more each.
  final List<List<int>> beams;
}

final RegExp _name = RegExp(r'^([A-G])([#b♯♭]?)(\d)$');

/// Order in which the sharps of a key signature are written.
const String _sharpOrder = 'FCGDAEB';

/// Written treble step of a sounding guitar pitch (`G3` → 2, second line).
int guitarStaffStep(String letter, int octave) =>
    'CDEFGAB'.indexOf(letter) + (octave + 1) * 7 - 30;

int _stepOf(String natural) =>
    guitarStaffStep(natural[0], int.parse(natural.substring(1)));

/// A line in two voices, as the lesson writes it: `A2h+E4q C4q` is a bass half
/// note under two melody quarters. Four quarters a bar, natural notes only;
/// null when anything else is written.
List<StaffBar>? engraveTwoVoices(String sequence) {
  final head = RegExp(r'^\s*4/4\s*:').firstMatch(sequence);
  if (head == null) return null;
  final note = RegExp(r'^([A-G]\d)([whq])$');
  final bars = <StaffBar>[];
  var index = 0;
  for (final text in sequence.substring(head.end).split('|')) {
    final start = bars.length * 4.0;
    // End of the lower and of the upper voice so far.
    final ends = [start, start];
    final symbols = <StaffSymbol>[];
    for (final token in text.trim().split(RegExp(r'\s+'))) {
      final parts = token.split('+');
      if (parts.length > 2 || (parts.length == 2 && ends[0] != ends[1])) {
        return null;
      }
      for (var i = 0; i < parts.length; i++) {
        final m = note.firstMatch(parts[i]);
        if (m == null) return null;
        final voice = parts.length == 1 ? 1 : i;
        final value = switch (m[2]) {
          'w' => StaffValue.whole,
          'h' => StaffValue.half,
          _ => StaffValue.quarter,
        };
        symbols.add(
          StaffSymbol(
            startBeat: ends[voice],
            value: value,
            step: _stepOf(m[1]!),
            voice: voice,
            event: PracticeEvent(
              index: index++,
              kind: PracticeEventKind.pitch,
              startBeat: ends[voice],
              durationBeats: value.beats,
              bar: bars.length,
              pitchName: m[1],
            ),
          ),
        );
        ends[voice] += value.beats;
      }
    }
    if (ends[0] != start + 4 || ends[1] != start + 4) return null;
    bars.add(
      StaffBar(
        index: bars.length,
        startBeat: start,
        sharps: 0,
        meter: (top: 4, bottom: 4),
        symbols: List.unmodifiable(symbols),
        beams: const [],
      ),
    );
  }
  return List.unmodifiable(bars);
}

/// The two-voice staff a guitar lesson page shows; null for every other
/// lesson.
List<StaffBar>? twoVoiceLine(String lessonId, String? sequence) =>
    lessonId == 'gtr-s4-m18-07' && sequence != null
    ? engraveTwoVoices(sequence)
    : null;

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
    final pulse = isCompound(meter) ? 1.5 : 1.0;
    var at = start;
    bool restTo(double to) {
      while (to - at > 1e-9) {
        final gap = to - at + 1e-9;
        final from = (at - start) % pulse;
        // Inside a beat a rest stands on its own grid and ends with the beat,
        // so the beat stays visible; a half rest only on an even beat.
        final value = from == 0 && pulse == 1.5 && gap >= 1.5
            ? StaffValue.dottedQuarter
            : pulse == 1 && gap >= 2 && (at - start) % 2 == 0
            ? StaffValue.half
            : const [
                    StaffValue.quarter,
                    StaffValue.eighth,
                    StaffValue.sixteenth,
                  ]
                  .where(
                    (v) =>
                        v.beats <= gap &&
                        v.beats <= pulse - from &&
                        from % v.beats == 0,
                  )
                  .firstOrNull;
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
          below: [
            for (final c in plan.chords)
              if (c.bar == b && start + c.beat == e.startBeat)
                for (final name in c.below) (name: name, step: _stepOf(name)),
          ],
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

/// Neighbouring eighths and sixteenths inside one felt beat: a quarter, or a
/// dotted quarter in 6/8.
List<List<int>> _beams(
  List<StaffSymbol> symbols,
  double start,
  ({int top, int bottom}) meter,
) {
  final beat = isCompound(meter) ? 1.5 : 1.0;
  final groups = <int, List<int>>{};
  for (var i = 0; i < symbols.length; i++) {
    final s = symbols[i];
    if (s.isRest || s.value.flags == 0) continue;
    groups.putIfAbsent(((s.startBeat - start) / beat).floor(), () => []).add(i);
  }
  return [
    for (final g in groups.values)
      // Only an unbroken run is joined; `e q e` keeps its flags.
      if (g.length > 1 && g.last - g.first == g.length - 1) g,
  ];
}
