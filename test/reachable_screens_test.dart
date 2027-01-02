import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motion_account/motion_account.dart';
import 'package:motion_entitlements/motion_entitlements.dart';
import 'package:ostinato/app/midi/midi_keyboard_copy.dart';
import 'package:ostinato/app/midi/midi_keyboard_host.dart';
import 'package:ostinato/app/piano/lesson_sounds.dart' show kPianoTuningLesson;
import 'package:ostinato/app/piano/piano_copy.dart';
import 'package:ostinato/app/account_connection.dart';
import 'package:ostinato/app/content.dart';
import 'package:ostinato/app/cue_text.dart';
import 'package:ostinato/app/design/app_scope.dart';
import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/onboarding_store.dart';
import 'package:ostinato/app/ostinato_membership_page.dart';
import 'package:ostinato/app/practice/camera/mirror_camera.dart';
import 'package:ostinato/app/practice/loop/practice_loop_screen.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/practice/loop/practice_session_controller.dart';
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';
import 'package:ostinato/app/practice/loop/v1_lesson_reader_screen.dart';
import 'package:ostinato/app/stage/ghost_policy.dart';
import 'package:ostinato/app/stage/ghost_store.dart';
import 'package:ostinato/app/stage/next_day_repeat.dart';
import 'package:ostinato/app/stage/stage_home_screen.dart';
import 'package:ostinato/app/test_flow/test_flow_store.dart';
import 'package:ostinato/app/session_store.dart';
import 'package:ostinato/app/voice/voice_drill_copy.dart';
import 'package:ostinato/app/voice/voice_copy.dart';
import 'package:ostinato/main.dart';
import 'package:ostinato_posture/ostinato_posture.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'support/ear_singing_rig.dart';
import 'support/fake_midi_keyboard.dart';
import 'support/piano_rig.dart';
import 'support/voice_screen_rig.dart';
import 'support/slow_disk.dart' as slow;
import 'support/stage_root.dart';
import 'support/ux_05f_rig.dart';

/// GEZİLEBİLİR EKRAN SAYIMI — O-074.
///
/// Koordinatörün sayma kuralı: *açılıştan başlayarak, YALNIZ ekranda görünen
/// kontrollere basarak ulaşılabilen her ayrı ekran.*
///
/// ⚠️ **`find`de DEĞİL, `tap`te duruyoruz** (Choreia'nın tuzağı): tembel bir
/// `ListView` `cacheExtent` kadar görünür alanın ALTINDA widget kurar —
/// `find` bulur, kullanıcı DOKUNAMAZ, `tap` boşluğa iner. Bir ekranı
/// "gezilebilir" saymak için ona GERÇEKTEN dokunarak gitmiş olmak gerekir.
///
/// KATI okuma (koordinatörün kanonik kuralı): ayrı bir ROTAYA gidiş sayılır.
/// Aynı sayfa içinde değişen perde/aşama SAYILMAZ — o içerik derinliğidir,
/// navigasyon kabuğu değil.
/// (b) YÜRÜYÜŞ TANIĞI — sözleşme maddesi (O-112).
///
/// Bir ekrana "gidildi" demenin kanıtı, o ekranın metnini GÖRMEK değil
/// `Navigator`ın oraya GÖTÜRDÜĞÜNÜ görmektir. Metin kontrolü aynı sayfada
/// da geçebilir; rota olayı geçemez.
class _RouteWitness extends NavigatorObserver {
  final List<String> pushed = <String>[];

  /// ⚠️ `settings.name` bu uygulamada BOŞ: rotalar `MaterialPageRoute` ile
  /// ADSIZ push ediliyor. Tanık bu yüzden ADI değil OLAYI sayar — kaç kez
  /// gerçek bir navigasyon sınırı geçildiğini. Ad beklemek, tanığı sessizce
  /// boş bırakırdı (ölçüldü, varsayılmadı).
  void _note(Route<dynamic>? r) {
    if (r is PageRoute) pushed.add(r.settings.name ?? '(adsız)');
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previous) => _note(route);
  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) =>
      _note(newRoute);
}

/// Ev sahibi yürüyüşün enjekte ettiği SAHTE bağımlılıklar (OST-139): hiçbiri
/// yazmaz; yazmaya kalkarsa test bunu ÖĞRENİR (sessiz yutmaz).
final class _NoChecks implements V1LessonChecks {
  @override
  Future<Map<String, V1LessonCheck>> load() async {
    await slow.slowDisk();
    return const <String, V1LessonCheck>{};
  }

  @override
  Future<V1LessonCheck> record(
    String lessonId,
    V1CheckEvidence evidence, {
    DateTime? at,
  }) => throw StateError('ev sahibi yürüyüş ders işareti yazmamalı');
}

final class _NoFlow implements TestFlowProgress {
  @override
  Future<Map<int, TestSectionResult>> load(String lessonId) async =>
      const <int, TestSectionResult>{};
  @override
  Future<TestSectionResult> record(
    String lessonId,
    int index, {
    required bool passed,
    DateTime? at,
  }) => throw StateError('ev sahibi yürüyüş test bölümü yazmamalı');
}

/// Ayna kamerası: önizleme çizer, kare OKUMAZ (ürünün kendi sözleşmesi:
/// `mirror_camera.dart` — "image never read by app code"). Gerçek kamera
/// kapısı bu yüzden MirrorHoldScreen'e uygulanmaz.
/// Frames for the sitting hold; the camera hardware is not part of this walk.
final class _ScriptPose implements PoseSource {
  final _frames = StreamController<PoseFrame>.broadcast(sync: true);
  int _tUs = 0;
  bool get listening => _frames.hasListener;
  @override
  Stream<PoseFrame> get frames => _frames.stream;
  @override
  Stream<SurfaceState> get status => const Stream.empty();
  @override
  Future<void> start() async {}
  @override
  Future<void> stop() async {}
  void push(double tiltDeg) => _frames.add(
    PoseFrame(
      tUs: _tUs += 100000,
      trunkTiltDeg: tiltDeg,
      torso: TorsoView.clear,
    ),
  );
}

/// The walk writes no file.
final class _MemorySessions extends SessionStore {
  @override
  Future<PersistedSession?> lastSession() async => null;
  @override
  Future<void> save(PersistedSession session) async {}
}

final class _ScriptMirror implements MirrorCamera {
  @override
  Future<SurfaceState?> open() async => null;
  @override
  Widget preview() => const SizedBox(key: Key('script-preview'), height: 40);
  @override
  Future<void> close() async {}
}

/// Üyelik sayfasının sahte hesap/mağaza bağımlılıkları —
/// `test/ostinato_membership_test.dart`taki desenin aynısı (aynı sahte
/// `MotionAccountClient` kalıbı); ağ yok, ödeme yok, `.invalid` alan adı.
final class _MembershipStore implements PurchaseAdapter {
  @override
  Stream<StorePurchaseUpdate> get updates => const Stream.empty();
  @override
  Future<List<StoreProductRef>> fetchProducts(List<String> productIds) async =>
      const <StoreProductRef>[];
  @override
  Future<void> startPurchase(StoreProductRef offer) async =>
      throw StateError('yürüyüş satın alma BAŞLATMAMALI');
  @override
  Future<void> restore() async =>
      throw StateError('yürüyüş geri yükleme BAŞLATMAMALI');
  @override
  Future<void> complete(StorePurchaseUpdate update) async {}
}

final class _MembershipServer implements ServerAdapter {
  @override
  Future<EntitlementStatus?> verify(StorePurchaseEvidence evidence) async =>
      null;
}

final class _FakeAccount extends MotionAccountClient {
  _FakeAccount(SupabaseClient client)
    : super(
        supabase: client,
        app: MotionApp.ostinato,
        emailRedirectTo: 'com.yulalab.ostinato://auth/callback',
      );
  @override
  Future<bool> hasActiveMembership() async => false;
  @override
  Future<MotionMembershipStatus> membershipStatus() async =>
      const MotionMembershipStatus(active: false, anyActive: false);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ContentRepository repo;
  late CueTextResolver cueText;
  setUpAll(() async {
    repo = await ContentRepository.load();
    cueText = await CueTextResolver.load();
  });

  setUp(() {
    final TestWidgetsFlutterBinding b =
        TestWidgetsFlutterBinding.ensureInitialized();
    b.platformDispatcher.views.first.physicalSize = const Size(375, 812);
    b.platformDispatcher.views.first.devicePixelRatio = 1.0;
    addTearDown(b.platformDispatcher.views.first.resetPhysicalSize);
    addTearDown(b.platformDispatcher.views.first.resetDevicePixelRatio);
  });

