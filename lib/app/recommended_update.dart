import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:motion_account/motion_account.dart';

import 'app_locale.dart';
import 'design/ostinato_tokens.dart';
import 'design/text_row.dart';
import 'screens/settings_copy.dart';
import 'ui_copy.dart';

/// This app's version (the store version lives in `pubspec.yaml`; this is the
/// one constant the app code reads, e.g. crash reports and OST-205).
const String ostinatoAppVersion = '2.0.0';

final RegExp _xyz = RegExp(r'^(\d{1,4})\.(\d{1,4})\.(\d{1,4})$');

List<int>? _parts(String? v) {
  final m = v == null ? null : _xyz.firstMatch(v);
  if (m == null) return null;
  return [for (var i = 1; i <= 3; i++) int.parse(m.group(i)!)];
}

/// True only when both are well-formed `x.y.z` and [app] < [recommended].
/// Anything malformed or null never warns.
bool isVersionBelow(String? app, String? recommended) {
  final a = _parts(app);
  final r = _parts(recommended);
  if (a == null || r == null) return false;
  for (var i = 0; i < 3; i++) {
    if (a[i] != r[i]) return a[i] < r[i];
  }
  return false;
}

/// The recommended minimum for this platform (iOS or Android), else null.
String? recommendedMinFor(
  MotionRecommendedMinVersion? recommended,
  TargetPlatform platform,
) => switch (platform) {
  TargetPlatform.iOS => recommended?.ios,
  TargetPlatform.android => recommended?.android,
  _ => null,
};

/// OST-205: one advisory, dismissible, never blocking notice per session when
/// the server recommends a newer app version. No store link.
abstract final class RecommendedUpdateNotice {
  static final ValueNotifier<bool> visible = ValueNotifier<bool>(false);
  static bool _dismissed = false;

  static void consider(
    MotionMembershipStatus status, {
    TargetPlatform? platform,
    String appVersion = ostinatoAppVersion,
  }) {
    if (_dismissed) return;
    final wanted = recommendedMinFor(
      status.recommendedMinVersion,
      platform ?? defaultTargetPlatform,
    );
    visible.value = isVersionBelow(appVersion, wanted);
  }

  static void dismiss() {
    _dismissed = true;
    visible.value = false;
  }

  @visibleForTesting
  static void resetForTest() {
    _dismissed = false;
    visible.value = false;
  }
}

class RecommendedUpdateBanner extends StatelessWidget {
  const RecommendedUpdateBanner({super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable: RecommendedUpdateNotice.visible,
    builder: (context, show, _) {
      if (!show) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.only(bottom: OstinatoSpace.md),
        child: TextRow(
          children: [
            Expanded(
              child: Text(uiText(context, SettingsCopy.updateRecommended)),
            ),
            IconButton(
              icon: const Icon(Icons.close),
              tooltip: localized(context, 'Close', 'Kapat'),
              onPressed: RecommendedUpdateNotice.dismiss,
            ),
          ],
        ),
      );
    },
  );
}
