import '../app_theme.dart';

import 'package:flutter/material.dart';

import '../content.dart';
import '../app_locale.dart';
import '../catalog_copy_tr.dart';
import '../design/large_text.dart';
import '../design/ostinato_theme.dart';
import '../design/ostinato_tokens.dart';
import '../design/widgets.dart';

/// Kilitli ders — sebep EKSİK ÖLÇÜMÜN ADIYLA, eşik değeriyle DEĞİL (§4/⑦).
/// `lockedReason` AYNEN gösterilir — yumuşatılmaz, kısaltılmaz.
class LessonLockedScreenRoute extends StatelessWidget {
  const LessonLockedScreenRoute({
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
                padding: textRoom(
                  context,
                  const EdgeInsets.symmetric(
                    horizontal: OstinatoSpace.smPlus,
                    vertical: OstinatoSpace.xsNudge,
                  ),
                ),
                decoration: BoxDecoration(
                  color: OstinatoPalette.of(context).controlSurface,
                  borderRadius: BorderRadius.circular(OstinatoRadius.sm),
                ),
                child: Text(
                  localized(context, 'LOCKED', 'KİLİTLİ'),
                  key: const Key('state-lesson-locked'),
                  style: monoText(color: OstinatoPalette.of(context).textMuted),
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
                '${lessonMetadata(context, lesson.minutes, lesson.focus)} '
                '· ${catalogUpperName(context, discipline.id, discipline.displayName)}',
                style: monoText(),
              ),
              const SizedBox(height: OstinatoSpace.xlMinus),
              GlassCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    kicker(
                      localized(context, 'Why it is locked', 'Neden kilitli'),
                    ),
                    const SizedBox(height: OstinatoSpace.md),
                    Text(
                      catalogCopy(
                        context,
                        '${lesson.id}.lockedReason',
                        lesson.lockedReason ?? '',
                      ),
                      key: const Key('locked-reason'),
                      style: hankenText(size: OstinatoType.lead, height: 1.62),
                    ),
                  ],
                ),
              ),
              // BOŞ ETİKETLİ KART ÇİZİLMEZ (O-046, ekran kanıtı).
              // Ölçüldü: 10 kilitli dersin 10'unda da `promotionPath` YOKTU,
              // yani bu kart "WHAT WOULD OPEN IT" başlığıyla BOŞ bir gövde
              // çiziyordu — canlı bir boş kabuk, üstelik ürünün en içerikli
              // ekran sınıfında. Hiçbir test göremezdi: taşma yok, istisna
              // yok, metin "var" (boş string de bir string). Yalnız BAKINCA
              // görüldü. İçerik on derse de yazıldı; bu koruma ise
              // gerekçesiz bir kartın bir daha ÇİZİLEMEYECEĞİNİ garanti
              // ediyor — düzeltmek değil, imkânsız kılmak (aile dersi #7).
              if ((lesson.unblockedBy ?? '').trim().isNotEmpty) ...<Widget>[
                const SizedBox(height: OstinatoSpace.lg),
                Container(
                  padding: textRoom(
                    context,
                    const EdgeInsets.all(OstinatoSpace.lgPlus),
                  ),
                  decoration: BoxDecoration(
                    gradient: hue.softGradient,
                    borderRadius: BorderRadius.circular(OstinatoRadius.xlMinus),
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
                          'What would open it',
                          'Açılması için gereken',
                        ),
                        color: hue.ink,
                      ),
                      const SizedBox(height: OstinatoSpace.smNudge),
                      Text(
                        catalogCopy(
                          context,
                          '${lesson.id}.unblockedBy',
                          lesson.unblockedBy!,
                        ),
                        key: const Key('locked-what-would-open-it'),
                        style: hankenText(
                          size: OstinatoType.bodyNudge,
                          height: 1.55,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: OstinatoSpace.lg),
              Text(
                localized(
                  context,
                  'Not available in this version.',
                  'Bu sürümde yok.',
                ),
                style: hankenText(
                  size: OstinatoType.captionPlus,
                  color: OstinatoPalette.of(context).textFaint,
                ),
              ),
              const SizedBox(height: OstinatoSpace.lgPlus),
              OutlinedButton(
                onPressed: () => Navigator.of(context).pop(),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                  side: BorderSide(
                    color: OstinatoPalette.of(context).controlBorder,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(OstinatoRadius.lgNudge),
                  ),
                ),
                child: Text(
                  '${localized(context, 'Back to', 'Geri dön:')} ${catalogName(context, discipline.courses.first.id, discipline.courses.first.displayName)}',
                  style: hankenText(
                    size: OstinatoType.bodyPlus,
                    weight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
