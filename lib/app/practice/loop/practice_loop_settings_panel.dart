import 'package:flutter/material.dart';
import '../../app_locale.dart';
import '../../bidi_notation.dart';
import '../../design/ostinato_theme.dart';
import '../../design/ostinato_tokens.dart';
import '../../design/text_row.dart';
import '../../design/widgets.dart';
import '../../stage/stage_copy.dart';
import '../../ui_copy.dart';
import 'practice_score.dart';
import 'practice_session_controller.dart';
import 'practice_tempo_ladder.dart';
import 'practice_transport.dart';
import 'tempo_ladder_copy.dart';

/// Tempo, wait-for-me, click and loop settings (idle only). View only.
class PracticeSettingsPanel extends StatelessWidget {
  const PracticeSettingsPanel({
    super.key,
    required this.c,
    required this.score,
    required this.tempoSign,
    required this.ladder,
    required this.freeTempo,
    required this.stageMode,
    required this.onLadderEnabled,
  });

  final PracticeSessionController c;
  final PracticeScore score;

  /// `V1Lesson.tempoSign` of the lesson.
  final String Function(String text) tempoSign;

  final TempoLadder ladder;
  final bool freeTempo;
  final bool stageMode;
  final ValueChanged<bool> onLadderEnabled;

  @override
  Widget build(BuildContext context) {
    final t = c.tempo;
    return GlassCard(
      padding: const EdgeInsets.fromLTRB(
        OstinatoSpace.mdPlus,
        OstinatoSpace.smPlus,
        OstinatoSpace.mdPlus,
        OstinatoSpace.sm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!freeTempo) ...[
            Text(
              tempoSign(
                localized(
                  context,
                  'Tempo ♩={v0} · {v1} of the target {v2}',
                  'Tempo ♩={v0} · hedef {v2} temposunun {v1}',
                  values: {
                    'v0': t.bpm,
                    'v1': appPercent(context, t.percent / 100),
                    'v2': t.targetBpm,
                  },
                ),
              ),
              style: hankenText(size: OstinatoType.small),
            ),
            Row(
              children: [
                IconButton(
                  key: const Key('practice-tempo-down'),
                  tooltip: localized(context, 'Slower', 'Daha yavaş'),
                  onPressed: () => c.tempo = t.stepped(-5),
                  icon: const Icon(Icons.remove),
                ),
                Expanded(
                  // DEN-AE-11: spoken name "Tempo" and the BPM number as the
                  // value (the default would read a percentage of the range).
                  child: MergeSemantics(
                    child: Semantics(
                      label: localized(context, 'Tempo', 'Tempo'),
                      child: Slider(
                        key: const Key('practice-tempo-slider'),
                        min: PracticeTempo.minBpm(t.targetBpm).toDouble(),
                        max: PracticeTempo.maxBpm(t.targetBpm).toDouble(),
                        value: t.bpm.toDouble(),
                        label: ltrNotation(context, tempoSign('♩=${t.bpm}')),
                        semanticFormatterCallback: (v) => '${v.round()}',
                        onChanged: (v) => c.tempo = t.withBpm(v.round()),
                      ),
                    ),
                  ),
                ),
                IconButton(
                  key: const Key('practice-tempo-up'),
                  tooltip: localized(context, 'Faster', 'Daha hızlı'),
                  onPressed: () => c.tempo = t.stepped(5),
                  icon: const Icon(Icons.add),
                ),
              ],
            ),
            if (ladder.available)
              textSwitchTile(
                context,
                key: const Key('practice-tempo-ladder'),
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: Text(
                  uiText(
                    context,
                    ladder.enabled
                        ? TempoLadderCopy.switchOn
                        : TempoLadderCopy.switchOff,
                  ),
                ),
                subtitle: ladder.enabled
                    ? Text(
                        tempoSign(
                          uiText(
                            context,
                            TempoLadderCopy.switchHint,
                            values: {'v0': ladder.step, 'v1': t.targetBpm},
                          ),
                        ),
                        key: const Key('practice-tempo-ladder-hint'),
                      )
                    : null,
                value: ladder.enabled,
                onChanged: onLadderEnabled,
              ),
          ],
          textSwitchTile(
            context,
            key: const Key('practice-wait-mode'),
            contentPadding: EdgeInsets.zero,
            dense: true,
            title: Text(
              c.waitMode
                  ? localized(context, 'Wait for me: On', 'Beni bekle: Açık')
                  : localized(
                      context,
                      'Wait for me: Off',
                      'Beni bekle: Kapalı',
                    ),
            ),
            value: c.waitMode,
            onChanged: freeTempo ? null : (v) => c.waitMode = v,
          ),
          if (!freeTempo)
            textSwitchTile(
              context,
              key: const Key('practice-metronome-sound'),
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: Text(
                c.metronomeSound
                    ? localized(context, 'Click sound: On', 'Klik sesi: Açık')
                    : localized(
                        context,
                        'Click sound: Off',
                        'Klik sesi: Kapalı',
                      ),
              ),
              value: c.metronomeSound,
              onChanged: (v) => c.metronomeSound = v,
            ),
          if (score.barCount > 1 && !stageMode) _loopControl(context),
        ],
      ),
    );
  }

  Widget _loopControl(BuildContext context) {
    final loop = c.loopBars;
    final bars = score.barCount;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        textSwitchTile(
          context,
          key: const Key('practice-loop'),
          contentPadding: EdgeInsets.zero,
          dense: true,
          title: Text(
            loop == null
                ? localized(context, 'Loop: Off', 'Döngü: Kapalı')
                : localized(
                    context,
                    'Loop: bars {v0}–{v1}',
                    'Döngü: {v0}–{v1}. ölçüler',
                    values: {
                      'v0': score.barNumber(loop.first),
                      'v1': score.barNumber(loop.last),
                    },
                  ),
          ),
          value: loop != null,
          onChanged: (v) =>
              c.loopBars = v ? (first: 0, last: bars > 1 ? 1 : 0) : null,
        ),
        if (loop != null)
          // DEN-AE-11: each thumb is its own accessibility node, so the name
          // goes into the spoken value ("Loop 2" / "Loop 4"), not only on a
          // wrapper.
          Semantics(
            label: uiText(context, StageCopy.loop),
            child: RangeSlider(
              key: const Key('practice-loop-range'),
              min: 0,
              max: (bars - 1).toDouble(),
              divisions: bars - 1,
              values: RangeValues(loop.first.toDouble(), loop.last.toDouble()),
              semanticFormatterCallback: (v) =>
                  '${uiText(context, StageCopy.loop)} '
                  '${score.barNumber(v.round())}',
              onChanged: (v) =>
                  c.loopBars = (first: v.start.round(), last: v.end.round()),
            ),
          ),
      ],
    );
  }
}
