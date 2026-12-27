import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:permission_handler/permission_handler.dart';

import 'practice_audio_root.dart';

/// Asks for the microphone before a tap's capture action is minted.
///
/// A [PracticeAudioCaptureAction] is valid for one visibility epoch, and the
/// system permission prompt always ends that epoch (the app resigns active
/// while or after the prompt is dismissed). Minting before the prompt made the
/// first start after "Allow" fail, so the learner had to tap again.
///
/// Here the prompt comes first and mints nothing. After a grant, the action is
/// minted only once the app is foreground and its lifecycle has been quiet for
/// [quiet]; minting still goes through the owner's own checks (same top route,
/// identity and foreground). If the app reached the background while the
/// prompt was up, or the widget is gone, nothing starts: the learner taps
/// again. A denial is handed to the controller, which reports it. If the
/// status query itself never returns (OST-271), the claim is released after
/// [statusTimeout] and the tap ends as a retriable denial; a late answer is
/// ignored.
abstract final class MicPermissionGate {
  static Future<PermissionStatus> Function() status = _status;
  static Future<PermissionStatus> Function() request = _request;
  static Duration quiet = const Duration(milliseconds: 800);
  static Duration timeout = const Duration(seconds: 4);

  /// OST-271: how long the gate waits for `status()`. The plugin answers in
  /// milliseconds (one synchronous platform call); a channel that never
  /// answers must not keep the claim forever. On expiry nothing starts
  /// without permission: the tap ends as a retriable denial. 3 s matches the
  /// audio controller's native-call bound and stays under [timeout].
  static Duration statusTimeout = const Duration(seconds: 3);

  /// O2-067: how long a permission question may stay without an answer while
  /// the app is in front. The system's window takes the app out of the front,
  /// so it is never cut off, however long the learner reads; what ends is a
  /// question that shows no window and gives no answer. 10 s is the limit the
  /// stage already gives a start that was lost at this question.
  static Duration requestTimeout = const Duration(seconds: 10);

  /// Set once a grant is seen. iOS and Android end the process when the
  /// microphone permission is revoked, so it cannot go stale; while set, a
  /// tap mints and starts synchronously, exactly as before this gate.
  static bool knownGranted = false;

  static bool _pending = false;

  /// The gate's own non-granted answer, handed to the `start` of the SAME tap
  /// (OST-263). Set only around that `start` call and cleared in a `finally`,
  /// so it can never reach a later start.
  static PermissionStatus? _handoff;

  /// Who wrote [_handoff]; only that call may clear it.
  static Object? _handoffOwner;

  static Future<PermissionStatus> _status() => Permission.microphone.status;
  static Future<PermissionStatus> _request() => Permission.microphone.request();

  /// The capture controller's default permission request. While the gate hands
  /// over a denial for this tap it returns that answer (consumed once) and asks
  /// nothing: a tap is at most one request. On Android a request after a first
  /// denial shows the system dialog again, so asking twice in one tap turned two
  /// "Don't allow" into a permanent denial. Without a handoff (direct starts)
  /// it is the plain request. After a known grant no window can come, only the
  /// plugin's answer: it has the bound of `status()`, and a [TimeoutException]
  /// ends the start (O2-067).
  static Future<PermissionStatus> requestForController() {
    final handed = _handoff;
    if (handed != null) {
      _handoff = null;
      return Future<PermissionStatus>.value(handed);
    }
    if (knownGranted) return _request().timeout(statusTimeout);
    return _answerTo(_request);
  }

  /// The answer to [ask], or a retriable denial once the app has been in front
  /// for [requestTimeout] without one. A late answer is ignored.
  static Future<PermissionStatus> _answerTo(
    Future<PermissionStatus> Function() ask,
  ) async {
    final silence = _SilenceInFront(requestTimeout)..attach();
    try {
      return await Future.any([
        ask(),
        silence.over.then((_) => PermissionStatus.denied),
      ]);
    } finally {
      silence.detach();
    }
  }

  /// The denial handed over for this tap, consumed once, or null (O2-065). The
  /// controller reports it without a capture action: right after "Don't allow"
  /// the app is not in front yet, so no action exists, and a denial opens
  /// nothing that would need one.
  static PermissionStatus? takeHandedDenial() {
    final handed = _handoff;
    _handoff = null;
    return handed;
  }

