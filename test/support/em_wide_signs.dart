// O2-116 (L4): Japanese, Korean and Chinese signs are in no bundled font, the
// phone draws them from its own. The test engine has no such font and draws the
// "missing" box of Hanken Grotesk instead, which is only 0.51 em wide: a line
// of Japanese would look half as long as it is. Here the font bytes are given
// those signs in memory, one em wide each, which is their true width (Korean is
// a little narrower on a phone). No font file is changed or added.
import 'dart:typed_data';

const List<(int, int)> _wideRanges = <(int, int)>[
  (0x2E80, 0x2FDF),
  (0x3000, 0x31FF),
  (0x3400, 0x4DBF),
  (0x4E00, 0x9FFF),
  (0xAC00, 0xD7A3),
  (0xF900, 0xFAFF),
  (0xFE30, 0xFE4F),
  (0xFF01, 0xFF60),
  (0xFFE0, 0xFFE6),
];

/// Its drawing stands in for every wide sign; no text of the app uses it.
const int _standIn = 0xB6; // ¶

/// [font] (TrueType) with every wide sign it lacks, one em wide.
Uint8List withEmWideSigns(Uint8List font) {
  final src = ByteData.sublistView(font);
  final tables = <String, (int, int, int)>{};
  for (var i = 0; i < src.getUint16(4); i++) {
    final record = 12 + 16 * i;
    tables[String.fromCharCodes(font, record, record + 4)] = (
      record,
      src.getUint32(record + 8),
      src.getUint32(record + 12),
    );
  }
  final (cmapRecord, cmap, _) = tables['cmap']!;
  final signs = _readCmap(src, cmap);
  final glyph = signs[_standIn]!;
  if (glyph >= src.getUint16(tables['hhea']!.$2 + 34)) {
    throw StateError('the stand-in glyph has no width of its own');
  }
  for (final (from, to) in _wideRanges) {
    for (var c = from; c <= to; c++) {
      signs.putIfAbsent(c, () => glyph);
    }
  }

  // One new character table (format 12, one group per sign) at the end.
  final codes = signs.keys.toList()..sort();
  final start = (font.length + 3) & ~3;
  final length = 12 + 16 + 12 * codes.length;
  final out = Uint8List(start + length)..setAll(0, font);
  final data = ByteData.sublistView(out);
  data
    ..setUint16(start + 2, 1)
    ..setUint16(start + 4, 3)
    ..setUint16(start + 6, 10)
    ..setUint32(start + 8, 12)
    ..setUint16(start + 12, 12)
    ..setUint32(start + 16, 16 + 12 * codes.length)
    ..setUint32(start + 24, codes.length);
  for (final (i, c) in codes.indexed) {
    final at = start + 28 + 12 * i;
    data
      ..setUint32(at, c)
      ..setUint32(at + 4, c)
      ..setUint32(at + 8, signs[c]!);
  }
  data
    ..setUint32(cmapRecord + 8, start)
    ..setUint32(cmapRecord + 12, length)
    ..setUint16(
      tables['hmtx']!.$2 + 4 * glyph,
      src.getUint16(tables['head']!.$2 + 18),
    );
  return out;
}

/// Sign to glyph, from the Windows Unicode table (format 4).
Map<int, int> _readCmap(ByteData d, int cmap) {
  for (var i = 0; i < d.getUint16(cmap + 2); i++) {
    final record = cmap + 4 + 8 * i;
    final at = cmap + d.getUint32(record + 4);
    if (d.getUint16(record) != 3 ||
        d.getUint16(record + 2) != 1 ||
        d.getUint16(at) != 4) {
      continue;
    }
    final out = <int, int>{};
    final segX2 = d.getUint16(at + 6);
    final ends = at + 14;
    final starts = ends + segX2 + 2;
    final deltas = starts + segX2;
    final offsets = deltas + segX2;
    for (var s = 0; s < segX2; s += 2) {
      final offset = d.getUint16(offsets + s);
      final delta = d.getUint16(deltas + s);
      final first = d.getUint16(starts + s);
      for (var c = first; c <= d.getUint16(ends + s) && c < 0xFFFF; c++) {
        var g = offset == 0
            ? c
            : d.getUint16(offsets + s + offset + 2 * (c - first));
        if (offset == 0 || g != 0) g = (g + delta) & 0xFFFF;
        if (g != 0) out[c] = g;
      }
    }
    return out;
  }
  throw StateError('no Unicode character table (3, 1, format 4)');
}
