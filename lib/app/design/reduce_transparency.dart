import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// The iPhone setting "Reduce Transparency" (O2-080). Flutter reports only
/// high contrast, so the app asks the system itself.
///
/// Android has no such setting for users: nothing is asked there, and high
/// contrast alone makes the glass opaque. Without an answer it stays false.
final class ReduceTransparency extends ValueNotifier<bool> {
  ReduceTransparency._() : super(false);

  static final ReduceTransparency instance = ReduceTransparency._();

  static const channel = MethodChannel(
    'com.yulalab.ostinato/reduce_transparency',
  );

  bool _asked = false;

  /// Asks once and then follows the setting while the app runs.
  void follow() {
    if (_asked || defaultTargetPlatform != TargetPlatform.iOS) return;
    _asked = true;
    channel.setMethodCallHandler((call) async {
      if (call.method == 'changed' && call.arguments is bool) {
        value = call.arguments as bool;
      }
    });
    _read();
  }

  Future<void> _read() async {
    try {
      value = await channel.invokeMethod<bool>('read') ?? value;
    } on MissingPluginException {
      // No native side (tests): the glass follows high contrast alone.
    } on PlatformException {
      // As above.
    }
  }

  /// The next [follow] asks again.
  @visibleForTesting
  void debugReset() {
    _asked = false;
    value = false;
  }
}
