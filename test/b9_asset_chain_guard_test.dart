// OST-134 (B9 asset and source chain): the written beginner-course JSON files
// (piano, ukulele, bass, vocal) and the v2h/v2k/v2l education-source chain
// (source pins, source slice/projection, their builders, checkers, proof
// files and CI steps) are removed, not parked. This guard fails while any of
// them is back, by path or by name.
//
// `assets/content/guitar_journey.v1.json` is NOT in this list on purpose: it
// stays in this change (`two_courses_only_test` pins it; its removal is a
// separate decision, OST-241).
//
// Source-level on purpose: a removed file leaves no runtime trace. The scan
// is also run on temp trees below so the guard is shown to bite (positive
// twin) and to read the real tree (no vacuous pass).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Paths (relative to the root) that must not exist any more.
const List<String> _removedPaths = <String>[
  'assets/content/piano_beginner.v1.json',
  'assets/content/ukulele_beginner.v1.json',
  'assets/content/bass_beginner.v1.json',
  'assets/content/vocal_beginner.v1.json',
  'assets/motion_content/ostinato_source_pins_v2h.json',
  'assets/motion_content/ostinato_source_pins_v2k.json',
  'assets/motion_content/ostinato.source-projection.v1.json',
  'assets/motion_content/ostinato.source-slice.v1.json',
  'tool/source_proof',
  'tool/check_v2l_source_projection.py',
  'tool/test_check_v2l_source_projection.py',
  'tool/build_education_source_projection.py',
  'tool/test_education_source_projection.py',
  'tool/build_v2k_qa_source_pins.py',
];

/// Names that must not appear in any scanned text file (this file excluded).
const List<String> _removedNames = <String>[
  'piano_beginner.v1.json',
  'ukulele_beginner.v1.json',
  'bass_beginner.v1.json',
  'vocal_beginner.v1.json',
  'ostinato_source_pins_v2',
  'ostinato.source-projection',
  'ostinato.source-slice',
  'check_v2l_source_projection',
  'build_education_source_projection',
  'build_v2k_qa_source_pins',
  'test_education_source_projection',
  'tool/source_proof',
];

/// Directories and files scanned (relative to the root). Historical documents
/// under docs/ are deliberately outside (OST-134 decision: archive stays).
const List<String> _scanDirs = <String>[
  'lib',
  'test',
  'integration_test',
  'tool',
  'tools',
  '.github',
  'assets/content',
  'assets/motion_content',
  'assets/config',
];
const List<String> _scanFiles = <String>[
  'pubspec.yaml',
  'README.md',
  'AGENTS.md',
];
const Set<String> _textExtensions = <String>{
  '.dart',
  '.py',
  '.sh',
  '.yml',
  '.yaml',
  '.md',
  '.json',
  '.tsv',
  '.txt',
  '.toml',
};
const Set<String> _skippedDirs = <String>{
  '.dart_tool',
  'build',
  'Pods',
  'node_modules',
  '.git',
};

const String _selfName = 'b9_asset_chain_guard_test.dart';

/// pubspec asset entries that must never be broad media folders. The removed
/// v2l checker refused exactly these two (PUBSPEC_BROAD_MEDIA_ASSET); the
/// single file `assets/motion_content/manifest.json` stays allowed.
const List<String> _forbiddenBroadAssets = <String>[
  'assets/motion_content/',
  'assets/content/media/',
];

/// The entries of the pubspec `flutter: assets:` list (same line shape the
/// removed v2l checker read: four spaces, a dash, one token, optional comment).
List<String> _pubspecAssetEntries(Directory root) {
  final file = File('${root.path}/pubspec.yaml');
  if (!file.existsSync()) return <String>[];
  final lines = file.readAsLinesSync();
  final start = lines.indexOf('  assets:');
  if (start < 0) return <String>[];
  final entries = <String>[];
  final entry = RegExp(r'^\s{4}-\s+(\S+)(?:\s+#.*)?$');
  for (final line in lines.skip(start + 1)) {
    if (line.isNotEmpty && !line.startsWith(RegExp(r'\s'))) break;
    if (line.startsWith('  ') &&
        !line.startsWith('    ') &&
        !line.trimLeft().startsWith('#')) {
      break;
    }
    final match = entry.firstMatch(line);
    if (match != null) entries.add(match.group(1)!);
  }
  return entries;
}

/// The guitar course JSON must be listed in the pubspec assets exactly once.
const String _guitarAsset = 'assets/content/guitar_journey.v1.json';

