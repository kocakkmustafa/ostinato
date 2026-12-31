// OST-131 — Ayarlar'da ilerleme sıfırlama: onaylı, geri alınamaz uyarılı,
// 14 dilde katalogdan; vaat ve "yakında" yok. Beklenen EN/TR metinler LITERAL.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ostinato/app/app_locale.dart';
import 'package:ostinato/app/app_translation_catalog.dart';
import 'package:ostinato/app/content.dart';
import 'package:ostinato/app/cue_text.dart';
import 'package:ostinato/app/design/app_scope.dart';
import 'package:ostinato/app/design/ostinato_theme.dart';
import 'package:ostinato/app/screens/settings_copy.dart';
import 'package:ostinato/app/screens/settings_screen.dart';

import 'support/localized_widget_ready.dart';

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

const _enTitle = 'Reset lesson progress';
// The voice course is open: its text names what that course keeps too.
const _enBody =
    'Removes your lesson progress, self-checks, passed test parts, ear-training weak points, the bar waiting to be played again, the camera summaries of the sitting lesson and the comfortable pitch, the speaking pitch, the range and the age answer saved for the voice course from this device. If singing is closed, for example for a rest, the reset does not open it earlier. Your streak and weekly goal stay. This cannot be undone. Your account is not affected.';
// The piano course is open: its line stands under the text (O2-164).
const _enPiano = 'The measured pitch of your piano is deleted too.';
const _enConfirm = 'Reset progress';
const _enFailed = 'Progress could not be reset. Try again.';
const _trTitle = 'Ders ilerlemesini sıfırla';
const _trBody =
    'Ders ilerlemeni, öz-kontrollerini, geçtiğin test bölümlerini, kulak eğitimindeki zayıf noktalarını, yeniden çalınmayı bekleyen ölçüyü, oturuş dersinin kamera özetlerini ve ses kursu için kaydedilen rahat perdeni, konuşma perdeni, ses aralığını ve yaş yanıtını bu cihazdan siler. Söyleme şu an kapalıysa, örneğin dinlenme için, sıfırlama onu daha erken açmaz. Serin ve haftalık hedefin kalır. Bu işlem geri alınamaz. Hesabın etkilenmez.';
const _trPiano = 'Piyanonun ölçülen perdesi de silinir.';
const _trConfirm = 'İlerlemeyi sıfırla';
const _trFailed = 'İlerleme sıfırlanamadı. Tekrar dene.';

late ContentRepository _repo;
late CueTextResolver _cues;

Future<void> _boot(
  WidgetTester t,
  String tag, {
  required Future<void> Function(String? accountUserId)? reset,
}) async {
  t.view.physicalSize = const Size(420, 4000);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  await t.pumpWidget(
    ContentRepositoryScope(
      repo: _repo,
      cueText: _cues,
      child: MaterialApp(
        theme: ostinatoTheme(),
        locale: localeForLanguageTag(tag),
        supportedLocales: appSupportedLocales,
        localizationsDelegates: appLocalizationsDelegates,
        home: SettingsScreen(resetProgress: reset),
      ),
    ),
  );
  await waitForLocalizedFixture(
    t,
    languageTag: tag,
    anchor: find.byType(SettingsScreen),
    reason: tag,
  );
  await t.pump();
}

