import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:integration_test/integration_test.dart';
import 'package:motion_account/motion_account.dart';
import 'package:ostinato/app/account_connection.dart';
import 'package:ostinato/app/motion_account_bootstrap.dart';
import 'package:ostinato/app/onboarding_store.dart';
import 'package:ostinato/app/ostinato_release_policy.dart';
import 'package:ostinato/app/screens/library_screen.dart';
import 'package:ostinato/app/screens/settings_screen.dart';
import 'package:ostinato/app/stage/stage_home_screen.dart';
import 'package:ostinato/main.dart' as production;
import 'package:path_provider/path_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    show LocalStorage, Supabase;

import '../../test/support/account_delete_fixture.dart';

/// Harness of the screen tests (OS-01): the production app, started against a
/// made-up account server. Nothing reaches a network or a real account.
///
/// Runs on an emulator or simulator (`.github/workflows/screen-tests.yml`) and
/// headless on every pull request (`test/integration_host/`).
///
/// A new journey: a function that takes a [Journey], listed in
/// `integration_test/screen_journeys.dart`.
class Journey {
  Journey(this.tester);

  final WidgetTester tester;

  /// The made-up server: set its answers before [start].
  final server = AccountDeleteTransport();

  /// Lies around the app's own store of the last confirmation, when a journey
  /// needs a slow device: set before [start].
  MotionLastConfirmationStore Function(MotionLastConfirmationStore own)?
  confirmations;

  static bool get onDevice => Platform.isAndroid || Platform.isIOS;
  // Android: the binding takes the image surface back after each test.
  bool _surfaceConverted = false;

  // The closed parent path (no build opens it) and the closed age question at
  // the opening (O2-057), for this journey only.
  bool _parentPath = false;
  bool _ageQuestion = false;

  // Empty unless a journey signs in and keeps the session ([keepSession]).
  LocalStorage _session = _NoSession();

  /// Starts the app on an empty install. [welcomed]: as a person who finished
  /// the welcome earlier, so the stage opens at once. [parentPath]: the app as
  /// it would be with the parent path open and the age question switched on.
  /// [ageQuestion]: the age question alone, or off beside the parent path.
  /// [keepSession]: a sign-in is still there after [restart], as on a device.
  Future<void> start({
    bool welcomed = false,
    bool parentPath = false,
    bool? ageQuestion,
    bool keepSession = false,
  }) async {
    _parentPath = parentPath;
    _ageQuestion = ageQuestion ?? parentPath;
    _session = keepSession ? _KeptSession() : _NoSession();
    // Only the test app's own folders on a test device; on the host they are
    // new temporary folders already.
    for (final folder in [
      await getApplicationSupportDirectory(),
      await getApplicationDocumentsDirectory(),
    ]) {
      if (!folder.existsSync()) continue;
      for (final entry in folder.listSync()) {
        // The engine's own copy of the assets stays.
        if (entry.path.endsWith('flutter_assets')) continue;
        entry.deleteSync(recursive: true);
      }
    }
    if (welcomed) {
      const store = FileOnboardingStore();
      await store.markComplete();
      await store.markStageIntroSeen();
    }
    await _boot();
  }

  /// Closes the app and opens it again: what the device keeps stays.
  Future<void> restart() async {
    await close();
    await _boot();
  }

  Future<void> _boot() async {
    await tester.runAsync(
      () => http.runWithClient(
        () => production.startOstinato(startAccount: _account),
        () => MockClient(server.handle),
      ),
    );
    await settle();
  }

  Future<(MotionAccountRuntime, AccountConnection)> _account() async =>
      initializeMotionAccount(
        sessionStorage: _session,
        parentalConsentEnabled: _parentPath,
        ageQuestionAtOpening: _ageQuestion || ostinatoAgeQuestionAtOpening,
        initializeRuntime:
            ({
              required url,
              required publishableKey,
              required app,
              required emailRedirectTo,
              required onDeletedAccount,
              required localAccountIds,
              membershipCache,
              sessionStorage,
              lastConfirmationStore,
            }) => MotionAccountRuntime.initialize(
              url: 'http://127.0.0.1:9',
              publishableKey: 'screen-test-placeholder',
              app: app,
              emailRedirectTo: emailRedirectTo,
              onDeletedAccount: onDeletedAccount,
              localAccountIds: localAccountIds,
              membershipCache: membershipCache,
              sessionStorage: _session,
              lastConfirmationStore: lastConfirmationStore == null
                  ? null
                  : confirmations?.call(lastConfirmationStore) ??
                        lastConfirmationStore,
            ),
      );

  /// Takes the app down, so the next journey starts its own.
  Future<void> close() async {
    await tester.pumpWidget(const SizedBox());
    await settle();
    await tester.pump(const Duration(seconds: 4));
    await tester.runAsync(Supabase.instance.dispose);
  }

