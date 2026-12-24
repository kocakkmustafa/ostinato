import 'package:flutter/material.dart';

import '../account_connection.dart';
import '../app_locale.dart';
import '../app_theme.dart';
import '../design/app_scope.dart';
import '../design/ostinato_theme.dart';
import '../design/ostinato_tokens.dart';
import '../design/text_row.dart';
import '../design/widgets.dart';
import '../ui_copy.dart';
import 'retention_copy.dart';
import 'weekly_goal.dart';
import 'weekly_goal_store.dart';

/// Small weekly goal card for the home screen (F5.2). Hidden while loading
/// or when the local file cannot be read: the home screen never waits on it.
class WeeklyGoalCard extends StatefulWidget {
  const WeeklyGoalCard({super.key, this.storeFactory});

  final WeeklyGoalStore Function(String? accountUserId)? storeFactory;

  @override
  State<WeeklyGoalCard> createState() => _WeeklyGoalCardState();
}

class _WeeklyGoalCardState extends State<WeeklyGoalCard> {
  WeeklyGoalStore? _store;
  String? _accountId;
  WeeklyGoalStatus? _status;
  bool _busy = false;
  int _loadToken = 0;

  /// O2-087-T2: the damaged file was set aside. Told from the read that takes
  /// the event until the learner uses the card or the account changes.
  bool _setAside = false;

  @override
  void initState() {
    super.initState();
    WeeklyGoalStore.revision.addListener(_reload);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final id = AccountScope.maybeOf(context)?.currentUserId;
    if (_store == null || id != _accountId) {
      _accountId = id;
      _store =
          widget.storeFactory?.call(id) ?? WeeklyGoalStore(accountUserId: id);
      _status = null;
      _setAside = false;
      _reload();
    }
  }

  @override
  void dispose() {
    WeeklyGoalStore.revision.removeListener(_reload);
    super.dispose();
  }

  void _reload() {
    final store = _store;
    if (store == null) return;
    final token = ++_loadToken;
    store.load().then(
      (status) {
        if (!mounted || token != _loadToken) return;
        setState(() {
          _status = status;
          if (store.takeSetAside()) _setAside = true;
        });
      },
      onError: (Object _) {
        if (mounted && token == _loadToken) setState(() => _status = null);
      },
    );
  }

