import 'dart:convert';

/// Whose session a stored record is, as a lowercase account id. Null when
/// there is no record or it does not say.
String? storedSessionOwner(String? record) {
  if (record == null) return null;
  try {
    final json = jsonDecode(record) as Map;
    return ((json['user'] as Map)['id'] as String).toLowerCase();
  } on Object {
    return null;
  }
}

/// A session store that can look behind the record it serves.
abstract interface class SessionOwnerStore {
  /// Deletes the stored sessions of [accounts] and nobody else's. True only
  /// when that is certain and lasts. Never throws. Called once, before anybody
  /// can sign in.
  Future<bool> dropSessionsOf(Set<String> accounts);
}
