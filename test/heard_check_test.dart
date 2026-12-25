import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/onboarding_store.dart';

import '../tool/heard_check/run.dart';
import '../tool/navigator.dart';
import 'integration_host/support/host_platform.dart';

/// O2-070: the desk's half and full run play themselves in the real page.
void main() {
  test('without the made-up microphone the entry is the normal start', () {
    expect(
      File('tool/heard_check/app.dart').readAsStringSync(),
      contains('if (!kFakeMicEnabled) return production.main();'),
    );
  });

  group('in the real app', () {
    useFreshInstall();

    testWidgets('half heard has no verdict, the whole line has one', (t) async {
      final lines = <String>[];
      Future<void> wait(Duration d) async {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 4)),
        );
        await t.pump(d);
      }

      await t.runAsync(() => const FileOnboardingStore().markComplete());
      await t.runAsync(bootOnHost);
      await HeardCheck(
        wait: wait,
        log: lines.add,
      ).run(await appNavigator(wait: wait));
      final said = [
        for (final l in lines)
          jsonDecode(l.substring(heardTag.length + 1)) as Map<String, dynamic>,
      ];
      expect([for (final r in said) r['k']], ['half', 'clean', 'end']);
      final [half, full, _] = said;
      expect(half['couldNotHear'], greaterThan(0));
      expect(half['accuracy'], isNot(matches(RegExp(r'\d'))));
      expect(half['why'], isNotEmpty);
      expect(half['corrections'], isEmpty);
      expect(full['couldNotHear'], 0);
      expect(full['accuracy'], contains('100'));
      expect(full['why'], isNull);
      expect(full['corrections'], isNot(contains('listen-try-fix-card')));
      expect(t.takeException(), isNull);
    });
  });
}
