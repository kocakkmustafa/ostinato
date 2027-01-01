import 'dart:convert';

import 'package:flutter/foundation.dart' show LicenseEntry, LicenseRegistry;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_locale.dart';
import 'package:ostinato/app/app_translation_catalog.dart';
import 'package:ostinato/app/licenses/ostinato_licenses.dart';
import 'package:ostinato/app/licenses/third_party_notices.g.dart';

class _FakeBundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async {
    final String text = 'OFL TEXT FOR $key';
    return ByteData.sublistView(Uint8List.fromList(utf8.encode(text)));
  }
}

/// Standard legal "All rights reserved" wording per app language (OST-076).
const Map<String, String> _rightsReserved = <String, String>{
  'tr': 'Tüm hakları saklıdır.',
  'en': 'All rights reserved.',
  'es-419': 'Todos los derechos reservados.',
  'pt-BR': 'Todos os direitos reservados.',
  'de': 'Alle Rechte vorbehalten.',
  'fr': 'Tous droits réservés.',
  'ja': '全著作権所有。',
  'ar': 'جميع الحقوق محفوظة.',
  'it': 'Tutti i diritti riservati.',
  'ko': '모든 권리 보유.',
  'id': 'Seluruh hak cipta dilindungi undang-undang.',
  'pl': 'Wszelkie prawa zastrzeżone.',
  'hi': 'सर्वाधिकार सुरक्षित।',
  'zh-Hans': '保留所有权利。',
};

Future<List<LicenseEntry>> _collect() => LicenseRegistry.licenses.toList();

