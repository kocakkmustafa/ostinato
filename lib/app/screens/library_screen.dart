import '../app_theme.dart';

import 'package:flutter/material.dart';
import 'package:ostinato_posture/ostinato_posture.dart';
import 'package:motion_account/motion_account.dart'
    show motionCameraCoachingAvailable;

import '../app_locale.dart';
import '../design/ostinato_tokens.dart';
import '../ostinato_release_policy.dart';
import '../content.dart';
import '../cue_text.dart';
import '../design/ostinato_theme.dart';
import '../design/widgets.dart';
import '../retention/weekly_goal_card.dart';
import '../retention/weekly_goal_store.dart';
import '../test_flow/test_flow_store.dart';
import '../tuner/tuner_copy.dart';
import '../tuner/tuner_screen.dart';
import '../account_connection.dart';
import '../curriculum/v1_lesson.dart';
import '../practice/loop/practice_progress_store.dart';
import '../practice/loop/v1_course_catalog.dart';
import '../practice/loop/v1_practice_list_screen.dart';
import '../retention/weekly_goal.dart';
import '../recommended_update.dart';
import '../ui_copy.dart';
import 'course_screen.dart';
import 'instrument_screen.dart';
import 'settings_screen.dart';
import 'v1_home_copy.dart';

/// Kütüphane: 2.0'a kadarki kök ekran. O2-072'den beri sahnenin "Başka
/// çalış" katmanından açılır; geri düğmesi sahneye döner. Üç canlı çalgı, her biri kendi gradyan
/// kimliğinde bir kart. Zemin NÖTR kalır (§13); renk yalnız kartlarda.
class LibraryScreen extends StatelessWidget {
  const LibraryScreen({
    super.key,
    required this.repo,
    required this.cueText,
    this.weeklyGoalStoreFactory,
  });

  final ContentRepository repo;
  final CueTextResolver cueText;
  final WeeklyGoalStore Function(String? accountUserId)? weeklyGoalStoreFactory;

