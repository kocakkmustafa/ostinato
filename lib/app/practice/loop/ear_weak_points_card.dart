import 'package:flutter/material.dart';

import '../../app_theme.dart';
import '../../bidi_notation.dart';
import '../../course/ear_weak_points.dart';
import '../../course/ear_weak_points_copy.dart';
import '../../design/ostinato_theme.dart';
import '../../design/ostinato_tokens.dart';
import '../../design/widgets.dart';
import '../../ui_copy.dart';
import 'ear_review_due.dart';

/// O2-087-T2: what happened to the file behind that card ([copy]: written by a
/// newer version, or damaged). One live region, read once.
class EarWeakPointsNotice extends StatelessWidget {
  const EarWeakPointsNotice({super.key, required this.copy});

  final UiCopy copy;

  @override
  Widget build(BuildContext context) => GlassCard(
    child: Semantics(
      key: const Key('ear-weak-notice'),
      container: true,
      liveRegion: true,
      child: Text(
        uiText(context, copy),
        style: hankenText(size: OstinatoType.small, height: 1.45),
      ),
    ),
  );
}

/// OST-080: the ear course's "Exercises you found tricky" card.
///
/// Pure display of [EarWeakPoint]s the caller already read from the
/// device-only record. No points = nothing is built (no empty state, no
/// placeholder, no gap). It restates the learner's own recent first-try
/// numbers; it promises nothing, asks for nothing and never leaves the
/// device. At most [earWeakMaxRows] rows; each row's action re-opens that
/// lesson through [onPractice].
class EarWeakPointsCard extends StatelessWidget {
  const EarWeakPointsCard({
    super.key,
    required this.points,
    this.dueLessonIds = const <String>{},
    required this.titleOf,
    required this.onPractice,
  });

  final List<EarWeakPoint> points;

  /// OST-080 dilim 3: lessons whose scheduled recall is below the target;
  /// each gets one calm line, no number.
  final Set<String> dueLessonIds;

  /// The lesson title for a lesson id (from the course catalog).
  final String Function(String lessonId) titleOf;

  final void Function(String lessonId) onPractice;

  @override
  Widget build(BuildContext context) {
    if (points.isEmpty) return const SizedBox.shrink();
    final palette = OstinatoPalette.of(context);
    final rows = points.take(earWeakMaxRows).toList();
    return GlassCard(
      key: const Key('ear-weak-card'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            uiText(context, EarWeakPointsCopy.title),
            style: hankenText(
              size: OstinatoType.bodyPlus,
              weight: FontWeight.w600,
            ),
          ),
          for (final p in rows) ...[
            const SizedBox(height: OstinatoSpace.smPlus),
            _row(context, p),
          ],
          const SizedBox(height: OstinatoSpace.smPlus),
          Text(
            uiText(context, EarWeakPointsCopy.note),
            style: hankenText(
              size: OstinatoType.caption,
              height: 1.4,
              color: palette.textMuted,
            ),
          ),
        ],
      ),
    );
  }

  Widget _row(BuildContext context, EarWeakPoint p) {
    // A lesson title may hold notation (tempo marks, arrows): isolate it so
    // right-to-left text cannot mirror it.
    final title = ltrNotation(context, titleOf(p.lessonId));
    final label = uiText(
      context,
      EarWeakPointsCopy.actionLabel,
      values: {'v0': title},
    );
    return Column(
      key: Key('ear-weak-row-${p.lessonId}'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          uiText(
            context,
            EarWeakPointsCopy.row,
            values: {'v0': title, 'v1': p.matched, 'v2': p.firstTries},
          ),
          style: hankenText(size: OstinatoType.body, height: 1.4),
        ),
        if (dueLessonIds.contains(p.lessonId))
          Text(
            uiText(context, EarReviewDueCopy.due),
            key: Key('ear-weak-due-${p.lessonId}'),
            style: hankenText(
              size: OstinatoType.caption,
              height: 1.4,
              color: OstinatoPalette.of(context).textMuted,
            ),
          ),
        TextButton(
          key: Key('ear-weak-action-${p.lessonId}'),
          style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
          onPressed: () => onPractice(p.lessonId),
          child: Semantics(
            label: label,
            excludeSemantics: true,
            child: Text(uiText(context, EarWeakPointsCopy.action)),
          ),
        ),
      ],
    );
  }
}
