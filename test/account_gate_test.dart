import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/account_connection.dart';
import 'package:ostinato/app/content.dart';
import 'package:ostinato/app/cue_text.dart';
import 'package:ostinato/app/onboarding_store.dart';
import 'package:ostinato/app/stage/stage_home_screen.dart';
import 'package:ostinato/main.dart';

import 'support/stage_root.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const first = '11111111-1111-4111-8111-111111111111';
  const second = '22222222-2222-4222-8222-222222222222';

  // Loaded once outside a test: a load begun in one test's zone never ends in
  // the next one.
  setUpAll(() async {
    await ContentRepository.load();
    await CueTextResolver.load();
  });

  testWidgets('guest can browse; account switch resets the shell', (
    tester,
  ) async {
    final userId = ValueNotifier<String?>(null);
    addTearDown(userId.dispose);
    await tester.pumpWidget(
      OstinatoApp(
        store: InMemoryOnboardingStore(complete: true),
        accountConnection: AccountConnection(
          userId: userId,
          pageBuilder: (_) => const Scaffold(body: Text('ACCOUNT_PAGE_TEST')),
        ),
      ),
    );
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 30));
    });
    await settleStageRoot(tester);
    expect(find.text('ACCOUNT_PAGE_TEST'), findsNothing);
    expect(find.byType(StageHomeScreen), findsOneWidget);

    userId.value = first;
    await settleStageRoot(tester);
    expect(find.byType(StageHomeScreen), findsOneWidget);
    expect(
      tester.widget<MaterialApp>(find.byType(MaterialApp)).key,
      const ValueKey<String>('ostinato-account-$first'),
    );
    await openSettingsFromStage(tester);
    expect(find.text('Account'), findsOneWidget);
    await tester.tap(find.text('Account'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('ACCOUNT_PAGE_TEST'), findsOneWidget);

    userId.value = second;
    await settleStageRoot(tester);
    expect(
      tester.widget<MaterialApp>(find.byType(MaterialApp)).key,
      const ValueKey<String>('ostinato-account-$second'),
    );

    userId.value = null;
    await settleStageRoot(tester);
    expect(find.text('ACCOUNT_PAGE_TEST'), findsNothing);
    expect(find.byType(StageHomeScreen), findsOneWidget);
    await dropStage(tester);
  });

  testWidgets('the shell asks an account without a stated age, once', (
    tester,
  ) async {
    final userId = ValueNotifier<String?>(first);
    addTearDown(userId.dispose);
    await tester.pumpWidget(
      OstinatoApp(
        store: InMemoryOnboardingStore(complete: true),
        accountConnection: AccountConnection(
          userId: userId,
          pageBuilder: (_) => const Scaffold(body: Text('ACCOUNT_PAGE_TEST')),
          ageQuestion: AgeQuestion(
            missing: () async => userId.value == first,
            pageBuilder: (_) => const Scaffold(body: Text('AGE_QUESTION')),
          ),
        ),
      ),
    );
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 30));
    });
    await settleStageRoot(tester);
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('AGE_QUESTION'), findsOneWidget);
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await settleStageRoot(tester);
    expect(find.byType(StageHomeScreen), findsOneWidget);

    // Another account that has stated its age, then a signed-out shell.
    userId.value = second;
    await settleStageRoot(tester);
    expect(find.text('AGE_QUESTION'), findsNothing);
    userId.value = null;
    await settleStageRoot(tester);
    expect(find.text('AGE_QUESTION'), findsNothing);
  });
}
