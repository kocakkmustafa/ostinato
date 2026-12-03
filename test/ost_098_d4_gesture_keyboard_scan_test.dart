// OST-098 D4 — a source scan for pointer-only touch targets.
//
// A GestureDetector (or Listener / pan / Draggable) is reachable by touch and
// mouse only. Every one in lib/ must either sit under a keyboard counterpart
// (Focus / FocusableActionDetector / Shortcuts / an onKeyEvent handler within
// the 12 lines above it) or be on the allow-list below, which carries a count
// and a reason per file. The gate only tightens: a new pointer-only target
// fails the scan, and an allow-list entry that no longer matches its counted
// hits fails too, so the list can only shrink.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// file (relative to the app root, '/' separators) → (hits, reason).
/// Remove an entry when its target gets a keyboard counterpart; never add one
/// without the owner's decision.
const Map<String, (int, String)> _allowed = <String, (int, String)>{
  'lib/app/stage/stage_home_screen.dart': (
    1,
    'the stage-layer scrim closes the layer by touch only and is excluded '
        'from semantics on purpose (OST-097); the keyboard way out is the '
        "layer's visible Close. Esc / DismissIntent is OST-098 D3; remove "
        'this entry when D3 lands.',
  ),
};

const int _lookBack = 12;

final RegExp _target = RegExp(
  r'\b(GestureDetector|RawGestureDetector|Draggable|LongPressDraggable|Listener)\s*(<[^>(]*>)?\s*\(|\bonPan(Start|Update|End)\s*:',
);
final RegExp _counterpart = RegExp(
  r'\b(Focus|FocusableActionDetector|Shortcuts|CallbackShortcuts)\s*\(|\bonKeyEvent\s*:',
);

/// Source with comments blanked (line numbers kept).
String _withoutComments(String source) {
  final noBlock = source.replaceAllMapped(
    RegExp(r'/\*[\s\S]*?\*/'),
    (m) => '\n' * '\n'.allMatches(m[0]!).length,
  );
  return noBlock
      .split('\n')
      .map((l) {
        final i = l.indexOf('//');
        return i < 0 ? l : l.substring(0, i);
      })
      .join('\n');
}

/// 1-based line numbers of pointer-only targets in [source].
List<int> pointerOnlyLines(String source) {
  final lines = _withoutComments(source).split('\n');
  final found = <int>[];
  for (var i = 0; i < lines.length; i++) {
    if (!_target.hasMatch(lines[i])) continue;
    final from = i - _lookBack < 0 ? 0 : i - _lookBack;
    final window = lines.sublist(from, i + 1).join('\n');
    if (!_counterpart.hasMatch(window)) found.add(i + 1);
  }
  return found;
}

/// The ONLY sources the scan skips: generated Dart files, by suffix. (The
/// translation catalogs are JSON under assets/l10n, not Dart under lib/, so
/// nothing in lib/ is skipped on their account.)
const List<String> _generatedSuffixes = <String>['.g.dart'];

String _slash(String path) => path.replaceAll('\\', '/');

List<File> _libDartFiles() =>
    Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        .toList()
      ..sort((a, b) => a.path.compareTo(b.path));

bool _isGenerated(File f) => _generatedSuffixes.any(f.path.endsWith);

Map<String, List<int>> _scanLib() {
  final out = <String, List<int>>{};
  final files = _libDartFiles().where((f) => !_isGenerated(f));
  for (final f in files) {
    final hits = pointerOnlyLines(f.readAsStringSync());
    if (hits.isNotEmpty) out[_slash(f.path)] = hits;
  }
  return out;
}

void main() {
  test('every pointer-only gesture target in lib has a keyboard counterpart '
      'or is on the allow-list', () {
    final hits = _scanLib();
    final unlisted = <String>[
      for (final e in hits.entries)
        if (!_allowed.containsKey(e.key))
          '${e.key}: lines ${e.value.join(', ')}',
    ];
    expect(
      unlisted,
      isEmpty,
      reason: 'pointer-only touch targets without a keyboard counterpart',
    );
  });

  test('the allow-list only shrinks: each entry matches exactly its counted '
      'hits', () {
    final hits = _scanLib();
    for (final e in _allowed.entries) {
      expect(
        hits[e.key]?.length ?? 0,
        e.value.$1,
        reason:
            '${e.key}: the count changed or the target is gone; fix the '
            'list (remove the entry once the target has a keyboard path)',
      );
    }
  });

  test('the scan skips only generated sources, named here', () {
    final skipped = [
      for (final f in _libDartFiles())
        if (_isGenerated(f)) _slash(f.path),
    ];
    // Named on purpose: today exactly this generated file is out of the scan.
    expect(skipped, ['lib/app/licenses/third_party_notices.g.dart']);
    expect(_generatedSuffixes, ['.g.dart']);
    expect(_libDartFiles().length, greaterThan(skipped.length));
  });

  test('allow-list entries carry a reason and a count', () {
    for (final e in _allowed.entries) {
      expect(e.value.$1, greaterThanOrEqualTo(1), reason: e.key);
      expect(e.value.$2.trim(), isNotEmpty, reason: e.key);
    }
  });

  test('the scan sees a planted pointer-only target', () {
    expect(pointerOnlyLines('child: GestureDetector(onTap: f),'), [1]);
    expect(pointerOnlyLines('x\nListener(onPointerDown: f)'), [2]);
    expect(pointerOnlyLines('Container(\n  onPanUpdate: (d) {},\n)'), [2]);
    expect(pointerOnlyLines('child: Draggable<int>(child: c)'), [1]);
    // A keyboard counterpart within 12 lines above makes it compliant.
    expect(
      pointerOnlyLines(
        'Focus(\n  onKeyEvent: k,\n  child: GestureDetector(onTap: f),\n)',
      ),
      isEmpty,
    );
    // ...but not one that is further away.
    final far = 'Focus(onKeyEvent: k)\n${'\n' * 13}GestureDetector(onTap: f)';
    expect(pointerOnlyLines(far), [15]);
    // KNOWN LIMIT (a heuristic, not a proof): an UNRELATED Focus( or
    // onKeyEvent: within the 12 lines above is taken as the counterpart, so
    // this pointer-only target is wrongly counted as compliant. A fix is not
    // required; this example documents the behaviour.
    expect(
      pointerOnlyLines(
        'Focus(onKeyEvent: somethingElse)\nSizedBox(),\nGestureDetector(onTap: f)',
      ),
      isEmpty,
      reason: 'documented false negative of the 12-line heuristic',
    );
    // Comments and listener plumbing are not targets.
    expect(pointerOnlyLines('// GestureDetector(onTap: f)'), isEmpty);
    expect(pointerOnlyLines('/* Listener(\n GestureDetector( */'), isEmpty);
    expect(pointerOnlyLines('notifier.addListener(f);'), isEmpty);
    expect(pointerOnlyLines('FocusRing(child: x)'), isEmpty);
  });
}