  @override
  Widget build(BuildContext context) {
    final List<Discipline> live = repo.disciplines
        .where((Discipline d) => d.status == 'live')
        .toList();
    // 1.0.3: only instruments whose course is open get a card or a starter
    // row. Voice and piano have no entry until their courses ship.
    final List<Discipline> open = live
        .where((Discipline d) => ostinatoOpenInstruments.contains(d.id))
        .toList();
    // Şerit ÜÇ karttan bağımsız türetilir: canlı disiplinin bildirdiği
    // `starterLessonId` çözülebiliyorsa kalem var, çözülemiyorsa YOK.
    final List<(Discipline, Lesson)> starters = <(Discipline, Lesson)>[
      for (final Discipline d in open)
        if (d.starterLesson case final Lesson l) (d, l),
    ];
    return Scaffold(
      backgroundColor: OstinatoPalette.of(context).shell,
      body: DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: AlignmentDirectional(-0.7, -1),
            radius: 1.2,
            colors: <Color>[
              OstinatoPalette.of(context).voice.chip.withValues(alpha: .55),
              Colors.transparent,
            ],
          ),
        ),
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(
              OstinatoSpace.xlMinus,
              OstinatoSpace.md,
              OstinatoSpace.xlMinus,
              OstinatoSpace.xxl,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: <Widget>[
                    if (Navigator.of(context).canPop()) ...<Widget>[
                      GlassIconButton(
                        icon: '‹',
                        semanticLabel: localized(context, 'Back', 'Geri'),
                        onTap: () => Navigator.of(context).maybePop(),
                      ),
                      const SizedBox(width: OstinatoSpace.sm),
                    ],
                    Expanded(
                      child: Row(
                        children: <Widget>[
                          Container(
                            width: 26,
                            height: 26,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(
                                OstinatoRadius.sm,
                              ),
                              gradient: const LinearGradient(
                                begin: AlignmentDirectional.topStart,
                                end: AlignmentDirectional.bottomEnd,
                                colors: OstinatoColors.brandSpectrum,
                              ),
                            ),
                          ),
                          const SizedBox(width: OstinatoSpace.smNudge),
                          Flexible(
                            child: Text(
                              'Ostinato',
                              style: hankenText(
                                size: OstinatoType.titlePlus,
                                weight: FontWeight.w600,
                                color: OstinatoPalette.of(context).ink,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: OstinatoSpace.md),
                    GlassIconButton(
                      icon: '⚙',
                      semanticLabel: localized(context, 'Settings', 'Ayarlar'),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const SettingsScreen(),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: OstinatoSpace.xlMinus),
                const RecommendedUpdateBanner(),
                GlassCard(
                  borderRadius: OstinatoRadius.lgPlus,
                  padding: const EdgeInsets.symmetric(
                    horizontal: OstinatoSpace.lgPlus,
                    vertical: OstinatoSpace.lg,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        uiText(context, V1HomeCopy.homeSubtitle),
                        style: hankenText(
                          size: OstinatoType.lead,
                          weight: FontWeight.w500,
                          height: 1.35,
                        ),
                      ),
                      const SizedBox(height: OstinatoSpace.smMinus),
                      // DÜZELTME (2026-08-07): önceki cümle "the microphone
                      // listens to what you play" diyordu. Bu build'de
                      // mikrofon GİRİŞİ YOK — `Info.plist`te
                      // `NSMicrophoneUsageDescription`, manifest'te
                      // `RECORD_AUDIO` yok, hiçbir kod yolu ses yakalamıyor.
                      // Kurulum Kontrolü bunu zaten doğru söylüyordu
                      // (`setup-room-gap-body`); giriş ekranı onu
                      // yalanlıyordu. Ürünün TEK CÜMLESİ (UI-BRIEF §0)
                      // mikrofonu içeriyor — o ÜRÜNÜN cümlesi; bu ekran
                      // BU BUILD'i anlatır.
                      // DÜZELTME-2 (O-099): "nine upper-body points" ölçüme
                      // uymuyordu — kamera DÖRT landmark okuyor (iki omuz +
                      // iki kalça) ve TEK açı ölçüyor. Dokuz, figürün düğüm
                      // sayısı.
                      Text(
                        motionCameraCoachingAvailable
                            ? localized(
                                context,
                                'Put your phone where it can see you. The camera '
                                    'reads your two shoulders and your two hips while '
                                    'you practise, and measures one thing: how far your '
                                    'trunk leans. These posture lessons do not use the microphone.',
                                'Telefonu sizi görebileceği bir yere koyun. '
                                    'Kamera çalışırken iki omzunuzu ve iki kalçanızı '
                                    'okur; yalnız gövde eğiminizi ölçer. '
                                    'Bu duruş dersleri mikrofon kullanmaz.',
                              )
                            : uiText(context, V1HomeCopy.homeIntro),
                        style: hankenText(
                          size: OstinatoType.small,
                          color: OstinatoPalette.of(context).textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                // "START HERE" şeridi (DESIGN-AHEAD §1.2). Hangi ders olduğu
                // BURADA YAZMIYOR — her çalgının `starterLessonId`'sinden
                // çözülüyor (`library.json`, gerekçesi `_why_starter`da).
                // Şeridi hiç çizmemek ile boş çizmek arasındaki fark kasıtlı:
                // çözülemeyen kimlik yüzeyde SESSİZ kalır, kapı KIRMIZI verir.
                //
                // D16 (2026-08-16, O-139/O-140 ölçümü → koordinatör kararı):
                // şerit BURAYA taşındı — eskiden "Your instruments"tan SONRA
                // duruyordu ve katlamadan 515-684pt aşağıdaydı (375×812).
                // Yönlendirme, yönlendirdiği seçimin ALTINDAYSA kullanıcı onu
                // ancak yardım etmesi gereken kararı verdikten SONRA görür —
                // artık intro kartından hemen sonra, katlama ÜSTÜNDE.
                // `test/library_fold_test.dart` yeni konumu ölçüp beyanla
                // karşılaştırır; bu yorum yerleşimi AÇIKLAR, KORUMAZ.
                if (starters.isNotEmpty) ...<Widget>[
                  const SizedBox(height: OstinatoSpace.xlMid),
                  kicker(
                    motionCameraCoachingAvailable
                        ? localized(context, "Start here", "Buradan başlayın")
                        : localized(
                            context,
                            "Explore lessons",
                            "Dersleri incele",
                          ),
                  ),
                  const SizedBox(height: OstinatoSpace.mdMinus),
                  for (final (Discipline d, Lesson l) in starters) ...<Widget>[
                    _StarterRow(discipline: d, lesson: l),
                    const SizedBox(height: OstinatoSpace.smNudge),
                  ],
                ],
                const SizedBox(height: OstinatoSpace.md),
                WeeklyGoalCard(storeFactory: weeklyGoalStoreFactory),
                // F4.1: the tuner is a free tool, reachable from home.
                Padding(
                  padding: const EdgeInsets.only(top: OstinatoSpace.md),
                  child: OutlinedButton.icon(
                    key: const Key('tuner-entry'),
                    icon: const Icon(Icons.tune),
                    label: Text(uiText(context, TunerCopy.title)),
                    onPressed: () => openTuner(context),
                  ),
                ),
                const SizedBox(height: OstinatoSpace.xlMid),
                kicker(localized(context, 'Your instruments', 'Çalgılarınız')),
                const SizedBox(height: OstinatoSpace.mdMinus),
                for (final Discipline d in open) ...<Widget>[
                  _InstrumentCard(
                    discipline: d,
                    contract: repo.contractOrNull(d.id),
                  ),
                  const SizedBox(height: OstinatoSpace.mdMinus),
                  // Open courses first: ear training right after guitar.
                  if (d.id == 'guitar' && ostinatoEarTrainingOpen) ...<Widget>[
                    const _EarTrainingCard(),
                    const SizedBox(height: OstinatoSpace.mdMinus),
                  ],
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// "START HERE" şeridinin tek kalemi — çalgının renk kimliğini taşır ama
/// kartın gradyanını TEKRARLAMAZ: şerit kartların altında ikinci bir vitrin
/// değil, onların içine açılan tek bir kapı.
///
/// Dersin görsel sınıfını (`GUIDE`/`SCORED`) gösterir. Gösterilmese "başla"
/// diyen üç satır aynı şeyi vaat ediyor sanılırdı; oysa gitarınki ölçüm
/// iddiası TAŞIMAYAN bir yönerge dersi. Sınıf farkı kurs listesinde zaten
/// görünüyor — burada gizlenmesi o listeyle çelişirdi.
class _StarterRow extends StatelessWidget {
  const _StarterRow({required this.discipline, required this.lesson});
  final Discipline discipline;
  final Lesson lesson;

  @override
  Widget build(BuildContext context) {
    final InstrumentHue hue = OstinatoPalette.of(
      context,
    ).instrument(discipline.id);
    final String kindChip = switch (lesson.kind) {
      LessonKind.guide => localized(context, 'GUIDE', 'REHBER'),
      LessonKind.scored => localized(context, 'REFERENCE', 'REFERANS'),
      LessonKind.demoOnly => localized(
        context,
        'REFERENCE · NO SCORING',
        'REFERANS · PUAN YOK',
      ),
      LessonKind.locked => localized(context, 'LOCKED', 'KİLİTLİ'),
    };
    return Material(
      color: Colors.transparent,
      child: NavCardInkWell(
        key: Key('starter-${discipline.id}'),
        borderRadius: BorderRadius.circular(OstinatoRadius.lg),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => lessonScreenFor(
              discipline: discipline,
              lesson: lesson,
              hue: hue,
            ),
          ),
        ),
        child: Ink(
          padding: const EdgeInsets.symmetric(horizontal: OstinatoSpace.lgMinus, vertical: OstinatoSpace.mdNudge),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(OstinatoRadius.lg),
            color: hue.soft.first,
            border: Border.all(color: OstinatoPalette.of(context).glassBorder),
          ),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      '${catalogUpperName(context, discipline.id, discipline.displayName)} · $kindChip',
                      style: monoText(
                        size: OstinatoType.caption,
                        color: hue.ink,
                      ),
                    ),
                    const SizedBox(height: OstinatoSpace.xs),
                    Text(
                      catalogName(context, lesson.id, lesson.displayName),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: hankenText(
                        size: OstinatoType.bodyNudge,
                        weight: FontWeight.w500,
                        color: hue.ink,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: OstinatoSpace.sm),
              Icon(Icons.chevron_right, size: 20, color: hue.ink),
            ],
          ),
        ),
      ),
    );
  }
}

class _InstrumentCard extends StatelessWidget {
  const _InstrumentCard({required this.discipline, required this.contract});
  final Discipline discipline;

  /// Sözleşme YOKSA çubuk ÇİZİLMEZ. Boş bir ölçek çubuğu "bandı yok" değil
  /// "bandı sıfır" diye okunur — yokluğu yanlış anlatan bir görsel,
  /// yokluğu hiç göstermemekten kötüdür.
  final PostureContract? contract;

  @override
  Widget build(BuildContext context) {
    final InstrumentHue hue = OstinatoPalette.of(
      context,
    ).instrument(discipline.id);
    // Eğitmen sayısı+anlaşma derecesini göstermek için kartın kendi kapsam
    // sözcüğü — gerçek sayılar contract'tan gelir, burada yalnız etiket için
    // discipline metninden türetilen kaba bir konum çizilir (hüküm taşımaz).
    return Material(
      color: Colors.transparent,
      child: NavCardInkWell(
        borderRadius: BorderRadius.circular(OstinatoRadius.xl),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => InstrumentScreenRoute(discipline: discipline),
          ),
        ),
        child: Ink(
          padding: const EdgeInsets.all(OstinatoSpace.lgPlus),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(OstinatoRadius.xl),
            gradient: hue.gradient,
            border: Border.all(color: OstinatoPalette.of(context).glassBorder),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[
                  // Bugün "Guitar/Voice/Piano" (kısa) ama sabit genişlikli
                  // chevron'un yanında Expanded olmadan aynı taşma sınıfı
                  // bekliyor (bkz. live_screen.dart başlık düzeltmesi).
                  Expanded(
                    child: Text(
                      catalogName(
                        context,
                        discipline.id,
                        discipline.displayName,
                      ),
                      style: hankenText(
                        size: OstinatoType.heading,
                        weight: FontWeight.w600,
                        color: hue.ink,
                      ),
                    ),
                  ),
                  Icon(Icons.chevron_right, color: hue.ink),
                ],
              ),
              const SizedBox(height: OstinatoSpace.smPlus),
              // v1 (kurucu, 2026-11-01): eğitmen açı çubuğu kalktı. Gitar
              // ölçülü pratiğe açılır. 1.0.3: ses ve piyano kartları yok.
              if (discipline.id == 'guitar') _MeasuredNextLine(color: hue.ink),
            ],
          ),
        ),
      ),
    );
  }
}

/// Kulak eğitimi kartı (kurucu 2026-11-03): çalgı değil kurs; doğrudan
/// v1 kulak kursu listesini açar. Ölçülü alkış oturumları haftalık hedefe
/// `ear` olarak sayılır.
class _EarTrainingCard extends StatelessWidget {
  const _EarTrainingCard();

