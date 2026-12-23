import 'package:flutter/material.dart';

import '../app_locale.dart';
import '../app_theme.dart';
import '../catalog_copy_tr.dart';

import '../content.dart';
import '../design/ostinato_theme.dart';
import '../design/ostinato_tokens.dart';
import '../design/widgets.dart';
import '../practice/camera/camera_lesson_copy.dart';
import '../session_store.dart';
import '../ui_copy.dart';
import 'review_copy_tr.dart';

/// Bir oturumun ÖLÇÜLMÜŞ özeti — Live ekranından taşınır, İCAT EDİLMEZ.
/// `verdict`in "steady/improving/needs_focus" üçlüsü g4-prep ruleset'in
/// `scoreDisplay.bandsUntilCalibration` ile AYNI sözcükler (K8/M-F-04).
final class SessionSummary {
  const SessionSummary({
    required this.elapsedSeconds,
    required this.sampleCount,
    required this.outCount,
    required this.history,
    this.ownReference = false,
  });

  final int elapsedSeconds;
  final int sampleCount;
  final int outCount;
  final List<double> history;

  /// O2-077: the hold compared the learner with their OWN first position, so
  /// the review says nothing about the teachers' band.
  final bool ownReference;

  /// HİÇ okunabilir kare yoksa oran YOK — `null`.
  ///
  /// ⚠️ Önceki hâli `sampleCount == 0 ? 1 : …` idi (O-070). Bir BÖLME-SIFIR
  /// savunmasıydı ve sessizce **%100 bant-içi** anlamına geliyordu; oradan da
  /// `verdict` **"Steady."** üretiyordu. Yani kamera hiç okunamadığında
  /// (izin ortada reddedildi · sürekli karanlık · kadraj dışı) kullanıcı
  /// SIFIR ölçümle OLUMLU bir hüküm görüyordu.
  ///
  /// Bu, ürünün en sert kuralının ihlaliydi: *düşük güvende hüküm yok.*
  /// Live ekranı bunu zaten doğru yapıyor ("şu an göremiyorum"); Review
  /// yapmıyordu. Savunmacı bir varsayılan, ölçülmemiş bir iddiaya dönüştü.
  double? get insideShare =>
      sampleCount == 0 ? null : 1 - outCount / sampleCount;

  /// Okunabilir tek kare bile yok mu?
  bool get nothingReadable => sampleCount == 0;

  /// Sunum-katmanı özeti — ÖLÇÜM eşiği değil, ekranda üç betimleyici
  /// arasında seçim yapan bir kural. Değerler (0.66 / 0.6°) tasarım
  /// panelinin kendi seçimiyle AYNI.
  ///
  /// KARAR (koordinatör, 2026-08-06, HÜKÜM 2b): üçüncü kelime önce
  /// "Needs focus." idi — TÜRETİLMEMİŞ bir kesme noktasının kullanıcıya
  /// HÜKÜM CÜMLESİ üretmesiydi ve ailenin ton kuralını ("öğretmen gibi,
  /// hakem gibi değil") ihlal ediyordu: "Steady." ÖLÇÜLEN OLGUYU betimler
  /// (kabul edildi), "Needs focus." KİŞİYİ yargılar (hakem dili). Eşik
  /// KALDI (üç betimleyici arasında seçim yapan sunum kuralı olarak), yalnız
  /// kelime OLGUYA döndü: bandın DIŞINDA geçirilen süre, kullanıcının neye
  /// "ihtiyacı" olduğuna dair bir hüküm DEĞİL.
  String get verdict {
    // DÖRDÜNCÜ HÂL (O-070): hüküm YOK. Üç betimleyici de bir ÖLÇÜME dayanır;
    // ölçüm yoksa dördüncüsü de bir betimleyici değil, bir YOKLUK beyanıdır.
    if (nothingReadable) return 'Nothing we could read.';
    if (insideShare! > 0.66) return 'Steady.';
    if (_improving()) return 'Improving.';
    return 'Mostly outside the band.';
  }