  testWidgets('açılıştan başlayarak DOKUNARAK kaç ekrana gidilebiliyor', (
    WidgetTester t,
  ) async {
    final Set<String> reached = <String>{};
    final List<String> log = <String>[];

    /// ⚠️ ULAŞMAK ≠ ÇALIŞMAK (Choreia: *"açabilir ama dans edemez"*).
    /// Bir ekrana varmak, onun ÇALIŞTIĞINI göstermez — kabuk çizilip içerik
    /// boş kalabilir. Bu yüzden her varışta ekranın KENDİ ÖZÜNDEN bir
    /// cümle aranıyor: ders gerekçesi, dürüstlük kutusu, ölçüm iddiası…
    /// Gezilebilirlik sayısı bir ÜST SINIRDIR; bu kontrol onu daraltır.
    void requireSubstance(WidgetTester t, String where, Pattern must) {
      final Iterable<String> texts = t
          .widgetList<Text>(find.byType(Text))
          .map((Text w) => w.data ?? '');
      expect(
        texts.any((String x) => x.contains(must)),
        isTrue,
        reason:
            '$where ekranına ULAŞILDI ama ÖZÜ yok — kabuk çizilmiş, '
            'içerik boş (ulaşmak ≠ çalışmak)',
      );
    }

    /// ⚖️ SAYAÇ ROTA-KİMLİĞİNE BAĞLI (O-106, koordinatör hükmü 2026-08-12).
    ///
    /// **Kusur neydi:** küme `where` ETİKET DİZGESİNİ topluyordu, rota
    /// kimliğini değil. `guide` ve `scored` ders türleri AYNI rotaya gidiyor
    /// (`course_screen.dart:100-104` → `LessonKind.guide || LessonKind.scored
    /// => LessonScoredScreenRoute`) ve yazar bunu BİLİYORDU — iki etiketi de
    /// `'6'` ile numaralamış. Ama küme iki ayrı DİZGE gördüğü için **9**
    /// sayıyordu; yazılı KATI kural ise *"ayrı ROTAYA gidiş sayılır"* diyor.
    ///
    /// > ***Sayı doğru sayıyordu ama SAYDIĞI ŞEY kuralın konusu değildi:
    /// > ETİKET ≠ ROTA.***
    ///
    /// Kimlik ELLE veriliyor (türetilmiyor) — bu, bu yürüyüşün zaten isimli
    /// kör noktasıdır (`docs/gates/GEZILEBILIRLIK-SAYMA-KURALI.md` §②): elle
    /// yürüyüşün göremediği şey yazarın denemeyi akıl etmediği kontroldür.
    /// Desen-türetimi (ör. `*ScreenRoute` adı) o kör noktayı KAPATMAZ, yalnız
    /// BAŞKASIYLA değiştirirdi (Gravita'nın vakası: desenin tanımadığı ad).
    // ⚖️ (b) TANIK ÜYELİK BAŞINA (O-115). Eski hâl `witness.pushed.length
    // >= 1` idi — bir TOPLAM, ve *bir toplam hiçbir üyenin kanıtı değildir.*
    // `reached` `note()` çağrılarıyla doluyordu, yani üyelik testin KENDİ
    // İDDİASIYLA kuruluyordu: (d)'de Lissom'un düştüğü "iki tarafı aynı
    // kaynaktan okuma" biçiminin (b) yüzü.
    //
    // Artık her varış BİR TANIK OLAYINA eşlenir. ⚠️ Ve ÖLÇÜLDÜ: iki varış
    // rota push'u DEĞİL — `OnboardingScreen` `home:` olarak doğar,
    // `LibraryScreen` `OstinatoHome` içinde `setState` ile yer değiştirir
    // (`pushReplacement` bile değil). Onlar için üçüncü bir sessiz hâl
    // BIRAKILMAZ: `arrival` türü ADIYLA beyan edilir (`push` | `root`).
    final Map<String, String> arrivalKind = <String, String>{};
    final List<String> arrivals = <String>[]; // her VARIŞ (üye değil)
    void note(
      WidgetTester t,
      String where,
      String routeId, {
      String arrival = 'push',
    }) {
      arrivalKind[routeId] = arrival;
      arrivals.add(arrival);
      final String name =
          t.widget<Scaffold>(find.byType(Scaffold).first).key?.toString() ?? '';
      reached.add(routeId);
      log.add(
        '$where → $routeId ($arrival)'
        '${name.isEmpty ? '' : ' [$name]'}',
      );
    }

    /// Gerçekten DOKUNULABİLİR mi? `find` yetmez — `tap` boşluğa inerse
    /// ekran gezilebilir DEĞİLDİR.
    Future<bool> tapIfPossible(WidgetTester t, Finder f) async {
      if (f.evaluate().isEmpty) return false;
      // KULLANICI KAYDIRIR. `find` bir widget'ı ekranın 2988px altında da
      // bulur (ÖLÇÜLDÜ: çalgı sayfasında "Foundations" tam oradaydı) — ama
      // dokunulabilir saymak için önce GÖRÜNÜR alana getirmek gerekir.
      // Kaydırılamıyorsa gerçekten ulaşılamaz demektir.
      try {
        await t.ensureVisible(f.first);
        await t.pump();
      } on Object {
        // kaydırılabilir bir ata yok — belki zaten görünürdür, tap denesin
      }
      try {
        await t.tap(f.first, warnIfMissed: true);
      } on Object {
        return false; // tap boşluğa indi → GERÇEKTEN dokunulamıyor
      }
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));
      return true;
    }

    /// Zaman uyumsuz yükleme (asset/depo) bitene dek bekler: GERÇEK zaman +
    /// kare. `find` boş kalırsa kullanıcı da boş ekran görür.
    Future<bool> waitFor(WidgetTester t, Finder f) async {
      for (int i = 0; i < 100 && f.evaluate().isEmpty; i++) {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await t.pump();
      }
      await t.pump(const Duration(milliseconds: 100));
      return f.evaluate().isNotEmpty;
    }

    /// Tembel `ListView` aşağıdaki öğeyi KURMAZ: kullanıcı kaydırarak
    /// bulur, test de öyle — bulamazsa bulunamadı der (sessiz geçmez).
    Future<bool> reveal(WidgetTester t, Finder f) async {
      if (f.evaluate().isNotEmpty) return true;
      try {
        await t.scrollUntilVisible(
          f,
          300,
          scrollable: find.byType(Scrollable).first,
          maxScrolls: 60,
        );
      } on Object {
        return false;
      }
      return f.evaluate().isNotEmpty;
    }

    /// Ürünün kendi geri düğmesi ('‹'): kullanıcı önce sayfanın başına
    /// kaydırır, sonra basar (ListView üstteki öğeyi kurmaz).
    Future<void> goBack(WidgetTester t) async {
      if (find.text('‹').evaluate().isEmpty) {
        try {
          await t.drag(find.byType(Scrollable).first, const Offset(0, 4000));
          await t.pump();
        } on Object {
          // kaydırılacak bir şey yok
        }
      }
      await tapIfPossible(t, find.text('‹'));
      await t.pump(const Duration(milliseconds: 400));
    }

    final _RouteWitness witness = _RouteWitness();

    /// Her ev sahibi uygulamanın İLK rotası tanığa bir `didPush` olarak
    /// düşer ama bir VARIŞ değildir; sonda tanık toplamından düşülür.
    int hostRoots = 0;
    Future<void> hostApp(
      WidgetTester t,
      Widget home, {
      Widget Function(Widget)? above,
    }) async {
      hostRoots++;
      // Önceki ev sahibinin Element/State/rota yığını YENİDEN KULLANILMASIN.
      await t.pumpWidget(const SizedBox());
      await t.pumpWidget(
        ContentRepositoryScope(
          repo: repo,
          cueText: cueText,
          child: (above ?? (Widget w) => w)(
            MaterialApp(
              navigatorObservers: <NavigatorObserver>[witness],
              home: home,
            ),
          ),
        ),
      );
      await t.pump();
    }

