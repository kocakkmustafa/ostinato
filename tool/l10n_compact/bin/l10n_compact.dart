// OST-246: command line entry for the compact l10n catalog form.
//
// Shape follows Flutter's asset transformer contract (`--input=<file>` and
// `--output=<file>`), so it can be wired into the pubspec later; the wiring is
// measured separately (feasibility run) and is NOT part of this change.
//
//   dart run tool/l10n_compact/bin/l10n_compact.dart --input=<in> --output=<out>
import 'dart:io';

import '../compact_json.dart';

String? _option(List<String> args, String name) {
  final prefix = '--$name=';
  for (final arg in args) {
    if (arg.startsWith(prefix)) return arg.substring(prefix.length);
  }
  return null;
}

void main(List<String> args) {
  final input = _option(args, 'input');
  final output = _option(args, 'output');
  if (input == null || output == null) {
    stderr.writeln('usage: l10n_compact --input=<file> --output=<file>');
    exit(64);
  }
  final compact = compactCatalogJson(File(input).readAsStringSync());
  File(output).writeAsStringSync(compact);
}
