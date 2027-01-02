// OS-52: invite, join, remove, leave, restore and the cancel and refund help,
// against a made-up server.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_theme.dart';
import 'package:ostinato/app/family/cancel_help_screen.dart';
import 'package:ostinato/app/family/family_plan.dart';
import 'package:ostinato/app/family/family_plan_copy.dart';
import 'package:ostinato/app/family/family_plan_screen.dart';
import 'package:ostinato/app/ostinato_release_policy.dart';

import 'support/fake_family_server.dart';
import 'support/largest_text.dart';

Finder _key(String name) => find.byKey(Key(name));

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(
    finder,
    200,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

class _Opened {
  FamilyPlanExit? exit;
  String? signedIn;
  var accountPages = 0;
}

Future<_Opened> _open(
  WidgetTester tester,
  FakeFamilyServer server, {
  String user = ownerId,
  TargetPlatform platform = TargetPlatform.iOS,
  ThemeData? theme,
  TextScaler? textScaler,
  bool settle = true,
}) async {
  final opened = _Opened()..signedIn = user;
  await tester.pumpWidget(
    MaterialApp(
      // A new app each time: one test opens the screen for two people.
      key: UniqueKey(),
      theme: theme ?? ThemeData(platform: platform),
      builder: textScaler == null
          ? null
          : (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(textScaler: textScaler),
              child: child!,
            ),
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () async {
            opened.exit = await Navigator.of(context).push<FamilyPlanExit>(
              MaterialPageRoute<FamilyPlanExit>(
                builder: (_) => FamilyPlanScreen(
                  client: FamilyPlanClient(
                    transport: server.as(user),
                    userId: user,
                  ),
                  currentUserId: () => opened.signedIn,
                  accountPageBuilder: (_) {
                    opened.accountPages++;
                    return Scaffold(appBar: AppBar());
                  },
                ),
              ),
            );
          },
          child: const Text('open'),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  if (settle) await tester.pumpAndSettle();
  return opened;
}

Future<void> _join(WidgetTester tester, String code) async {
  await tester.scrollUntilVisible(
    _key('family-code'),
    200,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.enterText(_key('family-code'), code);
  await tester.pump();
  await _tap(tester, _key('family-join'));
}

/// Scrolls from the top until [text] is built.
Future<void> _sees(WidgetTester tester, String text) async {
  await tester.drag(find.byType(ListView), const Offset(0, 3000));
  await tester.pumpAndSettle();
  await tester.scrollUntilVisible(
    find.text(text),
    200,
    scrollable: find.byType(Scrollable).first,
  );
}

void main() {
  test('the switch is off', () {
    expect(ostinatoFamilyPlanAvailable, isFalse);
  });

  testWidgets('owner invites, member joins, owner removes', (tester) async {
    final copied = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied.add((call.arguments as Map)['text'] as String);
        }
        return null;
      },
    );
    final server = FakeFamilyServer();
    await _open(tester, server);
    await _sees(tester, 'Places taken: 0 of 3');
    await tester.enterText(_key('family-label'), ' Ada ');
    await _tap(tester, _key('family-invite'));
    await _sees(tester, newCode);
    await _tap(tester, _key('family-copy-code'));
    expect(copied, [newCode]);
    await _sees(tester, 'Ada');
    expect(server.requests[1], {
      'action': 'invite',
      'appId': 'ostinato',
      'expectedUserId': ownerId,
      'label': 'Ada',
    });

    await _open(tester, server, user: memberId);
    await _join(tester, newCode);
    await _sees(tester, FamilyPlanCopy.memberActive.$1);
    expect(find.text('Ada'), findsNothing);

    await _open(tester, server);
    await _sees(tester, 'Places taken: 1 of 3');
    // The code is gone: it was shown once.
    expect(find.text(newCode), findsNothing);
    await _tap(tester, _key('family-remove-seat-1'));
    expect(find.text(FamilyPlanCopy.removeAsk.$1), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(server.seats, hasLength(1));
    await _tap(tester, _key('family-remove-seat-1'));
    await tester.tap(_key('family-confirm'));
    await tester.pumpAndSettle();
    expect(server.seats, isEmpty);
    await _sees(tester, 'Places taken: 0 of 3');
  });

  testWidgets('member leaves, told about their own subscription', (
    tester,
  ) async {
    final server = FakeFamilyServer()
      ..seatFor(memberId)
      ..ownSubscription.add(memberId);
    await _open(tester, server, user: memberId);
    await _sees(tester, FamilyPlanCopy.ownSubscription.$1);
    await _tap(tester, _key('family-leave'));
    await tester.tap(_key('family-confirm'));
    await tester.pumpAndSettle();
    expect(server.seats, isEmpty);
    await _sees(tester, FamilyPlanCopy.noPlan.$1);
  });

  testWidgets('a wrong code says so and the field keeps it', (tester) async {
    final server = FakeFamilyServer()..seatFor(null);
    await _open(tester, server, user: memberId);
    await _join(tester, 'nope');
    await _sees(tester, FamilyPlanCopy.inviteNotFound.$1);
    expect(find.text('nope'), findsOneWidget);
  });

  testWidgets('a code of a plan that ran out says so', (tester) async {
    final server = FakeFamilyServer()
      ..seatFor(null)
      ..planActive = false;
    await _open(tester, server, user: memberId);
    await _join(tester, newCode);
    await _sees(tester, FamilyPlanCopy.planInactive.$1);
  });

  testWidgets('three places taken: no way to invite a fourth', (tester) async {
    final server = FakeFamilyServer()
      ..seatFor('a')
      ..seatFor('b')
      ..seatFor(null);
    await _open(tester, server);
    await _sees(tester, 'Places taken: 3 of 3');
    await _sees(tester, FamilyPlanCopy.restoreNote.$1);
    expect(_key('family-invite'), findsNothing);
    expect(_key('family-code'), findsNothing);
  });

  testWidgets('a plan that ran out: remove stays, invite goes', (tester) async {
    final server = FakeFamilyServer()
      ..seatFor('a')
      ..planActive = false;
    await _open(tester, server);
    await _sees(tester, FamilyPlanCopy.inactive.$1);
    await _sees(tester, 'Remove');
    expect(_key('family-invite'), findsNothing);
  });

  testWidgets('no age: to the account page and asked again', (tester) async {
    final server = FakeFamilyServer()..join[memberId] = 'age_required';
    final opened = await _open(tester, server, user: memberId);
    expect(_key('family-code'), findsNothing);
    server.join.remove(memberId);
    await _tap(tester, _key('family-open-account'));
    expect(opened.accountPages, 1);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await _sees(tester, FamilyPlanCopy.joinTitle.$1);
  });

  testWidgets('a limited account cannot join but can leave', (tester) async {
    final server = FakeFamilyServer()
      ..seatFor(memberId)
      ..join[memberId] = 'account_restricted';
    await _open(tester, server, user: memberId);
    expect(_key('family-leave'), findsOneWidget);
    expect(_key('family-code'), findsNothing);
  });

  testWidgets('switched off on the server: one line, no actions', (
    tester,
  ) async {
    await _open(tester, FakeFamilyServer()..off = true);
    expect(find.text(FamilyPlanCopy.off.$1), findsOneWidget);
    expect(_key('family-invite'), findsNothing);
    expect(_key('family-code'), findsNothing);
  });

  testWidgets('an invite whose answer is lost is not sent again', (
    tester,
  ) async {
    final server = FakeFamilyServer();
    await _open(tester, server);
    server.afterChange = (status: 503, body: {'error': 'server_unavailable'});
    await _tap(tester, _key('family-invite'));
    await _sees(tester, FamilyPlanCopy.unsure.$1);
    await _sees(tester, 'Places taken: 1 of 3');
    expect(server.requests.where((r) => r['action'] == 'invite'), hasLength(1));
  });

  testWidgets('done without a state: the code still shows', (tester) async {
    final server = FakeFamilyServer();
    await _open(tester, server);
    server.statusLost = true;
    await _tap(tester, _key('family-invite'));
    await _sees(tester, newCode);
    await _sees(tester, 'Places taken: 1 of 3');
  });

  testWidgets('no answer at all: retry', (tester) async {
    var calls = 0;
    final server = FakeFamilyServer();
    await tester.pumpWidget(
      MaterialApp(
        home: FamilyPlanScreen(
          client: FamilyPlanClient(
            transport: (body) => calls++ == 0
                ? Future.error(StateError('no network'))
                : server.as(ownerId)(body),
            userId: ownerId,
          ),
          currentUserId: () => ownerId,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text(FamilyPlanCopy.loadFailed.$1), findsOneWidget);
    await _tap(tester, _key('family-retry'));
    await _sees(tester, 'Places taken: 0 of 3');
  });

  testWidgets('another account signs in while waiting: nothing is shown', (
    tester,
  ) async {
    final server = FakeFamilyServer()..hold = Completer<void>();
    final opened = await _open(tester, server, settle: false);
    await tester.pump();
    opened.signedIn = memberId;
    server.hold!.complete();
    await tester.pumpAndSettle();
    expect(find.text(FamilyPlanCopy.accountChanged.$1), findsOneWidget);
    expect(find.text(FamilyPlanCopy.yourPlan.$1), findsNothing);
    expect(_key('family-retry'), findsNothing);
  });

  testWidgets('restore goes back to the page that can do it', (tester) async {
    final opened = await _open(tester, FakeFamilyServer());
    await _tap(tester, _key('family-restore'));
    expect(opened.exit, FamilyPlanExit.restore);
  });

  for (final (platform, refund, line) in [
    (
      TargetPlatform.iOS,
      'https://reportaproblem.apple.com/',
      CancelHelpCopy.appleOpen,
    ),
    (
      TargetPlatform.android,
      'https://support.google.com/googleplay/answer/2479637',
      CancelHelpCopy.playOpen,
    ),
  ]) {
    testWidgets('cancel and refund help: ${platform.name}', (tester) async {
      final opened = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(platform: platform),
          home: CancelHelpScreen(
            open: (uri) async {
              opened.add('$uri');
              return true;
            },
          ),
        ),
      );
      expect(find.text(line.$1), findsOneWidget);
      await _tap(tester, _key('cancel-help-manage'));
      await _tap(tester, _key('cancel-help-refund'));
      expect(opened, [contains('subscriptions'), refund]);
    });
  }

  testWidgets('the help is reached from the plan screen', (tester) async {
    await _open(tester, FakeFamilyServer());
    await _tap(tester, _key('family-cancel-help'));
    expect(find.byType(CancelHelpScreen), findsOneWidget);
  });

  group('accessibility', () {
    for (final brightness in Brightness.values) {
      testWidgets('guidelines, ${brightness.name}', (tester) async {
        final semantics = tester.ensureSemantics();
        final server = FakeFamilyServer()..seatFor('a', label: 'Ada');
        Future<void> check() async {
          await expectLater(tester, meetsGuideline(textContrastGuideline));
          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
          await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        }

        final theme = OstinatoThemes.forBrightness(brightness);
        await _open(tester, server, theme: theme);
        await check();
        await _tap(tester, _key('family-cancel-help'));
        await check();
        semantics.dispose();
      });
    }

    for (final scaler in [
      const TextScaler.linear(iosLargestText),
      const AndroidLargestText(),
    ]) {
      testWidgets('largest text, $scaler', (tester) async {
        tester.view.physicalSize = const Size(320, 568);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final server = FakeFamilyServer()..seatFor('a', label: 'Ada');
        final opened = await _open(
          tester,
          server,
          textScaler: scaler,
          theme: OstinatoThemes.accessible(
            OstinatoThemes.light,
            MediaQueryData(textScaler: scaler),
          ),
        );
        void check() {
          expect(tester.takeException(), isNull);
          expect(cutParagraphs(tester), isEmpty);
          expect(outsideButtons(tester), isEmpty);
        }

        check();
        for (final name in [
          'family-remove-seat-1',
          'family-invite',
          'family-cancel-help',
        ]) {
          await tester.scrollUntilVisible(
            _key(name),
            200,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.pumpAndSettle();
          check();
        }
        await _tap(tester, _key('family-restore'));
        expect(opened.exit, FamilyPlanExit.restore);
      });
    }
  });
}
