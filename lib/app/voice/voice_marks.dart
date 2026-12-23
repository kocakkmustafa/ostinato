/// The marks of a sung line (O2-158): soft and strong, accents, short notes
/// and slurs, by bar (1 = the first). They are the ones the lesson writes
/// about; those of Concone's No. 6 are our own ("the Ostinato edition"). The
/// app measures none of them.
final class VoiceMarks {
  const VoiceMarks({
    this.loudness = const {},
    this.accents = const {},
    this.short = const {},
    this.slurs = const [],
  });

  static const none = VoiceMarks();

  static VoiceMarks of(String lessonId) => _of[lessonId] ?? none;

  static Iterable<String> get lessons => _of.keys;

  /// What is written under the first note of a bar.
  final Map<int, String> loudness;

  /// Bar, and which note in it (0 = the first).
  final Set<(int, int)> accents;

  /// Bars of staccato notes.
  final Set<int> short;

  /// From the first note of one bar to the last of another.
  final List<(int, int)> slurs;

  static const Map<String, VoiceMarks> _of = {
    'voc-s2-m08-10': VoiceMarks(
      loudness: {1: 'p', 3: 'cresc.', 4: 'f', 6: 'dim.', 7: 'p'},
    ),
    'voc-s3-m14-02': VoiceMarks(short: {1, 2}),
    'voc-s3-m14-04': VoiceMarks(accents: {(1, 0), (2, 2), (3, 3), (4, 0)}),
    'voc-s3-m14-11': VoiceMarks(
      accents: {(2, 0), (7, 0)},
      short: {3, 6},
      slurs: [(1, 2), (4, 5), (7, 7)],
    ),
    'voc-s3-m14-12': VoiceMarks(
      accents: {(2, 0), (10, 0), (15, 0)},
      short: {3, 7, 9, 11},
      slurs: [(1, 1), (5, 5), (13, 13)],
    ),
    'voc-s4-m17-02': VoiceMarks(
      slurs: [(1, 1), (2, 2), (3, 3), (4, 4), (5, 5), (6, 6), (7, 7), (8, 8)],
    ),
    // Printed with a wedge in Vaccai.
    'voc-s4-m17-11': VoiceMarks(accents: {(19, 1)}),
    'voc-s4-m19-13': VoiceMarks(accents: {(10, 2), (12, 2)}),
    'voc-s4-m19-11': VoiceMarks(loudness: {1: 'p', 5: 'f', 7: 'p'}),
  };
}
