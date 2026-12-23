import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motion_account/motion_account.dart';
import 'package:ostinato/app/account_connection.dart';
import 'package:ostinato/app/age_gate_store.dart';
import 'package:ostinato/app/motion_account_bootstrap.dart';
import 'package:ostinato/app/ostinato_release_policy.dart';
import 'package:ostinato/app/ownership_guarded_account_client.dart';
import 'package:ostinato/app/parental_consent/age_rules.dart';
import 'package:ostinato/app/parental_consent/consent_token_store.dart';
import 'package:ostinato/app/parental_consent/parental_consent_controller.dart';
import 'package:ostinato/app/parental_consent/parental_consent_copy.dart';
import 'package:ostinato/app/parental_consent/parental_consent_page.dart';

import 'support/account_delete_fixture.dart';

// O2-044: month change, unknown country, earlier block and waiting offline.
// The parent path is switched off in the app; these tests open it with a
// stand-in server. No test reaches a network.

class _Gateway implements ParentalConsentGateway {
  MotionParentalConsent state = MotionParentalConsent.none;
  bool offline = false;
  final calls = <String>[];
  MotionAgeDeclaration? age;

  @override
  Future<MotionDeviceConsentStatus> request({
    required String deviceToken,
    required String parentEmail,
    required String locale,
  }) async {
    calls.add('request');
    if (offline) throw const SocketException('offline');
    state = MotionParentalConsent.pending;
    return MotionDeviceConsentStatus(state: state);
  }

  @override
  Future<MotionDeviceConsentStatus> status(String deviceToken) async {
    calls.add('status');
    if (offline) throw const SocketException('offline');
    return MotionDeviceConsentStatus(state: state);
  }

  @override
  Future<void> signUpUnderThirteen({
    required String email,
    required String password,
    required MotionAgeDeclaration age,
    required String deviceToken,
  }) async {
    calls.add('signUp');
    this.age = age;
  }
}

/// In memory, so page tests need no real file time.
class _Tokens implements ConsentTokenStorage {
  String? token;
  bool denied = false;
  bool unreadable = false;
  bool diskFull = false;

  @override
  Future<String?> read() async => token;
  @override
  Future<String> readOrCreate() async {
    if (diskFull) throw const FileSystemException('disk full');
    return token ??= MotionDeviceConsentToken.generate();
  }

  @override
  Future<String> renew() async => token = MotionDeviceConsentToken.generate();
  @override
  Future<void> clear() async {
    token = null;
    denied = false;
  }

  @override
  Future<bool> started() async {
    if (unreadable) throw const FileSystemException('unreadable');
    return token != null || denied;
  }

  @override
  Future<void> markDenied() async => denied = true;
  @override
  Future<bool> deniedSeen() async {
    if (unreadable) throw const FileSystemException('unreadable');
    return denied;
  }
}

MotionAgeBand _band(int year, int month, DateTime today, [String? country]) =>
    MotionAgePolicy.bandFor(
      MotionAgeDeclaration(
        birthYear: year,
        birthMonth: month,
        countryCode: country,
        policyVersion: MotionAgePolicy.version,
      ),
      today: today,
    );

