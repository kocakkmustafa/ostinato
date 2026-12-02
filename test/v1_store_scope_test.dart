// v1 store scope (founder, 2026-11-02): the v1 guitar course is open; voice
// and piano have no entry at all (1.0.3: the "Coming soon" cards and pages
// were removed, Apple 2.3); ear training opens after its microphone
// measurement (founder, 2026-11-03); the pre-v1 written courses (60-lesson guitar
// journey, ukulele, bass, voice, piano) and the written recall page that
// links to them are not reachable from home, library or the guitar page.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/content.dart';
import 'package:ostinato/app/cue_text.dart';
import 'package:ostinato/app/design/app_scope.dart';
import 'package:ostinato/app/ostinato_release_policy.dart';
import 'package:ostinato/app/practice/loop/v1_practice_list_screen.dart';
import 'package:ostinato/app/screens/instrument_screen.dart';
import 'package:ostinato/app/screens/library_screen.dart';

void main() {
  test('the release policy hides the pre-v1 written courses', () {
    expect(ostinatoLegacyWrittenCoursesVisible, isFalse);
  });

  test('legacy course screens are opened only behind the release flag', () {
    // Every file in lib/ that constructs a pre-v1 course screen (or the
    // recall page that links to them) must be one of these, and each one
    // guards the link with ostinatoLegacyWrittenCoursesVisible. study_review
    // itself is reachable only through StudyReviewEntry on the library.
    final screens = RegExp(
      r'\b(UkuleleBeginnerScreen|BassBeginnerScreen|VocalBeginnerScreen|'
      r'PianoBeginnerScreen|GuitarJourneyScreen|StudyReviewEntry|'
      r'StudyReviewPage)\(',
    );
    final users = <String>{};
    for (final f in Directory('lib').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      final src = f.readAsStringSync();
      for (final m in screens.allMatches(src)) {
        // Skip the class's own constructor/super calls.
        final line = src.substring(
          src.lastIndexOf('\n', m.start) + 1,
          src.indexOf('\n', m.start),
        );
        if (line.contains('const ${m[1]}({') ||
            line.contains('State<${m[1]}>') ||
            line.trimLeft().startsWith('class ')) {
          continue;
        }
        users.add(f.path);
      }
    }
    expect(
      users,
      unorderedEquals([
        'lib/app/screens/library_screen.dart',
        'lib/app/screens/instrument_screen.dart',
        'lib/app/study_review.dart',
      ]),
    );
    for (final path in [
      'lib/app/screens/library_screen.dart',
      'lib/app/screens/instrument_screen.dart',
    ]) {
      expect(
        File(path).readAsStringSync(),
        contains('ostinatoLegacyWrittenCoursesVisible'),
        reason: path,
      );
    }
  });

  test('ear training ships: bundled, opened by the release flag', () {
    // Founder 2026-11-03: "first microphone measurement, then open". The
    // lessons are packaged and the home card stands behind one flag.
    expect(ostinatoEarTrainingOpen, isTrue);
    expect(
      File('pubspec.yaml').readAsStringSync(),
      contains('    - content/v1/ear/'),
    );
    expect(
      File('lib/app/screens/library_screen.dart').readAsStringSync(),
      contains('ostinatoEarTrainingOpen) ...<Widget>['),
    );
  });

  group('real screens', () {
    late ContentRepository repo;
    late CueTextResolver cue;

    Future<void> load(WidgetTester tester) async {
      repo = (await tester.runAsync(ContentRepository.load))!;
      cue = (await tester.runAsync(CueTextResolver.load))!;
    }

    Widget host(Widget home) => ContentRepositoryScope(
      repo: repo,
      cueText: cue,
      child: MaterialApp(home: home),
    );

    testWidgets('library: no ukulele, bass, written voice or recall entry', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 3000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await load(tester);
      await tester.pumpWidget(host(LibraryScreen(repo: repo, cueText: cue)));
      await tester.pumpAndSettle();
      for (final key in [
        'ukulele-beginner-entry',
        'bass-beginner-entry',
        'vocal-written-course',
        'study-review-entry',
      ]) {
        expect(find.byKey(Key(key)), findsNothing, reason: key);
      }
      expect(find.textContaining('Ukulele'), findsNothing);
      expect(find.textContaining('Bass'), findsNothing);
      // 1.0.3: voice and piano have no card, no "Coming soon" line and no
      // starter row; the guitar card is the control that the screen drew.
      expect(find.byKey(const Key('guitar-card-measured')), findsOneWidget);
      for (final id in ['voice', 'piano']) {
        expect(find.byKey(Key('coming-soon-$id')), findsNothing, reason: id);
        expect(find.byKey(Key('starter-$id')), findsNothing, reason: id);
        final d = repo.disciplines.firstWhere((d) => d.id == id);
        expect(find.text(d.displayName), findsNothing, reason: id);
        expect(find.text(d.displayName.toUpperCase()), findsNothing);
      }
      expect(find.byKey(const Key('starter-guitar')), findsOneWidget);
      expect(find.textContaining('Coming soon'), findsNothing);
      expect(find.textContaining('Yakında'), findsNothing);
      // Ear training has its own card (a course, not an instrument).
      expect(find.byKey(const Key('ear-training-entry')), findsOneWidget);
      expect(find.byKey(const Key('ear-card-next')), findsOneWidget);
    });

    testWidgets('guitar page opens the v1 course, not the 60-lesson journey', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 3000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await load(tester);
      await tester.pumpWidget(
        host(
          InstrumentScreenRoute(
            discipline: repo.disciplines.firstWhere((d) => d.id == 'guitar'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('guitar-journey-entry')), findsNothing);
      expect(
        find.byKey(const Key('guitar-measured-practice-entry')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('guitar-note-observation-entry')),
        findsOneWidget,
      );
      final course = find.byKey(const Key('guitar-course-entry'));
      await tester.ensureVisible(course);
      await tester.tap(course);
      // The course loads from the bundle (a spinner meanwhile): pump the
      // route transition only.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(V1PracticeListScreen), findsOneWidget);
    });

    // Store review 2026-11-02 (screens 06–08): the guitar page carried long
    // engineering notes; the store build shows one short line instead.
    testWidgets('guitar page: no engineering notes in the store build', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 3000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await load(tester);
      expect(ostinatoEngineeringNotesVisible, isFalse);
      await tester.pumpWidget(
        host(
          InstrumentScreenRoute(
            discipline: repo.disciplines.firstWhere((d) => d.id == 'guitar'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('instrument-short-line')), findsOneWidget);
      for (final gone in [
        'Posture reference notes',
        'What we do not judge',
        'Not here',
        '24 chords',
        'AGREE TO',
        'Demonstrations and calibration',
      ]) {
        expect(find.textContaining(gone), findsNothing, reason: gone);
      }
      expect(find.byKey(const Key('not-measured-frame')), findsNothing);
      expect(
        find.byKey(const Key('feedback-availability-guitar')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('guitar-measured-practice-entry')),
        findsOneWidget,
      );
    });

    // Store review 2026-11-02 (screens 38–42): voice and piano opened a
    // "Foundations" course of nine posture-reference lessons.
    // 1.0.3: the "Coming soon" page is gone. The library links no such card;
    // the route guard still renders nothing (no lessons, no course) rather
    // than a half-open course.
    for (final id in ['voice', 'piano']) {
      testWidgets('$id route renders no page, no lessons, no Coming soon', (
        tester,
      ) async {
        tester.view.physicalSize = const Size(390, 3000);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await load(tester);
        expect(ostinatoOpenInstruments.contains(id), isFalse);
        await tester.pumpWidget(
          host(
            InstrumentScreenRoute(
              discipline: repo.disciplines.firstWhere((d) => d.id == id),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(Scaffold), findsNothing);
        expect(find.byKey(Key('coming-soon-page-$id')), findsNothing);
        expect(find.textContaining('Coming soon'), findsNothing);
        // No course or lesson entries (they carry a chevron).
        expect(find.byIcon(Icons.chevron_right), findsNothing);
        expect(find.text('Foundations'), findsNothing);
        expect(find.textContaining('posture'), findsNothing);
      });
    }

    testWidgets('piano page has no written-course link', (tester) async {
      tester.view.physicalSize = const Size(390, 3000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await load(tester);
      await tester.pumpWidget(
        host(
          InstrumentScreenRoute(
            discipline: repo.disciplines.firstWhere((d) => d.id == 'piano'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('piano-beginner-entry')), findsNothing);
    });
  });
}
