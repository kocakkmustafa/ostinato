// OST-098 r2 — harici klavyeyle tam gezinme. Dört yüzey (kök, ders listesi,
// kurulum sihirbazı, sahne) için: Tab sırası, Shift+Tab geri, görünür odak
// halkası (piksel), Enter/Space etkinleştirme, odak tuzağı yok (döngü).
// Hepsi gerçek klavye olaylarıyla (sendKeyEvent); widget varlığı değil, ODAKLI
// düğümün hangi denetimin içinde olduğu karşılaştırılır.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/audio/audio_capture_channel.dart';
import 'package:ostinato/app/audio/audio_input_controller.dart';
import 'package:ostinato/app/content.dart';
import 'package:ostinato/app/cue_text.dart';
import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/design/app_scope.dart';
import 'package:ostinato/app/design/ostinato_theme.dart';
import 'package:ostinato/app/design/widgets.dart';
import 'package:ostinato/app/onboarding_store.dart';
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';
import 'package:ostinato/app/practice/loop/v1_practice_list_screen.dart';
import 'package:ostinato/app/practice/setup/audio_environment.dart';
import 'package:ostinato/app/practice/setup/setup_profile_store.dart';
import 'package:ostinato/app/practice/setup/setup_wizard_screen.dart';
import 'package:ostinato/main.dart';
import 'package:permission_handler/permission_handler.dart';

import 'support/practice_host.dart';
import 'support/slow_disk.dart' show settleLayerLoads, settleStageLoad, waitFor;
import 'support/stage_root.dart';
import 'support/ux_05f_rig.dart';

const _tab = LogicalKeyboardKey.tab;

/// Bir surface: nasıl kurulur, hangi denetimler hangi sırayla odak alır.
class _Surface {
  _Surface({
    required this.name,
    required this.pump,
    required this.stops,
    this.size = const Size(420, 2400),
  });
  final String name;
  final Future<void> Function(WidgetTester) pump;

  /// Tab sırasıyla odaklanması beklenen denetimler (ilk Tab -> stops[0]).
  final List<Finder> Function() stops;

  final Size size;
}

/// Metni taşıyan Material düğmesi (alt türler dahil: FilledButton.icon vb.).
Finder _button(String text) => find.ancestor(
  of: find.text(text),
  matching: find.bySubtype<ButtonStyleButton>(),
);

final _boundaryKey = GlobalKey();

Widget _bounded(Widget app) => RepaintBoundary(key: _boundaryKey, child: app);

Future<void> _size(WidgetTester t, Size s) async {
  t.view.physicalSize = s;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
}

Future<void> _press(
  WidgetTester t,
  LogicalKeyboardKey k, {
  bool shift = false,
}) async {
  if (shift) await t.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
  await t.sendKeyEvent(k);
  if (shift) await t.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
  await t.pump();
}

/// Şu an odaktaki düğüm [f] denetiminin İÇİNDE mi (somut düğüm karşılaştırması).
bool _focusIn(Finder f) {
  final node = FocusManager.instance.primaryFocus;
  final ctx = node?.context;
  if (ctx == null) return false;
  final targets = f.evaluate().toSet();
  if (targets.isEmpty) return false;
  if (targets.contains(ctx)) return true;
  // Odak düğümü hedefin İÇİNDE olmalı: hedef, odak bağlamının atası.
  // Ters yön (hedef odak düğümünün altında) KABUL EDİLMEZ: odak bir
  // kapsayıcı/scope düğümündeyse sahte geçmesin.
  var hit = false;
  ctx.visitAncestorElements((a) {
    if (targets.contains(a)) {
      hit = true;
      return false;
    }
    return true;
  });
  return hit;
}

String _where() {
  final ctx = FocusManager.instance.primaryFocus?.context;
  if (ctx == null) return 'odak yok';
  final texts = <String>[];
  void walk(Element e) {
    final w = e.widget;
    if (w is Text && w.data != null) texts.add(w.data!);
    e.visitChildren(walk);
  }

  (ctx as Element).visitChildren(walk);
  return '${ctx.widget.runtimeType} $texts';
}

Future<ui.Image> _shot(WidgetTester t) async {
  final b = t.renderObject(find.byKey(_boundaryKey)) as RenderRepaintBoundary;
  return (await t.runAsync(() => b.toImage()))!;
}

class _Pixels {
  _Pixels(this.w, this.h, this.data);
  final int w, h;
  final ByteData data;
  int channel(int x, int y, int c) => data.getUint8((y * w + x) * 4 + c);
}

