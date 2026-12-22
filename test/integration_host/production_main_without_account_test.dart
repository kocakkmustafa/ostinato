import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/motion_account_bootstrap.dart';
import 'package:ostinato/main.dart' as production;

import 'support/host_platform.dart';

/// The production `main()` itself, with no start of its own passed in. A test
/// build carries no account configuration, so the app must stop at the start
/// failure page and open no other screen.
void main() {
  useFreshInstall();

  testWidgets('main() without account configuration shows the failure page', (
    tester,
  ) async {
    // The page is the same for every start error, so pin the cause first.
    Object? cause;
    await tester.runAsync(() async {
      try {
        await initializeMotionAccount();
      } on Object catch (error) {
        cause = error;
      }
    });
    expect(
      cause,
      isA<ArgumentError>().having(
        (error) => error.message,
        'message',
        'Invalid Motion account configuration',
      ),
    );

    await tester.runAsync(production.main);
    final page = find.byType(AccountStartupFailure);
    final text = find.descendant(
      of: page,
      matching: find.text(
        'Sign-in is unavailable in this build. Please try an updated version.',
      ),
    );
    for (var i = 0; i < 300 && text.evaluate().isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(page, findsOneWidget);
    expect(text, findsOneWidget);
    expect(find.byType(production.OstinatoApp), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
