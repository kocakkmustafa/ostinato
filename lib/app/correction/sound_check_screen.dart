import 'dart:async';

import 'package:flutter/material.dart';
import 'package:ostinato_audio/ostinato_audio.dart';

import '../app_locale.dart';
import '../audio/audio_input_controller.dart';
import '../app_theme.dart';
import '../design/ostinato_theme.dart';
import '../design/ostinato_tokens.dart';
import '../design/text_row.dart';
import '../design/widgets.dart';
import '../practice/practice_audio_input.dart';
import '../practice/setup/audio_environment.dart';
import '../practice/setup/setup_audio_controller.dart';
import '../practice/setup/setup_profile_store.dart';
import '../ui_copy.dart';
import 'correction_copy.dart';
import 'sound_check.dart';

/// The first-use sound check: room noise, whether the microphone hears a note,
/// and what the audio route means. It measures with the room step of the setup
/// wizard, so its result is the one the wizard keeps; no audio is stored.
class SoundCheckScreen extends StatefulWidget {
  const SoundCheckScreen({
    super.key,
    required this.store,
    this.audioFactory,
    this.environment = const AudioEnvironmentProbe(),
  });

  final SetupProfileStore store;

  /// Tests inject a capture controller on a fake channel.
  final AudioInputController Function()? audioFactory;
  final AudioEnvironmentProbe environment;

  @override
  State<SoundCheckScreen> createState() => _SoundCheckScreenState();
}

class _SoundCheckScreenState extends State<SoundCheckScreen> {
  late final AudioInputController _audio =
      widget.audioFactory?.call() ?? createPracticeAudioInput();
  late final SetupAudioController _measure = SetupAudioController(
    audio: _audio,
    store: widget.store,
    environment: widget.environment,
  );
  AudioEnvironment _env = AudioEnvironment.unknown;

  @override
  void initState() {
    super.initState();
    _measure.addListener(_changed);
    unawaited(
      widget.environment.read().then((env) {
        if (mounted) setState(() => _env = env);
      }),
    );
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _measure.removeListener(_changed);
    unawaited(_measure.cancel());
    _measure.dispose();
    if (widget.audioFactory == null) unawaited(_audio.dispose());
    super.dispose();
  }

  void _start() => unawaited(
    startPracticeCapture(
      context,
      (action) => _measure.measureRoom(captureAction: action),
      wanted: () => mounted,
    ),
  );

  /// Null while there is nothing to report yet.
  SoundCheck? get _result {
    if (_measure.failure == 'permission') {
      return SoundCheck.of(microphoneAllowed: false);
    }
    if (_measure.phase != SetupAudioPhase.done) return null;
    return SoundCheck.of(
      microphoneAllowed: true,
      floorDb: _measure.floorDb,
      heard: _measure.room?.heard,
      route: calibrationRouteOf(AudioRoute.unknown, _env),
    );
  }

  static UiCopy _copyOf(SoundFinding finding) => switch (finding) {
    SoundFinding.microphoneNotAllowed => CorrectionCopy.micNotAllowed,
    SoundFinding.nothingHeard => CorrectionCopy.nothingHeard,
    SoundFinding.roomLoud => CorrectionCopy.roomLoud,
    SoundFinding.roomSomeNoise => CorrectionCopy.roomSomeNoise,
    SoundFinding.bluetoothAudio => CorrectionCopy.bluetooth,
    SoundFinding.noHeadphones => CorrectionCopy.noHeadphones,
  };

  @override
  Widget build(BuildContext context) {
    final result = _result;
    final status = switch (_measure.phase) {
      SetupAudioPhase.starting ||
      SetupAudioPhase.roomQuiet => CorrectionCopy.checkQuiet,
      SetupAudioPhase.roomPlay => CorrectionCopy.checkPlay,
      SetupAudioPhase.failed when result == null => CorrectionCopy.checkFailed,
      _ => null,
    };
    return Scaffold(
      backgroundColor: OstinatoPalette.of(context).surface,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(OstinatoSpace.lg),
          children: [
            TextRow(
              children: [
                GlassIconButton(
                  key: const Key('sound-check-back'),
                  icon: '‹',
                  semanticLabel: localized(context, 'Back', 'Geri'),
                  onTap: () => Navigator.of(context).pop(),
                ),
                const SizedBox(width: OstinatoSpace.md),
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      uiText(context, CorrectionCopy.checkTitle),
                      style: hankenText(
                        size: OstinatoType.leadPlus,
                        weight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: OstinatoSpace.mdPlus),
            if (status != null)
              Semantics(
                liveRegion: true,
                child: Text(
                  uiText(context, status),
                  key: const Key('sound-check-status'),
                ),
              ),
            if (result != null)
              Semantics(
                liveRegion: true,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (result.ready)
                      Text(
                        uiText(context, CorrectionCopy.checkReady),
                        key: const Key('sound-check-ready'),
                      ),
                    for (final finding in result.findings)
                      Text(uiText(context, _copyOf(finding))),
                  ],
                ),
              ),
            const SizedBox(height: OstinatoSpace.md),
            if (!_measure.busy)
              FilledButton(
                key: const Key('sound-check-start'),
                onPressed: _start,
                child: Text(
                  result == null && _measure.phase != SetupAudioPhase.failed
                      ? uiText(context, CorrectionCopy.checkStart)
                      : localized(context, 'Try again', 'Tekrar dene'),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
