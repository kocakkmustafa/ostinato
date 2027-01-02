/// The six courses registered ahead of their lessons. Each is closed until its
/// switch in `ostinato_release_policy.dart` is turned on; that file is not read
/// here, so the practice loop can use this list.
library;

/// How a written line of the course is run in the practice loop.
enum NewCourseLine {
  /// Single notes with timing, and rhythm-only lines.
  notes,

  /// Rhythm-only lines: clapping and tapping.
  rhythm,
}

/// Course code (the first three letters of every lesson id) to its line.
const Map<String, NewCourseLine> ostinatoNewCourses = {
  'uke': NewCourseLine.notes, // ukulele
  'bas': NewCourseLine.notes, // electric bass
  'vln': NewCourseLine.notes, // violin
  'flt': NewCourseLine.notes, // flute and recorder
  'rhy': NewCourseLine.rhythm, // rhythm and hand percussion
  'rth': NewCourseLine.rhythm, // music reading and theory
};
