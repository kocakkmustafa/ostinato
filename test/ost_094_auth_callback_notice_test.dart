import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motion_account/motion_account.dart';
import 'package:ostinato/app/app_locale.dart';
import 'package:ostinato/app/app_translation_catalog.dart';
import 'package:ostinato/app/auth_callback_failure_notice.dart';

const _en = {
  MotionAuthCallbackFailure.expired:
      'This sign-in link has expired. Ask for a new one on the account page.',
  MotionAuthCallbackFailure.invalid:
      "This sign-in link can't be used. It may already have been used or opened on another device. Ask for a new one.",
  MotionAuthCallbackFailure.accessDenied:
      'Sign-in was cancelled or access was denied. Please try again.',
  MotionAuthCallbackFailure.unknown:
      "We couldn't finish signing in from this link. Please try again.",
};

// Real catalogs from disk; the widget under test resolves text through them.
final class _DiskBundle extends CachingAssetBundle {
  @override
  Future<String> loadString(String key, {bool cache = true}) async =>
      File(key).readAsStringSync();

  @override
  Future<ByteData> load(String key) async => ByteData.sublistView(
    Uint8List.fromList(utf8.encode(await loadString(key))),
  );
}

Future<void> _mount(
  WidgetTester tester,
  ValueNotifier<MotionAuthCallbackFailure?> failure,
  VoidCallback onDismiss,
  Locale locale,
) async {
  final bundle = _DiskBundle();
  await tester.runAsync(
    () => AppTranslationsDelegate(bundle: bundle).load(locale),
  );
  await tester.pumpWidget(
    MediaQuery(
      data: const MediaQueryData(),
      child: Localizations(
        locale: locale,
        delegates: [
          AppTranslationsDelegate(bundle: bundle),
          ...appLocalizationsDelegates.skip(1),
        ],
        child: AuthCallbackFailureNotice(
          failure: failure,
          onDismiss: onDismiss,
          child: const SizedBox(key: Key('child')),
        ),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  testWidgets('each class shows its own text; null shows no banner', (
    tester,
  ) async {
    final failure = ValueNotifier<MotionAuthCallbackFailure?>(null);
    addTearDown(failure.dispose);
    await _mount(tester, failure, () {}, const Locale('en'));
    expect(find.byKey(const Key('child')), findsOneWidget);
    for (final text in _en.values) {
      expect(find.text(text), findsNothing);
    }
    for (final entry in _en.entries) {
      failure.value = entry.key;
      await tester.pump();
      expect(find.text(entry.value), findsOneWidget, reason: '${entry.key}');
      for (final other in _en.entries.where((e) => e.key != entry.key)) {
        expect(find.text(other.value), findsNothing);
      }
    }
    failure.value = null;
    await tester.pump();
    for (final text in _en.values) {
      expect(find.text(text), findsNothing);
    }
  });

  testWidgets('close button calls onDismiss and the banner goes away', (
    tester,
  ) async {
    final failure = ValueNotifier<MotionAuthCallbackFailure?>(
      MotionAuthCallbackFailure.expired,
    );
    addTearDown(failure.dispose);
    var dismissed = 0;
    await _mount(tester, failure, () {
      dismissed++;
      failure.value = null;
    }, const Locale('en'));
    expect(find.text(_en[MotionAuthCallbackFailure.expired]!), findsOneWidget);
    await tester.tap(find.text('Close'));
    await tester.pump();
    expect(dismissed, 1);
    expect(find.text(_en[MotionAuthCallbackFailure.expired]!), findsNothing);
  });

  testWidgets('all fourteen locales resolve four texts and the button', (
    tester,
  ) async {
    for (final locale in ostinatoSupportedLocales) {
      final tag = canonicalLanguageTag(locale);
      final catalog =
          (jsonDecode(File('assets/l10n/$tag.json').readAsStringSync())
                  as Map<String, dynamic>)['messages']
              as Map<String, dynamic>;
      final failure = ValueNotifier<MotionAuthCallbackFailure?>(null);
      await _mount(tester, failure, () {}, locale);
      for (final entry in _en.entries) {
        failure.value = entry.key;
        await tester.pump();
        final shown = tester
            .widgetList<Text>(find.byType(Text))
            .map((t) => t.data)
            .whereType<String>()
            .toList();
        expect(shown, isNotEmpty, reason: tag);
        if (tag != 'en') {
          expect(
            shown,
            isNot(contains(entry.value)),
            reason: '$tag fell to en',
          );
        }
        // One message text plus the close label, both from the catalog.
        final values = catalog.values.toSet();
        expect(shown.every(values.contains), isTrue, reason: '$tag $shown');
        expect(shown, hasLength(2), reason: tag);
      }
      failure.dispose();
    }
  });

  testWidgets('arabic banner is right to left', (tester) async {
    final failure = ValueNotifier<MotionAuthCallbackFailure?>(
      MotionAuthCallbackFailure.invalid,
    );
    addTearDown(failure.dispose);
    await _mount(tester, failure, () {}, const Locale('ar'));
    final text = tester.widgetList<Text>(find.byType(Text)).first;
    final context = tester.element(find.byWidget(text));
    expect(Directionality.of(context), TextDirection.rtl);
  });

  test('API takes only the failure class, never raw server text', () {
    // The widget accepts a ValueListenable<MotionAuthCallbackFailure?>; there
    // is no String or Object parameter, so raw text cannot reach the screen.
    final failure = ValueNotifier<MotionAuthCallbackFailure?>(null);
    final widget = AuthCallbackFailureNotice(
      failure: failure,
      onDismiss: () {},
      child: const SizedBox(),
    );
    expect(widget.failure, isA<ValueListenable<MotionAuthCallbackFailure?>>());
    failure.dispose();
  });
}