  bool _improving() {
    // ⚠️ Bu da bir savunma ve bir HÜKME besleniyor (O-071 taraması):
    // 8 kareden az geçmişte "iyileşiyor mu" sorusu cevaplanamaz, `false`
    // dönülür ve verdict "Mostly outside the band."a düşer. Yani AZ veriyle
    // olumsuz bir hükme varılabiliyor. O-070'in tersi yönü ve daha hafifi:
    // orada sıfır veri OLUMLU hüküm üretiyordu, burada az veri OLUMSUZ
    // hükmü elemiyor. Sıfır hâli artık `nothingReadable` ile kesiliyor;
    // 1-8 kare arası hâlâ hüküm alıyor — İSİMLİ SINIR, koordinatöre
    // taşındı (eşik kararı: kaç kare bir hükmü hak eder?).
    if (history.length <= 8) return false;
    final int half = history.length ~/ 2;
    double avg(List<double> a) => a.isEmpty
        ? 0
        : a.map((double v) => v.abs()).reduce((double x, double y) => x + y) /
              a.length;
    return avg(history.sublist(half)) < avg(history.sublist(0, half)) - 0.6;
  }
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
String _lastSessionLine(
  BuildContext context,
  PersistedSession s, {
  required bool ownReference,
}) {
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
  if (ownReference) return when;
  final int share = ((1 - s.outCount / s.sampleCount) * 100).round();
  return ReviewCopyTr.template(
    context,
    'last.readable',
    '{when} — inside the band in {share}% of readable samples; '
        '{secs}s elapsed.',
    <String, Object?>{'when': when, 'share': share, 'secs': s.elapsedSeconds},
  );
}

/// Özet — "neyi ölçemedik" ZORUNLU ve EŞİT AĞIRLIKLI (§6/⑫).
class ReviewScreenRoute extends StatelessWidget {
  const ReviewScreenRoute({
    super.key,
    required Discipline discipline,
    required Lesson lesson,
    required this.hue,
    required this.summary,
    this.previousSession,
  }) : disciplineId = null,
       disciplineName = null,
       lessonId = null,
       lessonName = null,
       _discipline = discipline,
       _lesson = lesson,
       instrumentGap = null,
       onDone = null;

  /// A v1 course lesson (not in `library.json`): the ids and display names it
  /// actually uses. [onDone] replaces the default pop-to-root.
  const ReviewScreenRoute.v1({
    super.key,
    required String this.disciplineId,
    required String this.disciplineName,
    required String this.lessonId,
    required String this.lessonName,
    required String this.instrumentGap,
    required this.hue,
    required this.summary,
    required VoidCallback this.onDone,
    this.previousSession,
  }) : _discipline = null,
       _lesson = null;

  final Discipline? _discipline;
  final Lesson? _lesson;
  final String? disciplineId;
  final String? disciplineName;
  final String? lessonId;
  final String? lessonName;
  final String? instrumentGap;
  final VoidCallback? onDone;
  final InstrumentHue hue;
  final SessionSummary summary;

  /// D14 (2026-08-16, O-153): İLK oturumda `null` çözülür — bir öncekinin
  /// YOKLUĞU, bilinmeyen bir değer DEĞİL, gerçek bir hâl (H-20 dersi:
  /// bu iki durum ekranda AYRI çizilmeli, "0" ile "hiç yok" aynı kutuya
  /// düşmemeli). H-45 (O-154): `Future` — bu ekran artık kendi depo
  /// okumasını BEKLEMEDEN doğar (`live_screen.dart`), okuma bittiğinde
  /// `FutureBuilder` kartı SONRADAN çizer; hata ile biterse kart hiç
  /// çizilmez (çökme yok, yalnız sessiz eksiklik — kabul edilen sınır
  /// aynı: geçmiş kartı SONUÇ yüzeyinin bir eklentisi, önkoşulu değil).
  final Future<PersistedSession?>? previousSession;

