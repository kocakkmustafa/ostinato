import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motion_account/motion_account.dart';
import 'package:ostinato/app/ostinato_release_policy.dart';
import 'package:ostinato/app/parental_consent/parental_consent_page.dart';
import 'package:ostinato/app/stage/stage_home_screen.dart';

import '../support/journey.dart';

/// The age question at the opening (O2-173) against the made-up account server.
/// The switch is on for these journeys only; the shipped app has it off, which
/// the first journey walks through. Made-up address and ages only.
const _email = 'age-fixture@example.invalid';
const _password = 'made-up-password';

Finder get _page => find.byType(MotionAccountPage);
Finder get _question => find.byWidgetPredicate(
  (widget) => widget is MotionAccountPage && widget.ageQuestionOnly,
);
Finder _in(Finder what) => find.descendant(of: _page.last, matching: what);
Finder get _button => _in(find.byType(FilledButton));
Finder get _notNow => find.byKey(const ValueKey('motion-age-later'));

/// Signs in on the account page. The session stays on the made-up device.
Future<void> _signIn(Journey j) async {
  await j.openAccount();
  final fields = _in(find.byType(TextField));
  await j.until(fields, 'the sign-in form');
  await j.fill(fields, [_email, _password]);
  await j.scrollTo(_button, _page);
  await j.tap(_button, 'sign in');
  await j.settle(20);
}

/// The next opening of the app, with the person signed in.
Future<void> _openAgain(Journey j) async {
  await j.restart();
  // Offstage below the question page, when that one opens.
  await j.until(
    find.byType(StageHomeScreen, skipOffstage: false),
    'the stage is open',
  );
  await j.settle(30);
}

Future<void> _answer(Journey j, int year) async {
  for (final (key, value) in [
    ('motion-birth-year', '$year'),
    ('motion-birth-month', '01'),
  ]) {
    final field = find.byKey(ValueKey(key));
    await j.scrollTo(field, _page);
    await j.choose(field, value);
  }
  await j.scrollTo(_button, _page);
  await j.tap(_button, 'confirm the age');
  await j.settle(20);
}

void ageQuestionJourneys() {
  journey('age question as shipped: an opening asks nothing', (j) async {
    expect(ostinatoAgeQuestionAtOpening, isFalse);
    j.server.ageDeclarations = <Object>[];
    await j.start(welcomed: true, keepSession: true);
    await _signIn(j);
    expect(_notNow, findsNothing);
    await _openAgain(j);
    expect(_page, findsNothing);
    await j.picture('age-0-switch-off');
  });

  journey('age question: asked at the opening until an age is stated', (
    j,
  ) async {
    j.server.ageDeclarations = <Object>[];
    await j.start(welcomed: true, ageQuestion: true, keepSession: true);
    await _signIn(j);

    await _openAgain(j);
    await j.until(_question, 'the opening asks for the age');
    await j.picture('age-1-asked');
    await j.scrollTo(_notNow, _page);
    await j.tap(_notNow, 'not now');
    await j.settle(20);
    expect(_page, findsNothing);
    expect(j.server.declaredAges, isEmpty);
    await j.picture('age-2-not-now');

    await _openAgain(j);
    await j.until(_question, 'asked again at the next opening');
    // What the server holds from the answer on.
    const stored = <String, Object>{
      'birth_year_month': '1990-01',
      'country': 'US',
      'policy_version': MotionAgePolicy.version,
    };
    await j.scrollTo(_notNow, _page);
    j.server.ageDeclarations = <Object>[stored];
    await _answer(j, 1990);
    // A device takes its time: the answer goes out, then the page closes.
    for (var i = 0; i < 300 && _page.evaluate().isNotEmpty; i++) {
      await j.settle(1);
    }
    if (j.server.declaredAges.isEmpty || _page.evaluate().isNotEmpty) {
      final shown = j.tester.widgetList<Text>(find.byType(Text));
      fail(
        'sent: ${j.server.declaredAges.length}; on screen: '
        '${shown.map((t) => t.data).toList()}',
      );
    }
    expect(j.server.declaredAges.single['p_birth_year_month'], '1990-01');
    expect(_page, findsNothing);

    await _openAgain(j);
    expect(_page, findsNothing);
    await j.picture('age-3-answered');
  });

  journey('age question: under 13 stays blocked, with no parent page', (
    j,
  ) async {
    j.server.ageDeclarations = <Object>[];
    await j.start(welcomed: true, ageQuestion: true, keepSession: true);
    await _signIn(j);
    await _openAgain(j);
    await j.until(_question, 'the opening asks for the age');
    await _answer(j, DateTime.now().year - 8);
    expect(find.byType(ParentalConsentPage), findsNothing);
    expect(j.server.consentRequests, isEmpty);
    expect(j.server.declaredAges, isEmpty);
    await j.scrollTo(_button, _page);
    expect(j.tester.widget<FilledButton>(_button).onPressed, isNull);
    await j.picture('age-4-under-13');

    await _openAgain(j);
    expect(_page, findsNothing);
  });
}
