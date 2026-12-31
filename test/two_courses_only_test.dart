// OST-016 (karar B1 / H-8 (6)): the open courses are guitar, ear training and,
// since its switch was turned on (O2-158), voice. Piano (160 lesson files) is
// out: out of the packaged data and out of every user sentence (its files stay
// in the repository; the code paths are not deleted).
//
// Voice and piano are lesson courses, not disciplines of `library.json`: their
// way in is the "Another practice" layer, not a card of the library.
//
// One open-course list, three places that must agree with it:
//   1. `pubspec.yaml` assets      (which course folders / written courses ship)
//   2. `assets/content/library.json` (which disciplines are "live")
//   3. `ostinatoOpenInstruments` + `ostinatoEarTrainingOpen` (the app policy)
//
// Not in this file on purpose (they depend on other tickets): the library
// screen "coming-soon" cards (after OST-057) and the store listing keywords
// (Store work).
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/content.dart';
import 'package:ostinato/app/ostinato_release_policy.dart';
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';

/// THE open-course list. Everything below is compared with it.
const Set<String> _openCourses = {'gtr', 'ear', 'voc'};
const Set<String> _openDisciplines = {'guitar'};
const Set<String> _openInstruments = {'guitar', 'voice'};

/// Not in `library.json`, open or not.
const Set<String> _closedDisciplines = {'voice', 'piano'};

List<String> _pubspecAssetLines() {
  final lines = File('pubspec.yaml').readAsLinesSync();
  final start = lines.indexWhere((l) => l.trim() == 'assets:');
  expect(start, greaterThan(-1), reason: 'pubspec has no assets: block');
  final out = <String>[];
  int? itemIndent;
  for (final line in lines.skip(start + 1)) {
    final t = line.trim();
    if (t.isEmpty || t.startsWith('#')) continue;
    final indent = line.length - line.trimLeft().length;
    itemIndent ??= indent;
    // Deeper lines belong to a map entry (e.g. `transformers:`); skip them.
    if (indent > itemIndent) continue;
    if (indent < itemIndent || !t.startsWith('- ')) break;
    var entry = t.substring(2).trim();
    // Map form `- path: <asset>` (asset transformers) counts as that path.
    if (entry.startsWith('path: ')) entry = entry.substring(6).trim();
    out.add(entry);
  }
  return out;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('data: pubspec ↔ library.json ↔ policy agree', () {
    test('pubspec packages exactly the open course folders', () {
      final assets = _pubspecAssetLines();
      final folders = <String>{
        for (final a in assets)
          if (RegExp(r'^content/v1/([a-z]+)/$').firstMatch(a) case final m?)
            m.group(1)!,
      };
      // Positive twin: the open courses really are found (an empty scan or a
      // renamed folder must fail here, not pass vacuously).
      expect(folders, containsAll(_openCourses));
      expect(folders, _openCourses);
    });

    test('no written beginner course JSON is packaged any more', () {
      final assets = _pubspecAssetLines();
      expect(
        assets.where((a) => RegExp(r'_beginner\.v1\.json$').hasMatch(a)),
        isEmpty,
      );
      // The guitar journey file stays (it is the guitar course's own).
      expect(assets, contains('assets/content/guitar_journey.v1.json'));
      expect(assets, contains('assets/content/library.json'));
    });

    test('library.json lists only the open disciplines, all live', () {
      final raw =
          jsonDecode(File('assets/content/library.json').readAsStringSync())
              as Map<String, dynamic>;
      final ds = (raw['disciplines'] as List).cast<Map<String, dynamic>>();
      final ids = {for (final d in ds) d['id'] as String};
      expect(ids, containsAll(_openDisciplines));
      expect(ids, _openDisciplines);
      expect(ids.intersection(_closedDisciplines), isEmpty);
      expect({
        for (final d in ds)
          if (d['status'] == 'live') d['id'] as String,
      }, _openDisciplines);
    });

    test('app policy opens the same list', () {
      expect(ostinatoOpenInstruments, _openInstruments);
      expect(ostinatoOpenedCourses, ['voc']);
      expect(ostinatoEarTrainingOpen, isTrue);
    });

    test('the loaded repository has no voice or piano discipline', () async {
      final repo = await ContentRepository.load();
      final ids = repo.disciplines.map((d) => d.id).toSet();
      expect(ids, containsAll(_openDisciplines));
      expect(ids.intersection(_closedDisciplines), isEmpty);
      expect(
        repo.disciplines.where((d) => d.status == 'live').map((d) => d.id),
        _openDisciplines,
      );
    });

    // Positive twin: removing voice/piano must not have removed guitar/ear.
    test('guitar, ear and voice lessons load', () async {
      final gtr = await V1CourseCatalog.load(course: 'gtr');
      final ear = await V1CourseCatalog.load(course: 'ear');
      expect(gtr.lessons.length, greaterThan(0));
      expect(ear.lessons.length, greaterThan(0));
      final voc = await V1CourseCatalog.load(course: 'voc');
      expect(voc.lessons.length, greaterThan(0));
    });
  });
}
