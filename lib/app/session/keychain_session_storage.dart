import 'package:supabase_flutter/supabase_flutter.dart' show LocalStorage;

import 'session_secure_store.dart';

/// Supabase's session record in the platform secure store instead of
/// NSUserDefaults / SharedPreferences (OST-058, DEN-GV-04): the iOS Keychain
/// item is `ThisDeviceOnly`, so it is not part of an iCloud/iTunes backup.
///
/// Same key as Supabase's default store, so an app that selects this store
/// can read what it wrote. Every platform failure becomes a
/// [SessionStoreException] with a fixed text: no session value, no host error
/// message ever leaves this class.
final class KeychainSessionStorage extends LocalStorage {
  KeychainSessionStorage({
    required SessionSecureStore store,
    required this.persistSessionKey,
  }) : _store = store;

  final SessionSecureStore _store;
  final String persistSessionKey;

  @override
  Future<void> initialize() async {}

  @override
  Future<bool> hasAccessToken() async => (await accessToken()) != null;

  @override
  Future<String?> accessToken() =>
      _guard('read', () => _store.read(persistSessionKey));

  @override
  Future<void> persistSession(String persistSessionString) => _guard(
    'write',
    () => _store.write(persistSessionKey, persistSessionString),
  );

  @override
  Future<void> removePersistedSession() =>
      _guard('delete', () => _store.delete(persistSessionKey));

  Future<T> _guard<T>(String operation, Future<T> Function() action) async {
    try {
      return await action();
    } catch (_, stack) {
      Error.throwWithStackTrace(SessionStoreException(operation), stack);
    }
  }
}
