// O2-059: the purchase panel says the truth in every state: the two real
// durations, a price that is missing, slow or in two currencies, a cancel, a
// refund, a purchase that waits for approval, the age question before and after
// the payment, and a membership that could not be checked.
import 'dart:async';
import 'dart:io' show FileSystemException;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motion_account/motion_account.dart';
import 'package:motion_entitlements/motion_entitlements.dart';
import 'package:ostinato/app/app_locale.dart';
import 'package:ostinato/app/app_translation_catalog.dart';
import 'package:ostinato/app/membership_copy.dart';
import 'package:ostinato/app/membership_purchase_hub.dart';
import 'package:ostinato/app/membership_resume.dart';
import 'package:ostinato/app/ostinato_membership_page.dart';
import 'package:ostinato/app/pending_purchase_store.dart';
import 'package:ostinato/app/ui_copy.dart';
import 'package:ostinato/app/usage_events/usage_moment.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    show AuthChangeEvent, AuthRetryableFetchException;

import 'support/localized_widget_ready.dart';
import 'support/o2_059_rig.dart';

const _pending = Key('ostinato-membership-pending');
const _ageSentence = Key('ostinato-membership-age-first');
const _ageButton = Key('ostinato-membership-age-first-button');

const _yearly = MembershipIntent.purchase(productId: yearly, planId: 'yearly');

class _Panel {
  _Panel(this.t, this.account, this.store, this.server, this.check, this.hub);

  final WidgetTester t;
  final FakeAccount account;
  final FakeStore store;
  final FakeServer server;
  final FakeCheck check;
  final MembershipPurchaseHub hub;

  /// The hub lives since launch, as in the app; [open] shows the page.
  static Future<_Panel> make(
    WidgetTester t, {
    bool signedIn = true,
    void Function(_Panel)? before,
    PendingPurchaseStore? pendingStore,
  }) async {
    t.view.physicalSize = const Size(390, 6000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final client = await clientFor(signedIn ? alice : null);
    final account = FakeAccount(client);
    final store = FakeStore();
    final server = FakeServer();
    final check = FakeCheck();
    final hub = MembershipPurchaseHub(
      account: account,
      store: store,
      server: server,
      purchaseCheck: check,
      pendingStore: pendingStore,
    )..start();
    final panel = _Panel(t, account, store, server, check, hub);
    before?.call(panel);
    await t.pump();
    addTearDown(() async {
      await t.pumpWidget(const SizedBox());
      hub.dispose();
      unawaited(client.dispose());
      unawaited(store.controller.close());
    });
    return panel;
  }

  Future<void> open({
    String tag = 'en',
    double textScale = 1,
    MembershipResume? resume,
  }) => t.pumpWidget(
    MaterialApp(
      key: UniqueKey(),
      theme: ThemeData(platform: TargetPlatform.iOS),
      locale: ostinatoSupportedLocales.firstWhere(
        (l) => canonicalLanguageTag(l) == tag,
      ),
      supportedLocales: appSupportedLocales,
      localizationsDelegates: appLocalizationsDelegates,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: OstinatoMembershipPage(
        account: account,
        purchaseHub: hub,
        resume: resume,
        accountPageBuilder: _accountPage,
      ),
    ),
  );

  /// Stating the age here is what the server waits for.
  Widget _accountPage(BuildContext context) => Scaffold(
    appBar: AppBar(),
    body: TextButton(
      key: const Key('fake-declare'),
      onPressed: () {
        account.age = declared;
        check.answer = NewPurchasePermission.allowed;
        if (server.answer == Answer.ageRequired) {
          server.answer = Answer.active;
        }
        Navigator.of(context).pop();
      },
      child: const Text('account page'),
    ),
  );

  Future<void> deliver(StorePurchaseUpdate update) async {
    store.controller.add(update);
    await t.pumpAndSettle();
  }

  String core(MotionAccountString key) => MotionAccountLocalizations.of(
    t.element(find.byType(OstinatoMembershipPage)),
  ).text(key);

  Finder get choose => find.widgetWithText(FilledButton, 'Choose');
  bool get canChoose =>
      choose.evaluate().isNotEmpty &&
      t.widgetList<FilledButton>(choose).every((b) => b.onPressed != null);
  bool get canRestore =>
      t
          .widget<OutlinedButton>(
            find.widgetWithText(OutlinedButton, 'Restore purchases'),
          )
          .onPressed !=
      null;

  Future<void> tap(Finder f) async {
    await t.tap(f);
    await t.pumpAndSettle();
  }

  Future<void> refresh() => tap(find.text(core(_refreshKey)));
  static const _refreshKey = MotionAccountString.refreshStatus;
}

/// The mark of an earlier run of the app; the file has its own test.
class _Kept implements PendingPurchaseStore {
  final gate = Completer<bool>();

