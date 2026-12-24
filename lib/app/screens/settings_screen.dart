import '../app_appearance_picker.dart';
import '../app_theme.dart';

import 'dart:async';
import 'dart:io' show Directory;

import 'package:flutter/material.dart';
import 'package:motion_account/motion_account.dart'
    show MotionAccountLocalizations, MotionAccountString;

import '../app_locale.dart';
import '../app_locale_preferences.dart';
import '../app_translation_catalog.dart' show supportedLanguageTags;
import '../account_connection.dart';
import '../design/app_scope.dart';
import '../design/ostinato_theme.dart';
import '../design/ostinato_tokens.dart';
import '../design/widgets.dart';
import '../licenses/ostinato_licenses.dart';
import '../course/ear_weak_points_store.dart';
import '../crash_report/crash_report_restriction.dart';
import '../crash_report/crash_report_setting_card.dart';
import '../crash_report/stored_crash_report_consent.dart';
import '../ostinato_release_policy.dart';
import '../midi/midi_keyboard_copy.dart';
import '../midi/midi_keyboard_host.dart';
import '../midi/midi_keyboard_screen.dart';
import '../practice/display/practice_display_copy.dart';
import '../practice/display/practice_display_preferences.dart';
import '../practice/own_recording/own_recording_copy.dart';
import '../practice/setup/mic_health_copy.dart';
import '../practice/setup/mic_health_screen.dart';
import '../practice/own_recording/own_recording_preference.dart';
import '../device_accuracy_copy.dart';
import '../stage/ghost_store.dart';
import '../sync/account_progress.dart';
import '../sync/progress_sync_copy.dart';
import '../ui_copy.dart';
import '../usage_events/usage_event_copy.dart';
import '../usage_events/usage_moment.dart';
import '../voice/voice_store.dart';
import 'progress_export_card.dart';
import 'progress_sync_card.dart';
import 'settings_copy.dart';
import 'settings_help_row.dart';
import 'translation_review_note.dart';
import 'v1_home_copy.dart';