void main() {
  setUp(() {
    resetOstinatoLicensesFlagForTest();
    LicenseRegistry.reset();
  });

  test(
    '(a) native Maven/Pod components and Apache-2.0 text are registered',
    () async {
      registerOstinatoLicenses(bundle: _FakeBundle());
      final entries = await _collect();
      final apache = entries.firstWhere(
        (e) => e.packages.contains('com.google.mediapipe:tasks-vision 0.10.35'),
      );
      final text = apache.paragraphs.map((p) => p.text).join('\n');
      expect(text, contains('Apache License'));
      expect(text, contains('Version 2.0, January 2004'));
      expect(kThirdPartyNotices, isNotEmpty);
    },
  );

  test('(b) registering twice does not duplicate entries', () async {
    registerOstinatoLicenses(bundle: _FakeBundle());
    final once = (await _collect()).length;
    registerOstinatoLicenses(bundle: _FakeBundle());
    expect((await _collect()).length, once);
  });

  test('the note-beginning model credits its recordings (CC BY 4.0)', () async {
    registerOstinatoLicenses(bundle: _FakeBundle());
    final entry = (await _collect()).firstWhere(
      (e) => e.packages.contains('note beginnings (model)'),
    );
    final text = entry.paragraphs.map((p) => p.text).join(' ');
    for (final part in [
      'GuitarSet 1.1.0',
      'Qingyang Xi',
      'https://zenodo.org/records/3371780',
      'https://creativecommons.org/licenses/by/4.0/',
      'Changes:',
    ]) {
      expect(text, contains(part));
    }
  });

  test('(c) bundled fonts carry their OFL text and the model notice cites '
      'its Google model card (Apache-2.0)', () async {
    registerOstinatoLicenses(bundle: _FakeBundle());
    final entries = await _collect();
    final font = entries.firstWhere(
      (e) => e.packages.contains('Hanken Grotesk (font)'),
    );
    expect(
      font.paragraphs.map((p) => p.text).join('\n'),
      contains('OFL TEXT FOR assets/fonts/OFL-HankenGrotesk.txt'),
    );
    final model = entries.firstWhere(
      (e) => e.packages.contains('pose_landmarker_full (model)'),
    );
    final modelText = model.paragraphs.map((p) => p.text).join('\n');
    expect(modelText, contains('Apache License, Version 2.0'));
    expect(modelText, contains('Model Card BlazePose GHUM 3D'));
    expect(modelText, contains('16 April 2021'));
    expect(
      modelText,
      contains(
        'https://storage.googleapis.com/mediapipe-assets/'
        'Model%20Card%20BlazePose%20GHUM%203D.pdf',
      ),
    );
    expect(modelText, contains('com.google.mediapipe:tasks-vision'));
    expect(
      modelText,
      contains('person detector sub-model bundled inside the .task file'),
    );
    // The detector rests on a bundle-level declaration, with its limits.
    expect(
      modelText,
      contains(
        'https://huggingface.co/litert-community/MediaPipe-PoseLandmarker-Full',
      ),
    );
    expect(
      modelText,
      contains('Apache License, Version 2.0 for the whole bundle'),
    );
    expect(modelText, contains('no model card of its own'));
    expect(modelText, contains('has a different hash'));
    expect(modelText, contains('not marked as a verified organisation'));
    expect(modelText, contains('does not name the detector'));
    expect(modelText, isNot(contains('has not been verified')));
    expect(modelText, isNot(contains('could not be verified')));
    expect(modelText, isNot(contains('not assumed to be Apache-2.0')));
    expect(modelText, contains('5134a3aad27a58b93da0088d431f366da362b44e3ccf'));
  });

  testWidgets('(d) entry opens the license page with app name and legalese', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [
          DefaultMaterialLocalizations.delegate,
          DefaultWidgetsLocalizations.delegate,
        ],
        home: const Scaffold(body: OstinatoLicensesEntry()),
      ),
    );
    expect(find.text('Licenses'), findsOneWidget);
    await tester.tap(find.byKey(const Key('ostinato-licenses-entry')));
    await tester.pumpAndSettle();
    expect(find.byType(LicensePage), findsOneWidget);
    expect(find.text(ostinatoLicensesAppName), findsWidgets);
    expect(find.text('© 2026 Yula Lab. All rights reserved.'), findsOneWidget);
  });

  test('(h) code compiled into MediaPipe is named with its own text', () async {
    registerOstinatoLicenses(bundle: _FakeBundle());
    final entries = await _collect();
    String textOf(String package) => entries
        .firstWhere((e) => e.packages.contains('$package (inside MediaPipe)'))
        .paragraphs
        .map((p) => p.text)
        .join('\n');
    expect(textOf('Eigen'), contains('Mozilla Public License'));
    expect(textOf('Eigen'), contains('https://gitlab.com/libeigen/eigen'));
    expect(textOf('OpenCV 4.13.0'), contains('Apache License'));
    // BSD code inside OpenCV carries its own copyright lines.
    final openCvBsd = textOf(
      'Code inside OpenCV under BSD-style notices '
      '(SoftFloat, fdlibm, feature detectors)',
    );
    expect(openCvBsd, contains('University of California'));
    expect(openCvBsd, contains('Edward Rosten'));
    expect(textOf('XNNPACK'), contains('Copyright 2019 Google LLC'));
    expect(textOf('ICU 78'), contains('UNICODE LICENSE V3'));
    expect(
      textOf('utf8_range (part of Protocol Buffers)'),
      contains('Copyright (c) 2019 Yibo Cai'),
    );
    // Pictures reach MediaPipe as raw pixels; the image readers of the older
    // version left the files with it.
    expect(
      entries.expand((e) => e.packages),
      isNot(contains(matches(r'^(libjpeg|libpng|libwebp)'))),
    );
    expect(textOf('Protocol Buffers (C++)'), contains('Copyright 2008 Google'));
  });

  test('(i) the icon font carries its licence text', () async {
    registerOstinatoLicenses(bundle: _FakeBundle());
    final entries = await _collect();
    final icons = entries.firstWhere(
      (e) => e.packages.contains('Material Icons (font)'),
    );
    expect(
      icons.paragraphs.map((p) => p.text).join('\n'),
      contains('OFL TEXT FOR assets/fonts/LICENSE-MaterialIcons.txt'),
    );
  });

  testWidgets('(j) the licence asset of the icon font is bundled', (
    WidgetTester tester,
  ) async {
    // Asset loading answers on the real event loop, not in the fake one. A bundle of
    // its own: rootBundle may still hold an unfinished load that test (d) started.
    final String text = (await tester.runAsync(
      () => PlatformAssetBundle().loadString(
        'assets/fonts/LICENSE-MaterialIcons.txt',
      ),
    ))!;
    expect(text, contains('Material Icons'));
    expect(text, contains('Creative Commons Attribution 4.0 International'));
  });

  test('(e) brand + year stay language independent', () {
    expect(ostinatoLicensesBrandLine, '© 2026 Yula Lab.');
  });

  test('(f) Rust crate licences are in the in-app registry', () {
    final all = kThirdPartyNotices.expand((n) => n.packages).toList();
    expect(all.any((p) => p.startsWith('allo-isolate ')), isTrue);
    expect(all.any((p) => p.startsWith('md-5 ')), isTrue);
  });

  for (final Locale locale in appSupportedLocales) {
    testWidgets('(g) licenses entry is localized and opens the page in '
        '$locale', (tester) async {
      resetOstinatoLicensesFlagForTest();
      // The catalog loads from real assets: warm the delegate cache first.
      await tester.runAsync(() => const AppTranslationsDelegate().load(locale));
      LicenseRegistry.reset();
      await tester.pumpWidget(
        MaterialApp(
          locale: locale,
          supportedLocales: appSupportedLocales,
          localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
            AppTranslationsDelegate(),
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: const Scaffold(body: OstinatoLicensesEntry()),
        ),
      );
      await tester.pumpAndSettle();
      final BuildContext ctx = tester.element(
        find.byKey(const Key('ostinato-licenses-entry')),
      );
      final String title = MaterialLocalizations.of(ctx).licensesPageTitle;
      expect(find.text(title), findsOneWidget);
      if (locale.languageCode != 'en') {
        expect(title, isNot('Licenses'));
      }
      await tester.tap(find.byKey(const Key('ostinato-licenses-entry')));
      // The page shows a looping progress bar while licences load, so
      // pumpAndSettle would never settle: pump a fixed span instead.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(LicensePage), findsOneWidget);
      final String phrase = _rightsReserved[canonicalLanguageTag(locale)]!;
      expect(find.text('$ostinatoLicensesBrandLine $phrase'), findsOneWidget);
      expect(
        ostinatoLicensesLegaleseOf(ctx),
        '$ostinatoLicensesBrandLine $phrase',
      );
      if (locale.languageCode != 'en') {
        expect(find.textContaining('All rights reserved'), findsNothing);
      }
    });
  }
}
