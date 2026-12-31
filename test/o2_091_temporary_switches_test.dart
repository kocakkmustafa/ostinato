// O2-091: the sync switch is temporary. It has one reader, the account start,
// which hands the value on. So opening it is one changed line, and removing it
// afterwards touches one file.
//
// The parent switch is gone and its path under 13 stays closed: no build opens
// it, only a test that hands `parentalConsentEnabled` to the account start.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motion_account/motion_account.dart';
import 'package:ostinato/app/motion_account_bootstrap.dart';
import 'package:ostinato/app/ostinato_membership_page.dart';
import 'package:ostinato/app/ostinato_release_policy.dart';
import 'package:ostinato/app/parental_consent/parental_consent_page.dart';

import 'support/account_delete_fixture.dart';
import 'support/o2_059_rig.dart';

const _home = 'lib/app/ostinato_release_policy.dart';
const _reader = 'lib/app/motion_account_bootstrap.dart';
const _journey = 'integration_test/support/journey.dart';

/// The Dart files of [folder], one entry for each line of code, not a comment,
/// that names [identifier].
List<String> _linesNaming(String identifier, [String folder = 'lib']) => [
  for (final file in Directory(folder).listSync(recursive: true))
    if (file is File && file.path.endsWith('.dart'))
      for (final line in file.readAsLinesSync())
        if (line.split('//').first.contains(identifier)) file.path,
];

