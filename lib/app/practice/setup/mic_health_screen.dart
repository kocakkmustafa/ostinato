import 'dart:async';

import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../app_locale.dart';
import '../../app_theme.dart';
import '../../design/ostinato_theme.dart';
import '../../design/ostinato_tokens.dart';
import '../../design/widgets.dart';
import '../../ui_copy.dart';
import '../loop/hearing_hint.dart';
import '../loop/hearing_hint_copy.dart';
import 'audio_environment.dart';
import 'mic_health_copy.dart';
import 'setup_wizard_screen.dart' show setupWarningText;

/// YENI-21: "Mikrofon sagligi". The "I couldn't hear you" rescue hints in one
/// place, with an honest look at what the app can see right now: microphone
/// access and the detected setup warnings. Read only: nothing is changed,
/// nothing is stored or sent, no capture starts. When something cannot be
/// read, the screen says so instead of guessing.
class MicrophoneHealthScreen extends StatefulWidget {
  const MicrophoneHealthScreen({
    super.key,
    this.probe = const AudioEnvironmentProbe(),
    this.readPermission,
    this.openSettings,
  });

  final AudioEnvironmentProbe probe;

  /// The microphone access now; null when it cannot be read. Defaults to the
  /// system status (tests inject a fake).
  final Future<PermissionStatus?> Function()? readPermission;

  /// Opens the system Settings of the app (tests inject a fake).
  final Future<bool> Function()? openSettings;

  @override
  State<MicrophoneHealthScreen> createState() => _MicrophoneHealthScreenState();
}

class _MicrophoneHealthScreenState extends State<MicrophoneHealthScreen> {
  bool _loaded = false;
  PermissionStatus? _permission;
  AudioEnvironment _env = AudioEnvironment.unknown;
  List<SetupWarning> _warnings = const [];

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    PermissionStatus? permission;
    try {
      permission = await (widget.readPermission ?? _systemStatus)().timeout(
        const Duration(seconds: 3),
      );
    } on Object {
      permission = null;
    }
    final env = await widget.probe.read();
    if (!mounted) return;
    setState(() {
      _permission = permission;
      _env = env;
      _warnings = setupWarnings(env);
      _loaded = true;
    });
  }

  static Future<PermissionStatus?> _systemStatus() =>
      Permission.microphone.status;

  @override
  Widget build(BuildContext context) {
    final palette = OstinatoPalette.of(context);
    return Scaffold(
      backgroundColor: palette.surface,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            OstinatoSpace.xlMinus,
            OstinatoSpace.mdPlus,
            OstinatoSpace.xlMinus,
            OstinatoSpace.xxl,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              GlassIconButton(
                icon: '‹',
                semanticLabel: localized(context, 'Back', 'Geri'),
                onTap: () => Navigator.of(context).pop(),
              ),
              const SizedBox(height: OstinatoSpace.xl),
              Semantics(
                header: true,
                child: Text(
                  uiText(context, MicHealthCopy.title),
                  key: const Key('mic-health-title'),
                  style: hankenText(
                    size: OstinatoType.display,
                    weight: FontWeight.w600,
                    height: 1.1,
                  ),
                ),
              ),
              const SizedBox(height: OstinatoSpace.md),
              Text(
                uiText(context, MicHealthCopy.intro),
                style: hankenText(size: OstinatoType.body, height: 1.45),
              ),
              const SizedBox(height: OstinatoSpace.xl),
              if (_loaded) ..._now(context, palette),
              const SizedBox(height: OstinatoSpace.xl),
              _heading(context, MicHealthCopy.tipsHeading),
              for (final hint in HearingHint.values)
                if (hint != HearingHint.permission &&
                    (hint != HearingHint.micMode || _ios(context)))
                  Padding(
                    padding: const EdgeInsets.only(top: OstinatoSpace.sm),
                    child: GlassCard(
                      padding: const EdgeInsets.all(OstinatoSpace.md),
                      child: Text(
                        uiText(context, HearingHintCopy.forHint(hint)),
                        key: Key('mic-health-tip-${hint.name}'),
                        style: hankenText(
                          size: OstinatoType.small,
                          height: 1.4,
                        ),
                      ),
                    ),
                  ),
            ],
          ),
        ),
      ),
    );
  }

  /// Mic Mode (Control Center) exists on iOS only. When the platform could
  /// not be read, the app's own platform decides (like the setup wizard).
  bool _ios(BuildContext context) =>
      _env.platform == 'ios' ||
      (!_env.isKnown && Theme.of(context).platform == TargetPlatform.iOS);

  Widget _heading(BuildContext context, UiCopy copy) => Semantics(
    header: true,
    child: Text(
      uiText(context, copy),
      style: hankenText(size: OstinatoType.lead, weight: FontWeight.w600),
    ),
  );

  List<Widget> _now(BuildContext context, OstinatoPalette palette) {
    final denied =
        _permission?.isDenied == true ||
        _permission?.isPermanentlyDenied == true;
    final permissionText = switch (_permission) {
      final p? when p.isGranted => MicHealthCopy.permissionOn,
      _ when denied => HearingHintCopy.permission,
      PermissionStatus.restricted => MicHealthCopy.permissionRestricted,
      // Not read, limited, provisional: nothing is claimed.
      _ => MicHealthCopy.permissionUnknown,
    };
    // "Nothing unusual" is claimed only for what was actually read: the iOS
    // Mic Mode and the audio route. Android has no Mic Mode, and an
    // unreadable environment says so instead.
    final cleanClaim =
        _env.isKnown &&
        _env.platform == 'ios' &&
        _env.micMode != MicMode.unknown &&
        _warnings.isEmpty;
    return <Widget>[
      _heading(context, MicHealthCopy.nowHeading),
      const SizedBox(height: OstinatoSpace.sm),
      Text(
        uiText(context, permissionText),
        key: const Key('mic-health-permission'),
        style: hankenText(size: OstinatoType.body, height: 1.45),
      ),
      if (denied)
        TextButton(
          key: const Key('mic-health-open-settings'),
          style: TextButton.styleFrom(
            minimumSize: const Size(48, 48),
            padding: const EdgeInsets.symmetric(horizontal: OstinatoSpace.sm),
          ),
          onPressed: () =>
              unawaited((widget.openSettings ?? openAppSettings)()),
          child: Text(uiText(context, HearingHintCopy.openSettings)),
        ),
      for (final w in _warnings)
        Padding(
          padding: const EdgeInsets.only(top: OstinatoSpace.sm),
          child: Text(
            setupWarningText(context, w),
            key: Key('mic-health-warning-${w.name}'),
            style: hankenText(size: OstinatoType.small, color: palette.warnInk),
          ),
        ),
      if (!_env.isKnown)
        Padding(
          padding: const EdgeInsets.only(top: OstinatoSpace.sm),
          child: Text(
            uiText(context, MicHealthCopy.settingsUnreadable),
            key: const Key('mic-health-unreadable'),
            style: hankenText(size: OstinatoType.body, height: 1.45),
          ),
        ),
      if (cleanClaim)
        Padding(
          padding: const EdgeInsets.only(top: OstinatoSpace.sm),
          child: Text(
            uiText(context, MicHealthCopy.nothingDetected),
            key: const Key('mic-health-nothing'),
            style: hankenText(size: OstinatoType.body, height: 1.45),
          ),
        ),
    ];
  }
}