/// Ayarlar — statik dürüstlük beyanları. Çocuk rejimi BİLEREK YOK:
/// kurucu kararı gelmedi, tasarım paneli de bunu KASITLI kapsam-dışı
/// bıraktı (§17 "sorulursa koordinatöre gelir" — burada icat edilmedi).
// PLACEHOLDER(flow): çocuk rejimi (ayrı akış/izin/UI) bu ekranda YOK —
// unblocked by: kurucu ürün kararı (tasarlanıp tasarlanmayacağı bile
// henüz KARARLAŞTIRILMADI, bu yüzden burada bir toggle/iskele de YOK —
// var olmayan bir karara sahte bir yer tutucu inşa etmek kendisi bir
// taklit olurdu).
// source-only: ekranda çocuk rejimine dair kullanıcı cümlesi YOK ve
// olmamalı — olmayan bir rejimi anlatmak onu varmış gibi gösterirdi.
// closedPaths: none-known
/// Canlı çalgı cümlesi — SAYI ve ADLAR `library.json`dan TÜRER.
/// Elle yazılmış bir "üç çalgı" cümlesi, dördüncüsü eklendiği gün sessizce
/// yanlış olur ve hiçbir test kırılmaz (O-068).
String _liveSentence(BuildContext context) {
  final live = ContentRepositoryScope.of(context).repo.disciplines
      .where((discipline) => discipline.status == 'live')
      .toList();
  final names = live
      .map(
        (discipline) =>
            catalogName(context, discipline.id, discipline.displayName),
      )
      .join(', ');
  return localized(
    context,
    "{v0} instrument previews in the posture catalogue: {v1}. Live camera practice is closed in this release.",
    "Duruş kataloğunda {v0} çalgı ön izlemesi: {v1}. Bu sürümde canlı kamera pratiği kapalıdır.",
    values: {"v0": live.length, "v1": names},
    pluralCount: live.length,
  );
}

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({
    super.key,
    this.ownRecordingPreference,
    this.practiceDisplay,
    this.resetProgress,
    this.crashReportRowVisible = ostinatoCrashReportSenderConfigured,
    this.crashReportChoice,
    this.crashReportRestricted,
    this.usageRowVisible = ostinatoUsageEventsAvailable,
  });

  /// OST-131: wipes the signed-in (or local) account's lesson progress and
  /// self-checks on this device. Defaults to the two device stores; tests
  /// inject a fake.
  final Future<void> Function(String? accountUserId)? resetProgress;

  /// FK2 setting store; defaults to the device file.
  final OwnRecordingPreference? ownRecordingPreference;

  /// OST-007: the crash-report row shows only with a real sender (the flag);
  /// tests pass true. The choice defaults to the signed-in account's
  /// ([CrashReportScope]), the restriction read to the device.
  final bool crashReportRowVisible;
  final CrashReportChoice? crashReportChoice;
  final Future<bool> Function()? crashReportRestricted;

  /// O2-131: the row for the usage events; tests pass true.
  final bool usageRowVisible;

  /// FK4 settings; defaults to the app's [PracticeDisplayScope].
  final PracticeDisplayController? practiceDisplay;

  @override
  Widget build(BuildContext context) {
    final localeController = AppLocaleScope.maybeOf(context);
    final display = practiceDisplay ?? PracticeDisplayScope.maybeOf(context);
    return Scaffold(
      backgroundColor: OstinatoPalette.of(context).surface,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            OstinatoSpace.xlMinus,
            OstinatoSpace.mdPlus,
            OstinatoSpace.xlMinus,
            OstinatoSpace.xxl,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              GlassIconButton(
                icon: '‹',
                // Opened from the stage and from the library: the label names
                // neither.
                semanticLabel: localized(context, 'Back', 'Geri'),
                onTap: () => Navigator.of(context).pop(),
              ),
              const SizedBox(height: OstinatoSpace.xlMinus),
              Text(
                localized(context, 'Settings', 'Ayarlar'),
                style: hankenText(
                  size: OstinatoType.display,
                  weight: FontWeight.w600,
                  height: 1.1,
                ),
              ),
              const SizedBox(height: OstinatoSpace.xlMid),
              const AppAppearancePicker(),
              const SizedBox(height: OstinatoSpace.mdPlus),
              if (localeController != null) ...<Widget>[
                _LanguageSettings(controller: localeController),
                const SizedBox(height: OstinatoSpace.mdPlus),
              ],
              // YENI-21: the one place for the "I couldn't hear you" rescue
              // hints; it only reads (no capture, no storage, no network).
              OutlinedButton.icon(
                key: const Key('settings-mic-health'),
                onPressed: () => Navigator.of(context).push<void>(
                  MaterialPageRoute<void>(
                    builder: (_) => const MicrophoneHealthScreen(),
                  ),
                ),
                icon: const Icon(Icons.mic_none),
                label: Text(uiText(context, MicHealthCopy.title)),
              ),
              const SizedBox(height: OstinatoSpace.mdPlus),
              // O2-162: only while ostinatoMidiKeyboardAvailable is true.
              if (MidiKeyboardHost.maybeOf(context)
                  case final keyboard?) ...<Widget>[
                OutlinedButton.icon(
                  key: const Key('settings-midi-keyboard'),
                  onPressed: () {
                    final bluetooth = MidiKeyboardHost.bluetoothOf(context);
                    Navigator.of(context).push<void>(
                      MaterialPageRoute<void>(
                        builder: (_) => MidiKeyboardScreen(
                          keyboard: keyboard,
                          bluetooth: bluetooth,
                        ),
                      ),
                    );
                  },
                  icon: const Icon(Icons.piano),
                  label: Text(uiText(context, MidiKeyboardCopy.title)),
                ),
                const SizedBox(height: OstinatoSpace.mdPlus),
              ],
              const SettingsHelpRow(),
              if (AccountScope.maybeOf(context)?.connection
                  case final AccountConnection account) ...<Widget>[
                OutlinedButton.icon(
                  onPressed: () => Navigator.of(context).push<void>(
                    MaterialPageRoute<void>(builder: account.pageBuilder),
                  ),
                  icon: const Icon(Icons.person_outline),
                  label: Text(localized(context, 'Account', 'Hesap')),
                ),
                const SizedBox(height: OstinatoSpace.mdPlus),
                if (account.membershipPageBuilder
                    case final WidgetBuilder membership) ...<Widget>[
                  OutlinedButton.icon(
                    key: const Key('settings-membership'),
                    onPressed: () => Navigator.of(
                      context,
                    ).push<void>(MaterialPageRoute<void>(builder: membership)),
                    icon: const Icon(Icons.workspace_premium_outlined),
                    label: Text(
                      MotionAccountLocalizations.of(
                        context,
                      ).text(MotionAccountString.membershipTitle),
                    ),
                  ),
                  const SizedBox(height: OstinatoSpace.mdPlus),
                ],
              ],
              // DÜZELTME (2026-08-07): tek kart "Camera and microphone"
              // deyip "the microphone reads level and pitch" diyordu — bu
              // build'de mikrofon giriş yolu YOK (`NSMicrophoneUsageDescription`
              // ve `RECORD_AUDIO` ikisi de yok, tek bir yakalama çağrısı da
              // yok). "Neither stream is uploaded" cümlesi VAR OLMAYAN bir
              // akış için güvence veriyordu; var olmayan bir riski güvenceye
              // almak, riski var gibi göstermenin sessiz hâli.
              //
              // İKİYE AYRILDI: yokluk, var olanın kartındaki bir yan cümle
              // değil KENDİ kartıdır (dürüst hâller birinci sınıf ekran).
              // Yan cümle hâlinde `validate_surface_honesty.py` de onu
              // göremiyordu — başlık "mikrofon" diyor, gerekçe gövdedeydi.
              _SettingsCard(
                title: localized(context, 'Camera', 'Kamera'),
                // DÜZELTME (2026-08-07, O-054 — yayın envanteri): önceki
                // cümle "only the body angles we measure are kept" diyordu.
                // Ölçüldü: `lib/` içinde TEK dosya yazımı karşılama
                // işaretidir; HİÇBİR ölçüm saklanmıyor. Sonuç DOĞRUYDU
                // (video cihazdan çıkmıyor), GEREKÇE uydurmaydı — ve doğru
                // sonucu yanlış gerekçeyle söylemek en zor yakalanan hata,
                // çünkü kimse sonucu sorgulamıyor. Üstelik cümle bir
                // gizlilik İMTİYAZI kılığındaydı ("yalnız şunu tutuyoruz"),
                // yani kullanıcıya cihazında bir KAYIT olduğunu düşündürüyordu.
                // DÜZELTME-2 (O-099, 2026-08-12): 08-07'de bu cümlenin
                // SAKLAMA iddiası düzeltildi, ama yanındaki SAYI kaldı —
                // "nine upper-body points". Ölçüldü: canlı zincir
                // `specs:[trunkTilt]` = TEK açı, `required:LmRegion.torso`
                // = DÖRT landmark. Dokuz, `SkeletonFigurePainter`ın düğüm
                // sayısıydı: sayı gerçek, BİRİMİ yanlış. Aynı kartta iki
                // tur — bir iddiayı düzeltirken YANINDAKİNE bakılmamış.
                // D14 (2026-08-16, O-153): "nothing is stored"/"no history
                // here" DÜZELTİLDİ — artık bir özet-geçmiş var (Review
                // ekranı gösterir). Ham açı hâlâ saklanmıyor (korundu, doğru
                // kaldı); "silecek bir şey yok" yerine GERÇEK silme yolu
                // adıyla yazıldı (uygulamayı kaldırmak) — var olmayan bir
                // "sil" DÜĞMESİ İCAT EDİLMEDİ, iOS'un kendi mekanizması
                // anlatıldı.
                body: localized(
                  context,
                  'Live camera posture practice is closed in this release. '
                      'The guitar course works without a camera and keeps your '
                      'lesson progress and self-checks on this device. Existing '
                      'posture-session summaries also remain local. Uninstalling '
                      'the app removes its local records.',
                  'Bu sürümde canlı kamera duruş pratiği kapalıdır. Gitar kursu '
                      'kamera olmadan çalışır; ders ilerlemen ve öz-kontrollerin '
                      'bu cihazda kalır. Önceki duruş seansı özetleri de yereldir. '
                      'Uygulamayı kaldırmak yerel kayıtlarını siler.',
                ),
              ),
              const SizedBox(height: OstinatoSpace.mdPlus),
              _SettingsCard(
                title: uiText(context, V1HomeCopy.micTitle),
                body: joinSentences(
                  context,
                  uiText(context, SettingsCopy.micBody),
                  uiText(context, DeviceAccuracyCopy.note),
                ),
              ),
              const SizedBox(height: OstinatoSpace.mdPlus),
              OwnRecordingSettingCard(
                preference:
                    ownRecordingPreference ??
                    const FileOwnRecordingPreference(),
              ),
              const SizedBox(height: OstinatoSpace.mdPlus),
              if (crashReportRowVisible)
                if (crashReportChoice ?? CrashReportScope.maybeOf(context)
                    case final CrashReportChoice choice) ...<Widget>[
                  CrashReportSettingCard(
                    choice: choice,
                    isRestricted: crashReportRestricted ?? deviceIsRestricted,
                  ),
                  const SizedBox(height: OstinatoSpace.md),
                ],
              if (ostinatoUsageEventsInBuild && usageRowVisible)
                if (CrashReportScope.usageOf(context)
                    case final CrashReportChoice choice) ...<Widget>[
                  CrashReportSettingCard(
                    choice: choice,
                    isRestricted: crashReportRestricted ?? deviceIsRestricted,
                    name: 'usage-events',
                    title: UsageEventCopy.settingTitle,
                    body: UsageEventCopy.settingBody,
                    who: UsageEventCopy.settingWho,
                  ),
                  const SizedBox(height: OstinatoSpace.md),
                ],
              if (display != null) ...<Widget>[
                PracticeDisplaySettingCard(controller: display),
                const SizedBox(height: OstinatoSpace.mdPlus),
              ],
              if (AccountScope.maybeOf(context) case AccountScope(
                currentUserId: _?,
                connection: AccountConnection(
                  :final progressSync?,
                  :final pageBuilder,
                ),
              )) ...<Widget>[
                ProgressSyncCard(sync: progressSync, accountPage: pageBuilder),
                const SizedBox(height: OstinatoSpace.mdPlus),
              ],
              const ProgressExportCard(),
              const SizedBox(height: OstinatoSpace.mdPlus),
              ProgressResetSettingCard(resetProgress: resetProgress),
              const SizedBox(height: OstinatoSpace.mdPlus),
              _SettingsCard(
                title: localized(context, 'Sharing', 'Paylaşım'),
                body: localized(
                  context,
                  'Raw video is never stored on this device. It never leaves '
                      'this device. There is no setting that changes that.',
                  'Ham video bu cihazda saklanmaz ve cihazdan çıkmaz. '
                      'Bunu değiştiren bir ayar yoktur.',
                ),
              ),
              const SizedBox(height: OstinatoSpace.mdPlus),
              _SettingsCard(
                title: localized(
                  context,
                  'About this build',
                  'Bu sürüm hakkında',
                ),
                // DÜZELTME (koordinatör, 2026-08-07, M-F-186): "yet"
                // çıkarıldı — bir zaman taahhüdüydü, üstelik bu cümlenin
                // gerekçesi bile yoktu (en çıplak örnek). Kalan cümle
                // bugünün OLGUSUNU söylüyor.
                // TÜRETİLDİ (O-068, JabLab J-151): burada "Three instruments
                // are live: guitar, voice, piano" ELLE yazılıydı. Aynı sayıyı
                // karşılama ekranında `library.json`dan TÜRETMİŞTİM (O-039) ve
                // BU yüzeyi taramamıştım — *bir kusuru bulduğun yüzeyde
                // düzeltmek, onu ürünün geri kalanında düzeltmek değildir.*
                // Dördüncü çalgı canlıya geçtiği gün burası sessizce "Three"
                // demeye devam ederdi.
                body: joinSentences(
                  context,
                  uiText(
                    context,
                    SettingsCopy.aboutPosture,
                    values: {"v0": _liveSentence(context)},
                  ),
                  uiText(context, DeviceAccuracyCopy.note),
                ),
              ),
              const OstinatoLicensesEntry(),
            ],
          ),
        ),
      ),
    );
  }
}

