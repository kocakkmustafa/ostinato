import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:motion_account/motion_account.dart'
    show
        MotionMigratingSessionStorage,
        MotionSignOutNote,
        motionLegacySessionKey;
// The plain store Supabase itself uses; it comes with supabase_flutter, which
// is pinned exactly. No package is added for it.
// ignore: depend_on_referenced_packages
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show LocalStorage;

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
  @visibleForTesting bool? vaultIsDurable,
  @visibleForTesting LocalStorage Function(String key)? legacyFactory,
  void Function(String code)? onEvent,
}) async {
  final supported =
      secureStorePlatform ??
      (!kIsWeb && (Platform.isIOS || Platform.isAndroid));
  if (!supported || supabaseUrl.isEmpty) return null;

  final key = motionLegacySessionKey(supabaseUrl);
  // One instance per user of the plain store: a store may refuse a second
  // initialize() (Supabase's own does; O2-058).
  LocalStorage openLegacy() =>
      legacyFactory != null ? legacyFactory(key) : PlainSessionStorage(key);
  final primary = KeychainSessionStorage(
    store: secureStore,
    persistSessionKey: key,
  );

  final durable =
      vaultIsDurable ?? sessionVaultIsDurable(Platform.operatingSystem);
  final guard = SessionInstallGuard(
    marker: marker,
    vaultIsDurable: durable,
    legacy: openLegacy(),
    primary: primary,
    onEvent: onEvent,
  );
  final mode = await guard.decide();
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
    plain: _TrackedPlainStorage(openLegacy(), isEmpty: guard.legacyIsEmpty),
    marker: marker,
    vouched: guard.markerVouches,
    vaultIsDurable: durable,
    onEvent: onEvent,
  );
}

/// Whether a change the secure store has answered is on disk. The Android
/// Keystore store answers first and writes later. The iOS Keychain waits for
/// the system's answer.
@visibleForTesting
bool sessionVaultIsDurable(String operatingSystem) =>
    operatingSystem != 'android';

/// Supabase's plain session record (NSUserDefaults / SharedPreferences) under
/// the same key and format as Supabase's own store. The difference: a write or
/// delete that the platform answers with `false` is a failure here, Supabase's
/// store drops that answer (O2-058). Every failure is a [SessionStoreException]
/// with a fixed text.
final class PlainSessionStorage extends LocalStorage {
  PlainSessionStorage(this.persistSessionKey);

  final String persistSessionKey;

  /// The plugin keeps one instance for the whole process.
  static final _open = SharedPreferences.getInstance;

  @override
  Future<void> initialize() => _guard('read', _open);

  @override
  Future<bool> hasAccessToken() => _guard(
    'read',
    () async => (await _open()).containsKey(persistSessionKey),
  );

  @override
  Future<String?> accessToken() =>
      _guard('read', () async => (await _open()).getString(persistSessionKey));

  @override
  Future<void> persistSession(String persistSessionString) => _change(
    'write',
    () async =>
        (await _open()).setString(persistSessionKey, persistSessionString),
  );

  @override
  Future<void> removePersistedSession() =>
      _change('delete', () async => (await _open()).remove(persistSessionKey));

  Future<void> _change(String operation, Future<bool> Function() action) =>
      _guard(operation, () async {
        if (!await action()) throw SessionStoreException(operation);
      });

  Future<T> _guard<T>(String operation, Future<T> Function() action) async {
    try {
      return await action();
    } catch (_, stack) {
      Error.throwWithStackTrace(SessionStoreException(operation), stack);
    }
  }
}

/// Remembers what the plain store is known to hold. After a failed change the
/// store cannot be asked: its in-memory copy already shows the change as done.
final class _TrackedPlainStorage extends LocalStorage {
  _TrackedPlainStorage(this._store, {required bool isEmpty}) : _known = isEmpty;

  final LocalStorage _store;
  int _changes = 0;
  bool _known;
  String? _held;

  /// The last change succeeded and left exactly [record].
  bool holds(String record) => _known && _held == record;

  /// The last change succeeded and left nothing.
  bool get isEmpty => _known && _held == null;

  Future<void> _change(String? record, Future<void> Function() action) async {
    final change = ++_changes;
    _known = false;
    await action();
    if (change != _changes) return;
    _held = record;
    _known = true;
  }

  @override
  Future<void> initialize() => _store.initialize();
  @override
  Future<bool> hasAccessToken() => _store.hasAccessToken();
  @override
  Future<String?> accessToken() => _store.accessToken();
  @override
  Future<void> persistSession(String persistSessionString) async {
    if (holds(persistSessionString)) return;
    await _change(
      persistSessionString,
      () => _store.persistSession(persistSessionString),
    );
  }

  @override
  Future<void> removePersistedSession() =>
      _change(null, _store.removePersistedSession);
}

