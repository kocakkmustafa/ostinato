import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:motion_content/motion_content.dart';

/// Reviewed source membership. New courses require an explicit source change;
/// the generated manifest never selects its own inputs or supplied hashes.
const Map<String, String> courseIntegrityAssets = <String, String>{
  'guitar-course-json': 'assets/content/guitar_journey.v1.json',
  'piano-course-json': 'assets/content/piano_beginner.v1.json',
  'ukulele-course-json': 'assets/content/ukulele_beginner.v1.json',
  'bass-course-json': 'assets/content/bass_beginner.v1.json',
  'vocal-course-json': 'assets/content/vocal_beginner.v1.json',
};
const String _manifestPath = 'assets/motion_content/manifest.json';

/// Packaged `content/v1/` directories (OST-087, "packaged = manifested").
/// Mirrors the `content/v1/...` entries of `pubspec.yaml`; `pno/` and `voc/`
/// are not packaged and therefore not members. Flutter bundles only the direct
/// files of a directory entry, so only direct files are listed here. Adding a
/// directory needs BOTH this list and `pubspec.yaml`
/// ([pubspecContentProblems] fails closed when they disagree).
const List<String> packagedContentDirectories = <String>[
  'content/v1/gtr',
  'content/v1/ear',
];

/// Direct files of every packaged content directory, sorted by logical path.
/// A missing directory throws (fail-closed); symlinks are listed so the
/// builder's secure reader refuses them like any other unsafe source.
Future<List<String>> packagedContentFiles(Directory root) async {
  final paths = <String>[];
  for (final dir in packagedContentDirectories) {
    final directory = Directory('${root.path}/$dir');
    if (!await directory.exists()) {
      throw StateError('Packaged content directory missing: $dir');
    }
    await for (final entity in directory.list(followLinks: false)) {
      if (entity is Directory) continue; // not bundled by a directory entry
      final name = entity.uri.pathSegments.lastWhere((s) => s.isNotEmpty);
      if (name == '.DS_Store') continue; // never bundled by Flutter
      paths.add('$dir/$name');
    }
  }
  paths.sort();
  return paths;
}

/// Two-way agreement between `pubspec.yaml` `content/v1/...` asset entries and
/// [packagedContentDirectories]; also every pubspec entry must exist on disk.
/// Returns human-readable problems (empty = agrees). A missing pubspec or no
/// content entry at all is a problem, never a pass.
Future<List<String>> pubspecContentProblems(Directory root) async {
  final pubspec = File('${root.path}/pubspec.yaml');
  if (!await pubspec.exists()) return <String>['pubspec.yaml is missing'];
  final entry = RegExp(r'^\s*-\s+(content/v1/\S+)\s*(#.*)?$');
  final entries = <String>{};
  final unrecognized = <String>[];
  for (final line in await pubspec.readAsLines()) {
    if (line.trimLeft().startsWith('#')) continue; // comment line
    final match = entry.firstMatch(line);
    if (match != null) {
      entries.add(match.group(1)!);
    } else if (line.contains('content/v1')) {
      // Quoted, `path:` map, flow-list or `./` forms would bundle content this
      // check cannot see: refuse them instead of passing silently.
      unrecognized.add(line.trim());
    }
  }
  final expected = <String>{for (final d in packagedContentDirectories) '$d/'};
  final problems = <String>[
    for (final line in unrecognized)
      'pubspec.yaml line "$line" mentions content/v1 in a form this check '
          'cannot read (use a plain `- content/v1/<dir>/` asset entry)',
    for (final e in entries.difference(expected))
      'pubspec.yaml lists $e which is not a reviewed packaged directory '
          '(add it to packagedContentDirectories or remove it)',
    for (final d in expected.difference(entries))
      'packaged directory $d is not listed in pubspec.yaml assets',
    for (final e in entries)
      if (!await Directory('${root.path}/$e').exists())
        'pubspec.yaml lists $e but the directory does not exist',
  ];
  problems.sort();
  return problems;
}

/// Generates the canonical integrity envelope for all reviewed authored courses.
/// Lesson semantics stay in the course JSON, rather than being copied here.
Future<void> main(List<String> arguments) =>
    runCourseIntegrityManifestCli(arguments);

/// Runs the CLI with capturable diagnostics for strict machine-reporter tests.
/// Normal invocations retain stderr diagnostics and process exit codes.
Future<void> runCourseIntegrityManifestCli(
  List<String> arguments, {
  void Function(String)? writeError,
}) async {
  final void Function(String) emitError = writeError ?? stderr.writeln;
  if (arguments.length != 1 ||
      !<String>{'--write', '--check'}.contains(arguments.single)) {
    emitError('Use --write or --check from the Ostinato app root.');
    exitCode = 64;
    return;
  }

  final File manifest = File(_manifestPath);
  if (arguments.single == '--write') {
    final expected = await buildCourseIntegrityManifest(Directory.current);
    await manifest.parent.create(recursive: true);
    await manifest.writeAsBytes(expected, flush: true);
    stdout.writeln(
      'Wrote $_manifestPath for ${courseIntegrityAssets.length} authored courses '
      'and ${(await packagedContentFiles(Directory.current)).length} packaged content files',
    );
    return;
  }

  if (!await manifest.exists()) {
    emitError('Missing generated manifest: $_manifestPath');
    exitCode = 1;
    return;
  }
  final problems = await pubspecContentProblems(Directory.current);
  if (problems.isNotEmpty) {
    for (final problem in problems) {
      emitError('Packaging mismatch: $problem');
    }
    exitCode = 1;
    return;
  }
  if (!await courseIntegrityManifestIsCurrent(Directory.current)) {
    emitError('Stale generated manifest: $_manifestPath');
    exitCode = 1;
    return;
  }
  stdout.writeln(
    'Verified $_manifestPath against ${courseIntegrityAssets.length} authored courses '
    'and ${(await packagedContentFiles(Directory.current)).length} packaged content files',
  );
}

/// Core computes real byte lengths/hashes through its bounded secure reader,
/// validates the schema/contract, and serializes canonical bytes unchanged.
Future<Uint8List> buildCourseIntegrityManifest(Directory root) async {
  final Map<String, Object?> source = <String, Object?>{
    'schemaVersion': 1,
    'contentVersion': '1.0.0',
    'appId': 'com.yulalab.ostinato',
    'minimumCoreContract': currentMotionContentContract.toString(),
    'locales': <String>['tr', 'en'],
    'courses': <Object?>[],
    'lessons': <Object?>[],
    'models': <Object?>[],
    'assets': <Object?>[
      for (final entry in courseIntegrityAssets.entries)
        <String, String>{'id': entry.key, 'path': entry.value},
      for (final path in await packagedContentFiles(root))
        <String, String>{
          'id': 'pkg.${path.replaceAll('/', '.')}',
          'path': path,
        },
    ],
  };
  return ManifestBuilder().build(
    sourceBytes: Uint8List.fromList(utf8.encode(jsonEncode(source))),
    root: root,
  );
}

/// Identical to the CLI check; a missing source still throws fail-closed.
Future<bool> courseIntegrityManifestIsCurrent(Directory root) async {
  final expected = await buildCourseIntegrityManifest(root);
  final manifest = File('${root.path}/$_manifestPath');
  return await manifest.exists() &&
      _sameBytes(await manifest.readAsBytes(), expected);
}

bool _sameBytes(Uint8List actual, Uint8List expected) {
  if (actual.length != expected.length) return false;
  for (var i = 0; i < actual.length; i++) {
    if (actual[i] != expected[i]) return false;
  }
  return true;
}
