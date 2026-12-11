part of 'practice_loop_screen.dart';

extension _PracticeLoopBuild on _PracticeLoopScreenState {
  Widget _buildView(BuildContext context) {
    final palette = OstinatoPalette.of(context);
    final lesson = widget.lesson;
    final failed = _c.phase == PracticePhase.failed;
    if (widget.stageMode && failed && !_failureSeen) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _bodyScroll.hasClients) _bodyScroll.jumpTo(0);
      });
    }
    _failureSeen = failed;
    // The card keeps the hint it opened with until it closes, so the text
    // (and its live-region announcement) does not flip while the run goes on.
    if (!(_c.hearing.setupCardDue && _c.running)) _cardHint = null;
    final scroll = LayoutBuilder(
      builder: (context, box) => SingleChildScrollView(
        // Stage only: the normal screen keeps the default (primary) controller.
        controller: widget.stageMode ? _bodyScroll : null,
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: (box.maxHeight - 26).clamp(0.0, double.infinity),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.stageMode && _c.phase == PracticePhase.failed)
                _failureText(context),
              _topBar(context, lesson),
              const SizedBox(height: 10),
              Text(
                lesson.practice.task.of(context),
                style: hankenText(size: 13.5, height: 1.45),
              ),
              const SizedBox(height: 10),
              // A clapping lesson whose task also has a question part
              // (ear-s1-m03-04, ear-s2-m07-03/04): the drill opens from
              // here. Clapping alone decides the pass.
              if (_drill case final drill? when _c.phase == PracticePhase.idle)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: OutlinedButton.icon(
                    key: const Key('practice-drill'),
                    icon: const Icon(Icons.quiz_outlined),
                    label: Text(
                      uiText(
                        context,
                        DrillCopy.start,
                        values: {'v0': drill.count},
                      ),
                    ),
                    onPressed: () {
                      final title = lesson.title.of(context);
                      Navigator.of(context).push<bool>(
                        MaterialPageRoute(
                          builder: (_) => DrillScreen(
                            drill: drill,
                            title: title,
                            lessonId: widget.lesson.id,
                            course: widget.lesson.course,
                          ),
                        ),
                      );
                    },
                  ),
                ),
              // The tuning card is for guitar lines; clapping needs none.
              if (!_ranOnce &&
                  _c.phase == PracticePhase.idle &&
                  widget.lesson.course == 'gtr')
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  // Contract §5 rule 2: tuning at session start. The
                  // card never blocks ([Continue anyway]).
                  child: SessionTuningGateCard(
                    preset: TuningPresets.guitarStandard,
                    onTune: (context) => openTuner(
                      context,
                      controller: debugFakeTunerController(
                        TuningPresets.guitarStandard,
                      ),
                    ),
                  ),
                ),
              if (_c.canEditSettings) _settings(context),
              if (_c.hearing.setupCardDue && _c.running) _setupCard(context),
              if (widget.ghostScreen) _ghostPanel(context),
              _stripArea(context),
              if (_c.heldEvent != null) _waitHelp(context),
              const SizedBox(height: 10),
              _micStrip(context),
              if (!widget.stageMode) ...[
                const SizedBox(height: 12),
                _primary(context),
              ],
              if (!widget.stageMode) ...[
                const SizedBox(height: 10),
                _safetyLine(context),
              ],
            ],
          ),
        ),
      ),
    );
    return Scaffold(
      backgroundColor: palette.surface,
      body: SafeArea(
        // OST-UX-05b2: in the stage the Play button is a fixed area under the
        // scrolling body, so it is on the first screen at every size.
        child: widget.stageMode
            ? LayoutBuilder(
                builder: (context, box) => Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: scroll),
                    // OST-UX-05h1: the fixed area is only the safety line and
                    // Play (the failure text lives in the body). It is whole
                    // unless even 85% of the height cannot hold it (landscape);
                    // then it scrolls from the bottom so Play stays in view.
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxHeight: box.maxHeight * 0.85,
                      ),
                      child: SingleChildScrollView(
                        // Reversed: if it ever scrolls, Play stays in view.
                        reverse: true,
                        padding: const EdgeInsets.fromLTRB(16, 2, 16, 6),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _safetyLine(context),
                            const SizedBox(height: 4),
                            _primary(context),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              )
            : scroll,
      ),
    );
  }

  /// The safety / privacy line. Scrolling body in the normal screen; fixed
  /// above Play in the stage (OST-UX-05h1). Text and meaning unchanged.
  Widget _safetyLine(BuildContext context) {
    final palette = OstinatoPalette.of(context);
    // With the own-recording setting on, this run IS kept on the device, so
    // the "nothing is recorded" line would be false.
    return Text(
      _c.ownRecorder?.enabled ?? false
          ? uiText(context, OwnRecordingCopy.practiceFooterOn)
          : localized(
              context,
              'Stop for pain, numbness or tingling. Audio stays in memory on this device; nothing is recorded or sent.',
              'Ağrı, uyuşma ya da karıncalanmada dur. Ses yalnız bu cihazın belleğinde kalır; kaydedilmez, gönderilmez.',
            ),
      style: hankenText(size: 11.5, color: palette.textMuted, height: 1.4),
    );
  }

  /// The microphone failure text. In the stage it sits at the top of the
  /// scrolling body (OST-UX-05h1) so the fixed area stays safety line + Play.
  Widget _failureText(BuildContext context) {
    final denied = _c.failure == 'permission';
    final message = Text(
      denied
          ? uiText(context, HearingHintCopy.permission)
          : localized(
              context,
              'The microphone stopped (the input changed or another app took it). Start again.',
              'Mikrofon durdu (giriş değişti ya da başka bir uygulama aldı). Yeniden başlat.',
            ),
      key: const Key('practice-failure'),
      style: hankenText(size: 13),
    );
    // OST-078: the permission hint's one button (Settings). A live run has no
    // button (it could not open the setup wizard); in the stage the listening
    // band already carries the way to Settings, so only the plain screen gets
    // it. Whatever is shown here works: `openAppSettings` is the platform call.
    final withAction =
        denied &&
        !widget.stageMode &&
        hearingHintAction(HearingHint.permission) ==
            HearingHintAction.openSettings;
    final text = Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: withAction
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                message,
                TextButton(
                  key: const Key('practice-failure-action'),
                  style: TextButton.styleFrom(
                    minimumSize: const Size(48, 48),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  onPressed: () => unawaited(openAppSettings()),
                  child: Text(uiText(context, HearingHintCopy.openSettings)),
                ),
              ],
            )
          : message,
    );
    // Stage: one live-region node (the body may have been scrolled away).
    return widget.stageMode
        ? Semantics(liveRegion: true, container: true, child: text)
        : text;
  }

  Widget _topBar(BuildContext context, V1Lesson lesson) {
    final t = _c.tempo;
    return Row(
      children: [
        if (!widget.stageMode) ...[
          GlassIconButton(
            icon: '‹',
            semanticLabel: localized(context, 'Back', 'Geri'),
            onTap: () => Navigator.of(context).maybePop(),
          ),
          const SizedBox(width: 12),
        ],
        Expanded(
          child: Text(
            lesson.title.of(context),
            style: hankenText(size: 17, weight: FontWeight.w600),
          ),
        ),
        if (!_freeTempo)
          Text(
            ltrNotation(context, '♩=${t.bpm}/${t.targetBpm}'),
            key: const Key('practice-tempo-label'),
            style: monoText(size: 12, letterSpacing: .4),
          ),
      ],
    );
  }
}
