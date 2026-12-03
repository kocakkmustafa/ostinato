import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'session_secure_store.dart';

/// The production [SessionSecureStore]: iOS Keychain / Android Keystore-backed
/// secure storage through `flutter_secure_storage`.
///
/// iOS: `first_unlock_this_device` is Keychain's `…AfterFirstUnlockThisDeviceOnly`:
/// not part of an iCloud/iTunes backup, not synced to another device, and still
/// readable by a background token refresh once the phone was unlocked after
/// boot. Android: the plugin's default options (AES-GCM, RSA-wrapped key in the
/// Keystore); its preference files are excluded from backup in
/// `android/app/src/main/res/xml/` so the ciphertext is never restored without
/// its key. On a Keystore error the plugin clears its own storage and the
/// person signs in again.
final class FlutterSecureValueStore implements SessionSecureStore {
  const FlutterSecureValueStore({FlutterSecureStorage storage = defaultStorage})
    : _storage = storage;

  /// The storage the app uses: Keychain items are ThisDeviceOnly.
  static const FlutterSecureStorage defaultStorage = FlutterSecureStorage(
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.first_unlock_this_device,
    ),
  );

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}