  @override
  Widget build(BuildContext context) {
    final p = OstinatoPalette.of(context);
    final String discId = _discipline?.id ?? disciplineId!;
    final String discName = _discipline?.displayName ?? disciplineName!;
    final String lessId = _lesson?.id ?? lessonId!;
    final String lessName = _lesson?.displayName ?? lessonName!;
    final String gap = _discipline?.instrumentSpecificGap ?? instrumentGap!;
    final hue = p.instrument(discId);
    void done() => onDone != null
        ? onDone!()
        : Navigator.of(context).popUntil((Route<void> r) => r.isFirst);
    final ownReadable = summary.ownReference && !summary.nothingReadable;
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
        'Anything outside what this lesson measures — trunk alignment only; '
            'no other joint carries a verdict here.',
      ),
      ReviewCopyTr.text(
        context,
        'gap.arms',
        'Your arms. If shown live elsewhere, they are measured and never '
            'marked — the teachers we recorded disagree by too much to call '
            'a difference an error.',
      ),
      // 4. kalem ÇALGIYA ÖZEL ve VERİDEN gelir (DESIGN-AHEAD-OF-CODE §2.1'in
      // eksik maddesi). Burada elle yazılsaydı üç çalgı için üç `if` olurdu
      // ve dördüncü çalgı eklendiğinde sessizce eksik kalırdı.
      if (gap.isNotEmpty)
        catalogCopy(context, '$discId.instrumentSpecificGap', gap),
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
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[
                  GlassIconButton(
                    icon: '✕',
                    semanticLabel: localized(context, 'Done', 'Bitti'),
                    onTap: done,
                  ),
                  // Flexible: 3,0x ölçekte uzun dil başlığı (de) komşu 48 px'lik
                  // iki kutu arasına sığmayınca satıra bölünür, taşmaz.
                  Flexible(
                    child: kicker(localized(context, 'Summary', 'ÖZET')),
                  ),
                  const SizedBox(width: OstinatoSize.touch),
                ],
              ),
              const SizedBox(height: OstinatoSpace.lgPlus),
              Text(
                catalogName(context, lessId, lessName),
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
                '${summary.nothingReadable ? localized(context, "{v0} S ELAPSED · NOTHING READ", "{v0} SN GEÇTİ · ÖLÇÜM YOK", values: {"v0": secs}) : localized(context, "{v0} S ELAPSED · {v1} READABLE SAMPLES", "{v0} SN GEÇTİ · {v1} OKUNABİLİR ÖRNEK", values: {"v0": secs, "v1": summary.sampleCount})} · ${catalogUpperName(context, discId, discName)} · '
                '${localized(context, 'NO SCORE', 'PUAN YOK')}',
                style: monoText(),
              ),
              const SizedBox(height: OstinatoSpace.lgPlus),
              Container(
                padding: const EdgeInsets.all(OstinatoSpace.xlMinus),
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
                    if (!ownReadable) ...[
                      Text(
                        ReviewCopyTr.verdict(context, summary.verdict),
                        key: const Key('review-verdict'),
                        style: hankenText(
                          size: OstinatoType.headingPlus,
                          weight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: OstinatoSpace.md),
                      SizedBox(
                        height: OstinatoSize.graph,
                        child: CustomPaint(
                          painter: _CurvePainter(
                            history: summary.history,
                            color: p.ink,
                          ),
                        ),
                      ),
                      const SizedBox(height: OstinatoSpace.md),
                    ],
                    // O-070: sıfır ölçümde bu cümle "%100 … 0 saniye" derdi.
                    // Yokluk kendi cümlesini taşır; ölçüm cümlesinin içine
                    // sıfır koymak, ölçülmemiş olanı ölçülmüş gibi biçimler.
                    Text(
                      ownReadable
                          ? uiText(context, CameraLessonCopy.reviewOwn)
                          : summary.nothingReadable
                          ? ReviewCopyTr.text(
                              context,
                              'body.none',
                              'We could not read a single frame this session, '
                                  'so there is nothing to summarise — not a zero, '
                                  'and not a verdict. The camera never gave us a '
                                  'trunk line we trusted enough to measure.',
                            )
                          : ReviewCopyTr.template(
                              context,
                              'body.readable',
                              'Your trunk stayed inside the teachers’ band in '
                                  '{share}% of readable samples. That is the whole '
                                  'of it: the share of readable samples inside '
                                  'the band and the shape of the line above. No '
                                  'weighting, no composite, nothing hidden behind '
                                  'a single figure.',
                              <String, Object?>{
                                'share': (summary.insideShare! * 100).round(),
                              },
                            ),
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
                                  padding: const EdgeInsets.all(
                                    OstinatoSpace.lg,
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
                              padding: const EdgeInsets.all(OstinatoSpace.lg),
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
                                    _lastSessionLine(
                                      context,
                                      prev,
                                      ownReference: summary.ownReference,
                                    ),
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
                padding: const EdgeInsets.all(OstinatoSpace.lgPlus),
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
              const SizedBox(height: OstinatoSpace.lg),
              Container(
                padding: const EdgeInsets.all(OstinatoSpace.lg),
                decoration: BoxDecoration(
                  color: p.controlSurface,
                  borderRadius: BorderRadius.circular(OstinatoRadius.lg),
                ),
                // DÜZELTME (koordinatör, 2026-08-06, M-F-186): "yet"
                // çıkarıldı — bir zaman taahhüdüydü. Kalan cümle bugünün
                // OLGUSUNU söylüyor, gelecek vaat etmiyor.
                child: Text(
                  ReviewCopyTr.text(
                    context,
                    'sharing',
                    'Sharing a skeleton-render report is not wired in this '
                        'build. Raw video never leaves this device either way — '
                        'there is simply no report to send.',
                  ),
                  // H-44 (2026-08-16): İNECEK KALEM — bir paylaşım/dışa
                  // aktarma yolu (skeleton-render'ı PNG/PDF olarak
                  // biriktirip göndermek) inşa edilirse bu cümle YALAN olur.
                  // O gün bu metin ADIYLA güncellenmeli, sessizce bırakılmaz.
                  key: const Key('review-sharing-gap-note'),
                  style: hankenText(
                    size: OstinatoType.captionPlus,
                    color: OstinatoPalette.of(context).textMuted,
                  ),
                ),
              ),
              const SizedBox(height: OstinatoSpace.xlMinus),
              PrimaryButton(
                label: localized(context, 'Done', 'Bitti'),
                onPressed: done,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CurvePainter extends CustomPainter {
  const _CurvePainter({required this.history, required this.color});
  final Color color;
  final List<double> history;

  @override
  void paint(Canvas canvas, Size size) {
    // 🔴 O-071: burada `history.isEmpty ? const <double>[3, 3.4, 3.1] : history`
    // vardı — geçmiş BOŞKEN UYDURMA üç değer çizdiriyordu ve makul görünen
    // bir eğri üretiyordu. O-070'te "tek kare okuyamadık" cümlesini yazdım,
    // ve tam üstünde bu eğri çizilmeye devam ediyordu.
    //
    // Ailenin EN SERT kuralı: sahte veri YOK. Ve bu, O-070'in verdict
    // kusuruyla AYNI `? :` savunma deseninden doğdu — *aynı eksik yapı, iki
    // farklı kusur sınıfı* (koordinatör, J-156 sınıfı): biri ölçülmemişi
    // HÜKME çevirdi, öteki ölçülmemişi ÇİZGİYE çevirdi.
    //
    // Boş geçmiş artık HİÇBİR ŞEY çizmez. Yokluğun görseli boşluktur.
    if (history.isEmpty) return;
    final List<double> h = history;
    final double maxAbs = h
        .map((double v) => v.abs())
        .fold(1.0, (double a, double b) => a > b ? a : b);
    final Path path = Path();
    for (int i = 0; i < h.length; i++) {
      final double x = h.length <= 1 ? 0 : (i / (h.length - 1)) * size.width;
      final double y =
          size.height -
          (h[i].abs() / (maxAbs < 1 ? 1 : maxAbs)).clamp(0, 1) * size.height;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(covariant _CurvePainter old) =>
      old.history != history || old.color != color;
}
