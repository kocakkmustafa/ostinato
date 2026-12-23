import '../app_theme.dart';

import 'package:flutter/material.dart';

import '../content.dart';
import '../app_locale.dart';
import '../catalog_copy_tr.dart';
import '../design/ostinato_theme.dart';
import '../design/ostinato_tokens.dart';
import '../design/widgets.dart';

/// Historical teacher-reference notes. This page has no camera input and
/// displays neither a body measurement nor a posture assessment.
class LessonDemoScreenRoute extends StatelessWidget {
  const LessonDemoScreenRoute({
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
    final ArmRangeHint? arm = ArmRangeHints.byDiscipline[discipline.id];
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
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: OstinatoSpace.smPlus,
                  vertical: OstinatoSpace.xsNudge,
                ),
                decoration: BoxDecoration(
                  color: hue.chip,
                  borderRadius: BorderRadius.circular(OstinatoRadius.sm),
                ),
                child: Text(
                  localized(
                    context,
                    'REFERENCE · NO SCORING',
                    'REFERANS · PUAN YOK',
                  ),
                  key: const Key('state-lesson-demo'),
                  style: monoText(color: hue.ink),
                ),
              ),
              const SizedBox(height: OstinatoSpace.mdNudge),
              Text(
                catalogName(context, lesson.id, lesson.displayName),
                style: hankenText(
                  size: OstinatoType.headingPlus,
                  weight: FontWeight.w600,
                  height: 1.15,
                ),
              ),
              const SizedBox(height: OstinatoSpace.mdMinus),
              Text(
                localized(
                  context,
                  '{v0} MIN · {v1}',
                  '{v0} DK · {v1}',
                  values: {
                    'v0': appInteger(context, lesson.minutes),
                    'v1': catalogUpperName(
                      context,
                      discipline.id,
                      discipline.displayName,
                    ),
                  },
                ),
                style: monoText(),
              ),
              const SizedBox(height: OstinatoSpace.xlMinus),
              Container(
                padding: const EdgeInsets.all(OstinatoSpace.xlMinus),
                decoration: BoxDecoration(
                  gradient: hue.gradient,
                  borderRadius: BorderRadius.circular(OstinatoRadius.xl),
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
                        'Recorded teacher reference range',
                        'Kaydedilmiş eğitmen referansı aralığı',
                      ),
                      color: hue.ink,
                    ),
                    const SizedBox(height: OstinatoSpace.mdPlus),
                    if (arm != null)
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          SizedBox(
                            height: OstinatoSize.bandTrack,
                            child: HorizontalBandTrack(
                              lowDeg: arm.lowDeg,
                              highDeg: arm.highDeg,
                              maxDeg: 120,
                              color: hue.ink,
                            ),
                          ),
                          const SizedBox(height: OstinatoSpace.xsPlus),
                          // Endpoints retain their scale positions. The
                          // reference range has its own readable line so a
                          // narrow card never squeezes three scaled labels.
                          // The plotted scale uses left=x(degrees) in every
                          // locale; keep its numeric endpoints in that order.
                          Directionality(
                            textDirection: TextDirection.ltr,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        '${appInteger(context, 0)}°',
                                        key: const Key('demo-scale-min'),
                                        style: monoText(
                                          size: OstinatoType.caption,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: OstinatoSpace.md),
                                    Expanded(
                                      child: Text(
                                        '${appInteger(context, 120)}°',
                                        key: const Key('demo-scale-max'),
                                        textAlign: TextAlign.end,
                                        style: monoText(
                                          size: OstinatoType.caption,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: OstinatoSpace.xsPlus),
                                Text(
                                  '${appDecimal(context, arm.lowDeg, 0)}–'
                                  '${appDecimal(context, arm.highDeg, 0)}°',
                                  key: const Key('demo-range-value'),
                                  textAlign: TextAlign.center,
                                  style: monoText(size: OstinatoType.caption),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    const SizedBox(height: OstinatoSpace.mdPlus),
                    Text(
                      catalogCopy(
                        context,
                        '${lesson.id}.demoOnlyReason',
                        lesson.demoOnlyReason ?? '',
                      ),
                      key: const Key('demo-reason'),
                      style: hankenText(
                        size: OstinatoType.bodyPlus,
                        height: 1.6,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: OstinatoSpace.lg),
              GlassCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    kicker(
                      localized(
                        context,
                        'Why this is not a target',
                        'Bu aralık neden hedef değil',
                      ),
                    ),
                    const SizedBox(height: OstinatoSpace.sm),
                    Text(
                      catalogCopy(
                        context,
                        '${lesson.id}.blockedBy',
                        lesson.blockedBy ?? '',
                      ),
                      style: hankenText(
                        size: OstinatoType.smallPlus,
                        height: 1.55,
                      ),
                    ),
                    const SizedBox(height: OstinatoSpace.md),
                    const Divider(height: OstinatoSize.line),
                    const SizedBox(height: OstinatoSpace.md),
                    kicker(
                      localized(
                        context,
                        'What research would be needed',
                        'Hangi araştırma gerekir',
                      ),
                    ),
                    const SizedBox(height: OstinatoSpace.sm),
                    Text(
                      catalogCopy(
                        context,
                        '${lesson.id}.unblockedBy',
                        lesson.unblockedBy ?? '',
                      ),
                      style: hankenText(
                        size: OstinatoType.smallPlus,
                        height: 1.55,
                      ),
                    ),
                    const SizedBox(height: OstinatoSpace.md),
                    const Divider(height: OstinatoSize.line),
                    const SizedBox(height: OstinatoSpace.md),
                    kicker(
                      localized(
                        context,
                        'What this page offers',
                        'Bu sayfa ne sunuyor',
                      ),
                    ),
                    const SizedBox(height: OstinatoSpace.sm),
                    Text(
                      catalogCopy(
                        context,
                        '${lesson.id}.ifItStaysBlocked',
                        lesson.ifBlockedStaysBlocked ?? '',
                      ),
                      style: hankenText(
                        size: OstinatoType.smallPlus,
                        height: 1.55,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: OstinatoSpace.lgPlus),
              Container(
                padding: const EdgeInsets.all(OstinatoSpace.lg),
                decoration: BoxDecoration(
                  color: OstinatoPalette.of(context).controlSurface,
                  borderRadius: BorderRadius.circular(OstinatoRadius.lg),
                ),
                // PLACEHOLDER(data): yalnız statik kayıtlı referans aralığı.
                // Kamera kapalıdır; kullanıcıya ait ölçüm veya imleyici yoktur.
                // unblocked by: motion_core'daki StandardJoints.leftElbow/
                // rightElbow CameraPostureAdapter'a bağlanıp gerçek zamanlı
                // bir açı üretilince (canlı kamera pratiği
                // `ostinatoCameraPracticeAvailable` şimdilik kapalı).
                // closedPaths: none-known
                // user-surface: demo-live-gap-note
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Icon(
                      Icons.info_outline,
                      size: 18,
                      color: OstinatoPalette.of(context).textMuted,
                    ),
                    const SizedBox(width: OstinatoSpace.smPlus),
                    Expanded(
                      child: Text(
                        localized(
                          context,
                          'Camera assessment is disabled in this release. No live trunk or elbow angle is measured or displayed here. The range above comes from recorded references.',
                          'Bu sürümde kamera değerlendirmesi kapalıdır. Burada canlı gövde veya dirsek açısı ölçülmez ve gösterilmez. Yukarıdaki aralık kayıtlı referanslardan gelir.',
                        ),
                        key: const Key('demo-live-gap-note'),
                        style: hankenText(
                          size: OstinatoType.captionPlus,
                          color: OstinatoPalette.of(context).textMuted,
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
