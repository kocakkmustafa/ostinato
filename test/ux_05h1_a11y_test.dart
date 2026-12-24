// OST-UX-05h1 (W) — Sahne erisilebilirligi (yeni ozellik yok).
//   A) bildirimler tek anlamsal dugum + liveRegion
//   B) guvenlik satiri sahnede ilk ekranda (raf acik, 360x640, yazi 1.3)
//   C) tek dugum / tek etiket; etiketsiz scrim anlamsal dugum degil
//   D) 14 dilde 360x640 + yazi 1.3 sahne ilk ekrani gorsel tasma yok
// Beklenen metinler LITERAL (kataloglardan turetilmez).
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/account_connection.dart';
import 'package:ostinato/app/app_locale.dart';
import 'package:ostinato/app/app_translation_catalog.dart';
import 'package:ostinato/app/audio/audio_input_controller.dart';
import 'package:ostinato/app/design/ostinato_theme.dart';
import 'package:ostinato/app/practice/loop/practice_progress_store.dart';
import 'package:ostinato/app/practice/loop/v1_course_catalog.dart';
import 'package:ostinato/app/course_access.dart';
import 'package:ostinato/app/curriculum/v1_lesson.dart';
import 'package:ostinato/app/practice/loop/practice_loop_screen.dart';
import 'package:ostinato/app/practice/loop/practice_outcome.dart';
import 'package:ostinato/app/practice/setup/setup_profile_store.dart';
import 'package:ostinato/app/stage/ghost_store.dart';
import 'package:ostinato/app/stage/listening_off_store.dart';
import 'package:ostinato/app/stage/stage_home_screen.dart';
import 'package:permission_handler/permission_handler.dart';

import 'support/localized_widget_ready.dart';
import 'support/overflow_rig.dart' show loadRealFonts;
import 'support/practice_host.dart';
import 'support/slow_disk.dart';
import 'support/ux_05f_rig.dart';

const _notCompleted = 'Tur tamamlanmadı: ölçülmedi, geçiş kaydedilmedi.';
const _unverified = 'Üyelik şu an doğrulanamadı. Çal\'a dokunup tekrar dene.';
const _listeningOff = 'Dinleme kapalı';
const _safetyStart = 'Ağrı, uyuşma ya da karıncalanmada dur.';
const _close = 'Kapat';
const _minBody = 96.0;
const _minBodyTight = 16.0; // yatay ve 320x568 (olculen ~22-36): sinirli

/// The safety line: the only Text under the Column that also holds Play
/// (language independent; the practice copy has no catalog entry in every
/// language).
Finder get _safety => find.descendant(
  of: find
      .ancestor(
        of: find.byKey(const Key('practice-start')),
        matching: find.byType(Column),
      )
      .at(1),
  matching: find.byKey(const Key('practice-safety-line')),
);

const _tags = <String>[
  'ar',
  'de',
  'en',
  'es-419',
  'fr',
  'hi',
  'id',
  'it',
  'ja',
  'ko',
  'pl',
  'pt-BR',
  'tr',
  'zh-Hans',
];

final class _Seeded implements V1PracticeProgress {
  _Seeded([Map<String, V1PracticeRecord>? r]) : records = {...?r};
  final Map<String, V1PracticeRecord> records;
  @override
  Future<Map<String, V1PracticeRecord>> load() async {
    await slowDisk();
    return Map.of(records);
  }

  @override
  Future<V1PracticeRecord> recordRun(
    String id,
    PracticeRunSummary s, {
    DateTime? at,
  }) async => records[id] = (records[id] ?? V1PracticeRecord(lessonId: id))
      .withRun(s, DateTime.utc(2026, 11, 1));
}