    /// Açılıştan ENJEKSİYONSUZ varılanlarla, kapı/bayrak testten AÇILARAK
    /// varılanlar ayrı tutulur: iki sayı iki ayrı iddiadır.
    final Set<String> viaHost = <String>{};
    // TABANLAR (OST-139): sonda `expect`lenir; yazıldığı yerde sayılar
    // yorumdur, burada KOD'dur. 26 = 19 açılıştan + 7 kapı/sahte hesap açılarak.
    // O2-072: 25 → 26 (StageIntroScreen).
    // O2-078: still 26 (the setup check is removed, the summary is walked).
    // O2-158 and O2-164: 26 → 30 (three voice screens, the piano page).
    // O2-079 and the tuning check of O2-164: 30 → 33 (the bar that comes back,
    // its run, the tuning check), as walked; no slack is left.
    // O2-162: 33 → 34 (the keyboard page, from the settings).
    const int floorAll = 34;
    // OST-016 (2.0): 17 → 16. `ComingSoonInstrumentScreen` (voice/piano
    // "Coming soon" page) was no longer reachable with shipped data: exactly
    // one screen fewer. OST-224 deleted the screen; the floor is unchanged.
    // YENİ-21: 16 → 17 (Ayarlar → Mikrofon sağlığı, enjeksiyonsuz dokunuş).
    // O2-072: 17 → 18 (sahne artık bayraksız kök).
    // O2-074: 18 → 19 (ilk üç dakika artık bayraksız).
    // O2-078: 19 → 18, the setup check does not exist any more.
    // O2-162: 18 → 19 (the keyboard page).
    const int floorFromLaunch = 19;
    void noteHost(
      WidgetTester t,
      String where,
      String routeId, {
      String arrival = 'push',
    }) {
      viaHost.add(routeId);
      note(t, where, routeId, arrival: arrival);
    }

    hostRoots++; // aşağıdaki ilk pumpWidget (açılış)
    await t.pumpWidget(
      ContentRepositoryScope(
        repo: repo,
        cueText: cueText,
        // As in `lib/main.dart`; no keyboard is connected.
        child: MidiKeyboardHost(
          port: FakeMidiKeyboard(),
          child: MaterialApp(
            navigatorObservers: <NavigatorObserver>[witness],
            home: OstinatoHome(
              repo: repo,
              cueText: cueText,
              store: InMemoryOnboardingStore(),
              alreadyOnboarded: false,
            ),
          ),
        ),
      ),
    );
    await t.pump();
    note(t, '1 Onboarding', 'OnboardingScreen', arrival: 'root');

    // Karşılamayı GERÇEK dokunuşla geç (YENİ-20: tek perde).
    for (int i = 0; i < 1; i++) {
      await tapIfPossible(t, find.byKey(const Key('onboarding-primary')));
    }
    // O2-074: karşılamadan sonra, yalnız ilk açılışta bir kez.
    note(t, '1b FirstThreeMinutes', 'FirstThreeMinutesScreen', arrival: 'root');
    requireSubstance(t, 'FirstThreeMinutes', 'How do you want to start?');
    await skipFirstMinutes(t);
    // O2-072: kök sahnedir; kütüphaneye 'Başka çalış' → "Kütüphaneyi aç"
    // GERÇEK dokunuşlarıyla varılır.
    await settleStageRoot(t);
    note(t, '2 StageHome', 'StageHomeScreen', arrival: 'root');
    await openLibraryFromStage(t);
    note(t, '2b Stage → Library', 'LibraryScreen');
    requireSubstance(t, 'Library', 'Guitar practice. Tuner. Weekly goal.');

    // Ayarlar
    if (await tapIfPossible(t, find.text('⚙'))) {
      // ⚠️ 'SettingsScreenRoute' YAZMIŞTIM — gerçek sınıf `SettingsScreen`.
      // TÜRETİLMİŞ aday kümesi (sözleşme (a)) bunu ilk koşumda
      // yakaladı: elle yazılan kimlik, koddan türetilenle ayrıştı.
      note(t, '3 Settings', 'SettingsScreen');
      requireSubstance(t, 'Settings', 'The camera is optional');
      // YENİ-21: Ayarlar → Mikrofon sağlığı (salt-okur ekran; açılırken
      // izin sorulmaz, kayıt başlamaz). Gerçek dokunuşla varılır.
      if (await reveal(t, find.byKey(const Key('settings-mic-health'))) &&
          await tapIfPossible(
            t,
            find.byKey(const Key('settings-mic-health')),
          )) {
        await t.pump(const Duration(milliseconds: 400));
        note(t, '3b Settings → Microphone health', 'MicrophoneHealthScreen');
        requireSubstance(
          t,
          'Microphone health',
          'What I can see about your microphone',
        );
        await goBack(t);
      }
      // O2-162: Settings → keyboard.
      if (await reveal(t, find.byKey(const Key('settings-midi-keyboard'))) &&
          await tapIfPossible(
            t,
            find.byKey(const Key('settings-midi-keyboard')),
          )) {
        await t.pump(const Duration(milliseconds: 400));
        note(t, '3c Settings → Keyboard', 'MidiKeyboardScreen');
        requireSubstance(t, 'Keyboard', MidiKeyboardCopy.intro.$1);
        await goBack(t);
        // The way back stands at the top of the settings list.
        await t.scrollUntilVisible(
          find.text('‹'),
          -300,
          scrollable: find.byType(Scrollable).first,
        );
      }
      await tapIfPossible(t, find.text('‹'));
      await t.pump(const Duration(milliseconds: 400));
    }

    // ── OST-139: kütüphaneden DOKUNARAK varılan yeni yüzeyler ────────────
    // Akort aracı (ücretsiz araç, Library'den): mikrofon yalnız "başlat"a
    // basınca açılır; ekran açılırken izin sorulmaz, bu yüzden varış mümkün.
    if (await tapIfPossible(t, find.byKey(const Key('tuner-entry')))) {
      note(t, '10 Tuner (kütüphaneden)', 'TunerScreen');
      requireSubstance(t, 'Tuner', 'Auto');
      await tapIfPossible(t, find.byKey(const Key('tuner-back')));
      await t.pump(const Duration(milliseconds: 400));
    }
    // OST-016 (2.0): the Voice/Piano card and its "Coming soon" page
    // (`instrument_screen.dart:26`) are gone from the SHIPPED library — the
    // walk has nothing to tap. Positive twin: the library really has no such
    // card, so a vanished step cannot hide a broken tap.
    expect(find.text('Voice'), findsNothing);
    expect(find.text('Piano'), findsNothing);

    // Kulak eğitimi kartı (Library) → v1 kurs listesi (`library_screen.dart:425`)
    // → AÇIK ilk modülün çizim dersi → ders okuyucu (`:219`) → alıştırma
    // ekranı (`v1_lesson_reader_screen.dart:151`). Modül 1 baştan açıktır.
    if (await tapIfPossible(t, find.byKey(const Key('ear-training-entry'))) &&
        await waitFor(t, find.text('Ear training course'))) {
      note(t, '13b Library/ear course', 'V1PracticeListScreen');
      if (await tapIfPossible(
            t,
            find.byKey(const Key('v1-practice-ear-s1-m01-03')),
          ) &&
          await waitFor(t, find.byKey(const Key('v1-reader-drill')))) {
        note(t, '14b ear list/drill lesson', 'V1LessonReaderScreen');
        requireSubstance(t, 'V1LessonReader/ear', 'Faster or slower?');
        if (await tapIfPossible(t, find.byKey(const Key('v1-reader-drill')))) {
          await t.pump(const Duration(milliseconds: 400));
          note(t, '17 ear reader → drill', 'DrillScreen');
          requireSubstance(t, 'Drill', 'Faster or slower?');
          expect(find.byKey(const Key('drill-prompt')), findsOneWidget);
          await t.pageBack();
          await t.pump(const Duration(milliseconds: 400));
        }
        await waitFor(t, find.byKey(const Key('v1-reader-banner')));
        await goBack(t);
      }
      await waitFor(t, find.text('Ear training course'));
      await goBack(t);
    }

