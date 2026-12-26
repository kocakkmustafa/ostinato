// OST-058: the production starter hands Core the session store the app chose.
// No Supabase, no device: Core's initializer is a fake. On the test host
// (not iOS/Android, and no build-time URL) the app keeps Supabase's default,
// i.e. `sessionStorage` is null.
import 'dart:io';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_test/flutter_test.dart';
import 'package:motion_account/motion_account.dart';
import 'package:ostinato/app/motion_account_bootstrap.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show LocalStorage;

void main() {
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('ost058_start'));
  tearDown(() => dir.deleteSync(recursive: true));

  test('session-store events are logged as the fixed code only', () {
    final lines = <String?>[];
    final original = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) => lines.add(message);
    addTearDown(() => debugPrint = original);
    logSessionStoreEvent('marker_write_failed');
    expect(lines, ['session_store: marker_write_failed']);
  });

  test(
    'host without a secure store: Core gets no sessionStorage (default)',
    () async {
      final calls = <Map<String, Object?>>[];
      Future<MotionAccountRuntime> fake({
        required String url,
        required String publishableKey,
        required MotionApp app,
        required String emailRedirectTo,
        required Future<void> Function(String userId) onDeletedAccount,
        required Future<Iterable<String>> Function() localAccountIds,
        MotionMembershipCache? membershipCache,
        LocalStorage? sessionStorage,
        MotionLastConfirmationStore? lastConfirmationStore,
      }) {
        calls.add({
          'app': app,
          'redirect': emailRedirectTo,
          'cache': membershipCache,
          'storage': sessionStorage,
        });
        throw StateError('stop: runtime is not started in this test');
      }

      final cache = MotionMembershipCache(store: MotionMemoryMembershipStore());
      await expectLater(
        startMotionRuntime(
          supportRoot: dir,
          onDeletedAccount: (_) async {},
          localAccountIds: () async => const <String>[],
          membershipCache: cache,
          initialize: fake,
        ),
        throwsStateError,
      );

      expect(calls, hasLength(1));
      expect(calls.single['app'], MotionApp.ostinato);
      expect(calls.single['redirect'], 'com.yulalab.ostinato://auth/callback');
      expect(calls.single['cache'], same(cache));
      expect(calls.single['storage'], isNull);
      // Nothing was written: the guard never ran on an unsupported platform.
      expect(dir.listSync(), isEmpty);
    },
  );

  test('O2-060: the session of a cut sign-out never reaches Core', () async {
    LocalStorage? given;
    Future<MotionAccountRuntime> fake({
      required String url,
      required String publishableKey,
      required MotionApp app,
      required String emailRedirectTo,
      required Future<void> Function(String userId) onDeletedAccount,
      required Future<Iterable<String>> Function() localAccountIds,
      MotionMembershipCache? membershipCache,
      LocalStorage? sessionStorage,
      MotionLastConfirmationStore? lastConfirmationStore,
    }) {
      given = sessionStorage;
      throw StateError('stop: runtime is not started in this test');
    }

    Future<void> start(LocalStorage storage, List<String> left) => expectLater(
      startMotionRuntime(
        supportRoot: dir,
        onDeletedAccount: (_) async {},
        localAccountIds: () async => const <String>[],
        membershipCache: MotionMembershipCache(),
        leftSessions: left,
        storage: storage,
        initialize: fake,
      ),
      throwsStateError,
    );

    final storage = _OneSession();
    await start(storage, const []);
    expect(given, same(storage));
    expect(await given!.accessToken(), isNotNull);
    await start(storage, ['a']);
    expect(await given!.hasAccessToken(), isFalse);
    expect(storage.session, isNull);
  });
}

final class _OneSession extends LocalStorage {
  String? session = '{"user":{"id":"a"}}';
  @override
  Future<void> initialize() async {}
  @override
  Future<bool> hasAccessToken() async => session != null;
  @override
  Future<String?> accessToken() async => session;
  @override
  Future<void> persistSession(String value) async => session = value;
  @override
  Future<void> removePersistedSession() async => session = null;
}