  /// Real time and frames pass; `pumpAndSettle` never ends on a moving screen.
  Future<void> settle([int rounds = 8]) async {
    for (var i = 0; i < rounds; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> until(Finder finder, String what) async {
    for (var i = 0; i < 300 && finder.evaluate().isEmpty; i++) {
      await settle(1);
    }
    expect(finder, findsWidgets, reason: what);
  }

  /// Taps what the person can reach, after a scroll when needed.
  Future<void> tap(Finder finder, String what) async {
    for (var i = 0; i < 100 && finder.hitTestable().evaluate().isEmpty; i++) {
      if (finder.evaluate().isNotEmpty) {
        await tester.ensureVisible(finder.first);
      }
      await settle(1);
    }
    expect(finder.hitTestable(), findsWidgets, reason: what);
    // The zone of the made-up server: the deletion dialog checks the password
    // with a connection of its own, opened by the tap.
    await http.runWithClient(
      () => tester.tap(finder.hitTestable().first),
      () => MockClient(server.handle),
    );
    await settle(3);
  }

  /// Drags the list of [page] until [finder] is built (lists are lazy).
  Future<void> scrollTo(Finder finder, Finder page) async {
    final list = find.descendant(of: page, matching: find.byType(Scrollable));
    await until(list, 'the page has a list');
    for (var i = 0; i < 150 && finder.evaluate().isEmpty; i++) {
      await tester.drag(list.first, const Offset(0, -150));
      await settle(1);
    }
    expect(finder, findsWidgets, reason: 'found by scrolling');
    await tester.ensureVisible(finder.first);
    await settle(2);
  }

  /// Stage, library, settings: the way a person takes.
  Future<void> openSettings() async {
    await tap(find.byKey(const Key('stage-handle-other')), 'another practice');
    await tap(find.byKey(const Key('stage-library-entry')), 'the library');
    await until(find.byType(LibraryScreen), 'the library opens');
    await tap(find.text('⚙'), 'settings');
    await until(find.byType(SettingsScreen), 'settings open');
  }

  /// Settings, then the account button; found by place, so in every language.
  Future<void> openAccount() async {
    await until(find.byType(StageHomeScreen), 'the stage is open');
    await openSettings();
    final button = find.byKey(const Key('settings-account'));
    await scrollTo(button, find.byType(SettingsScreen));
    await tap(button, 'the account page');
    await until(find.byType(MotionAccountPage), 'the account page opens');
  }

  /// Fills the first fields of [fields] in order. A device's keyboard shrinks
  /// the page and a lazy list drops what left it, so it is closed each time.
  Future<void> fill(Finder fields, List<String> texts) async {
    for (final (index, text) in texts.indexed) {
      for (var i = 0; i < 100 && fields.evaluate().length <= index; i++) {
        await settle(1);
      }
      expect(
        fields.evaluate().length,
        greaterThan(index),
        reason: 'field ${index + 1} is on the page',
      );
      await tester.enterText(fields.at(index), text);
      FocusManager.instance.primaryFocus?.unfocus();
      await settle(5);
    }
  }

  /// Opens a list of numbers and picks one, as a person does.
  Future<void> choose(Finder field, String value) async {
    await tap(field, 'open the list for $value');
    final item = find.text(value).hitTestable();
    for (var i = 0; i < 60 && item.evaluate().isEmpty; i++) {
      await tester.drag(find.byType(Scrollable).last, const Offset(0, -200));
      await settle(1);
    }
    await tap(find.text(value).last, 'pick $value');
  }

  /// A picture for the person who reads the run; only on a device.
  Future<void> picture(String name) async {
    expect(tester.takeException(), isNull, reason: 'before picture $name');
    if (!onDevice) return;
    final binding = IntegrationTestWidgetsFlutterBinding.instance;
    if (Platform.isAndroid && !_surfaceConverted) {
      await binding.convertFlutterSurfaceToImage();
      _surfaceConverted = true;
    }
    await tester.pump();
    await binding.takeScreenshot(name);
  }
}

/// A journey as a test of its own.
void journey(String name, Future<void> Function(Journey) body) {
  testWidgets(name, (tester) async {
    final j = Journey(tester);
    try {
      await body(j);
      expect(tester.takeException(), isNull);
    } finally {
      // Also after a red journey, or the next one cannot start the app.
      await j.close();
    }
  });
}

/// The session of one journey, kept over [Journey.restart] and nowhere else.
class _KeptSession extends LocalStorage {
  String? _value;

  @override
  Future<void> initialize() async {}
  @override
  Future<bool> hasAccessToken() async => _value != null;
  @override
  Future<String?> accessToken() async => _value;
  @override
  Future<void> persistSession(String persistSessionString) async =>
      _value = persistSessionString;
  @override
  Future<void> removePersistedSession() async => _value = null;
}

/// No session is kept between journeys.
class _NoSession extends LocalStorage {
  @override
  Future<void> initialize() async {}
  @override
  Future<bool> hasAccessToken() async => false;
  @override
  Future<String?> accessToken() async => null;
  @override
  Future<void> persistSession(String persistSessionString) async {}
  @override
  Future<void> removePersistedSession() async {}
}
