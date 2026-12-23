import 'package:flutter/material.dart';

import '../app_locale.dart';
import '../app_theme.dart';
import '../design/ostinato_theme.dart';
import '../design/ostinato_tokens.dart';
import '../design/widgets.dart';
import '../first_minutes/first_minutes_copy.dart' show StageIntroCopy;
import '../ui_copy.dart';
import 'stage_body_fit.dart';

/// O2-072: "Home has changed", shown once to a learner who updates from 1.0.x
/// and would otherwise meet the stage where the library was. It names what the
/// stage holds and offers the old library in one tap, so nobody has to search
/// for their lessons. A page of its own (not a dialog): it scrolls at any text
/// size and a tap outside cannot dismiss it unread.
class StageIntroScreen extends StatelessWidget {
  const StageIntroScreen({
    super.key,
    required this.onDone,
    required this.onOpenLibrary,
  });

  final VoidCallback onDone;
  final VoidCallback onOpenLibrary;

  @override
  Widget build(BuildContext context) {
    final palette = OstinatoPalette.of(context);
    // Above 1.3x the longest title word is wider than a phone at the display
    // size and would break in the middle.
    final large = stageLargeText(context);
    return Scaffold(
      key: const Key('stage-intro'),
      backgroundColor: palette.surface,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, box) => SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: box.maxHeight),
              child: Padding(
                padding: const EdgeInsets.all(OstinatoSpace.xl),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Semantics(
                      header: true,
                      child: Text(
                        uiText(context, StageIntroCopy.title),
                        key: const Key('stage-intro-title'),
                        style: hankenText(
                          size: large
                              ? OstinatoType.heading
                              : OstinatoType.display,
                          weight: FontWeight.w600,
                          height: 1.12,
                        ),
                      ),
                    ),
                    const SizedBox(height: OstinatoSpace.md),
                    Text(
                      uiText(context, StageIntroCopy.body),
                      key: const Key('stage-intro-body'),
                      style: hankenText(
                        size: OstinatoType.bodyPlus,
                        height: 1.55,
                        color: palette.textBody,
                      ),
                    ),
                    const SizedBox(height: OstinatoSpace.xl),
                    PrimaryButton(
                      key: const Key('stage-intro-done'),
                      label: uiText(context, StageIntroCopy.dismiss),
                      onPressed: onDone,
                    ),
                    const SizedBox(height: OstinatoSpace.smPlus),
                    PrimaryButton(
                      key: const Key('stage-intro-library'),
                      dim: true,
                      label: localized(
                        context,
                        'Open the library',
                        'Kütüphaneyi aç',
                      ),
                      onPressed: onOpenLibrary,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
