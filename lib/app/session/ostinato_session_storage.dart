import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:motion_account/motion_account.dart'
    show MotionMigratingSessionStorage, motionLegacySessionKey;
import 'package:supabase_flutter/supabase_flutter.dart'
    show LocalStorage, SharedPreferencesLocalStorage;

import 'flutter_secure_value_store.dart';
import 'keychain_session_storage.dart';
import 'session_install_guard.dart';
import 'session_secure_store.dart';

/// Picks the Supabase session store for this launch (OST-058).
///
/// Returns null (= Supabase's own default store) only when the platform has no
/// secure store this app uses or the Supabase URL is empty. When the install
/// guard is in any doubt it returns an in-memory store (the person is signed
/// out on restart; nothing reaches the plain store). Otherwise returns
/// Core's loss-free migrating store: Keychain/Keystore-backed primary, the old
/// SharedPreferences record as legacy under the exact same key
/// ([motionLegacySessionKey]).
///
/// [onEvent] receives fixed lowercase codes only, never a session value.
Future<LocalStorage?> createOstinatoSessionStorage({
  required String supabaseUrl,
  SessionSecureStore secureStore = const FlutterSecureValueStore(),
  SessionInstallMarkerStore marker = const SessionInstallMarker(),
  @visibleForTesting bool? secureStorePlatform,
  @visibleForTesting LocalStorage Function(String key)? legacyFactory,
  void Function(String code)? onEvent,
}) async {
  final supported =
      secureStorePlatform ??
      (!kIsWeb && (Platform.isIOS || Platform.isAndroid));
  if (!supported || supabaseUrl.isEmpty) return null;

  final key = motionLegacySessionKey(supabaseUrl);
  // One instance per user of the plain store: Supabase's own store may be
  // initialized only once, a second initialize() on it throws (O2-058).
  LocalStorage openLegacy() => legacyFactory != null
      ? legacyFactory(key)
      : SharedPreferencesLocalStorage(persistSessionKey: key);
  final primary = KeychainSessionStorage(
    store: secureStore,
    persistSessionKey: key,
  );

  final mode = await SessionInstallGuard(
    marker: marker,
    legacy: openLegacy(),
    primary: primary,
    onEvent: onEvent,
  ).decide();
  // Doubt (YENİ-16): never hand Supabase its plain default store. The session
  // of this launch lives in memory only; the old record is neither read nor
  // written (only a sign-out clears it), and the next launch decides again.
  if (mode == SessionStorageMode.legacyOnly) {
    return _VolatileSessionStorage(
      primary: primary,
      openLegacy: openLegacy,
      marker: marker,
      onEvent: onEvent,
    );
  }

  return _SignOutSafeStorage(
    primary: primary,
    legacy: openLegacy(),
    marker: marker,
    onEvent: onEvent,
  );
}

/// Core's migrating store, plus one rule (O2-058): a session that could not be
/// deleted at sign-out must not come back. The install marker is then taken
/// away, so the next launch purges the vault before it uses it. A later
/// sign-in that reached the vault replaces that record and restores the marker.
final class _SignOutSafeStorage extends MotionMigratingSessionStorage {
  _SignOutSafeStorage({
    required super.primary,
    required super.legacy,
    required this.marker,
    super.onEvent,
  });

  final SessionInstallMarkerStore marker;
  bool _undeleted = false;

  @override
  Future<void> removePersistedSession() async {
    try {
      await super.removePersistedSession();
    } catch (_) {
      _undeleted = true;
      await _clearQuietly(marker);
      rethrow;
    }
  }

  @override
  Future<void> persistSession(String persistSessionString) async {
    await super.persistSession(persistSessionString);
    if (!_undeleted) return;
    try {
      // After a fallback write the vault still holds the signed-out record.
      if (await primary.accessToken() != persistSessionString) return;
      await marker.markSet();
      _undeleted = false;
    } catch (_) {
      // Without the marker the next launch purges the vault: a new sign-in.
    }
  }
}

Future<void> _clearQuietly(SessionInstallMarkerStore marker) async {
  try {
    await marker.clear();
  } catch (_) {
    // The failed delete itself is what gets reported.
  }
}

/// In-memory session store for the doubt path: nothing is persisted, so no
/// session can land in the plain SDK store or an untrusted vault. A sign-out
/// of a session held here also clears both real stores: otherwise the next
/// launch would bring the older stored session back after a sign-out.
final class _VolatileSessionStorage extends LocalStorage {
  _VolatileSessionStorage({
    required this.primary,
    required this.openLegacy,
    required this.marker,
    this.onEvent,
  });

  final LocalStorage primary;
  final LocalStorage Function() openLegacy;
  final SessionInstallMarkerStore marker;
  final void Function(String code)? onEvent;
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
  Future<void> removePersistedSession() async {
    if (_value == null) return; // Nobody signed in here: not a sign-out.
    _value = null;
    try {
      await primary.removePersistedSession();
    } catch (_) {
      await _clearQuietly(marker);
      _emit('primary_remove_failed');
    }
    try {
      final legacy = openLegacy();
      await legacy.initialize();
      await legacy.removePersistedSession();
    } catch (_) {
      _emit('legacy_cleanup_failed');
    }
  }

  void _emit(String code) {
    try {
      onEvent?.call(code);
    } catch (_) {
      // A host callback must never stop a sign-out.
    }
  }
}
