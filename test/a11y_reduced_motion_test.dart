// OST-101 (DEN-AE-15): hareket azaltma, kalın yazı, erişilebilir gezinme ve
// renk tersleme. Her animasyonlu yüzey `disableAnimations` dinler (yüzey
// listesi × test); `boldText` çizilen yazıyı kalın yapar; `accessibleNavigation`
// otomatik zamanlı akışı uzatır; fotoğraflı yüzey `invertColors`u dinler ya da
// gerekçeli listededir. Pratik tarafı (`lib/app/practice/`) bu bilette yok:
// orası "practice — ayrı iş" listesindedir (aşağıda `_practiceOwned`).
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_theme.dart';
import 'package:ostinato/app/content.dart';
import 'package:ostinato/app/cue_text.dart';
import 'package:ostinato/app/design/app_scope.dart';
import 'package:ostinato/app/design/ostinato_theme.dart';
import 'package:ostinato/app/design/widgets.dart';
import 'package:ostinato/app/onboarding_store.dart';
import 'package:ostinato/app/screens/library_screen.dart';
import 'package:ostinato/app/screens/live_screen.dart';
import 'package:ostinato/app/screens/onboarding_screen.dart';
import 'package:ostinato_posture/ostinato_posture.dart';

/// Pratik tarafı (Arayüz-5'in alanı, bu bilette DOKUNULMAZ): yüzey -> neden.
const Map<String, String> _practiceOwned = <String, String>{
  'lib/app/practice/loop/metronome_beat_view.dart':
      'metronom: AnimatedContainer süresi disableAnimations dinlemiyor',
  'lib/app/practice/loop/practice_loop_screen.dart':
      'belirsiz ilerleme göstergesi (satır ~1618); Ticker zamanlama içindir, süs değil',
  'lib/app/practice/loop/v1_practice_list_screen.dart':
      '2 belirsiz ilerleme göstergesi (yükleme)',
  'lib/app/practice/camera/mirror_camera.dart':
      'CameraPreview: invertColors çift terslemesi yok',
  'lib/app/practice/own_recording/own_take_player.dart':
      'VideoPlayer: invertColors çift terslemesi yok',
  'lib/app/practice/loop/practice_tab_strip.dart':
      'TextPainter etiketi boldText dinlemiyor (doğrulamadım)',
};

/// Stage katmanı (Arayüz-5'in alanı, bu bilette DOKUNULMAZ; ayrı bilet): kalan
/// belirsiz göstergeler. Yönetim kararı 2026-12-03.
const Map<String, String> _stageOwned = <String, String>{
  'lib/app/stage/path_layer.dart':
      'satır ~84 CircularProgressIndicator: OstinatoBusy olmalı (ayrı bilet)',
  'lib/app/stage/stage_home_screen.dart':
      'satır ~1084 CircularProgressIndicator(strokeWidth: 2): OstinatoBusy '
      '(strokeWidth: 2) olmalı (ayrı bilet)',
};

void _features(
  WidgetTester t, {
  bool disableAnimations = false,
  bool boldText = false,
  bool accessibleNavigation = false,
  bool invertColors = false,
}) {
  t.platformDispatcher.accessibilityFeaturesTestValue =
      FakeAccessibilityFeatures(
        disableAnimations: disableAnimations,
        boldText: boldText,
        accessibleNavigation: accessibleNavigation,
        invertColors: invertColors,
      );
  addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
}

Iterable<File> _libFiles() => Directory('lib')
    .listSync(recursive: true)
    .whereType<File>()
    .where((f) => f.path.endsWith('.dart'));

String _code(File f) =>
    f.readAsLinesSync().where((l) => !l.trimLeft().startsWith('//')).join('\n');

