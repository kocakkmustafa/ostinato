import 'package:supabase_flutter/supabase_flutter.dart' show LocalStorage;

import 'session_install_guard.dart' show SessionInstallMarkerStore;
import 'session_secure_store.dart';

/// Supabase's session record in the platform secure store instead of
/// NSUserDefaults / SharedPreferences (OST-058, DEN-GV-04): the iOS Keychain
/// item is `ThisDeviceOnly`, so it is not part of an iCloud/iTunes backup.
///
/// Same key as Supabase's default store, so an app that selects this store
/// can read what it wrote. Every platform failure becomes a
/// [SessionStoreException] with a fixed text: no session value, no host error
/// message ever leaves this class.
///
/// A record that cannot be deleted must not come back after a sign-out: the
/// install [marker] is then taken away, so the next launch treats the record as
/// a leftover and purges it before use (O2-058). A later successful write
/// replaces the record and puts the marker back.
final class KeychainSessionStorage extends LocalStorage {
  KeychainSessionStorage({
    required SessionSecureStore store,
    required this.persistSessionKey,
    this.marker,
  }) : _store = store;

  final SessionSecureStore _store;
  final String persistSessionKey;
  final SessionInstallMarkerStore? marker;
  bool _undeleted = false;

  @override
  Future<void> initialize() async {}

  @override
  Future<bool> hasAccessToken() async => (await accessToken()) != null;

  @override
  Future<String?> accessToken() =>
      _guard('read', () => _store.read(persistSessionKey));

  @override
  Future<void> persistSession(String persistSessionString) async {
    await _guard(
      'write',
      () => _store.write(persistSessionKey, persistSessionString),
    );
    if (!_undeleted) return;
    try {
      await marker?.markSet();
      _undeleted = false;
    } catch (_) {
      // Without the marker the next launch asks for a new sign-in.
    }
  }

  @override
  Future<void> removePersistedSession() async {
    try {
      await _guard('delete', () => _store.delete(persistSessionKey));
    } on SessionStoreException {
      _undeleted = true;
      try {
        await marker?.clear();
      } catch (_) {
        // The delete failure below is the one to report.
      }
      rethrow;
    }
  }

  Future<T> _guard<T>(String operation, Future<T> Function() action) async {
    try {
      return await action();
    } catch (_, stack) {
      Error.throwWithStackTrace(SessionStoreException(operation), stack);
    }
  }
}
