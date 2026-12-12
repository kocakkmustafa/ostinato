// OST-016 (karar B1 / H-8 (6)): 2.0 ships TWO courses: guitar and ear
// training. Voice (240 lessons) and piano (160 lessons) are out of 2.0:
// out of the packaged data and out of every user sentence (the content files
// stay in the repository for 2.x; the code paths are not deleted).
//
// One open-course list, three places that must agree with it:
//   1. `pubspec.yaml` assets      (which course folders / written courses ship)
//   2. `assets/content/library.json` (which disciplines are "live")
//   3. `ostinatoOpenInstruments` + `ostinatoEarTrainingOpen` (the app policy)
// plus the one user sentence that is derived from (2): "About this build"
// ("{n} instrument previews in the posture catalogue: ..."), checked in all
// 14 languages, singular included.
//
// Not in this file on purpose (they depend on other tickets): the library
// screen "coming-soon" cards (after OST-057) and the store listing keywords
// (Store work).
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_message_ids.dart';
import 'package:ostinato/app/app_translation_catalog.dart';
import 'package:ostinato/app/content.dart';
import 'package:ostinato/app/ostinato_release_policy.dart';
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';

/// THE open-course list. Everything below is compared with it.
const Set<String> _openCourses = {'gtr', 'ear'};
const Set<String> _openDisciplines = {'guitar'};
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

Map<String, dynamic> _messages(String tag) =>
    (jsonDecode(File('assets/l10n/$tag.json').readAsStringSync())
            as Map<String, dynamic>)['messages']
        as Map<String, dynamic>;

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
      expect(ostinatoOpenInstruments, _openDisciplines);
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
    test('guitar and ear lessons still load', () async {
      final gtr = await V1CourseCatalog.load(course: 'gtr');
      final ear = await V1CourseCatalog.load(course: 'ear');
      expect(gtr.lessons.length, greaterThan(0));
      expect(ear.lessons.length, greaterThan(0));
    });
  });

  group('text: "About this build" instrument sentence, 14 languages', () {
    const english =
        '{v0} instrument previews in the posture catalogue: {v1}. '
        'Live camera practice is closed in this release.';
    const turkish =
        'Duruş kataloğunda {v0} çalgı ön izlemesi: {v1}. '
        'Bu sürümde canlı kamera pratiği kapalıdır.';

    for (final tag in supportedLanguageTags) {
      group(tag, () {
        late AppTranslations tr;
        late String guitarName;
        late List<String> closedNames;
        setUpAll(() {
          final messages = _messages(tag);
          final parsed = AppTranslations.fromJson(
            localeForLanguageTag(tag),
            jsonDecode(File('assets/l10n/$tag.json').readAsStringSync()),
          );
          tr = parsed;
          String name(String en, String trName) {
            if (tag == 'en') return en;
            if (tag == 'tr') return trName;
            return messages[appMessageIds[(en, trName)]] as String;
          }

          guitarName = name('Guitar', 'Gitar');
          closedNames = [name('Voice', 'Ses'), name('Piano', 'Piyano')];
        });

        test(
          'derived sentence for the real live set names guitar only',
          () async {
            final repo = await ContentRepository.load();
            final live = repo.disciplines
                .where((d) => d.status == 'live')
                .toList();
            expect(live, isNotEmpty);
            final text = tr.text(
              english,
              turkish,
              values: {'v0': live.length, 'v1': guitarName},
              pluralCount: live.length,
            );
            expect(live.length, 1);
            expect(text, contains(guitarName));
            for (final closed in closedNames) {
              expect(
                text.contains(closed),
                isFalse,
                reason: '$tag About card still names "$closed": $text',
              );
            }
          },
        );

        test('singular: the count 1 sentence uses the singular form', () {
          final one = tr.text(
            english,
            turkish,
            values: {'v0': 1, 'v1': guitarName},
            pluralCount: 1,
          );
          final many = tr.text(
            english,
            turkish,
            values: {'v0': 3, 'v1': guitarName},
            pluralCount: 3,
          );
          // The singular sentence still carries its placeholders' values.
          expect(one, contains(guitarName));
          // Languages whose catalog has a distinct `one` form must use it for
          // 1 (and not the plural one). ja/ko/id/zh have a single form.
          final id = appMessageIds[(english, turkish)];
          final entry = _messages(tag)[id];
          if (entry is Map<String, dynamic> && entry.containsKey('one')) {
            final noPlural = RegExp(r'\{v0\}').hasMatch(entry['one'] as String);
            expect(noPlural || one != many, isTrue);
            expect(one, isNot(equals(many)));
          }
        });
      });
    }

    test('the sentence is a real catalog entry (no silent fallback)', () {
      expect(appMessageIds[(english, turkish)], isNotNull);
    });
  });
}
