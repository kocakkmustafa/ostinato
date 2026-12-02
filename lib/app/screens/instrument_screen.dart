import '../app_theme.dart';
import 'package:flutter/material.dart';

import '../content.dart';
import '../app_locale.dart';
import '../design/ostinato_theme.dart';
import '../design/widgets.dart';
import '../ostinato_release_policy.dart';
import 'coming_soon_instrument_screen.dart';
import 'course_screen.dart';
import 'guitar_journey_screen.dart';
import 'guitar_practice_cards.dart';
import 'piano_beginner_screen.dart';
import 'v1_home_copy.dart';
import '../ui_copy.dart';

/// Çalgı sayfası — dürüstlük kutusu ürünün vitrini (§7). Tam genişlik,
/// kurs listesinin ÜSTÜNDE, katlanabilir DEĞİL.
class InstrumentScreenRoute extends StatelessWidget {
  const InstrumentScreenRoute({super.key, required this.discipline});
  final Discipline discipline;

  @override
  Widget build(BuildContext context) {
    // v1: an instrument whose course is not open shows only "Coming soon"
    // and what the course will cover; no lessons open from it.
    if (!ostinatoOpenInstruments.contains(discipline.id)) {
      return ComingSoonInstrumentScreen(discipline: discipline);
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
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 22),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      GlassIconButton(
                        icon: '‹',
                        semanticLabel: localized(
                          context,
                          'Back to library',
                          'Kütüphaneye dön',
                        ),
                        onTap: () => Navigator.of(context).pop(),
                      ),
                      const SizedBox(height: 22),
                      Text(
                        catalogName(
                          context,
                          discipline.id,
                          discipline.displayName,
                        ),
                        style: hankenText(
                          size: 30,
                          weight: FontWeight.w600,
                          color: OstinatoPalette.of(context).inkSoft,
                        ),
                      ),
                      const SizedBox(height: 9),
                      Text(
                        uiText(context, V1HomeCopy.homeSubtitle),
                        key: const Key('instrument-short-line'),
                        style: hankenText(
                          size: 14.5,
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
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    if (discipline.id == 'guitar') ...<Widget>[
                      const MeasuredPracticeCard(),
                      const SizedBox(height: 14),
                    ],
                    const SizedBox(height: 20),
                    kicker(localized(context, 'Courses', 'Kurslar')),
                    const SizedBox(height: 10),
                    if (discipline.id == 'piano' &&
                        ostinatoLegacyWrittenCoursesVisible)
                      ListTile(
                        key: const Key('piano-beginner-entry'),
                        title: Text(
                          localized(
                            context,
                            'Piano / keyboard: written beginner course',
                            'Piyano / klavye: yazılı başlangıç kursu',
                          ),
                        ),
                        subtitle: Text(
                          localized(
                            context,
                            '16 original lessons · self-observation',
                            '16 özgün ders · öz gözlem',
                          ),
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const PianoBeginnerScreen(),
                          ),
                        ),
                      ),
                    // v1: the v1 course opens from the measured-practice card
                    // above; the pre-v1 60-lesson journey is not linked. The
                    // note tool that lived on the journey page moves here.
                    if (discipline.id == 'guitar' &&
                        !ostinatoLegacyWrittenCoursesVisible) ...<Widget>[
                      const NoteObservationCard(),
                      const SizedBox(height: 10),
                    ],
                    if (discipline.id == 'guitar' &&
                        ostinatoLegacyWrittenCoursesVisible) ...<Widget>[
                      Material(
                        color: Colors.transparent,
                        child: InkWell(
                          key: const Key('guitar-journey-entry'),
                          borderRadius: BorderRadius.circular(20),
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => const GuitarJourneyScreen(),
                            ),
                          ),
                          child: Ink(
                            padding: const EdgeInsets.all(17),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(20),
                              gradient: hue.softGradient,
                              border: Border.all(
                                color: OstinatoPalette.of(
                                  context,
                                ).controlSurface,
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        localized(
                                          context,
                                          'Guitar: first sound to independent playing',
                                          'Gitar: ilk sesten bağımsız çalmaya',
                                        ),
                                        style: hankenText(
                                          size: 19,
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
                                const SizedBox(height: 7),
                                Text(
                                  uiText(context, V1HomeCopy.writtenLabel),
                                  style: monoText(color: hue.ink),
                                ),
                                const SizedBox(height: 9),
                                Text(
                                  uiText(context, V1HomeCopy.writtenBody),
                                  style: hankenText(
                                    size: 13.5,
                                    color: OstinatoPalette.of(context).textBody,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],
                    for (final Course c in discipline.courses)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Material(
                          color: Colors.transparent,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(20),
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => CourseScreenRoute(
                                  discipline: discipline,
                                  course: c,
                                ),
                              ),
                            ),
                            child: Ink(
                              padding: const EdgeInsets.all(17),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(20),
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
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: <Widget>[
                                      // Bugün "Foundations" (kısa) ama sabit
                                      // genişlikli chevron'un yanında Expanded
                                      // olmadan aynı taşma sınıfı bekliyor
                                      // (bkz. live_screen.dart başlık düzeltmesi).
                                      Expanded(
                                        child: Text(
                                          catalogName(
                                            context,
                                            c.id,
                                            c.displayName,
                                          ),
                                          style: hankenText(
                                            size: 19,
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
                                  const SizedBox(height: 7),
                                  Text(
                                    courseMetadata(
                                      context,
                                      c.level,
                                      c.estimatedMinutes,
                                      c.lessons.length,
                                    ),
                                    style: monoText(color: hue.ink),
                                  ),
                                  const SizedBox(height: 11),
                                  Text(
                                    catalogGoal(context, c.id, c.goal),
                                    style: hankenText(
                                      size: 13.5,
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