    // Çalgı → Kurs → Ders sınıfları
    if (await tapIfPossible(t, find.text('Guitar'))) {
      note(t, '4 Instrument', 'InstrumentScreenRoute');
      // Store build (2026-11-02): one short line.
      requireSubstance(t, 'Instrument', 'Guitar practice. Tuner. Weekly goal.');
      // ── OST-139: gitar sayfasındaki kartlar ──────────────────────────
      if (await tapIfPossible(
        t,
        find.byKey(const Key('guitar-note-observation-entry')),
      )) {
        note(t, '12 Guitar/noteObservation', 'GuitarNoteObservationScreen');
        requireSubstance(
          t,
          'GuitarNoteObservation',
          'Approximate note observation',
        );
        await tapIfPossible(t, find.text('‹'));
        await t.pump(const Duration(milliseconds: 400));
      }
      if (await tapIfPossible(
        t,
        find.byKey(const Key('guitar-course-entry')),
      )) {
        note(t, '13 Guitar/v1 course', 'V1PracticeListScreen');
        await waitFor(t, find.text('Guitar course'));
        requireSubstance(t, 'V1PracticeList', 'Guitar course');
        // Tuner dersi → ders okuyucu (`v1_practice_list_screen.dart:219`).
        if (await tapIfPossible(
              t,
              find.byKey(const Key('v1-practice-gtr-s1-m01-04')),
            ) &&
            await waitFor(t, find.byKey(const Key('v1-reader-banner')))) {
          note(t, '14 V1 list/tuner lesson', 'V1LessonReaderScreen');
          requireSubstance(
            t,
            'V1LessonReader',
            'Standard tuning with the tuner',
          );
          await goBack(t);
        }
        await waitFor(t, find.text('Guitar course'));
        // YENİ-20: ölçülü ders doğrudan pratiğe açılır (kurulum sihirbazı
        // dersin önünü kesmez); sihirbaz listedeki Kurulum satırından açılır.
        if (await tapIfPossible(
              t,
              find.byKey(const Key('v1-practice-gtr-s1-m01-07')),
            ) &&
            await waitFor(t, find.byKey(const Key('practice-start')))) {
          note(t, '16 V1 list/measured → practice', 'PracticeLoopScreen');
          requireSubstance(t, 'PracticeLoop', 'Fret without squeezing');
          await goBack(t);
        }
        await waitFor(t, find.text('Guitar course'));
        if (await tapIfPossible(
              t,
              find.byKey(const Key('v1-practice-setup')),
            ) &&
            await waitFor(t, find.byKey(const Key('setup-step-label')))) {
          note(t, '15 V1 list/setup row → setup', 'SetupWizardScreen');
          requireSubstance(
            t,
            'SetupWizard',
            'Audio is held only briefly in working memory',
          );
          await goBack(t);
        }
        await waitFor(t, find.text('Guitar course'));
        await goBack(t);
      }
      final Discipline g = repo.disciplines.firstWhere(
        (Discipline d) => d.id == 'guitar',
      );
      if (await tapIfPossible(t, find.text(g.courses.first.displayName))) {
        note(t, '5 Course', 'CourseScreenRoute');
        requireSubstance(
          t,
          'Course',
          'Set up your space, read the guitar posture references, and learn which eight open chords the notes describe.',
        );
        for (final MapEntry<LessonKind, (String, String)> e
            in <LessonKind, (String, String)>{
              // ⚠️ KİMLİKLER `course_screen.dart:100-104`ten ÖLÇÜLDÜ:
              //   locked → LessonLockedScreenRoute · demoOnly → LessonDemoScreenRoute
              //   guide VEYA scored → LessonScoredScreenRoute  (AYNI ROTA)
              LessonKind.guide: ('6 Lesson/guide', 'LessonScoredScreenRoute'),
              LessonKind.scored: ('6 Lesson/scored', 'LessonScoredScreenRoute'),
              LessonKind.demoOnly: (
                '7 Lesson/demoOnly',
                'LessonDemoScreenRoute',
              ),
              LessonKind.locked: ('8 Lesson/locked', 'LessonLockedScreenRoute'),
            }.entries) {
          final Iterable<Lesson> match = g.courses.first.lessons.where(
            (Lesson l) => l.kind == e.key,
          );
          if (match.isEmpty) continue;
          final String lessonTitle = match.first.id == 'guitar.foundations.arms'
              ? 'Holding the guitar — posture reference'
              : match.first.displayName;
          if (await tapIfPossible(t, find.text(lessonTitle))) {
            note(t, e.value.$1, e.value.$2);
            // Ders ekranının ÖZÜ: kilitli ise gerekçesi, açık ise neye
            // karşı ölçüldüğü. İkisi de yoksa ekran boş kabuktur.
            requireSubstance(
              t,
              e.value.$1,
              match.first.kind == LessonKind.locked
                  ? match.first.lockedReason!.split('.').first
                  : lessonTitle,
            );
            // ⚠️ `t.pageBack()` KULLANILAMAZ: geri düğmesi standart
            // `BackButton` değil, `GlassIconButton` (metin glifi) — yani
            // ÜRÜNÜN kendi kontrolü. Kullanıcı ona basar; test de basmalı.
            // (Aracın varsayılanı ürünün gerçeğini tanımıyordu.)
            await tapIfPossible(t, find.text('‹'));
            await t.pump(const Duration(milliseconds: 400));
          }
        }
      }
    }

    // ═══ OST-139 · FAZ B — kapının/bayrağın ARKASINDAKİ ekranlar ═══════════
    // Buraya kadar her adım AÇILIŞTAN, enjeksiyonsuz, ürünün kendi
    // yoluyla gidildi. Aşağıdakilere o yoldan GİDİLEMEZ; sebebi her birinin
    // yanında. Her biri yine GERÇEK dokunuşla ve tanık gözlemiyle yürünür,
    // ama kapıyı geçen bağımlılık (bayrak parametresi, sahte ses kaynağı,
    // sahte ilerleme) TESTTEN verilir — bu, "açılıştan başlayarak" DEĞİL,
    // "kapıyı açtığımızda dokunarak" kanıtıdır ve burada adıyla yazılıdır.

    // (B1c) "Ana ekran değişti" — yalnız 1.0.x'ten güncelleyene bir kez
    // gösterilir; taze kurulum yürüyüşünde yoktur, işaret testten verilir.
    await hostApp(
      t,
      OstinatoHome(
        repo: repo,
        cueText: cueText,
        store: InMemoryOnboardingStore(complete: true, introSeen: false),
        alreadyOnboarded: true,
        stageIntroPending: true,
      ),
    );
    noteHost(
      t,
      '22 StageIntro (güncelleyen)',
      'StageIntroScreen',
      arrival: 'root',
    );
    requireSubstance(t, 'StageIntro', 'Home has changed');

    // (B1b) Üyelik sayfası — Ayarlar'dan (`settings_screen.dart:132-138`).
    // Üretimde sayfayı `AccountScope`taki `AccountConnection.
    // membershipPageBuilder` açar (motion_account_bootstrap.dart:154-160,
    // :174); açılış yolunda bir hesap çalışma zamanı YOKTUR. Testten sahte bir
    // `AccountConnection` + sahte hesap/mağaza enjekte edilir (aynı desen:
    // test/ostinato_membership_test.dart:385-389, :525-555); dokunuşlar
    // Library → ⚙ → "Membership" ürünün kendi yoludur. Satın alma/geri
    // yükleme çağrılırsa sahte mağaza ATAR (yürüyüş ödeme başlatmaz).
    final ValueNotifier<String?> memberUser = ValueNotifier<String?>(null);
    final SupabaseClient memberClient = SupabaseClient(
      'https://motion.example.invalid',
      'public-test-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    await hostApp(
      t,
      OstinatoHome(
        repo: repo,
        cueText: cueText,
        store: InMemoryOnboardingStore(),
        alreadyOnboarded: true,
      ),
      above: (Widget child) => AccountScope(
        connection: AccountConnection(
          userId: memberUser,
          pageBuilder: (_) => const Text('account page'),
          membershipPageBuilder: (_) => OstinatoMembershipPage(
            account: _FakeAccount(memberClient),
            purchaseAdapter: _MembershipStore(),
            serverAdapter: _MembershipServer(),
          ),
        ),
        currentUserId: null,
        child: child,
      ),
    );
    await settleStageRoot(t);
    await openLibraryFromStage(t);
    if (await tapIfPossible(t, find.text('⚙')) &&
        await reveal(t, find.byKey(const Key('settings-membership'))) &&
        await tapIfPossible(t, find.byKey(const Key('settings-membership')))) {
      await waitFor(t, find.text('Restore purchases'));
      noteHost(
        t,
        '23 Settings → Membership (sahte hesap)',
        'OstinatoMembershipPage',
      );
      requireSubstance(t, 'Membership', 'Restore purchases');
    }
    await t.pumpWidget(const SizedBox());
    memberClient.dispose();
    memberUser.dispose();

