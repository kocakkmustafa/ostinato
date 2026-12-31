import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motion_account/motion_account.dart';
import 'package:ostinato/app/parental_consent/parental_consent_copy.dart';
import 'package:ostinato/app/parental_consent/parental_consent_page.dart';

import '../support/journey.dart';

/// The parent and age pages (O2-057) against the made-up account server. The
/// parent path and the age question are open for these journeys only; the
/// shipped app has both closed, which the first journey walks through. Made-up
/// addresses and ages only.
const _childEmail = 'child-fixture@example.invalid';
const _parentEmail = 'parent-fixture@example.invalid';
const _password = 'made-up-password';

/// A birth year that is under 13 whenever this runs.
int get _childYear => DateTime.now().year - 8;

Finder get _accountPage => find.byType(MotionAccountPage);
Finder get _parentPage => find.byType(ParentalConsentPage);
Finder _in(Finder page, Finder what) =>
    find.descendant(of: page, matching: what);
Finder get _birthYear => find.byKey(const ValueKey('motion-birth-year'));
Finder get _birthMonth => find.byKey(const ValueKey('motion-birth-month'));
Finder get _createButton => _in(_accountPage, find.byType(FilledButton));

/// A text of the account page in the language it is shown in.
String _text(Journey j, MotionAccountString key) =>
    MotionAccountLocalizations.of(
      j.tester.element(find.byType(Scaffold).last),
    ).text(key);

/// The sign-up form, filled with [year], up to the button.
Future<void> _fillSignUp(Journey j, int year) async {
  final newAccount = find.text(_text(j, MotionAccountString.newAccount));
  await j.scrollTo(newAccount, _accountPage);
  await j.tap(newAccount, 'the sign-up form');
  final fields = _in(_accountPage, find.byType(TextField));
  await j.until(fields, 'the sign-up form');
  await j.tester.enterText(fields.at(0), _childEmail);
  await j.tester.enterText(fields.at(1), _password);
  await j.scrollTo(_birthYear, _accountPage);
  await j.choose(_birthYear, '$year');
  await j.scrollTo(_birthMonth, _accountPage);
  await j.choose(_birthMonth, '01');
}

Future<void> _signUp(Journey j, int year) async {
  await _fillSignUp(j, year);
  await j.scrollTo(_createButton, _accountPage);
  await j.tap(_createButton, 'create the account');
  await j.settle(20);
}

Future<void> _askParent(Journey j) async {
  final field = _in(_parentPage, find.byType(TextField));
  await j.until(field, 'the parent page asks for an address');
  await j.picture('parent-1-ask');
  await j.tester.enterText(field.first, _parentEmail);
  j.server.consentAnswer = <String, Object>{'status': 'pending'};
  await j.tap(
    _in(_parentPage, find.byType(FilledButton)),
    'send the approval request',
  );
  await j.until(
    find.text(ParentalConsentCopy.checkApproval.$1),
    'the request waits',
  );
  await j.picture('parent-2-waiting');
}

List<String> _actions(Journey j) => [
  for (final request in j.server.consentRequests) '${request['action']}',
];

