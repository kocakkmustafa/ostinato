import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../app_locale.dart';
import '../bidi_notation.dart';
import '../design/ostinato_theme.dart';
import '../design/ostinato_tokens.dart';
import '../practice/loop/metronome.dart';
import '../practice/loop/metronome_beat_view.dart';
import '../practice/loop/practice_session_controller.dart';
import '../practice/loop/reference_listen.dart';
import '../ui_copy.dart';

/// Mirrored in `content/ui/stage-metronome.json`; see
/// `test/ui_copy_catalog_test.dart`.
abstract final class StageMetronomeCopy {
  static const UiCopy start = ('Start the metronome', 'Metronomu başlat');
  static const UiCopy stop = ('Stop the metronome', 'Metronomu durdur');
  static const UiCopy unavailable = (
    'The metronome can’t play right now. Stop other audio and try again.',
    'Metronom şu an çalamıyor. Diğer sesleri durdurup yeniden dene.',
  );

  static const List<UiCopy> all = [start, stop, unavailable];
}

/// O2-072: the metronome on its own, for who declined the microphone and for
/// everyone else. It only plays: the clicks go through the reference output
/// (one sound at a time with the reference, silent before a microphone run),
/// nothing is listened to, measured or stored.
final class StageMetronome extends ChangeNotifier {
  StageMetronome(this._listen, this._port) {
    _listen.addListener(_follow);
  }

  final ReferenceListenController _listen;
  PracticeSessionController? _run;
  int _freeBpm = 60;
  int _playedBpm = 0;

  /// The stage's way to the speaker; null without an audio root.
  final ReferencePlaybackPort? Function() _port;
  Timer? _retune;
  bool _disposed = false;

  /// The beats seen. The sound starts a moment before its receipt arrives, so
  /// the dots can be a little late; nothing is judged by them.
  late final Ticker _ticker = Ticker(_tick, debugLabel: 'stage-metronome');
  MetronomeBeatState? _beat;

  bool get _mine => _listen.tag == metronomeTag;
  bool get on => _mine && _listen.busy;

  /// The last try of this lesson was refused.
  bool get failed =>
      _mine &&
      identical(_asked, _run) &&
      _listen.state == ReferenceListenState.unavailable;
  PracticeSessionController? _asked;

  /// The microphone is about to listen: nothing may sound.
  bool get blocked => _listen.microphoneStarting;

  /// Null before the lesson is there.
  int? get beatsPerBar => _run?.clicksAtEntry;
  MetronomeBeatState? get beat => _beat ?? _run?.beat;

  /// The lesson's tempo, the one its settings show. A lesson without a tempo
  /// has a tempo here only: its own runs stay without a click.
  int get bpm {
    final run = _run;
    return run == null || run.freeTempo ? _freeBpm : run.tempo.bpm;
  }

  /// [text] with the tempo sign of the lesson on the stage.
  String tempoSign(String text) => _sign?.call(text) ?? text;
  String Function(String text)? _sign;

  void step(int by) {
    final run = _run;
    if (run == null) return;
    if (run.freeTempo) {
      _freeBpm = _stepped(run, by);
      _runChanged();
    } else {
      run.tempo = run.tempo.stepped(by);
    }
  }

  /// False at the end of the range, and while a run holds its settings.
  bool canStep(int by) {
    final run = _run;
    return run != null &&
        (run.freeTempo || run.canEditSettings) &&
        _stepped(run, by) != bpm;
  }

  int _stepped(PracticeSessionController run, int by) => run.freeTempo
      ? (_freeBpm + by).clamp(kMetronomeMinBpm, kMetronomeMaxBpm)
      : run.tempo.stepped(by).bpm;

  /// The lesson on the stage, with its `V1Lesson.tempoSign`; another one ends
  /// the sound.
  void attach(
    PracticeSessionController run, {
    String Function(String text)? tempoSign,
  }) {
    if (identical(run, _run)) return;
    stop();
    _run?.removeListener(_runChanged);
    _run = run..addListener(_runChanged);
    _sign = tempoSign;
    _notify();
  }

  void toggle() => on ? stop() : unawaited(_play());

  void stop() {
    _retune?.cancel();
    if (!on) return;
    unawaited(_listen.stop());
    _notify();
  }

  Future<void> _play() async {
    final run = _run;
    if (run == null) return;
    _asked = run;
    final tempo = _playedBpm = bpm;
    final spacing = run.score.clicksFrom(0)?.spacingOf(0) ?? ClickBars.quarter;
    await _listen.playClip(
      _port(),
      () async => (
        samples: metronomeBar(
          bpm: tempo,
          beatsPerBar: run.score.beatsPerBar,
          spacing: spacing,
          sampleRate: kReferenceSampleRate,
        ),
        sampleRate: kReferenceSampleRate,
      ),
      bpm: tempo,
      tag: metronomeTag,
      loop: true,
    );
  }

  /// Another tempo while it plays: from the first beat again, once the slider
  /// rests.
  void _runChanged() {
    _notify();
    if (!on || bpm == _playedBpm) return;
    _retune?.cancel();
    _retune = Timer(const Duration(milliseconds: 250), () {
      if (!_disposed && on && bpm != _playedBpm) unawaited(_play());
    });
  }