// Stable language identifiers and their own-language names are selector
// metadata, not account or course state. System selection persists null.
class _LanguageSettings extends StatelessWidget {
  const _LanguageSettings({required this.controller});
  final AppLocaleController controller;

  static const _system = 'system';
  static const _names = <String, String>{
    'tr': 'Türkçe',
    'en': 'English',
    'es-419': 'Español (Latinoamérica)',
    'pt-BR': 'Português (Brasil)',
    'de': 'Deutsch',
    'fr': 'Français',
    'ja': '日本語',
    'ar': 'العربية',
    'it': 'Italiano',
    'ko': '한국어',
    'id': 'Bahasa Indonesia',
    'pl': 'Polski',
    'hi': 'हिन्दी',
    'zh-Hans': '简体中文',
  };

  @override
  Widget build(BuildContext context) => GlassCard(
    key: const Key('app-language-settings'),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Başlık kendi genişliğinde (Column.stretch onu tüm satıra yayardı):
        // anlamsal düğüm yalnız 3 harfi sarar, kontrast örnekleyicisi metin
        // piksellerini görür (OST-251; görünüm değişmez, yalnız düğüm kutusu).
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: kicker(localized(context, "Language", "Dil")),
        ),
        const SizedBox(height: OstinatoSpace.smPlus),
        Semantics(
          label: localized(context, "Language", "Dil"),
          child: DropdownButton<String>(
            key: const Key('app-language-select'),
            isExpanded: true,
            itemHeight: null,
            value: controller.languageTag ?? _system,
            items: [
              DropdownMenuItem(
                key: const Key('app-language-option-system'),
                value: _system,
                child: Text(
                  localized(
                    context,
                    "Use device language",
                    "Cihaz dilini kullan",
                  ),
                ),
              ),
              for (final tag in supportedLanguageTags)
                DropdownMenuItem(
                  key: ValueKey('app-language-option-$tag'),
                  value: tag,
                  child: Text(_names[tag] ?? tag),
                ),
            ],
            onChanged: (tag) {
              if (tag == null) return;
              unawaited(controller.select(tag == _system ? null : tag));
            },
          ),
        ),
        const TranslationReviewNote(),
        if (controller.loading) ...[
          const SizedBox(height: OstinatoSpace.sm),
          Semantics(
            liveRegion: true,
            child: Text(
              localized(
                context,
                "Reading saved language…",
                "Kayıtlı dil okunuyor…",
              ),
              key: const Key("app-language-loading"),
              style: hankenText(size: OstinatoType.captionPlus, height: 1.5),
            ),
          ),
        ],
        if (controller.readFailed) ...[
          const SizedBox(height: OstinatoSpace.sm),
          Semantics(
            liveRegion: true,
            child: Text(
              localized(
                context,
                "The saved language could not be read. Device language is being used. Choose a language to save a new preference.",
                "Kayıtlı dil okunamadı. Cihaz dili kullanılıyor. Yeni tercih kaydetmek için bir dil seçin.",
              ),
              key: const Key("app-language-read-failure"),
              style: hankenText(size: OstinatoType.captionPlus, height: 1.5),
            ),
          ),
        ],
        if (controller.writeFailed) ...[
          const SizedBox(height: OstinatoSpace.sm),
          Semantics(
            liveRegion: true,
            child: Text(
              localized(
                context,
                "The language changed for this session but could not be saved. Select it again to retry.",
                "Dil bu oturum için değişti ancak kaydedilemedi. Yeniden denemek için tekrar seçin.",
              ),
              key: const Key("app-language-write-failure"),
              style: hankenText(size: OstinatoType.captionPlus, height: 1.5),
            ),
          ),
        ],
      ],
    ),
  );
}

