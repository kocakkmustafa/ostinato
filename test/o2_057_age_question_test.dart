import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:motion_account/motion_account.dart';
import 'package:ostinato/app/account_connection.dart';
import 'package:ostinato/app/account_data_directory.dart';
import 'package:ostinato/app/age_gate_store.dart';
import 'package:ostinato/app/age_question_host.dart';
import 'package:ostinato/app/app_locale.dart';
import 'package:ostinato/app/app_theme.dart';
import 'package:ostinato/app/crash_report/crash_report_restriction.dart';
import 'package:ostinato/app/membership_resume.dart';
import 'package:ostinato/app/motion_account_bootstrap.dart';
import 'package:ostinato/app/ostinato_release_policy.dart';
import 'package:ostinato/app/ownership_guarded_account_client.dart';
import 'package:ostinato/app/parental_consent/age_rules.dart';
import 'package:ostinato/app/parental_consent/consent_token_store.dart';
import 'package:ostinato/app/parental_consent/parental_consent_page.dart';
import 'package:ostinato/app/onboarding_store.dart';
import 'package:ostinato/app/under_thirteen_store.dart';
import 'package:ostinato/main.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    show AuthClientOptions, SupabaseClient;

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
    late UnderThirteenStore store;
    late File file;
    setUp(() {
      root = Directory.systemTemp.createTempSync('o2_057_');
      store = UnderThirteenStore(directory: root);
      file = File('${root.path}/ostinato.under_thirteen.v1.json');
    });
    tearDown(() => root.deleteSync(recursive: true));

    test('holds the month and nothing about the child, is no block, and the '
        'device sends no crash report', () async {
      expect((await store.read()).given, isFalse);
      expect(await deviceIsRestricted(directory: root), isFalse);
      await store.note(DateTime(2026, 12, 23, 14, 5));
      expect(
        file.readAsStringSync(),
        '{"schemaVersion":1,"answeredIn":"2026-12"}',
      );
      final kept = await store.read();
      expect(kept.given, isTrue);
      expect(kept.month, DateTime(2026, 12));
      expect(await AgeGateStore(directory: root).read(), isFalse);
      expect(await deviceIsRestricted(directory: root), isTrue);
    });

    test('damaged, of another version or cut while written: an answer without '
        'a month', () async {
      for (final bytes in [
        '{',
        '[]',
        '{"schemaVersion":2,"answeredIn":"2026-12"}',
        '{"schemaVersion":1,"answeredIn":"x"}',
        '{"schemaVersion":1}',
      ]) {
        file.writeAsStringSync(bytes);
        final kept = await store.read();
        expect(kept.given, isTrue, reason: bytes);
        expect(kept.month, isNull, reason: bytes);
      }
      file.renameSync('${file.path}.tmp');
      expect((await store.read()).given, isTrue);
      expect((await store.read()).month, isNull);
    });

    test('account deletion leaves the answer and its month', () async {
      Future<void> delete(String user) async {
        Directory('${root.path}/accounts/$user').createSync(recursive: true);
        await deleteAccountData(root, user);
      }

      await delete(aliceUuid);
      expect(file.existsSync(), isFalse, reason: 'nothing is invented');
      await store.note(DateTime(2026, 12, 23));
      await ConsentTokenStore(directory: root).readOrCreate();
      await delete(bobUuid);
      expect(await ConsentTokenStore(directory: root).started(), isFalse);
      expect((await store.read()).month, DateTime(2026, 12));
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
          supportDirectory: h.root,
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

    Widget shell(AccountConnection connection, {Key? key, bool idle = true}) =>
        AccountScope(
          key: key,
          connection: connection,
          currentUserId: connection.userId.value,
          child: MaterialApp(
            home: AgeQuestionHost(
              idle: idle,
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
        // Busy until something is in front, so the order is fixed.
        await tester.pumpWidget(shell(c, idle: false));
        await tester.tap(find.text('home'));
        await tester.pump();
        await tester.pumpWidget(shell(c));
        await settle(tester);
        await settle(tester);
        expect(find.text('lesson'), findsOneWidget);
        expect(page, findsNothing);
        tester.state<NavigatorState>(find.byType(Navigator)).pop();
        await settle(tester, asked);
      });
    });

    testWidgets('not while a practice runs inside the first page; after it', (
      tester,
    ) async {
      await withApp(tester, (h, c) async {
        h.transport.ageDeclarations = [];
        await tester.pumpWidget(shell(c, idle: false));
        await settle(tester);
        await settle(tester);
        expect(page, findsNothing);
        await tester.pumpWidget(shell(c));
        await settle(tester, asked);
      });
    });

    testWidgets('a dialog in front: asked when it has closed', (tester) async {
      await withApp(tester, (h, c) async {
        h.transport.ageDeclarations = [];
        // Busy until something is in front, so the order is fixed.
        await tester.pumpWidget(shell(c, idle: false));
        showDialog<void>(
          context: tester.element(find.text('home')),
          builder: (_) => const Text('dialog'),
        ).ignore();
        await tester.pump();
        await tester.pumpWidget(shell(c));
        await settle(tester);
        await settle(tester);
        expect(page, findsNothing);
        tester.state<NavigatorState>(find.byType(Navigator)).pop();
        await settle(tester, asked);
      });
    });

    const stated = [
      {
        'birth_year_month': '1990-01',
        'country': 'US',
        'policy_version': MotionAgePolicy.version,
      },
    ];

    testWidgets('a purchase that goes on after sign-in comes first; an age '
        'stated there is not asked again', (tester) async {
      for (final statedThere in [true, false]) {
        await withApp(tester, (h, c) async {
          h.transport.ageDeclarations = [];
          c.membershipResume!.hold(const MembershipIntent.restore());
          await tester.pumpWidget(shell(c));
          await settle(tester);
          await settle(tester);
          expect(page, findsNothing);
          // The membership page takes the pending step and closes again.
          await tester.tap(find.text('home'));
          await settle(tester);
          c.membershipResume!.take();
          if (statedThere) h.transport.ageDeclarations = stated;
          tester.state<NavigatorState>(find.byType(Navigator)).pop();
          await settle(tester, statedThere ? null : asked);
          await tester.pumpAndSettle();
          expect(asked(), !statedThere);
        });
      }
    });

    testWidgets('a stated adult age closes the open question, also from below '
        'a dialog', (tester) async {
      for (final dialog in [false, true]) {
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
          if (dialog) {
            showDialog<void>(
              context: tester.element(page),
              builder: (_) => const Text('dialog'),
            ).ignore();
            await tester.pumpAndSettle();
          }
          // What Core's page calls once it has read the stored age.
          h.transport.ageDeclarations = stated;
          shown(tester).onAgeQuestionClosed!();
          await settle(tester);
          expect(
            find.byType(MotionAccountPage, skipOffstage: false),
            findsNothing,
          );
          expect(find.text('dialog'), dialog ? findsOneWidget : findsNothing);
        });
      }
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

    // The question as a person answers it: on the page, by its own buttons.
    Future<void> choose(WidgetTester tester, int year, int month) async {
      for (final (key, label) in [
        ('motion-birth-year', '$year'),
        ('motion-birth-month', month.toString().padLeft(2, '0')),
      ]) {
        final field = find.byKey(ValueKey(key));
        await tester.ensureVisible(field);
        await tester.tap(field);
        await tester.pumpAndSettle();
        // The open menu builds only the entries it shows.
        await tester.scrollUntilVisible(
          find.text(label),
          200,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text(label).last);
        await tester.pumpAndSettle();
      }
    }

    Future<void> press(WidgetTester tester, String label) async {
      await tester.ensureVisible(find.text(label));
      await tester.pumpAndSettle();
      await tester.tap(find.text(label));
      await settle(tester);
      await settle(tester);
    }

    Map<String, Object?> row(int year, int month, String? country) => {
      'birth_year_month': '$year-${month.toString().padLeft(2, '0')}',
      'country': country,
      'policy_version': MotionAgePolicy.version,
    };

    void region(WidgetTester tester, String? country) {
      tester.platformDispatcher.localeTestValue = Locale('en', country);
      addTearDown(tester.platformDispatcher.clearLocaleTestValue);
    }

    final saveProfile = find.widgetWithText(FilledButton, 'Save profile');
    const limitedText =
        'Until you answer, some account features stay closed. You keep what '
        'you have bought, and practice on this device keeps working.';

    testWidgets('an adult answers on the page: stored once with the country, '
        'the page closes, and no later start asks', (tester) async {
      region(tester, 'NZ');
      await withApp(tester, (h, c) async {
        h.transport.ageDeclarations = [];
        await tester.pumpWidget(shell(c));
        await settle(tester, asked);
        expect(find.text(limitedText), findsOneWidget);
        await choose(tester, 1990, 5);
        // What the server holds from the answer on.
        h.transport.ageDeclarations = [row(1990, 5, 'NZ')];
        await press(tester, 'Confirm age');
        expect(h.transport.declaredAges, [
          {
            'p_birth_year_month': '1990-05',
            'p_country': 'NZ',
            'p_policy_version': MotionAgePolicy.version,
          },
        ]);
        expect(page, findsNothing);
        expect(find.text('home'), findsOneWidget);
      });
      await withApp(tester, (h, c) async {
        h.transport.ageDeclarations = [row(1990, 5, 'NZ')];
        await tester.pumpWidget(shell(c));
        await settle(tester);
        await settle(tester);
        expect(h.transport.ageReads, 1);
        expect(page, findsNothing);
      });
    });

    testWidgets('an unlisted or unknown country counts as 18: at 17 the parent '
        'is asked first; a listed country of 13 lets the same person on', (
      tester,
    ) async {
      final today = ageToday();
      final year = today.year - 18;
      // 17 on every day of this month, by the rule of the birth month.
      expect(MotionAgePolicy.ageOn(year, today.month, today), 17);
      for (final (country, needsParent) in [
        ('NZ', true),
        (null, true),
        ('US', false),
      ]) {
        region(tester, country);
        await withApp(tester, (h, c) async {
          h.transport.ageDeclarations = [];
          await tester.pumpWidget(shell(c));
          await settle(tester, asked);
          await choose(tester, year, today.month);
          h.transport.ageDeclarations = [row(year, today.month, country)];
          await press(tester, 'Confirm age');
          expect(
            h.transport.declaredAges.single['p_country'],
            country,
            reason: '$country',
          );
          expect(asked(), needsParent, reason: '$country');
          expect(
            find.text('Send approval request'),
            needsParent ? findsOneWidget : findsNothing,
          );
          // Nobody is written to before a parent's address is given.
          expect(h.transport.consentRequests, isEmpty);
        });
      }
    });

    testWidgets('under 13 at the opening, parent path off: the block of '
        'before, nothing is sent, no parent page; the account stays limited '
        'and can be deleted', (tester) async {
      var blocks = 0;
      await withApp(
        tester,
        onBlocked: () async => blocks++,
        onUnderThirteen: (_) async => fail('no note'),
        (h, c) async {
          h.transport.ageDeclarations = [];
          await tester.pumpWidget(shell(c));
          await settle(tester, asked);
          expect(shown(tester).underThirteenConsentEnabled, isFalse);
          expect(shown(tester).onUnderThirteen, isNull);
          await choose(tester, ageToday().year - 5, 1);
          await press(tester, 'Confirm age');
          expect(blocks, 1);
          expect(
            find.textContaining('This account stays limited;'),
            findsOneWidget,
          );
          expect(find.byType(ParentalConsentPage), findsNothing);
          expect(find.text('Send approval request'), findsNothing);
          expect(
            tester
                .widget<FilledButton>(
                  find.widgetWithText(FilledButton, 'Confirm age'),
                )
                .onPressed,
            isNull,
          );
          await press(tester, 'Not now');
          expect(find.text('home'), findsOneWidget);

          // Not asked again, and no other age is taken on the account page.
          final reads = h.transport.ageReads;
          await tester.pumpWidget(shell(c, key: const ValueKey(2)));
          await settle(tester);
          expect(page, findsNothing);
          expect(h.transport.ageReads, reads);
          await tester.pumpWidget(
            MaterialApp(home: Builder(builder: c.pageBuilder)),
          );
          await settle(tester);
          expect(shown(tester).ageBlocked, isTrue);
          expect(tester.widget<FilledButton>(saveProfile).onPressed, isNull);
          expect(
            tester
                .widget<TextButton>(
                  find.widgetWithText(TextButton, 'Delete Yula Lab account'),
                )
                .onPressed,
            isNotNull,
          );
          expect(blocks, 1);
          expect(h.transport.declaredAges, isEmpty);
          expect(h.transport.consentRequests, isEmpty);
          expect(h.transport.deleteCalls, 0);
          expect(tokens.token, isNull);
        },
      );
    });

    testWidgets('until the answer the shared profile stays closed, also when '
        'the page could not read the age; switched off nothing is limited', (
      tester,
    ) async {
      for (final (open, readable, saves) in [
        (true, true, false),
        (true, false, false),
        (false, true, true),
        (false, false, true),
      ]) {
        final reason = 'switch $open, readable $readable';
        await withApp(tester, question: open, (h, c) async {
          h.transport.ageDeclarations = [];
          h.transport.ageReadFails = !readable;
          await tester.pumpWidget(
            MaterialApp(home: Builder(builder: c.pageBuilder)),
          );
          await settle(tester);
          expect(
            find.text(limitedText),
            open && readable ? findsOneWidget : findsNothing,
            reason: reason,
          );
          await tester.enterText(
            find.widgetWithText(TextField, 'Display name'),
            'Name',
          );
          await tester.pump();
          // The connection is back; the page still knows nothing.
          h.transport.ageReadFails = false;
          await tester.ensureVisible(saveProfile);
          await tester.pumpAndSettle();
          await tester.tap(saveProfile, warnIfMissed: false);
          await settle(tester);
          expect(
            h.transport.profileWrites,
            saves ? hasLength(1) : isEmpty,
            reason: reason,
          );
        });
      }
    });

    testWidgets('with a stated age the shared profile is saved with the switch '
        'on; an age that cannot be read is no answer', (tester) async {
      for (final readable in [true, false]) {
        await withApp(tester, (h, c) async {
          h.transport.ageReadFails = !readable;
          await tester.pumpWidget(
            MaterialApp(home: Builder(builder: c.pageBuilder)),
          );
          await settle(tester);
          final error = await outcome(
            tester,
            () => shown(tester).account.saveDisplayName('Name'),
          );
          expect(error, readable ? isNull : isNotNull);
          expect(h.transport.profileWrites, readable ? hasLength(1) : isEmpty);
        });
      }
    });

    testWidgets('a name saved for one account is never written to another that '
        'signs in meanwhile', (tester) async {
      for (final open in [true, false]) {
        await withApp(tester, question: open, (h, c) async {
          await tester.pumpWidget(
            MaterialApp(home: Builder(builder: c.pageBuilder)),
          );
          await settle(tester);
          await outcome(tester, () async {
            final saving = shown(tester).account.saveDisplayName('Name');
            await Future.wait([
              h.replace(bobUuid, 'B-session1'),
              saving.catchError((Object _) {}),
            ]);
          });
          expect(c.userId.value, bobUuid);
          expect(
            [
              for (final write in h.transport.profileWrites)
                (write! as Map<String, dynamic>)['user_id'],
            ],
            isNot(contains(bobUuid)),
            reason: 'switch $open',
          );
        });
      }
    });

    testWidgets('a paid right is the same before the answer, with the switch '
        'on and off', (tester) async {
      for (final open in [true, false]) {
        for (final member in [true, false]) {
          await withApp(tester, question: open, (h, c) async {
            h.transport.ageDeclarations = [];
            h.transport.membershipAnswer = {
              'active': member,
              'anyActive': member,
            };
            final has = await tester.runAsync(() => c.hasPaidAccess!());
            expect(has, member, reason: 'switch $open');
            expect(h.transport.ageReads, 0, reason: 'nobody asks for an age');
          });
        }
      }
    });

    testWidgets('a start without a connection asks nothing; the first page in '
        'front again with a connection asks', (tester) async {
      await withApp(tester, (h, c) async {
        h.transport
          ..ageDeclarations = []
          ..ageReadFails = true;
        await tester.pumpWidget(shell(c));
        await settle(tester);
        await settle(tester);
        expect(page, findsNothing);
        await tester.tap(find.text('home'));
        await tester.pumpAndSettle();
        h.transport.ageReadFails = false;
        tester.state<NavigatorState>(find.byType(Navigator)).pop();
        await settle(tester, asked);
      });
    });

    testWidgets('each account is asked by itself; signed out nobody is; '
        '"Not now" leaves nothing on the device', (tester) async {
      await withApp(tester, (h, c) async {
        List<String> files() =>
            [for (final f in h.root.listSync(recursive: true)) f.path]..sort();
        h.transport.ageDeclarations = [];
        final before = files();
        await tester.pumpWidget(shell(c));
        await settle(tester, asked);
        await press(tester, 'Not now');
        expect(files(), before);

        await tester.runAsync(() => h.replace(bobUuid, 'B-session1'));
        expect(c.userId.value, bobUuid);
        await tester.pumpWidget(shell(c, key: const ValueKey(2)));
        await settle(tester, asked);
        await press(tester, 'Not now');

        await tester.runAsync(h.signOut);
        expect(c.userId.value, isNull);
        final reads = h.transport.ageReads;
        await tester.pumpWidget(shell(c, key: const ValueKey(3)));
        await settle(tester);
        await settle(tester);
        expect(page, findsNothing);
        expect(h.transport.ageReads, reads);
      });
    });

    testWidgets(
      'as the app binds it, nothing is asked and nothing is limited',
      (tester) async {
        await withApp(tester, (h, _) async {
          h.transport.ageDeclarations = [];
          // The fixture binds the account with the values of the app.
          final c = h.connection;
          expect(c.ageQuestion, isNull);
          await tester.pumpWidget(shell(c));
          await settle(tester);
          expect(page, findsNothing);
          expect(h.transport.ageReads, 0);
          await tester.pumpWidget(
            MaterialApp(home: Builder(builder: c.pageBuilder)),
          );
          await settle(tester);
          expect(shown(tester).limitUndeclaredAge, isFalse);
          expect(shown(tester).underThirteenConsentEnabled, isFalse);
          expect(find.text(limitedText), findsNothing);
        });
      },
    );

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
          expect(notes, hasLength(1), reason: 'the first month stays');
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
        UnderThirteenAnswer(month: DateTime(today.year - 1, today.month)),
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
            kept.month,
          );
          tester.state<NavigatorState>(find.byType(Navigator)).pop();
          await tester.pumpAndSettle();

          // 12 on the day of the answer, 13 since.
          final grown = _born(today.year - 14, today.month);
          final answer = await signUp(tester, grown);
          if (kept.month == null) {
            expect(answer, isA<AgeSignUpClosed>());
          } else {
            expect(answer, isNot(isA<AgeSignUpClosed>()));
          }
        });
      }
    });

    testWidgets('the parent path is switched off again: a child who answered '
        'under 13 finds no ordinary sign-up, on the page and behind it', (
      tester,
    ) async {
      final today = ageToday();
      for (final kept in [
        UnderThirteenAnswer(month: today),
        UnderThirteenAnswer(month: DateTime(today.year - 1, today.month)),
        const UnderThirteenAnswer(),
      ]) {
        await withApp(
          tester,
          question: false,
          kept: kept,
          onBlocked: () async => fail('nothing new is written'),
          (h, c) async {
            await tester.runAsync(h.runtime.account.signOut);
            await tester.pumpWidget(
              MaterialApp(home: Builder(builder: c.pageBuilder)),
            );
            await tester.pumpAndSettle();
            expect(shown(tester).ageBlocked, isTrue);
            expect(shown(tester).underThirteenConsentEnabled, isFalse);
            // Also for a page that was opened before somebody signed out.
            expect(await signUp(tester, _born(1990)), isA<AgeSignUpClosed>());
            await settle(tester);
            expect(h.transport.signUpBodies, isEmpty);
            expect(find.byType(ParentalConsentPage), findsNothing);
          },
        );
      }
    });

    testWidgets('the path switched off and nothing kept: sign-up as before', (
      tester,
    ) async {
      await withApp(tester, question: false, (h, c) async {
        await tester.runAsync(h.runtime.account.signOut);
        await tester.pumpWidget(
          MaterialApp(home: Builder(builder: c.pageBuilder)),
        );
        await tester.pumpAndSettle();
        expect(shown(tester).ageBlocked, isFalse);
        expect(
          await signUp(tester, _born(1990)),
          isNot(isA<AgeSignUpClosed>()),
        );
      });
    });

    testWidgets('an answer that could not be written is written again with the '
        'parent page', (tester) async {
      final notes = <DateTime>[];
      var full = true;
      await withApp(
        tester,
        parentPath: true,
        onUnderThirteen: (day) async {
          if (full) throw const FileSystemException('full');
          notes.add(day);
        },
        (h, c) async {
          h.transport.consentAnswer = {'status': 'none'};
          await tester.pumpWidget(
            MaterialApp(home: Builder(builder: c.pageBuilder)),
          );
          await tester.pumpAndSettle();
          shown(tester).onUnderThirteen!();
          await settle(
            tester,
            () => find.byType(ParentalConsentPage).evaluate().isNotEmpty,
          );
          expect(notes, isEmpty);
          full = false;
          tester.state<NavigatorState>(find.byType(Navigator)).pop();
          await settle(tester, () => notes.isNotEmpty);
          expect(notes, hasLength(1));
        },
      );
    });
  });

  testWidgets('never over the welcome pages', (tester) async {
    final userId = ValueNotifier<String?>('u1');
    addTearDown(userId.dispose);
    await tester.pumpWidget(
      OstinatoApp(
        store: InMemoryOnboardingStore(),
        accountConnection: AccountConnection(
          userId: userId,
          pageBuilder: (_) => const SizedBox(),
          ageQuestion: AgeQuestion(
            missing: () async => true,
            pageBuilder: (_) => const Scaffold(body: Text('AGE_QUESTION')),
          ),
        ),
      ),
    );
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('AGE_QUESTION'), findsNothing);
  });

  test('the app start reads the kept answer and binds it', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final root = Directory.systemTemp.createTempSync('o2_057_start_');
    addTearDown(() => root.deleteSync(recursive: true));
    final file = File('${root.path}/ostinato.under_thirteen.v1.json');
    final tokens = ConsentTokenStore(directory: root);
    await UnderThirteenStore(directory: root).note(DateTime(2026, 12));
    for (final (trace, kept) in [
      ('note', true),
      // The note could not be written before the restart; the parent path had
      // begun. Closed although its switch is off, and written now.
      ('wait token', true),
      // The approval has ended the token since.
      ('note of the second start', true),
      ('nothing', false),
    ]) {
      if (trace == 'wait token') {
        file.deleteSync();
        await tokens.readOrCreate();
      }
      if (trace == 'note of the second start') {
        expect(file.readAsStringSync(), '{"schemaVersion":1}');
        await tokens.clear();
      }
      if (trace == 'nothing') file.deleteSync();
      final client = SupabaseClient(
        'https://motion.example.invalid',
        'public-test-key',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
        httpClient: MockClient((_) async => http.Response('{}', 200)),
      );
      final (_, connection) = await initializeMotionAccount(
        supportDirectory: root,
        startRuntime:
            ({
              required Future<void> Function(String userId) onDeletedAccount,
              required Future<Iterable<String>> Function() localAccountIds,
              required MotionMembershipCache membershipCache,
            }) async => MotionAccountRuntime.forTesting(
              client: client,
              app: MotionApp.ostinato,
              onDeletedAccount: onDeletedAccount,
              localAccountIds: localAccountIds,
              membershipCache: membershipCache,
            ),
      );
      final page = connection.pageBuilder(_NoContext()) as dynamic;
      expect((page.child as MotionAccountPage).ageBlocked, kept, reason: trace);
      connection.disposeBinding!();
      await client.dispose();
    }
  });
}

/// The page builder only keeps the context for later.
final class _NoContext extends Fake implements BuildContext {}
