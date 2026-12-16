import '../ostinato_release_policy.dart';
import 'crash_report.dart';

/// The release's reporter. With the flag closed the consent answers no; the
/// sender always sends nothing and the endpoint is empty in this release.
CrashReporter buildReleaseCrashReporter({
  bool senderConfigured = ostinatoCrashReportSenderConfigured,
  required CrashReportConsent storedConsent,
  required Future<bool> Function() isRestricted,
  required String appVersion,
  required String platform,
  required String deviceToken,
}) => CrashReporter(
  consent: senderConfigured ? storedConsent : const DeniedCrashReportConsent(),
  isRestricted: isRestricted,
  sender: const NoNetworkCrashReportSender(),
  endpoint: Uri(),
  appVersion: appVersion,
  platform: platform,
  deviceToken: deviceToken,
);
