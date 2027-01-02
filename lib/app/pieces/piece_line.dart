/// Reads the note text of a stored piece into bars that a screen can show.
library;

/// One note or rest. [pitch] is null for a rest. [beats] counts quarter notes.
/// Claps (`x`, the rhythm drafts) are not read: no shipped piece has one.
typedef PieceNote = ({String? pitch, double beats});

const Map<String, double> _lengths = {
  'w': 4,
  'h': 2,
  'q': 1,
  'e': .5,
  's': .25,
};

double _length(String text) {
  final dotted = text.endsWith('.');
  final base = _lengths[dotted ? text.substring(0, text.length - 1) : text];
  if (base == null) throw FormatException('unknown length $text');
  return dotted ? base * 1.5 : base;
}

/// The bars of [line]: `|` between bars, spaces between notes. A note is
/// `C4:q`, a rest the length and `r` (`qr`), `~` ties two lengths. Throws a
/// [FormatException] on anything else.
List<List<PieceNote>> pieceBars(String line) => [
  for (final bar in line.split('|'))
    [for (final token in bar.trim().split(RegExp(r'\s+'))) _note(token)],
];

PieceNote _note(String token) {
  final colon = token.indexOf(':');
  var length = token.substring(colon + 1);
  String? pitch;
  if (colon >= 0) {
    pitch = token.substring(0, colon);
    if (!RegExp(r'^[A-G][#b]?\d$').hasMatch(pitch)) {
      throw FormatException('unknown note $token');
    }
  } else {
    if (!length.endsWith('r')) throw FormatException('unknown note $token');
    length = length.substring(0, length.length - 1);
  }
  return (
    pitch: pitch,
    beats: length.split('~').fold(0.0, (sum, part) => sum + _length(part)),
  );
}