  Future<void> _write(
    Future<WeeklyGoalStatus> Function(WeeklyGoalStore store) action, {
    UiCopy? done,
  }) async {
    final store = _store;
    if (store == null || _busy) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    setState(() {
      _busy = true;
      _setAside = false;
    });
    try {
      final status = await action(store);
      if (!mounted) return;
      setState(() => _status = status);
      if (done != null) {
        messenger?.showSnackBar(SnackBar(content: Text(uiText(context, done))));
      }
    } catch (_) {
      if (mounted) {
        messenger?.showSnackBar(
          SnackBar(content: Text(uiText(context, RetentionCopy.saveFailed))),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openGoalSheet(WeeklyGoalStatus status) async {
    final rules = _store!.rules;
    final voiceCourseLive =
        context
            .getInheritedWidgetOfExactType<ContentRepositoryScope>()
            ?.repo
            .disciplines
            .any((d) => d.id == 'voice' && d.status == 'live') ??
        false;
    final choice = await showModalBottomSheet<Object>(
      context: context,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            OstinatoSpace.xlMinus,
            0,
            OstinatoSpace.xlMinus,
            OstinatoSpace.xlMinus,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                uiText(sheet, RetentionCopy.goalTitle),
                style: hankenText(
                  size: OstinatoType.title,
                  weight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: OstinatoSpace.xs),
              Text(
                uiText(sheet, RetentionCopy.goalNote),
                style: hankenText(size: OstinatoType.captionPlus, height: 1.4),
              ),
              const SizedBox(height: OstinatoSpace.md),
              Wrap(
                spacing: OstinatoSpace.sm,
                runSpacing: OstinatoSpace.sm,
                children: [
                  for (
                    var n = rules.minSessionsPerWeek;
                    n <= rules.maxSessionsPerWeek;
                    n++
                  )
                    ChoiceChip(
                      key: Key('weekly-goal-option-$n'),
                      label: Text(appInteger(sheet, n)),
                      selected: n == status.goal,
                      onSelected: (_) => Navigator.of(sheet).pop(n),
                    ),
                ],
              ),
              // OST-178: the voice rest day is offered only while the library
              // data has a live voice course (2.0 ships guitar only). The
              // recording path and strings stay for 2.x.
              if (voiceCourseLive) ...[
                const Divider(height: OstinatoSpace.xlPlus),
                OutlinedButton.icon(
                  key: const Key('weekly-goal-voice-rest'),
                  icon: const Icon(Icons.bedtime_outlined),
                  label: Text(uiText(sheet, RetentionCopy.voiceRest)),
                  onPressed: () => Navigator.of(sheet).pop('rest'),
                ),
                const SizedBox(height: OstinatoSpace.xsPlus),
                Text(
                  uiText(sheet, RetentionCopy.voiceRestNote),
                  style: hankenText(size: OstinatoType.caption, height: 1.4),
                ),
              ],
            ],
          ),
        ),
      ),
    );
    if (!mounted) return;
    if (choice is int && choice != status.goal) {
      await _write((s) => s.setGoal(choice));
    } else if (choice == 'rest') {
      await _write(
        (s) => s.recordVoiceRestDay(),
        done: RetentionCopy.offAppSaved,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final status = _status;
    if (status == null) return const SizedBox.shrink();
    final p = OstinatoPalette.of(context);
    final ink = p.voice.ink;
    String n(int v) => appInteger(context, v);
    return Padding(
      padding: const EdgeInsets.only(top: OstinatoSpace.smPlus),
      child: GlassCard(
        key: const Key('weekly-goal-card'),
        borderRadius: OstinatoRadius.lgPlus,
        padding: const EdgeInsets.fromLTRB(
          OstinatoSpace.lgPlus,
          OstinatoSpace.mdPlus,
          OstinatoSpace.lgPlus,
          OstinatoSpace.smPlus,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            kicker(uiText(context, RetentionCopy.kicker), color: ink),
            const SizedBox(height: OstinatoSpace.sm),
            if (_setAside)
              Padding(
                padding: const EdgeInsets.only(bottom: OstinatoSpace.sm),
                child: Semantics(
                  key: const Key('weekly-goal-file-notice'),
                  container: true,
                  liveRegion: true,
                  child: Text(
                    uiText(context, RetentionCopy.goalQuarantined),
                    style: hankenText(size: OstinatoType.small, height: 1.45),
                  ),
                ),
              ),
            TextRow(
              children: [
                Expanded(
                  child: Text(
                    uiText(
                      context,
                      RetentionCopy.progress,
                      values: {'v0': n(status.credit), 'v1': n(status.goal)},
                    ),
                    key: const Key('weekly-goal-progress'),
                    style: hankenText(
                      size: OstinatoType.leadPlus,
                      weight: FontWeight.w600,
                    ),
                  ),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var i = 0; i < status.goal; i++)
                      Padding(
                        padding: const EdgeInsetsDirectional.only(
                          start: OstinatoSpace.xsNudge,
                        ),
                        child: ExcludeSemantics(
                          child: Icon(
                            i < status.credit
                                ? Icons.circle
                                : Icons.circle_outlined,
                            size: 13,
                            color: ink,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: OstinatoSpace.xsPlus),
            Text(
              [
                status.currentWeekMet
                    ? uiText(context, RetentionCopy.met)
                    : uiText(
                        context,
                        RetentionCopy.daysLeft,
                        values: {'v0': n(status.daysLeftInWeek)},
                      ),
                if (status.ownMarkDays > 0)
                  uiText(
                    context,
                    RetentionCopy.ownMark,
                    values: {'v0': n(status.ownMarkDays)},
                  ),
                if (status.streakActive) ...[
                  uiText(
                    context,
                    RetentionCopy.streak,
                    values: {'v0': n(status.streakWeeks)},
                  ),
                  uiText(
                    context,
                    RetentionCopy.freezes,
                    values: {'v0': n(status.freezesLeft)},
                  ),
                ] else
                  uiText(context, RetentionCopy.startStreak),
              ].join(' · '),
              key: const Key('weekly-goal-streak'),
              style: hankenText(size: OstinatoType.small, height: 1.45),
            ),
            const SizedBox(height: OstinatoSpace.xsPlus),
            Text(
              uiText(context, RetentionCopy.rules),
              style: hankenText(
                size: OstinatoType.caption,
                height: 1.4,
                color: p.textMuted,
              ),
            ),
            Wrap(
              spacing: OstinatoSpace.xs,
              children: [
                TextButton(
                  key: const Key('weekly-goal-off-app'),
                  onPressed: _busy
                      ? null
                      : () => _write(
                          (s) => s.recordOffAppPractice(),
                          done: RetentionCopy.offAppSaved,
                        ),
                  child: Text(uiText(context, RetentionCopy.offApp)),
                ),
                TextButton(
                  key: const Key('weekly-goal-settings'),
                  onPressed: _busy ? null : () => _openGoalSheet(status),
                  child: Text(uiText(context, RetentionCopy.goalButton)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