void main() {
  group('month change', () {
    // A pin on Core's table, not a proof of this app's code.
    test('every country limit moves on the first day of the next month', () {
      final limits = {
        for (final e in MotionAgePolicy.rules.entries)
          e.key: e.value.consentAge,
        'ZZ': MotionAgePolicy.defaultRule.consentAge,
      };
      for (final MapEntry(key: country, value: limit) in limits.entries) {
        final before = _band(2026 - limit, 12, DateTime(2026, 12, 31), country);
        final after = _band(2026 - limit, 12, DateTime(2027), country);
        expect(
          before,
          limit == MotionAgePolicy.minimumAge
              ? MotionAgeBand.blocked
              : MotionAgeBand.parentalConsentRequired,
          reason: '$country on the last day of the birth month',
        );
        expect(
          after,
          limit == MotionAgePolicy.adultAge
              ? MotionAgeBand.adult
              : MotionAgeBand.teen,
          reason: '$country on the first day after it',
        );
      }
    });

    test('every child of the answer finds the real birth month, in every '
        'month, and nobody older fits', () {
      for (var m = 1; m <= 12; m++) {
        final today = DateTime(2027, m, 15);
        final years = parentRequestBirthYears(today);
        for (var year = 2000; year <= 2028; year++) {
          for (var month = 1; month <= 12; month++) {
            final age = MotionAgePolicy.ageOn(year, month, today);
            final born = !DateTime(year, month).isAfter(today);
            expect(
              fitsParentRequest(year, month, today),
              born && age < 13,
              reason: '$year-$month in month $m',
            );
            // The answer was given a year earlier.
            expect(
              fitsParentRequest(
                year,
                month,
                today,
                answeredOn: DateTime(2026, m, 15),
              ),
              born && age < 14,
              reason: '$year-$month in month $m, answered in 2026',
            );
            if (born && age < 18) expect(years, contains(year));
          }
        }
        expect(years.toSet(), hasLength(years.length));
      }
    });

    test('a reset clock is read as December 2026; a right clock is used', () {
      final right = DateTime(2027, 3, 4);
      expect(ageToday(now: () => right), right);
      final floor = ageToday(now: () => DateTime(1970));
      expect(floor, DateTime(2026, 12));
      expect(_band(1990, 5, floor), MotionAgeBand.adult);
      expect(_band(2020, 5, floor), MotionAgeBand.blocked);
    });
  });

  group('country', () {
    // Legal answer accepted, founder's word 2026-12-22, O1 to O3. Another age
    // in Core is another version and needs its own decision.
    test('the ages of the decided table', () {
      const decided = {
        13: 'BE EE FI GB IS LV MT NO PT SE US',
        14: 'AT BG CA CN CY ES IT KR LT',
        15: 'CZ DK FR GR SI',
        16: 'AR AU BR CH DE HR HU IE JP LI LU NL PL RO SK',
        18: 'AE ID IN MX SA TR',
      };
      expect(
        {
          for (final MapEntry(key: age, value: countries) in decided.entries)
            for (final country in countries.split(' ')) country: age,
        },
        {
          for (final MapEntry(key: country, value: rule)
              in MotionAgePolicy.rules.entries)
            country: rule.consentAge,
        },
      );
      expect(MotionAgePolicy.defaultRule.consentAge, 18);
      expect(MotionAgePolicy.minimumAge, 13);
      expect(MotionAgePolicy.adultAge, 18);
    });

    test('without a decided age table the parent path is closed', () {
      // The decision must name the table of the pinned Core.
      expect(ageRulesConfirmedVersion, MotionAgePolicy.version);
      expect(ageRulesConfirmed, isTrue);
      expect(
        ostinatoParentalConsentEnabled && !ageRulesConfirmed,
        isFalse,
        reason: 'the parent path opens only with a decided age table',
      );
    });

    // A pin on Core's table, not a proof of this app's code.
    test('unknown is never open below the default of the table', () {
      final today = DateTime(2026, 12, 22);
      final limit = MotionAgePolicy.defaultRule.consentAge;
      for (final country in [null, 'ZZ', '']) {
        expect(_band(2014, 6, today, country), MotionAgeBand.blocked);
        expect(
          _band(2026 - limit + 1, 6, today, country),
          MotionAgeBand.parentalConsentRequired,
        );
        expect(
          _band(2026 - limit, 6, today, country),
          limit < 18 ? MotionAgeBand.teen : MotionAgeBand.adult,
        );
      }
    });
  });

  group('parent page', () {
    late _Gateway gateway;
    setUp(() => gateway = _Gateway()..state = MotionParentalConsent.approved);

    Future<ParentalConsentController> open(
      WidgetTester tester, {
      required DateTime today,
      DateTime? answeredOn,
      Future<String?> Function()? store,
    }) async {
      final c = ParentalConsentController(
        gateway: gateway,
        tokenStore: _Tokens(),
        markBlocked: () async {},
        locale: 'en',
      );
      addTearDown(c.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: ParentalConsentPage(
            controller: c,
            clock: () => today,
            answeredOn: answeredOn,
            storefrontCountry: store ?? () async => null,
          ),
        ),
      );
      await tester.pumpAndSettle();
      return c;
    }

    Future<void> pick(WidgetTester tester, String field, String value) async {
      await tester.ensureVisible(find.text(field));
      await tester.tap(find.text(field));
      await tester.pumpAndSettle();
      if (find.text(value).evaluate().isEmpty) {
        await tester.scrollUntilVisible(
          find.text(value),
          80,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.pumpAndSettle();
      }
      await tester.tap(find.text(value).last);
      await tester.pumpAndSettle();
    }

    Future<void> create(WidgetTester tester) async {
      final button = find.widgetWithText(FilledButton, 'Create account');
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pumpAndSettle();
    }

    testWidgets('no month or year: says so and sends nothing', (tester) async {
      await open(tester, today: DateTime(2026, 12, 22));
      await create(tester);
      expect(
        find.text('Choose your birth month and year first.'),
        findsOneWidget,
      );
      expect(gateway.calls, isNot(contains('signUp')));
    });

    testWidgets('turned 13 long after the start: the account opens with the '
        'real month', (tester) async {
      final c = await open(
        tester,
        today: DateTime(2027, 8, 2),
        answeredOn: DateTime(2026, 12, 22),
      );
      await pick(tester, 'Birth month', '12');
      await pick(tester, 'Birth year', '2013');
      await create(tester);
      expect(c.phase, ConsentPhase.accountCreated);
      expect(gateway.age!.birthYearMonth, '2013-12');
    });

    testWidgets('13 or more on the day of the answer gets a sentence, not an '
        'account outside the approval', (tester) async {
      final c = await open(
        tester,
        today: DateTime(2027, 8, 2),
        answeredOn: DateTime(2026, 12, 22),
      );
      await pick(tester, 'Birth month', '6');
      await pick(tester, 'Birth year', '2013');
      await create(tester);
      expect(find.text(ParentalConsentCopy.checkBirthDate.$1), findsOneWidget);
      expect(c.phase, ConsentPhase.approved);
      expect(gateway.calls, isNot(contains('signUp')));
      await pick(tester, 'Birth month', '12');
      await create(tester);
      expect(find.text(ParentalConsentCopy.checkBirthDate.$1), findsNothing);
      expect(c.phase, ConsentPhase.accountCreated);
    });

    final sources = <String, (Future<String?> Function(), String, String?)>{
      'the store account wins': (() async => 'TUR', 'US', 'TR'),
      'no store answer: the device': (() async => null, 'DE', 'DE'),
      'the store fails: the device': (() async => throw 'x', 'DE', 'DE'),
      'neither is a country: unknown': (() async => '??', 'ZZ', null),
    };
    for (final MapEntry(key: name, value: (store, device, expected))
        in sources.entries) {
      testWidgets('country: $name', (tester) async {
        tester.platformDispatcher.localeTestValue = Locale('en', device);
        addTearDown(tester.platformDispatcher.clearLocaleTestValue);
        await open(tester, today: DateTime(2026, 12, 22), store: store);
        await pick(tester, 'Birth month', '5');
        await pick(tester, 'Birth year', '2018');
        await create(tester);
        expect(gateway.age, isNotNull);
        expect(gateway.age!.countryCode, expected);
      });
    }
  });

  group('earlier block', () {
    late Directory root;
    setUp(() => root = Directory.systemTemp.createTempSync('o2_044_'));
    tearDown(() => root.deleteSync(recursive: true));

    test('a block that was cut while it was written still counts', () async {
      File(
        '${root.path}/ostinato.age_gate.v1.json.tmp',
      ).writeAsStringSync('{"schemaVersion":1,"bl');
      expect(await AgeGateStore(directory: root).read(), isTrue);
    });

    test('a blocked device asks no server and makes no token', () async {
      final gateway = _Gateway()..state = MotionParentalConsent.approved;
      final tokens = ConsentTokenStore(directory: root);
      final c = ParentalConsentController(
        gateway: gateway,
        tokenStore: tokens,
        markBlocked: () async {},
        locale: 'en',
        blocked: true,
      );
      addTearDown(c.dispose);
      await c.load();
      await c.sendParentEmail('parent@example.com');
      expect(c.phase, ConsentPhase.denied);
      expect(gateway.calls, isEmpty);
      expect(await tokens.started(), isFalse);
    });

    test('blocked, and the note of the refusal is not settled: the marker is '
        'written before the note goes', () async {
      for (final unreadable in [false, true]) {
        final tokens = _Tokens()
          ..token = 'a' * 43
          ..denied = true
          ..unreadable = unreadable;
        var fail = true;
        final c = ParentalConsentController(
          gateway: _Gateway(),
          tokenStore: tokens,
          markBlocked: () async {
            if (fail) throw const FileSystemException('disk');
          },
          locale: 'en',
          blocked: true,
        );
        addTearDown(c.dispose);
        await c.load();
        expect(tokens.denied, isTrue, reason: 'kept while unwritten');
        fail = false;
        await c.refresh();
        expect(tokens.denied, isFalse);
        expect(c.phase, ConsentPhase.denied);
      }
    });

    test('a damaged or cut wait file still counts as a started path', () async {
      const name = 'ostinato.parental_consent_token.v1.json';
      final tokens = ConsentTokenStore(directory: root);
      for (final file in [name, '$name.tmp']) {
        File('${root.path}/$file').writeAsStringSync('{');
        expect(await tokens.started(), isTrue, reason: file);
        expect(await tokens.deniedSeen(), isFalse, reason: file);
        await tokens.clear();
        expect(await tokens.started(), isFalse, reason: file);
      }
    });

    test('left while the account was made: it still ends well', () async {
      final gateway = _Gateway()..state = MotionParentalConsent.approved;
      final c = ParentalConsentController(
        gateway: gateway,
        tokenStore: ConsentTokenStore(directory: root),
        markBlocked: () async {},
        locale: 'en',
      );
      await c.load();
      final making = c.createAccount(
        email: 'child@example.com',
        password: 'pw-pw-pw-12',
        age: MotionAgeDeclaration(
          birthYear: 2018,
          birthMonth: 5,
          countryCode: null,
          policyVersion: MotionAgePolicy.version,
        ),
      );
      c.dispose();
      expect(await making, isTrue);
      expect(await ConsentTokenStore(directory: root).started(), isFalse);
    });

    test(
      'a refusal whose write was cut before the rename is not lost',
      () async {
        final tokens = ConsentTokenStore(directory: root);
        await tokens.readOrCreate();
        File(
          '${root.path}/ostinato.parental_consent_token.v1.json.tmp',
        ).writeAsStringSync('{"schemaVersion":1,"denied":true,"token":"ab');
        final gateway = _Gateway();
        final c = ParentalConsentController(
          gateway: gateway,
          tokenStore: ConsentTokenStore(directory: root),
          markBlocked: AgeGateStore(directory: root).markBlocked,
          locale: 'en',
        );
        addTearDown(c.dispose);
        await c.load();
        expect(c.phase, ConsentPhase.denied);
        expect(gateway.calls, isEmpty);
        expect(await AgeGateStore(directory: root).read(), isTrue);
        expect(await tokens.started(), isFalse);
      },
    );
  });

  test('waiting offline: closed after a restart too, and approval counts only '
      'when it is read', () async {
    final root = Directory.systemTemp.createTempSync('o2_044_wait_');
    addTearDown(() => root.deleteSync(recursive: true));
    final gateway = _Gateway();
    ParentalConsentController controller() {
      final c = ParentalConsentController(
        gateway: gateway,
        tokenStore: ConsentTokenStore(directory: root),
        markBlocked: () async => fail('no block while waiting'),
        locale: 'en',
      );
      addTearDown(c.dispose);
      return c;
    }

    Future<bool> create(ParentalConsentController c) => c.createAccount(
      email: 'child@example.com',
      password: 'pw-pw-pw-12',
      age: MotionAgeDeclaration(
        birthYear: 2018,
        birthMonth: 5,
        countryCode: null,
        policyVersion: MotionAgePolicy.version,
      ),
    );

    final first = controller();
    await first.load();
    await first.sendParentEmail('parent@example.com');
    expect(first.phase, ConsentPhase.pending);
    final token = await ConsentTokenStore(directory: root).read();

    gateway
      ..offline = true
      ..state = MotionParentalConsent.approved;
    final restarted = controller();
    await restarted.load();
    expect(restarted.phase, ConsentPhase.unavailable);
    expect(await create(restarted), isFalse);
    expect(await ConsentTokenStore(directory: root).started(), isTrue);

    gateway.offline = false;
    await restarted.refresh();
    expect(restarted.phase, ConsentPhase.approved);
    expect(await ConsentTokenStore(directory: root).read(), token);

    // Seen as approved, then offline before the account: still closed.
    gateway.offline = true;
    expect(await create(restarted), isFalse);
    expect(gateway.calls, isNot(contains('signUp')));

    gateway.offline = false;
    await restarted.refresh();
    expect(await create(restarted), isTrue);
    expect(await ConsentTokenStore(directory: root).started(), isFalse);
  });

  group('account page: another age does not reopen sign-up', () {
    late _Tokens tokens;
    setUp(() => tokens = _Tokens());

    Future<void> withPage(
      WidgetTester tester,
      Future<void> Function(AccountDeleteFixture h) body, {
      bool open = true,
      bool blocked = false,
      Future<void> Function()? onBlocked,
    }) async {
      final h = (await tester.runAsync(() => AccountDeleteFixture.create()))!;
      final AccountConnection connection = (await tester.runAsync(
        () async => bindMotionAccountRuntime(
          h.runtime,
          deletionCoordinator: h.coordinator,
          clearLocalData: (_) async {},
          parentalConsentEnabled: open,
          consentTokenStore: tokens,
          ageBlocked: blocked,
          onAgeBlocked: onBlocked,
        ),
      ))!;
      try {
        await tester.pumpWidget(
          MaterialApp(home: Builder(builder: connection.pageBuilder)),
        );
        await tester.pumpAndSettle();
        await body(h);
      } finally {
        await tester.pumpWidget(const SizedBox());
        await tester.runAsync(() async {
          connection.disposeBinding!();
          await h.close(runtimeAlreadyDisposed: true);
        });
      }
    }

    MotionAccountPage page(WidgetTester tester) =>
        tester.widget<MotionAccountPage>(
          find.byType(MotionAccountPage, skipOffstage: false),
        );

    const adult = MotionAgeDeclaration(
      birthYear: 1990,
      birthMonth: 1,
      countryCode: 'US',
      policyVersion: MotionAgePolicy.version,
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

    /// What the page does for an older age than the first answer.
    Future<Object?> signUpAsAdult(
      WidgetTester tester, [
      MotionAccountClient? account,
    ]) => outcome(
      tester,
      () => (account ?? page(tester).account).signUpWithAge(
        email: 'child@example.com',
        password: 'pw-pw-pw-12',
        age: adult,
      ),
    );

    Future<void> settle(WidgetTester tester, bool Function() until) async {
      final cap = Stopwatch()..start();
      while (!until()) {
        if (cap.elapsed > const Duration(seconds: 10)) fail('not reached');
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump(const Duration(milliseconds: 50));
      }
      await tester.pumpAndSettle();
    }

    testWidgets('waiting: refused, and the parent page opens instead', (
      tester,
    ) async {
      await tokens.readOrCreate();
      await withPage(tester, (h) async {
        h.transport.consentAnswer = {'status': 'pending'};
        expect(await signUpAsAdult(tester), isA<AgeSignUpClosed>());
        expect(h.transport.signUpBodies, isEmpty);
        await settle(
          tester,
          () => find.byType(ParentalConsentPage).evaluate().isNotEmpty,
        );
        final parent = tester.widget<ParentalConsentPage>(
          find.byType(ParentalConsentPage),
        );
        expect(parent.clock, same(ageToday));
      });
    });

    testWidgets('disk full: the answer still counts, also for the later age '
        'question of a signed-in account', (tester) async {
      tokens.diskFull = true;
      await withPage(tester, (h) async {
        page(tester).onUnderThirteen!();
        await settle(
          tester,
          () => find
              .text(ParentalConsentCopy.unavailable.$1)
              .evaluate()
              .isNotEmpty,
        );
        tester.state<NavigatorState>(find.byType(Navigator)).pop();
        await tester.pumpAndSettle();
        expect(await tokens.started(), isFalse);
        expect(await signUpAsAdult(tester), isA<AgeSignUpClosed>());
        expect(
          await outcome(
            tester,
            () => page(tester).account.recordAgeDeclaration(adult),
          ),
          isA<AgeSignUpClosed>(),
        );
        expect(h.transport.signUpBodies, isEmpty);
      });
    });

    testWidgets('the wait note cannot be read: closed', (tester) async {
      tokens.unreadable = true;
      await withPage(tester, (h) async {
        expect(await signUpAsAdult(tester), isA<AgeSignUpClosed>());
        expect(h.transport.signUpBodies, isEmpty);
      });
    });

    testWidgets('nothing started: sign-up is not held back', (tester) async {
      await withPage(tester, (h) async {
        // Exactly what Core's own client does here.
        final core = await signUpAsAdult(tester, h.runtime.account);
        expect('${await signUpAsAdult(tester)}', '$core');
        expect(core, isNot(isA<AgeSignUpClosed>()));
        await tester.pump();
        expect(find.byType(ParentalConsentPage), findsNothing);
        expect(page(tester).clock, same(ageToday));
      });
    });

    testWidgets('refused while the account page is open below: it closes', (
      tester,
    ) async {
      var written = 0;
      await withPage(tester, onBlocked: () async => written++, (h) async {
        expect(page(tester).ageBlocked, isFalse);
        h.transport.consentAnswer = {'status': 'denied'};
        page(tester).onUnderThirteen!();
        await settle(
          tester,
          () => find.text(ParentalConsentCopy.denied.$1).evaluate().isNotEmpty,
        );
        tester.state<NavigatorState>(find.byType(Navigator)).pop();
        await tester.pumpAndSettle();
        expect(written, 1);
        expect(page(tester).ageBlocked, isTrue);
        expect(await signUpAsAdult(tester), isA<AgeSignUpClosed>());
        expect(h.transport.signUpBodies, isEmpty);
      });
    });

    testWidgets('blocked before the parent path existed: it stays, without a '
        'request', (tester) async {
      await withPage(tester, blocked: true, (h) async {
        expect(page(tester).ageBlocked, isTrue);
        page(tester).onUnderThirteen!();
        await settle(
          tester,
          () => find.text(ParentalConsentCopy.denied.$1).evaluate().isNotEmpty,
        );
        expect(h.transport.consentRequests, isEmpty);
        expect(tokens.token, isNull);
      });
    });

    testWidgets('switched off: a left wait note changes nothing', (
      tester,
    ) async {
      await tokens.readOrCreate();
      await withPage(tester, open: false, (h) async {
        final core = await signUpAsAdult(tester, h.runtime.account);
        expect('${await signUpAsAdult(tester)}', '$core');
        expect(find.byType(ParentalConsentPage), findsNothing);
        expect(page(tester).clock, same(ageToday), reason: 'reset clock');
      });
    });
  });
}
