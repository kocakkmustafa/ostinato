import 'dart:convert';

import 'package:flutter/foundation.dart' show LicenseEntry, LicenseRegistry;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/licenses/ostinato_licenses.dart';
import 'package:ostinato/app/licenses/third_party_notices.g.dart';

class _FakeBundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async {
    final String text = 'OFL TEXT FOR $key';
    return ByteData.sublistView(Uint8List.fromList(utf8.encode(text)));
  }
}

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
        (e) => e.packages.contains('com.google.mediapipe:tasks-vision 0.10.29'),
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

  test('(c) bundled fonts carry their OFL text and the model is not claimed '
      'to be Apache-2.0', () async {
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
    expect(modelText, contains('could not be verified'));
    expect(modelText, contains('It is not assumed to be Apache-2.0'));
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
    expect(find.text(ostinatoLicensesLegalese), findsOneWidget);
  });
}
