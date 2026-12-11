part of 'practice_loop_screen.dart';

extension _PracticeLoopResult on _PracticeLoopScreenState {
  Future<void> _showResult() async {
    final summary = _c.summary;
    if (summary == null) return;
    widget.onSessionFinished?.call(
      PracticeSessionFinished(
        lessonId: widget.lesson.id,
        course: widget.lesson.course == 'ear' ? 'ear' : 'guitar',
        activeDuration: _c.activeDuration,
        heardEvents: summary.correct + summary.different,
        summary: summary,
      ),
    );
    V1PracticeRecord? record;
    var newlyPassed = false;
    try {
      final before = (await widget.progress.load())[widget.lesson.id];
      record = await widget.progress.recordRun(widget.lesson.id, summary);
      newlyPassed = record.passed && !(before?.passed ?? false);
    } on Object {
      record = null;
    }
    widget.onRunRecorded?.call();
    if (!mounted) return;
    // FK6: the next run's tempo is set before the result opens, so the
    // result screen states exactly what the next run will be.
    final ladder = _ladder.afterRun(summary);
    _c.tempo = TempoLadder.apply(ladder, _c.tempo);
    if (widget.ghostScreen && _ghostOn) {
      // A pure read of the run; the anchor and pool are not used here.
      final read = ListenTryFix.of(
        summary,
        lesson: widget.lesson,
        freeTempo: _freeTempo,
      );
      _update(
        () => _ghost = GhostScreenPolicy.afterAttempt(
          _ghost,
          GhostScreenPolicy.classifyRun(summary, read),
        ),
      );
    }
    ListenTryFixResult? fix;
    if (widget.listenTryFixRepeat) {
      fix = ListenTryFix.of(
        summary,
        lesson: widget.lesson,
        freeTempo: _freeTempo,
        anchorBpm: _fixAnchorBpm,
        pool: widget.suggestionPool,
      );
      _fixAnchorBpm = switch (fix) {
        FixCorrection() => _fixAnchorBpm ?? summary.bpm,
        FixClear(:final nextBpm) => nextBpm == null ? null : _fixAnchorBpm,
        FixUnmeasured() || FixNoClearDifference() => _fixAnchorBpm,
      };
    }
    final action = await Navigator.of(context).push<ResultAction>(
      MaterialPageRoute(
        builder: (_) => PracticeResultScreen(
          lesson: widget.lesson,
          score: _score,
          summary: summary,
          progressSaved: record != null,
          nextLessonOpened: newlyPassed && widget.hasNextLesson,
          hasNextLesson: widget.hasNextLesson,
          ownRecorder: _c.ownRecorder,
          ladder: ladder,
          fix: fix,
          stage: widget.stageMode,
        ),
      ),
    );
    if (!mounted) return;
    switch (action) {
      case ResultActionNextLesson():
        Navigator.of(context).pop(PracticeExit.openNextLesson);
      case ResultActionLoop(:final first, :final last, :final slower):
        _c.loopBars = (first: first, last: last);
        if (slower) {
          _c.tempo = _c.tempo.withBpm(
            (_c.tempo.targetBpm * .7).round().clamp(
              PracticeTempo.minBpm(_c.tempo.targetBpm),
              _c.tempo.bpm,
            ),
          );
        }
      case ResultActionRepeat(:final bpm, :final first, :final last):
        _c.loopBars = first == null || last == null
            ? null
            : (first: first, last: last);
        _c.waitMode = false;
        _c.tempo = _c.tempo.withBpm(bpm);
      case ResultActionRaiseTempo():
        // The ladder already raised it: never two steps for one run.
        if (ladder is! TempoLadderStepped) _c.tempo = _c.tempo.stepped(5);
      case ResultActionCheckSetup():
        await _openSetup(SetupStep.placement);
      case ResultActionPerformance():
        _c.loopBars = null;
        _c.waitMode = false;
        _c.tempo = _c.tempo.withBpm(_c.tempo.targetBpm);
      case ResultActionRetry() || null:
        break;
    }
  }