    // (B2) Ders okuyucu → test akışı → öz-kontrol bölümü. Test dersleri
    // (`ear-s1-test`) modül geçiş kapısının ARKASINDADIR: kapı açılmadan
    // listede dokunulamaz ve okuyucunun `testFlow` deposu listeden
    // verilemez. Okuyucu bu yüzden doğrudan, gerçek ders içeriğiyle kurulur.
    final V1CourseCatalog earCatalog = (await t.runAsync(
      () => V1CourseCatalog.load(course: 'ear'),
    ))!;
    await hostApp(
      t,
      V1LessonReaderScreen(
        lesson: earCatalog.lesson('ear-s1-test')!,
        checks: _NoChecks(),
        testFlow: _NoFlow(),
        earSinging: adultSings,
      ),
    );
    await waitFor(t, find.byKey(const Key('v1-reader-banner')));
    if (await reveal(t, find.byKey(const Key('v1-reader-test-flow'))) &&
        await tapIfPossible(t, find.byKey(const Key('v1-reader-test-flow')))) {
      await waitFor(t, find.byKey(const Key('test-flow-result')));
      noteHost(t, '19 reader → test flow', 'TestFlowScreen');
      requireSubstance(t, 'TestFlow', 'Test, part by part');
      // 4. bölüm: şarkı söyleme öz-kontrolü (ölçülmez, gerekli değil).
      if (await reveal(t, find.byKey(const Key('test-flow-part-4'))) &&
          await tapIfPossible(t, find.byKey(const Key('test-flow-part-4')))) {
        await t.pump(const Duration(milliseconds: 400));
        noteHost(t, '20 test flow → self-check part', 'SelfCheckPart');
        requireSubstance(t, 'SelfCheckPart', 'SELF-CHECK · NOT MEASURED');
        await t.pageBack();
        await t.pump(const Duration(milliseconds: 400));
      }
    }

    // (B3) The hand mirror and the camera hold (O2-078: normal behaviour, no
    // flag). The fakes stand in for the camera hardware only: the mirror reads
    // no frame, and the hold gets its frames from a scripted source.
    final V1CourseCatalog gtrCatalog = (await t.runAsync(
      () => V1CourseCatalog.load(course: 'gtr'),
    ))!;
    await hostApp(
      t,
      V1LessonReaderScreen(
        lesson: gtrCatalog.lesson('gtr-s1-m01-03')!,
        checks: _NoChecks(),
        mirrorCamera: _ScriptMirror.new,
      ),
    );
    await waitFor(t, find.byKey(const Key('v1-reader-banner')));
    if (await reveal(t, find.byKey(const Key('v1-reader-mirror'))) &&
        await tapIfPossible(t, find.byKey(const Key('v1-reader-mirror')))) {
      await t.pump(const Duration(milliseconds: 400));
      noteHost(t, '21 hand lesson → mirror', 'MirrorHoldScreen');
      requireSubstance(t, 'MirrorHold', 'Pick and fretting hand');
      await tapIfPossible(t, find.byKey(const Key('mirror-hold-back')));
      await t.pump(const Duration(milliseconds: 400));
    }

    // (B3b) The sitting hold and, when its time is over, the summary. Both are
    // reached from the lesson page by a REAL tap; the frames are scripted.
    final holdSource = _ScriptPose();
    await hostApp(
      t,
      V1LessonReaderScreen(
        lesson: gtrCatalog.lesson('gtr-s1-m01-02')!,
        checks: _NoChecks(),
        cameraSource: () => holdSource,
        sessionStore: (_) => _MemorySessions(),
      ),
    );
    await waitFor(t, find.byKey(const Key('v1-reader-banner')));
    if (await reveal(t, find.byKey(const Key('v1-reader-camera'))) &&
        await tapIfPossible(t, find.byKey(const Key('v1-reader-camera')))) {
      await t.pump(const Duration(milliseconds: 400));
      noteHost(t, '23 reader → camera hold', 'CameraHoldScreen');
      for (var i = 0; i < 100 && !holdSource.listening; i++) {
        await t.runAsync(() => Future<void>.delayed(Duration.zero));
        await t.pump();
      }
      for (var i = 0; i < 60; i++) {
        holdSource.push(0);
        await t.pump(const Duration(seconds: 1));
      }
      await t.pump(const Duration(milliseconds: 400));
      await t.pump(const Duration(milliseconds: 400));
      noteHost(t, '23b hold → summary', 'ReviewScreenRoute');
      requireSubstance(t, 'Review', 'A comfortable sitting position');
      final done = find.text('Done');
      if (await reveal(t, done)) await tapIfPossible(t, done);
      await t.pump(const Duration(milliseconds: 400));
    }

    // (B3c) O2-155: the voice screen. The voice course is closed
    // (`ostinatoOpenInstruments`), so the reader is built with a real lesson
    // and the screen is reached by a REAL tap on its button.
    await hostApp(
      t,
      V1LessonReaderScreen(
        lesson: V1CourseCatalog([
          voiceLesson('voc-s1-m04-01'),
        ], course: 'voc').lessons.single,
        checks: _NoChecks(),
      ),
    );
    await waitFor(t, find.byKey(const Key('v1-reader-banner')));
    if (await reveal(t, find.byKey(const Key('v1-reader-voice'))) &&
        await tapIfPossible(t, find.byKey(const Key('v1-reader-voice')))) {
      await waitFor(t, find.byKey(const Key('voice-without')));
      noteHost(t, '24 reader → voice screen', 'VoiceTaskScreen');
      requireSubstance(t, 'VoiceTask', 'Go on without singing');
    }

    // (B3d) O2-158: the parts of a level test, by the same button, and the
    // questions of a voice lesson. This test has no folder for the voice notes
    // and no Rust library of the app: each page says what it cannot do.
    for (final (id, button, shown, screen, words) in const [
      (
        'voc-s1-test',
        'v1-reader-voice',
        'voice-unreadable',
        'VoicePartsScreen',
        VoiceCopy.unreadable,
      ),
      (
        'voc-s2-m08-06',
        'v1-reader-drill',
        'voice-drill-unavailable',
        'VoiceDrillScreen',
        VoiceDrillCopy.unavailable,
      ),
    ]) {
      await hostApp(
        t,
        V1LessonReaderScreen(
          key: ValueKey(id),
          lesson: V1CourseCatalog([
            voiceLesson(id),
          ], course: 'voc').lessons.single,
          checks: _NoChecks(),
        ),
      );
      await waitFor(t, find.byKey(const Key('v1-reader-banner')));
      if (await reveal(t, find.byKey(Key(button))) &&
          await tapIfPossible(t, find.byKey(Key(button)))) {
        await waitFor(t, find.byKey(Key(shown)));
        noteHost(t, '25 reader → $id', screen);
        requireSubstance(t, screen, words.$1);
      }
    }

    // (B3e) O2-164: the piano line page:
    // a real lesson in the reader, then a REAL tap on its button. Without the
    // Rust library of the app the page says that it cannot judge.
    await hostApp(
      t,
      V1LessonReaderScreen(
        lesson: V1CourseCatalog([
          pianoLesson('pno-s1-m02-02'),
        ], course: 'pno').lessons.single,
        checks: _NoChecks(),
      ),
    );
    await waitFor(t, find.byKey(const Key('v1-reader-banner')));
    if (await reveal(t, find.byKey(const Key('v1-reader-piano'))) &&
        await tapIfPossible(t, find.byKey(const Key('v1-reader-piano')))) {
      await waitFor(t, find.byKey(const Key('piano-unavailable')));
      noteHost(t, '25 reader → piano line', 'PianoTaskScreen');
      requireSubstance(t, 'PianoTask', PianoCopy.unavailable.$1);
    }

    // (B3f) O2-164: the tuning check, by a REAL tap on the button of its own
    // lesson. A release build has this way while `ostinatoPianoAvailable` is on.
    await hostApp(
      t,
      V1LessonReaderScreen(
        key: const ValueKey(kPianoTuningLesson),
        lesson: V1CourseCatalog([
          pianoLesson(kPianoTuningLesson),
        ], course: 'pno').lessons.single,
        checks: _NoChecks(),
      ),
    );
    await waitFor(t, find.byKey(const Key('v1-reader-banner')));
    const tuningButton = Key('v1-reader-piano-tuning');
    if (await reveal(t, find.byKey(tuningButton)) &&
        await tapIfPossible(t, find.byKey(tuningButton))) {
      // Shown once the phone's memory has been read (real IO).
      await waitFor(t, find.byKey(const Key('piano-tuning-saved')));
      noteHost(t, '25 reader → piano tuning', 'PianoTuningScreen');
      requireSubstance(t, 'PianoTuning', 'You play three keys');
      requireSubstance(t, 'PianoTuning', PianoTuningCopy.none.$1);
    }