  @visibleForTesting
  static void resetForTest() {
    status = _status;
    request = _request;
    quiet = const Duration(milliseconds: 800);
    timeout = const Duration(seconds: 4);
    statusTimeout = const Duration(seconds: 3);
    requestTimeout = const Duration(seconds: 10);
    knownGranted = false;
    _pending = false;
    _handoff = null;
    _handoffOwner = null;
  }

  /// Runs [start] with a capture action for [context]; see the class comment.
  /// [mint] defaults to [PracticeAudioCaptureScope.actionFor]. With [skip]
  /// (the debug fake microphone) no permission is asked. The learner can go on
  /// while the gate waits: the tap is over once another page lies on top or
  /// [wanted] turns false, and nothing starts or is reported for it (O2-065).
  static Future<void> startAfterPermission(
    BuildContext context,
    Future<void> Function(PracticeAudioCaptureAction? action) start, {
    PracticeAudioCaptureAction? Function(BuildContext context)? mint,
    bool Function()? wanted,
    bool skip = false,
  }) {
    final mintFor = mint ?? PracticeAudioCaptureScope.actionFor;
    final route = ModalRoute.of(context);
    final onTop = route?.isCurrent ?? false;
    return run(
      mounted: () =>
          context.mounted &&
          (!onTop || route!.isCurrent) &&
          (wanted?.call() ?? true),
      mint: () => mintFor(context),
      refresh: () => PracticeAudioCaptureScope.refreshFor(context),
      closed: () => PracticeAudioCaptureScope.closedFor(context),
      start: start,
      skip: skip,
    );
  }

  /// [startAfterPermission] without a [BuildContext]. [refresh] reads the state
  /// a new action needs right before the mint (O2-065); its false ends the tap
  /// without a start, null means there is nothing to wait for. [closed] is
  /// asked right before the question (O2-057): false, and nothing is asked.
  @visibleForTesting
  static Future<void> run({
    required bool Function() mounted,
    required PracticeAudioCaptureAction? Function() mint,
    required Future<void> Function(PracticeAudioCaptureAction? action) start,
    Future<bool>? Function()? refresh,
    Future<bool>? Function()? closed,
    bool skip = false,
  }) async {
    if (_pending) return;
    if (knownGranted || skip) {
      final read = skip ? null : refresh?.call();
      if (read != null) {
        _pending = true;
        try {
          if (!await read) return;
        } finally {
          _pending = false;
        }
        if (!mounted()) return;
      }
      await start(mint());
      return;
    }
    // OST-266: claim the gate BEFORE awaiting `status()`. A second call that
    // arrives while `status()` is pending must be dropped here, not slip through
    // to open its own request or start (two requests at once make Android's
    // second one fail; two starts double-start). `holding` is true only while
    // THIS call owns the claim, so the `finally` never clears a later caller's.
    _pending = true;
    var holding = true;
    _LifecycleWatch? watch;
    try {
      PermissionStatus before;
      var statusTimedOut = false;
      try {
        before = await status().timeout(statusTimeout);
      } on TimeoutException {
        // OST-271: the platform channel never answered. This MUST be caught
        // before the `on Object` below: that branch means "no plugin" and
        // grants. A timeout is the opposite: safe side = denied, so nothing
        // starts without permission. A late answer is ignored (nobody reads it).
        statusTimedOut = true;
        before = PermissionStatus.denied;
      } on PlatformException {
        // YENI-42: the plugin is there but the platform call failed. That is
        // not a grant: safe side = denied, handled like the timeout below
        // (the controller reports the retriable denial; no `request()`).
        statusTimedOut = true;
        before = PermissionStatus.denied;
      } on MissingPluginException {
        // No plugin (headless test, desktop without the plugin): the old
        // ordering.
        before = PermissionStatus.granted;
      } on Object {
        // Any other error keeps the pre-YENI-42 behaviour (OST-266 pins it).
        before = PermissionStatus.granted;
      }
      if (before.isGranted) knownGranted = true;
      if (!mounted()) return;
      if (statusTimedOut) {
        // No `request()` (no second window) and no lifecycle watch: the
        // controller reports the existing retriable denial from this answer.
        // The claim is released by the `finally` below.
        await _startWithDenial(PermissionStatus.denied, mint, start);
        return;
      }
      if (before.isPermanentlyDenied || before.isRestricted) {
        // iOS after a refusal: no window comes any more. The same way as every
        // other refusal, so that a native fault cannot hide it (O2-065).
        await _startWithDenial(before, mint, start);
        return;
      }
      if (before.isGranted) {
        // No prompt is shown on this path, and `start` has always run outside
        // the claim (a tap during a slow `start` is not swallowed): release
        // before it.
        final read = refresh?.call();
        if (read != null && !await read) return;
        if (!mounted()) return;
        _pending = false;
        holding = false;
        await start(mint());
        return;
      }
      if (!(await closed?.call() ?? true) || !mounted()) return;
      watch = _LifecycleWatch()..attach();
      PermissionStatus after;
      try {
        after = await _answerTo(request);
      } on PlatformException {
        // The question failed (Android: one is already open). Not a grant, and
        // not a silent end of the tap either, as with `status()` above.
        after = PermissionStatus.denied;
      }
      if (!mounted()) return;
      if (!after.isGranted) {
        // The controller shows the denial from THIS answer; it does not ask
        // again (a second request would show a second dialog on Android).
        await _startWithDenial(after, mint, start);
        return;
      }
      knownGranted = true;
      if (!await watch.settled(quiet: quiet, timeout: timeout)) return;
      if (!mounted()) return;
      final read = refresh?.call();
      if (read != null && !await read) return;
      if (!mounted()) return;
      await start(mint());
    } finally {
      watch?.detach();
      if (holding) _pending = false;
    }
  }