  @override
  Future<bool> waits(String accountUserId) => gate.future;
  @override
  Future<void> note(String accountUserId) async {}
  @override
  Future<void> clear(String accountUserId) async {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(prepareRootTranslations);

  testWidgets('O2-131: a plan chosen on the page counts as started; a member '
      'who restores brings nothing back', (t) async {
    final noted = <UsageMoment>[];
    usageListener = noted.add;
    addTearDown(() => usageListener = null);
    final p = await _Panel.make(t);
    await p.open();
    await t.pumpAndSettle();
    p.store.held = [event(StorePurchaseKind.restored)];
    await t.tap(p.choose.last);
    await t.pump();
    expect(noted, isEmpty);
    p.account.active = true;
    await p.deliver(event(StorePurchaseKind.purchased));
    expect(noted, [UsageMoment.subscriptionStarted]);
    await p.tap(find.text('Restore purchases'));
    expect(p.store.restores, 1);
    expect(noted, hasLength(1));
  });

  testWidgets('O2-131: "Restore purchases" on the page counts for somebody '
      'who was no member', (t) async {
    final noted = <UsageMoment>[];
    usageListener = noted.add;
    addTearDown(() => usageListener = null);
    final p = await _Panel.make(t);
    await p.open();
    await t.pumpAndSettle();
    p.store.held = [event(StorePurchaseKind.restored)];
    await p.tap(find.text('Restore purchases'));
    expect(noted, [UsageMoment.restored]);
  });

  group('prices', () {
    testWidgets('both durations with the prices of the store; each one buys '
        'its own plan', (t) async {
      final p = await _Panel.make(t);
      await p.open();
      await t.pumpAndSettle();
      expect(find.text('₺149,99'), findsOneWidget);
      expect(find.text('₺999,99'), findsOneWidget);
      expect(p.choose, findsNWidgets(2));
      await t.tap(p.choose.last);
      await t.pump();
      expect(p.store.bought.single.planId, 'yearly');
      expect(p.check.asked, 1);
    });

    testWidgets('one price missing: that plan is not sold', (t) async {
      final p = await _Panel.make(
        t,
        before: (p) =>
            p.store.plans = [plan('monthly', ''), plan('yearly', '₺999,99')],
      );
      await p.open();
      await t.pumpAndSettle();
      expect(p.choose, findsOneWidget);
      expect(find.text('₺999,99'), findsOneWidget);
    });

    testWidgets('no price at all, or two currencies: nothing is sold, asking '
        'again brings the plans', (t) async {
      for (final wrong in [
        <StoreProductRef>[],
        [plan('monthly', ''), plan('yearly', '')],
        [plan('monthly', '₺149,99'), plan('yearly', r'$39.99')],
      ]) {
        final p = await _Panel.make(t);
        final right = p.store.plans;
        p.store.plans = wrong;
        await p.open();
        await t.pumpAndSettle();
        expect(p.choose, findsNothing);
        expect(
          find.text(p.core(MotionAccountString.storeMembershipsUnavailable)),
          findsOneWidget,
        );
        expect(p.canRestore, isTrue);
        p.store.plans = right;
        await p.refresh();
        expect(p.choose, findsNWidgets(2));
      }
    });

    for (final signedIn in [true, false]) {
      testWidgets('slow store (${signedIn ? 'signed in' : 'signed out'}): the '
          'page stops waiting, a late price changes nothing', (t) async {
        final p = await _Panel.make(t, signedIn: signedIn);
        p.store.priceGate = Completer<void>();
        await p.open();
        await t.pump();
        await t.pump(const Duration(seconds: 14));
        expect(p.canRestore, isFalse);
        await t.pump(const Duration(seconds: 2));
        await t.pump();
        expect(p.canRestore, isTrue);
        expect(p.choose, findsNothing);
        expect(
          find.text(p.core(MotionAccountString.membershipDetailsUnavailable)),
          findsOneWidget,
        );
        p.store.priceGate!.complete();
        await t.pumpAndSettle();
        expect(p.choose, findsNothing);
        p.store.priceGate = null;
        await p.refresh();
        expect(p.choose, findsNWidgets(2));
      });
    }

    testWidgets('the store fails: said, nothing is sold', (t) async {
      final p = await _Panel.make(
        t,
        before: (p) => p.store.priceError = StateError('store'),
      );
      await p.open();
      await t.pumpAndSettle();
      expect(p.choose, findsNothing);
      expect(
        find.text(p.core(MotionAccountString.membershipDetailsUnavailable)),
        findsOneWidget,
      );
    });

    testWidgets('the trial is what the store says, of any length', (t) async {
      for (final (period, days) in [('P7D', 7), ('P30D', 30), (null, null)]) {
        final p = await _Panel.make(
          t,
          before: (p) => p.store.plans = [
            plan('monthly', '₺149,99'),
            plan('yearly', '₺999,99', trial: period),
          ],
        );
        await p.open();
        await t.pumpAndSettle();
        final terms = find.text(p.core(MotionAccountString.trialRenewTerms));
        if (days == null) {
          expect(find.text('₺999,99'), findsOneWidget);
          expect(terms, findsNothing);
        } else {
          final line = MotionAccountLocalizations.of(
            t.element(find.byType(OstinatoMembershipPage)),
          ).trialThenPrice(yearly: true, days: days, price: '₺999,99');
          expect(find.text(line), findsOneWidget);
          expect(terms, findsOneWidget);
        }
        expect(find.text('₺149,99'), findsOneWidget);
      }
    });
  });

  group('the store answers', () {
    testWidgets('cancel: said, nothing opened, the plans work again', (
      t,
    ) async {
      final p = await _Panel.make(t);
      await p.open();
      await t.pumpAndSettle();
      await t.tap(p.choose.first);
      await t.pump();
      expect(p.canChoose, isFalse);
      await p.deliver(event(StorePurchaseKind.canceled));
      expect(
        find.text(p.core(MotionAccountString.purchaseCanceled)),
        findsOneWidget,
      );
      expect(p.canChoose, isTrue);
      expect(p.server.asked, isEmpty);
    });

    testWidgets('refunded or over: said as such, not as "not verified"', (
      t,
    ) async {
      final p = await _Panel.make(t);
      p.server.answer = Answer.ended;
      await p.open();
      await t.pumpAndSettle();
      await p.deliver(event(StorePurchaseKind.purchased));
      expect(find.text(MembershipCopy.purchaseEnded.$1), findsOneWidget);
      expect(
        find.text(p.core(MotionAccountString.purchaseNotVerified)),
        findsNothing,
      );
      expect(p.store.completed, ['local-1']);
      expect(p.canChoose, isTrue);
    });

    testWidgets('a refund takes the membership off an open page', (t) async {
      final p = await _Panel.make(t, before: (p) => p.account.active = true);
      await p.open();
      await t.pumpAndSettle();
      final active = find.text(
        p.core(MotionAccountString.yourMembershipActive),
      );
      expect(active, findsOneWidget);
      p.account.active = false;
      p.server.answer = Answer.ended;
      await p.deliver(event(StorePurchaseKind.purchased));
      expect(active, findsNothing);
      expect(find.text(MembershipCopy.purchaseEnded.$1), findsOneWidget);
      expect(p.choose, findsNWidgets(2));
    });

    testWidgets('the clock of the phone is behind: a member, not "over" or '
        '"not verified"', (t) async {
      final p = await _Panel.make(t);
      await p.open();
      await t.pumpAndSettle();
      p.server.verifiedAt = DateTime.utc(2099);
      p.account.active = true;
      await p.deliver(event(StorePurchaseKind.purchased));
      expect(find.text(MembershipCopy.purchaseEnded.$1), findsNothing);
      expect(
        find.text(p.core(MotionAccountString.yourMembershipActive)),
        findsOneWidget,
      );
    });

    testWidgets('an old purchase that is over says nothing to a member', (
      t,
    ) async {
      final p = await _Panel.make(t, before: (p) => p.account.active = true);
      p.server.answer = Answer.ended;
      p.store.held = [event(StorePurchaseKind.restored)];
      await p.open();
      await t.pumpAndSettle();
      await p.tap(find.text('Restore purchases'));
      expect(find.text(MembershipCopy.purchaseEnded.$1), findsNothing);
      expect(
        find.text(p.core(MotionAccountString.yourMembershipActive)),
        findsOneWidget,
      );
    });

    testWidgets('"Refresh status" asks the server, not a remembered '
        'answer', (t) async {
      final p = await _Panel.make(t);
      await p.open();
      await t.pumpAndSettle();
      expect(p.account.refreshed, 0);
      p.account.active = true;
      await p.refresh();
      expect(p.account.refreshed, 1);
      expect(p.choose, findsNothing);
    });
  });

  testWidgets('the store fails: said, and only the person starts another '
      'payment', (t) async {
    final p = await _Panel.make(t);
    await p.open();
    await t.pumpAndSettle();
    p.store.buyError = StateError('the store did not open');
    await p.tap(p.choose.first);
    expect(
      find.text(p.core(MotionAccountString.purchaseStartFailed)),
      findsOneWidget,
    );
    expect(p.store.bought, hasLength(1));

    p.store.buyError = null;
    await p.hub.catchUp(force: true);
    await p.refresh();
    await t.pump(const Duration(hours: 2));
    await p.open();
    await t.pumpAndSettle();
    expect(p.store.bought, hasLength(1), reason: 'O2-105: never by itself');

    await t.tap(p.choose.first);
    await t.pump();
    expect(p.store.bought, hasLength(2));
  });

  group('approval', () {
    testWidgets('pending: said, no second purchase, the rest of the page '
        'works; approved later: open', (t) async {
      final p = await _Panel.make(t);
      await p.open();
      await t.pumpAndSettle();
      await t.tap(p.choose.first);
      await t.pump();
      await p.deliver(event(StorePurchaseKind.pending));
      expect(find.byKey(_pending), findsOneWidget);
      expect(p.canChoose, isFalse);
      expect(p.canRestore, isTrue);
      expect(p.server.asked, isEmpty);

      p.account.active = true;
      await p.deliver(event(StorePurchaseKind.purchased));
      expect(find.byKey(_pending), findsNothing);
      expect(
        find.text(p.core(MotionAccountString.yourMembershipActive)),
        findsOneWidget,
      );
      expect(p.store.bought, hasLength(1));
      expect(p.store.completed, ['local-1']);
    });

    testWidgets('a page opened later still says it; after "Refresh status" the '
        'person may choose again (a parent can say no)', (t) async {
      final p = await _Panel.make(
        t,
        before: (p) => p.store.controller.add(event(StorePurchaseKind.pending)),
      );
      await p.open();
      await t.pumpAndSettle();
      expect(find.byKey(_pending), findsOneWidget);
      expect(p.canChoose, isFalse);
      await p.refresh();
      expect(find.byKey(_pending), findsOneWidget);
      expect(p.canChoose, isTrue);
    });

    for (final readable in [true, false]) {
      testWidgets('it waited when the app was closed (${readable ? '' : 'not '}'
          'readable): no plan before that is known, then no second purchase '
          'until "Refresh status"', (t) async {
        final kept = _Kept();
        final p = await _Panel.make(t, pendingStore: kept);
        await p.open();
        await t.pump();
        await t.pump();
        expect(p.canChoose, isFalse);
        expect(p.store.fetches, 0);
        readable
            ? kept.gate.complete(true)
            : kept.gate.completeError(const FileSystemException('disk'));
        await t.pumpAndSettle();
        expect(find.byKey(_pending), findsOneWidget);
        expect(p.choose, findsNWidgets(2));
        expect(p.canChoose, isFalse);
        expect(p.canRestore, isTrue);
        await p.refresh();
        expect(p.canChoose, isTrue);
      });
    }

    testWidgets('approved while the page was closed: the next page shows the '
        'membership', (t) async {
      final p = await _Panel.make(t);
      p.store.controller.add(event(StorePurchaseKind.pending));
      await t.pump();
      p.account.active = true;
      p.store.controller.add(event(StorePurchaseKind.purchased));
      await t.pump();
      await p.open();
      await t.pumpAndSettle();
      expect(find.byKey(_pending), findsNothing);
      expect(
        find.text(p.core(MotionAccountString.yourMembershipActive)),
        findsOneWidget,
      );
    });
  });

  group('the age', () {
    testWidgets('asked before the payment: nothing is paid, and the chosen '
        'plan goes on once it is stated', (t) async {
      final p = await _Panel.make(t);
      p.check.answer = NewPurchasePermission.ageRequired;
      await p.open();
      await t.pumpAndSettle();
      await p.tap(p.choose.last);
      expect(p.store.bought, isEmpty);
      expect(find.text(MembershipCopy.ageFirst.$1), findsOneWidget);
      await p.tap(find.byKey(_ageButton));
      await t.tap(find.byKey(const Key('fake-declare')));
      // The payment that follows leaves the page waiting for the store.
      for (var i = 0; i < 6; i++) {
        await t.pump(const Duration(milliseconds: 200));
      }
      expect(p.store.bought.single.planId, 'yearly');
    });

    testWidgets('nobody can say: nothing is paid, said, and it can be tried '
        'again', (t) async {
      final p = await _Panel.make(t);
      p.check.answer = NewPurchasePermission.unknown;
      await p.open();
      await t.pumpAndSettle();
      await p.tap(p.choose.first);
      expect(p.store.bought, isEmpty);
      expect(
        find.text(p.core(MotionAccountString.purchaseStartFailed)),
        findsOneWidget,
      );
      p.check.answer = NewPurchasePermission.allowed;
      await t.tap(p.choose.first);
      await t.pump();
      expect(p.store.bought, hasLength(1));
    });

    testWidgets('refused after the payment: kept, the page asks for the age, '
        'then it opens without a second payment', (t) async {
      final p = await _Panel.make(t);
      p.account.age = undeclared;
      p.server.answer = Answer.ageRequired;
      p.store.controller.add(event(StorePurchaseKind.purchased));
      await t.pump();
      // The page is opened after the refusal; the plans are not shown.
      await p.open();
      await t.pumpAndSettle();
      expect(find.text(MembershipCopy.purchaseNeedsAge.$1), findsOneWidget);
      expect(p.choose, findsNothing);
      expect(p.store.completed, isEmpty);

      await p.tap(find.byKey(_ageButton));
      p.account.active = true;
      await p.tap(find.byKey(const Key('fake-declare')));
      expect(find.byKey(_ageSentence), findsNothing);
      expect(p.store.completed, ['local-1']);
      expect(p.store.bought, isEmpty);
      expect(
        find.text(p.core(MotionAccountString.yourMembershipActive)),
        findsOneWidget,
      );
    });

    testWidgets('refused while the page is open', (t) async {
      final p = await _Panel.make(t);
      await p.open();
      await t.pumpAndSettle();
      p.server.answer = Answer.ageRequired;
      await p.deliver(event(StorePurchaseKind.purchased));
      expect(find.text(MembershipCopy.purchaseNeedsAge.$1), findsOneWidget);
      expect(p.choose, findsNothing);
    });

    testWidgets('something paid for is not settled: "Choose" sends it, it '
        'does not pay again', (t) async {
      final p = await _Panel.make(t);
      await p.open();
      await t.pumpAndSettle();
      p.server.answer = Answer.offline;
      await p.deliver(event(StorePurchaseKind.purchased));
      final unavailable = find.text(
        p.core(MotionAccountString.verificationUnavailable),
      );
      expect(unavailable, findsOneWidget);
      await p.tap(p.choose.first);
      expect(p.store.bought, isEmpty);
      expect(unavailable, findsOneWidget);

      p.server.answer = Answer.active;
      p.account.active = true;
      await p.tap(p.choose.first);
      expect(p.store.bought, isEmpty);
      expect(p.store.completed, ['local-1']);
      expect(p.choose, findsNothing);
    });
  });

  group('never a second payment', () {
    testWidgets('"Choose" while the first purchase is still being '
        'checked', (t) async {
      final p = await _Panel.make(t);
      await p.open();
      await t.pumpAndSettle();
      p.server.gate = Completer<void>();
      p.store.controller.add(event(StorePurchaseKind.purchased));
      await t.pump();
      await t.tap(p.choose.last);
      await t.pump();
      expect(p.store.bought, isEmpty);
      p.account.active = true;
      p.server.gate!.complete();
      await t.pumpAndSettle();
      expect(p.store.bought, isEmpty);
      expect(p.server.asked, hasLength(1));
      expect(
        find.text(p.core(MotionAccountString.yourMembershipActive)),
        findsOneWidget,
      );
    });

    testWidgets('a purchase opens the membership between the last question '
        'and the payment', (t) async {
      final p = await _Panel.make(t);
      await p.open();
      await t.pumpAndSettle();
      final gate = p.check.gate = Completer<void>();
      await t.tap(p.choose.last);
      await t.pump();
      p.store.controller.add(event(StorePurchaseKind.purchased));
      await t.pump();
      gate.complete();
      await t.pumpAndSettle();
      expect(p.check.asked, 1);
      expect(p.store.bought, isEmpty);
      expect(p.canRestore, isTrue);
      expect(
        find.text(p.core(MotionAccountString.yourMembershipActive)),
        findsOneWidget,
      );
    });

    testWidgets('a store that never answers "Restore purchases" does not '
        'lock the page', (t) async {
      final p = await _Panel.make(t);
      await p.open();
      await t.pumpAndSettle();
      p.store.restoreGate = Completer<void>();
      await t.tap(find.text('Restore purchases'));
      await t.pump(const Duration(seconds: 119));
      expect(p.canRestore, isFalse);
      await t.pump(const Duration(seconds: 2));
      await t.pump();
      expect(p.canRestore, isTrue);
      expect(
        find.text(p.core(MotionAccountString.restoreFailed)),
        findsOneWidget,
      );
    });

    for (final (answer, said) in [
      (Answer.conflict, MembershipCopy.accountConflict.$1),
      (Answer.ended, MembershipCopy.purchaseEnded.$1),
      (Answer.refused, null),
    ]) {
      testWidgets('the kept purchase is settled as "${answer.name}": the tap '
          'ends there and says it; the next tap may buy', (t) async {
        final p = await _Panel.make(t);
        await p.open();
        await t.pumpAndSettle();
        p.server.answer = Answer.offline;
        await p.deliver(event(StorePurchaseKind.purchased));
        p.server.answer = answer;
        await p.tap(p.choose.first);
        expect(p.store.bought, isEmpty);
        expect(
          find.text(
            said ?? p.core(MotionAccountString.verificationUnavailable),
          ),
          findsOneWidget,
        );
        // O2-116: whoever cannot use that other account finds help right here.
        final help = find.byKey(const Key('settings-help-feedback'));
        expect(help, answer == Answer.conflict ? findsOneWidget : findsNothing);
        if (answer == Answer.conflict) {
          expect(
            t.getTopLeft(help).dy,
            greaterThan(t.getBottomLeft(find.text(said!)).dy),
          );
          expect(
            t.getTopLeft(help).dy,
            lessThan(t.getTopLeft(p.choose.first).dy),
          );
        }
        expect(p.canChoose, isTrue);
        await t.tap(p.choose.first);
        await t.pump();
        expect(p.store.bought, hasLength(1));
      });
    }

    testWidgets('the store names a waiting purchase again: a hold the person '
        'lifted stays lifted', (t) async {
      final p = await _Panel.make(t);
      await p.open();
      await t.pumpAndSettle();
      await p.deliver(event(StorePurchaseKind.pending));
      expect(p.canChoose, isFalse);
      await p.refresh();
      await p.deliver(event(StorePurchaseKind.pending));
      expect(p.canChoose, isTrue);
      expect(find.byKey(_pending), findsOneWidget);
      await t.tap(p.choose.first);
      await t.pump();
      await p.deliver(event(StorePurchaseKind.pending));
      expect(p.canChoose, isFalse, reason: 'a new purchase waits');
    });
  });

  group('the membership could not be checked', () {
    testWidgets('it fails when a plan is chosen: said, no payment, and none '
        'starts by itself later', (t) async {
      final p = await _Panel.make(t);
      await p.open();
      await t.pumpAndSettle();
      p.account.offline = true;
      await p.tap(p.choose.first);
      expect(
        find.text(p.core(MotionAccountString.membershipVerificationFailed)),
        findsOneWidget,
      );
      expect(p.choose, findsNothing);
      p.account.offline = false;
      await t.pump(const Duration(seconds: 5));
      await t.pumpAndSettle();
      expect(p.choose, findsNWidgets(2));
      expect(p.store.bought, isEmpty);
    });

    testWidgets('a plan chosen before the sign-in is let go when nobody can '
        'say whether the account is a member', (t) async {
      final resume = MembershipResume()
        ..hold(
          const MembershipIntent.purchase(
            productId: monthly,
            planId: 'monthly',
          ),
        );
      final p = await _Panel.make(t, before: (p) => p.account.offline = true);
      await p.open(resume: resume);
      await t.pumpAndSettle();
      p.account.offline = false;
      await t.pump(const Duration(seconds: 5));
      await t.pumpAndSettle();
      expect(p.choose, findsNWidgets(2));
      expect(p.store.bought, isEmpty);
    });

    testWidgets('an older "no" does not undo a purchase that just '
        'opened', (t) async {
      final p = await _Panel.make(t);
      await p.open();
      await t.pumpAndSettle();
      final gate = p.account.gate = Completer<void>();
      await t.tap(find.text(p.core(_Panel._refreshKey)));
      await t.pump();
      p.store.controller.add(event(StorePurchaseKind.purchased));
      await t.pump();
      gate.complete();
      await t.pumpAndSettle();
      expect(
        find.text(p.core(MotionAccountString.yourMembershipActive)),
        findsOneWidget,
      );
      expect(p.choose, findsNothing);
    });

    testWidgets('said, no plans, and the page asks again by itself', (t) async {
      final p = await _Panel.make(t, before: (p) => p.account.offline = true);
      await p.open();
      await t.pumpAndSettle();
      final failed = find.text(
        p.core(MotionAccountString.membershipVerificationFailed),
      );
      expect(failed, findsOneWidget);
      expect(p.choose, findsNothing);
      expect(p.store.fetches, 0, reason: 'no offer to a possible member');
      expect(
        find.text(p.core(MotionAccountString.storeMembershipsUnavailable)),
        findsNothing,
      );

      await t.pump(const Duration(seconds: 5));
      await t.pumpAndSettle();
      expect(failed, findsOneWidget);
      p.account
        ..offline = false
        ..active = true;
      await t.pump(const Duration(seconds: 15));
      await t.pumpAndSettle();
      expect(failed, findsNothing);
      expect(
        find.text(p.core(MotionAccountString.yourMembershipActive)),
        findsOneWidget,
      );
      final asked = p.account.asked;
      await t.pump(const Duration(minutes: 5));
      expect(p.account.asked, asked, reason: 'answered: not asked again');
    });

    testWidgets('a member on an open page stays a member through an '
        'outage', (t) async {
      final p = await _Panel.make(t, before: (p) => p.account.active = true);
      await p.open();
      await t.pumpAndSettle();
      p.account.offline = true;
      await p.refresh();
      expect(
        find.text(p.core(MotionAccountString.yourMembershipActive)),
        findsOneWidget,
      );
      expect(p.choose, findsNothing);
    });
  });

  // O2-116: the sign-in library reports a renewal without a network as an error
  // of its stream, and hands every later listener the last event again.
  group('the sign-in stream reports an error', () {
    void fail(_Panel p) =>
        p.account.supabase.auth
        // ignore: invalid_use_of_internal_member
        .notifyException(AuthRetryableFetchException());
    void renewed(_Panel p) =>
        p.account.supabase.auth
        // ignore: invalid_use_of_internal_member
        .notifyAllSubscribers(AuthChangeEvent.tokenRefreshed);
    Finder reopen(_Panel p) =>
        find.text(p.core(MotionAccountString.membershipReopen));

    testWidgets('while the page is open: said, nothing is sold; the next good '
        'answer brings the page back', (t) async {
      final p = await _Panel.make(t);
      await p.open();
      await t.pumpAndSettle();
      fail(p);
      await t.pumpAndSettle();
      expect(reopen(p), findsOneWidget);
      expect(p.choose, findsNothing);
      expect(p.canRestore, isFalse);
      renewed(p);
      await t.pumpAndSettle();
      expect(reopen(p), findsNothing);
      expect(p.choose, findsNWidgets(2));
      expect(p.canChoose, isTrue);
      expect(p.store.bought, isEmpty);
    });

    testWidgets('"Refresh status" is a way on and asks the server', (t) async {
      final p = await _Panel.make(t);
      await p.open();
      await t.pumpAndSettle();
      fail(p);
      await t.pumpAndSettle();
      p.account.active = true;
      await p.refresh();
      expect(p.account.refreshed, 1);
      expect(reopen(p), findsNothing);
      expect(
        find.text(p.core(MotionAccountString.yourMembershipActive)),
        findsOneWidget,
      );
    });

    testWidgets('an error before the page was opened: opening it again does '
        'not help, "Refresh status" does', (t) async {
      final p = await _Panel.make(t);
      fail(p);
      await t.pump();
      for (var i = 0; i < 2; i++) {
        await p.open();
        await t.pumpAndSettle();
        expect(reopen(p), findsOneWidget);
      }
      await p.refresh();
      expect(reopen(p), findsNothing);
      expect(p.choose, findsNWidgets(2));
    });

    for (final when in ['before the page', 'during the load', 'after it']) {
      testWidgets('signed out, $when: no plan that does nothing; the plans '
          'come back too', (t) async {
        final p = await _Panel.make(t, signedIn: false);
        if (when == 'before the page') {
          fail(p);
          await t.pump();
        }
        final gate = Completer<void>();
        if (when == 'during the load') p.store.priceGate = gate;
        await p.open();
        if (when == 'during the load') {
          await t.pump();
          fail(p);
          await t.pump();
          gate.complete();
        }
        await t.pumpAndSettle();
        if (when == 'after it') {
          expect(p.choose, findsNWidgets(2));
          fail(p);
          await t.pumpAndSettle();
        }
        expect(reopen(p), findsOneWidget);
        expect(p.choose, findsNothing);
        await p.refresh();
        expect(reopen(p), findsNothing);
        expect(p.choose, findsNWidgets(2));
      });
    }

    testWidgets('another person signed in meanwhile: the page stays '
        'closed', (t) async {
      final p = await _Panel.make(t);
      await p.open();
      await t.pumpAndSettle();
      fail(p);
      await t.pumpAndSettle();
      await p.account.supabase.auth.setInitialSession(sessionOf(bob));
      renewed(p);
      await t.pumpAndSettle();
      expect(reopen(p), findsOneWidget);
      await p.refresh();
      expect(p.choose, findsNothing);
      expect(p.canRestore, isFalse);
      expect(p.account.refreshed, 0);
    });

    testWidgets('between "Choose" and the payment: the payment does not '
        'start, also not after the page is back', (t) async {
      final p = await _Panel.make(t);
      await p.open();
      await t.pumpAndSettle();
      final gate = p.check.gate = Completer<void>();
      await t.tap(p.choose.last);
      await t.pump();
      fail(p);
      renewed(p);
      await t.pumpAndSettle();
      expect(p.canChoose, isTrue);
      gate.complete();
      await t.pumpAndSettle();
      expect(p.store.bought, isEmpty);
      expect(p.canChoose, isTrue);
    });

    testWidgets('a payment is open in the store: the plans do not come back '
        'by themselves', (t) async {
      final p = await _Panel.make(t);
      await p.open();
      await t.pumpAndSettle();
      await t.tap(p.choose.last);
      await t.pump();
      expect(p.store.bought, hasLength(1));
      fail(p);
      renewed(p);
      await t.pumpAndSettle();
      expect(p.choose, findsNothing);
      p.account.active = true;
      await p.deliver(event(StorePurchaseKind.purchased));
      expect(p.store.completed, ['local-1']);
      await p.refresh();
      expect(
        find.text(p.core(MotionAccountString.yourMembershipActive)),
        findsOneWidget,
      );
      expect(p.store.bought, hasLength(1));
    });

    testWidgets('a purchase waits for approval: it still holds the plans after '
        'the page is back', (t) async {
      final p = await _Panel.make(t);
      await p.open();
      await t.pumpAndSettle();
      await p.deliver(event(StorePurchaseKind.pending));
      fail(p);
      await t.pumpAndSettle();
      expect(find.byKey(_pending), findsNothing);
      await p.refresh();
      expect(find.byKey(_pending), findsOneWidget);
      expect(p.canChoose, isFalse);
      await p.refresh();
      expect(p.canChoose, isTrue, reason: 'now the person has seen it');
    });

    testWidgets('a plan chosen before the sign-in does not pay by itself '
        'later', (t) async {
      final resume = MembershipResume()
        ..hold(
          const MembershipIntent.purchase(
            productId: monthly,
            planId: 'monthly',
          ),
        );
      final p = await _Panel.make(t);
      final gate = p.account.gate = Completer<void>();
      await p.open(resume: resume);
      await t.pump();
      fail(p);
      await t.pump();
      gate.complete();
      await t.pump(const Duration(minutes: 5));
      renewed(p);
      await t.pumpAndSettle();
      expect(p.choose, findsNWidgets(2));
      expect(p.store.bought, isEmpty);
    });

    for (final fails in [false, true]) {
      testWidgets('a restore asked for before it ${fails ? 'fails' : 'ends'} '
          'late: a payment open since then keeps the page', (t) async {
        final p = await _Panel.make(t);
        await p.open();
        await t.pumpAndSettle();
        final gate = p.store.restoreGate = Completer<void>();
        await t.tap(find.text('Restore purchases'));
        await t.pump();
        fail(p);
        renewed(p);
        await t.pumpAndSettle();
        await t.tap(p.choose.last);
        await t.pump();
        expect(p.store.bought, hasLength(1));
        fails ? gate.completeError(StateError('store')) : gate.complete();
        // Not pumpAndSettle: the page shows that it is busy.
        await t.pump();
        await t.pump();
        expect(p.canChoose, isFalse);
        expect(p.canRestore, isFalse);
        await p.deliver(event(StorePurchaseKind.canceled));
        expect(p.canChoose, isTrue);
      });
    }

    testWidgets('a "Choose" from before it fails late: a payment open since '
        'then keeps the page', (t) async {
      final p = await _Panel.make(t);
      await p.open();
      await t.pumpAndSettle();
      final gate = p.check.gate = Completer<void>();
      await t.tap(p.choose.first);
      await t.pump();
      fail(p);
      renewed(p);
      await t.pumpAndSettle();
      p.check.gate = null;
      await t.tap(p.choose.last);
      await t.pump();
      expect(p.store.bought.single.planId, 'yearly');
      gate.completeError(StateError('offline'));
      await t.pump();
      await t.pump();
      expect(p.canChoose, isFalse);
      expect(p.store.bought, hasLength(1));
    });

    for (final (name, signedIn, intent, kept) in [
      ('signed out, a chosen plan', false, _yearly, true),
      ('signed out, a restore', false, const MembershipIntent.restore(), true),
      ('signed in, a chosen plan', true, _yearly, false),
      ('signed in, a restore', true, const MembershipIntent.restore(), true),
    ]) {
      testWidgets('$name: ${kept ? 'still waits' : 'is let go'}', (t) async {
        final resume = MembershipResume();
        final p = await _Panel.make(t, signedIn: signedIn);
        await p.open(resume: resume);
        await t.pumpAndSettle();
        resume.hold(intent);
        fail(p);
        await t.pumpAndSettle();
        expect(resume.pending, kept ? same(intent) : isNull);
      });
    }

    testWidgets('while the age is stated on the account page: the plan chosen '
        'before does not pay by itself', (t) async {
      final p = await _Panel.make(t);
      await p.open();
      await t.pumpAndSettle();
      p.check.answer = NewPurchasePermission.ageRequired;
      await p.tap(p.choose.last);
      await p.tap(find.byKey(_ageButton));
      fail(p);
      renewed(p);
      await t.pumpAndSettle();
      await p.tap(find.byKey(const Key('fake-declare')));
      expect(p.choose, findsNWidgets(2));
      expect(p.store.bought, isEmpty);
    });
  });

  // The three new sentences in every language, with large text.
  for (final locale in ostinatoSupportedLocales) {
    final tag = canonicalLanguageTag(locale);
    testWidgets('$tag: the new sentences', (t) async {
      final p = await _Panel.make(t);
      await p.open(tag: tag, textScale: 2);
      await t.pumpAndSettle();
      String said(UiCopy copy) {
        final context = t.element(find.byType(OstinatoMembershipPage));
        final text = uiText(context, copy);
        if (tag != 'en') expect(text, isNot(copy.$1));
        return text;
      }

      await p.deliver(event(StorePurchaseKind.pending));
      expect(find.text(said(MembershipCopy.pendingApproval)), findsOneWidget);
      p.server.answer = Answer.ended;
      await p.deliver(event(StorePurchaseKind.purchased));
      expect(find.text(said(MembershipCopy.purchaseEnded)), findsOneWidget);
      p.server.answer = Answer.ageRequired;
      await p.deliver(
        event(StorePurchaseKind.purchased, purchase: 'purchase-2'),
      );
      expect(find.text(said(MembershipCopy.purchaseNeedsAge)), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }
}
