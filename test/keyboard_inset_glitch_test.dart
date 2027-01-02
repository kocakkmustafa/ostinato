// OS-37: the account deletion journey stopped once on the iPhone simulator on
// `padding.isNonNegative`. iOS can report a keyboard inset far below zero for a
// frame while the keyboard closes (flutter/flutter#193343); the confirmation
// dialog of the deletion asserted on it.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/design/ostinato_theme.dart'
    show ostinatoAppBuilder;

void main() {
  Future<MediaQueryData Function()> openDialog(WidgetTester tester) async {
    late BuildContext page;
    await tester.pumpWidget(
      MaterialApp(
        builder: ostinatoAppBuilder,
        home: Scaffold(
          body: Builder(
            builder: (context) {
              page = context;
              return const SizedBox.expand();
            },
          ),
        ),
      ),
    );
    showDialog<void>(
      context: page,
      builder: (_) => const AlertDialog(content: TextField()),
    );
    await tester.pumpAndSettle();
    // Read above the routes: the dialog and the page take the insets away.
    return () => MediaQuery.of(tester.element(find.byType(Navigator)));
  }

  for (final bad in <double>[-1e9, -100, double.nan, double.negativeInfinity]) {
    testWidgets('a keyboard inset of $bad does not break an open dialog', (
      tester,
    ) async {
      addTearDown(tester.view.reset);
      tester.view.devicePixelRatio = 1;
      tester.view.viewPadding = const FakeViewPadding(bottom: 34);
      tester.view.padding = const FakeViewPadding(bottom: 34);
      final media = await openDialog(tester);

      tester.view.viewInsets = FakeViewPadding(bottom: bad);
      // The engine derives the safe area from the inset it reports.
      tester.view.padding = FakeViewPadding(bottom: 34 - bad);
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(media().viewInsets.bottom, 0);
      expect(media().padding.bottom, 34);
    });
  }

  testWidgets('a real keyboard inset is passed on as it is', (tester) async {
    addTearDown(tester.view.reset);
    tester.view.devicePixelRatio = 1;
    tester.view.viewPadding = const FakeViewPadding(bottom: 34);
    final media = await openDialog(tester);

    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(media().viewInsets.bottom, 300);
  });
}