Map<String, V1PracticeRecord> _level1Done(V1CourseCatalog catalog) {
  final firstPaid = catalog.lessons.firstWhere(
    (l) =>
        l.availability == V1LessonAvailability.measured &&
        !isFreeV1Lesson(l.id, paidFeaturesAvailable: true),
  );
  final upTo = catalog.lessons.indexOf(firstPaid);
  return {
    for (final l in catalog.lessons.take(upTo))
      l.id: V1PracticeRecord(
        lessonId: l.id,
        runs: 1,
        passedAt: DateTime.utc(2026, 11, 1),
        passedBpm: 50,
        completedAt: DateTime.utc(2026, 11, 1),
        completedBpm: 60,
      ),
  };
}

Future<void> _boot(
  WidgetTester t,
  Rig05f rig,
  V1CourseCatalog catalog, {
  String tag = 'tr',
  double scale = 1.3,
  Size size = const Size(360, 640),
  V1PracticeProgress? progress,
  bool paid = false,
  PermissionStatus mic = PermissionStatus.denied,
  Future<bool> Function(BuildContext)? guard,
}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  await t.pumpWidget(
    MaterialApp(
      theme: ostinatoTheme(),
      locale: localeForLanguageTag(tag),
      supportedLocales: appSupportedLocales,
      localizationsDelegates: appLocalizationsDelegates,
      builder: (c, child) => MediaQuery(
        data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      home: _scope(
        guard,
        StageHomeScreen(
          catalog: catalog,
          progressFactory: (_) => progress ?? Mem05f(),
          checksFactory: (_) => Checks05f(),
          controllerFactory: rig.factory,
          seed: 1,
          paidFeaturesAvailable: paid,
          paidAccessCheck: () async => true,
          setupStore: MemorySetupProfileStore(),
          listeningOffStore: MemoryListeningOffStore(),
          ghostStore: MemoryGhostStore(),
          micStatus: () async => mic,
          weeklyGoalLoader: () async => null,
          appSettingsOpener: () async => true,
          setupOpener: (_) async {},
          settingsOpener: (_) async {},
          accountOpener: (_) async {},
          tunerOpener: (_) async {},
          earScreenBuilder: (_) => const Scaffold(body: Text('ear-screen')),
        ),
      ),
    ),
  );
  await waitForLocalizedFixture(
    t,
    languageTag: tag,
    anchor: find.byType(StageHomeScreen),
    reason: tag,
  );
  for (var i = 0; i < 6; i++) {
    await t.pump();
  }
}

Widget _scope(Future<bool> Function(BuildContext)? guard, Widget child) =>
    guard == null
    ? child
    : AccountScope(
        currentUserId: 'u1',
        connection: AccountConnection(
          userId: ValueNotifier<String?>('u1'),
          pageBuilder: (_) => const SizedBox(),
          hasPaidAccess: () async => true,
          requirePaidAccess: guard,
        ),
        child: child,
      );

Future<void> _settle(WidgetTester t) async {
  await t.pump();
  await t.pump(const Duration(milliseconds: 500));
  await settleLayerLoads(t);
}

Future<void> _toggleShelf(WidgetTester t) async {
  await t.tap(find.byKey(const Key('stage-shelf-toggle')));
  await _settle(t);
}

Future<void> _openHelp(WidgetTester t) async {
  await t.ensureVisible(find.byKey(const Key('stage-help-row')));
  await t.pump();
  await t.tap(find.byKey(const Key('stage-help-row')));
  await _settle(t);
}

Future<void> _openSetup(WidgetTester t) async {
  await t.tap(find.byKey(const Key('stage-handle-setup')));
  await _settle(t);
}

Future<void> _play(WidgetTester t) async {
  await t.tap(find.byKey(const Key('practice-start')));
  await t.pump();
  await t.pump();
  await t.pump(const Duration(milliseconds: 50));
}

/// Every node under the semantics root (merged data).
List<SemanticsNode> _allNodes(WidgetTester t) {
  final out = <SemanticsNode>[];
  void walk(SemanticsNode n) {
    out.add(n);
    n.visitChildren((c) {
      walk(c);
      return true;
    });
  }

  // ignore: deprecated_member_use
  walk(t.binding.pipelineOwner.semanticsOwner!.rootSemanticsNode!);
  return out;
}

bool _hidden(SemanticsNode n) => n.flagsCollection.isHidden;

List<SemanticsNode> _withLabel(WidgetTester t, Pattern p) => [
  for (final n in _allNodes(t))
    if (!_hidden(n) && (n.label == p || (p is RegExp && n.label.contains(p))))
      n,
];

/// The safety line is VISIBLE: inside the screen and inside the viewport of
/// the fixed area that holds it (not clipped by it), and above Play.
void _expectSafetyVisible(WidgetTester t, String why, Size size) {
  final play = t.getRect(find.byKey(const Key('practice-start')));
  final line = t.getRect(_safety);
  final viewport = t.getRect(
    find
        .ancestor(of: _safety, matching: find.byType(SingleChildScrollView))
        .first,
  );
  expect(line.top, greaterThanOrEqualTo(0), reason: '$why: satir ekran ustu');
  expect(
    line.bottom,
    lessThanOrEqualTo(size.height),
    reason: '$why: satir ekran alti',
  );
  expect(
    line.top,
    greaterThanOrEqualTo(viewport.top - 0.5),
    reason: '$why: satir kirpilmamis (ust)',
  );
  expect(
    line.bottom,
    lessThanOrEqualTo(viewport.bottom + 0.5),
    reason: '$why: satir kirpilmamis (alt)',
  );
  expect(line.bottom, lessThanOrEqualTo(play.top), reason: '$why: cakisma');
}

void _expectPlayAndSafety(WidgetTester t, String why) {
  final play = t.getRect(find.byKey(const Key('practice-start')));
  expect(play.bottom, lessThanOrEqualTo(640), reason: '$why: Cal ekran icinde');
  expect(play.top, greaterThanOrEqualTo(0), reason: why);
  _expectSafetyVisible(t, why, const Size(360, 640));
}

/// No word of the three buttons under the lesson goes on in a second line.
void _expectWholeWords(WidgetTester t, String why) {
  final texts = t.renderObjectList<RenderParagraph>(
    find.descendant(
      of: find.byKey(const Key('stage-handles')),
      matching: find.byType(RichText),
    ),
  );
  expect(texts, hasLength(3), reason: why);
  for (final text in texts) {
    final label = text.text.toPlainText();
    for (final word in RegExp(r'\S+').allMatches(label)) {
      final lines = text
          .getBoxesForSelection(
            TextSelection(baseOffset: word.start, extentOffset: word.end),
          )
          .map((box) => box.top.round())
          .toSet();
      expect(lines, hasLength(1), reason: '$why: "${word[0]}" is broken');
    }
  }
}

void main() {
  late final catalog = catalog05f();
  setUpAll(prepareRootTranslations);
  setUp(resetAudioCaptureCoordinatorForTest);

  group('A) bildirimler: tek dugum + liveRegion', () {
    testWidgets('A1 kosu tamamlanmadi', (t) async {
      final handle = t.ensureSemantics();
      final rig = Rig05f(permission: PermissionStatus.granted);
      await _boot(t, rig, catalog, mic: PermissionStatus.granted);
      await _play(t);
      await t.binding.handlePopRoute();
      await t.pump();
      await t.pump();
      // kardes: bildirim gorunur
      expect(find.text(_notCompleted), findsOneWidget);
      final key = find.byKey(const Key('stage-run-not-completed'));
      expect(key, findsOneWidget);
      final nodes = _withLabel(t, _notCompleted);
      expect(nodes, hasLength(1), reason: 'tek okunan dugum');
      expect(nodes.single.label, _notCompleted, reason: 'etiket bir kez');
      expect(nodes.single.flagsCollection.isLiveRegion, isTrue);
      handle.dispose();
      await dispose05f(t, rig);
    });

    testWidgets('A2 uyelik dogrulanamadi', (t) async {
      final handle = t.ensureSemantics();
      final rig = Rig05f(permission: PermissionStatus.granted);
      await _boot(
        t,
        rig,
        catalog,
        mic: PermissionStatus.granted,
        progress: _Seeded(_level1Done(catalog)),
        paid: true,
        guard: (_) async => throw StateError('boom'),
      );
      await _play(t);
      await t.pump();
      expect(find.text(_unverified), findsOneWidget);
      final nodes = _withLabel(t, _unverified);
      expect(nodes, hasLength(1));
      expect(nodes.single.label, _unverified);
      expect(nodes.single.flagsCollection.isLiveRegion, isTrue);
      handle.dispose();
      await dispose05f(t, rig);
    });

    testWidgets('A3 Dinleme kapali bandi', (t) async {
      final handle = t.ensureSemantics();
      final rig = Rig05f(permission: PermissionStatus.denied);
      await _boot(t, rig, catalog);
      await _play(t);
      expect(find.byKey(const Key('stage-listening-off')), findsOneWidget);
      // bant: baslik + neden + (Ayarlara git, Gizle) dugumleri; baslik
      // etiketli dugum canli bolge ve tek.
      final nodes = _withLabel(t, RegExp('^$_listeningOff'));
      expect(nodes, hasLength(1), reason: 'baslik tek dugum');
      expect(nodes.single.flagsCollection.isLiveRegion, isTrue);
      handle.dispose();
      await dispose05f(t, rig);
    });
  });

  group('B) guvenlik satiri sahnede ilk ekranda', () {
    for (final shelf in [false, true]) {
      testWidgets('B1 360x640 yazi 1.3 raf ${shelf ? 'acik' : 'kapali'}', (
        t,
      ) async {
        final rig = Rig05f(permission: PermissionStatus.granted);
        await _boot(t, rig, catalog, mic: PermissionStatus.granted);
        if (shelf) await _toggleShelf(t);
        final line = find.textContaining(_safetyStart);
        final play = find.byKey(const Key('practice-start'));
        expect(play, findsOneWidget, reason: 'kardes: Cal var');
        expect(line, findsOneWidget);
        final r = t.getRect(line);
        final p = t.getRect(play);
        expect(r.top, greaterThanOrEqualTo(0));
        expect(r.bottom, lessThanOrEqualTo(640), reason: 'ekran icinde');
        expect(
          r.bottom,
          lessThanOrEqualTo(p.top),
          reason: 'Cal ile cakismaz, Cal ustunde',
        );
        // kaydirmadan gorunur: ust Scrollable'da kaydirilacak yer yok
        final sc = find.ancestor(of: line, matching: find.byType(Scrollable));
        for (final e in sc.evaluate()) {
          final st = (e as StatefulElement).state as ScrollableState;
          expect(st.position.maxScrollExtent, 0, reason: 'kaydirma gerekmez');
        }
        await dispose05f(t, rig);
      });
    }
  });

  group('B2) stageMode:false duzeni degismez', () {
    testWidgets('satir hala kaydirilan govdede (Cal ile birlikte)', (t) async {
      final rig = Rig05f(permission: PermissionStatus.granted);
      final lesson = V1Lesson.fromJson(
        jsonDecode(
          File('content/v1/gtr/gtr-s1-m02-02.json').readAsStringSync(),
        ),
      );
      await boot05f(
        t,
        practiceHost(
          locale: 'tr',
          PracticeLoopScreen(
            lesson: lesson,
            progress: Mem05f(),
            seed: 1,
            controllerFactory: rig.factory,
          ),
        ),
        size: const Size(360, 640),
      );
      final line = find.textContaining(_safetyStart);
      final play = find.byKey(const Key('practice-start'));
      expect(play, findsOneWidget, reason: 'kardes: Cal var');
      expect(line, findsOneWidget);
      // ikisi de ayni kaydirilan govdenin icinde (sabit alan yok)
      final lineScroll = find.ancestor(
        of: line,
        matching: find.byType(SingleChildScrollView),
      );
      final playScroll = find.ancestor(
        of: play,
        matching: find.byType(SingleChildScrollView),
      );
      expect(lineScroll, findsOneWidget);
      expect(playScroll, findsOneWidget);
      expect(
        t.widget<SingleChildScrollView>(lineScroll),
        same(t.widget<SingleChildScrollView>(playScroll)),
      );
      // satir Cal'in ALTINDA (govde sirasi)
      expect(t.getTopLeft(line).dy, greaterThan(t.getTopLeft(play).dy));
      // stageMode:false: govde kendi (birincil) denetleyicisini kullanir
      expect(t.widget<SingleChildScrollView>(lineScroll).controller, isNull);
      await dispose05f(t, rig);
    });
  });

  group('C) tek dugum / tek etiket', () {
    testWidgets('C1 Araclar dugmesi tek isButton', (t) async {
      final handle = t.ensureSemantics();
      final rig = Rig05f(permission: PermissionStatus.granted);
      await _boot(t, rig, catalog, mic: PermissionStatus.granted);
      final nodes = _withLabel(t, 'Araçlar');
      expect(nodes, hasLength(1));
      expect(nodes.single.flagsCollection.isButton, isTrue);
      expect(nodes.single.label, 'Araçlar', reason: 'etiket bir kez');
      handle.dispose();
      await dispose05f(t, rig);
    });

    testWidgets('C2 Yardim satiri + seviye dugmeleri tek isButton', (t) async {
      final handle = t.ensureSemantics();
      final rig = Rig05f(permission: PermissionStatus.granted);
      await _boot(t, rig, catalog, mic: PermissionStatus.granted);
      await _toggleShelf(t);
      await t.ensureVisible(find.byKey(const Key('stage-help-row')));
      await t.pump();
      final helpNodes = _withLabel(t, 'Yardım');
      expect(helpNodes.where((n) => n.flagsCollection.isButton), hasLength(1));
      await _openHelp(t);
      for (final l in ['learn', 'reinforce', 'recall', 'independent']) {
        final k = find.byKey(Key('ghost-level-$l'));
        expect(k, findsOneWidget, reason: l);
        await t.ensureVisible(k);
        await t.pump();
        final n = t.getSemantics(k);
        expect(n.flagsCollection.isButton, isTrue, reason: l);
        expect(n.label.isNotEmpty, isTrue, reason: l);
        // ayni etiketli baska dugum yok
        final same = _withLabel(t, n.label);
        expect(same, hasLength(1), reason: '$l: ${n.label}');
      }
      handle.dispose();
      await dispose05f(t, rig);
    });

    testWidgets('C3 Cihaz katmani satirlari tek dugum; ipucu ayri degil', (
      t,
    ) async {
      final handle = t.ensureSemantics();
      final rig = Rig05f(permission: PermissionStatus.denied);
      await _boot(t, rig, catalog);
      await _openSetup(t);
      expect(find.byKey(const Key('stage-device-settings')), findsOneWidget);
      for (final label in ['Gecikme kalibrasyonu', 'Ayarlar']) {
        final nodes = _withLabel(t, label);
        expect(nodes, hasLength(1), reason: label);
        expect(nodes.single.flagsCollection.isButton, isTrue, reason: label);
      }
      // izin yok satiri: etiket + ipucu tek dugum; "Ayarlara git" ayrica
      // okunmaz (yalniz bu dugumun icinde).
      final mic = _withLabel(t, 'Mikrofon: izin yok, Ayarlara git');
      expect(mic, hasLength(1));
      expect(mic.single.flagsCollection.isButton, isTrue);
      expect(
        _withLabel(t, 'Ayarlara git').where((n) => n != mic.single),
        isEmpty,
        reason: 'ipucu ayri okunmaz',
      );
      handle.dispose();
      await dispose05f(t, rig);
    });

    for (final (layer, handle, kardes, rowKey)
        in <(String, String, String, String)>[
          (
            'Cihaz',
            'stage-handle-setup',
            'stage-device-layer',
            'stage-device-settings',
          ),
          (
            'Yol',
            'stage-handle-path',
            'stage-path-scroll',
            'stage-path-scroll',
          ),
          // OST-097 (karar 9): ortak gorunur Kapat ucuncu katmanda da.
          (
            'Baska calis',
            'stage-handle-other',
            'stage-other-scroll',
            'stage-other-scroll',
          ),
        ]) {
      // ESKI beklenti (OST-UX-05h1): "tek Kapat dugumu" = gorunmez scrim
      // alaninin Semantics dugumu (yalniz Cihaz ve Yol katmani).
      // YENI beklenti (OST-097, karar 9): her katmanda (Cihaz, Yol, Baska
      // calis) TAM BIR erisilebilir Kapat dugumu (sayi olcutu ayni) ve o
      // dugum GORUNUR 48x48 dugme (`stage-layer-close`); scrim dugumu yok.
      testWidgets('C4 Kapat: $layer katmani tek erisilebilir, gorunur Kapat', (
        t,
      ) async {
        final sem = t.ensureSemantics();
        final rig = Rig05f(permission: PermissionStatus.denied);
        await _boot(t, rig, catalog);
        // katman kapali: Kapat dugumu yok (kardes: Araclar dugmesi var)
        expect(_withLabel(t, 'Araçlar'), hasLength(1));
        expect(_withLabel(t, _close), isEmpty, reason: 'katman kapaliyken yok');
        await t.tap(find.byKey(Key(handle)));
        await _settle(t);
        await _settle(t);
        expect(find.byKey(Key(kardes)), findsOneWidget, reason: layer);
        final nodes = _withLabel(t, _close);
        expect(nodes, hasLength(1), reason: '$layer: tek Kapat dugumu');
        final n = nodes.single;
        expect(n.flagsCollection.isButton, isTrue);
        // OST-097: o tek dugum gorunur Kapat dugmesidir (eskiden gorunmez
        // scrim): anahtar ayni dugumu verir, >= 48x48, ekranin icinde.
        final visibleClose = find.byKey(const Key('stage-layer-close'));
        expect(visibleClose, findsOneWidget, reason: '$layer: gorunur Kapat');
        expect(t.getSemantics(visibleClose).id, n.id, reason: '$layer: ayni');
        expect(t.getSize(visibleClose).width, greaterThanOrEqualTo(48));
        expect(t.getSize(visibleClose).height, greaterThanOrEqualTo(48));
        expect(
          (Offset.zero & const Size(360, 640)).contains(
            t.getCenter(visibleClose),
          ),
          isTrue,
          reason: '$layer: ekranda',
        );
        final d = n.getSemanticsData();
        expect(d.hasAction(SemanticsAction.tap), isTrue);
        expect(d.hasAction(SemanticsAction.dismiss), isTrue);
        // etiketsiz tap dugumu yok
        expect([
          for (final x in _allNodes(t))
            if (!x.flagsCollection.isHidden &&
                x.getSemanticsData().hasAction(SemanticsAction.tap) &&
                x.label.isEmpty &&
                x.value.isEmpty &&
                x.hint.isEmpty)
              x,
        ], isEmpty);
        // eylemle tetikle: katman kapanir, Kapat dugumu gider
        for (final action in [SemanticsAction.tap, SemanticsAction.dismiss]) {
          if (find.byKey(Key(kardes)).evaluate().isEmpty) {
            await t.tap(find.byKey(Key(handle)));
            await _settle(t);
          }
          final cur = _withLabel(t, _close).single;
          // ignore: deprecated_member_use
          t.binding.pipelineOwner.semanticsOwner!.performAction(cur.id, action);
          await _settle(t);
          expect(
            find.byKey(Key(kardes)),
            findsNothing,
            reason: '$layer $action',
          );
          expect(_withLabel(t, _close), isEmpty);
        }
        // K1: katman icindeki bir satirin atasi `dismiss` eylemi tasir
        // (Kapat dugumunden ayri) ve eylem katmani kapatir.
        if (find.byKey(Key(kardes)).evaluate().isEmpty) {
          await t.tap(find.byKey(Key(handle)));
          await _settle(t);
          await _settle(t);
        }
        final row = t.getSemantics(find.byKey(Key(rowKey)));
        SemanticsNode? up = row;
        SemanticsNode? dismissNode;
        while (up != null) {
          if (up.getSemanticsData().hasAction(SemanticsAction.dismiss)) {
            dismissNode = up;
            break;
          }
          up = up.parent;
        }
        expect(dismissNode, isNotNull, reason: '$layer: atada dismiss');
        expect(
          dismissNode!.label,
          isNot(_close),
          reason: '$layer: ata Kapat dugumu degil (kardes degil, ata)',
        );
        // ignore: deprecated_member_use
        t.binding.pipelineOwner.semanticsOwner!.performAction(
          dismissNode.id,
          SemanticsAction.dismiss,
        );
        await _settle(t);
        expect(find.byKey(Key(kardes)), findsNothing, reason: '$layer ata');
        sem.dispose();
        await dispose05f(t, rig);
      });
    }
  });

  group('E) sikisik duzen: Dinleme kapali + hata iletisi + raf acik', () {
    const sizes = <(String, Size)>[
      ('320x568', Size(320, 568)),
      ('360x640', Size(360, 640)),
      ('412x915', Size(412, 915)),
      ('yatay 640x360', Size(640, 360)),
    ];
    for (final (name, size) in sizes) {
      for (final shelf in [false, true]) {
        testWidgets('E $name raf ${shelf ? 'acik' : 'kapali'}', (t) async {
          final rig = Rig05f(permission: PermissionStatus.denied);
          await _boot(t, rig, catalog, size: size);
          await _play(t);
          expect(find.byKey(const Key('stage-listening-off')), findsOneWidget);
          expect(
            find.textContaining('Mikrofon erişimi kapalı'),
            findsOneWidget,
          );
          if (shelf) await _toggleShelf(t);
          expect(t.takeException(), isNull, reason: name);
          final play = t.getRect(find.byKey(const Key('practice-start')));
          expect(
            (Offset.zero & size).contains(play.topLeft) &&
                (Offset.zero & size).contains(play.bottomRight),
            isTrue,
            reason: '$name: Cal tamamen ekran icinde $play',
          );
          if (size.width > size.height || size.width < 330) {
            // yatay ve 320x568: bant+hata+Cal birlikteyken satir tam sigmaz
            // (kaydirilabilir); Cal tam gorunur, cakisma yok
            final l = t.getRect(_safety);
            expect(l.bottom <= play.top, isTrue, reason: '$name: cakisma');
          } else {
            _expectSafetyVisible(t, name, size);
          }
          final body = t.getRect(
            find
                .descendant(
                  of: find.byKey(const Key('stage-practice-slot')),
                  matching: find.byType(SingleChildScrollView),
                )
                .first,
          );
          expect(
            body.height,
            greaterThanOrEqualTo(
              size.width > size.height || size.width < 330
                  ? _minBodyTight
                  : _minBody,
            ),
            reason: '$name: govde gorunur yuksekligi',
          );
          await dispose05f(t, rig);
        });
      }
    }
  });

  group('D) 14 dilde 360x640 + 1.3 sahne ilk ekrani', () {
    for (final tag in _tags) {
      testWidgets('D $tag', (t) async {
        final rig = Rig05f(permission: PermissionStatus.denied);
        await _boot(t, rig, catalog, tag: tag);
        expect(find.byKey(const Key('stage-play-pending')), findsNothing);
        expect(t.takeException(), isNull, reason: '$tag raf kapali');
        _expectPlayAndSafety(t, '$tag raf kapali');
        await _toggleShelf(t);
        expect(t.takeException(), isNull, reason: '$tag raf acik');
        _expectPlayAndSafety(t, '$tag raf acik');
        await _openHelp(t);
        expect(find.byKey(const Key('ghost-help-surface')), findsOneWidget);
        expect(t.takeException(), isNull, reason: '$tag Yardim yuzeyi');
        await _toggleShelf(t);
        await _play(t);
        expect(find.byKey(const Key('stage-listening-off')), findsOneWidget);
        expect(t.takeException(), isNull, reason: '$tag Dinleme kapali bandi');
        await _toggleShelf(t);
        expect(t.takeException(), isNull, reason: '$tag bant + raf acik');
        await _toggleShelf(t);
        await _openSetup(t);
        expect(find.byKey(const Key('stage-device-settings')), findsOneWidget);
        expect(t.takeException(), isNull, reason: '$tag Ayar/Cihaz katmani');
        await dispose05f(t, rig);
      });
    }
  });

  group('F) hata iletisi gövde kaydırılmışken de görünür ve okunur', () {
    // O2-116: with the shipped fonts, as on a phone. In the square test font the
    // word "Kurulum" breaks the button row, which no phone does. A row that is
    // really too narrow is found by _expectWholeWords. Last group: the fonts
    // stay loaded for the rest of the file.
    setUpAll(loadRealFonts);
    for (final (name, size) in const <(String, Size)>[
      ('360x640', Size(360, 640)),
      ('320x568', Size(320, 568)),
    ]) {
      for (final permission in [true, false]) {
        testWidgets(
          'F $name ${permission ? 'izin hatasi' : 'Mikrofon durdu'}',
          (t) async {
            final sem = t.ensureSemantics();
            final rig = Rig05f(
              permission: permission
                  ? PermissionStatus.denied
                  : PermissionStatus.granted,
            );
            if (!permission) rig.rates.clear();
            await _boot(
              t,
              rig,
              catalog,
              size: size,
              mic: permission
                  ? PermissionStatus.denied
                  : PermissionStatus.granted,
            );
            final body = find
                .descendant(
                  of: find.byKey(const Key('stage-practice-slot')),
                  matching: find.byType(SingleChildScrollView),
                )
                .first;
            final scrollable = t.state<ScrollableState>(
              find
                  .descendant(of: body, matching: find.byType(Scrollable))
                  .first,
            );
            _expectWholeWords(t, name);
            // kardes: govde kaydirilabilir, asagi kaydir
            expect(scrollable.position.maxScrollExtent, greaterThan(0));
            scrollable.position.jumpTo(scrollable.position.maxScrollExtent);
            await t.pump();
            expect(scrollable.position.pixels, greaterThan(0));
            await _play(t);
            await _settle(t);
            final msg = find.byKey(const Key('practice-failure'));
            expect(msg, findsOneWidget);
            final r = t.getRect(msg);
            final vp = t.getRect(body);
            expect(
              r.top,
              greaterThanOrEqualTo(vp.top - 0.5),
              reason: '$name ust',
            );
            if (size.width < 330) {
              // 320x568: govde ~35 px; iletinin BASLANGICI pencerede, kalani
              // kaydirilir (belgede yazili sinir)
              expect(r.top, lessThan(vp.bottom), reason: '$name baslangic');
            } else {
              expect(
                r.bottom,
                lessThanOrEqualTo(vp.bottom + 0.5),
                reason: '$name alt',
              );
            }
            expect(scrollable.position.pixels, 0, reason: 'govde basa kaydi');
            // tek dugumlu canli bolge, etiket bir kez
            final node = t.getSemantics(msg);
            expect(node.flagsCollection.isLiveRegion, isTrue);
            final same = _withLabel(t, node.label);
            expect(same, hasLength(1), reason: 'tek dugum');
            expect(
              node.label.contains(
                permission
                    ? 'Mikrofon erişimi kapalı'
                    : 'Mikrofon açılamadı ya da durdu',
              ),
              isTrue,
              reason: node.label,
            );
            sem.dispose();
            await dispose05f(t, rig);
          },
        );
      }
    }
  });
}
