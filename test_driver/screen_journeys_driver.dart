import 'dart:io';

import 'package:integration_test/integration_test_driver_extended.dart';

/// `flutter drive` side of the screen tests: keeps the pictures they take in
/// `build/screen-pictures/`.
Future<void> main() => integrationDriver(
  onScreenshot: (name, bytes, [args]) async {
    final file = File('build/screen-pictures/$name.png');
    await file.create(recursive: true);
    await file.writeAsBytes(bytes);
    return true;
  },
);
