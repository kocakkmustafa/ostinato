import '../app_theme.dart';
import 'package:flutter/material.dart';

import '../content.dart';
import '../app_locale.dart';
import '../catalog_copy_tr.dart';
import '../design/large_text.dart';
import '../design/ostinato_theme.dart';
import '../design/ostinato_tokens.dart';
import '../design/widgets.dart';
import 'lesson_demo_screen.dart';
import 'lesson_locked_screen.dart';
import 'lesson_scored_screen.dart';

/// Bir dersin AÇILACAĞI ekran — [LessonKind]'ın tek karşılığı.
///
/// Top-level, çünkü iki çağıranı var (kurs listesi ve Kütüphane'nin "START
/// HERE" şeridi) ve switch'in İKİ kopyası olsaydı biri sessizce eskirdi:
/// yeni bir [LessonKind] eklendiğinde derleyici yalnız güncellenen kopyayı
/// bilir. Tek yer = tek gerçek.
Widget lessonScreenFor({
  required Discipline discipline,
  required Lesson lesson,
  required InstrumentHue hue,
}) => switch (lesson.kind) {
  LessonKind.locked => LessonLockedScreenRoute(
    discipline: discipline,
    lesson: lesson,
    hue: hue,
  ),
  LessonKind.demoOnly => LessonDemoScreenRoute(
    discipline: discipline,
    lesson: lesson,
    hue: hue,
  ),
  LessonKind.guide || LessonKind.scored => LessonScoredScreenRoute(
    discipline: discipline,
    lesson: lesson,
    hue: hue,
  ),
};

/// Kurs — ders listesi. Üç görsel sınıf burada AYRI çip taşır; kilitli
/// dersin gerekçesinin İLK CÜMLESİ satır-içi görünür (§4/⑭ — bilgi tonu,
/// merak-tuzağı DEĞİL).
class CourseScreenRoute extends StatelessWidget {
  const CourseScreenRoute({
    super.key,
    required this.discipline,
    required this.course,
  });
  final Discipline discipline;
  final Course course;

