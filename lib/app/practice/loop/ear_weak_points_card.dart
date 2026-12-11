import 'package:flutter/material.dart';

import '../../app_theme.dart';
import '../../bidi_notation.dart';
import '../../course/ear_weak_points.dart';
import '../../course/ear_weak_points_copy.dart';
import '../../design/ostinato_theme.dart';
import '../../design/widgets.dart';
import '../../ui_copy.dart';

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
    required this.titleOf,
    required this.onPractice,
  });

  final List<EarWeakPoint> points;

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
            style: hankenText(size: 15, weight: FontWeight.w600),
          ),
          for (final p in rows) ...[
            const SizedBox(height: 10),
            _row(context, p),
          ],
          const SizedBox(height: 10),
          Text(
            uiText(context, EarWeakPointsCopy.note),
            style: hankenText(size: 12, height: 1.4, color: palette.textMuted),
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
          style: hankenText(size: 14, height: 1.4),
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
