// OST-099 (DEN-AE-09, 20, 22): dinamik yazı taşma testleri için ortak donanım.
// Önceki taşma testleri kanıt teması + Ahem (her harf kare) kullanıyordu;
// Ahem gerçek yazı tipinden dar/geniş ölçtüğü için taşma ya kaçar ya uydurma
// çıkar. Burada: ÜRETİM teması (`OstinatoThemes`) + GERÇEK yazı tipleri
// (`FontLoader`) + gerçek `library.json` + gerçek dil kataloğu, 360×640.
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart' show FontLoader;
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_locale.dart';
import 'package:ostinato/app/app_locale_preferences.dart';
import 'package:ostinato/app/app_theme.dart';
import 'package:ostinato/app/app_theme_preferences.dart';
import 'package:ostinato/app/app_translation_catalog.dart'
    show localeForLanguageTag;
import 'package:ostinato/app/content.dart';
import 'package:ostinato/app/cue_text.dart';
import 'package:ostinato/app/design/app_scope.dart';
import 'package:ostinato/app/design/ostinato_theme.dart'
    show ostinatoAppBuilder;

import 'em_wide_signs.dart';
import 'largest_text.dart';

/// Gerçek paketlenmiş yazı tipleri (pubspec `fonts:` ile aynı dosyalar).
Future<void> loadRealFonts() async {
  Future<void> family(String name, List<String> files) async {
    final loader = FontLoader(name);
    for (final f in files) {
      final Uint8List raw = File(f).readAsBytesSync();
      final Uint8List b = f.endsWith('.ttf') ? withEmWideSigns(raw) : raw;
      loader.addFont(Future<ByteData>.value(ByteData.sublistView(b)));
    }
    await loader.load();
  }

  await family('Hanken Grotesk', const <String>[
    'assets/fonts/HankenGrotesk-Regular.ttf',
    'assets/fonts/HankenGrotesk-Medium.ttf',
    'assets/fonts/HankenGrotesk-SemiBold.ttf',
  ]);
  await family('IBM Plex Mono', const <String>[
    'assets/fonts/IBMPlexMono-Medium.ttf',
  ]);
  final String? flutterRoot = Platform.environment['FLUTTER_ROOT'];
  final File icons = File(
    '${flutterRoot ?? ''}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  );
  if (icons.existsSync()) {
    await family('MaterialIcons', <String>[icons.path]);
  }
}

final class _MemoryLocale implements AppLocalePreferences {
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

/// Text size and width of the phone in the overflow matrices: twice the size,
/// Android's largest size as Android scales it, and the largest size an iPhone
/// has, there also on the narrowest phone (O2-080: 3.0 was not the largest).
const List<(TextScaler, double)> overflowCases = <(TextScaler, double)>[
  (TextScaler.linear(2), 360),
  (AndroidLargestText(), 360),
  (TextScaler.linear(iosLargestText), 360),
  (TextScaler.linear(iosLargestText), 320),
];

/// KABUL dilleri: en, de, fr, ar.
const List<String> coreLanguages = <String>['en', 'de', 'fr', 'ar'];

/// En uzun 6 dil: de, fr, es-419, it, pt-BR, pl. Piksel golden YOK (CI Linux,
/// golden macOS'ta üretilirdi: tutmaz); yerine aynı yapısal bekçiler.
const List<String> longestLanguages = <String>[
  'de',
  'fr',
  'es-419',
  'it',
  'pt-BR',
  'pl',
];

/// The other six of the 14 languages (O2-116, condition L4). Japanese, Korean and
/// Chinese signs get their true width in `em_wide_signs.dart`. Hindi letters are
/// drawn as the "missing" box; measured over 2,139 texts that is 1.19 times as
/// wide as a real Hindi font (median), so it does not hide an overflow.
/// Four texts of voice lessons in the scale test are English in every one of
/// these languages but Turkish: the voice translations (`<tag>.voc.json`) are
/// not packaged in this version.
const List<String> otherLanguages = <String>[
  'tr',
  'ja',
  'ko',
  'zh-Hans',
  'hi',
  'id',
];

/// Matrisin dil birleşimi: 14 dilin tamamı (de ve fr iki listede; bir kez koşar).
final List<String> overflowLanguages = <String>{
  ...coreLanguages,
  ...longestLanguages,
  ...otherLanguages,
}.toList();

/// 360×640 mantıksal piksel, dpr 1 (en dar yaygın Android).
void pinViewport360x640() {
  final view = TestWidgetsFlutterBinding.ensureInitialized()
      .platformDispatcher
      .views
      .first;
  view.physicalSize = const Size(360, 640);
  view.devicePixelRatio = 1.0;
}

void resetViewport() {
  final view = TestWidgetsFlutterBinding.ensureInitialized()
      .platformDispatcher
      .views
      .first;
  view.resetPhysicalSize();
  view.resetDevicePixelRatio();
}

/// Üretim temasıyla, verilen dil ve yazı ölçeğinde ekranı kurar.
Future<void> pumpOverflowScreen(
  WidgetTester t, {
  required Widget screen,
  required ContentRepository repo,
  required CueTextResolver cue,
  required String language,
  required TextScaler scale,
  Brightness brightness = Brightness.light,
  double? width,
}) async {
  if (width != null) t.view.physicalSize = Size(width, 640);
  final locale = AppLocaleController(preferences: _MemoryLocale());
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
            debugShowCheckedModeBanner: false,
            theme: OstinatoThemes.forBrightness(brightness),
            locale: localeForLanguageTag(language),
            supportedLocales: appSupportedLocales,
            localizationsDelegates: appLocalizationsDelegates,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(textScaler: scale),
              // The app's own builder: the theme follows the phone's text.
              child: Builder(builder: (c) => ostinatoAppBuilder(c, child)),
            ),
            home: screen,
          ),
        ),
      ),
    ),
  );
  await t.pump();
  await t.pump();
}

/// Çizilen metinlerden `maxLines` yüzünden kırpılanlar (KABUL: kırpılma 0).
/// `overflow: ellipsis` ve `maxLines` ile kesilen her `RenderParagraph`.
/// O2-080: and every text its box, its line or its button is too small for;
/// none of that throws (see `largest_text.dart`).
List<String> clippedParagraphs(WidgetTester t) {
  final out = <String>[];
  void visit(RenderObject o) {
    if (o is RenderParagraph && o.didExceedMaxLines) {
      out.add(o.text.toPlainText());
    }
    o.visitChildren(visit);
  }

  for (final view in t.binding.renderViews) {
    visit(view);
  }
  return out..addAll(largestTextFaults(t));
}