/// The two shape checks of the removed v2l checker: one `flutter:` line and one
/// `  assets:` line (PUBSPEC_ASSET_SECTION), and the guitar course listed in
/// that assets list exactly once (PUBSPEC_EXACT_ASSET). A missing pubspec fails
/// both.
List<String> _pubspecShapeProblems(Directory root) {
  final file = File('${root.path}/pubspec.yaml');
  final lines = file.existsSync() ? file.readAsLinesSync() : <String>[];
  final problems = <String>[];
  if (lines.where((l) => l == 'flutter:').length != 1 ||
      lines.where((l) => l == '  assets:').length != 1) {
    problems.add('pubspec.yaml: PUBSPEC_ASSET_SECTION');
  }
  final guitarCount = _pubspecAssetEntries(
    root,
  ).where((e) => e == _guitarAsset).length;
  if (guitarCount != 1) {
    problems.add('pubspec.yaml: PUBSPEC_EXACT_ASSET:$_guitarAsset');
  }
  return problems;
}

String _noTrailingSlash(String path) =>
    path.endsWith('/') ? path.substring(0, path.length - 1) : path;

/// Broad media folders listed as pubspec asset entries. A trailing slash or
/// none is the same folder (stricter than the removed checker, which matched
/// the slash form only).
List<String> _broadAssetProblems(Directory root) {
  final entries = _pubspecAssetEntries(root).map(_noTrailingSlash).toSet();
  return <String>[
    for (final broad in _forbiddenBroadAssets)
      if (entries.contains(_noTrailingSlash(broad)))
        'pubspec.yaml: broad media asset $broad',
  ];
}

String _relative(Directory root, String path) {
  final base = root.absolute.path;
  final abs = File(path).absolute.path;
  return abs.startsWith('$base/') ? abs.substring(base.length + 1) : abs;
}

Iterable<File> _textFiles(Directory root) sync* {
  for (final d in _scanDirs) {
    final dir = Directory('${root.path}/$d');
    if (!dir.existsSync()) continue;
    for (final e in dir.listSync(recursive: true, followLinks: false)) {
      if (e is! File) continue;
      final rel = _relative(root, e.path);
      if (rel.split('/').any(_skippedDirs.contains)) continue;
      if (rel.endsWith(_selfName)) continue;
      final dot = rel.lastIndexOf('.');
      if (dot < 0 || !_textExtensions.contains(rel.substring(dot))) continue;
      yield e;
    }
  }
  for (final f in _scanFiles) {
    final file = File('${root.path}/$f');
    if (file.existsSync()) yield file;
  }
}

({List<String> problems, Set<String> scanned}) _scan(Directory root) {
  final problems = <String>[];
  for (final p in _removedPaths) {
    if (FileSystemEntity.typeSync('${root.path}/$p') !=
        FileSystemEntityType.notFound) {
      problems.add('path exists: $p');
    }
  }
  problems.addAll(_broadAssetProblems(root));
  final scanned = <String>{};
  for (final f in _textFiles(root)) {
    final rel = _relative(root, f.path);
    scanned.add(rel);
    final src = f.readAsStringSync();
    for (final name in _removedNames) {
      if (src.contains(name)) problems.add('$rel: $name');
    }
  }
  return (problems: problems, scanned: scanned);
}

Directory _tempTree() {
  final root = Directory.systemTemp.createTempSync('b9-asset-chain-');
  addTearDown(() => root.deleteSync(recursive: true));
  return root;
}

void _write(Directory root, String rel, String text) {
  final file = File('${root.path}/$rel');
  file.parent.createSync(recursive: true);
  file.writeAsStringSync(text);
}