bool _practice(File f) => f.path.startsWith('lib/app/practice/');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ContentRepository repo;
  late CueTextResolver cue;
  setUpAll(() async {
    repo = await ContentRepository.load();
    cue = await CueTextResolver.load();
  });

  setUp(() {
    final view = TestWidgetsFlutterBinding.ensureInitialized()
        .platformDispatcher
        .views
        .first;
    view.physicalSize = const Size(390, 844);
    view.devicePixelRatio = 1.0;
    addTearDown(view.resetPhysicalSize);
    addTearDown(view.resetDevicePixelRatio);
  });

  Widget host(Widget home, {Brightness b = Brightness.light}) =>
      ContentRepositoryScope(
        repo: repo,
        cueText: cue,
        child: MaterialApp(theme: OstinatoThemes.forBrightness(b), home: home),
      );

  group('disableAnimations: karşılama', () {
    Widget onboarding() => OnboardingScreen(
      repo: repo,
      store: InMemoryOnboardingStore(),
      onFinished: () {},
    );

    PageController pages(WidgetTester t) =>
        t.widget<PageView>(find.byType(PageView)).controller!;

    testWidgets('açıkken sayfa tek karede değişir', (t) async {
      _features(t, disableAnimations: true);
      await t.pumpWidget(host(onboarding()));
      await t.tap(find.byKey(const Key('onboarding-primary')));
      await t.pump();
      expect(pages(t).page, 1.0, reason: 'tek karede ikinci sayfa');
    });

    testWidgets('kontrol: kapalıyken sayfa kayar (tek karede bitmez)', (
      t,
    ) async {
      _features(t);
      await t.pumpWidget(host(onboarding()));
      await t.tap(find.byKey(const Key('onboarding-primary')));
      await t.pump();
      await t.pump(const Duration(milliseconds: 50));
      expect(pages(t).page, lessThan(1.0), reason: 'animasyon sürüyor');
      await t.pumpAndSettle();
      expect(pages(t).page, 1.0);
    });

    testWidgets('adım göstergesi çubukları anında değişir', (t) async {
      _features(t, disableAnimations: true);
      await t.pumpWidget(host(onboarding()));
      final bars = find.byType(AnimatedContainer);
      expect(bars, findsWidgets);
      for (final e in bars.evaluate()) {
        expect(
          (e.widget as AnimatedContainer).duration,
          Duration.zero,
          reason: 'gösterge çubuğu süresi sıfır',
        );
      }
    });
  });

  group('disableAnimations: sayfa geçişi ve cam katman (mevcut davranış)', () {
    testWidgets('rota tek karede açılır', (t) async {
      _features(t, disableAnimations: true);
      await t.pumpWidget(
        host(
          Builder(
            builder: (c) => TextButton(
              onPressed: () => Navigator.of(c).push(
                MaterialPageRoute<void>(
                  builder: (_) => const Scaffold(body: Text('ikinci')),
                ),
              ),
              child: const Text('aç'),
            ),
          ),
        ),
      );
      await t.tap(find.text('aç'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 16));
      // Rota süresi korunur (Navigator kimliği değişmez) ama görsel dönüşüm
      // yok: ikinci ekran ilk karede son konumunda.
      expect(find.text('ikinci'), findsOneWidget);
      final early = t.getTopLeft(find.text('ikinci'));
      await t.pumpAndSettle();
      expect(t.getTopLeft(find.text('ikinci')), early, reason: 'kayma yok');
    });
  });

  group('disableAnimations: belirsiz ilerleme göstergeleri', () {
    testWidgets('OstinatoBusy: kapalıyken dönen gösterge, açıkken durağan', (
      t,
    ) async {
      _features(t);
      await t.pumpWidget(
        host(const Scaffold(body: Center(child: OstinatoBusy()))),
      );
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      _features(t, disableAnimations: true);
      await t.pumpWidget(
        host(
          const Scaffold(body: Center(child: OstinatoBusy())),
          b: Brightness.dark,
        ),
      );
      // Açık→koyu tema geçişi 200 ms tema animasyonu çalıştırır (gösterge
      // değil); bitmesini bekle, sonra gösterge kare planlıyor mu bak.
      await t.pumpAndSettle();
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(t.binding.hasScheduledFrame, isFalse, reason: 'durağan');
      // Durağan hâlde de ekran okuyucu "Yükleniyor" işaretini bulur (varsayılan
      // dil: İngilizce).
      final semantics = t.ensureSemantics();
      await t.pump();
      expect(find.bySemanticsLabel('Loading…'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('OstinatoBusyBar: açıkken durağan', (t) async {
      _features(t, disableAnimations: true);
      await t.pumpWidget(host(const Scaffold(body: OstinatoBusyBar())));
      await t.pump();
      expect(find.byType(LinearProgressIndicator), findsNothing);
      expect(t.binding.hasScheduledFrame, isFalse, reason: 'durağan');
    });

    test('pratik dışı kodda belirsiz ilerleme göstergesi yok', () {
      final offenders = <String>[];
      final re = RegExp(r'(Circular|Linear)ProgressIndicator\(');
      for (final f in _libFiles().where((f) => !_practice(f))) {
        if (f.path == 'lib/app/design/widgets.dart' ||
            f.path == 'lib/app/design/busy.dart') {
          continue;
        }
        // Arayüz-5'in alanı (OST-174/178/173): bu bilette dokunulmaz, listede.
        if (_stageOwned.containsKey(f.path)) continue;
        final src = _code(f);
        for (final m in re.allMatches(src)) {
          var depth = 1, i = m.end;
          while (depth > 0 && i < src.length) {
            if (src[i] == '(') depth++;
            if (src[i] == ')') depth--;
            i++;
          }
          if (!src.substring(m.end, i).contains('value:')) {
            offenders.add(f.path);
          }
        }
      }
      expect(
        offenders,
        isEmpty,
        reason:
            'belirsiz gösterge OstinatoBusy/OstinatoBusyBar olmalı '
            '(disableAnimations dinler): $offenders',
      );
    });

    test(
      'stage muaf listesi bayat değil: her giriş hâlâ belirsiz gösterge içerir',
      () {
        // Ayrı bilet kapanıp dosya düzelince girişin silinmesi gerekir; yoksa bu
        // test kırılır (muafiyet kendiliğinden eskimez).
        for (final path in _stageOwned.keys) {
          final f = File(path);
          expect(f.existsSync(), isTrue, reason: '$path yok: girişi sil');
          expect(
            RegExp(r'CircularProgressIndicator\(').hasMatch(_code(f)),
            isTrue,
            reason: '$path artık gösterge içermiyor: _stageOwned girişini sil',
          );
        }
      },
    );

    testWidgets('pratik dışı yüzeyler tek kaynak listesinde', (t) async {
      // Süreli/animasyonlu ilkel kullanan her pratik-dışı dosya
      // `disableAnimations`/`motionDuration` ile bağlanmış olmalı.
      final prim = RegExp(
        r'AnimationController|AnimatedContainer|AnimatedOpacity|AnimatedSwitcher|'
        r'AnimatedPositioned|AnimatedScale|AnimatedCrossFade|TweenAnimationBuilder|'
        r'animateToPage|animateTo\(',
      );
      final unlisted = <String>[];
      for (final f in _libFiles().where((f) => !_practice(f))) {
        final src = _code(f);
        if (!prim.hasMatch(src)) continue;
        if (!src.contains('disableAnimations') &&
            !src.contains('motionDuration(')) {
          unlisted.add(f.path);
        }
      }
      expect(unlisted, isEmpty, reason: 'hareket kapısı yok: $unlisted');
    });
  });

  group('boldText', () {
    Iterable<RichText> texts(WidgetTester t) => find
        .byType(RichText)
        .evaluate()
        .map((e) => e.widget as RichText)
        .where((r) {
          final s = r.text.style;
          return s?.fontFamily != 'MaterialIcons' &&
              s?.fontFamily?.contains('Icons') != true &&
              r.text.toPlainText().trim().isNotEmpty;
        });

    for (final entry in <String, Widget Function()>{
      'kütüphane': () => LibraryScreen(repo: repo, cueText: cue),
      'karşılama': () => OnboardingScreen(
        repo: repo,
        store: InMemoryOnboardingStore(),
        onFinished: () {},
      ),
    }.entries) {
      testWidgets('${entry.key}: çizilen her yazı kalın', (t) async {
        _features(t, boldText: true);
        await t.pumpWidget(host(entry.value()));
        await t.pump();
        await t.pump();
        final light = <String>[
          for (final r in texts(t))
            if ((r.text.style?.fontWeight ?? FontWeight.w400).value < 600)
              r.text.toPlainText(),
        ];
        expect(
          light,
          isEmpty,
          reason: 'boldText açıkken kalın olmayan yazı: $light',
        );
      });
    }

    test('fretboard etiketi boldText ile kalınlaşır (kaynak)', () {
      final src = _code(File('lib/app/drill/drill_screen.dart'));
      expect(
        src,
        contains('boldTextOf'),
        reason: 'çizim yazısı boldText dinler',
      );
    });
  });

  group('accessibleNavigation', () {
    Future<void> live(WidgetTester t) async {
      final src = FakePoseSource(<double?>[3.0]);
      final d = repo.disciplines.firstWhere((x) => x.id == 'guitar');
      await t.pumpWidget(
        host(
          LiveScreenRoute(
            discipline: d,
            lesson: d.lessons.firstWhere(
              (l) => l.id == 'guitar.foundations.posture',
            ),
            hue: InstrumentHues.guitar,
            source: src,
          ),
        ),
      );
      // Kaynak ilk kareyi/durumu ~33 ms sonra yayar; geri sayım metni o zaman
      // çizilir (Starting durumunda uyarı kartı görünür). 1 sn'lik sayaç
      // henüz işlemez.
      await t.pump(const Duration(milliseconds: 100));
    }

    testWidgets('varsayılan: 3 sn geri sayım', (t) async {
      _features(t);
      await live(t);
      expect(find.text('3'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('ekran okuyucu/anahtar gezinmesi: geri sayım uzar', (t) async {
      _features(t, accessibleNavigation: true);
      await live(t);
      expect(find.text('3'), findsNothing, reason: '3 sn yetmez');
      expect(find.text('8'), findsOneWidget, reason: '8 sn geri sayım');
      await t.pumpWidget(const SizedBox());
    });
  });

  group('invertColors', () {
    test('fotoğraflı yüzey invertColors dinler ya da gerekçeli listede', () {
      final photo = RegExp(
        r'Image\.(asset|network|file|memory)\(|CameraPreview\(|VideoPlayer\(|Texture\(',
      );
      final bare = <String>[];
      final listed = <String>{};
      for (final f in _libFiles()) {
        final src = _code(f);
        if (!photo.hasMatch(src)) continue;
        if (src.contains('invertColors')) continue;
        if (_practiceOwned.containsKey(f.path)) {
          listed.add(f.path);
        } else {
          bare.add(f.path);
        }
      }
      expect(
        bare,
        isEmpty,
        reason: 'invertColors dinlemeyen fotoğraflı yüzey: $bare',
      );
      for (final p in listed) {
        expect(_practiceOwned[p], isNotEmpty);
      }
    });

    testWidgets('invertColors açıkken ana yüzeyler çizilir', (t) async {
      _features(t, invertColors: true);
      await t.pumpWidget(host(LibraryScreen(repo: repo, cueText: cue)));
      await t.pump();
      expect(t.takeException(), isNull);
      expect(find.byType(Scaffold), findsWidgets);
    });
  });
}