Future<_Pixels> _pixels(WidgetTester t) async {
  final img = await _shot(t);
  final data = (await t.runAsync(
    () => img.toByteData(format: ui.ImageByteFormat.rawRgba),
  ))!;
  return _Pixels(img.width, img.height, data);
}

/// [rect]in dış kenarındaki 4 px'lik bantta, [a] ile [b] arasında SERT
/// değişen (en az bir kanal ≥ 90) piksel sayısı. Temanın α .18 odak
/// yıkaması bu eşiğin altında kalır; yalnız gerçek bir halka/kenar geçer.
int _bandChanged(_Pixels a, _Pixels b, Rect rect) {
  var n = 0;
  final l = rect.left.floor(), r = rect.right.ceil();
  final tp = rect.top.floor(), bt = rect.bottom.ceil();
  for (var y = tp; y < bt; y++) {
    for (var x = l; x < r; x++) {
      if (x < 0 || y < 0 || x >= a.w || y >= a.h) continue;
      final inBand = x < l + 4 || x >= r - 4 || y < tp + 4 || y >= bt - 4;
      if (!inBand) continue;
      for (var c = 0; c < 3; c++) {
        if ((a.channel(x, y, c) - b.channel(x, y, c)).abs() >= 90) {
          n++;
          break;
        }
      }
    }
  }
  return n;
}

// ---------------------------------------------------------------------------
// Ortak sahne araçları
// ---------------------------------------------------------------------------

V1CourseCatalog _catalog() => V1CourseCatalog([
  for (final f
      in Directory('content/v1/gtr').listSync().whereType<File>().toList()
        ..sort((a, b) => a.path.compareTo(b.path)))
    if (f.path.endsWith('.json'))
      V1Lesson.fromJson(jsonDecode(f.readAsStringSync())),
]);

final class _Probe extends AudioEnvironmentProbe {
  const _Probe();
  @override
  Future<AudioEnvironment> read() async => AudioEnvironment.unknown;
}

AudioInputController _audio() => AudioInputController(
  channel: FakeAudioCaptureChannel(),
  requestMicrophonePermission: () async => PermissionStatus.granted,
);

var _setupOpened = 0;
late ContentRepository _repo;
late CueTextResolver _cue;
final _onboardingStore = <InMemoryOnboardingStore>[];
final _stageRig = <Rig05f>[];
final _stageHooks = <Hooks05f>[];

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 6; i++) {
    await t.pump(const Duration(milliseconds: 50));
  }
  await settleLayerLoads(t);
}

// ---------------------------------------------------------------------------
// Yüzeyler
// ---------------------------------------------------------------------------

