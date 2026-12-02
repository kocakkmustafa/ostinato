import 'dart:async';

import 'package:flutter/widgets.dart';

import 'own_recording.dart';

/// Discards the own take (RAM buffer and temp file) when the app leaves the
/// foreground. Attach from a State's initState, detach in dispose.
///
/// Wired to the practice screen's own-recording path (OST-024, Ses): the
/// screen attaches it for the session controller's recorder, whatever the
/// stored setting says, and detaches it when it closes.
final class RecorderBackgroundGuard with WidgetsBindingObserver {
  RecorderBackgroundGuard(this.recorder);
  final OwnRecorder recorder;

  void attach() => WidgetsBinding.instance.addObserver(this);
  void detach() => WidgetsBinding.instance.removeObserver(this);

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // `inactive` is a permission dialog or the notification shade: the run
    // is still in the foreground, so it must not be deleted.
    switch (state) {
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
      case AppLifecycleState.detached:
        unawaited(recorder.discard());
      case AppLifecycleState.resumed:
      case AppLifecycleState.inactive:
        break;
    }
  }
}
