// O2-068: where the measured runs and the verdict of the release live.
import 'dart:convert';
import 'dart:io';

import 'verdict.dart';

const String kVerdictDir = 'docs/device-day/verdict';
const String kRunsDir = '$kVerdictDir/runs';
const String kVerdictJson = '$kVerdictDir/ost009-verdict.json';
const String kVerdictPage = '$kVerdictDir/OST-009-VERDICT.md';

/// The checked-in runs (numbers only, no sound), in the order of their names.
List<Json> readRuns() {
  final files = [
    for (final f in Directory(kRunsDir).listSync())
      if (f is File && f.path.endsWith('.json')) f,
  ]..sort((a, b) => a.path.compareTo(b.path));
  return [for (final f in files) jsonDecode(f.readAsStringSync()) as Json];
}

String encodeVerdict(Json verdict) =>
    '${const JsonEncoder.withIndent('  ').convert(verdict)}\n';
