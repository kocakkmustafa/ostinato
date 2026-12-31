import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/screens/onboarding_screen.dart';
import 'package:ostinato/app/screens/settings_screen.dart';
import 'package:ostinato/app/stage/stage_home_screen.dart';

import '../support/journey.dart';

/// The same pages with the largest system text, and in Arabic (right to left).
/// An overflow is an error of the framework and ends the journey red.
void readabilityJourneys() {
  journey('largest text: welcome, stage, settings', (j) async {
    final dispatcher = j.tester.platformDispatcher;
    dispatcher.textScaleFactorTestValue = 53 / 17; // largest size of iOS
    addTearDown(dispatcher.clearTextScaleFactorTestValue);
    await j.start();
    await j.until(find.byType(OnboardingScreen), 'the welcome page');
    await j.picture('largest-text-1-welcome');
    await j.tap(find.byKey(const Key('onboarding-primary')), 'welcome button');
    final skip = find.byKey(const Key('fm-skip'));
    await j.until(skip, 'the first minutes follow once');
    await j.tap(skip, 'the first minutes can be skipped');
    await j.until(find.byType(StageHomeScreen), 'the stage opens');
    await j.settle(20);
    await j.picture('largest-text-2-stage');
    await j.openSettings();
    await j.picture('largest-text-3-settings');
  });

  journey('right to left: stage and settings in Arabic', (j) async {
    final dispatcher = j.tester.platformDispatcher;
    dispatcher.localesTestValue = const [Locale('ar')];
    addTearDown(dispatcher.clearLocalesTestValue);
    await j.start(welcomed: true);
    await j.until(find.byType(StageHomeScreen), 'the stage opens');
    await j.settle(20);
    expect(
      Directionality.of(j.tester.element(find.byType(StageHomeScreen))),
      TextDirection.rtl,
    );
    await j.picture('right-to-left-1-stage');
    await j.openSettings();
    expect(
      Directionality.of(j.tester.element(find.byType(SettingsScreen))),
      TextDirection.rtl,
    );
    await j.picture('right-to-left-2-settings');
  });
}
