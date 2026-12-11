part of 'practice_loop_screen.dart';

extension _PracticeLoopSetup on _PracticeLoopScreenState {
  Widget _waitHelp(BuildContext context) {
    final stage = _c.waitStage;
    if (stage == WaitStage.listening) {
      return Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Text(
          localized(
            context,
            'Listening for this note…',
            'Bu notayı dinliyorum…',
          ),
          style: hankenText(size: 13),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: GlassCard(
        key: const Key('practice-wait-hint'),
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              localized(
                context,
                "I couldn't hear this note. Play it a little stronger and on its own.",
                'Bu notayı duyamadım. Biraz daha güçlü ve tek başına çal.',
              ),
              style: hankenText(size: 13),
            ),
            if (stage == WaitStage.actions)
              Wrap(
                spacing: 8,
                children: [
                  TextButton(
                    key: const Key('practice-wait-skip'),
                    onPressed: _c.skipHeld,
                    child: Text(localized(context, 'Skip', 'Atla')),
                  ),
                  TextButton(
                    key: const Key('practice-wait-listen'),
                    onPressed: () => unawaited(_c.listenHeld()),
                    child: Text(
                      localized(
                        context,
                        'Listen to this note',
                        'Bu notayı dinle',
                      ),
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  /// The room as the hint logic needs it; `unknown` until the count-in ended.
  HearingRoom get _hintRoom {
    final floor = _c.hearing.roomFloorDb;
    if (floor == null) return HearingRoom.unknown;
    return roomNoiseFor(floor) == RoomNoise.quiet
        ? HearingRoom.quiet
        : HearingRoom.noisy;
  }

  /// OST-150: the live card's button. The run STOPS and is reset (no summary,
  /// no result page, no weekly credit; the microphone closes because the
  /// wizard needs it), the wizard opens at its room step, and back here Play
  /// starts a fresh run.
  Future<void> _stopAndCheckSetup() async {
    if (_settingUp) return;
    // Play is off for the whole stop (the microphone is still closing).
    _update(() => _settingUp = true);
    try {
      await _c.stopForSetup();
      if (!mounted) return;
      _update(() => _cardHint = null);
      await _openSetup(SetupStep.room);
    } finally {
      if (mounted) _update(() => _settingUp = false);
    }
  }

  /// OST-078: the live card names the likely cause in neutral words. OST-150:
  /// the two hints whose text says "stop here and check the setup" (silent
  /// microphone, noisy room) carry that button on the plain screen; the other
  /// hints have none (it would do nothing). The permission hint, shown once
  /// the run failed, has its own Settings button. In the stage the listening
  /// band owns the way to the setup, so the card has no button there.
  Widget _setupCard(BuildContext context) {
    final route = _c.inputRoute;
    final hint = _cardHint ??= selectHearingHint(
      HearingHintInput(
        recent: _c.hearing.recentUnheard,
        room: _hintRoom,
        floorDb: _c.hearing.roomFloorDb,
        peakLevelDb: _c.hearing.peakLevelDb,
        headsetInput:
            route == AudioRoute.wiredHeadset || route == AudioRoute.bluetooth,
      ),
    );
    final withSetup =
        !widget.stageMode &&
        hearingHintAction(hint) == HearingHintAction.openSetup;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: GlassCard(
        key: const Key('practice-setup-card'),
        padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    key: const Key('practice-hint-live'),
                    liveRegion: true,
                    container: true,
                    child: Text(
                      uiText(context, HearingHintCopy.forHint(hint)),
                      key: const Key('practice-hint-text'),
                      style: hankenText(size: 13, height: 1.4),
                    ),
                  ),
                  if (withSetup)
                    TextButton(
                      key: const Key('practice-hint-setup'),
                      style: TextButton.styleFrom(
                        minimumSize: const Size(48, 48),
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      onPressed: () => unawaited(_stopAndCheckSetup()),
                      child: Text(
                        uiText(context, HearingHintCopy.stopAndCheckSetup),
                      ),
                    ),
                ],
              ),
            ),
            IconButton(
              key: const Key('practice-setup-card-close'),
              tooltip: localized(context, 'Close', 'Kapat'),
              onPressed: _c.dismissSetupCard,
              icon: const Icon(Icons.close),
            ),
          ],
        ),
      ),
    );
  }

  Widget _micStrip(BuildContext context) {
    final palette = OstinatoPalette.of(context);
    final theme = PracticeVisualThemeScope.of(context);
    final state = _c.running ? _c.micState : MicStripState.silent;
    final label = !_c.running
        ? localized(context, 'Microphone off', 'Mikrofon kapalı')
        : switch (state) {
            MicStripState.silent => localized(
              context,
              'Quiet — I listen once you play',
              'Sessiz — çalmaya başlayınca dinliyorum',
            ),
            MicStripState.hearing => localized(
              context,
              'I hear you',
              'Seni duyuyorum',
            ),
            MicStripState.unclear => localized(
              context,
              "I hear you but can't tell the note apart",
              'Duyuyorum ama ayırt edemiyorum',
            ),
          };
    Widget count(PracticeMark m, String name, {bool first = false}) {
      final style = theme.style(m);
      return Semantics(
        label: '$name ${_c.countOf(m)}',
        child: ExcludeSemantics(
          child: Padding(
            padding: EdgeInsets.only(left: first ? 0 : 8),
            child: Text(
              '${style.symbol}${_c.countOf(m)}',
              key: Key('practice-count-${m.name}'),
              style: monoText(size: 13, color: style.color, letterSpacing: .2),
            ),
          ),
        ),
      );
    }

    final meter = SizedBox(
      width: 46,
      height: 16,
      child: CustomPaint(
        painter: _LevelBars(_c.running ? _c.hearing.meter : 0, palette.ink),
      ),
    );
    final micIcon = Icon(
      _c.running ? Icons.mic : Icons.mic_off,
      size: 18,
      color: palette.ink,
    );
    final labelText = widget.listeningOff
        ? Text(
            uiText(context, StageCopy.counterOff),
            key: const Key('stage-listening-off-counter'),
            style: hankenText(size: 12.5),
          )
        : Text(
            label,
            key: const Key('practice-mic-label'),
            style: hankenText(size: 12.5),
          );
    final counters = <(PracticeMark, String)>[
      (PracticeMark.correct, localized(context, 'Correct', 'Doğru')),
      (
        PracticeMark.differentNote,
        _criteria.rhythm
            ? uiText(context, RhythmCopy.earlyOrLate)
            : localized(context, 'Different note', 'Farklı nota'),
      ),
      (
        PracticeMark.couldNotHear,
        localized(context, "Couldn't hear", 'Duyamadım'),
      ),
    ];

    // OST-097 (DEN-AE-21): above 1.3x text the one-row strip leaves the label
    // a few dp (it split words, and the counters overflowed). It then takes
    // three rows: icon and level bar, the label on the full width, the
    // counters wrapping underneath. Up to 1.3x the strip is exactly the old
    // one-row strip. The level bar stays 46 dp wide; the counters keep their
    // left-to-right isolation in both layouts.
    if (MediaQuery.textScalerOf(context).scale(14) > 14 * 1.3 + 0.05) {
      return GlassCard(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [micIcon, const SizedBox(width: 8), meter]),
            const SizedBox(height: 6),
            labelText,
            if (!widget.listeningOff)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Directionality(
                  textDirection: TextDirection.ltr,
                  child: Wrap(
                    key: const Key('practice-counts'),
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      for (final (m, name) in counters)
                        count(m, name, first: true),
                    ],
                  ),
                ),
              ),
          ],
        ),
      );
    }

    return GlassCard(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        children: [
          micIcon,
          const SizedBox(width: 8),
          meter,
          const SizedBox(width: 8),
          Expanded(child: labelText),
          if (!widget.listeningOff) const SizedBox(width: 8),
          // Each counter is a glyph and a number. In a right-to-left locale
          // the bidi algorithm put the glyph after the number ("0✓") and
          // mirrored the row; the group reads left to right everywhere.
          if (!widget.listeningOff)
            Directionality(
              textDirection: TextDirection.ltr,
              child: Row(
                key: const Key('practice-counts'),
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final (i, (m, name)) in counters.indexed)
                    count(m, name, first: i == 0),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
