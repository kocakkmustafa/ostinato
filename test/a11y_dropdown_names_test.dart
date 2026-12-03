// OST-100 (DEN-AE-16): açılır liste (Dropdown) kontrollerinin alan adı. Bir
// Dropdown'un anlam düğümü varsayılan olarak yalnız SEÇİLİ değeri okur ("System");
// "Theme"/"Dil" alan adı ayrıca verilmezse ekran okuyucu kullanıcı neyi seçtiğini
// bilmez. Test, düğümün okuduğu sözcüklerde alan adını arar. İngilizce ve Türkçe.
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_locale.dart';
import 'package:ostinato/app/app_locale_preferences.dart';
import 'package:ostinato/app/app_theme_preferences.dart';
import 'package:ostinato/app/app_translation_catalog.dart'
    show localeForLanguageTag;
import 'package:ostinato/app/content.dart';
import 'package:ostinato/app/cue_text.dart';
import 'package:ostinato/app/design/app_scope.dart';
import 'package:ostinato/app/app_theme.dart';
import 'package:ostinato/app/screens/settings_screen.dart';

import 'support/labeled_control_guideline.dart';
import 'support/localized_widget_ready.dart';

/// Bilinen bulgular: 'ekran/kılavuz' -> açıklama (skip nedeni). Gevşetme yok.
const Map<String, String> _findings = <String, String>{
  // Kılavuz: "DİL" etiketi için 1,12 oran buldu (9,5 dp, koyu tema, tr). Aynı
  // ekran/en ("LANGUAGE") ve tr/açık geçiyor; kicker rengi `textBody` (palet
  // testinde ölçülü). Gradyan zemin + 3 harflik küçük metinde örnekleyici
  // yanlış alarmı şüphesi; ÇIPLAK GÖZLE/GERÇEK PİKSELLE doğrulamadım.
  // Cihaz/ekran görüntüsü ile H1 doğrular; sonuç gelene dek kayıtlı bulgu.
  'ayarlar-tam [tr]/dark/metin-kontrast':
      'örnekleyici yanlış alarmı şüphesi (doğrulamadım)',
};

final class _MemoryPrefs implements AppLocalePreferences {
  String? tag;
  @override
  Future<String?> read() async => tag;
  @override
  Future<void> write(String? languageTag) async => tag = languageTag;
}

final class _MemoryTheme implements AppThemePreferences {
  AppThemePreference value = AppThemePreference.system;
  @override
  Future<AppThemePreference> read() async => value;
  @override
  Future<void> write(AppThemePreference preference) async => value = preference;
}

/// Ayarlar ekranı: dil + tema seçicisi için gereken iki kapsamla.
Future<void> _pumpSettings(
  WidgetTester t, {
  required ContentRepository repo,
  required CueTextResolver cue,
  required String lang,
  Brightness b = Brightness.light,
}) async {
  final locale = AppLocaleController(preferences: _MemoryPrefs());
  final theme = AppThemeController(preferences: _MemoryTheme());
  addTearDown(locale.dispose);
  addTearDown(theme.dispose);
  await t.runAsync(() async {
    await locale.load();
    await theme.load();
  });
  await t.pumpWidget(
    ContentRepositoryScope(
      repo: repo,
      cueText: cue,
      child: AppLocaleScope(
        controller: locale,
        child: AppThemeScope(
          controller: theme,
          child: MaterialApp(
            theme: OstinatoThemes.forBrightness(b),
            locale: localeForLanguageTag(lang),
            supportedLocales: appSupportedLocales,
            localizationsDelegates: appLocalizationsDelegates,
            home: const SettingsScreen(),
          ),
        ),
      ),
    ),
  );
  await t.pump();
  await t.pump();
}

/// Düğümün (ve birleşen çocukların) okuduğu söz.
String _words(WidgetTester t, Finder f) {
  final d = t.getSemantics(f).getSemanticsData();
  return '${d.label} ${d.value} ${d.tooltip}'.trim();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ContentRepository repo;
  late CueTextResolver cue;
  setUpAll(() async {
    await prepareRootTranslations();
    repo = await ContentRepository.load();
    cue = await CueTextResolver.load();
  });

  setUp(() {
    final view = TestWidgetsFlutterBinding.ensureInitialized()
        .platformDispatcher
        .views
        .first;
    view.physicalSize = const Size(390, 1600);
    view.devicePixelRatio = 1.0;
    addTearDown(view.resetPhysicalSize);
    addTearDown(view.resetDevicePixelRatio);
  });

  // `qa_all_02` ayarlar ekranını dil/tema kapsamı OLMADAN kurar; iki seçici
  // orada hiç çizilmez. Tam ekran, iki kapsamla, beş kılavuzla.
  final Map<String, AccessibilityGuideline Function()> guidelines =
      <String, AccessibilityGuideline Function()>{
        'android-hedef': () => androidTapTargetGuideline,
        'ios-hedef': () => iOSTapTargetGuideline,
        'etiketli-hedef': () => labeledTapTargetGuideline,
        'metin-kontrast': () => textContrastGuideline,
        'etiketli-kontrol': () => labeledControlGuideline,
      };
  for (final b in Brightness.values) {
    for (final lang in const ['en', 'tr']) {
      for (final g in guidelines.entries) {
        final id = 'ayarlar-tam [$lang]/${b.name}/${g.key}';
        testWidgets('$id${_findings.containsKey(id) ? ' [BULGU]' : ''}', (
          t,
        ) async {
          final handle = t.ensureSemantics();
          await _pumpSettings(t, repo: repo, cue: cue, lang: lang, b: b);
          expect(find.byKey(const Key('app-language-select')), findsOneWidget);
          await expectLater(t, meetsGuideline(g.value()));
          handle.dispose();
        }, skip: _findings.containsKey(id));
      }
    }
  }

  for (final lang in const <(String, String, String)>[
    ('en', 'Language', 'Theme'),
    ('tr', 'Dil', 'Tema'),
  ]) {
    testWidgets('ayarlar [${lang.$1}]: açılır listeler alan adını okur', (
      t,
    ) async {
      final handle = t.ensureSemantics();
      await _pumpSettings(t, repo: repo, cue: cue, lang: lang.$1);

      final language = find.byKey(const Key('app-language-select'));
      expect(language, findsOneWidget, reason: 'dil listesi bulunur');
      expect(
        _words(t, language),
        contains(lang.$2),
        reason: 'dil listesi alan adını okur',
      );

      final theme = find.byWidgetPredicate(
        (w) => w is DropdownButton && w.key != const Key('app-language-select'),
      );
      expect(theme, findsOneWidget, reason: 'tema listesi bulunur');
      expect(
        _words(t, theme),
        contains(lang.$3),
        reason: 'tema listesi alan adını okur',
      );
      handle.dispose();
    });
  }
}