    // (B4) Pratik sonucu — gerçek bir koşu gerekir: "Başla" → ses.
    // Mikrofonun yerine depodaki SAHTE yakalama kanalı konur (`Rig05f`);
    // sessiz bir koşu sonuna dek yürür ve ürünün KENDİ koşu-sonu yönlendirmesi
    // `PracticeResultScreen`i iter. Dokunulan şey "Başla"dır, sonuç ekranı
    // enjekte edilmez.
    final Rig05f rig = Rig05f();
    final V1Lesson loopLesson = V1Lesson.fromJson(
      jsonDecode(File('content/v1/gtr/gtr-s1-m02-02.json').readAsStringSync())
          as Map<String, dynamic>,
    );
    final TestWidgetsFlutterBinding bind =
        TestWidgetsFlutterBinding.ensureInitialized();
    bind.platformDispatcher.views.first.physicalSize = const Size(420, 1600);
    await hostApp(
      t,
      PracticeLoopScreen(
        lesson: loopLesson,
        progress: Mem05f(),
        controllerFactory: rig.factory,
      ),
    );
    // The practice screen reads its stored progress first (real IO): wait for
    // "Başla" as a condition, bounded (OST-174), not for a fixed few frames.
    await slow.waitFor(
      t,
      find.byKey(const Key('practice-start')),
      what: 'the Başla (practice-start) button',
    );
    if (await tapIfPossible(t, find.byKey(const Key('practice-start')))) {
      final PracticeSessionController? c = rig.controller;
      expect(
        c,
        isNotNull,
        reason: '"Başla"ya basıldı ama koşu denetçisi kurulmadı',
      );
      int tn = 0;
      for (int i = 0; i < 300 && c!.phase != PracticePhase.finished; i++) {
        rig.channel.pushChunk(
          Float64List(4800),
          sampleRate: 48000,
          tNativeUs: tn,
        );
        tn += 100000;
        rig.local = tn;
        await t.pump();
        if (rig.channel.metronome != null && c.timeline == null) {
          rig.channel.pushMetronomeAnchor(tn + 200000);
          await t.pump();
        }
        c.tick();
        await t.pump();
      }
      await t.pumpAndSettle();
      // The result screen needs the run's record write to finish (real IO).
      await slow.waitFor(
        t,
        find.byKey(const Key('result-retry')),
        what: 'the result-retry button',
      );
      if (find.byKey(const Key('result-retry')).evaluate().isNotEmpty) {
        noteHost(t, '22 practice run → result', 'PracticeResultScreen');
        requireSubstance(t, 'PracticeResult', 'Try again');
      }
    }
    // (B5) O2-079: the bar that comes back needs a run of an earlier day, so
    // the stage gets a stored one. Both pages are reached by REAL taps.
    final Rig05f repeatRig = Rig05f();
    await hostApp(
      t,
      StageHomeScreen(
        catalog: gtrCatalog,
        progressFactory: (_) => Mem05f(),
        checksFactory: (_) => Checks05f(),
        controllerFactory: repeatRig.factory,
        weeklyGoalLoader: () async => null,
        now: () => DateTime(2026, 12, 23, 9),
        ghostStore: MemoryGhostStore()
          ..state = GhostState(
            repeats: RepeatState(
              item: NextDayRepeat(
                lessonId: loopLesson.id,
                bar: 0,
                bpm: 50,
                day: '2026-12-22',
                tries: const <RepeatResult>[RepeatResult.notYet],
              ),
            ),
          ),
      ),
    );
    await waitFor(t, find.byKey(const Key('stage-repeat-due')));
    if (await tapIfPossible(t, find.byKey(const Key('stage-repeat-due'))) &&
        await waitFor(t, find.byKey(const Key('repeat-due')))) {
      noteHost(t, '25 stage → bar again', 'NextDayRepeatScreen');
      requireSubstance(t, 'NextDayRepeat', 'Not played yet');
      if (await tapIfPossible(t, find.byKey(const Key('repeat-play-memory'))) &&
          await waitFor(t, find.byKey(const Key('repeat-practice-slot')))) {
        noteHost(t, '26 bar again → bar run', 'RepeatRunScreen');
      }
    }
    await t.pumpWidget(const SizedBox());
    await t.runAsync(rig.audio.dispose);
    await t.runAsync(repeatRig.audio.dispose);
    bind.platformDispatcher.views.first.physicalSize = const Size(375, 812);

    // ignore: avoid_print
    print('\n═══ DOKUNARAK ULAŞILAN EKRANLAR (KATI) ═══');
    for (final String l in log) {
      // ignore: avoid_print
      print('   $l');
    }
    // ignore: avoid_print
    print(
      '   → KATI SAYI (bu yürüyüşte): ${reached.length}'
      '  [${log.length} varış / ${reached.length} AYRI ROTA]',
    );
    // ignore: avoid_print
    print(
      '     └ açılıştan ENJEKSİYONSUZ: ${reached.difference(viaHost).length}'
      ' · kapı/bayrak testten AÇILARAK (Faz B): ${viaHost.length}'
      ' ${viaHost.toList()..sort()}',
    );
    // ⚖️ SAYININ YANINDA SEBEBİ (koordinatör hükmü O-106): sayı 9→8'e
    // DÜŞMEDİ; 9 hiç DOĞRU DEĞİLDİ. Eski sayaç ETİKET DİZGESİ topluyordu,
    // yazılı KATI kural ise AYRI ROTA sayar — `guide` ve `scored` aynı
    // rotaya gider (`LessonScoredScreenRoute`). Birim değişti, yön değil.
    // ignore: avoid_print
    print(
      '   ⚠️ eşik >= $floorAll (enjeksiyonsuz >= $floorFromLaunch) · '
      'bugünkü sayı ${reached.length} (enjeksiyonsuz '
      '${reached.difference(viaHost).length}) → KAPI TAM TABANDA, SIFIR '
      'PAY: tek bir rota kaybı kırmızıya düşürür. Bu bir kusur değil, '
      'DÜRÜST HÂL — payı olmayan bir eşiği "geçti" diye okumak '
      'yanıltıcı olurdu.\n',
    );