  /// Runs `start` with the gate's own non-granted [answer] handed to the SAME
  /// tap (OST-263). First writer wins and only its owner clears it: a second
  /// call that slipped past the gate must not overwrite or wipe this tap's
  /// answer. Shared by the denial path (after `request()`) and the
  /// `status()` timeout path (OST-271).
  static Future<void> _startWithDenial(
    PermissionStatus answer,
    PracticeAudioCaptureAction? Function() mint,
    Future<void> Function(PracticeAudioCaptureAction? action) start,
  ) async {
    final Object mine = Object();
    if (_handoff == null) {
      _handoff = answer;
      _handoffOwner = mine;
    }
    try {
      await start(mint());
    } finally {
      if (identical(_handoffOwner, mine)) {
        _handoff = null;
        _handoffOwner = null;
      }
    }
  }
}

/// Ends [over] when the app was in front for [limit] in one piece.
final class _SilenceInFront with WidgetsBindingObserver {
  _SilenceInFront(this.limit);

  final Duration limit;
  final _over = Completer<void>();
  Timer? _timer;

  Future<void> get over => _over.future;

  void attach() {
    WidgetsBinding.instance.addObserver(this);
    _measure(WidgetsBinding.instance.lifecycleState);
  }

  void detach() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
  }

  void _measure(AppLifecycleState? state) {
    _timer?.cancel();
    if (state != null && state != AppLifecycleState.resumed) return;
    _timer = Timer(limit, () {
      if (!_over.isCompleted) _over.complete();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) => _measure(state);
}

enum _Wake { changed, quiet, timeout }

final class _LifecycleWatch with WidgetsBindingObserver {
  bool _attached = false;
  bool _leftForeground = false;
  Completer<_Wake>? _wake;

  void attach() {
    if (_attached) return;
    WidgetsBinding.instance.addObserver(this);
    _attached = true;
  }

  void detach() {
    if (!_attached) return;
    WidgetsBinding.instance.removeObserver(this);
    _attached = false;
  }

  void _fire(_Wake why) {
    final wake = _wake;
    if (wake != null && !wake.isCompleted) wake.complete(why);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      _leftForeground = true;
    }
    _fire(_Wake.changed);
  }

  /// True once the app is resumed and no lifecycle change has arrived for
  /// [quiet]; false if it reached the background since [attach] or [timeout]
  /// passed first.
  Future<bool> settled({
    required Duration quiet,
    required Duration timeout,
  }) async {
    var timedOut = false;
    final deadline = Timer(timeout, () {
      timedOut = true;
      _fire(_Wake.timeout);
    });
    try {
      while (!_leftForeground && !timedOut) {
        final state = WidgetsBinding.instance.lifecycleState;
        final resumed = state == null || state == AppLifecycleState.resumed;
        final wake = _wake = Completer<_Wake>();
        final quietTimer = resumed
            ? Timer(quiet, () => _fire(_Wake.quiet))
            : null;
        final why = await wake.future;
        quietTimer?.cancel();
        if (why == _Wake.quiet) return !_leftForeground;
      }
      return false;
    } finally {
      deadline.cancel();
      _wake = null;
    }
  }
}
