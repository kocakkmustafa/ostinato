import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart'
    show openAppSettings;

import '../app_theme.dart';
import '../audio/practice_audio_root.dart';
import '../design/ostinato_theme.dart';
import '../design/ostinato_tokens.dart';
import '../design/widgets.dart';
import '../practice/loop/hearing_hint_copy.dart';
import '../practice/loop/reference_listen.dart';
import '../ui_copy.dart';
import 'first_minutes_controller.dart';
import 'first_minutes_copy.dart';
import 'rhythm_tap_analysis.dart';

/// OST-P0-05 "first three minutes": shown once, right after the welcome of a
/// first launch (O2-074). Every step has a direct way to the lesson.
///
/// Three starting points; "Tap the rhythm" never asks for the microphone.
/// "Use your voice" asks at the moment of use and falls back, without blame,
/// to tapping. "I have an instrument" goes straight to the lesson.
/// Tap times are measured on this device from touch events and kept in
/// memory only; nothing is recorded, saved or sent.
class FirstThreeMinutesScreen extends StatefulWidget {
  const FirstThreeMinutesScreen({
    super.key,
    required this.onDone,
    this.portBuilder,
    this.nowUs,
    this.padFocusNode,
  });

  /// Test seam: the focus node of the tap pad (so a test can count focus
  /// requests). Production leaves it null; the pad then owns its own node.
  final FocusNode? padFocusNode;

  /// Leaves for the stage and its first lesson (instrument path, skip,
  /// "Go to practice"). The flow does not come back after it.
  final VoidCallback onDone;

  /// The output-only playback path; defaults to the audio root of the route.
  final ReferencePlaybackPort? Function(BuildContext context)? portBuilder;

  /// Test seam for the tap clock (microseconds).
  final int Function()? nowUs;

  @override
  State<FirstThreeMinutesScreen> createState() =>
      _FirstThreeMinutesScreenState();
}

class _FirstThreeMinutesScreenState extends State<FirstThreeMinutesScreen> {
  late final FirstMinutesController _c = FirstMinutesController(
    nowUs: widget.nowUs,
  );

  @override
  void initState() {
    super.initState();
    _c.addListener(_rebuild);
    _life = AppLifecycleListener(onResume: () => unawaited(_c.rereadVoice()));
  }

  late final AppLifecycleListener _life;

