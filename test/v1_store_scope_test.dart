// v1 store scope (founder, 2026-11-02): the v1 guitar course is open; the piano
// has no entry at all (the "Coming soon" cards and pages were removed, Apple
// 2.3); the voice course is open behind "Another practice", with no card or
// instrument page of the library (O2-158); ear training opens after its microphone
// measurement (founder, 2026-11-03). The pre-v1 written courses (60-lesson
// guitar journey, ukulele, bass, voice, piano) and the written recall page
// are removed (B9); the screens below prove no entry to them is shown.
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

import 'support/closed_instruments_fixture.dart';

void main() {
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

    /// OST-016: voice and piano are not in the shipped `library.json`. The
    /// "instrument whose course is not open" code path stays in `lib/` for 2.x
    /// and is exercised with a TEST-ONLY repository that adds them back as
    /// minimal entries (see `support/closed_instruments_fixture.dart`).
    Future<void> loadClosed(WidgetTester tester) async {
      repo = (await tester.runAsync(loadRepoWithClosedInstruments))!;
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
      // OST-016 (2.0): voice and piano are out of the product — no card, no
      // "Coming soon" line and no starter row for them. Positive twin: the
      // guitar card is the control that the screen drew; guitar and ear remain.
      expect(find.byKey(const Key('coming-soon-voice')), findsNothing);
      expect(find.byKey(const Key('coming-soon-piano')), findsNothing);
      expect(find.byKey(const Key('guitar-card-measured')), findsOneWidget);
      for (final id in ['voice', 'piano']) {
        expect(find.byKey(Key('coming-soon-$id')), findsNothing, reason: id);
        expect(find.byKey(Key('starter-$id')), findsNothing, reason: id);
        // Shipped data no longer carries voice/piano (OST-016): the discipline
        // is absent, so there is no display name to look for. The closed-
        // instrument names are checked with the test-only repository below.
        expect(repo.disciplines.where((d) => d.id == id), isEmpty, reason: id);
      }
      expect(find.byKey(const Key('starter-guitar')), findsOneWidget);
      expect(find.textContaining('Coming soon'), findsNothing);
      expect(find.textContaining('Yakında'), findsNothing);
      // Ear training has its own card (a course, not an instrument).
      expect(find.byKey(const Key('ear-training-entry')), findsOneWidget);
      expect(find.byKey(const Key('ear-card-next')), findsOneWidget);
    });

    // 1.0.3: the library lists only instruments whose course is open. With a
    // test-only repository that carries closed instruments (voice, piano as
    // live disciplines) they get no card, no "Coming soon" line and no
    // starter row; guitar and ear are unchanged.
    testWidgets('library: closed instruments get no card and no Coming soon '
        'line (test-only repository)', (tester) async {
      tester.view.physicalSize = const Size(390, 3000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await loadClosed(tester);
      expect(
        repo.disciplines.map((d) => d.id),
        containsAll(<String>['guitar', ...closedInstrumentFixtureIds]),
      );
      await tester.pumpWidget(host(LibraryScreen(repo: repo, cueText: cue)));
      await tester.pumpAndSettle();
      for (final id in closedInstrumentFixtureIds) {
        expect(find.byKey(Key('coming-soon-$id')), findsNothing, reason: id);
        expect(find.byKey(Key('starter-$id')), findsNothing, reason: id);
        final d = repo.disciplines.firstWhere((d) => d.id == id);
        expect(find.text(d.displayName), findsNothing, reason: id);
      }
      expect(find.textContaining('Coming soon'), findsNothing);
      expect(find.byKey(const Key('guitar-card-measured')), findsOneWidget);
      expect(find.byKey(const Key('ear-training-entry')), findsOneWidget);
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
    for (final id in closedInstrumentFixtureIds) {
      testWidgets('$id route renders no page, no lessons, no Coming soon '
          '(test-only repository)', (tester) async {
        tester.view.physicalSize = const Size(390, 3000);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await loadClosed(tester);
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

    testWidgets('piano page has no written-course link '
        '(test-only repository)', (tester) async {
      tester.view.physicalSize = const Size(390, 3000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await loadClosed(tester);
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
