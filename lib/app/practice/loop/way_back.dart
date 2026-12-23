import 'package:flutter/material.dart';

import '../../design/ostinato_theme.dart';
import '../../design/ostinato_tokens.dart';
import '../../ui_copy.dart';
import 'v1_course_catalog.dart';

/// O2-096: the way from a checkpoint or test back to the lesson that teaches
/// what is missing. The lesson files name the lessons (`goBack`).
final class WayBack {
  const WayBack({required this.state, required this.onOpen});

  final V1CourseState state;

  /// Leaves the checkpoint and opens the lesson from the course list.
  final void Function(V1CourseLesson lesson) onOpen;
}

/// The lessons of [ids] under a one-line [heading]: a button for a lesson
/// that is open, only its name for one that is not. Shows nothing without a
/// [wayBack] or without a known lesson.
class WayBackCard extends StatelessWidget {
  const WayBackCard({
    super.key,
    required this.wayBack,
    required this.ids,
    required this.heading,
  });

  final WayBack? wayBack;
  final List<String> ids;
  final UiCopy heading;

  @override
  Widget build(BuildContext context) {
    final way = wayBack;
    final lessons = [for (final id in ids) ?way?.state.catalog.lesson(id)];
    if (way == null || lessons.isEmpty) return const SizedBox.shrink();
    final style = hankenText(size: OstinatoType.smallPlus, height: 1.4);
    return Padding(
      key: const Key('way-back'),
      padding: const EdgeInsets.only(top: OstinatoSpace.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(uiText(context, heading), style: style),
          for (final l in lessons)
            if (way.state.isOpen(l.id))
              TextButton(
                key: Key('way-back-${l.id}'),
                style: TextButton.styleFrom(
                  alignment: AlignmentDirectional.centerStart,
                  minimumSize: const Size(48, 48),
                  padding: EdgeInsets.zero,
                ),
                onPressed: () => way.onOpen(l),
                child: Text(l.lesson.title.of(context)),
              )
            else
              Padding(
                padding: const EdgeInsets.symmetric(vertical: OstinatoSpace.xs),
                child: Text(l.lesson.title.of(context), style: style),
              ),
        ],
      ),
    );
  }
}
