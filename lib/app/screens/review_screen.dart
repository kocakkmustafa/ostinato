import 'package:flutter/material.dart';

import '../app_locale.dart';
import '../app_theme.dart';
import '../catalog_copy_tr.dart';

import '../design/large_text.dart';
import '../design/ostinato_theme.dart';
import '../design/ostinato_tokens.dart';
import '../design/text_row.dart';
import '../design/widgets.dart';
import '../practice/camera/camera_lesson_copy.dart';
import '../session_store.dart';
import '../ui_copy.dart';
import 'review_copy_tr.dart';

/// What the camera counted while a position was held (O2-077): the learner is
/// compared with their OWN first position, so there is no share, no verdict and
/// nothing about the teachers' band here.
final class SessionSummary {
  const SessionSummary({
    required this.elapsedSeconds,
    required this.sampleCount,
    required this.outCount,
  });

  final int elapsedSeconds;
  final int sampleCount;

  /// Kept only so the stored record's fields stay the same; never shown.
  final int outCount;

  /// O-070: not one readable frame. The review then says so, never a zero.
  bool get nothingReadable => sampleCount == 0;
}

/// OST-132: how long ago a session was, in the learner's CALENDAR days (the
/// date on the phone), not 24-hour spans: a session at 23:50 is "yesterday" at
/// 00:10, and 47 hours can be two days. `hours` is the elapsed hours (used
/// only inside the same day). A session dated after [now] (the clock was set
/// back) is "today": no negative age. Both times are read as local times.
@visibleForTesting
({int days, int hours}) reviewAge(DateTime completedAt, DateTime now) {
  final done = completedAt.toLocal(), current = now.toLocal();
  // UTC midnights of the two local dates: whole days, never off by a DST hour.
  final days = DateTime.utc(
    current.year,
    current.month,
    current.day,
  ).difference(DateTime.utc(done.year, done.month, done.day)).inDays;
  final hours = current.difference(done).inHours;
  return (days: days < 0 ? 0 : days, hours: hours < 0 ? 0 : hours);
}

/// D14 (2026-08-16, O-153): "basit geçmiş listesi yeter" — tek satır,
/// tek kayıt. Hangi DERS olduğunu adlandırmaz (ContentRepository lookup
/// gerektirirdi, bu ekran onu almıyor); yalnız NE ZAMAN + NE OLDUĞU.
String _lastSessionLine(BuildContext context, PersistedSession s) {
  final age = reviewAge(s.completedAt, DateTime.now());
  final String when = age.days >= 2
      ? localized(
          context,
          "{v0} days ago",
          "{v0} gün önce",
          values: {"v0": age.days},
          pluralCount: age.days,
        )
      : age.days == 1
      ? localized(context, 'Yesterday', 'Dün')
      : age.hours >= 1
      ? localized(
          context,
          "{v0}h ago",
          "{v0} saat önce",
          values: {"v0": age.hours},
          pluralCount: age.hours,
        )
      : localized(context, 'Earlier today', 'Bugün daha önce');
  if (s.sampleCount == 0) {
    return ReviewCopyTr.template(
      context,
      'last.none',
      '{when} — nothing readable that time either.',
      <String, Object?>{'when': when},
    );
  }
  return when;
}

/// Özet — "neyi ölçemedik" ZORUNLU ve EŞİT AĞIRLIKLI (§6/⑫).
class ReviewScreenRoute extends StatelessWidget {
  const ReviewScreenRoute({
    super.key,
    required this.disciplineId,
    required this.disciplineName,
    required this.lessonId,
    required this.lessonName,
    required this.instrumentGap,
    required this.summary,
    required this.onDone,
    this.previousSession,
  });

  final String disciplineId;
  final String disciplineName;
  final String lessonId;
  final String lessonName;
  final String instrumentGap;
  final SessionSummary summary;
  final VoidCallback onDone;

  /// D14 (2026-08-16, O-153): İLK oturumda `null` çözülür — bir öncekinin
  /// YOKLUĞU, bilinmeyen bir değer DEĞİL, gerçek bir hâl (H-20 dersi:
  /// bu iki durum ekranda AYRI çizilmeli, "0" ile "hiç yok" aynı kutuya
  /// düşmemeli). H-45 (O-154): `Future` — bu ekran artık kendi depo
  /// okumasını BEKLEMEDEN doğar, okuma bittiğinde
  /// `FutureBuilder` kartı SONRADAN çizer; hata ile biterse kart hiç
  /// çizilmez (çökme yok, yalnız sessiz eksiklik — kabul edilen sınır
  /// aynı: geçmiş kartı SONUÇ yüzeyinin bir eklentisi, önkoşulu değil).
  final Future<PersistedSession?>? previousSession;