  @override
  Widget build(BuildContext context) {
    final accountId = AccountScope.maybeOf(context)?.currentUserId;
    final palette = OstinatoPalette.of(context);
    return Material(
      color: Colors.transparent,
      child: NavCardInkWell(
        key: const Key('ear-training-entry'),
        borderRadius: BorderRadius.circular(OstinatoRadius.xl),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => V1PracticeListScreen(
              course: 'ear',
              onSessionFinished: (e) =>
                  WeeklyGoalStore(accountUserId: accountId)
                      .recordPracticeSession(
                        MeasuredPracticeSession(
                          course: PracticeCourse.ear,
                          activeDuration: e.activeDuration,
                          heardEvents: e.heardEvents,
                          lessonId: e.lessonId,
                        ),
                      )
                      .then<void>((_) {}, onError: (_) {}),
            ),
          ),
        ),
        child: Ink(
          padding: const EdgeInsets.all(OstinatoSpace.lgPlus),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(OstinatoRadius.xl),
            gradient: LinearGradient(
              colors: [palette.glassStart, palette.glassEnd],
            ),
            border: Border.all(color: palette.glassBorder),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      uiText(context, V1HomeCopy.earCardTitle),
                      style: hankenText(
                        size: OstinatoType.heading,
                        weight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const Icon(Icons.chevron_right),
                ],
              ),
              const SizedBox(height: OstinatoSpace.smPlus),
              _MeasuredNextLine(color: palette.ink, course: 'ear'),
            ],
          ),
        ),
      ),
    );
  }
}

