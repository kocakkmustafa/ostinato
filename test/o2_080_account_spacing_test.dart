// The account page of Core at the pin of 2026-12-25 (core #139): text, fields
// and buttons no longer touch. Looked at in the look of this app, at normal
// size and in the largest text, in the six forms with fields.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motion_account/motion_account.dart';
import 'package:ostinato/app/content.dart';
import 'package:ostinato/app/cue_text.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'support/largest_text.dart';
import 'support/localized_widget_ready.dart';
import 'support/overflow_rig.dart';

class _Account extends MotionAccountClient {
  _Account(SupabaseClient client, this.age)
    : super(
        supabase: client,
        app: MotionApp.ostinato,
        emailRedirectTo: 'com.yulalab.ostinato://auth/callback',
      );

  final MotionAgeStatus age;

  @override
  Future<bool> hasActiveMembership() async => false;
  @override
  Future<MotionAgeStatus> ageStatus() async => age;
  @override
  Future<Map<String, dynamic>?> loadProfile() async => {'display_name': 'Ada'};
}

MotionAgeStatus _born(int year, MotionParentalConsent consent) =>
    MotionAgeStatus(
      declaration: MotionAgeDeclaration(
        birthYear: year,
        birthMonth: 1,
        countryCode: 'TR',
        policyVersion: MotionAgePolicy.version,
      ),
      consent: consent,
    );

const _unasked = MotionAgeStatus(
  declaration: null,
  consent: MotionParentalConsent.none,
);

/// The forms of the page: signed in or not, and what the account holds.
final _forms = <String, ({bool signedIn, bool recovery, MotionAgeStatus age})>{
  'sign in': (signedIn: false, recovery: false, age: _unasked),
  'new account': (signedIn: false, recovery: false, age: _unasked),
  'new password': (signedIn: false, recovery: true, age: _unasked),
  'age question': (signedIn: true, recovery: false, age: _unasked),
  'parent': (
    signedIn: true,
    recovery: false,
    age: _born(2012, MotionParentalConsent.pending),
  ),
  'profile': (
    signedIn: true,
    recovery: false,
    age: _born(1990, MotionParentalConsent.none),
  ),
};

/// The rooms above every field and every filled button of the form: from the
/// end of what stands before it. A text button brings its own room.
List<(String, double)> _rooms(WidgetTester t) {
  final column = find
      .descendant(of: find.byType(ListView), matching: find.byType(Column))
      .first;
  final parts = <Element>[];
  column.evaluate().single.visitChildren(parts.add);
  final out = <(String, double)>[];
  Element? before;
  for (final part in parts) {
    final box = part.renderObject! as RenderBox;
    if (part.widget is SizedBox || box.size.height == 0) continue;
    final last = before;
    before = part;
    if (last == null || last.widget is TextButton) continue;
    final widget = part.widget;
    if (widget is TextField ||
        widget is DropdownButtonFormField<int> ||
        widget is FilledButton) {
      final above = last.renderObject! as RenderBox;
      out.add((
        '${last.widget.runtimeType} > ${widget.runtimeType}',
        box.localToGlobal(Offset.zero).dy -
            above.localToGlobal(Offset(0, above.size.height)).dy,
      ));
    }
  }
  return out;
}

void main() {
  late ContentRepository repo;
  late CueTextResolver cue;

  setUpAll(() async {
    await loadRealFonts();
    await prepareRootTranslations();
    repo = await ContentRepository.load();
    cue = await CueTextResolver.load();
  });

  for (final MapEntry(key: name, value: form) in _forms.entries) {
    for (final (scale, width) in [
      (TextScaler.noScaling, 390.0),
      ...overflowCases,
    ]) {
      testWidgets('$name, ${scale}x$width', (t) async {
        addTearDown(resetViewport);
        t.view.devicePixelRatio = 1;
        for (final tag in overflowLanguages) {
          final id = '$name [$tag] ${scale}x$width';
          final client = SupabaseClient(
            'https://motion.example.invalid',
            'public-test-key',
            authOptions: const AuthClientOptions(autoRefreshToken: false),
          );
          addTearDown(() => unawaited(client.dispose()));
          if (form.signedIn) {
            await t.runAsync(
              () => client.auth.setInitialSession(
                jsonEncode({
                  'access_token': 'local-test-token',
                  'token_type': 'bearer',
                  'user': {
                    'id': '11111111-1111-1111-1111-111111111111',
                    'aud': 'authenticated',
                    'created_at': '2026-09-24T00:00:00Z',
                    'app_metadata': <String, dynamic>{},
                  },
                }),
              ),
            );
          }
          await pumpOverflowScreen(
            t,
            screen: MotionAccountPage(
              key: ValueKey(tag),
              account: _Account(client, form.age),
              initialPasswordRecovery: form.recovery,
              membershipAvailable: false,
              clock: () => DateTime(2026, 12, 25),
            ),
            repo: repo,
            cue: cue,
            language: tag,
            scale: scale,
            width: width,
          );
          // Tall enough to lay out the whole form at once.
          t.view.physicalSize = Size(width, 4000);
          await t.pump(const Duration(milliseconds: 300));
          if (name == 'new account') {
            await t.tap(find.byType(TextButton).first);
            await t.pump(const Duration(milliseconds: 300));
          }
          expect(
            find.byType(DropdownButtonFormField<int>),
            findsNWidgets(
              name == 'new account' || name == 'age question' ? 2 : 0,
            ),
            reason: id,
          );
          final strings = MotionAccountLocalizations.of(
            t.element(find.byType(MotionAccountPage)),
          );
          expect(
            find.text(strings.text(MotionAccountString.sendConsentRequest)),
            name == 'parent' ? findsOneWidget : findsNothing,
            reason: id,
          );
          final rooms = _rooms(t);
          expect(rooms, isNotEmpty, reason: id);
          expect(
            rooms.where((r) => r.$2 < 12).toList(),
            isEmpty,
            reason: '$id: $rooms',
          );
          expect(t.takeException(), isNull, reason: id);
          final faults = await faultsToTheEnd(t);
          if (scale is AndroidLargestText) {
            // The month and year boxes of the shared account page are 36 high
            // for a line of 42 (Flutter scales size times line height as one
            // number). A number has nothing below its baseline: as long as
            // that is inside the box it is whole. Any other text counts.
            final number = RegExp(r'^\d+$');
            for (final p in shownParagraphs(t)) {
              if (!number.hasMatch(p.text.toPlainText())) continue;
              final baseline = p.getDryBaseline(
                p.constraints.widthConstraints(),
                TextBaseline.alphabetic,
              );
              expect(baseline, lessThan(p.size.height), reason: id);
            }
            faults.removeWhere(RegExp(r'^cut: "\d+" ').hasMatch);
          }
          expect(faults, isEmpty, reason: id);
        }
      });
    }
  }
}
