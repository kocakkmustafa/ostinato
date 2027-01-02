import 'package:flutter/material.dart';

import '../app_locale.dart';
import '../app_theme.dart';
import '../design/choice_row.dart';
import '../design/ostinato_theme.dart';
import '../design/ostinato_tokens.dart';
import '../design/text_row.dart';
import '../design/widgets.dart';
import '../practice/loop/v1_course_copy.dart';
import '../stage/stage_copy.dart';
import '../ui_copy.dart';
import 'piece.dart';
import 'piece_assets.dart';
import 'piece_copy.dart';
import 'piece_library.dart';
import 'piece_frame.dart';
import 'piece_screen.dart';

/// The name of the course a piece belongs to, as the app names it elsewhere.
String pieceCourseName(BuildContext context, PieceCourse course) =>
    uiText(context, switch (course) {
      PieceCourse.piano => V1CourseCopy.titleOf('pno'),
      PieceCourse.voice => V1CourseCopy.titleOf('voc'),
      _ => StageCopy.guitar,
    });

/// The Turkish name of an own piece in Turkish, else the stored title.
String pieceTitle(BuildContext context, Piece piece) =>
    localized(context, piece.title, piece.titleTr ?? piece.title);

/// OS-48: the pieces by course and level.
class PieceLibraryScreen extends StatefulWidget {
  const PieceLibraryScreen({super.key});

  @override
  State<PieceLibraryScreen> createState() => _PieceLibraryScreenState();
}

class _PieceLibraryScreenState extends State<PieceLibraryScreen> {
  Future<PieceLibrary>? _library;
  PieceCourse _course = shippedPieceCourses.first;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _library ??= loadPieceLibrary(DefaultAssetBundle.of(context));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    key: const Key('piece-library'),
    backgroundColor: OstinatoPalette.of(context).surface,
    body: PieceFrame(
      title: uiText(context, PieceCopy.title),
      children: [
        FutureBuilder<PieceLibrary>(
          future: _library,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return Text(
                uiText(context, PieceCopy.loadFailed),
                key: const Key('piece-load-failed'),
                style: hankenText(),
              );
            }
            final library = snapshot.data;
            if (library == null) {
              return const Center(child: CircularProgressIndicator());
            }
            return _list(context, library);
          },
        ),
      ],
    ),
  );

  Widget _list(BuildContext context, PieceLibrary library) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Wrap(
        spacing: OstinatoSpace.sm,
        runSpacing: OstinatoSpace.sm,
        children: [
          for (final course in shippedPieceCourses)
            ChoiceWord(
              key: Key('piece-course-${course.name}'),
              label: pieceCourseName(context, course),
              selected: course == _course,
              onSelected: (_) => setState(() => _course = course),
            ),
        ],
      ),
      for (final level in library.levelsOf(_course)) ...[
        const SizedBox(height: OstinatoSpace.lg),
        kicker(uiText(context, PieceFrame.level, values: {'v0': level})),
        const SizedBox(height: OstinatoSpace.sm),
        for (final piece in library.find(_course, level: level))
          _row(context, piece),
      ],
    ],
  );

  Widget _row(BuildContext context, Piece piece) => Semantics(
    button: true,
    child: FocusRing(
      child: InkWell(
        key: Key('piece-${piece.id}'),
        onTap: () => Navigator.of(context).push<void>(
          MaterialPageRoute<void>(builder: (_) => PieceScreen(piece: piece)),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: TextRow(
            gapBelow: OstinatoSpace.md,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      pieceTitle(context, piece),
                      style: hankenText(
                        size: OstinatoType.bodyPlus,
                        weight: FontWeight.w500,
                      ),
                    ),
                    Text(
                      uiText(
                        context,
                        piece.kind == PieceKind.own
                            ? PieceCopy.ownPiece
                            : PieceCopy.oldWork,
                      ),
                      style: hankenText(size: OstinatoType.caption),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right),
            ],
          ),
        ),
      ),
    ),
  );
}
