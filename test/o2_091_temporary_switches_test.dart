// O2-091: the sync switch and the parent switch are temporary. Each has one
// reader, the account start, which hands the value on. So opening one is one
// changed line, and removing it afterwards touches one file.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/motion_account_bootstrap.dart';
import 'package:ostinato/app/ostinato_membership_page.dart';
import 'package:ostinato/app/ostinato_release_policy.dart';

import 'support/account_delete_fixture.dart';
import 'support/o2_059_rig.dart';

const _home = 'lib/app/ostinato_release_policy.dart';
const _reader = 'lib/app/motion_account_bootstrap.dart';

/// The Dart files of `lib/`, one entry for each line of code, not a comment,
/// that names [identifier].
List<String> _linesNaming(String identifier) => [
  for (final file in Directory('lib').listSync(recursive: true))
    if (file is File && file.path.endsWith('.dart'))
      for (final line in file.readAsLinesSync())
        if (line.split('//').first.contains(identifier)) file.path,
];

void main() {
  test('both are closed, and only the account start reads them', () {
    expect(ostinatoProgressSyncAvailable, isFalse);
    expect(ostinatoParentalConsentEnabled, isFalse);
    for (final name in [
      'ostinatoProgressSyncAvailable',
      'ostinatoParentalConsentEnabled',
    ]) {
      expect(
        _linesNaming(name),
        unorderedEquals([_home, _reader]),
        reason: name,
      );
    }
  });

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
