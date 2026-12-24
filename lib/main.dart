import 'dart:async' show unawaited;

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, visibleForTesting;
import 'package:flutter/material.dart';
import 'package:motion_account/motion_account.dart' show MotionAccountRuntime;

import 'app/content.dart';
import 'app/cue_text.dart';
import 'app/app_locale.dart';
import 'app/app_locale_preferences.dart';
import 'app/account_connection.dart';
import 'app/camera_session.dart';
import 'app/crash_report/account_crash_report_consent.dart';
import 'app/crash_report/crash_report.dart';
import 'app/crash_report/crash_report_release.dart';
import 'app/crash_report/crash_report_restriction.dart';
import 'app/crash_report/crash_report_setting_card.dart' show CrashReportScope;
import 'app/audio/practice_audio_root.dart';
import 'app/design/app_scope.dart';
import 'app/design/busy.dart';
import 'app/app_theme.dart';
import 'app/design/ostinato_theme.dart' show ostinatoAppBuilder;
import 'app/design/ostinato_tokens.dart';
import 'app/membership_resume.dart';
import 'app/midi/midi_keyboard_host.dart';
import 'app/app_theme_preferences.dart';
import 'app/onboarding_store.dart';
import 'app/practice/display/practice_display_preferences.dart';
import 'app/practice/own_recording/own_recording_launch_sweep.dart';
import 'app/motion_account_bootstrap.dart';
import 'app/ostinato_identity_gate.dart';
import 'app/first_minutes/first_three_minutes_screen.dart';
import 'app/practice/loop/reference_listen.dart' show ReferencePlaybackPort;
import 'app/stage/stage_home_screen.dart';
import 'app/stage/stage_intro_screen.dart';
import 'app/ostinato_release_policy.dart' show ostinatoUsageEventsInBuild;
import 'app/recommended_update.dart';
import 'app/usage_events/usage_event_release.dart';
import 'app/screens/onboarding_screen.dart';

/// Kabuk YALNIZ kablolama (Gravita G-100 deseni). Burada hüküm yok: eşik,
/// bant, bastırma, dürüst hâller — hepsi `packages/ostinato_posture`da ve
/// testte. Bir sayı buraya sızarsa test edilemez hâle gelir.
Future<void> main() => startOstinato();

