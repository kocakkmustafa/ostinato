import '../app_theme.dart';
import 'package:flutter/material.dart';

import '../content.dart';
import '../app_locale.dart';
import '../design/large_text.dart';
import '../design/ostinato_theme.dart';
import '../design/ostinato_tokens.dart';
import '../design/text_row.dart';
import '../design/widgets.dart';
import '../ostinato_release_policy.dart';
import 'course_screen.dart';
import 'guitar_practice_cards.dart';
import 'v1_home_copy.dart';
import '../ui_copy.dart';

/// Çalgı sayfası — dürüstlük kutusu ürünün vitrini (§7). Tam genişlik,
/// kurs listesinin ÜSTÜNDE, katlanabilir DEĞİL.
class InstrumentScreenRoute extends StatelessWidget {
  const InstrumentScreenRoute({
    super.key,
    required this.discipline,
    this.fromLibrary = true,
  });
  final Discipline discipline;

  /// Whether back leads to the library; the stage opens this page too.
  final bool fromLibrary;

  @override
  Widget build(BuildContext context) {
    // v1: an instrument whose course is not open has no page and no lessons
    // open from it. The library links no such card (1.0.3), so this is only a
    // guard: it renders nothing rather than a half-open course.
    if (!ostinatoOpenInstruments.contains(discipline.id)) {
      return const SizedBox.shrink();
    }
    final InstrumentHue hue = OstinatoPalette.of(
      context,
    ).instrument(discipline.id);

    return Scaffold(
      backgroundColor: OstinatoPalette.of(context).surface,
      body: SafeArea(
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              DecoratedBox(
                decoration: BoxDecoration(gradient: hue.gradient),
                child: Padding(
                  padding: textRoom(
                    context,
                    const EdgeInsets.fromLTRB(
                      OstinatoSpace.xlMinus,
                      OstinatoSpace.mdPlus,
                      OstinatoSpace.xlMinus,
                      OstinatoSpace.xlMid,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      GlassIconButton(
                        icon: '‹',
                        semanticLabel: fromLibrary
                            ? localized(
                                context,
                                'Back to library',
                                'Kütüphaneye dön',
                              )
                            : localized(context, 'Back', 'Geri'),
                        onTap: () => Navigator.of(context).pop(),
                      ),
                      const SizedBox(height: OstinatoSpace.xlMid),
                      Text(
                        catalogName(
                          context,
                          discipline.id,
                          discipline.displayName,
                        ),
                        style: hankenText(
                          size: OstinatoType.display,
                          weight: FontWeight.w600,
                          color: OstinatoPalette.of(context).inkSoft,
                        ),
                      ),
                      const SizedBox(height: OstinatoSpace.smNudge),
                      Text(
                        uiText(context, V1HomeCopy.homeSubtitle),
                        key: const Key('instrument-short-line'),
                        style: hankenText(
                          size: OstinatoType.bodyNudge,
                          color: OstinatoPalette.of(
                            context,
                          ).inkSoft.withValues(alpha: .85),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: textRoom(
                  context,
                  const EdgeInsets.all(OstinatoSpace.xlMinus),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    if (discipline.id == 'guitar') ...<Widget>[
                      const MeasuredPracticeCard(),
                      const SizedBox(height: OstinatoSpace.mdPlus),
                    ],
                    const SizedBox(height: OstinatoSpace.xlMinus),
                    kicker(localized(context, 'Courses', 'Kurslar')),
                    const SizedBox(height: OstinatoSpace.smPlus),
                    // v1: the v1 course opens from the measured-practice card
                    // above; the pre-v1 60-lesson journey is not linked. The
                    // note tool that lived on the journey page moves here.
                    if (discipline.id == 'guitar') ...<Widget>[
                      const NoteObservationCard(),
                      const SizedBox(height: OstinatoSpace.smPlus),
                    ],
                    for (final Course c in discipline.courses)
                      Padding(
                        padding: const EdgeInsets.only(
                          bottom: OstinatoSpace.smPlus,
                        ),
                        child: Material(
                          color: Colors.transparent,
                          child: NavCardInkWell(
                            borderRadius: BorderRadius.circular(
                              OstinatoRadius.xlMinus,
                            ),
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => CourseScreenRoute(
                                  discipline: discipline,
                                  course: c,
                                ),
                              ),
                            ),
                            child: Ink(
                              padding: textRoom(
                                context,
                                const EdgeInsets.all(OstinatoSpace.lg),
                              ),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(
                                  OstinatoRadius.xlMinus,
                                ),
                                gradient: hue.softGradient,
                                border: Border.all(
                                  color: OstinatoPalette.of(
                                    context,
                                  ).controlSurface,
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  TextRow(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: <Widget>[
                                      // Bugün "Foundations" (kısa) ama sabit
                                      // genişlikli chevron'un yanında Expanded
                                      // olmadan aynı taşma sınıfı bekliyor
                                      // (başlık taşması düzeltmesi).
                                      Expanded(
                                        child: Text(
                                          catalogName(
                                            context,
                                            c.id,
                                            c.displayName,
                                          ),
                                          style: hankenText(
                                            size: OstinatoType.titleNudge,
                                            weight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                      Icon(
                                        Icons.chevron_right,
                                        color: OstinatoPalette.of(
                                          context,
                                        ).textFaint,
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: OstinatoSpace.smMinus),
                                  Text(
                                    courseMetadata(
                                      context,
                                      c.level,
                                      c.estimatedMinutes,
                                      c.lessons.length,
                                    ),
                                    style: monoText(color: hue.ink),
                                  ),
                                  const SizedBox(height: OstinatoSpace.mdMinus),
                                  Text(
                                    catalogGoal(context, c.id, c.goal),
                                    style: hankenText(
                                      size: OstinatoType.smallPlus,
                                      color: OstinatoPalette.of(
                                        context,
                                      ).textBody,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