  void _rebuild() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _life.dispose();
    _c.removeListener(_rebuild);
    _c.dispose();
    super.dispose();
  }

  ReferencePlaybackPort? get _port => widget.portBuilder != null
      ? widget.portBuilder!(context)
      : ReferenceRoutePort.of(context);

  @override
  Widget build(BuildContext context) {
    final palette = OstinatoPalette.of(context);
    final scaffold = Scaffold(
      backgroundColor: palette.shell,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: SingleChildScrollView(
              // Each step starts at its top.
              key: ValueKey<FirstMinutesStage>(_c.stage),
              padding: const EdgeInsets.fromLTRB(
                OstinatoSpace.xlMinus,
                OstinatoSpace.lgPlus,
                OstinatoSpace.xlMinus,
                OstinatoSpace.xlPlus,
              ),
              child: switch (_c.stage) {
                FirstMinutesStage.choose => _choose(context),
                FirstMinutesStage.voice => _voice(context),
                FirstMinutesStage.rhythm => _rhythm(context),
                FirstMinutesStage.variation => _variation(context),
                FirstMinutesStage.summary => _summary(context),
              },
            ),
          ),
        ),
      ),
    );
    // This page is the root: the system's back would close the app from an
    // inner step. There it means the same as the step's own "Back".
    return PopScope(
      canPop: _c.stage == FirstMinutesStage.choose,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _c.backToChoice();
      },
      child: scaffold,
    );
  }

  Widget _title(BuildContext context, UiCopy copy, Key key) => Semantics(
    header: true,
    child: Text(
      uiText(context, copy),
      key: key,
      style: hankenText(
        size: OstinatoType.display,
        weight: FontWeight.w600,
        height: 1.12,
      ),
    ),
  );

  /// The direct way to the lesson, under the action of an inner step.
  Widget _toPractice(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: OstinatoSpace.sm),
    child: TextButton(
      key: const Key('fm-practice'),
      onPressed: widget.onDone,
      child: Text(uiText(context, FirstMinutesCopy.openLibrary)),
    ),
  );

  Widget _body(BuildContext context, UiCopy copy, {Key? key}) => Text(
    uiText(context, copy),
    key: key,
    style: hankenText(
      size: OstinatoType.bodyPlus,
      height: 1.55,
      color: OstinatoPalette.of(context).textBody,
    ),
  );

  Widget _gap([double h = OstinatoSpace.mdPlus]) => SizedBox(height: h);

  Widget _backButton(BuildContext context) => Align(
    alignment: AlignmentDirectional.centerStart,
    child: TextButton.icon(
      key: const Key('first-minutes-back'),
      onPressed: _c.backToChoice,
      icon: const Icon(Icons.arrow_back, size: 18),
      label: Text(uiText(context, FirstMinutesCopy.back)),
    ),
  );

  // ── choose ────────────────────────────────────────────────────────────
  Widget _choose(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: <Widget>[
      _title(
        context,
        FirstMinutesCopy.choiceTitle,
        const Key('fm-choice-title'),
      ),
      _gap(OstinatoSpace.sm),
      _body(context, FirstMinutesCopy.choiceHint),
      _gap(OstinatoSpace.lgPlus),
      _ChoiceCard(
        key: const Key('fm-choice-tap'),
        icon: Icons.touch_app_outlined,
        title: uiText(context, FirstMinutesCopy.tapTitle),
        body: uiText(context, FirstMinutesCopy.tapBody),
        onTap: _c.chooseTap,
      ),
      _gap(OstinatoSpace.md),
      _ChoiceCard(
        key: const Key('fm-choice-voice'),
        icon: Icons.mic_none,
        title: uiText(context, FirstMinutesCopy.voiceTitle),
        body: uiText(context, FirstMinutesCopy.voiceBody),
        onTap: _c.chooseVoice,
      ),
      _gap(OstinatoSpace.md),
      _ChoiceCard(
        key: const Key('fm-choice-instrument'),
        icon: Icons.library_music_outlined,
        title: uiText(context, FirstMinutesCopy.instrumentTitle),
        body: uiText(context, FirstMinutesCopy.instrumentBody),
        onTap: widget.onDone,
      ),
      _gap(OstinatoSpace.sm),
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton(
          key: const Key('fm-skip'),
          onPressed: widget.onDone,
          child: Text(uiText(context, FirstMinutesCopy.skip)),
        ),
      ),
    ],
  );

  // ── voice ─────────────────────────────────────────────────────────────
  Widget _voice(BuildContext context) {
    final outcome = _c.voiceOutcome;
    final message = switch (outcome) {
      VoiceOutcome.none => null,
      VoiceOutcome.granted => FirstMinutesCopy.voiceGranted,
      VoiceOutcome.denied => FirstMinutesCopy.voiceDenied,
      VoiceOutcome.permanent => FirstMinutesCopy.voicePermanent,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        _backButton(context),
        _title(
          context,
          FirstMinutesCopy.voiceTitle,
          const Key('fm-voice-title'),
        ),
        _gap(),
        _body(context, FirstMinutesCopy.voiceExplain),
        _gap(OstinatoSpace.lgPlus),
        if (message != null) ...<Widget>[
          Semantics(
            liveRegion: true,
            child: _body(context, message, key: const Key('fm-voice-result')),
          ),
          _gap(OstinatoSpace.lgPlus),
        ],
        // O2-065: after a refusal the way to the permission stays: asking
        // again, or Settings where the phone asks no more.
        if (outcome == VoiceOutcome.none || outcome == VoiceOutcome.denied)
          PrimaryButton(
            key: const Key('fm-voice-allow'),
            label: uiText(context, FirstMinutesCopy.voiceAllow),
            onPressed: _c.voiceBusy
                ? null
                : () => _c.requestVoice(
                    closed: () => context.mounted
                        ? PracticeAudioCaptureScope.closedFor(context)
                        : null,
                  ),
          )
        else if (outcome == VoiceOutcome.granted)
          PrimaryButton(
            key: const Key('fm-voice-library'),
            label: uiText(context, FirstMinutesCopy.openLibrary),
            onPressed: widget.onDone,
          )
        else
          PrimaryButton(
            key: const Key('fm-voice-settings'),
            label: uiText(context, HearingHintCopy.openSettings),
            onPressed: () => unawaited(openAppSettings()),
          ),
        if (outcome == VoiceOutcome.denied ||
            outcome == VoiceOutcome.permanent) ...<Widget>[
          _gap(),
          PrimaryButton(
            key: const Key('fm-voice-fallback'),
            label: uiText(context, FirstMinutesCopy.continueTapping),
            onPressed: _c.chooseTap,
          ),
        ],
        if (outcome != VoiceOutcome.granted) _toPractice(context),
      ],
    );
  }

  // ── rhythm ────────────────────────────────────────────────────────────
  Widget _rhythm(BuildContext context) {
    final tapping = _c.roundActive;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        _backButton(context),
        _title(
          context,
          _c.round == 0
              ? FirstMinutesCopy.rhythmTitle
              : FirstMinutesCopy.variationTitle,
          const Key('fm-rhythm-title'),
        ),
        _gap(),
        _body(
          context,
          _c.round == 0
              ? FirstMinutesCopy.rhythmIntro
              : FirstMinutesCopy.variationBody,
        ),
        _gap(OstinatoSpace.lgPlus),
        _BeatGrid(
          deviations: _c.liveDeviations,
          expectedBeats: kRoundBeats[_c.round],
        ),
        _gap(OstinatoSpace.xsPlus),
        Text(
          uiText(context, FirstMinutesCopy.gridLegend),
          style: hankenText(
            size: OstinatoType.captionPlus,
            color: OstinatoPalette.of(context).textMuted,
          ),
        ),
        _gap(OstinatoSpace.lgPlus),
        if (_c.beatUnavailable) ...<Widget>[
          Semantics(
            liveRegion: true,
            child: _body(
              context,
              FirstMinutesCopy.beatUnavailable,
              key: const Key('fm-beat-unavailable'),
            ),
          ),
          _gap(OstinatoSpace.mdPlus),
          PrimaryButton(
            key: const Key('fm-retry'),
            label: uiText(context, FirstMinutesCopy.tryAgain),
            onPressed: () => _c.startRound(_port),
          ),
          _gap(OstinatoSpace.sm),
          TextButton(
            key: const Key('fm-unavailable-library'),
            onPressed: widget.onDone,
            child: Text(uiText(context, FirstMinutesCopy.openLibrary)),
          ),
        ] else if (!tapping) ...<Widget>[
          PrimaryButton(
            key: const Key('fm-start-beat'),
            label: uiText(context, FirstMinutesCopy.startBeat),
            onPressed: () => _c.startRound(_port),
          ),
          _toPractice(context),
        ] else ...<Widget>[
          _TapPad(onTap: _c.tap, focusNode: widget.padFocusNode),
          _gap(OstinatoSpace.smPlus),
          Text(
            uiText(
              context,
              FirstMinutesCopy.tapCount,
              values: {'v0': _c.tapCount, 'v1': _c.expectedTaps},
            ),
            key: const Key('fm-tap-count'),
            style: hankenText(
              size: OstinatoType.smallPlus,
              color: OstinatoPalette.of(context).textMuted,
            ),
          ),
          _gap(OstinatoSpace.xsPlus),
          _body(context, FirstMinutesCopy.humanNote),
        ],
      ],
    );
  }

  // ── variation ─────────────────────────────────────────────────────────
  Widget _variation(BuildContext context) {
    final m = _c.results[0]!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        _title(
          context,
          FirstMinutesCopy.variationTitle,
          const Key('fm-variation-title'),
        ),
        _gap(),
        _BeatGrid(deviations: m.deviationsMs, expectedBeats: kRoundBeats[0]),
        _gap(OstinatoSpace.smPlus),
        _body(context, summaryFor(m), key: const Key('fm-variation-try1')),
        _gap(OstinatoSpace.smPlus),
        _body(context, FirstMinutesCopy.variationBody),
        _gap(OstinatoSpace.lgPlus),
        PrimaryButton(
          key: const Key('fm-variation-go'),
          label: uiText(context, FirstMinutesCopy.variationGo),
          onPressed: _c.startVariation,
        ),
        _toPractice(context),
      ],
    );
  }

  // ── summary ───────────────────────────────────────────────────────────
  Widget _summary(BuildContext context) {
    final a = _c.results[0]!;
    final b = _c.results[1]!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        _title(
          context,
          FirstMinutesCopy.summaryTitle,
          const Key('fm-summary-title'),
        ),
        _gap(),
        _body(context, summaryFor(b), key: const Key('fm-summary-line')),
        _gap(OstinatoSpace.sm),
        _body(
          context,
          comparisonFor(a, b),
          key: const Key('fm-summary-compare'),
        ),
        _gap(OstinatoSpace.lg),
        _TakeRow(
          index: 0,
          measurement: a,
          beats: kRoundBeats[0],
          playing: _c.playingTag == 'take0',
          label: FirstMinutesCopy.listenTry1,
          onPlay: () => _c.playTake(0, _port),
          onStop: _c.stopPlayback,
        ),
        _gap(OstinatoSpace.md),
        _TakeRow(
          index: 1,
          measurement: b,
          beats: kRoundBeats[1],
          playing: _c.playingTag == 'take1',
          label: FirstMinutesCopy.listenTry2,
          onPlay: () => _c.playTake(1, _port),
          onStop: _c.stopPlayback,
        ),
        _gap(OstinatoSpace.xsPlus),
        Text(
          uiText(context, FirstMinutesCopy.playbackNote),
          style: hankenText(
            size: OstinatoType.captionPlus,
            color: OstinatoPalette.of(context).textMuted,
          ),
        ),
        _gap(OstinatoSpace.lgPlus),
        GlassCard(
          borderRadius: OstinatoRadius.lgPlus,
          padding: const EdgeInsets.all(OstinatoSpace.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              kicker(uiText(context, FirstMinutesCopy.nextTitle)),
              _gap(OstinatoSpace.sm),
              _body(context, FirstMinutesCopy.nextBody),
            ],
          ),
        ),
        _gap(OstinatoSpace.mdPlus),
        PrimaryButton(
          key: const Key('fm-summary-library'),
          label: uiText(context, FirstMinutesCopy.openLibrary),
          onPressed: widget.onDone,
        ),
      ],
    );
  }
}