  @override
  Widget build(BuildContext context) {
    final InstrumentHue hue = OstinatoPalette.of(
      context,
    ).instrument(discipline.id);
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
                catalogUpperName(
                  context,
                  discipline.id,
                  discipline.displayName,
                ),
                style: monoText(color: hue.ink),
              ),
              const SizedBox(height: OstinatoSpace.smNudge),
              // Store review 2026-11-02 (screen 40): the heading is the
              // course's short title; its long description follows as body.
              Text(
                catalogName(context, course.id, course.displayName),
                key: const Key('course-title'),
                style: hankenText(
                  size: OstinatoType.display,
                  weight: FontWeight.w600,
                  height: 1.1,
                ),
              ),
              const SizedBox(height: OstinatoSpace.smPlus),
              Text(
                catalogGoal(context, course.id, course.goal),
                key: const Key('course-goal'),
                style: hankenText(
                  size: OstinatoType.bodyNudge,
                  height: 1.45,
                  color: OstinatoPalette.of(context).textBody,
                ),
              ),
              const SizedBox(height: OstinatoSpace.md),
              Text(
                courseMetadata(
                  context,
                  course.level,
                  course.estimatedMinutes,
                  course.lessons.length,
                ),
                style: monoText(),
              ),
              const SizedBox(height: OstinatoSpace.xlMid),
              for (final Lesson l in course.lessons)
                Padding(
                  padding: const EdgeInsets.only(bottom: OstinatoSpace.smPlus),
                  child: _LessonRow(
                    discipline: discipline,
                    lesson: l,
                    hue: hue,
                  ),
                ),
              const SizedBox(height: OstinatoSpace.sm),
              Text(
                localized(
                  context,
                  'A locked lesson is visible on purpose. The reason it is locked is the name of the measurement we are missing, not a threshold you failed.',
                  'Kilitli dersler bilerek gösterilir. Kilidin nedeni geçemediğin bir eşik değil, eksik olan ölçümün adıdır.',
                ),
                style: hankenText(
                  size: OstinatoType.caption,
                  color: OstinatoPalette.of(context).textFaint,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LessonRow extends StatelessWidget {
  const _LessonRow({
    required this.discipline,
    required this.lesson,
    required this.hue,
  });
  final Discipline discipline;
  final Lesson lesson;
  final InstrumentHue hue;

  (String, Color, Color, Color) _chip(BuildContext context) {
    final p = OstinatoPalette.of(context);
    final currentHue = p.instrument(discipline.id);
    return switch (lesson.kind) {
      LessonKind.locked => (
        'LOCKED',
        p.controlSurface,
        p.textMuted,
        p.glassStart,
      ),
      LessonKind.demoOnly => (
        'REFERENCE · NO SCORING',
        currentHue.chip,
        currentHue.ink,
        currentHue.soft.first,
      ),
      LessonKind.guide => ('GUIDE', p.controlSurface, p.textMono, p.glassStart),
      LessonKind.scored => (
        'REFERENCE',
        p.controlSurface,
        p.textBody,
        p.glassEnd,
      ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final (_, chipBg, chipFg, bg) = _chip(context);
    final String? sourceReason = lesson.lockedReason ?? lesson.demoOnlyReason;
    final String firstSentence = sourceReason == null
        ? ''
        : catalogFirstSentence(
            context,
            '${lesson.id}.${lesson.lockedReason != null ? 'lockedReason' : 'demoOnlyReason'}',
            sourceReason,
          );
    return Material(
      color: Colors.transparent,
      child: NavCardInkWell(
        key: Key('lesson-${lesson.id}'),
        borderRadius: BorderRadius.circular(OstinatoRadius.lgPlus),
        onTap: () {
          final Widget screen = lessonScreenFor(
            discipline: discipline,
            lesson: lesson,
            hue: hue,
          );
          Navigator.of(
            context,
          ).push(MaterialPageRoute<void>(builder: (_) => screen));
        },
        child: Ink(
          padding: textRoom(
            context,
            const EdgeInsets.symmetric(
              horizontal: OstinatoSpace.lg,
              vertical: OstinatoSpace.lgMinus,
            ),
          ),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(OstinatoRadius.lgPlus),
            color: bg,
            border: Border.all(color: OstinatoPalette.of(context).glassBorder),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              // Give the title and status their own bounded lines. A long
              // status chip must wrap at large text sizes, not squeeze the
              // title or overflow the lesson card.
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    catalogName(context, lesson.id, lesson.displayName),
                    style: hankenText(
                      size: OstinatoType.bodyPlus,
                      weight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: OstinatoSpace.xsPlus),
                  Text(
                    lessonMetadata(context, lesson.minutes, lesson.focus),
                    style: monoText(),
                  ),
                  const SizedBox(height: OstinatoSpace.smPlus),
                  Container(
                    padding: textRoom(
                      context,
                      const EdgeInsets.symmetric(
                        horizontal: OstinatoSpace.smNudge,
                        vertical: OstinatoSpace.xs,
                      ),
                    ),
                    decoration: BoxDecoration(
                      color: chipBg,
                      borderRadius: BorderRadius.circular(
                        OstinatoRadius.smMinus,
                      ),
                    ),
                    child: Text(
                      switch (lesson.kind) {
                        LessonKind.locked => localized(
                          context,
                          'LOCKED',
                          'KİLİTLİ',
                        ),
                        LessonKind.demoOnly => localized(
                          context,
                          'REFERENCE · NO SCORING',
                          'REFERANS · PUAN YOK',
                        ),
                        LessonKind.guide => localized(
                          context,
                          'GUIDE',
                          'REHBER',
                        ),
                        LessonKind.scored => localized(
                          context,
                          'REFERENCE',
                          'REFERANS',
                        ),
                      },
                      style: monoText(
                        size: OstinatoType.caption,
                        color: chipFg,
                        letterSpacing: .07,
                      ),
                    ),
                  ),
                ],
              ),
              if (firstSentence.isNotEmpty) ...<Widget>[
                const SizedBox(height: OstinatoSpace.smMinus),
                Text.rich(
                  TextSpan(
                    children: <InlineSpan>[
                      TextSpan(text: '$firstSentence '),
                      TextSpan(
                        text: localized(
                          context,
                          'Read why ›',
                          'Nedenini oku ›',
                        ),
                        style: hankenText(
                          size: OstinatoType.captionPlus,
                          // A span's own weight wins over the bold that Text
                          // adds for the phone's bold text setting.
                          weight: MediaQuery.boldTextOf(context)
                              ? FontWeight.bold
                              : FontWeight.w400,
                          color: hue.ink,
                        ),
                      ),
                    ],
                  ),
                  style: hankenText(
                    size: OstinatoType.captionPlus,
                    color: OstinatoPalette.of(context).textMuted,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
