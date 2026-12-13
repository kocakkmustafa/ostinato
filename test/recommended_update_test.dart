// OST-205 — the server's advisory "recommended minimum version" (Core's
// MotionMembershipStatus.recommendedMinVersion) is read by the app: the
// platform's x.y.z is compared with this app's version; an older app gets one
// dismissible, non-blocking notice per session. Malformed or missing values
// never warn. The expected texts are LITERAL.
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motion_account/motion_account.dart';
import 'package:ostinato/app/recommended_update.dart';

const _en =
    'A new version is available. We recommend updating the app. You can '
    'keep using it as before.';

MotionMembershipStatus _status({String? ios, String? android}) =>
    MotionMembershipStatus(
      active: true,
      anyActive: true,
      recommendedMinVersion: ios == null && android == null
          ? null
          : MotionRecommendedMinVersion(ios: ios, android: android),
    );

Widget _host() => const MaterialApp(
  home: Scaffold(body: Column(children: [RecommendedUpdateBanner()])),
);

void main() {
  tearDown(RecommendedUpdateNotice.resetForTest);

  test('the app version is read from one constant', () {
    expect(ostinatoAppVersion, '2.0.0');
  });

  group('isVersionBelow', () {
    test('smaller is below', () {
      expect(isVersionBelow('2.0.0', '2.0.1'), isTrue);
      expect(isVersionBelow('2.0.9', '2.1.0'), isTrue);
      expect(isVersionBelow('1.9.9', '2.0.0'), isTrue);
    });
    test('compares numbers, not text', () {
      expect(isVersionBelow('2.9.0', '2.10.0'), isTrue);
      expect(isVersionBelow('2.10.0', '2.9.0'), isFalse);
    });
    test('equal or larger is not below', () {
      expect(isVersionBelow('2.0.0', '2.0.0'), isFalse);
      expect(isVersionBelow('2.0.1', '2.0.0'), isFalse);
      expect(isVersionBelow('3.0.0', '2.9.9'), isFalse);
    });
    test('malformed or null never warns', () {
      expect(isVersionBelow('2.0.0', null), isFalse);
      expect(isVersionBelow(null, '2.0.1'), isFalse);
      expect(isVersionBelow('2.0.0', ''), isFalse);
      expect(isVersionBelow('2.0.0', '2.1'), isFalse);
      expect(isVersionBelow('2.0.0', '2.x.1'), isFalse);
      expect(isVersionBelow('2.0.0', '2.0.0.1'), isFalse);
      expect(isVersionBelow('2.0', '2.0.1'), isFalse);
      expect(isVersionBelow('2.0.0', '-1.0.0'), isFalse);
    });
  });

  group('recommendedMinFor', () {
    const both = MotionRecommendedMinVersion(ios: '2.1.0', android: '2.2.0');
    test('picks the platform value', () {
      expect(recommendedMinFor(both, TargetPlatform.iOS), '2.1.0');
      expect(recommendedMinFor(both, TargetPlatform.android), '2.2.0');
    });
    test('null, other platforms and a missing side give null', () {
      expect(recommendedMinFor(null, TargetPlatform.iOS), isNull);
      expect(recommendedMinFor(both, TargetPlatform.macOS), isNull);
      expect(
        recommendedMinFor(
          const MotionRecommendedMinVersion(ios: '2.1.0'),
          TargetPlatform.android,
        ),
        isNull,
      );
    });
  });

  group('consider', () {
    test('server value above the app turns the notice on (iOS)', () {
      RecommendedUpdateNotice.consider(
        _status(ios: '2.0.1'),
        platform: TargetPlatform.iOS,
      );
      expect(RecommendedUpdateNotice.visible.value, isTrue);
    });
    test('uses the Android value on Android only', () {
      RecommendedUpdateNotice.consider(
        _status(ios: '9.0.0', android: '2.0.0'),
        platform: TargetPlatform.android,
      );
      expect(RecommendedUpdateNotice.visible.value, isFalse);
    });
    test('equal, smaller, none: off', () {
      for (final s in [
        _status(ios: '2.0.0'),
        _status(ios: '1.0.0'),
        _status(),
      ]) {
        RecommendedUpdateNotice.consider(s, platform: TargetPlatform.iOS);
        expect(RecommendedUpdateNotice.visible.value, isFalse);
      }
    });
    test('once per session: after dismissing, it does not come back', () {
      RecommendedUpdateNotice.consider(
        _status(ios: '2.0.1'),
        platform: TargetPlatform.iOS,
      );
      RecommendedUpdateNotice.dismiss();
      expect(RecommendedUpdateNotice.visible.value, isFalse);
      RecommendedUpdateNotice.consider(
        _status(ios: '2.0.1'),
        platform: TargetPlatform.iOS,
      );
      expect(RecommendedUpdateNotice.visible.value, isFalse);
    });
  });

  group('banner', () {
    testWidgets('server value larger than the app: notice shown', (t) async {
      await t.pumpWidget(_host());
      expect(find.text(_en), findsNothing);
      RecommendedUpdateNotice.consider(
        _status(ios: '2.0.1', android: '2.0.1'),
        platform: TargetPlatform.android,
      );
      await t.pump();
      expect(find.text(_en), findsOneWidget);
    });

    testWidgets('smaller or equal: not shown', (t) async {
      await t.pumpWidget(_host());
      RecommendedUpdateNotice.consider(
        _status(android: '2.0.0'),
        platform: TargetPlatform.android,
      );
      await t.pump();
      expect(find.text(_en), findsNothing);
      RecommendedUpdateNotice.consider(
        _status(android: '1.0.0'),
        platform: TargetPlatform.android,
      );
      await t.pump();
      expect(find.text(_en), findsNothing);
    });

    testWidgets('closing removes it and does not block', (t) async {
      RecommendedUpdateNotice.consider(
        _status(ios: '3.0.0'),
        platform: TargetPlatform.iOS,
      );
      await t.pumpWidget(_host());
      expect(find.text(_en), findsOneWidget);
      await t.tap(find.byIcon(Icons.close));
      await t.pump();
      expect(find.text(_en), findsNothing);
    });
  });
}
