// Loads the Rust bridge, for every part of the app that calls it. It stands
// apart from the practice judge so that a page can load the library without
// reaching for that judge, which only a measuring build may ask (O2-145).
import 'package:ostinato/src/rust/frb_generated.dart';

/// Loads the Rust bridge in the running isolate. Throws when it cannot.
typedef RustBridgeLoader = Future<void> Function();

/// `RustLib` lives once per isolate and refuses a second `init` there.
Future<void> loadRustBridge() async {
  // ignore: invalid_use_of_internal_member
  if (RustLib.instance.initialized) return;
  await RustLib.init();
}