  @override
  Widget build(BuildContext context) {
    final p = OstinatoPalette.of(context);
    final hue = p.instrument(disciplineId);
    final int secs = summary.elapsedSeconds < 1 ? 1 : summary.elapsedSeconds;
    final List<String> gaps = <String>[
      ReviewCopyTr.text(
        context,
        'gap.confidence',
        'Landmark confidence below the bar. Any window like that is not '
            'counted, not scored as zero.',
      ),
      ReviewCopyTr.text(
        context,
        'gap.scope',
        'Anything outside what this lesson watches. The camera only looks '
            'for a lean from your first position and judges nothing else.',
      ),
      // Son kalem ÇALGIYA ÖZEL ve VERİDEN gelir (DESIGN-AHEAD-OF-CODE §2.1'in
      // eksik maddesi). Burada elle yazılsaydı üç çalgı için üç `if` olurdu
      // ve dördüncü çalgı eklendiğinde sessizce eksik kalırdı.
      if (instrumentGap.isNotEmpty)
        catalogCopy(
          context,
          '$disciplineId.instrumentSpecificGap',
          instrumentGap,
        ),
    ];

    return Scaffold(
      backgroundColor: OstinatoPalette.of(context).surface,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            OstinatoSpace.xlMinus,
            OstinatoSpace.smPlus,
            OstinatoSpace.xlMinus,
            OstinatoSpace.xxl,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              TextRow(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[
                  GlassIconButton(
                    icon: '✕',
                    semanticLabel: localized(context, 'Done', 'Bitti'),
                    onTap: onDone,
                  ),
                  // Flexible: 3,0x ölçekte uzun dil başlığı (de) komşu 48 px'lik
                  // iki kutu arasına sığmayınca satıra bölünür, taşmaz.
                  Flexible(
                    child: kicker(localized(context, 'Summary', 'ÖZET')),
                  ),
                  if (!hugeText(context))
                    const SizedBox(width: OstinatoSize.touch),
                ],
              ),
              const SizedBox(height: OstinatoSpace.lgPlus),
              Text(
                catalogName(context, lessonId, lessonName),
                style: hankenText(
                  size: OstinatoType.headingPlus,
                  weight: FontWeight.w600,
                  height: 1.15,
                ),
              ),
              const SizedBox(height: OstinatoSpace.smPlus),
              Text(
                // O-070 (ikinci tur, KANITA BAKINCA): sıfır-ölçüm hâlinde
                // bu satır "42 S MEASURED" diyordu ve gövde "tek kare
                // okuyamadık" diyordu — AYNI EKRANDA çelişki. Geçen SÜRE
                // ile ÖLÇÜLEN süre farklı şeyler; ikisini tek kelimeyle
                // ("measured") anlatmak, ölçülmemiş süreyi ölçülmüş
                // gösteriyordu.
                '${summary.nothingReadable ? localized(context, "{v0} S ELAPSED · NOTHING READ", "{v0} SN GEÇTİ · ÖLÇÜM YOK", values: {"v0": secs}) : localized(context, "{v0} S ELAPSED · {v1} READABLE SAMPLES", "{v0} SN GEÇTİ · {v1} OKUNABİLİR ÖRNEK", values: {"v0": secs, "v1": summary.sampleCount})} · ${catalogUpperName(context, disciplineId, disciplineName)} · '
                '${localized(context, 'NO SCORE', 'PUAN YOK')}',
                style: monoText(),
              ),
              const SizedBox(height: OstinatoSpace.lgPlus),
              Container(
                padding: textRoom(
                  context,
                  const EdgeInsets.all(OstinatoSpace.xlMinus),
                ),
                decoration: BoxDecoration(
                  gradient: hue.gradient,
                  borderRadius: BorderRadius.circular(OstinatoRadius.xl),
                  border: Border.all(color: p.glassBorder),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    kicker(
                      localized(context, 'What we measured', 'ÖLÇTÜKLERİMİZ'),
                      color: hue.ink,
                    ),
                    const SizedBox(height: OstinatoSpace.xsPlus),
                    if (summary.nothingReadable) ...[
                      Text(
                        ReviewCopyTr.text(
                          context,
                          'verdict.none',
                          'Nothing we could read.',
                        ),
                        key: const Key('review-verdict'),
                        style: hankenText(
                          size: OstinatoType.headingPlus,
                          weight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: OstinatoSpace.md),
                    ],
                    // O-070: sıfır ölçümde bu cümle "%100 … 0 saniye" derdi.
                    // Yokluk kendi cümlesini taşır; ölçüm cümlesinin içine
                    // sıfır koymak, ölçülmemiş olanı ölçülmüş gibi biçimler.
                    Text(
                      summary.nothingReadable
                          ? ReviewCopyTr.text(
                              context,
                              'body.none',
                              'We could not read a single frame this session, '
                                  'so there is nothing to summarise — not a zero, '
                                  'and not a verdict. The camera never gave us a '
                                  'trunk line we trusted enough to measure.',
                            )
                          : uiText(context, CameraLessonCopy.reviewOwn),
                      key: const Key('review-measured-body'),
                      style: hankenText(
                        size: OstinatoType.smallPlus,
                        height: 1.55,
                      ),
                    ),
                  ],
                ),
              ),
              // D14/H-45 (2026-08-16, O-153/O-154): "son oturum" — İLK
              // oturumda ve okuma henüz çözülmemişken hiç ÇİZİLMEZ; okuma
              // hata ile bitmişse (YENİ-32b) kart yerine görünür bir hata
              // satırı çizilir (bir sayı değil bir kartın YOKLUĞU; H-20
              // dersi: "hiç kayıt yok" ile "kayıt var, sıfır" aynı
              // görünmemeli). `FutureBuilder`: bu kart SONUÇ yüzeyinin
              // doğuşunu BEKLETMEZ, yalnız hazır olunca sonradan belirir.
              if (previousSession != null)
                FutureBuilder<PersistedSession?>(
                  future: previousSession,
                  builder:
                      (
                        BuildContext context,
                        AsyncSnapshot<PersistedSession?> snapshot,
                      ) {
                        if (snapshot.hasError) {
                          // YENİ-32b: okuma hatası sessizce gizlenmez; bu
                          // oturumun sonucu etkilenmediği dürüstçe söylenir.
                          final String message = localized(
                            context,
                            'Couldn’t read your previous session. '
                                'This session’s result is not affected.',
                            'Önceki oturum okunamadı. '
                                'Bu oturumun sonucu etkilenmedi.',
                          );
                          return Padding(
                            padding: const EdgeInsets.only(
                              top: OstinatoSpace.lg,
                            ),
                            child: Semantics(
                              container: true,
                              liveRegion: true,
                              label: message,
                              child: ExcludeSemantics(
                                child: Container(
                                  width: double.infinity,
                                  padding: textRoom(
                                    context,
                                    const EdgeInsets.all(OstinatoSpace.lg),
                                  ),
                                  decoration: BoxDecoration(
                                    color: p.controlSurface,
                                    borderRadius: BorderRadius.circular(
                                      OstinatoRadius.lg,
                                    ),
                                    border: Border.all(color: p.controlBorder),
                                  ),
                                  child: Text(
                                    message,
                                    key: const Key('review-last-session-error'),
                                    style: hankenText(
                                      size: OstinatoType.smallPlus,
                                      height: 1.5,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          );
                        }
                        final PersistedSession? prev = snapshot.data;
                        if (prev == null) return const SizedBox.shrink();
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            const SizedBox(height: OstinatoSpace.lg),
                            Container(
                              padding: textRoom(
                                context,
                                const EdgeInsets.all(OstinatoSpace.lg),
                              ),
                              decoration: BoxDecoration(
                                color: p.controlSurface,
                                borderRadius: BorderRadius.circular(
                                  OstinatoRadius.lg,
                                ),
                                border: Border.all(color: p.controlBorder),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  kicker(
                                    localized(
                                      context,
                                      'Last session',
                                      'SON OTURUM',
                                    ),
                                    color: hue.ink,
                                  ),
                                  const SizedBox(height: OstinatoSpace.xsPlus),
                                  Text(
                                    _lastSessionLine(context, prev),
                                    key: const Key('review-last-session-note'),
                                    style: hankenText(
                                      size: OstinatoType.smallPlus,
                                      height: 1.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        );
                      },
                ),
              const SizedBox(height: OstinatoSpace.lg),
              GlassCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    // O-069 İKİNCİ TUR: bu başlığı ilk turda ATLADIM.
                    // Çalgı sayfasının başlığını düzeltip Review'da yalnız
                    // kapanış cümlesini değiştirmiştim — *bir kusuru bulduğun
                    // yüzeyde düzeltmek, onu ürünün geri kalanında düzeltmek
                    // değildir* (J-151), ve bu gece ÜÇÜNCÜ tekrarı. Kanıt
                    // karesine bakınca görüldü: `05-review.png` hâlâ
                    // "WHAT WE COULD NOT MEASURE" diyordu.
                    kicker(
                      localized(
                        context,
                        'What we did not judge — and why',
                        'NEYİ DEĞERLENDİRMEDİK, NEDEN?',
                      ),
                    ),
                    const SizedBox(height: OstinatoSpace.xsPlus),
                    // Sayı LİSTEDEN türer. Elle yazılıydı ('Three things')
                    // ve tam altındaki liste de elle yazılıydı: dördüncü
                    // kalem eklenince başlık SESSİZCE bayatlardı — O-029'un
                    // ("vitrin korumasızdı") canlı-yüzey hâli, kullanıcıya
                    // görünen bir sayının saydığı şeye bağlı OLMAMASI.
                    Text(
                      localized(
                        context,
                        '{v0} things, by name.',
                        '{v0} alan, tek tek.',
                        values: {'v0': gaps.length},
                        pluralCount: gaps.length,
                      ),
                      key: const Key('review-gap-headline'),
                      // hankenText() — ham `TextStyle` tipografi
                      // yardımcısını ATLIYORDU (O-052).
                      style: hankenText(
                        size: OstinatoType.headingPlus,
                        weight: FontWeight.w600,
                        color: OstinatoPalette.of(context).ink,
                      ),
                    ),
                    const SizedBox(height: OstinatoSpace.mdPlus),
                    for (final String g in gaps)
                      Padding(
                        padding: const EdgeInsets.only(
                          bottom: OstinatoSpace.md,
                        ),
                        child: Text(
                          g,
                          style: hankenText(
                            size: OstinatoType.smallPlus,
                            height: 1.55,
                            color: OstinatoPalette.of(context).inkSoft,
                          ),
                        ),
                      ),
                    Text(
                      // O-069: "aynı ağırlıkta" cümlesi doğruydu ama
                      // eksikti — bu kalemler aynı TÜRDEN de değil.
                      ReviewCopyTr.text(
                        context,
                        'gap.footer',
                        'This half is not a disclaimer. These are not all the '
                            'same kind of gap: some are missing tools, some are '
                            'missing data, and some are judgements we do not '
                            'think are ours to make.',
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
              Container(
                padding: textRoom(
                  context,
                  const EdgeInsets.all(OstinatoSpace.lgPlus),
                ),
                decoration: BoxDecoration(
                  color: p.controlSurface,
                  borderRadius: BorderRadius.circular(OstinatoRadius.xlMinus),
                  border: Border.all(color: p.controlBorder),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    kicker(
                      localized(context, 'One thing next', 'BİR SONRAKİ ADIM'),
                    ),
                    const SizedBox(height: OstinatoSpace.sm),
                    Text(
                      ReviewCopyTr.text(
                        context,
                        'next.space',
                        'Next time, leave enough room between you and the '
                            'phone to keep both hips in frame throughout.',
                      ),
                      style: hankenText(
                        size: OstinatoType.leadPlus,
                        weight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: OstinatoSpace.xsPlus),
                    Text(
                      ReviewCopyTr.text(
                        context,
                        'next.footer',
                        'One suggestion, not a list.',
                      ),
                      style: hankenText(
                        size: OstinatoType.captionPlus,
                        color: OstinatoPalette.of(context).textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: OstinatoSpace.xlMinus),
              PrimaryButton(
                label: localized(context, 'Done', 'Bitti'),
                onPressed: onDone,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
