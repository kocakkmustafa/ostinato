import '../app_theme.dart';
import 'package:flutter/material.dart';
import 'package:ostinato_posture/ostinato_posture.dart';

import '../content.dart';
import '../app_locale.dart';
import '../design/app_scope.dart';
import '../design/large_text.dart';
import '../design/ostinato_theme.dart';
import '../design/ostinato_tokens.dart';
import '../design/widgets.dart';
import '../practice/camera/camera_lesson.dart' show kSittingLessonId;
import 'guitar_practice_cards.dart' show openGuitarLesson;

/// A posture page of the old catalogue: notes to read, nothing is measured
/// here (O2-078). A guide says where the phone stands, a reference shows the
/// recorded band; both lead to the course's real sitting lesson, where the
/// camera hint is.
class LessonScoredScreenRoute extends StatelessWidget {
  const LessonScoredScreenRoute({
    super.key,
    required this.discipline,
    required this.lesson,
    required this.hue,
  });
  final Discipline discipline;
  final Lesson lesson;
  final InstrumentHue hue;

  @override
  Widget build(BuildContext context) {
    final hue = OstinatoPalette.of(context).instrument(discipline.id);
    final PostureContract? contract = ContentRepositoryScope.of(
      context,
    ).contractOrNull(discipline.id);
    final bool isGuide = lesson.kind == LessonKind.guide;
    // Only the guitar course has the lesson; voice and piano are not open.
    final bool hasLesson = discipline.id == 'guitar';

    return Scaffold(
      backgroundColor: OstinatoPalette.of(context).surface,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            OstinatoSpace.xlMinus,
            OstinatoSpace.mdPlus,
            OstinatoSpace.xlMinus,
            OstinatoSpace.xxl,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              GlassIconButton(
                icon: '‹',
                semanticLabel: localized(context, 'Back', 'Geri'),
                onTap: () => Navigator.of(context).pop(),
              ),
              const SizedBox(height: OstinatoSpace.xlMid),
              Text(
                catalogName(context, lesson.id, lesson.displayName),
                key: const Key('state-lesson-scored'),
                style: hankenText(
                  size: OstinatoType.headingPlus,
                  weight: FontWeight.w600,
                  height: 1.15,
                ),
              ),
              const SizedBox(height: OstinatoSpace.mdMinus),
              Text(
                '${lessonMetadata(context, lesson.minutes, lesson.focus)} '
                '· ${catalogUpperName(context, discipline.id, discipline.displayName)}',
                style: monoText(),
              ),
              const SizedBox(height: OstinatoSpace.xlMinus),
              if (!isGuide && contract != null) ...<Widget>[
                GlassCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      kicker(
                        localized(
                          context,
                          'Recorded from teachers',
                          'Eğitmenlerden kaydedilen aralık',
                        ),
                        color: hue.ink,
                      ),
                      const SizedBox(height: OstinatoSpace.xsPlus),
                      Center(
                        child: SizedBox(
                          width: OstinatoSize.figureWidth,
                          height: OstinatoSize.figureHeight,
                          child: CustomPaint(
                            painter: SkeletonFigurePainter(
                              color: OstinatoPalette.of(context).ink,
                              markerColor: OstinatoPalette.of(
                                context,
                              ).textMuted,
                              bandLowDeg: contract.bandLowDeg,
                              bandHighDeg: contract.bandHighDeg,
                              bandColor: hue.band,
                              markerDeg: contract.cueThresholdDeg,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: OstinatoSpace.xsPlus),
                      Text(
                        localized(
                          context,
                          "{v0} {v1} sit between {v2}° and {v3}° of trunk tilt — a band {v4}° wide. The dashed line marks {v5}°, the edge of what we will still call the same way of sitting. There is no point inside the band that is more correct than another.",
                          "{v0} {v1} için ölçülen gövde eğimi {v2}°–{v3}° arasındadır; aralık genişliği {v4}°. Kesikli çizgi, aynı oturuş biçimi saydığımız {v5}° sınırını gösterir. Aralığın içindeki bir nokta diğerinden daha doğru değildir.",
                          values: {
                            "v0": contract.teacherCount,
                            "v1": catalogSourceClass(
                              context,
                              contract.sourceClass,
                            ),
                            "v2": AppDecimal(contract.bandLowDeg, 1),
                            "v3": AppDecimal(contract.bandHighDeg, 1),
                            "v4": AppDecimal(
                              contract.bandHighDeg - contract.bandLowDeg,
                              1,
                            ),
                            "v5": AppDecimal(contract.cueThresholdDeg, 1),
                          },
                        ),
                        style: hankenText(
                          size: OstinatoType.smallPlus,
                          height: 1.55,
                        ),
                      ),
                      const SizedBox(height: OstinatoSpace.sm),
                      // The drawing measures nobody: solid trunk, dashed arms.
                      Text(
                        localized(
                          context,
                          'The dashed arms are shown for shape only.',
                          'Kesikli kollar yalnız biçimi gösterir.',
                        ),
                        style: hankenText(
                          size: OstinatoType.captionPlus,
                          color: OstinatoPalette.of(context).textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: OstinatoSpace.lg),
              ],
              Container(
                padding: textRoom(
                  context,
                  const EdgeInsets.symmetric(
                    horizontal: OstinatoSpace.lgPlus,
                    vertical: OstinatoSpace.lg,
                  ),
                ),
                decoration: BoxDecoration(
                  color: OstinatoPalette.of(context).controlSurface,
                  borderRadius: BorderRadius.circular(OstinatoRadius.lgPlus),
                  border: Border.all(
                    color: OstinatoPalette.of(context).glassBorder,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    kicker(
                      localized(
                        context,
                        'About this page',
                        'Bu sayfa hakkında',
                      ),
                    ),
                    const SizedBox(height: OstinatoSpace.sm),
                    Text(
                      isGuide
                          ? localized(
                              context,
                              'Put the phone to your side at chest height, about two metres away. Both shoulders and both hips should be in view, with light in front of you.',
                              'Telefonu yanına, göğüs hizasına, yaklaşık iki metre uzağa koy. İki omzun ve iki kalçan görüntüde, ışık önünde olsun.',
                            )
                          : localized(
                              context,
                              'These are notes to read; nothing is measured here.',
                              'Bunlar okuma notları; burada hiçbir şey ölçülmez.',
                            ),
                      style: hankenText(
                        size: OstinatoType.smallPlus,
                        height: 1.55,
                      ),
                    ),
                    if (hasLesson) ...<Widget>[
                      const SizedBox(height: OstinatoSpace.sm),
                      Text(
                        localized(
                          context,
                          'In the sitting lesson you set up your own position. The camera can give a hint there; you can also do the lesson without it.',
                          'Oturuş dersinde kendi oturuşunu kurarsın. Kamera orada ipucu verebilir; dersi kamerasız da yapabilirsin.',
                        ),
                        style: hankenText(
                          size: OstinatoType.smallPlus,
                          height: 1.55,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (hasLesson) ...<Widget>[
                const SizedBox(height: OstinatoSpace.xlMinus),
                PrimaryButton(
                  key: const Key('open-sitting-lesson'),
                  label: localized(
                    context,
                    'Open the sitting lesson',
                    'Oturuş dersini aç',
                  ),
                  onPressed: () => openGuitarLesson(context, kSittingLessonId),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
