import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';

/// SDK-free, consent-gated, identity-free crash record (D-5, OST-007).
///
/// What leaves the device, and nothing else: the error CLASS name and the
/// application's own stack frames (`package:ostinato/...`), in the closed
/// shape `motion-observe` validates. No message, no account id, no e-mail,
/// no path, no file name outside the package, no audio.

/// One network call. Injected so tests use a fake and never touch the network.
abstract interface class CrashReportSender {
  Future<void> send(Uri endpoint, Map<String, String> headers, String body);
}

/// The user's choice to share crash records. The stored choice of the
/// signed-in adult (`account_crash_report_consent.dart`, default no) counts
/// only when `ostinatoCrashReportSenderConfigured` is open; until then
/// `buildReleaseCrashReporter` uses [DeniedCrashReportConsent] and the
/// settings row is hidden.
abstract interface class CrashReportConsent {
  Future<bool> granted();
}

final class DeniedCrashReportConsent implements CrashReportConsent {
  const DeniedCrashReportConsent();
  @override
  Future<bool> granted() async => false;
}

/// Closed-vocabulary filter. Anything that is not clearly the application's
/// own code identifier is dropped, never rewritten. The server refuses a whole
/// report for one name outside these rules (Core
/// `_shared/motion_observation.ts`, O2-097), so they are the same here.
abstract final class CrashReportFilter {
  static const maxFrames = 20;
  static const _maxLine = 99999;
  // A release trace has no column number: `(package:ostinato/a.dart:12)`.
  static final _frameLine = RegExp(
    r'^#\d+\s+(.+?)\s+\((.+?):(\d+)(?::\d+)?\)\s*$',
  );
  static final _file = RegExp(
    r'^package:ostinato/[A-Za-z0-9_-]+(/[A-Za-z0-9_-]+)*\.dart$',
  );
  static final _fn = RegExp(r'^[A-Za-z0-9_.<>$ ]{1,80}$');
  static final _classPattern = RegExp(r'^[A-Za-z0-9_.]{1,80}$');
  // The only spaces a Dart function name has in a trace.
  static final _fnSpaces = RegExp(r'^new |<anonymous closure>');
  // A phone number, an internet address, the start of a UUID, or a long run of
  // letters with a digit in it (an id or a token).
  static final _identity = RegExp(
    r'[0-9](?:[._-]?[0-9]){5,}'
    r'|[0-9]{1,3}(?:\.[0-9]{1,3}){3}'
    r'|[0-9a-fA-F]{8}[._-]?[0-9a-fA-F]{4}[._-]?[0-9a-fA-F]{4}'
    r'|(?=[A-Za-z]*[0-9])[A-Za-z0-9]{16,}',
  );

  static String errorClass(Object error) {
    var name = error.runtimeType.toString();
    final generic = name.indexOf('<');
    if (generic >= 0) name = name.substring(0, generic);
    final safe = _classPattern.hasMatch(name) && !_identity.hasMatch(name);
    return safe ? name : 'Error';
  }

  static List<Map<String, Object>> frames(StackTrace stack) {
    final kept = <Map<String, Object>>[];
    for (final raw in stack.toString().split('\n')) {
      final m = _frameLine.firstMatch(raw.trim());
      if (m == null) continue;
      final fn = m.group(1)!;
      final file = m.group(2)!;
      final line = int.tryParse(m.group(3)!);
      if (line == null || line > _maxLine) continue;
      if (file.length > 120 ||
          !_file.hasMatch(file) ||
          _identity.hasMatch(file)) {
        continue;
      }
      if (!_fn.hasMatch(fn) ||
          fn.replaceAll(_fnSpaces, '').contains(' ') ||
          _identity.hasMatch(fn)) {
        continue;
      }
      kept.add({'file': file, 'line': line, 'fn': fn});
      if (kept.length == maxFrames) break;
    }
    return kept;
  }
}

/// A random per-launch marker (32 lower-case hex). Never stored; the server
/// uses it only to count events per day.
String newCrashDeviceToken([Random? random]) {
  final r = random ?? Random.secure();
  return List.generate(32, (_) => r.nextInt(16).toRadixString(16)).join();
}

final class CrashReporter {
  CrashReporter({
    required this.consent,
    required this.isRestricted,
    required this.sender,
    required this.endpoint,
    required this.appVersion,
    required this.platform,
    required this.deviceToken,
    this.maxPerLaunch = 5,
    this.apiKey = '',
  });

  final CrashReportConsent consent;

  /// What the server asks for: an adult who switched this on. [consent] makes
  /// it true.
  static const permission = 'adult_crash_v1';

  /// True when the device holds an under-13 block or a parental consent that
  /// is still pending (`AgeGateStore`, `ConsentTokenStore`). A failed read
  /// counts as restricted.
  final Future<bool> Function() isRestricted;
  final CrashReportSender sender;
  final Uri endpoint;
  final String appVersion;
  final String platform;
  final String deviceToken;
  final int maxPerLaunch;
  final String apiKey;
  int _sent = 0;

  Future<void> report(Object error, StackTrace? stack) async {
    try {
      if (_sent >= maxPerLaunch) return;
      if (!await consent.granted()) return;
      if (await isRestricted()) return;
      // Asked again last: it may have been switched off, or the account may
      // have changed, while the restriction was read.
      if (!await consent.granted()) return;
      // Errors come in bursts: those ahead of this one have been counted now.
      if (_sent >= maxPerLaunch) return;
      _sent++;
      final body = jsonEncode({
        'deviceToken': deviceToken,
        'appId': 'ostinato',
        'appVersion': appVersion,
        'platform': platform,
        'kind': 'crash',
        'permission': permission,
        'errorClass': CrashReportFilter.errorClass(error),
        'frames': CrashReportFilter.frames(stack ?? StackTrace.empty),
      });
      await sender.send(endpoint, {
        'content-type': 'application/json',
        if (apiKey.isNotEmpty) 'apikey': apiKey,
      }, body);
    } on Object {
      // Reporting must never raise an error of its own.
    }
  }

  /// Hook for the start-up failure (`AccountStartupFailure` branch in main).
  Future<void> reportStartupFailure(Object error, StackTrace stack) =>
      report(error, stack);

  /// Chains onto `FlutterError.onError` and `PlatformDispatcher.onError`;
  /// the previous handlers still run. Returns a function that restores them.
  VoidCallback install() {
    final previousFlutter = FlutterError.onError;
    final previousDispatcher = PlatformDispatcher.instance.onError;
    FlutterError.onError = (details) {
      report(details.exception, details.stack);
      if (previousFlutter != null) {
        previousFlutter(details);
      } else {
        FlutterError.presentError(details);
      }
    };
    PlatformDispatcher.instance.onError = (error, stack) {
      report(error, stack);
      return previousDispatcher?.call(error, stack) ?? false;
    };
    return () {
      FlutterError.onError = previousFlutter;
      PlatformDispatcher.instance.onError = previousDispatcher;
    };
  }
}

/// The sender while the flag is closed: sends nothing. With
/// [DeniedCrashReportConsent] nothing reaches it anyway.
final class NoNetworkCrashReportSender implements CrashReportSender {
  const NoNetworkCrashReportSender();
  @override
  Future<void> send(
    Uri endpoint,
    Map<String, String> headers,
    String body,
  ) async {}
}
