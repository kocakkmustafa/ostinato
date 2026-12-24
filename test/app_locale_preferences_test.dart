import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_locale_preferences.dart';
import 'package:ostinato/app/app_translation_catalog.dart';
import 'package:ostinato/app/app_message_ids.dart';
import 'support/l10n_union.dart';

void main() {
  test(
    'file preference round-trips an explicit tag and system selection',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'ostinato-locale-',
      );
      addTearDown(() => directory.delete(recursive: true));
      final preferences = FileAppLocalePreferences(directory: directory);
      expect(await preferences.read(), isNull);
      await preferences.write('pt-BR');
      expect(await preferences.read(), 'pt-BR');
      await preferences.write(null);
      expect(await preferences.read(), isNull);
      final value = jsonDecode(
        await File('${directory.path}/ostinato.locale.v1.json').readAsString(),
      );
      expect(value, {'schemaVersion': 1, 'languageTag': null});
      expect(
        await File('${directory.path}/ostinato.locale.v1.json.tmp').exists(),
        isFalse,
      );
    },
  );

  for (final raw in ['{broken', '{"schemaVersion":1,"languageTag":"xx"}']) {
    test('unreadable preference remains byte-identical: $raw', () async {
      final directory = await Directory.systemTemp.createTemp(
        'ostinato-locale-',
      );
      addTearDown(() => directory.delete(recursive: true));
      final file = File('${directory.path}/ostinato.locale.v1.json');
      await file.writeAsString(raw);
      final controller = AppLocaleController(
        preferences: FileAppLocalePreferences(directory: directory),
      );
      addTearDown(controller.dispose);
      await controller.load();
      expect(controller.readFailed, isTrue);
      expect(controller.loading, isFalse);
      expect(controller.languageTag, isNull);
      expect(await file.readAsString(), raw);
      expect(await File('${file.path}.tmp').exists(), isFalse);
    });
  }

  testWidgets('a pending preference read falls back within its read budget', (
    tester,
  ) async {
    final preferences = _Preferences();
    final controller = AppLocaleController(preferences: preferences);
    addTearDown(controller.dispose);
    final loading = controller.load();
    await tester.pump(const Duration(seconds: 3));
    await loading;
    expect(controller.loading, isFalse);
    expect(controller.readFailed, isTrue);
    expect(controller.languageTag, isNull);
    expect(preferences.writes, isEmpty);
    preferences.reading.complete('fr');
    await tester.pump();
    expect(controller.languageTag, isNull);
    expect(controller.readFailed, isTrue);
    expect(preferences.writes, isEmpty);
  });

  test(
    'a late saved preference cannot replace an explicit selection',
    () async {
      final preferences = _Preferences();
      final controller = AppLocaleController(preferences: preferences);
      addTearDown(controller.dispose);
      final loading = controller.load();
      final selecting = controller.select('de');
      preferences.reading.complete('tr');
      await loading;
      await Future<void>.delayed(Duration.zero);
      expect(controller.languageTag, 'de');
      expect(controller.loading, isFalse);
      expect(preferences.writes.single.tag, 'de');
      preferences.writes.single.completion.complete();
      await selecting;
    },
  );

  test(
    'writes serialize and an old failure cannot publish into the new choice',
    () async {
      final preferences = _Preferences()..reading.complete(null);
      final controller = AppLocaleController(preferences: preferences);
      addTearDown(controller.dispose);
      await controller.load();
      final first = controller.select('fr');
      final second = controller.select('ar');
      await Future<void>.delayed(Duration.zero);
      expect(preferences.writes.map((w) => w.tag), ['fr']);
      preferences.writes.first.completion.completeError(
        const FileSystemException('fixture'),
      );
      await first;
      await Future<void>.delayed(Duration.zero);
      expect(preferences.writes.map((w) => w.tag), ['fr', 'ar']);
      expect(controller.languageTag, 'ar');
      expect(controller.writeFailed, isFalse);
      preferences.writes.last.completion.complete();
      await second;
      expect(controller.writeFailed, isFalse);
    },
  );

  test(
    'a failed current write remains visible and the next explicit write recovers',
    () async {
      final preferences = _Preferences()..reading.complete(null);
      final controller = AppLocaleController(preferences: preferences);
      addTearDown(controller.dispose);
      await controller.load();
      final first = controller.select('ja');
      await Future<void>.delayed(Duration.zero);
      preferences.writes.first.completion.completeError(
        const FileSystemException('fixture'),
      );
      await first;
      expect(controller.languageTag, 'ja');
      expect(controller.writeFailed, isTrue);
      final retry = controller.select('ja');
      await Future<void>.delayed(Duration.zero);
      preferences.writes.last.completion.complete();
      await retry;
      expect(controller.writeFailed, isFalse);
      expect(() => controller.select('xx'), throwsArgumentError);
      expect(preferences.writes.length, 2);
    },
  );

  test('device preference order selects the approved regional catalogs', () {
    expect(
      resolveAppLocales([const Locale('ru'), const Locale('pt', 'PT')], []),
      const Locale('pt', 'BR'),
    );
    expect(
      resolveAppLocales([const Locale('es', 'ES')], []),
      const Locale('es', '419'),
    );
    expect(resolveAppLocales([const Locale('ru')], []), const Locale('en'));
    expect(resolveAppLocales(null, []), const Locale('en'));
    expect(supportedLanguageTags.toSet().length, 14);
    const chinese = Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hans');
    expect(localeForLanguageTag('zh-Hans'), chinese);
    expect(resolveAppLocales([const Locale('zh', 'CN')], []), chinese);
    expect(canonicalLanguageTag(chinese), 'zh-Hans');
    expect(intlLocaleName(chinese), 'zh');
    for (final unsupported in [
      const Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant'),
      const Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Latn'),
      const Locale('zh', 'TW'),
      const Locale('zh', 'HK'),
      const Locale('zh', 'MO'),
    ]) {
      expect(canonicalLanguageTag(unsupported), 'en');
      expect(
        resolveAppLocales([unsupported, const Locale('fr')], []),
        const Locale('fr'),
      );
      expect(resolveAppLocales([unsupported], []), const Locale('en'));
      expect(const AppTranslationsDelegate().isSupported(unsupported), isFalse);
    }
    for (final tag in supportedLanguageTags) {
      expect(localeForLanguageTag(tag).toLanguageTag(), tag);
    }
  });

  test(
    'an explicit choice before load never reads an older saved choice',
    () async {
      final preferences = _Preferences()..reading.complete('tr');
      final controller = AppLocaleController(preferences: preferences);
      addTearDown(controller.dispose);
      final selection = controller.select('ar');
      await controller.load();
      expect(preferences.readCount, 0);
      expect(controller.languageTag, 'ar');
      await Future<void>.delayed(Duration.zero);
      preferences.writes.single.completion.complete();
      await selection;
    },
  );

  test(
    'a synchronous listener cannot reverse persistence order or the caller future',
    () async {
      final preferences = _Preferences()..reading.complete(null);
      final controller = AppLocaleController(preferences: preferences);
      addTearDown(controller.dispose);
      await controller.load();
      Future<void>? nested;
      controller.addListener(() {
        if (controller.languageTag == 'fr') nested = controller.select('ar');
      });
      final outer = controller.select('fr');
      expect(identical(outer, nested), isFalse);
      await Future<void>.delayed(Duration.zero);
      expect(preferences.writes.map((w) => w.tag), ['fr']);
      preferences.writes.first.completion.complete();
      await outer;
      await Future<void>.delayed(Duration.zero);
      expect(preferences.writes.map((w) => w.tag), ['fr', 'ar']);
      expect(controller.languageTag, 'ar');
      preferences.writes.last.completion.complete();
      await nested;
    },
  );

  test(
    'prepared delegate loads are synchronous and isolated by bundle',
    () async {
      final firstBundle = _DelayedLocaleBundle();
      final secondBundle = _DelayedLocaleBundle();
      final first = AppTranslationsDelegate(bundle: firstBundle);
      final loading = first.load(const Locale('fr'));
      expect(
        identical(
          loading,
          AppTranslationsDelegate(bundle: firstBundle).load(const Locale('fr')),
        ),
        isTrue,
      );
      expect(firstBundle.calls['fr'], 1);
      firstBundle.complete('fr');
      final prepared = await loading;
      var synchronous = false;
      first.load(const Locale('fr')).then((value) {
        synchronous = true;
        expect(value, same(prepared));
      });
      expect(synchronous, isTrue);
      expect(firstBundle.calls['fr'], 1);
      final independent = AppTranslationsDelegate(
        bundle: secondBundle,
      ).load(const Locale('fr'));
      expect(secondBundle.calls['fr'], 1);
      secondBundle.complete('fr');
      expect(await independent, isNot(same(prepared)));
    },
  );

  test(
    'failed preparation caches source fallback without an unhandled error',
    () async {
      final bundle = _DelayedLocaleBundle();
      final delegate = AppTranslationsDelegate(bundle: bundle);
      final loading = delegate.load(const Locale('ar'));
      bundle.fail('ar');
      final fallback = await loading;
      expect(fallback.locale, const Locale('ar'));
      expect(fallback.text('Language', 'Dil'), 'Language');
      var synchronous = false;
      delegate.load(const Locale('ar')).then((_) => synchronous = true);
      expect(synchronous, isTrue);
      expect(bundle.calls['ar'], 1);
    },
  );

  test('known plural IDs reject a string instead of their plural map', () {
    final id = appMessagePluralSources.keys.first;
    expect(
      () => AppTranslations.fromJson(const Locale('en'), {
        'schemaVersion': 1,
        'locale': 'en',
        // Even a string with the correct placeholder contract is not a plural map.
        'messages': {id: appMessagePluralSources[id]!['enOne']!},
      }),
      throwsFormatException,
    );
  });

  test('all six plural IDs select categories and preserve source fallback', () {
    expect(appMessagePluralSources.length, 6);
    final countNames = <String, String>{
      'd1dd39c6c2708a07': 'v2',
      'bf71276795357a3e': 'v0',
      '1e1a87f93ef87382': 'v0',
      'efc600bca7e1b87c': 'v0',
      'a0d2a51dd25b63d6': 'v2',
      '19d0a7a4844ffd1e': 'v2',
    };
    for (final id in appMessagePluralSources.keys) {
      final pair = appMessageIds.entries
          .singleWhere((entry) => entry.value == id)
          .key;
      final contract = appMessagePlaceholders[id]!;
      final variants = <String, String>{
        for (final category in ['zero', 'one', 'two', 'few', 'many', 'other'])
          category:
              '$category ${contract.entries.expand((entry) => List.filled(entry.value, '{${entry.key}}')).join(' ')}',
      };
      final arabic = AppTranslations.fromJson(const Locale('ar'), {
        'schemaVersion': 1,
        'locale': 'ar',
        'messages': {id: variants},
      });
      for (final item in [
        (0, 'zero'),
        (1, 'one'),
        (2, 'two'),
        (3, 'few'),
        (11, 'many'),
        (100, 'other'),
      ]) {
        final values = <String, Object?>{
          for (final name in contract.keys)
            name: name == countNames[id] ? item.$1 : 9,
        };
        final rendered = arabic.text(
          pair.$1,
          pair.$2,
          values: values,
          pluralCount: item.$1,
        );
        expect(rendered, startsWith('${item.$2} '), reason: '$id: ${item.$1}');
        expect(rendered, isNot(contains('{v')));
        expect(
          '\u2068'.allMatches(rendered).length,
          contract.values.fold<int>(0, (a, b) => a + b),
        );
        expect(
          '\u2069'.allMatches(rendered).length,
          contract.values.fold<int>(0, (a, b) => a + b),
        );
      }
      final japanese = AppTranslations(const Locale('ja'), {
        id: {'other': variants['other']!},
      });
      expect(
        japanese.text(pair.$1, pair.$2, pluralCount: 1),
        startsWith('other '),
      );
      final polish = AppTranslations(const Locale('pl'), {
        id: {
          for (final category in ['one', 'few', 'many', 'other'])
            category: variants[category]!,
        },
      });
      for (final item in [
        (1, 'one'),
        (2, 'few'),
        (5, 'many'),
        (12, 'many'),
        (22, 'few'),
        (101, 'many'),
      ]) {
        expect(
          polish.text(pair.$1, pair.$2, pluralCount: item.$1),
          startsWith('${item.$2} '),
        );
      }
      // Integer counts used by these UI messages. Italian has a many
      // category at a million; a translated other form remains its documented
      // grammatical fallback when the catalog intentionally shares that form.
      for (final entry in <String, List<(int, String)>>{
        'hi': [(0, 'one'), (1, 'one'), (2, 'other')],
        'it': [(1, 'one'), (1000000, 'many')],
        'ko': [(0, 'other'), (1, 'other'), (2, 'other')],
        'id': [(0, 'other'), (1, 'other'), (2, 'other')],
        'zh-Hans': [(0, 'other'), (1, 'other'), (2, 'other')],
      }.entries) {
        final locale = localeForLanguageTag(entry.key);
        final translated = AppTranslations(locale, {id: variants});
        for (final item in entry.value) {
          expect(
            translated.text(pair.$1, pair.$2, pluralCount: item.$1),
            startsWith('${item.$2} '),
            reason: '$id ${entry.key} ${item.$1}',
          );
        }
      }
      final italianFallback = AppTranslations(const Locale('it'), {
        id: {'one': variants['one']!, 'other': variants['other']!},
      });
      expect(
        italianFallback.text(pair.$1, pair.$2, pluralCount: 1000000),
        startsWith('other '),
      );
      for (final locale in [const Locale('en'), const Locale('tr')]) {
        final source = AppTranslations(locale, const {});
        final expected =
            appMessagePluralSources[id]![locale.languageCode == 'tr'
                ? 'trOne'
                : 'enOne'];
        expect(source.text(pair.$1, pair.$2, pluralCount: 1), expected);
      }
    }
  });

  test('all fourteen packaged catalogs retain every exact source contract', () {
    expect(ostinatoSupportedLocales, hasLength(14));
    // 12066 on main; OST-016 PR-2: +3 (welcomeBody twice: the first PR-2
    // wording stays as an orphan, then the final one; homeIntro once). The
    // old pairs stay as orphans because tool/build_message_ids.py only adds;
    // 12071 on main (OST-195 added 2); OST-137 (--prune --clusters A)
    // removed 348 ids no source spells out (11723); OST-131 adds 7 settings
    // reset/quarantine ids (11730); OST-137 (--prune --clusters D) removes 26
    // older-version ids (11730 - 26 = 11704); OST-230 adds 2 (refundGuide,
    // refundLink): 11704 + 2 = 11706; OST-080 adds the 5 ear weak-point card
    // pairs (EarWeakPointsCopy; commit 815f2651): 11706 + 5 = 11711;
    // OST-270 adds 1 (SettingsCopy.progressNewerVersion, the "newer version
    // wrote your progress" notice): 11711 + 1 = 11712; OST-279 PR-1
    // (--prune --clusters A --ids-file tool/ost279/dilim-1.ids.json) removes
    // 335 ids no source spells out: 11712 - 335 = 11377; OST-077 adds 1
    // (MembershipCopy.validUntil, "valid until {date}"): 11377 + 1 = 11378.
    // OST-279 slice 2: 101 more ids whose old text was removed with its source
    // (tool/ost279/dilim-2.ids.json): 11378 - 101 + 11 (YENI-11 ornek ders) = 11288.
    // OST-279 slice 3: 1 more cluster-A orphan id (tool/ost279/dilim-3.ids.json;
    // 2 ids stay: pinned by tools/test_l10n_p1_g_terim_ja_zh.py): 11288 - 1 = 11287.
    // YENI-14: 10 pilot lessons add 100 new text pairs: 11287 + 100 - 2 + 1 = 11386.
    // YENI-59 adds 1 (V1CourseCopy.taskDrillClosed): 11386 + 1 = 11387.
    // YENI-55 prunes the 12 remaining cluster-A orphans (2 were pinned by the
    // OST-103 ja guard, 10 left from the 2026-11-15 neutralisation): 11387 - 12 = 11375.
    // YENI-20 prunes 4 orphans of the single welcome page (3 "What's inside"
    // rows, "Step {v0} of {v1}"): 11375 - 4 = 11371.
    // YENI-21 + OST-151 add 8 (MicHealthCopy x 7, HearingHintCopy.micMode):
    // 11371 + 8 = 11379. The review round replaces the micMode text (Voice
    // Isolation only: one id out, one in) and adds 2 (settings unreadable,
    // permission restricted): 11379 + 2 = 11381.
    // YENI-25: 4 guitar S1 lessons (M01 +2, M02 +1, M03 +1) add 43 text pairs: 11371 + 43 = 11414.
    // YENI-25 wave 2: 3 guitar S2 lessons (M07 +1, M08 +2) add 32 text pairs: 11414 + 32 = 11446;
    // the review fixes net -2 (11444). Merged with main (11424): 11424 + 30 = 11454.
    // YENI-25 wave 3: 7 guitar lessons (S3 M13 +1, S4 M15-M18 +6) add 77 text pairs: 11454 + 77 = 11531.
    // OST-076 adds 1 (the license page "All rights reserved." line): 11531 + 1 = 11532; YENİ-32b adds 1 more: 11533.
    // OST-094 adds 4 (sign-in link failure notice: expired, invalid, access denied, unknown): 11533 + 4 = 11537.
    // YENI-26 wave 1: 10 ear lessons (S1 M01 +1, M02 +2, M03 +1, M04 +2; S2 M05 +2, M07 +2) add 61 text pairs: 11537 + 61 = 11598.
    // OST-205 adds 1 (SettingsCopy.updateRecommended, the "recommended newer version" notice): 11598 + 1 = 11599.
    // OST-080 dilim 3 adds 1 ("Time for another round"): 11599 + 1 = 11600.
    // YENI-20 leftovers prune 2 orphans ("What's inside", the ear-training blurb): 11600 - 2 = 11598.
    // OST-189 adds 1 (MembershipCopy.accountConflict, "purchase linked to another account"): 11598 + 1 = 11599.
    // YENI-26 wave 2: 5 ear lessons (S1 M01 +1, M03 +1, M04 +1; S2 M07 +1, M08 +1) add 20 text pairs: 11599 + 20 = 11619.
    // OST-074 softening: 5 camera sentences replaced one for one (5 out, 5 in) and the
    // old iOS camera permission pair pruned (its text was rewritten): 11619 - 1 = 11618.
    // OST-074 step A wave 1: m01-02 task and m01-03 wrist error replaced one for one (2 out, 2 in), m01-03 "I can't see." replaced by a new pair whose old pair m01-02 still uses (+1): 11618 + 1 = 11619.
    // OST-074 step A wave 2: the strumming mirror rehearsal adds 2 new pairs (intro with {v0}, live line): 11619 + 2 = 11621.
    // OST-074 r3: three rehearsal lines (time up, denied, unavailable) add 3 new pairs: 11621 + 3 = 11624.
    // OST-074 #416 follow-ups: the "I can't see." fix and the hands fix are replaced one for one (2 out, 2 in): 11624 - 2 + 2 = 11624.
    // YENI-27: the "translation not yet reviewed by a native speaker" note adds 1 pair: 11624 + 1 = 11625.
    // Settings "Help and feedback" row adds 2 pairs (label, failure line): 11625 + 2 = 11627.
    // YENİ-26 wave 3 (four ear drill lessons, main): 34 new pairs: 11627 + 34 = 11661.
    // YENİ-25 wave 4 (13th guitar lessons, S3 m10-m13): new pairs added to the table: 11661 + 41 = 11702.
    // YENİ-25 wave 5 (13th guitar lessons): new pairs added to the table, m07-13 +12, m08-13 +12, m15-13 +10, m16-13 +9, m17-13 +12, m18-13 +12: 11702 + 67 = 11769.
    // OST-007: crash-report row title and body add 2 new pairs: 11769 + 2 = 11771; YENİ-54: 14 drill strings, 11771 + 14 = 11785; YENİ-54 two-choice sets: 15 more drill strings, 11785 + 15 = 11800.
    // OST-085 adds 2 (MembershipCopy.ageFirst and ageFirstButton, the "birth month and year first" prompt): 11800 + 2 = 11802.
    // O2-092-T1: one new pair for the five guitar level tests (no kept-parts promise): 11802 + 1 = 11803.
    // O2-087 adds 2 (update-to-see line, damaged test parts): 11803 + 2 = 11805.
    // O2-087 progress copy card adds 6 (SettingsCopy.progressCopy*): 11805 + 6 = 11811.
    // O2-092-T3: three reader lines and one ear adaptation sentence, one old ear sentence pruned: 11811 + 4 - 1 = 11814.
    // O2-092-T3 (2nd commit): the reset question names the passed test parts, one pair replaced: 11814 + 1 - 1 = 11814.
    // O2-093 part b: seven guitar pairs (Giuliani 5, Carulli 1, Scarborough Fair 1) replaced one for one: 11814 + 7 - 7 = 11814.
    // O2-087-T2 adds 3 (ear list newer / damaged, weekly goal damaged): 11814 + 3 = 11817.
    // O2-092-T2: 19 new pairs, no part-by-part wording: 11817 + 19 = 11836; the prune takes out 17 old ones: 11836 - 17 = 11819.
    // O2-085-T2 adds 7 (one best run, or highs with a label each): 11819 + 7 = 11826.
    // O2-076: two mirror rehearsals add 4 pairs, one m08-05 line is replaced: 11826 + 4 + 1 - 1 = 11830.
    // O2-077: the one hint, the own position and the quiet line add 3, the observation about teachers goes: 11830 + 3 - 1 = 11832. The review of the hold adds 1, three lines are reworded: 11832 + 1 + 3 - 3 = 11833.
    // O2-044: the birth month does not fit the parent request, 1 new pair: 11833 + 1 = 11834.
    // O2-153: own exercises and named sources in the voice lessons: 11834 + 13 - 11 = 11836.
    // O2-098: who may switch crash reports on, 1 new pair: 11836 + 1 = 11837.
    // O2-089 adds 39 (ProgressSyncCopy, lesson progress between two phones): 11837 + 39 = 11876.
    // O2-052 adds 1 (MembershipCopy.restoreRequired): 11876 + 1 = 11877.
    // O2-060 adds 25 (AccountRemovalCopy: sign-out question, removal receipt, recent sign-in): 11877 + 25 = 11902.
    // O2-059 adds 3 (MembershipCopy: approval pending, purchase over, purchase waits for the age): 11902 + 3 = 11905.
    // O2-162 adds 30 (MidiKeyboardCopy: the music keyboard page): 11905 + 30 = 11935.
    // O2-155 part 1: new wording in five voice lessons: 11935 + 21 - 17,
    // and 9 - 8 after its review = 11940;
    // O2-155 part 2 adds the 72 texts of the voice screen: 11940 + 72 = 12012;
    // its lesson texts, new less unused: 12012 + 2 = 12014;
    // after its reviews: 28 - 26 lesson texts and two screen texts = 12018.
    // The top tempo named in seven lessons splits one shared text: + 1 = 12019.
    // O2-156: voice texts reworded or merged, seven unused vibrato texts
    // removed: 5 pairs fewer in all, 12019 - 5 = 12014;
    // after its reviews 6 more (shared texts that split): 12020;
    // the 6 texts those reviews replaced are pruned: 12014.
    // O2-095/O2-096: 389 new texts, 318 replaced ones out, 5 more pruned after
    // the test repair: 12019 + 66 = 12085. With main (O2-155) three voice texts
    // are left without a user, taken out: 12082.
    // Both together: 12014 + 65 = 12079; three texts of O2-095 that O2-156 had
    // reworded for safety as well are out: 12076.
    // O2-131 adds 3 (UsageEventCopy): 12076 + 3 = 12079.
    // O2-095/O2-096: 389 new texts, 318 replaced ones out; with main and
    // O2-155/O2-156 that is 12014 + 62 = 12076.
    // O2-158: 171 texts of the voice drills, tests and reading, and two part
    // names with their own words: + 173 = 12249. Ten texts are new for old.
    // Both together: 12249 + 3 = 12252.
    // O2-078: 19 new texts, 49 of the removed screens out, 4 more for
    // deleting the camera summaries: 12079 + 23 - 49 = 12053.
    // One text left without a user by the removed screens is out: 12052.
    // Both together (counted): 12252 - 27 = 12225.
    // O2-091: one progress text for sync off and on instead of two: 12051.
    // With the branch before it (counted): 12224.
    // O2-065: one text for the missing microphone permission replaces two, one pair of the first three minutes replaced: 2 - 3, so 12078.
    // O2-079 adds 19 (NextDayRepeatCopy, one bar comes back on a later day): 12078 + 19 = 12097.
    // All of them together: 12070.
    // With the branch before it (counted): 12242.
    // O2-096-B: a run without a result says which of four things is known, one
    // line for a long recording, "tried" for "played": 12097 + 6 - 2 = 12101.
    // All of them together: 12074.
    // With the branch before it (counted): 12246.
    // O2-116 adds 1 (the version line) and rewords 1 (when the microphone is
    // asked for): 12079 + 1 + 1 - 1 = 12080.
    // With the branch before it (counted): 12247.
    // O2-164 adds 53 (PianoCopy: the piano line page): 12076 + 53 = 12129.
    // Both together: 12129 + 3 = 12132.
    // With O2-158: 12252 + 53 = 12305.
    // With O2-078 and O2-091 (counted): 12224 + 53 = 12277.
    // O2-166: the piano level tests as played parts and true microphone notes in
    // the lessons, 49 new and 33 unused pairs: 12129 + 49 - 33 = 12145. Its
    // reviews: 13 new and 7 unused pairs, 12145 + 13 - 7 = 12151.
    // All together: 12151 + 3 = 12154.
    // With O2-158: 12305 + 22 = 12327.
    // With O2-164 on the new main (counted): 12277 + 22 = 12299.
    // O2-166, the reading page: 12 new pairs, 12151 + 12 = 12163.
    // With main: 12163 + 3 = 12166.
    // With O2-158: 12327 + 12 = 12339.
    // On the new main (counted): 12299 + 12 = 12311.
    // O2-143: six drill lessons (figures, ordering, chart signs) add 45; its
    // "part passed" text is the one of O2-096: 12079 + 45 - 1 = 12123.
    // On top of the piano stack: 12339 + 44 = 12383.
    // On the new main (counted): 12311 + 44 = 12355.
    // O2-143, the staff on the practice screen adds 8 (PracticeStaffCopy):
    // 12123 + 8 = 12131.
    // On top of the piano stack: 12383 + 8 = 12391.
    // On the new main (counted): 12355 + 8 = 12363.
    // O2-146 (naming an open string by ear): 16 lesson texts and two questions,
    // one of them already here with O2-143, whose short answer label is out:
    // 12123 + 18 - 1 - 1 = 12139.
    // On top of the piano stack: 12383 + 16 = 12399.
    // With the staff: 12399 + 8 = 12407.
    // On the new main (counted): 12363 + 16 = 12379.
    // The held stack with main 529de0a3 (counted): 12379 + 12247 - 12224 = 12402.
    // O2-156-READ: two screen texts and an own self-check line for singing,
    // three self-check lines out that the app could not keep: + 3 - 3.
    // With the piano stack and the staff (counted): 12379.
    // Joined with the held stack (counted): 12402.
    // O2-116 texts: the voice course names its own button (+ 1); "Setup" on the
    // main screen is the "Setup" the wizard has already (- 1).
    // On top of the held stack with main (counted): 12402.
    // O2-095, all lesson texts read again: changed texts get new ids, texts that
    // became equal share one, wordings both sides had changed are one again.
    // Joined with main (counted): 12395.
    expect(appMessageIds, hasLength(12395));
    final ids = appMessageIds.values.toSet();
    for (final locale in ostinatoSupportedLocales) {
      final tag = canonicalLanguageTag(locale);
      final raw = l10nJson(tag);
      final translated = AppTranslations.fromJson(locale, raw);
      expect(translated.messages.keys.toSet(), ids, reason: tag);
      for (final pair in appMessageIds.entries) {
        final names =
            appMessagePlaceholders[pair.value]?.keys ?? const <String>[];
        final values = <String, Object?>{
          for (final key in names) key: 'fixture-$key',
        };
        final rendered = translated.text(
          pair.key.$1,
          pair.key.$2,
          values: values,
          pluralCount: appMessagePluralSources.containsKey(pair.value)
              ? 2
              : null,
        );
        expect(rendered.trim(), isNotEmpty, reason: '$tag ${pair.value}');
        expect(
          rendered,
          isNot(contains(RegExp(r'\{[A-Za-z][A-Za-z0-9_]*\}'))),
          reason: '$tag ${pair.value}',
        );
      }
    }
  });

  testWidgets('saved preference is read before the first child is published', (
    tester,
  ) async {
    final preferences = _Preferences();
    final bundle = _DelayedLocaleBundle();
    var builds = 0;
    await tester.pumpWidget(
      AppLocaleHost(
        preferences: preferences,
        translationBundle: bundle,
        child: Builder(
          builder: (context) {
            builds++;
            return const SizedBox();
          },
        ),
      ),
    );
    expect(builds, 0);
    expect(bundle.calls, isEmpty);
    preferences.reading.complete('ar');
    await tester.pump();
    expect(builds, 0);
    expect(bundle.calls.keys, ['ar']);
    bundle.complete('ar');
    await tester.pumpAndSettle();
    expect(builds, greaterThan(0));
    expect(bundle.calls.keys, ['ar']);
    await tester.pumpWidget(const SizedBox());
    expect(tester.takeException(), isNull);
  });

  testWidgets('missing selected asset still publishes source copy and RTL', (
    tester,
  ) async {
    final preferences = _Preferences()..reading.complete('ar');
    final bundle = _DelayedLocaleBundle();
    await tester.pumpWidget(
      AppLocaleHost(
        preferences: preferences,
        translationBundle: bundle,
        child: Builder(
          builder: (context) => Text(
            AppTranslations.maybeOf(context)!.text('Language', 'Dil'),
            key: const Key('source-fallback-fixture'),
          ),
        ),
      ),
    );
    await tester.pump();
    bundle.fail('ar');
    await tester.pumpAndSettle();
    final element = tester.element(
      find.byKey(const Key('source-fallback-fixture')),
    );
    expect(find.text('Language'), findsOneWidget);
    expect(Localizations.localeOf(element), const Locale('ar'));
    expect(Directionality.of(element), TextDirection.rtl);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'disposing while a catalog is pending never publishes or throws',
    (tester) async {
      final preferences = _Preferences()..reading.complete('fr');
      final bundle = _DelayedLocaleBundle();
      var builds = 0;
      await tester.pumpWidget(
        AppLocaleHost(
          preferences: preferences,
          translationBundle: bundle,
          child: Builder(
            builder: (context) {
              builds++;
              return const SizedBox();
            },
          ),
        ),
      );
      await tester.pump();
      expect(bundle.calls['fr'], 1);
      await tester.pumpWidget(const SizedBox());
      bundle.complete('fr');
      await tester.pumpAndSettle();
      expect(builds, 0);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('out-of-order FR then AR loads retain final AR route and draft', (
    tester,
  ) async {
    final preferences = _Preferences()..reading.complete('en');
    final bundle = _DelayedLocaleBundle();
    late AppLocaleController controller;
    final outerLocales = <Locale>[];
    await tester.pumpWidget(
      AppLocaleHost(
        preferences: preferences,
        translationBundle: bundle,
        child: Builder(
          builder: (context) {
            controller = AppLocaleScope.maybeOf(context)!;
            outerLocales.add(Localizations.localeOf(context));
            return MaterialApp(
              locale: Localizations.localeOf(context),
              supportedLocales: ostinatoSupportedLocales,
              localizationsDelegates: [
                AppTranslationsDelegate(bundle: bundle),
                GlobalMaterialLocalizations.delegate,
                GlobalWidgetsLocalizations.delegate,
                GlobalCupertinoLocalizations.delegate,
              ],
              home: Builder(
                builder: (context) => Scaffold(
                  body: TextButton(
                    onPressed: () => Navigator.of(context).push<void>(
                      MaterialPageRoute<void>(
                        builder: (_) => const _DraftPage(),
                      ),
                    ),
                    child: const Text('open-race-fixture'),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
    await tester.pump();
    expect(bundle.calls['en'], 1);
    bundle.complete('en');
    await tester.pumpAndSettle();
    await tester.tap(find.text('open-race-fixture'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'retained race draft');
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    final page = tester.state(find.byType(_DraftPage));
    final frSave = controller.select('fr');
    await tester.pump();
    final arSave = controller.select('ar');
    await tester.pump();
    expect(bundle.calls.keys, containsAll(['en', 'fr', 'ar']));
    expect(outerLocales.last, const Locale('en'));
    preferences.writes.first.completion.complete();
    await frSave;
    await tester.pump();
    preferences.writes.last.completion.complete();
    await arSave;
    bundle.complete('ar');
    await tester.pumpAndSettle();
    expect(outerLocales.last, const Locale('ar'));
    bundle.complete('fr');
    await tester.pumpAndSettle();
    final field = tester.element(find.byType(TextField));
    expect(controller.languageTag, 'ar');
    expect(outerLocales, isNot(contains(const Locale('fr'))));
    expect(outerLocales.last, const Locale('ar'));
    expect(Localizations.localeOf(field), const Locale('ar'));
    expect(AppTranslations.maybeOf(field)?.locale, const Locale('ar'));
    expect(AppTranslations.maybeOf(field)?.text('Language', 'Dil'), 'اللغة');
    expect(Directionality.of(field), TextDirection.rtl);
    expect(
      tester.state<NavigatorState>(find.byType(Navigator)),
      same(navigator),
    );
    expect(tester.state(find.byType(_DraftPage)), same(page));
    expect(find.text('retained race draft'), findsOneWidget);
    expect(find.text('open-race-fixture'), findsNothing);
    expect(preferences.writes.map((write) => write.tag), ['fr', 'ar']);
    expect(bundle.calls, {'en': 1, 'fr': 1, 'ar': 1});
    await tester.pumpWidget(const SizedBox());
    expect(tester.takeException(), isNull);
  });

  testWidgets('language updates retain the current route and typed draft', (
    tester,
  ) async {
    final preferences = _Preferences()..reading.complete('en');
    final bundle = _LocaleBundle();
    late AppLocaleController controller;
    await tester.pumpWidget(
      AppLocaleHost(
        preferences: preferences,
        translationBundle: bundle,
        child: Builder(
          builder: (context) {
            controller = AppLocaleScope.maybeOf(context)!;
            return MaterialApp(
              locale: Localizations.localeOf(context),
              supportedLocales: ostinatoSupportedLocales,
              localizationsDelegates: [
                AppTranslationsDelegate(bundle: bundle),
                GlobalMaterialLocalizations.delegate,
                GlobalWidgetsLocalizations.delegate,
                GlobalCupertinoLocalizations.delegate,
              ],
              home: Builder(
                builder: (context) => Scaffold(
                  body: TextButton(
                    onPressed: () => Navigator.of(context).push<void>(
                      MaterialPageRoute<void>(
                        builder: (_) => const _DraftPage(),
                      ),
                    ),
                    child: const Text('open-fixture'),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('open-fixture'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'retained user draft');
    final pageState = tester.state(find.byType(_DraftPage));
    final changing = controller.select('ar');
    await tester.pumpAndSettle();
    preferences.writes.single.completion.complete();
    await changing;
    await tester.pumpAndSettle();
    expect(tester.state(find.byType(_DraftPage)), same(pageState));
    expect(find.text('retained user draft'), findsOneWidget);
    expect(
      Directionality.of(tester.element(find.byType(TextField))),
      TextDirection.rtl,
    );
    expect(
      AppTranslations.maybeOf(
        tester.element(find.byType(TextField)),
      )?.text('Language', 'Dil'),
      'اللغة',
    );
    expect(find.text('open-fixture'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
}

final class _Preferences implements AppLocalePreferences {
  final reading = Completer<String?>();
  final writes = <({String? tag, Completer<void> completion})>[];
  int readCount = 0;
  @override
  Future<String?> read() {
    readCount++;
    return reading.future;
  }

  @override
  Future<void> write(String? languageTag) {
    final completion = Completer<void>();
    writes.add((tag: languageTag, completion: completion));
    return completion.future;
  }
}

final class _LocaleBundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async {
    final tag = key.split('/').last.split('.').first;
    final bytes = utf8.encode(
      jsonEncode({
        'schemaVersion': 1,
        'locale': tag,
        'messages': {
          appMessageIds[('Language', 'Dil')]!: tag == 'ar'
              ? 'اللغة'
              : 'Language',
        },
      }),
    );
    return ByteData.sublistView(Uint8List.fromList(bytes));
  }
}

final class _DraftPage extends StatefulWidget {
  const _DraftPage();
  @override
  State<_DraftPage> createState() => _DraftPageState();
}

final class _DraftPageState extends State<_DraftPage> {
  final controller = TextEditingController();
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      Scaffold(body: TextField(controller: controller));
}

final class _DelayedLocaleBundle extends CachingAssetBundle {
  final pending = <String, Completer<String>>{};
  final calls = <String, int>{};

  @override
  Future<String> loadString(String key, {bool cache = true}) {
    final parts = key.split('/').last.split('.');
    final tag = parts.first;
    // Per-course files (`<tag>.<course>.json`) are empty overlays here.
    if (parts.length > 2) {
      return Future.value(
        jsonEncode({'schemaVersion': 1, 'locale': tag, 'messages': {}}),
      );
    }
    calls.update(tag, (count) => count + 1, ifAbsent: () => 1);
    return pending.putIfAbsent(tag, Completer<String>.new).future;
  }

  void complete(String tag) => pending[tag]!.complete(
    jsonEncode({
      'schemaVersion': 1,
      'locale': tag,
      'messages': {
        appMessageIds[('Language', 'Dil')]!: tag == 'ar'
            ? 'اللغة'
            : tag == 'fr'
            ? 'Langue'
            : 'Language',
      },
    }),
  );

  void fail(String tag) =>
      pending[tag]!.completeError(StateError('fixture missing catalog'));

  @override
  Future<ByteData> load(String key) =>
      throw UnimplementedError('loadString fixture only');
}
