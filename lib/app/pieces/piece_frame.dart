import 'package:flutter/material.dart';

import '../app_locale.dart';
import '../design/large_text.dart';
import '../design/ostinato_theme.dart';
import '../design/ostinato_tokens.dart';
import '../design/widgets.dart';
import '../ui_copy.dart';

/// The body of both piece screens: back, a title, a scrolling column.
class PieceFrame extends StatelessWidget {
  const PieceFrame({super.key, required this.title, required this.children});

  static const UiCopy level = ('Level {v0}', 'Seviye {v0}');

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: SingleChildScrollView(
      padding: textRoom(
        context,
        const EdgeInsets.fromLTRB(
          OstinatoSpace.lg,
          OstinatoSpace.mdPlus,
          OstinatoSpace.lg,
          OstinatoSpace.xlMid,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: GlassIconButton(
              key: const Key('piece-back'),
              icon: '‹',
              semanticLabel: localized(context, 'Back', 'Geri'),
              onTap: () => Navigator.of(context).pop(),
            ),
          ),
          const SizedBox(height: OstinatoSpace.md),
          Semantics(
            header: true,
            child: Text(
              title,
              style: hankenText(
                size: OstinatoType.lead,
                weight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(height: OstinatoSpace.md),
          ...children,
        ],
      ),
    ),
  );
}
