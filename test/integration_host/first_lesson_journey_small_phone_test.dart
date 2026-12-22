import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';

import '../../integration_test/first_lesson_journey_test.dart' as suite;
import 'support/host_platform.dart';

/// The first-lesson journey on a 320x568 screen, where the lesson row is below
/// the fold. A file of its own: the production start runs once per process.
void main() {
  useFreshInstall();
  setUp(() {
    final view =
        TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
    view
      ..physicalSize = const Size(320, 568)
      ..devicePixelRatio = 1;
    addTearDown(view.reset);
  });
  suite.main(boot: bootOnHost);
}
