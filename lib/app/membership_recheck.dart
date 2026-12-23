import 'dart:async';

import 'package:flutter/widgets.dart';

/// Asks again by itself while the membership could not be checked (O2-059).
///
/// The app has no signal for "the connection is back", so it asks after
/// [delays] (the last one repeats) and at once when the app comes back to the
/// front. It never asks in the background and stops as soon as [wanted] is
/// false.
class MembershipRecheck with WidgetsBindingObserver {
  MembershipRecheck(this._ask) {
    WidgetsBinding.instance.addObserver(this);
  }

  static const delays = <Duration>[
    Duration(seconds: 5),
    Duration(seconds: 15),
    Duration(seconds: 30),
    Duration(seconds: 60),
  ];

  /// One question. It sets [wanted] to false when it got an answer.
  final Future<void> Function() _ask;

  Timer? _timer;
  int _tries = 0;
  bool _wanted = false;
  bool _asking = false;
  bool _disposed = false;

  bool get wanted => _wanted;
  set wanted(bool value) {
    if (_disposed || value == _wanted) return;
    _wanted = value;
    _tries = 0;
    _schedule();
  }

  void _schedule() {
    _timer?.cancel();
    _timer = null;
    if (!_wanted || _disposed || _asking) return;
    final step = _tries < delays.length ? _tries : delays.length - 1;
    _timer = Timer(delays[step], () => unawaited(_fire()));
  }

  Future<void> _fire() async {
    if (!_wanted || _asking || _disposed) return;
    final state = WidgetsBinding.instance.lifecycleState;
    // In the background: the return to the front asks.
    if (state != null && state != AppLifecycleState.resumed) return;
    _asking = true;
    _tries++;
    try {
      await _ask();
    } on Object {
      // Still not known: asked again.
    } finally {
      _asking = false;
      _schedule();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed || !_wanted || _asking) return;
    _timer?.cancel();
    _tries = 0;
    unawaited(_fire());
  }

  void dispose() {
    _disposed = true;
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
  }
}
