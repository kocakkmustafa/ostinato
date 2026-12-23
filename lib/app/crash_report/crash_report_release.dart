import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart' show FunctionsClient;

import '../ostinato_release_policy.dart';
import 'crash_report.dart';

/// The release's reporter. With the flag closed, or without a safe address,
/// the consent answers no, the sender sends nothing and the endpoint is empty.
CrashReporter buildReleaseCrashReporter({
  bool senderConfigured = ostinatoCrashReportSenderConfigured,
  String url = const String.fromEnvironment('MOTION_SUPABASE_URL'),
  String publishableKey = const String.fromEnvironment(
    'MOTION_SUPABASE_PUBLISHABLE_KEY',
  ),
  required CrashReportConsent storedConsent,
  required Future<bool> Function() isRestricted,
  required String appVersion,
  required String platform,
  required String deviceToken,
}) {
  final endpoint = senderConfigured
      ? observationEndpoint(url, publishableKey)
      : null;
  final open = endpoint != null;
  return CrashReporter(
    consent: open ? storedConsent : const DeniedCrashReportConsent(),
    isRestricted: isRestricted,
    sender: open
        ? const FunctionCrashReportSender()
        : const NoNetworkCrashReportSender(),
    endpoint: endpoint ?? Uri(),
    apiKey: open ? publishableKey : '',
    appVersion: appVersion,
    platform: platform,
    deviceToken: deviceToken,
  );
}

/// Where reports and usage events go; null without a key or a safe address.
Uri? observationEndpoint(String url, String publishableKey) {
  final server = Uri.tryParse(url);
  final safe =
      publishableKey.isNotEmpty &&
      server != null &&
      server.host.isNotEmpty &&
      (server.scheme == 'https' || server.host == '127.0.0.1');
  return safe ? server.resolve('/functions/v1/motion-observe') : null;
}

/// Sends one report once: no repeat, no queue, cut off after [timeout], or
/// when [stop] completes; what has left by then cannot be called back. It has
/// its own client on purpose. The account's client would add the session of
/// the signed-in person; this one knows only the headers it is given.
final class FunctionCrashReportSender implements CrashReportSender {
  const FunctionCrashReportSender({
    this.timeout = const Duration(seconds: 10),
    this.stop,
  });

  final Duration timeout;

  /// Asked once for each report.
  final Future<void> Function()? stop;

  @override
  Future<void> send(
    Uri endpoint,
    Map<String, String> headers,
    String body,
  ) async {
    final cut = Completer<void>();
    void close([void _]) => cut.isCompleted ? null : cut.complete();
    unawaited(stop?.call().then(close));
    final address = '$endpoint';
    final slash = address.lastIndexOf('/');
    final client = FunctionsClient(address.substring(0, slash), headers);
    try {
      await client
          .invoke(
            address.substring(slash + 1),
            body: body,
            abortSignal: cut.future,
          )
          .timeout(
            timeout,
            onTimeout: () {
              close();
              throw TimeoutException('crash report');
            },
          );
    } finally {
      await client.dispose();
    }
  }
}