class _ChoiceCard extends StatelessWidget {
  const _ChoiceCard({
    super.key,
    required this.icon,
    required this.title,
    required this.body,
    required this.onTap,
  });
  final IconData icon;
  final String title;
  final String body;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = OstinatoPalette.of(context);
    return Semantics(
      button: true,
      label: '$title. $body',
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: Colors.transparent,
        child: FocusRing(
          borderRadius: BorderRadius.circular(OstinatoRadius.lgPlus),
          child: InkWell(
            borderRadius: BorderRadius.circular(OstinatoRadius.lgPlus),
            onTap: onTap,
            child: Ink(
              padding: const EdgeInsets.all(OstinatoSpace.lg),
              decoration: BoxDecoration(
                color: p.controlSurface,
                borderRadius: BorderRadius.circular(OstinatoRadius.lgPlus),
                border: Border.all(color: p.glassBorder),
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 56),
                child: Row(
                  children: <Widget>[
                    Icon(icon, size: 28, color: p.ink),
                    const SizedBox(width: OstinatoSpace.mdPlus),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            title,
                            style: hankenText(
                              size: OstinatoType.leadPlus,
                              weight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: OstinatoSpace.xs),
                          Text(
                            body,
                            style: hankenText(
                              size: OstinatoType.smallPlus,
                              height: 1.45,
                              color: p.textBody,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A large tap area. Touch-down is used, not touch-up, so the time is the
/// moment of the touch.
///
/// OST-098 D2: an external keyboard works too. The FIRST key-down of Space or
/// Enter is a tap, taken at that moment through the same [onTap] (the same
/// clock) as a touch; key repeats and key-ups are not taps. Only those keys are
/// claimed (so the page never scrolls and no other control fires from them);
/// every other key, Tab and Shift+Tab included, passes through. Scoring is
/// untouched: the keyboard gets no separate tolerance.
///
/// OST-268: the pad takes focus ONCE, at its first showing (right after
/// "Start", before the first tap window opens), but only when the round was
/// started from the keyboard / focus navigation (highlight mode traditional)
/// or with assistive navigation on. A touch start leaves focus untouched, and
/// a rebuild never asks again, so a user who moves focus away is not pulled
/// back. No other "keyboard user" detection, setting or stored flag exists.
class _TapPad extends StatefulWidget {
  const _TapPad({required this.onTap, this.focusNode});
  final VoidCallback onTap;
  final FocusNode? focusNode;

  @override
  State<_TapPad> createState() => _TapPadState();
}

class _TapPadState extends State<_TapPad> {
  FocusNode? _own;
  FocusNode get _node => widget.focusNode ?? (_own ??= FocusNode());
  VoidCallback get onTap => widget.onTap;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final keyboard =
          FocusManager.instance.highlightMode == FocusHighlightMode.traditional;
      if (keyboard || MediaQuery.accessibleNavigationOf(context)) {
        _node.requestFocus();
      }
    });
  }

  @override
  void dispose() {
    _own?.dispose();
    super.dispose();
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    final key = event.logicalKey;
    if (key != LogicalKeyboardKey.space &&
        key != LogicalKeyboardKey.enter &&
        key != LogicalKeyboardKey.numpadEnter) {
      return KeyEventResult.ignored;
    }
    if (event is KeyDownEvent) onTap();
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final p = OstinatoPalette.of(context);
    return Semantics(
      button: true,
      label: uiText(context, FirstMinutesCopy.tapPadLabel),
      excludeSemantics: true,
      onTap: onTap,
      child: FocusRing(
        borderRadius: BorderRadius.circular(OstinatoRadius.xxl),
        child: Focus(
          focusNode: _node,
          onKeyEvent: _onKey,
          child: GestureDetector(
            key: const Key('fm-tap-pad'),
            behavior: HitTestBehavior.opaque,
            onTapDown: (_) => onTap(),
            child: Container(
              height: 180,
              width: double.infinity,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: p.primary,
                borderRadius: BorderRadius.circular(OstinatoRadius.xxl),
              ),
              child: Text(
                uiText(context, FirstMinutesCopy.tapPad),
                style: hankenText(
                  size: OstinatoType.headingPlus,
                  weight: FontWeight.w600,
                  color: p.onPrimary,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Four slots, one per beat of the tapped bar. A dot is the beat; a ring is
/// the tap, shifted by how far it landed from the beat. Colors are neutral:
/// being off the beat is never drawn as an error. A beat the variation
/// leaves out is a faint hollow dot.
class _BeatGrid extends StatelessWidget {
  const _BeatGrid({required this.deviations, required this.expectedBeats});
  final List<double?> deviations;
  final List<int> expectedBeats;

  @override
  Widget build(BuildContext context) {
    final p = OstinatoPalette.of(context);
    final halfBeatMs = 60000 / kFirstMinutesBpm / 2;
    return Semantics(
      label: uiText(context, FirstMinutesCopy.gridLabel),
      child: ExcludeSemantics(
        child: SizedBox(
          key: const Key('fm-beat-grid'),
          height: OstinatoSize.graph,
          child: LayoutBuilder(
            builder: (context, c) {
              final slot = c.maxWidth / kListenBeats;
              return Stack(
                children: <Widget>[
                  for (var i = 0; i < kListenBeats; i++)
                    ..._slot(p, i, slot, halfBeatMs),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  List<Widget> _slot(OstinatoPalette p, int i, double slot, double halfBeatMs) {
    final k = expectedBeats.indexOf(kListenBeats + i);
    final active = k >= 0;
    final dev = active ? deviations[k] : null;
    final center = slot * i + slot / 2;
    final dotLeft = center - OstinatoSize.beatDot / 2;
    final reach = slot / 2 - OstinatoSize.beatDot;
    final swing = dev == null
        ? 0.0
        : (dev / halfBeatMs).clamp(-1.0, 1.0) * reach;
    return <Widget>[
      Positioned(
        left: dotLeft, // fiziksel-yön: zaman ekseni
        top: (OstinatoSize.graph - OstinatoSize.beatDot) / 2,
        child: Container(
          key: Key('fm-beat-dot-$i'),
          width: OstinatoSize.beatDot,
          height: OstinatoSize.beatDot,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: active ? p.ink : Colors.transparent,
            border: Border.all(color: active ? p.ink : p.divider, width: 1.5),
          ),
        ),
      ),
      if (dev != null)
        Positioned(
          // fiziksel-yön: erken/geç ekseni soldan sağa
          left: center - OstinatoSize.tapRing / 2 + swing,
          top: (OstinatoSize.graph - OstinatoSize.tapRing) / 2,
          child: Container(
            key: Key('fm-tap-mark-$i'),
            width: OstinatoSize.tapRing,
            height: OstinatoSize.tapRing,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: p.primary, width: 3),
            ),
          ),
        ),
    ];
  }
}

class _TakeRow extends StatelessWidget {
  const _TakeRow({
    required this.index,
    required this.measurement,
    required this.beats,
    required this.playing,
    required this.label,
    required this.onPlay,
    required this.onStop,
  });
  final int index;
  final TapMeasurement measurement;
  final List<int> beats;
  final bool playing;
  final UiCopy label;
  final VoidCallback onPlay;
  final VoidCallback onStop;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: <Widget>[
      _BeatGrid(deviations: measurement.deviationsMs, expectedBeats: beats),
      const SizedBox(height: OstinatoSpace.xsPlus),
      OutlinedButton.icon(
        key: Key('fm-listen-$index'),
        style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48)),
        onPressed: playing ? onStop : onPlay,
        icon: Icon(playing ? Icons.stop : Icons.play_arrow),
        label: Text(
          uiText(context, playing ? FirstMinutesCopy.stopListen : label),
        ),
      ),
    ],
  );
}