/// Core's migrating store, plus one rule (O2-058): a signed-out session never
/// comes back, also when a delete fails or has not reached the disk yet.
///
/// A sign-out first replaces the install marker with the signed-out note, then
/// deletes. The note lasts until a later sign-in is stored; until then the next
/// launch discards both. A process that ends in between costs a new sign-in, it
/// never shows the earlier person.
///
/// The marker is set again only when the vault is known to hold the new record
/// on disk. Where reading it back does not prove that ([vaultIsDurable] is
/// false), the sign-in goes to the plain store too and the marker becomes
/// absent: the next launch compares both (see [SessionInstallGuard]), then
/// trusts the vault and removes the plain copy.
final class _SignOutSafeStorage extends MotionMigratingSessionStorage
    implements MotionSignOutNote {
  _SignOutSafeStorage({
    required super.primary,
    required _TrackedPlainStorage plain,
    required this.marker,
    required bool vouched,
    required this.vaultIsDurable,
    super.onEvent,
  }) : _plain = plain,
       _vouched = vouched,
       super(legacy: plain);

  final _TrackedPlainStorage _plain;
  final SessionInstallMarkerStore marker;

  /// A change the vault has answered is on disk.
  final bool vaultIsDurable;

  /// The marker is set: the next launch will trust the vault.
  bool _vouched;
  int _signOuts = 0;

  /// The last sign-out, or a sign-in the marker does not cover yet.
  Future<void> _lastChange = Future.value();

  /// Marker changes run one after another. Supabase does not wait for a store
  /// call before it starts the next one.
  Future<void> _markerQueue = Future.value();

  Future<T> _onMarker<T>(Future<T> Function() change) {
    final result = _markerQueue.then((_) => change());
    _markerQueue = result.then((_) {}, onError: (_) {});
    return result;
  }

  /// Core calls this at once, the removal only after a write that is still
  /// running. That write counts as older than the sign-out: it cannot set the
  /// marker any more.
  @override
  Future<void> noteSignedOut() {
    _signOuts++;
    _vouched = false;
    return _onMarker(() => _noteSignedOut(marker, onEvent));
  }

  @override
  Future<void> removePersistedSession() {
    _signOuts++;
    _vouched = false;
    final signOut = _signOut();
    _lastChange = signOut.then((_) {}, onError: (_) {});
    return signOut;
  }

  Future<void> _signOut() async {
    final signOut = _signOuts;
    final noted = await _onMarker(() => _noteSignedOut(marker, onEvent));
    try {
      await super.removePersistedSession();
    } catch (_) {
      if (!noted) {
        await _onMarker(() async {
          // A newer sign-out has its own note.
          if (signOut == _signOuts && !_vouched) {
            await _noteSignedOut(marker, onEvent);
          }
        });
      }
      rethrow;
    }
  }

  @override
  Future<void> persistSession(String persistSessionString) {
    if (_vouched) return super.persistSession(persistSessionString);
    final change = _persistAndSettle(persistSessionString, _lastChange);
    _lastChange = change.then((_) {}, onError: (_) {});
    return change;
  }

  Future<void> _persistAndSettle(
    String persistSessionString,
    Future<void> previous,
  ) async {
    final signOuts = _signOuts;
    // A sign-in right after a sign-out: its record must not be caught by the
    // deletes that are still running. Records also keep their order.
    await previous;
    if (signOuts != _signOuts) return;
    if (!vaultIsDurable) {
      // First, so that the copy the next launch relies on is never the older.
      try {
        await _plain.persistSession(persistSessionString);
      } catch (_) {
        // The marker stays as it is: the next launch may ask for a sign-in.
      }
      if (signOuts != _signOuts) return;
    }
    await super.persistSession(persistSessionString);
    // Outside the queue: a slow vault must not hold up a sign-out.
    final inVault = vaultIsDurable && await _vaultHolds(persistSessionString);
    await _onMarker(() async {
      if (signOuts != _signOuts || _vouched) return;
      final inPlain = _plain.holds(persistSessionString);
      try {
        if (inVault && (inPlain || _plain.isEmpty)) {
          await marker.markSet();
          _vouched = signOuts == _signOuts;
        } else if (inPlain) {
          await marker.clear();
        }
      } catch (_) {
        // The note stays: the next launch asks for a new sign-in.
      }
    });
  }

  Future<bool> _vaultHolds(String record) async {
    try {
      return await primary.accessToken() == record;
    } catch (_) {
      return false;
    }
  }
}

/// Leaves the signed-out note. When it cannot be written (a full disk) the
/// marker is deleted instead, so at least the vault is purged. False when there
/// is no note; the caller tries again if a delete fails too. A note that is
/// there already stays untouched: a failed second write must not cost it.
Future<bool> _noteSignedOut(
  SessionInstallMarkerStore marker,
  void Function(String code)? onEvent,
) async {
  try {
    if (await marker.isSignedOut()) return true;
  } catch (_) {
    // Unreadable: write it.
  }
  try {
    await marker.markSignedOut();
    return true;
  } catch (_) {
    _emitTo(onEvent, 'signed_out_note_failed');
  }
  try {
    await marker.clear();
  } catch (_) {
    // The deletes that follow are then all there is.
  }
  return false;
}

void _emitTo(void Function(String code)? onEvent, String code) {
  try {
    onEvent?.call(code);
  } catch (_) {
    // A host callback must never stop a sign-out.
  }
}

/// In-memory session store for the doubt path: nothing is persisted, so no
/// session can land in the plain SDK store or an untrusted vault. A sign-out
/// of a session held here also clears both real stores: otherwise the next
/// launch would bring the older stored session back after a sign-out.
final class _VolatileSessionStorage extends LocalStorage
    implements MotionSignOutNote {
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

  /// Notes run one after another; no sign-in lifts them in this launch.
  Future<bool> _lastNote = Future.value(false);

  Future<bool> _leaveNote() =>
      _lastNote = _lastNote.then((_) => _noteSignedOut(marker, onEvent));

  @override
  Future<void> noteSignedOut() async {
    if (_value != null) await _leaveNote(); // Else: nobody signed in here.
  }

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
    final noted = await _leaveNote();
    var deleted = true;
    try {
      await primary.removePersistedSession();
    } catch (_) {
      deleted = false;
      _emitTo(onEvent, 'primary_remove_failed');
    }
    try {
      final legacy = openLegacy();
      await legacy.initialize();
      await legacy.removePersistedSession();
    } catch (_) {
      deleted = false;
      _emitTo(onEvent, 'legacy_cleanup_failed');
    }
    if (!noted && !deleted) await _leaveNote();
  }
}