    // ⚠️ YÜRÜNEMEYEN EKRANLAR ve SEBEBİ — sayının yanına yazılmazsa
    // "23 ekran" iddiası GEVŞEK okuma olur. Kaynak iki ayrı yerdir:
    //   · `behindCameraGate` (türetilmiş JSON): O2-078'den beri BOŞ
    //   · `notWalked` (aşağıda, test içinde, ADLI ve GEREKÇELİ)
    // O2-078: the setup check and the free live screen were removed. The
    // summary now follows the sitting hold and is walked (23b).
    // ── (a)(c)(d) SÖZLEŞME: aday = varılan ⊎ VARILAMAYAN ──────────────
    // Aday küme TÜRETİLMİŞ (tools/gen_screen_candidates.py), elle YAZILMAZ.
    final Map<String, dynamic> gen =
        jsonDecode(
              File('test/generated/screen_candidates.json').readAsStringSync(),
            )
            as Map<String, dynamic>;
    final Set<String> candidates = (gen['candidates'] as List<dynamic>)
        .cast<String>()
        .toSet();
    final Map<String, dynamic> reasons =
        (gen['behindCameraGate'] as Map<String, dynamic>);
    // ⚖️ (d) BEKLENTİ KAYNAKTAN TÜRETİLİR — FARKTAN DEĞİL (O-115).
    //
    // 🔴 Eski hâl: `unreached = candidates.difference(reached)` → sonra
    // `reached ∪ unreached == candidates` assert'i. Bu denklem TANIM GEREĞİ
    // doğruydu; sözleşmenin kendi cümlesiyle: *bir bölme denetimi, iki
    // tarafı AYNI KAYNAKTAN okuyorsa denetim değil TANIMDIR.*
    //
    // Yeni hâl: beklenti KAYNAKTAN gelir — `behindCameraGate` taşıyan aday
    // widget testinde varılamaz (ona giden her kapı gerçek kare ister),
    // taşımayan varılabilir OLMALI. Böylece iki taraf BAĞIMSIZ: biri
    // YÜRÜYÜŞ, öteki KAYNAK TÜRETİMİ. Artık iki yönde de gerçek bulgu mümkün:
    //   · kapı arkasında sanılan bir ekrana VARILDIYSA → beklenti yanlış
    //   · kapısız bir ekrana VARILAMADIYSA → NAVİGASYON REGRESYONU
    //
    // ── OST-139: `notWalked` — kamera kapısı OLMAYAN ama bu yürüyüşte
    // dokunularak gidilemeyen adaylar, TEST İÇİNDE ADLI ve her biri SOMUT
    // sebepli. Sebepsiz dışlama YASAK (Choreia). Beklenti artık İKİ BAĞIMSIZ
    // taraftan kurulur: `behindCameraGate` (kaynak türetimi) ∪ `notWalked`
    // (burada, elle, gerekçeli). Yürüyüş (üçüncü taraf) ikisine de UYMAK
    // ZORUNDA: `notWalked`taki bir ekrana varılırsa `expect(reached,
    // expectedReachable)` kırmızı olur ve giriş SİLİNMELİ — bayat giriş
    // sessizce kalamaz.
    // OST-143: `StageHomeScreen` buradan ÇIKTI — üretici onu kök sayıyor
    // (`rootSurfaces`); O2-072'den beri açılıştan yürünüyor (2).
    // OST-224: empty again — `ComingSoonInstrumentScreen` was deleted from
    // `lib/` (guarded by `no_orphan_coming_soon_screen_test.dart`).
    const Map<String, String> notWalked = <String, String>{
      // OS-38: closed by `ostinatoCorrectionAvailable`, a constant; the
      // screen is walked with the switch open in correction_journey.dart.
      'SoundCheckScreen':
          'the practice screen offers it only with ostinatoCorrectionAvailable, '
          'which is false until the founder has read its sentences',
      // OS-48: closed by `ostinatoPieceLibraryAvailable`, a constant; both
      // screens are walked in piece_library_journey.dart.
      'PieceLibraryScreen':
          'the "Another practice" layer offers it only with '
          'ostinatoPieceLibraryAvailable, which is false until the founder has '
          'read its sentences and piece names',
      'PieceScreen':
          'opened only from PieceLibraryScreen, which is closed by '
          'ostinatoPieceLibraryAvailable',
    };
    // `notWalked` hem bayat (aday kümesinde olmayan) hem boş gerekçe olamaz,
    // ve `behindCameraGate` ile ÇİFT KAYITLI olamaz (tek ekran, tek sebep).
    expect(
      notWalked.keys.toSet().difference(candidates),
      isEmpty,
      reason:
          '`notWalked` BAYAT: aday kümesinde olmayan giriş var — ekran '
          'kaynaktan silinmiş ya da yeniden adlanmış; girişi güncelle',
    );
    for (final MapEntry<String, String> e in notWalked.entries) {
      expect(
        e.value.trim(),
        isNotEmpty,
        reason:
            '`notWalked[${e.key}]` sebepsiz — sebepsiz dışlama '
            'denetimi "tanım" yapar',
      );
    }
    expect(
      notWalked.keys.toSet().intersection(reasons.keys.toSet()),
      isEmpty,
      reason:
          '`notWalked` ile `behindCameraGate` ÇİFT KAYIT: bir ekranın '
          'tek bir sebebi olmalı',
    );
    final Set<String> expectedUnreachable = candidates
        .where((String c) => reasons.containsKey(c) || notWalked.containsKey(c))
        .toSet();
    final Set<String> expectedReachable = candidates.difference(
      expectedUnreachable,
    );
    final Set<String> unreached = candidates.difference(reached);
    // (e) ELLE KÜME SİLİNMEZ — türetimin POZİTİF KONTROLÜ.
    // Türetim, zaten BİLDİĞİMİZİ kapsamalı; kapsamıyorsa desen kördür.
    // ⚠️ ŞERH 1: bu küme bir ALT SINIRDIR — **TAM ENVANTER DEĞİLDİR.**
    //    (Eksik yarım O-115'te eklendi: "alt sınır" tek başına okunduğunda
    //     "şu an tam" diye anlaşılabiliyordu. Bir sınırın adı, onun TAM
    //     OLMADIĞINI söylemiyorsa yarım bir uyarıdır.)
    // ⚠️ ŞERH 2: buraya ekleme yapmak envanter güncellemesi DEĞİL,
    //    KONTROLÜN TABANINI yükseltmektir.
    const Set<String> handWritten = <String>{
      'OnboardingScreen', 'LibraryScreen', 'SettingsScreen',
      'InstrumentScreenRoute', 'CourseScreenRoute',
      'LessonScoredScreenRoute', 'LessonDemoScreenRoute',
      'LessonLockedScreenRoute',
      // O2-078: the setup check is removed; hold and summary are walked.
      'CameraHoldScreen', 'ReviewScreenRoute',
      // ⬆ TABAN YÜKSELTİLDİ (OST-139): 9 → 23. Aşağıdakiler bu yürüyüşte
      // GERÇEK dokunuşla + tanıkla varıldığı ÖLÇÜLDÜ. Açılıştan enjeksiyonsuz:
      // OST-016: 'ComingSoonInstrumentScreen' left this hand-written floor
      // (OST-224: the screen itself is now deleted).
      'TunerScreen',
      'GuitarNoteObservationScreen', 'V1PracticeListScreen',
      'V1LessonReaderScreen', 'DrillScreen', 'SetupWizardScreen',
      'PracticeLoopScreen',
      'FirstThreeMinutesScreen',
      // Kapı/bayrak testten açılarak (Faz B):
      'TestFlowScreen', 'SelfCheckPart',
      'MirrorHoldScreen', 'PracticeResultScreen', 'OstinatoMembershipPage',
      // ⬆ TABAN YÜKSELTİLDİ (YENİ-21): Ayarlar → Mikrofon sağlığı, dokunarak.
      'MicrophoneHealthScreen',
      // O2-155: the voice screen, from the lesson page.
      'VoiceTaskScreen',
      // O2-079: the bar that comes back, from the stage; its run from there.
      'NextDayRepeatScreen', 'RepeatRunScreen',
      // O2-158: the parts of a level test and the questions.
      'VoicePartsScreen', 'VoiceDrillScreen',
      // O2-162: the keyboard page, from the settings.
      'MidiKeyboardScreen',
      // O2-164: the piano line page, from the lesson page.
      'PianoTaskScreen',
      // O2-164: the tuning check, from its own lesson page.
      'PianoTuningScreen',
    };
    expect(
      handWritten.difference(candidates),
      isEmpty,
      reason:
          '(e) TÜRETİM, elle bilinen kümeyi KAPSAMIYOR — desen kör: '
          'elle liste bir ALT SINIRDIR ve türetim onun altına düşemez',
    );
    // ignore: avoid_print
    print('\n═══ (c) ADAY OLUP VARILAMAYAN — KATI\'ya girmez, KAYBOLMAZ ═══');
    for (final String u in unreached.toList()..sort()) {
      // ignore: avoid_print
      print(
        '   ⛔ $u\n        sebep: ${reasons[u] ?? notWalked[u] ?? '🔴 SEBEP YOK'}',
      );
    }
    // Choreia kuralı: SEBEPSİZ dışlama, denetimi yeniden TANIMA çevirir.
    for (final String u in unreached) {
      expect(
        reasons.containsKey(u) || notWalked.containsKey(u),
        isTrue,
        reason:
            '$u varılamıyor ama SEBEBİ türetilemedi — sebepsiz bir '
            'dışlama, denetimi "tanım" hâline getirir (varılamayanı '
            'varılamaz diye tanımlamak)',
      );
    }
    // ignore: avoid_print
    print(
      '   → aday ${candidates.length} = varılan ${reached.length}'
      ' ⊎ varılamayan ${unreached.length}',
    );
    // ignore: avoid_print
    print(
      '   (e) elle küme ${handWritten.length} ⊆ türetim '
      '${candidates.length} — ALT SINIR, taban yükseltilebilir\n',
    );
    // (d) BÖLME ASSERT'İ — Lissom'un vakası: eksik yürünen bir yürüyüş
    // "0 kusur" diye DOĞRU sonucu YANLIŞ sebeple basar.
    // GERÇEK DENETİM: yürüyüş (taraf 1) ↔ kaynak beklentisi (taraf 2)
    expect(
      reached,
      expectedReachable,
      reason:
          'YÜRÜYÜŞ ile KAYNAK BEKLENTİSİ ayrıştı. Fazladan varılan = '
          'kamera bağımlısı sanılan bir ekrana varıldı (beklenti yanlış); '
          'eksik = kamerasız bir ekrana VARILAMADI → NAVİGASYON '
          'REGRESYONU. İki taraf AYRI kaynaktan okunuyor, bu yüzden bu '
          'assert tanım değil DENETİMDİR.',
    );
    expect(
      unreached,
      expectedUnreachable,
      reason: 'varılamayanlar, kaynaktan türetilen beklentiyle eşleşmiyor',
    );
    expect(
      reached.difference(candidates),
      isEmpty,
      reason:
          'yürüyüş aday kümesinde OLMAYAN bir ekrana vardı — aday '
          'kümesi bayat, `gen_screen_candidates.py` yeniden koşmalı',
    );
    // (b) YÜRÜYÜŞ TANIĞI — ölçüm, iddia değil.
    // ignore: avoid_print
    print(
      '   (b) tanık: ${witness.pushed.length} gerçek rota push\'u '
      '(navigasyon SINIRI geçildi; sayfa-içi durum değişimi buraya '
      'düşmez)\n',
    );
    // ⚠️ ÜYE değil VARIŞ sayılır: `LessonScoredScreenRoute`a İKİ kez varılır
    // (guide + scored) ve her varış ayrı bir push olayıdır. Üye sayısıyla
    // karşılaştırmak, tanık gereksinimini SESSİZCE düşürürdü.
    final int pushArrivals = arrivals.where((String k) => k == 'push').length;
    final int rootArrivals = arrivals.where((String k) => k == 'root').length;
    final int pushMembers = arrivalKind.values
        .where((String k) => k == 'push')
        .length;
    final int rootMembers = arrivalKind.values
        .where((String k) => k == 'root')
        .length;
    // 🔴 KÖK VARIŞ SINIRI — sabotajla ölçüldü (O-115): bir üyeyi `root`
    // beyan etmek tanık gereksinimini DÜŞÜRÜYORDU, yani yanlış bir beyan
    // sessizce geçiyordu.
    //
    // ⚠️ O-116 DÜZELTMESİ: burada `expect(rootMembers, 2)` yazılıydı ve
    // gerekçesi *"kök varış YAPISAL olarak ikidir"* diyordu. ÖLÇÜM bunu
    // ÇÜRÜTTÜ: iki oluşu `main.dart`ın BUGÜNKÜ dallanmasının sonucu, yapının
    // zorunluluğu değil — üçüncü bir dal MEŞRU bir değişikliktir ve o gün bu
    // satır DOĞRU bir değişikliği kırmızı basardı.
    //
    // > ***'YAPISAL' DEMEK, 'BUGÜN BÖYLE' DEMEKTEN FARKLIDIR — VE ARADAKİ
    // > FARK ANCAK ÖLÇÜLEREK BİLİNİR.***
    //
    // Yapısal olan SAYI değil KURAL: *kök varış, `OstinatoHome`un rota
    // kurmadan döndürebildiği yüzeydir.* Kural `gen_screen_candidates.py`de
    // kodlu; buraya KÜME olarak iner — sayı değil, KİMLİK bağlanır. Beyanı
    // `root` olup kaynakta kök OLMAYAN bir varış, tanık gereksiniminden
    // kaçmış demektir ve kapı öter.
    final Set<String> rootSurfaces = (gen['rootSurfaces'] as List<dynamic>)
        .cast<String>()
        .toSet();
    final Set<String> declaredRoot = arrivalKind.entries
        .where((MapEntry<String, String> e) => e.value == 'root')
        .map((MapEntry<String, String> e) => e.key)
        .toSet();
    expect(
      declaredRoot,
      rootSurfaces,
      reason:
          '(b) `root` BEYAN edilen varışlar ($declaredRoot), kaynaktan '
          'türetilen kök yüzeylerle ($rootSurfaces) eşleşmiyor. FAZLA = bir '
          'üyelik `root` beyan edilerek TANIK GEREKSİNİMİNDEN kaçtı; EKSİK '
          '= kaynakta kök olan bir yüzeye bu yürüyüşte VARILMADI. Sayı '
          'değil KİMLİK bağlıdır: üçüncü bir kök dal eklemek kaynağı '
          'değiştirir ve beklenti onu KENDİLİĞİNDEN izler',
    );
    // OST-139: ev sahibi uygulamaların İLK rotaları bir VARIŞ değildir; tanık
    // toplamından DÜŞÜLÜR (önceki hâl tek ilk rotayı fazladan sayıyordu —
    // sıkılaştırma, gevşetme değil).
    final int pushEvents = witness.pushed.length - hostRoots;
    // ignore: avoid_print
    print(
      '   (b) üyelik başına tanık: $pushArrivals push VARIŞI ↔ '
      '$pushEvents tanık olayı (${witness.pushed.length} - $hostRoots ev '
      'sahibi ilk rotası) · $pushMembers push-üyesi · '
      '$rootArrivals kök varış / $rootMembers kök üye '
      '(KAYNAKTAN türetildi: ${rootSurfaces.toList()..sort()})\n',
    );
    expect(
      pushEvents,
      greaterThanOrEqualTo(pushArrivals),
      reason:
          '(b) `push` beyan eden $pushArrivals VARIŞ var ama tanık '
          'yalnız $pushEvents olay gördü (ev sahibi ilk rotaları düşüldü) — bir varış TANIKSIZ '
          'kuruldu. Bir TOPLAM hiçbir üyenin kanıtı değildir; üyelik testin '
          'kendi iddiasıyla değil TANIKLA kurulur',
    );
    expect(
      arrivalKind.keys.toSet(),
      reached,
      reason:
          '(b) her varışın türü (push|root) beyan edilmeli — beyansız '
          'bir varış ÜÇÜNCÜ SESSİZ HÂLdir',
    );
    // ⚖️ SAYI EŞİĞİ NEDEN HÂLÂ VAR — küme eşitliği varken gereksiz DEĞİL.
    // `expect(reached, expectedReachable)` iki tarafı karşılaştırır; ama bir
    // ekran KAYNAKTAN silinirse aday küme de, beklenti de, yürüyüş de birlikte
    // küçülür ve küme eşitliği YİNE GEÇER. Bu taban, üzerinde ANLAŞILMIŞ bir
    // küçülmeyi yakalayan tek şeydir.
    // > ***İKİ TARAFI DA AYNI KAYNAKTAN BESLENEN BİR DENETİM, O KAYNAK
    // > KÜÇÜLDÜĞÜNDE SESSİZDİR — MUTLAK BİR TABAN O SESSİZLİĞİ BOZAR.***
    // 8 → 9 (O-121): `SetupCheckScreenRoute` ölçülerek eklendi, mandal yükseldi.
    // 9 → 23 (OST-139, 2026-12-02): aday kümesi 11 → 27'ye yeniden üretildi;
    // 14 yeni ekrana dokunarak gidildi (taban yükselir, düşmez). Toplam
    // taban ve ENJEKSİYONSUZ taban AYRI iddialardır: toplam 23, açılıştan
    // hiçbir bayrak/sahte bağımlılık OLMADAN varılan 16 (OST-016: 17 → 16).
    // YENİ-21: Mikrofon sağlığı eklendi → toplam 25 (ölçüldü: 25 varış),
    // enjeksiyonsuz 17; mandallar 25 / 17'ye yükseldi, pay yine SIFIR.
    expect(
      reached.length,
      greaterThanOrEqualTo(floorAll),
      reason:
          'dokunarak gidilebilen ekran sayısı $floorAll tabanının '
          'altına düştü — ya navigasyon kabuğu kırıldı ya bir ekran ürüne '
          'sessizce veda etti',
    );
    expect(
      reached.difference(viaHost).length,
      greaterThanOrEqualTo(floorFromLaunch),
      reason:
          'AÇILIŞTAN, bayraksız ve sahte bağımlılıksız dokunarak '
          'varılan ekran sayısı $floorFromLaunch tabanının altına düştü '
          '(Faz B ekranları bu sayıya girmez)',
    );
  });
}