/// FK2: "listen to my own recording", off until the learner turns it on.
class OwnRecordingSettingCard extends StatefulWidget {
  const OwnRecordingSettingCard({super.key, required this.preference});
  final OwnRecordingPreference preference;

  @override
  State<OwnRecordingSettingCard> createState() =>
      OwnRecordingSettingCardState();
}

class OwnRecordingSettingCardState extends State<OwnRecordingSettingCard> {
  bool _on = false;
  bool _loaded = false;
  bool _saveFailed = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final on = await widget.preference.read();
    if (mounted) {
      setState(() {
        _on = on;
        _loaded = true;
      });
    }
  }

  Future<void> _set(bool on) async {
    setState(() {
      _on = on;
      _saveFailed = false;
    });
    try {
      await widget.preference.write(on);
    } on Object {
      if (mounted) {
        setState(() {
          _on = !on;
          _saveFailed = true;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = OstinatoPalette.of(context);
    return Container(
      key: const Key('settings-own-recording'),
      padding: const EdgeInsets.all(OstinatoSpace.lgPlus),
      decoration: BoxDecoration(
        color: palette.controlSurface,
        borderRadius: BorderRadius.circular(OstinatoRadius.xlMinus),
        border: Border.all(color: palette.glassBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          // DEN-AE-28: title and switch are one control for a screen reader
          // (same pattern as the display switches below).
          MergeSemantics(
            child: Row(
              children: [
                Expanded(
                  child: kicker(uiText(context, OwnRecordingCopy.settingTitle)),
                ),
                Switch(
                  key: const Key('settings-own-recording-switch'),
                  value: _on,
                  onChanged: _loaded ? _set : null,
                ),
              ],
            ),
          ),
          const SizedBox(height: OstinatoSpace.xsPlus),
          Text(
            uiText(context, OwnRecordingCopy.settingBody),
            style: hankenText(
              size: OstinatoType.smallPlus,
              height: 1.55,
              color: palette.textBody,
            ),
          ),
          if (_saveFailed) ...[
            const SizedBox(height: OstinatoSpace.sm),
            Text(
              uiText(context, OwnRecordingCopy.settingSaveFailed),
              style: hankenText(
                size: OstinatoType.caption,
                color: palette.warnInk,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// OST-131: reset of lesson progress and self-checks on this device, behind a
/// confirmation that says plainly it cannot be undone. Damaged-file copies
/// (`.corrupt-*`) are not touched here.
class ProgressResetSettingCard extends StatelessWidget {
  const ProgressResetSettingCard({super.key, this.resetProgress});

  final Future<void> Function(String? accountUserId)? resetProgress;

  /// Wipes the course files of [accountUserId] (null = this device's local
  /// account); [everywhere]: also its progress in the account
  /// ([AccountProgress.reset]). [directoryProvider] is for tests; the app uses
  /// its support directory.
  static Future<void> resetDevice(
    String? accountUserId, {
    bool everywhere = false,
    Future<Directory> Function()? directoryProvider,
  }) async {
    await AccountProgress(
      accountUserId,
      directoryProvider: directoryProvider,
    ).reset(everywhere: everywhere);
    // O2-079: so do the bar that comes back and its results.
    await FileGhostStore(
      accountUserId: accountUserId,
      directoryProvider: directoryProvider,
    ).forgetRepeats();
    if (accountUserId != null) noteUsage(UsageMoment.progressDeleted);
    // OST-080: the local ear weak-point record goes with the progress.
    await EarWeakPointsStore(
      accountUserId: accountUserId,
      directoryProvider: directoryProvider,
    ).reset();
    // O2-155: the own pitches and range go too; a running rest stays.
    await VoiceStore(
      accountUserId: accountUserId,
      directoryProvider: directoryProvider,
    ).reset();
  }

  Future<void> _ask(BuildContext context) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final accountUserId = AccountScope.maybeOf(context)?.currentUserId;
    final sync = AccountScope.maybeOf(context)?.connection?.progressSync;
    // What the dialog says is what happens, whatever changes meanwhile.
    final everywhere =
        accountUserId != null &&
        sync != null &&
        await sync.isOnFor(accountUserId);
    if (!context.mounted) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        scrollable: true,
        title: Text(uiText(dialog, SettingsCopy.progressResetTitle)),
        content: Text(
          uiText(
            dialog,
            everywhere
                ? ProgressSyncCopy.resetEverywhereBody
                : SettingsCopy.progressResetBody,
          ),
          key: const Key('progress-reset-body'),
        ),
        actions: <Widget>[
          TextButton(
            key: const Key('progress-reset-cancel'),
            autofocus: true,
            onPressed: () => Navigator.of(dialog).pop(false),
            child: Text(uiText(dialog, SettingsCopy.progressResetCancel)),
          ),
          TextButton(
            key: const Key('progress-reset-confirm'),
            onPressed: () => Navigator.of(dialog).pop(true),
            child: Text(uiText(dialog, SettingsCopy.progressResetConfirm)),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    final copy = context;
    try {
      await (resetProgress?.call(accountUserId) ??
          resetDevice(accountUserId, everywhere: everywhere));
      // The deletion marks are written: now they can go to the account.
      if (sync != null) unawaited(sync.sync());
      if (copy.mounted) {
        messenger?.showSnackBar(
          SnackBar(content: Text(uiText(copy, SettingsCopy.progressResetDone))),
        );
      }
    } on Object {
      if (copy.mounted) {
        messenger?.showSnackBar(
          SnackBar(
            content: Text(uiText(copy, SettingsCopy.progressResetFailed)),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = OstinatoPalette.of(context);
    return Container(
      key: const Key('settings-progress-reset-card'),
      padding: const EdgeInsets.all(OstinatoSpace.lgPlus),
      decoration: BoxDecoration(
        color: palette.controlSurface,
        borderRadius: BorderRadius.circular(OstinatoRadius.xlMinus),
        border: Border.all(color: palette.glassBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            uiText(context, SettingsCopy.progressResetTitle),
            key: const Key('settings-progress-reset-title'),
            style: hankenText(
              size: OstinatoType.bodyPlus,
              weight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: OstinatoSpace.smPlus),
          OutlinedButton(
            key: const Key('settings-progress-reset'),
            onPressed: () => _ask(context),
            child: Text(
              uiText(context, SettingsCopy.progressResetConfirm),
              key: const Key('settings-progress-reset-label'),
            ),
          ),
        ],
      ),
    );
  }
}

/// FK4 (F2.7): left-handed strip and colour-blind-safe colours, both off
/// until the learner turns them on. Changes apply to practice screens at once.
class PracticeDisplaySettingCard extends StatelessWidget {
  const PracticeDisplaySettingCard({super.key, required this.controller});
  final PracticeDisplayController controller;

  @override
  Widget build(BuildContext context) {
    final palette = OstinatoPalette.of(context);
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final settings = controller.settings;
        Widget toggle({
          required Key key,
          required UiCopy title,
          required UiCopy body,
          required bool value,
          required Future<void> Function(bool) onChanged,
        }) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            MergeSemantics(
              child: Row(
                children: [
                  Expanded(child: kicker(uiText(context, title))),
                  Switch(
                    key: key,
                    value: value,
                    onChanged: (v) => unawaited(onChanged(v)),
                  ),
                ],
              ),
            ),
            const SizedBox(height: OstinatoSpace.xsPlus),
            Text(
              uiText(context, body),
              style: hankenText(
                size: OstinatoType.smallPlus,
                height: 1.55,
                color: palette.textBody,
              ),
            ),
          ],
        );
        return Container(
          key: const Key('settings-practice-display'),
          padding: const EdgeInsets.all(OstinatoSpace.lgPlus),
          decoration: BoxDecoration(
            color: palette.controlSurface,
            borderRadius: BorderRadius.circular(OstinatoRadius.xlMinus),
            border: Border.all(color: palette.glassBorder),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              toggle(
                key: const Key('settings-left-handed-switch'),
                title: PracticeDisplayCopy.leftHandedTitle,
                body: PracticeDisplayCopy.leftHandedBody,
                value: settings.leftHanded,
                onChanged: controller.setLeftHanded,
              ),
              const SizedBox(height: OstinatoSpace.mdPlus),
              toggle(
                key: const Key('settings-color-blind-switch'),
                title: PracticeDisplayCopy.colorBlindTitle,
                body: PracticeDisplayCopy.colorBlindBody,
                value: settings.colorBlindSafe,
                onChanged: controller.setColorBlindSafe,
              ),
              if (controller.saveFailed) ...[
                const SizedBox(height: OstinatoSpace.sm),
                Text(
                  uiText(context, OwnRecordingCopy.settingSaveFailed),
                  key: const Key('settings-practice-display-save-failed'),
                  style: hankenText(
                    size: OstinatoType.caption,
                    color: palette.warnInk,
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _SettingsCard extends StatelessWidget {
  const _SettingsCard({required this.title, required this.body});
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(OstinatoSpace.lgPlus),
    decoration: BoxDecoration(
      color: OstinatoPalette.of(context).controlSurface,
      borderRadius: BorderRadius.circular(OstinatoRadius.xlMinus),
      border: Border.all(color: OstinatoPalette.of(context).glassBorder),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        kicker(title),
        const SizedBox(height: OstinatoSpace.smPlus),
        Text(
          body,
          style: hankenText(
            size: OstinatoType.smallPlus,
            height: 1.55,
            color: OstinatoPalette.of(context).textBody,
          ),
        ),
      ],
    ),
  );
}