void main() {
  test('sync is closed, and only the account start reads its switch', () {
    expect(ostinatoProgressSyncAvailable, isFalse);
    expect(
      _linesNaming('ostinatoProgressSyncAvailable'),
      unorderedEquals([_home, _reader]),
    );
  });

  test('the parent path has no switch, and no code of the app opens it', () {
    expect(_linesNaming('ostinatoParentalConsent'), isEmpty);
    expect(
      RegExp(
        r'const \w+ \w*(parent|consent|under)\w*',
        caseSensitive: false,
      ).allMatches(File(_home).readAsStringSync()).map((m) => m[0]),
      isEmpty,
      reason: 'a new switch of this path in the release policy',
    );
    // The value is a plain `false` that only tests may replace, once for the
    // app's start and once for the binding it hands the value to. Nobody in the
    // app hands in another one or names the parent page.
    final reader = File(_reader).readAsStringSync();
    expect(
      '@visibleForTesting bool parentalConsentEnabled = false,'.allMatches(
        reader,
      ),
      hasLength(2),
    );
    expect(_linesNaming('parentalConsentEnabled').toSet(), {_reader});
    expect(_linesNaming('parentalConsentEnabled ='), [_reader, _reader]);
    expect(_linesNaming('parentalConsentEnabled:'), [_reader]);
    expect(reader, contains('parentalConsentEnabled: parentalConsentEnabled,'));
    for (final folder in ['tool', 'tools']) {
      expect(_linesNaming('parentalConsentEnabled:', folder), isEmpty);
    }
    // The screen tests open it for a journey that asks for it, and only so.
    expect(_linesNaming('parentalConsentEnabled:', 'integration_test'), [
      _journey,
    ]);
    final journey = File(_journey).readAsStringSync();
    expect(journey, contains('parentalConsentEnabled: _parentPath,'));
    expect(journey, contains('bool _parentPath = false;'));
    expect(journey, contains('bool parentPath = false,'));
    expect(_linesNaming('ParentalConsentPage(').toSet(), {
      _reader,
      'lib/app/parental_consent/parental_consent_page.dart', // its own name
    });
    for (final handedOn in [
      'parentalConsentOpen: parentalConsentEnabled,',
      'underThirteenConsentEnabled: parentalConsentEnabled,',
    ]) {
      expect(File(_reader).readAsStringSync(), contains(handedOn));
    }
    // Tests never run as a release build, so nothing here may depend on one:
    // the import and the line of the sync code are the only two.
    expect(_linesNaming('kReleaseMode').where((f) => f == _reader), [
      _reader,
      _reader,
    ]);
  });

  testWidgets(
    'as the app starts it, an under-13 answer is the permanent block: '
    'no parent page, no request, no purchase by a parent',
    (tester) async {
      final h = (await tester.runAsync(() => AccountDeleteFixture.create()))!;
      final marker = File('${h.root.path}/ostinato.age_gate.v1.json');
      // The app's own start, with nothing handed in that a build does not have.
      final connection = (await tester.runAsync(
        () async => (await initializeMotionAccount(
          supportDirectory: h.root,
          startRuntime:
              ({
                required Future<void> Function(String userId) onDeletedAccount,
                required Future<Iterable<String>> Function() localAccountIds,
                required MotionMembershipCache membershipCache,
              }) async => h.runtime,
        )).$2,
      ))!;
      MotionAccountPage page() => tester.widget<MotionAccountPage>(
        find.byType(MotionAccountPage, skipOffstage: false),
      );
      Future<void> show(int time) async {
        await tester.pumpWidget(
          MaterialApp(
            key: ValueKey(time),
            home: Builder(builder: connection.pageBuilder),
          ),
        );
        await tester.pumpAndSettle();
      }

      void nothingOfAParent() {
        expect(page().underThirteenConsentEnabled, isFalse);
        expect(page().onUnderThirteen, isNull);
        expect(
          find.byType(ParentalConsentPage, skipOffstage: false),
          findsNothing,
        );
        expect(h.transport.consentRequests, isEmpty);
      }

      try {
        await tester.pumpWidget(
          Builder(
            builder: (context) {
              final membership = connection.membershipPageBuilder!(context);
              expect(
                (membership as OstinatoMembershipPage).parentalConsentOpen,
                isFalse,
              );
              return const SizedBox();
            },
          ),
        );

        await show(1);
        expect(page().ageBlocked, isFalse);
        nothingOfAParent();
        expect(marker.existsSync(), isFalse);

        await tester.runAsync(() async {
          page().onAgeBlocked!();
          for (var i = 0; i < 500 && !marker.existsSync(); i++) {
            await Future<void>.delayed(const Duration(milliseconds: 10));
          }
        });
        await tester.pumpAndSettle();
        expect(marker.existsSync(), isTrue, reason: 'the block is kept');
        expect(
          File('${h.root.path}/ostinato.under_thirteen.v1.json').existsSync(),
          isFalse,
          reason: 'the note of an open parent path',
        );
        nothingOfAParent();

        // Opened again, the block stands.
        await show(2);
        expect(page().ageBlocked, isTrue);
        nothingOfAParent();
      } finally {
        await tester.pumpWidget(const SizedBox());
        await tester.runAsync(() async {
          connection.disposeBinding!();
          await h.close(runtimeAlreadyDisposed: true);
        });
      }
    },
  );

  // Only a test can hand in `true` for the parent path.
  for (final open in [false, true]) {
    testWidgets('the account start hands on both values: open $open', (
      tester,
    ) async {
      final h = (await tester.runAsync(() => AccountDeleteFixture.create()))!;
      final connection = (await tester.runAsync(
        () async => bindMotionAccountRuntime(
          h.runtime,
          deletionCoordinator: h.coordinator,
          clearLocalData: (_) async {},
          parentalConsentEnabled: open,
          progressSyncAvailable: open,
          purchaseAdapter: FakeStore(),
        ),
      ))!;
      try {
        late final OstinatoMembershipPage page;
        await tester.pumpWidget(
          Builder(
            builder: (context) {
              page =
                  connection.membershipPageBuilder!(context)
                      as OstinatoMembershipPage;
              return const SizedBox();
            },
          ),
        );
        expect(page.parentalConsentOpen, open);
        expect(connection.progressSync, open ? isNotNull : isNull);
      } finally {
        await tester.pumpWidget(const SizedBox());
        await tester.runAsync(() async {
          connection.disposeBinding!();
          await h.close(runtimeAlreadyDisposed: true);
        });
      }
    });
  }
}