/// The whole start-up behind [main]. Only the device-free integration run
/// (`test/integration_host/`) passes [startAccount]: a test build carries no
/// account configuration, so without it `main()` can only show the failure
/// page.
@visibleForTesting
Future<void> startOstinato({
  Future<(MotionAccountRuntime, AccountConnection)> Function() startAccount =
      initializeMotionAccount,
}) async {
  WidgetsFlutterBinding.ensureInitialized();
  // D-5 (OST-007): while the sender flag is closed, consent answers no and
  // the sender sends nothing; see buildReleaseCrashReporter.
  final crashConsent = AccountCrashReportConsent();
  final crashReporter = buildReleaseCrashReporter(
    storedConsent: crashConsent,
    isRestricted: deviceIsRestricted,
    appVersion: ostinatoAppVersion,
    platform: defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android',
    deviceToken: newCrashDeviceToken(),
  )..install();
  sweepOwnRecordingOnLaunch();
  final theme = AppThemeController();
  final themeReady = theme.load();
  // FK4: left-handed strip + colour-blind palette, read once at start.
  final practiceDisplay = PracticeDisplayController();
  final practiceDisplayReady = practiceDisplay.load();
  try {
    final (runtime, accountConnection) = await startAccount();
    // Also with the flag closed: a yes never outlives a sign-out (O2-098).
    crashConsent.follow(
      userId: runtime.userId,
      phase: runtime.phase,
      sessionUserId: () => runtime.account.currentUser?.id,
      ageStatus: runtime.account.ageStatus,
    );
    // O2-131: closed; a release build leaves it out.
    final usageConsent = ostinatoUsageEventsInBuild
        ? startUsageEvents(
            userId: runtime.userId,
            phase: runtime.phase,
            sessionUserId: () => runtime.account.currentUser?.id,
            ageStatus: runtime.account.ageStatus,
          )
        : null;
    bindCameraResourceAdmission(accountConnection.resourceAdmission);
    // OST-119 (b): the app's single purchase listener lives from launch.
    accountConnection.startPurchaseListener?.call();
    await themeReady;
    await practiceDisplayReady;
    runApp(
      AppThemeHost(
        controller: theme,
        child: PracticeDisplayHost(
          controller: practiceDisplay,
          child: AppLocaleHost(
            child: OstinatoAudioRoot(
              userId: runtime.userId,
              phase: runtime.phase,
              passwordRecovery: accountConnection.passwordRecovery,
              identityBoundary: accountConnection.identityBoundary,
              resourceAdmission: accountConnection.resourceAdmission,
              disposeAccountBinding: accountConnection.disposeBinding,
              builder: (audioNavigatorHost) => OstinatoIdentityGate(
                runtime: runtime,
                removalReceipts: accountConnection.removalReceipts,
                child: CrashReportScope(
                  choice: crashConsent,
                  usage: usageConsent,
                  child: MidiKeyboardHost(
                    child: OstinatoApp(
                      accountConnection: accountConnection,
                      audioNavigatorHost: audioNavigatorHost,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  } on Object catch (error, stack) {
    crashReporter.reportStartupFailure(error, stack);
    await themeReady;
    runApp(
      AppThemeHost(
        controller: theme,
        child: const AppLocaleHost(child: AccountStartupFailure()),
      ),
    );
  }
}

class OstinatoApp extends StatefulWidget {
  /// [store] enjekte edilebilir: widget testinde `path_provider` platform
  /// kanalı yok ve "ilk açılış" ile "ikinci açılış" AYRI ölçülebilir iki
  /// durum olmalı (bkz. `onboarding_store.dart` gerekçesi).
  const OstinatoApp({
    super.key,
    this.store = const FileOnboardingStore(),
    this.accountConnection,
    PracticeAudioNavigatorHost? audioNavigatorHost,
  }) : _audioNavigatorHost = audioNavigatorHost;

  final OnboardingStore store;
  final AccountConnection? accountConnection;

  // Route widgets cannot read the root authority through an inherited scope.
  final PracticeAudioNavigatorHost? _audioNavigatorHost;

  @override
  State<OstinatoApp> createState() => _OstinatoAppState();
}

typedef _Boot = (
  ContentRepository,
  CueTextResolver,
  bool onboarded,
  bool introPending,
);

class _OstinatoAppState extends State<OstinatoApp> {
  late ({String? userId, bool recovery}) _accountNavigationState;
  int _navigationEpoch = 0;

  /// Outlives the new navigator of an account change inside this state. A
  /// sign-in or sign-out behind [OstinatoIdentityGate] builds a new app state
  /// and with it a new session: there the stored marks decide, not this.
  final FirstRunSession _firstRun = FirstRunSession();

  @override
  void initState() {
    super.initState();
    _observeAccount();
  }

  void _observeAccount() {
    final account = widget.accountConnection;
    bindCameraResourceAdmission(account?.resourceAdmission);
    _accountNavigationState = (
      userId: account?.userId.value,
      recovery: account?.passwordRecovery?.value ?? false,
    );
    account?.userId.addListener(_onAccountBoundaryChanged);
    account?.passwordRecovery?.addListener(_onAccountBoundaryChanged);
    account?.identityBoundary?.addListener(_onIdentityBoundaryChanged);
    if (!identical(account?.identityBoundary, account?.resourceAdmission)) {
      account?.resourceAdmission?.addListener(_onIdentityBoundaryChanged);
    }
  }

  void _stopObservingAccount(AccountConnection? account) {
    account?.userId.removeListener(_onAccountBoundaryChanged);
    account?.passwordRecovery?.removeListener(_onAccountBoundaryChanged);
    account?.identityBoundary?.removeListener(_onIdentityBoundaryChanged);
    if (!identical(account?.identityBoundary, account?.resourceAdmission)) {
      account?.resourceAdmission?.removeListener(_onIdentityBoundaryChanged);
    }
  }

  void _onIdentityBoundaryChanged() {
    retireAllCameraOwners();
    setState(() => ++_navigationEpoch);
  }

  void _onAccountBoundaryChanged() {
    final account = widget.accountConnection;
    final next = (
      userId: account?.userId.value,
      recovery: account?.passwordRecovery?.value ?? false,
    );
    if (next == _accountNavigationState) return;
    retireAllCameraOwners();
    // Preserve every boundary event, including A → null → A or recovery
    // enter/exit before a frame. A final-value key alone misses those events.
    setState(() {
      _accountNavigationState = next;
      ++_navigationEpoch;
    });
  }

  @override
  void didUpdateWidget(OstinatoApp oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.accountConnection, widget.accountConnection)) {
      final oldState = _accountNavigationState;
      final boundaryChanged =
          !identical(
            oldWidget.accountConnection?.userId,
            widget.accountConnection?.userId,
          ) ||
          !identical(
            oldWidget.accountConnection?.passwordRecovery,
            widget.accountConnection?.passwordRecovery,
          ) ||
          !identical(
            oldWidget.accountConnection?.identityBoundary,
            widget.accountConnection?.identityBoundary,
          ) ||
          !identical(
            oldWidget.accountConnection?.resourceAdmission,
            widget.accountConnection?.resourceAdmission,
          );
      _stopObservingAccount(oldWidget.accountConnection);
      _observeAccount();
      if (boundaryChanged || oldState != _accountNavigationState) {
        retireAllCameraOwners();
        ++_navigationEpoch;
      }
    }
  }

  @override
  void dispose() {
    retireAllCameraOwners();
    _stopObservingAccount(widget.accountConnection);
    super.dispose();
  }

  late final Future<_Boot> _load = (() async {
    final repo = await ContentRepository.load();
    final cueText = await CueTextResolver.load();
    final onboarded = await widget.store.isComplete();
    // Only someone who finished the welcome of an earlier version meets a
    // changed home; a new learner starts on it.
    final introPending = onboarded && !await widget.store.stageIntroSeen();
    return (repo, cueText, onboarded, introPending);
  })();

  @override
  Widget build(BuildContext context) {
    // Tests which embed the shell without the app preference host retain
    // MaterialApp's device-locale behavior. Locale changes never own a key.
    final locale = AppLocaleScope.maybeOf(context) == null
        ? null
        : Localizations.localeOf(context);
    return FutureBuilder<_Boot>(
      future: _load,
      builder: (BuildContext ctx, AsyncSnapshot<_Boot> snap) {
        if (snap.hasError) {
          // The library stays closed. Show a useful localized message and a
          // stable support code without exposing raw parser/asset diagnostics.
          const String supportCode = 'CONTENT_LOAD';
          return MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: OstinatoThemes.light,
            darkTheme: OstinatoThemes.dark,
            themeMode: AppThemeScope.modeOf(context),
            themeAnimationDuration: Duration.zero,
            locale: locale,
            localeListResolutionCallback: resolveAppLocales,
            supportedLocales: appSupportedLocales,
            localizationsDelegates: appLocalizationsDelegates,
            builder: ostinatoAppBuilder,
            home: Builder(
              builder: (errorContext) => Scaffold(
                body: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(OstinatoSpace.xl),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Text(
                          localized(
                            errorContext,
                            'Course content could not be loaded. Close and reopen the app. If the problem continues, contact support with the code below.',
                            'Kurs içeriği yüklenemedi. Uygulamayı kapatıp yeniden aç. Sorun sürerse aşağıdaki kodla destek ekibine ulaş.',
                          ),
                          key: const Key('ostinato-content-load-failure'),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: OstinatoSpace.md),
                        Text(
                          localized(
                            errorContext,
                            "Support code: {v0}",
                            "Destek kodu: {v0}",
                            values: {"v0": supportCode},
                          ),
                          key: const Key('ostinato-content-support-code'),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        }
        if (!snap.hasData) {
          return MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: OstinatoThemes.light,
            darkTheme: OstinatoThemes.dark,
            themeMode: AppThemeScope.modeOf(context),
            themeAnimationDuration: Duration.zero,
            locale: locale,
            localeListResolutionCallback: resolveAppLocales,
            supportedLocales: appSupportedLocales,
            localizationsDelegates: appLocalizationsDelegates,
            builder: ostinatoAppBuilder,
            home: const Scaffold(body: Center(child: OstinatoBusy())),
          );
        }
        final (repo, cue, onboarded, introPending) = snap.data!;
        // ContentRepositoryScope MaterialApp'in DIŞINDA: Navigator'ın
        // Overlay'i MaterialApp içinde kurulur, push edilen HER route yeni
        // bir OverlayEntry olarak KARDEŞ eklenir (home'un ALTINA değil).
        // Scope MaterialApp.home'u sarsaydı, push edilen hiçbir ekran onu
        // GÖREMEZDİ — route_path_test.dart bunu ölçtü, main.dart'ta AYNI
        // hata olurdu (LibraryScreen'den herhangi bir dokunuş çökerdi).
        final AccountConnection? account = widget.accountConnection;
        Widget accountApp(String? userId) {
          Widget materialApp(NavigatorObserver? observer) => MaterialApp(
            key: ValueKey<String>('ostinato-account-${userId ?? 'signed-out'}'),
            title: 'Ostinato',
            debugShowCheckedModeBanner: false,
            theme: OstinatoThemes.light,
            darkTheme: OstinatoThemes.dark,
            themeMode: AppThemeScope.modeOf(context),
            themeAnimationDuration: Duration.zero,
            locale: locale,
            localeListResolutionCallback: resolveAppLocales,
            supportedLocales: appSupportedLocales,
            localizationsDelegates: appLocalizationsDelegates,
            builder: ostinatoAppBuilder,
            navigatorObservers: observer == null
                ? const <NavigatorObserver>[]
                : <NavigatorObserver>[observer],
            home: _accountNavigationState.recovery && account != null
                ? Builder(builder: account.pageBuilder)
                // A plan chosen while signed out continues after sign-in,
                // which rebuilds this shell (MembershipResume).
                : MembershipResumeHost(
                    connection: account,
                    userId: userId,
                    child: OstinatoHome(
                      repo: repo,
                      cueText: cue,
                      store: widget.store,
                      alreadyOnboarded: onboarded,
                      stageIntroPending: introPending,
                      session: _firstRun,
                    ),
                  ),
          );
          final navigator = widget._audioNavigatorHost == null
              ? materialApp(null)
              : widget._audioNavigatorHost!.wrap(
                  key: ValueKey<String>(
                    'ostinato-audio-navigator-${userId ?? 'signed-out'}',
                  ),
                  builder: materialApp,
                );
          return ContentRepositoryScope(
            repo: repo,
            cueText: cue,
            child: AccountScope(
              connection: account,
              currentUserId: userId,
              child: KeyedSubtree(
                key: ValueKey<int>(_navigationEpoch),
                child: navigator,
              ),
            ),
          );
        }

        return accountApp(_accountNavigationState.userId);
      },
    );
  }
}

/// What the learner finished while this app state lives. The store may fail to
/// write ([OnboardingStore.markComplete] is silent on purpose); even then
/// nothing is shown twice, until a sign-in or sign-out builds a new state.
class FirstRunSession {
  bool welcomeDone = false;
  bool introDone = false;
  bool firstMinutesDone = false;
}

/// Karşılama mı sahne mi: kabuğun TEK dallanma noktası.
///
/// **Neden `_OstinatoAppState`ten ayrıldı:** bu dalın testi, uygulamanın
/// varlık yüklemesini beklemek ZORUNDA kalmamalı. `OstinatoApp`i pump eden
/// bir test `rootBundle`ın gerçek async'ini beklemek için `runAsync`
/// açmak zorunda kalıyor. **D1 NOTU (2026-08-16):** eski gerekçenin bir
/// yarısı (`runAsync`ın `google_fonts`un `flutter_test` altındaki
/// kaçınılmaz hatasını testi düşüren bir bölgeye taşıması) fontlar
/// paketlenince ORTADAN KALKTI — ama `rootBundle` async'i hâlâ gerçek,
/// ayrım o yüzden BOZULMADI.
///
/// Bu ayrım o kırmızıyı düzeltmiyor, İMKÂNSIZ kılıyor (aile dersi #7):
/// dallanma artık yüklenmiş bağımlılıkları alan saf bir widget, ve bu kod
/// tabanının geri kalanıyla AYNI şekilde — hazır `repo` ile pump edilerek —
/// sınanıyor.
class OstinatoHome extends StatefulWidget {
  const OstinatoHome({
    super.key,
    required this.repo,
    required this.cueText,
    required this.store,
    required this.alreadyOnboarded,
    this.firstMinutesPortBuilder,
    this.stageHomeBuilder,
    this.stageIntroPending = false,
    this.session,
  });

  final ContentRepository repo;
  final CueTextResolver cueText;
  final OnboardingStore store;
  final bool alreadyOnboarded;

  /// Tests give the first minutes a silent playback path.
  final ReferencePlaybackPort? Function(BuildContext)? firstMinutesPortBuilder;

  /// Tests replace the stage (fake catalog, fake audio); null = the real one.
  final Widget Function(BuildContext)? stageHomeBuilder;

  /// O2-072: an earlier version's learner has not seen [StageIntroScreen] yet.
  final bool stageIntroPending;

  /// The app state keeps one while it lives; null = this widget's own.
  final FirstRunSession? session;

  @override
  State<OstinatoHome> createState() => _OstinatoHomeState();
}

class _OstinatoHomeState extends State<OstinatoHome> {
  late final FirstRunSession _session = widget.session ?? FirstRunSession();
  bool _openLibrary = false;

  void _introDone({bool openLibrary = false}) {
    unawaited(widget.store.markStageIntroSeen());
    setState(() {
      _session.introDone = true;
      _openLibrary = openLibrary;
    });
  }

  @override
  Widget build(BuildContext context) {
    // Karşılama `home` İÇİNDE değiştirilir, push edilmez: geri yığınında
    // bırakılan bir onboarding'e kullanıcı geri düğmesiyle DÖNEBİLİR, ve
    // bitirdiği bir akışa dönmek "bitmedi mi?" der.
    if (!widget.alreadyOnboarded && !_session.welcomeDone) {
      return OnboardingScreen(
        repo: widget.repo,
        store: widget.store,
        onFinished: () => setState(() => _session.welcomeDone = true),
      );
    }
    // O2-074: once, on the first launch only. The welcome has written its
    // marker by now, so the next launch goes straight to the stage.
    if (!widget.alreadyOnboarded && !_session.firstMinutesDone) {
      return FirstThreeMinutesScreen(
        portBuilder: widget.firstMinutesPortBuilder,
        onDone: () => setState(() => _session.firstMinutesDone = true),
      );
    }
    if (widget.stageIntroPending && !_session.introDone) {
      return StageIntroScreen(
        onDone: _introDone,
        onOpenLibrary: () => _introDone(openLibrary: true),
      );
    }
    return widget.stageHomeBuilder?.call(context) ??
        StageHomeScreen(openLibraryOnStart: _openLibrary);
  }
}
