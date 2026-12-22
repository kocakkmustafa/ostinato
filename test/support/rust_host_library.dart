import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Where `flutter test` puts the Rust libraries that `hook/build.dart` builds
/// for this machine: `ostinato_native` (the shipped code) or `ostinato_probe`
/// (samples and the panic probe, tests only).
String rustHostLibraryPath(String name) {
  final (os, ext) = Platform.isMacOS
      ? ('macos', 'dylib')
      : Platform.isLinux
      ? ('linux', 'so')
      : throw UnsupportedError('Only a macOS or Linux host');
  final file = File(
    '${Directory.current.path}/build/native_assets/$os/lib$name.$ext',
  );
  if (!file.existsSync()) {
    fail('Rust library missing: ${file.path} (did the build hook run?)');
  }
  return file.path;
}
