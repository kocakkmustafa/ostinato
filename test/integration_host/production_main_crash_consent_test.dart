import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/account_data_directory.dart';
import 'package:ostinato/app/crash_report/crash_report_setting_card.dart';
import 'package:ostinato/app/crash_report/stored_crash_report_consent.dart';
import 'package:ostinato/main.dart' as production;
import 'package:path_provider/path_provider.dart';

import 'support/host_platform.dart';

/// O2-098: the production start itself takes back a yes that a session which
/// has ended left behind, and hands the choice to the settings page.
void main() {
  // One account folder is on the device: Core asks once whether that account
  // has been deleted. No report and no age question goes out.
  useFreshInstall(requests: anyOf(isEmpty, equals(['POST'])));

  testWidgets('a guest start takes back a yes that was left behind', (
    tester,
  ) async {
    late File left;
    await tester.runAsync(() async {
      final account = accountDataDirectory(
        await getApplicationSupportDirectory(),
        '00000000-0000-4000-8000-000000000001',
      );
      await FileCrashReportConsent(directory: account).write(true);
      left = File('${account.path}/${FileCrashReportConsent.fileName}');
      expect(left.existsSync(), isTrue, reason: 'control');
      await bootOnHost();
    });
    final app = find.descendant(
      of: find.byType(CrashReportScope),
      matching: find.byType(production.OstinatoApp),
    );
    for (
      var i = 0;
      i < 300 && (left.existsSync() || app.evaluate().isEmpty);
      i++
    ) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(left.existsSync(), isFalse);
    expect(app, findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
