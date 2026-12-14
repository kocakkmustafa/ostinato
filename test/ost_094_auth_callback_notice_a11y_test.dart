import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motion_account/motion_account.dart';
import 'package:ostinato/app/app_locale.dart';
import 'package:ostinato/app/app_translation_catalog.dart';
import 'package:ostinato/app/auth_callback_failure_notice.dart';

const _enExpired =
    'This sign-in link has expired. Ask for a new one on the account page.';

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

/// Child with a countable, identifiable State and a focusable node.
final class _Probe extends StatefulWidget {
  const _Probe({required this.focusNode});

  final FocusNode focusNode;

  @override
  State<_Probe> createState() => _ProbeState();
}

final class _ProbeState extends State<_Probe> {
  static int inits = 0;
  static int disposes = 0;

  @override
  void initState() {
    super.initState();
    inits++;
  }

  @override
  void dispose() {
    disposes++;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      Focus(focusNode: widget.focusNode, child: const SizedBox.expand());
}

Future<void> _mount(
  WidgetTester tester,
  ValueNotifier<MotionAuthCallbackFailure?> failure,
  Locale locale, {
  VoidCallback? onDismiss,
  Widget child = const SizedBox(key: Key('child')),
  double scale = 1.0,
  Size size = const Size(800, 600),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final bundle = _DiskBundle();
  await tester.runAsync(
    () => AppTranslationsDelegate(bundle: bundle).load(locale),
  );
  await tester.pumpWidget(
    MediaQuery(
      data: MediaQueryData(size: size, textScaler: TextScaler.linear(scale)),
      child: Localizations(
        locale: locale,
        delegates: [
          AppTranslationsDelegate(bundle: bundle),
          ...appLocalizationsDelegates.skip(1),
        ],
        child: AuthCallbackFailureNotice(
          failure: failure,
          onDismiss: onDismiss ?? () {},
          child: child,
        ),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  testWidgets('child State survives the banner opening and closing', (
    tester,
  ) async {
    _ProbeState.inits = 0;
    _ProbeState.disposes = 0;
    final node = FocusNode();
    addTearDown(node.dispose);
    final failure = ValueNotifier<MotionAuthCallbackFailure?>(null);
    addTearDown(failure.dispose);
    await _mount(
      tester,
      failure,
      const Locale('en'),
      child: _Probe(focusNode: node),
    );
    final before = tester.state(find.byType(_Probe));
    expect(_ProbeState.inits, 1);

    failure.value = MotionAuthCallbackFailure.expired;
    await tester.pump();
    expect(find.text(_enExpired), findsOneWidget);
    expect(identical(tester.state(find.byType(_Probe)), before), isTrue);

    failure.value = null;
    await tester.pump();
    expect(find.text(_enExpired), findsNothing);
    expect(identical(tester.state(find.byType(_Probe)), before), isTrue);

    failure.value = MotionAuthCallbackFailure.unknown;
    await tester.pump();
    failure.value = null;
    await tester.pump();
    expect(identical(tester.state(find.byType(_Probe)), before), isTrue);
    expect(_ProbeState.inits, 1);
    expect(_ProbeState.disposes, 0);
  });

  testWidgets('focus stays on the child when the banner opens and closes', (
    tester,
  ) async {
    final node = FocusNode();
    addTearDown(node.dispose);
    final failure = ValueNotifier<MotionAuthCallbackFailure?>(null);
    addTearDown(failure.dispose);
    await _mount(
      tester,
      failure,
      const Locale('en'),
      child: _Probe(focusNode: node),
    );
    node.requestFocus();
    await tester.pump();
    expect(node.hasFocus, isTrue);
    final primary = FocusManager.instance.primaryFocus;
    expect(primary, same(node));

    failure.value = MotionAuthCallbackFailure.accessDenied;
    await tester.pump();
    expect(find.byType(TextButton), findsOneWidget);
    expect(node.hasFocus, isTrue);
    expect(FocusManager.instance.primaryFocus, same(primary));

    failure.value = null;
    await tester.pump();
    expect(node.hasFocus, isTrue);
    expect(FocusManager.instance.primaryFocus, same(primary));
  });

  testWidgets('banner is announced to screen readers as a live region', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final failure = ValueNotifier<MotionAuthCallbackFailure?>(
      MotionAuthCallbackFailure.expired,
    );
    addTearDown(failure.dispose);
    await _mount(tester, failure, const Locale('en'));
    final node = tester.getSemantics(find.text(_enExpired));
    expect(node.label, contains(_enExpired));
    expect(node.getSemanticsData().hasFlag(SemanticsFlag.isLiveRegion), isTrue);
    handle.dispose();
  });

  testWidgets('close button tap target is at least 48 by 48 dp', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final failure = ValueNotifier<MotionAuthCallbackFailure?>(
      MotionAuthCallbackFailure.invalid,
    );
    addTearDown(failure.dispose);
    await _mount(tester, failure, const Locale('en'));
    final size = tester.getSize(find.byType(TextButton));
    expect(size.width, greaterThanOrEqualTo(48));
    expect(size.height, greaterThanOrEqualTo(48));
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    handle.dispose();
  });

  for (final tag in ['de', 'pl']) {
    for (final scale in [2.0, 3.0]) {
      testWidgets('no overflow at 320 dp, scale $scale, $tag, all classes', (
        tester,
      ) async {
        final failure = ValueNotifier<MotionAuthCallbackFailure?>(null);
        addTearDown(failure.dispose);
        await _mount(
          tester,
          failure,
          Locale(tag),
          scale: scale,
          size: const Size(320, 800),
        );
        expect(tester.takeException(), isNull);
        for (final value in MotionAuthCallbackFailure.values) {
          failure.value = value;
          await tester.pump();
          expect(tester.takeException(), isNull, reason: '$tag x$scale $value');
          final banner = tester.getRect(find.byType(Material).first);
          final button = tester.getRect(find.byType(TextButton));
          final texts = find.descendant(
            of: find.byType(Material).first,
            matching: find.byType(Text),
          );
          expect(texts, findsNWidgets(2));
          for (final text in texts.evaluate()) {
            final rect = tester.getRect(find.byWidget(text.widget));
            expect(
              banner.inflate(0.5).contains(rect.topLeft) &&
                  banner.inflate(0.5).contains(rect.bottomRight),
              isTrue,
              reason: '$tag x$scale $value text $rect outside $banner',
            );
          }
          expect(
            banner.inflate(0.5).contains(button.topLeft) &&
                banner.inflate(0.5).contains(button.bottomRight),
            isTrue,
            reason: '$tag x$scale $value button $button outside $banner',
          );
          expect(button.width, greaterThanOrEqualTo(48));
          expect(button.height, greaterThanOrEqualTo(48));
        }
      });
    }
  }
}