  void _follow() {
    if (_disposed) return;
    final playing = _mine && _listen.state == ReferenceListenState.playing;
    if (playing && !_ticker.isActive) unawaited(_ticker.start());
    if (!playing && _ticker.isActive) {
      _ticker.stop();
      _beat = null;
    }
    _notify();
  }

  void _tick(Duration since) {
    final run = _run;
    if (run == null) return;
    final next = MetronomeBeatState.at(
      MetronomeTimeline(
        anchorUs: 0,
        sampleRate: kReferenceSampleRate,
        framesPerBeat: (kReferenceSampleRate * 60 / _playedBpm).round(),
        source: MetronomeAnchorSource.silent,
      ),
      since.inMicroseconds,
      beatsPerBar: run.score.beatsPerBar,
      countInBeats: 0,
      clicks: run.score.clicksFrom(0) == null
          ? null
          : ClickBars(loop: [run.score.clicksFrom(0)!.spacingOf(0)]),
    );
    final last = _beat;
    _beat = next;
    if (last?.beat != next.beat || last?.beatInBar != next.beatInBar) _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _retune?.cancel();
    _listen.removeListener(_follow);
    _run?.removeListener(_runChanged);
    _ticker.dispose();
    super.dispose();
  }
}

/// Starts and stops it.
class StageMetronomeToggle extends StatefulWidget {
  const StageMetronomeToggle({
    super.key,
    required this.metronome,
    this.enabled = true,
    this.short = false,
  });

  final StageMetronome metronome;
  final bool enabled;

  /// A note instead of the words, where a line of words has no room; read out
  /// with the words.
  final bool short;

  @override
  State<StageMetronomeToggle> createState() => _StageMetronomeToggleState();
}

class _StageMetronomeToggleState extends State<StageMetronomeToggle> {
  @override
  void initState() {
    super.initState();
    if (!widget.metronome.on) return;
    // It came here while it sounds (Tools opened or closed): Stop is in view.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final edge in const [
        ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
        ScrollPositionAlignmentPolicy.keepVisibleAtStart,
      ]) {
        if (mounted) {
          unawaited(Scrollable.ensureVisible(context, alignmentPolicy: edge));
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.metronome,
    builder: (context, _) {
      final m = widget.metronome;
      final short = widget.short;
      final words = uiText(
        context,
        m.on ? StageMetronomeCopy.stop : StageMetronomeCopy.start,
      );
      return OutlinedButton.icon(
        key: const Key('stage-metronome-toggle'),
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(48, 48),
          padding: short ? EdgeInsets.zero : null,
        ),
        onPressed:
            m.beatsPerBar == null || !m.on && (!widget.enabled || m.blocked)
            ? null
            : m.toggle,
        icon: Icon(m.on ? Icons.stop : Icons.play_arrow),
        label: short ? Text('♩', semanticsLabel: words) : Text(words),
      );
    },
  );
}

/// The button, and while it plays the tempo and the beats. In the "Listening
/// is off" card and in Tools.
class StageMetronomeBar extends StatelessWidget {
  const StageMetronomeBar({
    super.key,
    required this.metronome,
    this.enabled = true,
    this.restingBeats = false,
    this.toggle = true,
  });

  final StageMetronome metronome;
  final bool enabled;

  /// The dots also while nothing plays.
  final bool restingBeats;

  /// False where a [StageMetronomeToggle] stands apart from it.
  final bool toggle;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: metronome,
    builder: (context, _) {
      final m = metronome;
      final beat = m.beat, dots = m.beatsPerBar;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Wrap(
            spacing: OstinatoSpace.sm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              if (toggle) StageMetronomeToggle(metronome: m, enabled: enabled),
              if (m.on)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    IconButton(
                      key: const Key('stage-metronome-slower'),
                      tooltip: localized(context, 'Slower', 'Daha yavaş'),
                      onPressed: m.canStep(-5) ? () => m.step(-5) : null,
                      icon: const Icon(Icons.remove),
                    ),
                    Text(
                      ltrNotation(context, m.tempoSign('♩=${m.bpm}')),
                      key: const Key('stage-metronome-tempo'),
                      style: hankenText(size: OstinatoType.body),
                    ),
                    IconButton(
                      key: const Key('stage-metronome-faster'),
                      tooltip: localized(context, 'Faster', 'Daha hızlı'),
                      onPressed: m.canStep(5) ? () => m.step(5) : null,
                      icon: const Icon(Icons.add),
                    ),
                  ],
                ),
              if (beat != null && dots != null && (m.on || restingBeats))
                MetronomeBeatView(state: beat, beatsPerBar: dots),
            ],
          ),
          if (m.failed)
            Semantics(
              liveRegion: true,
              container: true,
              child: Text(
                uiText(context, StageMetronomeCopy.unavailable),
                key: const Key('stage-metronome-unavailable'),
                style: hankenText(size: OstinatoType.small),
              ),
            ),
        ],
      );
    },
  );
}