void main() {
  test('the removed course files and source chain are gone from the tree', () {
    final result = _scan(Directory.current);
    expect(result.problems, isEmpty, reason: result.problems.join('\n'));
  });

  test('the scan really reads the tree (no vacuous pass)', () {
    final scanned = _scan(Directory.current).scanned;
    expect(scanned.length, greaterThan(100));
    expect(
      scanned,
      containsAll(<String>[
        'pubspec.yaml',
        'README.md',
        '.github/workflows/checks.yml',
        'tools/run_gates.sh',
      ]),
    );
    expect(scanned, contains('tool/build_message_ids.py'));
    expect(scanned, contains('assets/motion_content/manifest.json'));
  });

  test('a leftover path or a name in pubspec, workflow, script is caught', () {
    final clean = _tempTree();
    _write(clean, 'pubspec.yaml', 'flutter:\n  assets:\n    - assets/l10n/\n');
    _write(clean, '.github/workflows/checks.yml', 'name: checks\n');
    expect(_scan(clean).problems, isEmpty);
    expect(
      _scan(clean).scanned,
      containsAll(<String>['pubspec.yaml', '.github/workflows/checks.yml']),
    );

    final leftoverFile = _tempTree();
    _write(leftoverFile, 'assets/content/piano_beginner.v1.json', '{}\n');
    expect(
      _scan(leftoverFile).problems,
      contains('path exists: assets/content/piano_beginner.v1.json'),
    );

    final leftoverDir = _tempTree();
    _write(leftoverDir, 'tool/source_proof/education/x.json', '{}\n');
    expect(
      _scan(leftoverDir).problems,
      contains('path exists: tool/source_proof'),
    );

    final named = _tempTree();
    _write(
      named,
      'pubspec.yaml',
      'flutter:\n  assets:\n    - assets/motion_content/ostinato.source-slice.v1.json\n',
    );
    _write(
      named,
      '.github/workflows/checks.yml',
      '      - run: python3 tool/check_v2l_source_projection.py --check\n',
    );
    _write(
      named,
      'tools/surface_context.py',
      "json_contexts.get('assets/content/ukulele_beginner.v1.json')\n",
    );
    expect(
      _scan(named).problems,
      containsAll(<String>[
        'pubspec.yaml: ostinato.source-slice',
        '.github/workflows/checks.yml: check_v2l_source_projection',
        'tools/surface_context.py: ukulele_beginner.v1.json',
      ]),
    );
  });

  test('a broad media folder in the pubspec asset list is caught', () {
    // Carried over from the removed v2l checker (PUBSPEC_BROAD_MEDIA_ASSET).
    for (final broad in _forbiddenBroadAssets) {
      final tree = _tempTree();
      _write(
        tree,
        'pubspec.yaml',
        'flutter:\n  assets:\n    - assets/l10n/\n    - $broad\n',
      );
      expect(
        _scan(tree).problems,
        contains('pubspec.yaml: broad media asset $broad'),
        reason: 'broad entry $broad must be refused',
      );
    }
    // The same folder without the trailing slash is the same folder.
    final bare = _tempTree();
    _write(
      bare,
      'pubspec.yaml',
      'flutter:\n  assets:\n    - assets/content/media\n',
    );
    expect(
      _scan(bare).problems,
      contains('pubspec.yaml: broad media asset assets/content/media/'),
    );
    // Positive control: the single manifest file and a trailing comment are
    // fine, and a commented-out broad entry is not an entry.
    final fine = _tempTree();
    _write(
      fine,
      'pubspec.yaml',
      'flutter:\n  assets:\n    - assets/l10n/\n'
          '    - assets/motion_content/manifest.json # one file\n'
          '    # - assets/content/media/\n',
    );
    expect(_scan(fine).problems, isEmpty);
  });

  test('pubspec shape: guitar course listed exactly once, one assets section', () {
    // Carried over from the removed v2l checker (PUBSPEC_EXACT_ASSET for the
    // guitar course, PUBSPEC_ASSET_SECTION). Synthetic sabotage in temp trees.
    const guitarProblem = 'pubspec.yaml: PUBSPEC_EXACT_ASSET:$_guitarAsset';
    const sectionProblem = 'pubspec.yaml: PUBSPEC_ASSET_SECTION';

    final good = _tempTree();
    _write(
      good,
      'pubspec.yaml',
      'flutter:\n  assets:\n    - assets/l10n/\n    - $_guitarAsset\n',
    );
    expect(_pubspecShapeProblems(good), isEmpty);

    final duplicated = _tempTree();
    _write(
      duplicated,
      'pubspec.yaml',
      'flutter:\n  assets:\n    - $_guitarAsset\n    - $_guitarAsset\n',
    );
    expect(_pubspecShapeProblems(duplicated), contains(guitarProblem));

    final missing = _tempTree();
    _write(
      missing,
      'pubspec.yaml',
      'flutter:\n  assets:\n    - assets/l10n/\n',
    );
    expect(_pubspecShapeProblems(missing), contains(guitarProblem));

    final twoAssets = _tempTree();
    _write(
      twoAssets,
      'pubspec.yaml',
      'flutter:\n  assets:\n    - $_guitarAsset\n  assets:\n    - assets/l10n/\n',
    );
    expect(_pubspecShapeProblems(twoAssets), contains(sectionProblem));

    final twoFlutter = _tempTree();
    _write(
      twoFlutter,
      'pubspec.yaml',
      'flutter:\n  assets:\n    - $_guitarAsset\nflutter:\n  uses-material-design: true\n',
    );
    expect(_pubspecShapeProblems(twoFlutter), contains(sectionProblem));

    final noAssets = _tempTree();
    _write(
      noAssets,
      'pubspec.yaml',
      'flutter:\n  uses-material-design: true\n',
    );
    expect(_pubspecShapeProblems(noAssets), contains(sectionProblem));

    final noFile = _tempTree();
    expect(_pubspecShapeProblems(noFile), contains(sectionProblem));
  });

  test('the real pubspec has the expected asset shape', () {
    expect(_pubspecShapeProblems(Directory.current), isEmpty);
  });

  test('the real pubspec lists no broad media folder', () {
    expect(_broadAssetProblems(Directory.current), isEmpty);
    final pubspec = File('pubspec.yaml').readAsStringSync();
    expect(pubspec, contains('assets/motion_content/manifest.json'));
  });

  test('the guitar journey file is not part of this removal', () {
    // OST-241 decides its fate; this guard must not smuggle it in.
    expect(File('assets/content/guitar_journey.v1.json').existsSync(), isTrue);
    expect(
      _removedPaths,
      isNot(contains('assets/content/guitar_journey.v1.json')),
    );
  });
}
