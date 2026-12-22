import 'dart:io';

import 'age_gate_store.dart';
import 'parental_consent/consent_token_store.dart';

// OST-044 (C), decision H-28 "1 + minimal marker".
//
// Account deletion removes the two PERSONAL files that live in the support
// root outside `accounts/<uuid>/`: the parental-consent wait token and the age
// gate answer. The one exception is an under-13 result: it stays as the
// minimal marker `{"schemaVersion":1,"blocked":true}` (no date, year, age or
// account id) that [AgeGateStore.read] already understands, so a restricted
// user is still restricted afterwards. An under-13 answer that waits for a
// parent (O2-057) stays too, reduced to the bare fact without its day: sign-up
// does not become an ordinary one because an account was deleted. Device settings and the guest root are
// not touched. Nothing here goes to the server or the Keychain.
//
// Fail-closed (H-28 add-on A): if the marker cannot be written the deletion is
// still complete, the old age gate file stays exactly as it was, a refusal
// note (denied token) is kept, and [settleDeviceRestriction] retries at the
// next start.

const _canonicalMarker = '{"schemaVersion":1,"blocked":true}';

File _ageGateFile(Directory root) =>
    File('${root.path}/ostinato.age_gate.v1.json');

Future<bool> _isCanonical(Directory root) async {
  final file = _ageGateFile(root);
  try {
    return await file.exists() && await file.readAsString() == _canonicalMarker;
  } on Object {
    return false;
  }
}

/// Makes sure a restricted device holds the canonical marker. Returns false
/// when the marker could not be written (the old file is then untouched).
Future<bool> _ensureMarker(Directory root, AgeGateStore ageGate) async {
  try {
    if (!await _isCanonical(root)) await ageGate.markBlocked();
    return true;
  } on Object {
    return false;
  }
}

Future<void> _deleteQuietly(File file) async {
  try {
    if (await file.exists()) await file.delete();
  } on Object {
    // A leftover is retried by the next cleanup; it never fails the deletion.
  }
}

Future<void> _clearToken(Directory root) async {
  final token = File('${root.path}/ostinato.parental_consent_token.v1.json');
  await _deleteQuietly(token);
  await _deleteQuietly(File('${token.path}.tmp'));
}

/// Called after verified account deletion (from `deleteAccountData`, the one
/// place both deletion paths reach). Idempotent; never throws.
Future<void> eraseDeviceRootPersonalFiles(Directory root) async {
  try {
    final ageGate = AgeGateStore(directory: root);
    final tokens = ConsentTokenStore(directory: root);
    final denied = await tokens.deniedSeen();
    final restricted = denied || await ageGate.read();
    var markerSafe = true;
    if (restricted) {
      markerSafe = await _ensureMarker(root, ageGate);
    } else {
      final path = _ageGateFile(root).path;
      if ((await ageGate.underThirteen()).given) {
        // Not written: the old note stays, and with it the parent path.
        try {
          await ageGate.noteUnderThirteen(null);
        } on Object {
          // The token below still goes.
        }
      } else {
        // An adult answer (`blocked:false`) or nothing: no age file remains.
        await _deleteQuietly(File(path));
        await _deleteQuietly(File('$path.tmp'));
      }
      await _deleteQuietly(File('$path.note.tmp'));
    }
    // The token is always removed, except a refusal that has no marker yet.
    if (!denied || markerSafe) await _clearToken(root);
  } on Object {
    // Never fail the account deletion; settleDeviceRestriction retries.
  }
}

/// Run at app start. Finishes what [eraseDeviceRootPersonalFiles] could not:
/// a marker file that is not canonical becomes canonical, and a kept refusal
/// note becomes the marker (then the token goes). It never invents a marker
/// and never touches an adult file.
Future<void> settleDeviceRestriction(Directory root) async {
  try {
    final ageGate = AgeGateStore(directory: root);
    final denied = await ConsentTokenStore(directory: root).deniedSeen();
    final restricted = denied || await ageGate.read();
    if (!restricted) return;
    final markerSafe = await _ensureMarker(root, ageGate);
    if (denied && markerSafe) await _clearToken(root);
  } on Object {
    // Start-up must never fail on this.
  }
}