final _surfaces = <_Surface>[
  _Surface(
    name: 'kök (karşılama)',
    size: const Size(420, 1000),
    pump: (t) async {
      final store = InMemoryOnboardingStore();
      _onboardingStore
        ..clear()
        ..add(store);
      await t.pumpWidget(
        _bounded(
          ContentRepositoryScope(
            repo: _repo,
            cueText: _cue,
            child: MaterialApp(
              theme: ostinatoTheme(),
              builder: ostinatoAppBuilder,
              home: OstinatoHome(
                repo: _repo,
                cueText: _cue,
                store: store,
                alreadyOnboarded: false,
              ),
            ),
          ),
        ),
      );
      await _settle(t);
    },
    stops: () => [find.byKey(const Key('onboarding-primary'))],
  ),
  _Surface(
    name: 'ders listesi',
    pump: (t) async {
      _setupOpened = 0;
      await t.pumpWidget(
        _bounded(
          practiceHost(
            V1PracticeListScreen(
              catalog: Future.value(_catalog()),
              progressFactory: (_) => Mem05f(),
              checksFactory: (_) => Checks05f(),
              setupStore: MemorySetupProfileStore(),
              openSetup: (_) async => _setupOpened++,
              paidFeaturesAvailable: false,
            ),
          ),
        ),
      );
      // The list reads its stores first (a loading spinner animates until
      // then); wait for the loaded list, bounded, before settling.
      await waitFor(
        t,
        find.byKey(const Key('v1-practice-gtr-s1-m01-01')),
        what: 'the practice list to finish loading',
      );
      await t.pumpAndSettle();
    },
    stops: () => [
      find.byType(GlassIconButton),
      find.byKey(const Key('v1-practice-setup')),
      find.ancestor(
        of: find.byKey(const ValueKey('v1-course-unit-gtr-s1-m01')),
        matching: find.byType(ListTile),
      ),
      find.byKey(const Key('v1-practice-gtr-s1-m01-01')),
      find.byKey(const Key('v1-practice-gtr-s1-m01-02')),
    ],
  ),
  _Surface(
    name: 'kurulum sihirbazı',
    pump: (t) async {
      await t.pumpWidget(
        _bounded(
          practiceHost(
            SetupWizardScreen(
              store: MemorySetupProfileStore(),
              audioFactory: _audio,
              environment: const _Probe(),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
    },
    stops: () => [
      find.byType(GlassIconButton),
      find.widgetWithText(FilledButton, 'Ready'),
      find.byKey(const Key('setup-skip')),
    ],
  ),
  _Surface(
    name: 'sahne',
    size: const Size(420, 1800),
    pump: (t) async {
      final rig = Rig05f();
      final hooks = Hooks05f();
      _stageRig
        ..clear()
        ..add(rig);
      _stageHooks
        ..clear()
        ..add(hooks);
      await t.pumpWidget(
        stage05f(rig, catalog05f(), hooks: hooks, wrap: (w) => _bounded(w)),
      );
      for (var i = 0; i < 4; i++) {
        await t.pump();
      }
      await settleStageLoad(t);
    },
    stops: () => [
      _button('Akort et'),
      _button('Yine de devam et'),
      _button('Çal'),
      find.byKey(const Key('stage-handle-other')),
      find.byKey(const Key('stage-handle-path')),
      find.byKey(const Key('stage-handle-setup')),
      find.byKey(const Key('stage-shelf-toggle')),
    ],
  ),
];

Future<void> _boot(WidgetTester t, _Surface s) async {
  await _size(t, s.size);
  await s.pump(t);
}

Future<void> _cleanup(WidgetTester t) async {
  await t.pumpWidget(const SizedBox());
  if (_stageRig.isNotEmpty) {
    await t.runAsync(_stageRig.first.audio.dispose);
    _stageRig.clear();
  }
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    _repo = await ContentRepository.load();
    _cue = await CueTextResolver.load();
  });

  testWidgets('ders odaklıyken modül kartında/başlığında halka yok', (t) async {
    final s = _surfaces[1];
    await _boot(t, s);
    final stops = s.stops();
    final header = stops[2]; // modül başlığı (ListTile)
    final card = find
        .ancestor(of: header, matching: find.byType(GlassCard))
        .first;
    final headerRect = t.getRect(header.first);
    final cardRect = t.getRect(card);
    final base = await _pixels(t);

    // Başlık odaklıyken yalnız başlık halkalı: başlık bandı değişir.
    for (var i = 0; i < 3; i++) {
      await _press(t, _tab);
    }
    await t.pump(const Duration(milliseconds: 400));
    expect(_focusIn(header), isTrue, reason: _where());
    final onHeader = await _pixels(t);
    expect(
      _bandChanged(base, onHeader, headerRect),
      greaterThanOrEqualTo((headerRect.width * 2).floor()),
      reason: 'başlık odaklıyken başlık halkası yok',
    );
    // Başlık odaklıyken kart (tüm dersleri saran) kenarında halka yok:
    // kartın alt bandı (derslerin altı) değişmez.
    final cardBottom = Rect.fromLTRB(
      cardRect.left,
      cardRect.bottom - 8,
      cardRect.right,
      cardRect.bottom,
    );
    expect(
      _bandChanged(base, onHeader, cardBottom),
      lessThan(cardRect.width.floor()),
      reason: 'başlık odaklıyken modülün tamamı halkalı',
    );

    // Ders odaklıyken modül başlığı ve kart kenarında halka yok.
    await _press(t, _tab);
    await t.pump(const Duration(milliseconds: 400));
    expect(_focusIn(stops[3]), isTrue, reason: _where());
    final onLesson = await _pixels(t);
    expect(
      _bandChanged(base, onLesson, headerRect),
      lessThan(headerRect.width.floor()),
      reason: 'ders odaklıyken modül başlığında halka yanıyor',
    );
    expect(
      _bandChanged(base, onLesson, cardBottom),
      lessThan(cardRect.width.floor()),
      reason: 'ders odaklıyken modül kartı halkalı',
    );
    await _cleanup(t);
  });

  for (final s in _surfaces) {
    group(s.name, () {
      testWidgets('Tab odağı beklenen sırada ilerletir', (t) async {
        await _boot(t, s);
        final stops = s.stops();
        for (var i = 0; i < stops.length; i++) {
          await _press(t, _tab);
          expect(
            _focusIn(stops[i]),
            isTrue,
            reason: '${i + 1}. Tab: beklenen durak $i, gerçek: ${_where()}',
          );
        }
        await _cleanup(t);
      });

      testWidgets('Shift+Tab sırayı geri yürür', (t) async {
        await _boot(t, s);
        final stops = s.stops();
        final n = stops.length < 3 ? stops.length : 3;
        for (var i = 0; i < n; i++) {
          await _press(t, _tab);
        }
        for (var i = n - 1; i >= 1; i--) {
          await _press(t, _tab, shift: true);
          expect(
            _focusIn(stops[i - 1]),
            isTrue,
            reason: 'Shift+Tab: durak ${i - 1} beklenirdi, gerçek: ${_where()}',
          );
        }
        // Tek duraklı yüzeyde (kök) yukarıdaki döngü çalışmaz: Shift+Tab
        // odağı düşürmemeli ve (tek durak) aynı durakta kalmalı/sarmalı.
        if (stops.length == 1) {
          expect(_focusIn(stops[0]), isTrue, reason: 'ilk Tab: ${_where()}');
          await _press(t, _tab, shift: true);
          expect(
            FocusManager.instance.primaryFocus,
            isNotNull,
            reason: 'Shift+Tab odağı yüzeyden düşürdü',
          );
          expect(
            _focusIn(stops[0]),
            isTrue,
            reason: 'Shift+Tab: tek durakta kalınmalı, gerçek: ${_where()}',
          );
        }
        await _cleanup(t);
      });

      testWidgets('odaklı denetim görünür halka çizer (piksel)', (t) async {
        await _boot(t, s);
        final stops = s.stops();
        for (var i = 0; i < stops.length; i++) {
          final rect = t.getRect(stops[i].first);
          final before = await _pixels(t);
          await _press(t, _tab);
          await t.pump(const Duration(milliseconds: 400));
          expect(_focusIn(stops[i]), isTrue, reason: 'durak $i: ${_where()}');
          final after = await _pixels(t);
          final changed = _bandChanged(before, after, rect);
          expect(
            changed,
            greaterThanOrEqualTo((rect.width * 2).floor()),
            reason:
                'durak $i odak alınca kenarında görünür halka yok '
                '($changed sert değişen piksel, genişlik ${rect.width})',
          );
        }
        await _cleanup(t);
      });

      testWidgets('odak tuzağı yok: Tab tüm durakları dolaşıp başa döner', (
        t,
      ) async {
        await _boot(t, s);
        final stops = s.stops();
        final seen = <String>{};
        var wrapped = false;
        for (var i = 0; i < 1500 && !wrapped; i++) {
          final before = FocusManager.instance.primaryFocus;
          await _press(t, _tab);
          final now = FocusManager.instance.primaryFocus;
          expect(now, isNotNull, reason: 'Tab odağı yüzeyden düşürdü');
          if (stops.length > 1) {
            expect(
              now,
              isNot(same(before)),
              reason: 'Tab $i: odak aynı öğede takıldı (${_where()})',
            );
          }
          // Tembel listede düğüm nesneleri yeniden kurulur; öğe kimliği için
          // denetimin türü + metinleri kullanılır (her satırın başlığı tekil).
          final id = _where();
          if (!seen.add(id)) wrapped = true;
        }
        expect(wrapped, isTrue, reason: '1500 Tab içinde başa dönülmedi');
        expect(
          seen.length,
          greaterThanOrEqualTo(stops.length),
          reason: 'döngü tüm beklenen durakları kapsamalı',
        );
        await _cleanup(t);
      });
    });
  }

  group('Enter ve Space odaklı denetimi etkinleştirir', () {
    for (final key in [LogicalKeyboardKey.enter, LogicalKeyboardKey.space]) {
      final label = key.keyLabel.isEmpty ? key.debugName : key.keyLabel;
      testWidgets('ders listesi: kurulum satırı ($label)', (t) async {
        final s = _surfaces[1];
        await _boot(t, s);
        await _press(t, _tab);
        await _press(t, _tab);
        expect(_focusIn(find.byKey(const Key('v1-practice-setup'))), isTrue);
        await _press(t, key);
        await _settle(t);
        expect(_setupOpened, 1);
        await _cleanup(t);
      });

      testWidgets('sihirbaz: Atla adımı ilerletir ($label)', (t) async {
        final s = _surfaces[2];
        await _boot(t, s);
        expect(find.text('Step 1 of 4 · Placement'), findsOneWidget);
        for (var i = 0; i < 3; i++) {
          await _press(t, _tab);
        }
        expect(_focusIn(find.byKey(const Key('setup-skip'))), isTrue);
        await _press(t, key);
        await t.pumpAndSettle();
        expect(find.textContaining('Step 2 of 4'), findsOneWidget);
        await _cleanup(t);
      });

      testWidgets('sahne: Ayar tutamacı geri çağrıyı tetikler ($label)', (
        t,
      ) async {
        final s = _surfaces[3];
        await _boot(t, s);
        for (var i = 0; i < 6; i++) {
          await _press(t, _tab);
        }
        expect(_focusIn(find.byKey(const Key('stage-handle-setup'))), isTrue);
        await _press(t, key);
        await _settle(t);
        expect(find.byKey(const Key('stage-layer-close')), findsOneWidget);
        await _cleanup(t);
      });

      testWidgets('kök: karşılama düğmesi tamamlar ($label)', (t) async {
        final s = _surfaces[0];
        await _boot(t, s);
        await _press(t, _tab);
        expect(_focusIn(find.byKey(const Key('onboarding-primary'))), isTrue);
        await _press(t, key);
        await _settle(t);
        expect(_onboardingStore.first.markCalls, 1);
        await skipFirstMinutes(t);
        await settleStageRoot(t);
        await _cleanup(t);
      });
    }
  });

  group('modül başlığı: açık/kapalı semantiği ve azaltılmış hareket', () {
    final title = find.byKey(const ValueKey('v1-course-unit-gtr-s1-m01'));
    final lesson = find.byKey(const Key('v1-practice-gtr-s1-m01-01'));

    testWidgets('ekran okuyucu expanded durumunu duyurur', (t) async {
      final handle = t.ensureSemantics();
      final s = _surfaces[1];
      await _boot(t, s);
      final startsOpen = lesson.evaluate().isNotEmpty;
      expect(
        t.getSemantics(title).flagsCollection.isExpanded.toBoolOrNull(),
        startsOpen,
      );
      await t.tap(title);
      await t.pumpAndSettle();
      expect(lesson.evaluate().isNotEmpty, !startsOpen);
      expect(
        t.getSemantics(title).flagsCollection.isExpanded.toBoolOrNull(),
        !startsOpen,
      );
      await t.tap(title);
      await t.pumpAndSettle();
      expect(
        t.getSemantics(title).flagsCollection.isExpanded.toBoolOrNull(),
        startsOpen,
      );
      await _cleanup(t);
      handle.dispose();
    });

    testWidgets(
      'kapatılan sıradaki-ders modülü yeniden kurulunca kapalı kalır',
      (t) async {
        await _size(t, const Size(420, 1000));
        final show = ValueNotifier<bool>(true);
        addTearDown(show.dispose);
        await t.pumpWidget(
          practiceHost(
            ValueListenableBuilder<bool>(
              valueListenable: show,
              builder: (_, on, _) => on
                  ? V1PracticeListScreen(
                      catalog: Future.value(_catalog()),
                      progressFactory: (_) => Mem05f(),
                      checksFactory: (_) => Checks05f(),
                      setupStore: MemorySetupProfileStore(),
                      openSetup: (_) async {},
                      paidFeaturesAvailable: false,
                    )
                  : const SizedBox(),
            ),
          ),
        );
        await waitFor(t, title, what: 'the practice list to finish loading');
        await t.pumpAndSettle();
        expect(
          lesson,
          findsOneWidget,
          reason: 'sıradaki ders modülü açık başlar',
        );
        await t.tap(title);
        await t.pumpAndSettle();
        expect(lesson, findsNothing);
        // Listeyi ağaçtan düşür (aynı PageStorage altında), sonra yeniden kur.
        show.value = false;
        await t.pumpAndSettle();
        expect(title, findsNothing, reason: 'başlık ağaçtan düşmüş olmalı');
        show.value = true;
        await t.pump();
        await waitFor(
          t,
          title,
          what: 'the rebuilt practice list to finish loading',
        );
        await t.pumpAndSettle();
        expect(title, findsOneWidget);
        expect(
          lesson,
          findsNothing,
          reason: 'kullanıcının kapatma seçimi korunur',
        );
        await _cleanup(t);
      },
    );

    testWidgets('disableAnimations: ok tek karede son açıda', (t) async {
      t.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
      final s = _surfaces[1];
      await _boot(t, s);
      final arrow = find.descendant(
        of: find.ancestor(of: title, matching: find.byType(ListTile)),
        matching: find.byType(RotationTransition),
      );
      double turns() => t.widget<RotationTransition>(arrow).turns.value;
      final before = turns();
      await t.tap(title);
      await t.pump();
      expect(turns(), before == 0.5 ? 0.0 : 0.5);
      await _cleanup(t);
    });
  });
}