String _text(WidgetTester t, Key key) =>
    t.widget<Text>(find.byKey(key)).data ?? '';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    _repo = await ContentRepository.load();
    _cues = await CueTextResolver.load();
    await prepareRootTranslations();
  });

  for (final tag in _tags) {
    testWidgets('$tag: card, confirm dialog and cancel keep the files', (
      t,
    ) async {
      var calls = 0;
      await _boot(t, tag, reset: (_) async => calls++);
      final button = find.byKey(const Key('settings-progress-reset'));
      expect(button, findsOneWidget);
      final label = _text(t, const Key('settings-progress-reset-label'));
      final title = _text(t, const Key('settings-progress-reset-title'));
      if (tag == 'en') {
        expect((title, label), (_enTitle, _enConfirm));
      } else if (tag == 'tr') {
        expect((title, label), (_trTitle, _trConfirm));
      } else {
        expect(title, isNot(_enTitle), reason: '$tag title from catalog');
        expect(label, isNot(_enConfirm), reason: '$tag label from catalog');
      }
      await t.ensureVisible(button);
      await t.tap(button);
      await t.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      final body = _text(t, const Key('progress-reset-body'));
      if (tag == 'en') expect(body, '$_enBody\n\n$_enPiano');
      if (tag == 'tr') expect(body, '$_trBody\n\n$_trPiano');
      if (tag != 'en') {
        expect(body, isNot(contains(_enBody)), reason: '$tag body');
        expect(body, isNot(contains(_enPiano)), reason: '$tag piano line');
      }
      expect(body, isNotEmpty);
      await t.tap(find.byKey(const Key('progress-reset-cancel')));
      await t.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(calls, 0, reason: 'cancel never deletes');
      expect(t.takeException(), isNull, reason: tag);

      await t.tap(button);
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('progress-reset-confirm')));
      await t.pumpAndSettle();
      expect(calls, 1, reason: 'confirm resets exactly once');
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.byType(SnackBar), findsOneWidget);
      expect(t.takeException(), isNull, reason: tag);
    });
  }

  testWidgets('a failing reset shows the failure and keeps the screen', (
    t,
  ) async {
    await _boot(t, 'tr', reset: (_) async => throw StateError('disk'));
    final button = find.byKey(const Key('settings-progress-reset'));
    await t.ensureVisible(button);
    await t.tap(button);
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('progress-reset-confirm')));
    await t.pumpAndSettle();
    expect(find.text(_trFailed), findsOneWidget);
    expect(find.byType(SettingsScreen), findsOneWidget);
    expect(t.takeException(), isNull);
    expect(_enFailed, isNotEmpty);
  });

  testWidgets('the default reset deletes the course files, nothing else', (
    t,
  ) async {
    final dir = Directory.systemTemp.createTempSync('ost131s');
    addTearDown(() => dir.deleteSync(recursive: true));
    final progress = File('${dir.path}/v1_practice_progress.v1.json');
    final checks = File('${dir.path}/v1_lesson_checks.v1.json');
    final parts = File('${dir.path}/v1_test_flow.v1.json');
    final copy = File(
      '${dir.path}/v1_practice_progress.v1.json.corrupt-2026-12-03',
    );
    // O2-078: the summaries of the sitting lesson's camera part.
    final sessions = File('${dir.path}/sessions.jsonl');
    final aside = File(
      '${dir.path}/device_only/damaged/local/'
      'v1_practice_progress.v1.json.corrupt-2026-12-04',
    );
    // O2-087: about a file that is emptied there is nothing to tell any more.
    final untold = File(
      '${dir.path}/device_only/damaged/local/'
      'v1_practice_progress.v1.json.untold',
    );
    for (final f in [progress, checks, parts, copy, aside, untold, sessions]) {
      f
        ..parent.createSync(recursive: true)
        ..writeAsStringSync('{}');
    }
    await t.runAsync(
      () => ProgressResetSettingCard.resetDevice(
        null,
        directoryProvider: () async => dir,
      ),
    );
    expect(progress.existsSync(), isFalse);
    expect(checks.existsSync(), isFalse);
    expect(parts.existsSync(), isFalse, reason: 'O2-087: test parts too');
    expect(sessions.existsSync(), isFalse, reason: 'O2-078: camera summaries');
    // It was an older file: taken in first, then deleted.
    final moved = File('${dir.path}/camera_summaries/local.jsonl');
    expect(moved.existsSync(), isFalse);
    expect(copy.existsSync(), isTrue, reason: 'quarantine copies stay');
    expect(aside.existsSync(), isTrue, reason: 'in their own folder too');
    expect(untold.existsSync(), isFalse);
  });

  test('no promise or "soon" wording in the new source copy (EN/TR)', () {
    final pairs = SettingsCopy.progressCopy;
    // 7 + OST-270's progressNewerVersion: the new text is under the same
    // no-promise scan (the list grows by one; the scan is not loosened).
    // O2-087 adds progressUpdateToSee under the same scan: 8 + 1 = 9;
    // and the 6 texts of the progress copy card: 9 + 6 = 15.
    // O2-078: the camera card of Settings and its delete question,
    // 15 + 1 + 4 = 20.
    // Openings: the reset text that waits for the voice course, 20 + 1 = 21.
    expect(pairs, hasLength(21));
    final forbidden = RegExp(
      r'\b(soon|coming|will|guarantee|forever)\b|yakında|garanti|sonsuza',
      caseSensitive: false,
    );
    for (final (en, tr) in pairs) {
      expect(forbidden.hasMatch(en), isFalse, reason: en);
      expect(forbidden.hasMatch(tr), isFalse, reason: tr);
    }
    for (final body in [
      SettingsCopy.progressResetBody,
      SettingsCopy.progressResetBodyVoice,
    ]) {
      expect(body.$1, contains('passed test parts'));
      expect(body.$2, contains('test bölümlerini'));
      expect(body.$1, contains('camera summaries'));
      expect(body.$2, contains('kamera özetlerini'));
      expect(body.$1, contains('cannot be undone'));
      expect(body.$2, contains('geri alınamaz'));
    }
  });
}
