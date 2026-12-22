import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motion_account/motion_account.dart';
import 'package:ostinato/app/account_connection.dart';
import 'package:ostinato/app/account_data_directory.dart';
import 'package:ostinato/app/age_gate_store.dart';
import 'package:ostinato/app/age_question_host.dart';
import 'package:ostinato/app/app_locale.dart';
import 'package:ostinato/app/app_theme.dart';
import 'package:ostinato/app/membership_resume.dart';
import 'package:ostinato/app/motion_account_bootstrap.dart';
import 'package:ostinato/app/ostinato_release_policy.dart';
import 'package:ostinato/app/ownership_guarded_account_client.dart';
import 'package:ostinato/app/parental_consent/age_rules.dart';
import 'package:ostinato/app/parental_consent/consent_token_store.dart';
import 'package:ostinato/app/parental_consent/parental_consent_page.dart';

import 'support/account_delete_fixture.dart';

// O2-057: the age question at the opening, and what "under 13" leaves on the
// device. Both switches are off in the app; the tests open them. No network.

/// In memory; the file is tested in o2_044_age_gate_test.dart.
class _Tokens implements ConsentTokenStorage {
  String? token;

  @override
  Future<String?> read() async => token;
  @override
  Future<String> readOrCreate() async => token ??= 'a' * 43;
  @override
  Future<String> renew() async => token = 'b' * 43;
  @override
  Future<void> clear() async => token = null;
  @override
  Future<bool> started() async => token != null;
  @override
  Future<void> markDenied() async {}
  @override
  Future<bool> deniedSeen() async => false;
}

const _user = '10000000-0000-4000-8000-000000000001';

MotionAgeDeclaration _born(int year, [int month = 1]) => MotionAgeDeclaration(
  birthYear: year,
  birthMonth: month,
  countryCode: 'US',
  policyVersion: MotionAgePolicy.version,
);

