/// Raised by the session stores when the platform secure store fails.
///
/// The text is a FIXED operation name. The platform error is deliberately not
/// carried: its message could contain the session value, and Supabase logs
/// any storage error it catches (OST-058).
final class SessionStoreException implements Exception {
  const SessionStoreException(this.operation);

  /// One of `read`, `write`, `delete`.
  final String operation;

  @override
  String toString() => 'SessionStoreException($operation)';
}

/// The small key-value surface the session store needs from the platform's
/// secure storage (iOS Keychain / Android Keystore-backed). A missing key
/// reads as null and deleting it is not an error.
abstract interface class SessionSecureStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}
