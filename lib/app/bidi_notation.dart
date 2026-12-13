import 'package:flutter/widgets.dart';

/// Direction isolation for left-to-right notation inside right-to-left text.
///
/// In an Arabic sentence the bidi algorithm mirrors neutral symbols around
/// numbers: `♩=60` shows as `60=♩` and `5→7` as `7→5` (the arrow then points
/// the wrong way). Wrapping the notation in a left-to-right isolate
/// (LRI U+2066 … PDI U+2069) keeps it in reading order without changing a
/// single visible character.
///
/// What is isolated (the notation a learner reads as one unit):
/// * a tempo mark: `♩=60`, `♩.=50`, `♩={v0}`, also a chain such as
///   `♩=60/80`, `♩=60 → ♩=80`, `♩=60–80`;
/// * an arrow chain whose every side is a Latin / digit / ♭ ♯ token:
///   `5→7`, `E4→F4`, `1→9→1`, `p→f→p`, `Em→Am`, `F#→G`, a single `↔`.
///
/// What is left alone: an arrow that touches an Arabic word (`الجزئي→G`) is
/// prose, not notation; the sentence's own direction decides it. A chain made
/// only of `{placeholders}` is left alone too, because its values may be
/// Arabic words.
const String _lri = '\u2066';
const String _pdi = '\u2069';

const String _ph = r'\{[A-Za-z][A-Za-z0-9_]*\}';
const String _num = '(?:[0-9]+|$_ph)';
const String _tempo = '♩\\.? ?= ?$_num';
// A token may hold slashes: fret/finger pairs such as `4/0` in `4/0→3/2`.
const String _tok = '(?:[A-Za-z0-9#♭♯]+(?:/[A-Za-z0-9#♭♯]+)*|$_ph)';

final RegExp _notation = RegExp(
  '$_tempo(?: ?[/–→↔] ?(?:$_tempo|$_tok))*'
  '|$_tok(?: ?[→↔] ?(?:$_tempo|$_tok))+',
);
final RegExp _placeholder = RegExp(_ph);
final RegExp _hasLetterOrDigit = RegExp('[A-Za-z0-9]');

/// [text] with every tempo mark and Latin arrow chain wrapped in LRI…PDI.
/// Pure and idempotent on its own output; returns [text] unchanged when it
/// holds no such notation.
String isolateLtrNotation(String text) {
  if (!text.contains('♩') && !text.contains('→') && !text.contains('↔')) {
    return text;
  }
  return text.replaceAllMapped(_notation, (m) {
    final run = m.group(0)!;
    final start = m.start;
    // Already isolated by the source text: leave it.
    if (start > 0 && text[start - 1] == _lri) return run;
    // An arrow chain of placeholders only carries no notation of its own.
    if (!run.contains('♩') &&
        !_hasLetterOrDigit.hasMatch(run.replaceAll(_placeholder, ''))) {
      return run;
    }
    return '$_lri$run$_pdi';
  });
}

/// [text] for display under [context]: isolated when the text direction is
/// right to left, otherwise unchanged. For notation built in code
/// (`'♩=${bpm}'`) that does not pass through the translation catalog.
String ltrNotation(BuildContext context, String text) =>
    Directionality.of(context) == TextDirection.rtl
    ? isolateLtrNotation(text)
    : text;

/// [text] wrapped in one LRI…PDI isolate (a plain number range such as
/// `1–2`). Idempotent; empty text stays empty.
String isolateLtrRun(String text) {
  if (text.isEmpty || text.startsWith(_lri)) return text;
  return '$_lri$text$_pdi';
}

/// [isolateLtrRun] under a right-to-left [context]; unchanged otherwise.
String ltrRun(BuildContext context, String text) =>
    Directionality.of(context) == TextDirection.rtl
    ? isolateLtrRun(text)
    : text;
