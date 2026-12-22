// Shared by the listening vector tests (O2-137): the formula signals that both
// sides build for themselves, and the search for cases on both sides of a
// limit. The Rust half of the signals is
// `rust/parity/tests/common_signal/mod.rs`.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

typedef Json = Map<String, dynamic>;

/// `flutter test --dart-define=WRITE_VECTORS=true <file>` writes the vector
/// file again from the Dart code; without it the file is only checked.
const writeVectors = bool.fromEnvironment('WRITE_VECTORS');

/// A signal described in numbers: tones `{hz, amp, from, to, decay, glide}`
/// (samples, 1/s, relative change of the frequency per second), `noise`
/// `[amp, seed]` and `set` `[first, count, value]`. The value is rounded to a
/// 16-bit step, so that the last bit of a system `sin` cannot reach the input.
List<double> buildSignal(Json s) {
  final rate = s['rate'] as int, n = s['n'] as int;
  final x = List<double>.filled(n, 0);
  for (final t in (s['tones'] as List? ?? const []).cast<Json>()) {
    final hz = (t['hz'] as num).toDouble(), amp = (t['amp'] as num).toDouble();
    final from = t['from'] as int? ?? 0;
    final to = math.min(n, t['to'] as int? ?? n);
    final decay = (t['decay'] as num? ?? 0).toDouble();
    final glide = (t['glide'] as num? ?? 0).toDouble();
    for (var i = from; i < to; i++) {
      final at = (i - from) / rate;
      final turns = hz * (at + glide * at * at / 2);
      x[i] += amp * math.exp(-decay * at) * math.sin(2 * math.pi * turns);
    }
  }
  final noise = s['noise'] as List?;
  if (noise != null) {
    final amp = (noise[0] as num).toDouble();
    var state = noise[1] as int;
    for (var i = 0; i < n; i++) {
      state = (state * 1103515245 + 12345) & 0x7fffffff;
      x[i] += amp * (state / 1073741824 - 1);
    }
  }
  for (var i = 0; i < n; i++) {
    x[i] = (x[i] * 32768).round() / 32768;
  }
  for (final p in (s['set'] as List? ?? const []).cast<List<dynamic>>()) {
    final value = p[2] == 'nan' ? double.nan : (p[2] as num).toDouble();
    x.fillRange(p[0] as int, (p[0] as int) + (p[1] as int), value);
  }
  return x;
}

/// Partials 1..[count] of one string: amplitudes fall with [slope].
List<Json> partials(
  double hz, {
  double amp = .3,
  int count = 6,
  double slope = 1,
  int from = 0,
  double decay = 0,
  double glide = 0,
}) => [
  for (var k = 1; k <= count; k++)
    {
      'hz': hz * k,
      'amp': amp / math.pow(k, slope),
      if (from != 0) 'from': from,
      if (decay != 0) 'decay': decay,
      if (glide != 0) 'glide': glide,
    },
];

double noteHz(num midi) => 440 * math.pow(2, (midi - 69) / 12).toDouble();

Json jsonCopy(Object? value) => jsonDecode(jsonEncode(value)) as Json;

/// [input] with the value at [path] (keys and list indices) replaced.
Json withValue(Json input, List<Object> path, Object? value) {
  final copy = jsonCopy(input);
  dynamic at = copy;
  for (final key in path.take(path.length - 1)) {
    at = at is Map ? (at[key] ??= <String, dynamic>{}) : at[key as int];
  }
  at[path.last] = value;
  return copy;
}

/// Two inputs just beside the limit where [label] changes between [lo] and
/// [hi]: at most 1e-6 apart, or neighbouring whole numbers.
List<Json> besideLimit(
  Json input,
  List<Object> path,
  num lo,
  num hi,
  String Function(Json input) label,
) {
  String at(num v) => label(withValue(input, path, v));
  final low = at(lo);
  if (low == at(hi)) {
    throw StateError('no limit on $path between $lo and $hi: $low');
  }
  var a = lo, b = hi;
  if (lo is int && hi is int) {
    while ((b - a).abs() > 1) {
      final mid = (a + b) ~/ 2;
      at(mid) == low ? a = mid : b = mid;
    }
  } else {
    while ((b - a).abs() > 1e-6) {
      final mid = (a + b) / 2;
      at(mid) == low ? a = mid : b = mid;
    }
  }
  return [withValue(input, path, a), withValue(input, path, b)];
}

/// Writes `{version, note, ...head, cases}` with one case per line.
void writeVectorFile(String path, Json head, List<Json> cases) {
  final lines = [for (final c in cases) jsonEncode(c)].join(',\n');
  final open = jsonEncode({'version': 1, ...head});
  File(path).writeAsStringSync(
    '${open.substring(0, open.length - 1)},"cases":[\n$lines\n]}\n',
  );
}

/// Same shape and labels; doubles within [tolerance].
String? firstDifference(Object? want, Object? got, double tolerance) {
  if (want is double || got is double) {
    if (want is! num || got is! num) return '$want / $got';
    return (want - got).abs() <= tolerance ? null : '$want / $got';
  }
  if (want is Map && got is Map) {
    if (want.length != got.length) return '$want / $got';
    for (final k in want.keys) {
      final d = firstDifference(want[k], got[k], tolerance);
      if (d != null) return '$k: $d';
    }
    return null;
  }
  if (want is List && got is List) {
    if (want.length != got.length) return '$want / $got';
    for (var i = 0; i < want.length; i++) {
      final d = firstDifference(want[i], got[i], tolerance);
      if (d != null) return '[$i]: $d';
    }
    return null;
  }
  return want == got ? null : '$want / $got';
}
