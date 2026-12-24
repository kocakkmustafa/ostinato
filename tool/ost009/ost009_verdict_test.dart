// O2-068: writes the verdict of the release. Run by hand, not part of CI:
//
//   flutter test tool/ost009/ost009_verdict_test.dart
//
// After a change of the listening engine, or with a new run: put the new
// `sonuc.json` under docs/device-day/verdict/runs/, run this, and carry the
// counts of the main cells into tool/ost009/listening_evidence.dart. A run
// of the old engine stays on the page, marked, and speaks for nothing.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'engine_identity.dart';
import 'verdict.dart';
import 'verdict_files.dart';
import 'verdict_report.dart';

void main() {
  test('write the verdict of the release', () {
    final verdict = buildVerdict(readRuns(), engine: engineIdentity());
    File(kVerdictJson).writeAsStringSync(encodeVerdict(verdict));
    File(kVerdictPage).writeAsStringSync(renderVerdict(verdict));
    stdout.writeln('$kVerdictPage: ${(verdict['card']! as Map)['decision']}');
  });
}
