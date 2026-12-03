import 'dart:io';

// OST-044 (C), H-28. RED STUB: the behavior arrives with the green commit.

/// Called after verified account deletion: removes the personal files in the
/// support root (consent token, age gate answer); only an under-13 result
/// leaves the minimal marker `{"schemaVersion":1,"blocked":true}`.
Future<void> eraseDeviceRootPersonalFiles(Directory root) async {}

/// Run at app start: finishes a marker rewrite that could not be written
/// during account deletion (fail-closed retry).
Future<void> settleDeviceRestriction(Directory root) async {}