void parentPathJourneys() {
  journey('under 13 as shipped: a block, and no parent page', (j) async {
    await j.start(welcomed: true);
    await j.openAccount();
    await _signUp(j, _childYear);
    expect(_parentPage, findsNothing);
    expect(j.server.consentRequests, isEmpty);
    expect(j.server.signUpBodies, isEmpty);
    await j.scrollTo(_createButton, _accountPage);
    expect(j.tester.widget<FilledButton>(_createButton).onPressed, isNull);
    await j.picture('parent-0-switches-off');
  });

  journey('parent path: a child waits, comes back and is approved', (j) async {
    await j.start(welcomed: true, parentPath: true);
    await j.openAccount();
    await _signUp(j, _childYear);
    await _askParent(j);
    expect(_actions(j), contains('request_device'));

    await j.restart();
    await j.openAccount();
    // Another age does not open ordinary sign-up on this device.
    await _signUp(j, 1990);
    await j.until(
      find.text(ParentalConsentCopy.checkApproval.$1),
      'still the waiting request',
    );
    expect(j.server.signUpBodies, isEmpty);
    j.server.consentAnswer = <String, Object>{'status': 'approved'};
    await j.tap(
      find.text(ParentalConsentCopy.checkApproval.$1),
      'check the approval',
    );
    final fields = _in(_parentPage, find.byType(TextField));
    await j.until(
      find.text(ParentalConsentCopy.approved.$1),
      'the parent has approved',
    );
    await j.picture('parent-3-approved');
    await j.tester.enterText(fields.at(0), _childEmail);
    await j.tester.enterText(fields.at(1), _password);
    final numbers = _in(_parentPage, find.byType(DropdownButtonFormField<int>));
    await j.scrollTo(numbers.first, _parentPage);
    await j.choose(numbers.first, '1');
    await j.scrollTo(numbers.last, _parentPage);
    await j.choose(numbers.last, '$_childYear');
    final create = _in(_parentPage, find.byType(FilledButton));
    await j.scrollTo(create, _parentPage);
    await j.tap(create, 'create the approved account');
    await j.settle(30);
    expect(j.server.signUpBodies, hasLength(1), reason: 'one account is made');
  });

  journey('parent path: a refusal stays, also after a restart', (j) async {
    await j.start(welcomed: true, parentPath: true);
    await j.openAccount();
    await _signUp(j, _childYear);
    await _askParent(j);
    j.server.consentAnswer = <String, Object>{'status': 'denied'};
    await j.tap(
      find.text(ParentalConsentCopy.checkApproval.$1),
      'check the approval',
    );
    await j.until(find.text(ParentalConsentCopy.denied.$1), 'refused');
    await j.picture('parent-4-refused');

    await j.restart();
    await j.openAccount();
    final newAccount = find.text(_text(j, MotionAccountString.newAccount));
    await j.scrollTo(newAccount, _accountPage);
    await j.tap(newAccount, 'the sign-up form');
    await j.scrollTo(_createButton, _accountPage);
    expect(j.tester.widget<FilledButton>(_createButton).onPressed, isNull);
    // The year 1990 cannot even be chosen.
    await j.scrollTo(_birthYear, _accountPage);
    expect(
      j.tester.widget<DropdownButtonFormField<int>>(_birthYear).onChanged,
      isNull,
    );
    expect(j.server.signUpBodies, isEmpty);
    await j.picture('parent-5-refused-after-restart');
  });

  for (final (name, scale, locale) in [
    ('largest text', 53 / 17, null),
    ('right to left', null, const Locale('ar')),
  ]) {
    journey('$name: the age question and the parent page', (j) async {
      final dispatcher = j.tester.platformDispatcher;
      if (scale != null) {
        dispatcher.textScaleFactorTestValue = scale;
        addTearDown(dispatcher.clearTextScaleFactorTestValue);
      }
      if (locale != null) {
        dispatcher.localesTestValue = [locale];
        addTearDown(dispatcher.clearLocalesTestValue);
      }
      final tag = name.replaceAll(' ', '-');

      // The age question, asked after sign-in of an account without an age.
      j.server.ageDeclarations = <Object>[];
      await j.start(welcomed: true, parentPath: true);
      await j.openAccount();
      final fields = _in(_accountPage, find.byType(TextField));
      await j.until(fields, 'the sign-in form');
      await j.tester.enterText(fields.at(0), _childEmail);
      await j.tester.enterText(fields.at(1), _password);
      await j.scrollTo(_createButton, _accountPage);
      await j.tap(_createButton, 'sign in');
      final later = find.byKey(const ValueKey('motion-age-later'));
      await j.until(_accountPage, 'the age question opens');
      await j.settle(20);
      if (locale != null) {
        expect(
          Directionality.of(j.tester.element(_accountPage.last)),
          TextDirection.rtl,
        );
      }
      await j.picture('$tag-age-question');
      await j.scrollTo(later, _accountPage);
      await j.tap(later, 'not now');

      // The parent page, on a new install and signed out.
      await j.close();
      await j.start(welcomed: true, parentPath: true);
      await j.openAccount();
      await _signUp(j, _childYear);
      await j.until(_parentPage, 'the parent page opens');
      if (locale != null) {
        expect(
          Directionality.of(j.tester.element(_parentPage)),
          TextDirection.rtl,
        );
      }
      await j.picture('$tag-parent-page');
    });
  }
}
