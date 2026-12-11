part of 'practice_loop_screen.dart';

extension _PracticeLoopPanels on _PracticeLoopScreenState {
  Widget _settings(BuildContext context) {
    final t = _c.tempo;
    return GlassCard(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!_freeTempo) ...[
            Text(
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
              style: hankenText(size: 13),
            ),
            Row(
              children: [
                IconButton(
                  key: const Key('practice-tempo-down'),
                  tooltip: localized(context, 'Slower', 'Daha yavaş'),
                  onPressed: () => _c.tempo = t.stepped(-5),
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
                        label: ltrNotation(context, '♩=${t.bpm}'),
                        semanticFormatterCallback: (v) => '${v.round()}',
                        onChanged: (v) => _c.tempo = t.withBpm(v.round()),
                      ),
                    ),
                  ),
                ),
                IconButton(
                  key: const Key('practice-tempo-up'),
                  tooltip: localized(context, 'Faster', 'Daha hızlı'),
                  onPressed: () => _c.tempo = t.stepped(5),
                  icon: const Icon(Icons.add),
                ),
              ],
            ),
            if (_ladder.available)
              SwitchListTile(
                key: const Key('practice-tempo-ladder'),
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: Text(
                  uiText(
                    context,
                    _ladder.enabled
                        ? TempoLadderCopy.switchOn
                        : TempoLadderCopy.switchOff,
                  ),
                ),
                subtitle: _ladder.enabled
                    ? Text(
                        uiText(
                          context,
                          TempoLadderCopy.switchHint,
                          values: {'v0': _ladder.step, 'v1': t.targetBpm},
                        ),
                        key: const Key('practice-tempo-ladder-hint'),
                      )
                    : null,
                value: _ladder.enabled,
                onChanged: (v) => _update(() => _ladder.enabled = v),
              ),
          ],
          SwitchListTile(
            key: const Key('practice-wait-mode'),
            contentPadding: EdgeInsets.zero,
            dense: true,
            title: Text(
              _c.waitMode
                  ? localized(context, 'Wait for me: On', 'Beni bekle: Açık')
                  : localized(
                      context,
                      'Wait for me: Off',
                      'Beni bekle: Kapalı',
                    ),
            ),
            value: _c.waitMode,
            onChanged: _freeTempo ? null : (v) => _c.waitMode = v,
          ),
          if (!_freeTempo)
            SwitchListTile(
              key: const Key('practice-metronome-sound'),
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: Text(
                _c.metronomeSound
                    ? localized(context, 'Click sound: On', 'Klik sesi: Açık')
                    : localized(
                        context,
                        'Click sound: Off',
                        'Klik sesi: Kapalı',
                      ),
              ),
              value: _c.metronomeSound,
              onChanged: (v) => _c.metronomeSound = v,
            ),
          if (_score.barCount > 1 && !widget.stageMode) _loopControl(context),
        ],
      ),
    );
  }

  Widget _loopControl(BuildContext context) {
    final loop = _c.loopBars;
    final bars = _score.barCount;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SwitchListTile(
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
                    values: {'v0': loop.first + 1, 'v1': loop.last + 1},
                  ),
          ),
          value: loop != null,
          onChanged: (v) =>
              _c.loopBars = v ? (first: 0, last: bars > 1 ? 1 : 0) : null,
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
                  '${uiText(context, StageCopy.loop)} ${v.round() + 1}',
              onChanged: (v) =>
                  _c.loopBars = (first: v.start.round(), last: v.end.round()),
            ),
          ),
      ],
    );
  }

  Widget _stripArea(BuildContext context) {
    final palette = OstinatoPalette.of(context);
    return GlassCard(
      padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (_c.plan != null &&
                  _c.timeline != null &&
                  !_guides.contains(Guide.beatVisual))
                const SizedBox.shrink()
              else if (_c.plan != null && _c.timeline != null)
                MetronomeBeatView(
                  state: _c.beat,
                  beatsPerBar: _score.beatsPerBar,
                )
              else
                // Natural width while it fits (7:5 against the badge, the
                // widths main gave them at 360 px); wraps instead of
                // overflowing at large text scales.
                Flexible(
                  flex: 7,
                  child: Text(
                    localized(context, 'Metronome ready', 'Metronom hazır'),
                    style: monoText(size: 11, color: palette.textMuted),
                  ),
                ),
              const SizedBox(width: 8),
              Expanded(
                flex: 5,
                child: Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: _timingReady
                      ? const SizedBox.shrink()
                      : Tooltip(
                          message: localized(
                            context,
                            'Timing is shown only after latency calibration.',
                            'Zamanlama yalnız gecikme kalibrasyonundan sonra gösterilir.',
                          ),
                          // OST-274: halka metni örtmesin; içerik yerinde.
                          child: FocusBleed(
                            child: FocusRing(
                              child: InkWell(
                                onTap: _c.running
                                    ? null
                                    : () => unawaited(
                                        _openSetup(SetupStep.latency),
                                      ),
                                // DEN-AE-12: the text stays as it is; only the
                                // touch area grows to 48 dp (Android) / 44 pt (iOS).
                                child: FocusBleed.inset(
                                  ConstrainedBox(
                                    constraints: const BoxConstraints(
                                      minWidth: 48,
                                      minHeight: 48,
                                    ),
                                    child: Align(
                                      alignment: AlignmentDirectional.centerEnd,
                                      widthFactor: 1,
                                      child: Text(
                                        localized(
                                          context,
                                          'Calibrate for timing',
                                          'Zamanlama için kalibrasyon yap',
                                        ),
                                        key: const Key(
                                          'practice-calibration-badge',
                                        ),
                                        textAlign: TextAlign.end,
                                        style: monoText(
                                          size: 10,
                                          color: palette.textMuted,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (_stepHidesLine)
            // 05h-3: yer tutucu dekoratiftir; ekran okuyucu bos alani hicbir
            // sey olarak okumaz (gorsel olarak da bos). Basamak durumu ayri
            // etiketli Hayalet kontrolunden okunur.
            const ExcludeSemantics(
              child: SizedBox(key: Key('ghost-step-line-hidden'), height: 190),
            )
          else if (!_guides.contains(Guide.notation) && !_previewing)
            Container(
              key: const Key('ghost-line-hidden'),
              height: 190,
              alignment: Alignment.center,
              padding: const EdgeInsets.all(16),
              child: Text(
                uiText(context, GhostScreenCopy.hiddenLine),
                textAlign: TextAlign.center,
                style: hankenText(size: 13, color: palette.textMuted),
              ),
            )
          else
            SizedBox(
              height: 190,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: PracticeTabStrip(
                  score: _score,
                  displayBeat: _c.displayBeat,
                  marks: _c.marks,
                  heldEvent: _c.heldEvent,
                  loop: _c.loopRange,
                  // A rhythm-only line is one lane of strokes, not six strings.
                  guitar: !_score.isRhythmOnly,
                  showNoteNames: _showNoteNames,
                ),
              ),
            ),
          // Fixed height while the Recalling step is on, so the preview text
          // coming and going does not move what is below.
          if (_previewWanted)
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 26),
              child: _previewing
                  ? Semantics(
                      key: const Key('practice-preview-note'),
                      liveRegion: true,
                      label: uiText(context, GhostLevelCopy.preStartPreview),
                      child: ExcludeSemantics(
                        child: Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            uiText(context, GhostLevelCopy.preStartPreview),
                            style: hankenText(
                              size: 13,
                              color: palette.textMuted,
                            ),
                          ),
                        ),
                      ),
                    )
                  : null,
            ),
        ],
      ),
    );
  }

  String _stageName(BuildContext context, GhostStage stage) =>
      uiText(context, switch (stage) {
        GhostStage.learn => GhostScreenCopy.learn,
        GhostStage.reinforce => GhostScreenCopy.reinforce,
        GhostStage.recall => GhostScreenCopy.recall,
        GhostStage.independent => GhostScreenCopy.independent,
      });

  /// OST-P0-07 controls: every one is a labelled button/switch (>= 48 dp,
  /// focusable); none depends on colour or a gesture. Start/stop are not in
  /// here and never hidden.
  Widget _ghostPanel(BuildContext context) {
    final palette = OstinatoPalette.of(context);
    final sized = ButtonStyle(
      minimumSize: const WidgetStatePropertyAll(Size(48, 48)),
      tapTargetSize: MaterialTapTargetSize.padded,
    );
    final status = uiText(
      context,
      GhostScreenCopy.status,
      values: {'v0': _stageName(context, _ghost.stage)},
    );
    final done = _ghost.completion;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SwitchListTile(
            key: const Key('ghost-toggle'),
            contentPadding: EdgeInsets.zero,
            title: Text(
              uiText(context, GhostScreenCopy.toggle),
              style: hankenText(size: 13),
            ),
            value: _ghostOn,
            onChanged: (v) => _update(() => _ghostOn = v),
          ),
          if (_ghostOn) ...[
            Semantics(
              liveRegion: true,
              label: status,
              child: ExcludeSemantics(
                child: Text(
                  status,
                  key: const Key('ghost-status'),
                  style: monoText(size: 11, color: palette.textMuted),
                ),
              ),
            ),
            Wrap(
              spacing: 8,
              children: [
                TextButton(
                  key: const Key('ghost-show'),
                  style: sized,
                  onPressed: () => _update(
                    () => _ghost = GhostScreenPolicy.setShowAll(
                      _ghost,
                      !_ghost.showAll,
                    ),
                  ),
                  child: Text(
                    uiText(
                      context,
                      _ghost.showAll
                          ? GhostScreenCopy.hideAgain
                          : GhostScreenCopy.showGuides,
                    ),
                  ),
                ),
                if (_ghost.stage != GhostStage.learn)
                  TextButton(
                    key: const Key('ghost-back'),
                    style: sized,
                    onPressed: () => _update(
                      () => _ghost = GhostScreenPolicy.stepBack(_ghost),
                    ),
                    child: Text(uiText(context, GhostScreenCopy.moreGuides)),
                  ),
              ],
            ),
            if (done != null)
              Semantics(
                liveRegion: true,
                child: Text(
                  uiText(context, switch (done) {
                    GhostCompletion.measuredClear =>
                      GhostScreenCopy.independentDone,
                    GhostCompletion.measuredNotClear =>
                      ListenTryFixCopy.noClearDifference,
                    GhostCompletion.unmeasured =>
                      ListenTryFixCopy.couldNotMeasure,
                  }),
                  key: const Key('ghost-completion'),
                  style: hankenText(size: 13),
                ),
              ),
          ],
        ],
      ),
    );
  }
}