/// Yalnız testler için: kart satırının "sıradaki ders" yükleyicisini değiştirir.
@visibleForTesting
Future<V1Lesson?> Function(String course, String? accountId)?
debugNextLessonLoader;

/// Gitar (ve kulak eğitimi) kartının alt satırı: açılan ilk geçilmemiş ders.
/// Katalog veya kayıt okunamazsa "… açık" satırı kalır ve altında görünür bir
/// hata satırı ile "Yeniden dene" düğmesi çıkar (YENİ-32a).
class _MeasuredNextLine extends StatefulWidget {
  const _MeasuredNextLine({required this.color, this.course = 'gtr'});
  final Color color;
  final String course;

  @override
  State<_MeasuredNextLine> createState() => _MeasuredNextLineState();
}

class _MeasuredNextLineState extends State<_MeasuredNextLine> {
  Future<V1Lesson?>? _next;
  String? _accountId;

  @override
  void initState() {
    super.initState();
    progressMerged.addListener(_afterMerge);
  }

  @override
  void dispose() {
    progressMerged.removeListener(_afterMerge);
    super.dispose();
  }

  void _afterMerge() => setState(() {
    _next = _load(_accountId);
  });

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final id = AccountScope.maybeOf(context)?.currentUserId;
    if (_next == null || id != _accountId) {
      _accountId = id;
      _next = _load(id);
    }
  }

  Future<V1Lesson?> _load(String? accountId) async {
    // Hata yutulmaz: FutureBuilder hatayı görünür satıra çevirir.
    final override = debugNextLessonLoader;
    if (override != null) return override(widget.course, accountId);
    final catalog = await V1CourseCatalog.load(course: widget.course);
    final records = await V1PracticeProgressStore(
      accountUserId: accountId,
    ).load();
    final checks = await V1LessonCheckStore(accountUserId: accountId).load();
    // Same pick as "Start next lesson".
    return V1CourseState(
      catalog,
      records,
      checks,
      startedTests: catalog.hasTestFlows
          ? await TestFlowStore(accountUserId: accountId).startedTests(peek: true)
          : const {},
    ).startNext?.lesson;
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<V1Lesson?>(
    future: _next,
    builder: (context, snap) {
      // FutureBuilder yeni future'a geçince önceki hesabın verisini tutar;
      // yeni hesabın yüklemesi bitmeden onun ders adı gösterilmez.
      final lesson = snap.connectionState == ConnectionState.done
          ? snap.data
          : null;
      final ear = widget.course == 'ear';
      final failed =
          snap.connectionState == ConnectionState.done && snap.hasError;
      final line = Text(
        lesson == null
            ? uiText(
                context,
                ear ? V1HomeCopy.earCardOpen : V1HomeCopy.guitarCardOpen,
              )
            : uiText(
                context,
                ear ? V1HomeCopy.earCardNext : V1HomeCopy.guitarCardNext,
                values: {'v0': lesson.title.of(context)},
              ),
        key: Key(ear ? 'ear-card-next' : 'guitar-card-measured'),
        // Bilgi metni kırpılmaz: 3,0x yazı ölçeğinde ve uzun dillerde (de, fr,
        // pl) 2 satır yetmez; kart kaydırılan sütunda, yükseklik serbest.
        style: hankenText(size: OstinatoType.captionPlus, color: widget.color),
      );
      if (!failed) return line;
      final prefix = ear ? 'ear' : 'guitar';
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          line,
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              Semantics(
                liveRegion: true,
                child: Text(
                  localized(
                    context,
                    'Lessons could not be loaded.',
                    'Dersler yüklenemedi.',
                  ),
                  key: Key('$prefix-card-error'),
                  style: hankenText(
                    size: OstinatoType.captionPlus,
                    color: widget.color,
                  ),
                ),
              ),
              TextButton(
                key: Key('$prefix-card-retry'),
                style: TextButton.styleFrom(
                  minimumSize: const Size(48, 48),
                  foregroundColor: widget.color,
                ),
                onPressed: () => setState(() {
                  _next = _load(_accountId);
                }),
                child: Text(localized(context, 'Retry', 'Yeniden dene')),
              ),
            ],
          ),
        ],
      );
    },
  );
}