  /// OST-159: "Continue" (from the start of the interrupted bar) or "Start
  /// over" after the run paused in the background. The capture start goes
  /// through the same microphone-permission gate as a normal start.
  void _afterPause({required bool restart}) {
    if (_beginning) return;
    _beginning = true;
    unawaited(() async {
      try {
        await startPracticeCapture(
          context,
          (action) => restart
              ? _c.restartAfterBackground(captureAction: action)
              : _c.resumeAfterBackground(captureAction: action),
        );
      } finally {
        _beginning = false;
      }
    }());
  }

  Widget _pausedCard(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          liveRegion: true,
          child: Text(
            uiText(context, PracticePauseCopy.title),
            key: const Key('practice-paused-note'),
            textAlign: TextAlign.center,
          ),
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          key: const Key('practice-resume'),
          // OST-173: the card replaces the stop button, so focus would be lost;
          // the primary action takes it when the card opens (presentation only).
          autofocus: true,
          onPressed: () => _afterPause(restart: false),
          icon: const Icon(Icons.play_arrow),
          label: Text(
            uiText(context, PracticePauseCopy.continueBar),
            textAlign: TextAlign.center,
          ),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          key: const Key('practice-restart'),
          onPressed: () => _afterPause(restart: true),
          icon: const Icon(Icons.restart_alt),
          label: Text(
            uiText(context, PracticePauseCopy.startOver),
            textAlign: TextAlign.center,
          ),
        ),
      ],
    );
  }

  Widget _primary(BuildContext context) {
    final phase = _c.phase;
    if (phase == PracticePhase.paused) return _pausedCard(context);
    if (phase == PracticePhase.starting) {
      return Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const SizedBox(
            width: 18,
            height: 18,
            child: OstinatoBusy(strokeWidth: 2),
          ),
          const SizedBox(width: 10),
          Flexible(
            child: Text(
              localized(
                context,
                'Opening the microphone…',
                'Mikrofon açılıyor…',
              ),
            ),
          ),
        ],
      );
    }
    if (phase == PracticePhase.running) {
      return FilledButton.icon(
        key: const Key('practice-stop'),
        onPressed: () => unawaited(_c.stop()),
        icon: const Icon(Icons.stop),
        label: Text(
          _c.loopBars != null
              ? localized(context, 'Finish', 'Bitir')
              : localized(context, 'Stop', 'Durdur'),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (phase == PracticePhase.failed && !widget.stageMode)
          _failureText(context),
        if (!widget.stageMode &&
            (_score.hasPitches || _score.isRhythmOnly) &&
            _guides.contains(Guide.referenceAudio)) ...[
          ReferenceListenBar(
            controller: _listen,
            score: _score,
            tempos: [_c.tempo.bpm],
          ),
          const SizedBox(height: 10),
        ],
        FilledButton.icon(
          key: const Key('practice-start'),
          onPressed: _previewing || _settingUp ? null : _start,
          icon: const Icon(Icons.play_arrow),
          label: Text(
            widget.stageMode
                ? localized(context, 'Play', 'Çal')
                : localized(context, 'Start', 'Başlat'),
          ),
        ),
      ],
    );
  }
}

class _LevelBars extends CustomPainter {
  _LevelBars(this.level, this.color);
  final double level;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const bars = 6;
    final w = size.width / (bars * 1.6);
    for (var i = 0; i < bars; i++) {
      final on = level * bars > i;
      final h = size.height * (.35 + .65 * (i + 1) / bars);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(i * w * 1.6, size.height - h, w, h),
          const Radius.circular(1.5),
        ),
        Paint()..color = on ? color : color.withValues(alpha: .18),
      );
    }
  }

  @override
  bool shouldRepaint(_LevelBars old) => old.level != level;
}