void main() {
  test('both are switched off in the app', () {
    expect(ostinatoAgeQuestionAtOpening, isFalse);
    expect(ostinatoParentalConsentEnabled, isFalse);
  });

  group('turned 13 since the answer', () {
    final answered = DateTime(2026, 12, 23);
    test('only for a month that was under 13 then and is not now', () {
      bool since(int year, int month, DateTime today) =>
          turnedThirteenSince(year, month, today, answeredOn: answered);
      // Born 2013-12: 13 from January 2027 on.
      expect(since(2013, 12, DateTime(2026, 12, 31)), isFalse);
      expect(since(2013, 12, DateTime(2027)), isTrue);
      // Already 13 on the day of the answer: another age, not the same child.
      expect(since(2013, 11, DateTime(2027)), isFalse);
      expect(since(1990, 1, DateTime(2030)), isFalse);
      expect(
        turnedThirteenSince(2013, 12, DateTime(2027), answeredOn: null),
        isFalse,
      );
    });

    test('no birth month reopens sign-up in the month of the answer', () {
      for (var year = 1950; year <= 2026; year++) {
        for (var month = 1; month <= 12; month++) {
          expect(
            turnedThirteenSince(
              year,
              month,
              DateTime(2026, 12, 31),
              answeredOn: DateTime(2026, 12),
            ),
            isFalse,
          );
        }
      }
    });
  });

  group('the kept answer', () {
    late Directory root;
    late AgeGateStore store;
    late File file;
    setUp(() {
      root = Directory.systemTemp.createTempSync('o2_057_');
      store = AgeGateStore(directory: root);
      file = File('${root.path}/ostinato.age_gate.v1.json');
    });
    tearDown(() => root.deleteSync(recursive: true));

    test(
      'nothing, a block and an adult answer are no under-13 answer',
      () async {
        expect((await store.underThirteen()).given, isFalse);
        await store.markBlocked();
        expect((await store.underThirteen()).given, isFalse);
        file.writeAsStringSync('{"schemaVersion":1,"blocked":false}');
        expect((await store.underThirteen()).given, isFalse);
      },
    );

    test(
      'is no block, and holds the day and nothing about the child',
      () async {
        await store.noteUnderThirteen(DateTime(2026, 12, 23, 14, 5));
        expect(
          file.readAsStringSync(),
          '{"schemaVersion":1,"blocked":false,"underThirteen":true,'
          '"answeredOn":"2026-12-23"}',
        );
        expect(await store.read(), isFalse);
        final kept = await store.underThirteen();
        expect(kept.given, isTrue);
        expect(kept.day, DateTime(2026, 12, 23));
      },
    );

    test('a block is stronger, before and after', () async {
      await store.noteUnderThirteen(DateTime(2026, 12, 23));
      await store.markBlocked();
      expect(await store.read(), isTrue);
      await store.noteUnderThirteen(DateTime(2026, 12, 24));
      expect(await store.read(), isTrue);
    });

    test(
      'a cut write is no block; a damaged file counts as an answer',
      () async {
        File('${file.path}.note.tmp').writeAsStringSync('{"schemaV');
        expect(await store.read(), isFalse);
        file.writeAsStringSync('{');
        final kept = await store.underThirteen();
        expect(kept.given, isTrue);
        expect(kept.day, isNull);
      },
    );

    test('account deletion takes the day and leaves the answer', () async {
      await store.noteUnderThirteen(DateTime(2026, 12, 23));
      File('${file.path}.note.tmp').writeAsStringSync('{"answeredOn":"2026-');
      await ConsentTokenStore(directory: root).readOrCreate();
      Directory('${root.path}/accounts/$_user').createSync(recursive: true);
      await deleteAccountData(root, _user);
      expect(
        file.readAsStringSync(),
        '{"schemaVersion":1,"blocked":false,"underThirteen":true}',
      );
      expect(File('${file.path}.note.tmp').existsSync(), isFalse);
      expect(await ConsentTokenStore(directory: root).started(), isFalse);
      final kept = await store.underThirteen();
      expect(kept.given, isTrue);
      expect(kept.day, isNull);
    });
  });

  group('in the app', () {
    late _Tokens tokens;
    setUp(() => tokens = _Tokens());

    Future<void> withApp(
      WidgetTester tester,
      Future<void> Function(AccountDeleteFixture h, AccountConnection c) body, {
      bool question = true,
      bool parentPath = false,
      bool blocked = false,
      UnderThirteenAnswer kept = UnderThirteenAnswer.none,
      Future<void> Function()? onBlocked,
      Future<void> Function(DateTime)? onUnderThirteen,
    }) async {
      final h = (await tester.runAsync(() => AccountDeleteFixture.create()))!;
      final connection = (await tester.runAsync(
        () async => bindMotionAccountRuntime(
          h.runtime,
          deletionCoordinator: h.coordinator,
          clearLocalData: (_) async {},
          ageQuestionAtOpening: question,
          parentalConsentEnabled: parentPath,
          consentTokenStore: tokens,
          ageBlocked: blocked,
          onAgeBlocked: onBlocked,
          underThirteen: kept,
          onUnderThirteen: onUnderThirteen,
        ),
      ))!;
      try {
        await body(h, connection);
      } finally {
        await tester.pumpWidget(const SizedBox());
        await tester.runAsync(() async {
          connection.disposeBinding!();
          await h.close(runtimeAlreadyDisposed: true);
        });
      }
    }

    Future<void> settle(WidgetTester tester, [bool Function()? until]) async {
      final cap = Stopwatch()..start();
      do {
        if (cap.elapsed > const Duration(seconds: 10)) fail('not reached');
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 30)),
        );
        await tester.pump(const Duration(milliseconds: 50));
      } while (until != null && !until());
      await tester.pumpAndSettle();
    }

    Widget shell(AccountConnection connection, {Key? key}) => MaterialApp(
      key: key,
      home: AgeQuestionHost(
        connection: connection,
        userId: connection.userId.value,
        child: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.of(context).push<void>(
                MaterialPageRoute<void>(
                  builder: (_) => const Scaffold(body: Text('lesson')),
                ),
              ),
              child: const Text('home'),
            ),
          ),
        ),
      ),
    );

    final page = find.byType(MotionAccountPage);
    bool asked() => page.evaluate().isNotEmpty;
    MotionAccountPage shown(WidgetTester tester) =>
        tester.widget<MotionAccountPage>(
          find.byType(MotionAccountPage, skipOffstage: false),
        );

    Future<Object?> outcome(
      WidgetTester tester,
      Future<void> Function() call,
    ) => tester.runAsync<Object?>(() async {
      try {
        await call();
      } on Object catch (error) {
        return error;
      }
      return null;
    });

    Future<Object?> signUp(WidgetTester tester, MotionAgeDeclaration age) =>
        outcome(
          tester,
          () => shown(tester).account.signUpWithAge(
            email: 'child@example.com',
            password: 'pw-pw-pw-12',
            age: age,
          ),
        );

    testWidgets('no stated age: asked at the opening; "Not now" goes back and '
        'the question comes again at the next start only', (tester) async {
      await withApp(tester, (h, c) async {
        h.transport.ageDeclarations = [];
        await tester.pumpWidget(shell(c));
        await settle(tester, asked);
        expect(shown(tester).ageQuestionOnly, isTrue);
        expect(shown(tester).limitUndeclaredAge, isTrue);
        await tester.ensureVisible(find.text('Not now'));
        await tester.tap(find.text('Not now'));
        await tester.pumpAndSettle();
        expect(page, findsNothing);
        expect(find.text('home'), findsOneWidget);
        // The shell is built again in the same run.
        await tester.pumpWidget(shell(c, key: const ValueKey(2)));
        await settle(tester);
        expect(page, findsNothing);
      });
      await withApp(tester, (h, c) async {
        h.transport.ageDeclarations = [];
        await tester.pumpWidget(shell(c));
        await settle(tester, asked);
      });
    });

    testWidgets('a shell that is replaced while the question is open asks '
        'again', (tester) async {
      await withApp(tester, (h, c) async {
        h.transport.ageDeclarations = [];
        await tester.pumpWidget(shell(c));
        await settle(tester, asked);
        await tester.pumpWidget(shell(c, key: const ValueKey(2)));
        await settle(tester, asked);
      });
    });

    testWidgets('a stated age, offline, a blocked device, a kept answer and '
        'the switch off: nothing is shown', (tester) async {
      Future<void> quiet(
        String why, {
        bool stated = false,
        bool offline = false,
        bool blocked = false,
        bool question = true,
        UnderThirteenAnswer kept = UnderThirteenAnswer.none,
        int? reads,
      }) => withApp(tester, question: question, blocked: blocked, kept: kept, (
        h,
        c,
      ) async {
        if (!stated) h.transport.ageDeclarations = [];
        h.transport.ageReadFails = offline;
        await tester.pumpWidget(shell(c));
        await settle(tester);
        expect(page, findsNothing, reason: why);
        if (reads != null) {
          expect(h.transport.ageReads, reads, reason: why);
        }
      });
      await quiet('stated', stated: true);
      await quiet('offline', offline: true);
      await quiet('blocked', blocked: true, reads: 0);
      await quiet('kept answer', kept: const UnderThirteenAnswer(), reads: 0);
      await quiet('switched off', question: false, reads: 0);
    });

    testWidgets('never over a lesson: it waits for the first page', (
      tester,
    ) async {
      await withApp(tester, (h, c) async {
        h.transport.ageDeclarations = [];
        await tester.pumpWidget(shell(c));
        await tester.tap(find.text('home'));
        await settle(tester);
        await settle(tester);
        expect(find.text('lesson'), findsOneWidget);
        expect(page, findsNothing);
        tester.state<NavigatorState>(find.byType(Navigator)).pop();
        await settle(tester, asked);
      });
    });

    testWidgets('a purchase that goes on after sign-in comes first', (
      tester,
    ) async {
      await withApp(tester, (h, c) async {
        h.transport.ageDeclarations = [];
        c.membershipResume!.hold(const MembershipIntent.restore());
        await tester.pumpWidget(shell(c));
        await settle(tester);
        await settle(tester);
        expect(page, findsNothing);
      });
    });

    testWidgets('a stated adult age closes the question', (tester) async {
      await withApp(tester, (h, c) async {
        h.transport.ageDeclarations = [];
        await tester.pumpWidget(shell(c));
        await settle(tester, asked);
        await tester.runAsync(
          () => shown(tester).account.recordAgeDeclaration(_born(1990)),
        );
        expect(
          h.transport.declaredAges.single['p_birth_year_month'],
          '1990-01',
        );
        h.transport.ageDeclarations = [
          {
            'birth_year_month': '1990-01',
            'country': 'US',
            'policy_version': MotionAgePolicy.version,
          },
        ];
        // What the page does after the answer: it reads the stored age.
        await tester.pumpWidget(shell(c, key: const ValueKey(2)));
        await settle(tester);
        expect(page, findsNothing);
      });
    });

    testWidgets('the account page of the app is limited with the same switch', (
      tester,
    ) async {
      for (final open in [false, true]) {
        await withApp(tester, question: open, (h, c) async {
          await tester.pumpWidget(
            MaterialApp(home: Builder(builder: c.pageBuilder)),
          );
          await tester.pumpAndSettle();
          expect(shown(tester).limitUndeclaredAge, open);
          expect(shown(tester).ageQuestionOnly, isFalse);
          expect(shown(tester).onAgeQuestionClosed, isNull);
        });
      }
    });

    testWidgets('the question fits a small screen with double text in every '
        'language, and its targets are labelled and large enough', (
      tester,
    ) async {
      tester.view
        ..devicePixelRatio = 1
        ..physicalSize = const Size(320, 568);
      addTearDown(tester.view.reset);
      final semantics = tester.ensureSemantics();
      await withApp(tester, (h, c) async {
        h.transport.ageDeclarations = [];
        final questions = <String>{};
        for (final locale in appSupportedLocales) {
          await tester.pumpWidget(
            MaterialApp(
              key: ValueKey(locale),
              locale: locale,
              supportedLocales: appSupportedLocales,
              localizationsDelegates: GlobalMaterialLocalizations.delegates,
              theme: OstinatoThemes.light,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: const TextScaler.linear(2)),
                child: child!,
              ),
              home: Builder(builder: c.ageQuestion!.pageBuilder),
            ),
          );
          final later = find.byKey(const ValueKey('motion-age-later'));
          await settle(
            tester,
            () => find
                .byKey(const ValueKey('motion-age-later'), skipOffstage: false)
                .evaluate()
                .isNotEmpty,
          );
          expect(tester.takeException(), isNull, reason: '$locale');
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
          await tester.scrollUntilVisible(
            later,
            120,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: '$locale');
          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
          questions.add(
            MotionAccountLocalizations(
              locale,
            ).text(MotionAccountString.ageLimitedUntilAnswer),
          );
        }
        expect(questions, hasLength(appSupportedLocales.length));
      });
      semantics.dispose();
    });

    testWidgets('a signed-in account that answers under 13, parent path open: '
        'kept, no block, no second account', (tester) async {
      final notes = <DateTime>[];
      await withApp(
        tester,
        parentPath: true,
        onUnderThirteen: (day) async => notes.add(day),
        onBlocked: () async => fail('no block without a refusal'),
        (h, c) async {
          h.transport.ageDeclarations = [];
          await tester.pumpWidget(
            MaterialApp(home: Builder(builder: c.pageBuilder)),
          );
          await tester.pumpAndSettle();
          shown(tester).onAgeBlocked!();
          shown(tester).onAgeBlocked!();
          await settle(tester);
          expect(notes, hasLength(1), reason: 'the first day stays');
          expect(find.byType(ParentalConsentPage), findsNothing);

          // Another age for the same account: refused, and no parent page.
          expect(
            await outcome(
              tester,
              () => shown(tester).account.recordAgeDeclaration(_born(1990)),
            ),
            isA<AgeSignUpClosed>(),
          );
          await settle(tester);
          expect(h.transport.declaredAges, isEmpty);
          expect(find.byType(ParentalConsentPage), findsNothing);

          // Opened again, the page says it and keeps the fields closed.
          await tester.pumpWidget(
            MaterialApp(
              key: const ValueKey(2),
              home: Builder(builder: c.pageBuilder),
            ),
          );
          await tester.pumpAndSettle();
          expect(shown(tester).ageBlocked, isTrue);
        },
      );
    });

    testWidgets('parent path off: a signed-in under-13 answer is the block of '
        'before', (tester) async {
      var blocks = 0;
      await withApp(
        tester,
        onBlocked: () async => blocks++,
        onUnderThirteen: (_) async => fail('no note'),
        (h, c) async {
          await tester.pumpWidget(
            MaterialApp(home: Builder(builder: c.pageBuilder)),
          );
          await tester.pumpAndSettle();
          shown(tester).onAgeBlocked!();
          await settle(tester);
          expect(blocks, 1);
        },
      );
    });

    testWidgets('after the approved account, a restart or a deletion ordinary '
        'sign-up stays closed; the same child of 13 may', (tester) async {
      final today = ageToday();
      for (final kept in [
        UnderThirteenAnswer(day: DateTime(today.year - 1, today.month, 15)),
        const UnderThirteenAnswer(),
      ]) {
        // No wait token: the approved account was made, or it was deleted.
        await withApp(tester, parentPath: true, kept: kept, (h, c) async {
          h.transport.consentAnswer = {'status': 'none'};
          await tester.pumpWidget(
            MaterialApp(home: Builder(builder: c.pageBuilder)),
          );
          await tester.pumpAndSettle();
          expect(await signUp(tester, _born(1990)), isA<AgeSignUpClosed>());
          await settle(
            tester,
            () => find.byType(ParentalConsentPage).evaluate().isNotEmpty,
          );
          expect(
            tester
                .widget<ParentalConsentPage>(find.byType(ParentalConsentPage))
                .answeredOn,
            kept.day,
          );
          tester.state<NavigatorState>(find.byType(Navigator)).pop();
          await tester.pumpAndSettle();

          // 12 on the day of the answer, 13 since.
          final grown = _born(today.year - 14, today.month);
          final answer = await signUp(tester, grown);
          if (kept.day == null) {
            expect(answer, isA<AgeSignUpClosed>());
          } else {
            expect(answer, isNot(isA<AgeSignUpClosed>()));
          }
        });
      }
    });

    testWidgets('a refusal is written after the note of the same file', (
      tester,
    ) async {
      final order = <String>[];
      final slow = Completer<void>();
      await withApp(
        tester,
        parentPath: true,
        onUnderThirteen: (_) async {
          await slow.future;
          order.add('note');
        },
        onBlocked: () async => order.add('block'),
        (h, c) async {
          h.transport.consentAnswer = {'status': 'denied'};
          await tester.pumpWidget(
            MaterialApp(home: Builder(builder: c.pageBuilder)),
          );
          await tester.pumpAndSettle();
          shown(tester).onUnderThirteen!();
          // The page shows its bar while it waits: pump, never settle.
          for (var i = 0; i < 10; i++) {
            await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 20)),
            );
            await tester.pump(const Duration(milliseconds: 100));
          }
          expect(order, isEmpty);
          slow.complete();
          await settle(tester, () => order.length == 2);
          expect(order, ['note', 'block']);
        },
      );
    });
  });
}
